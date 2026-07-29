#!/usr/bin/env bash
# behavior-sync.sh — revalida as âncoras L3 do Behavior Map contra a fonte.
#
# Implementa a regra R2 do Harness Handbook (Wang et al. 2026,
# arXiv:2607.13285 §3.1, §B.4): toda entrada L3 `active` tem de resolver no
# repositório atual; o que não revalida é **congelado, não adivinhado**, e
# sai da localização até ser refrescado.
#
# Δ-driven, como no paper (§3.3.3): por padrão só revalida entradas cujo
# arquivo aparece no diff contra a base. `--all` força auditoria completa.
#
# Determinístico: git + awk + sha256sum. NÃO invoca LLM. O que exige juízo
# semântico (reescrever o `resumo` de uma unidade que mudou de corpo) é
# listado para o agente, não decidido aqui.
#
# Fingerprint: sha256 do corpo do símbolo normalizado (indentação, linhas
# vazias e comentários removidos) → 8 hex. Ignora número de linha de
# propósito: um símbolo que só se moveu conta como inalterado (§B.4).
#
# Usage:
#   behavior-sync.sh [--base <ref>] [--all] [--write]
#
#   --write   aplica: atualiza anchor_sha e marca status: frozen no que não
#             resolve. Sem esta flag é dry-run (só relatório).
#   --all     revalida todas as entradas, não só as tocadas pelo diff.
#   --base    ref de comparação (default: upstream tracking ou "main").
#
# Exit codes:
#   0  tudo revalidado (ou dry-run sem pendência de freeze)
#   1  há entrada que não resolve — em dry-run indica o que --write faria;
#      com --write indica que houve freeze (a story precisa endereçar)
#   2  uso inválido / Behavior Map ausente

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=_lib.sh
source "$SCRIPT_DIR/_lib.sh"

BASE=""
ALL=0
WRITE=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --base) BASE="$2"; shift 2 ;;
    --all) ALL=1; shift ;;
    --write) WRITE=1; shift ;;
    -h|--help) sed -n '2,30p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "ERRO: arg desconhecido: $1" >&2; exit 2 ;;
  esac
done

ROOT="$(repo_root)" || exit 2
cd "$ROOT"

BEHAVIORS_DIR="docs/memory/codemap/behaviors"
if [[ ! -d "$BEHAVIORS_DIR" ]]; then
  fail "$BEHAVIORS_DIR não existe — nada a sincronizar"
  info "seed inicial: references/05-execution/16-behavior-map-protocol.md §4.1"
  exit 2
fi

SHA_CMD=""
if command -v sha256sum >/dev/null 2>&1; then
  SHA_CMD="sha256sum"
elif command -v shasum >/dev/null 2>&1; then
  SHA_CMD="shasum -a 256"
else
  fail "nem sha256sum nem shasum disponíveis — impossível calcular fingerprint"
  exit 2
fi

# ---------------------------------------------------------------------------
# Δ — arquivos tocados
# ---------------------------------------------------------------------------

declare -A CHANGED_FILES=()
if [[ $ALL -eq 0 ]]; then
  if ! git rev-parse --git-dir >/dev/null 2>&1; then
    warn "não é um repo git — caindo para auditoria completa (--all)"
    ALL=1
  else
    [[ -z "$BASE" ]] && BASE=$(git rev-parse --abbrev-ref --symbolic-full-name '@{u}' 2>/dev/null || echo "main")
    CH=$(git diff --name-only "$BASE"...HEAD 2>/dev/null || git diff --name-only "$BASE" 2>/dev/null || true)
    [[ -z "$CH" ]] && CH=$(git diff --name-only HEAD 2>/dev/null || true)
    while IFS= read -r p; do
      [[ -n "$p" ]] && CHANGED_FILES["$p"]=1
    done <<<"$CH"
    if [[ ${#CHANGED_FILES[@]} -eq 0 ]]; then
      info "nenhum arquivo no diff contra $BASE — nada a revalidar (use --all para auditoria completa)"
      exit 0
    fi
  fi
fi

# ---------------------------------------------------------------------------
# symbol_fingerprint <file> <symbol> :: 8 hex do corpo normalizado, ou vazio
# se o símbolo não for encontrado.
#
# Heurística de bloco: acha a linha de declaração do símbolo, guarda sua
# indentação, e consome até a linha de fechamento na mesma indentação.
# Cobre o layout produzido por prettier/biome em TS/TSX. Quando o
# fechamento não é encontrado, cai para as 40 linhas seguintes — degradação
# explícita, nunca chute silencioso.
# ---------------------------------------------------------------------------
symbol_fingerprint() {
  local file="$1" sym="$2"
  [[ -f "$file" ]] || return 1
  # Escapa metacaracteres de ERE que são legais em identificador JS ($).
  local esym="${sym//$/\\$}"
  local body
  body=$(awk -v sym="$esym" '
    BEGIN { found = 0; indent = -1; count = 0 }
    # Palavra inteira: sem \b (que em awk é backspace, não word boundary).
    function decl(line, s,   bd) {
      bd = "([^A-Za-z0-9_$]|$)"
      # declaração precedida de keyword: function/class/const/let/var/type/…
      if (line ~ ("(function|class|const|let|var|type|interface|enum)[[:space:]]+" s bd)) return 1
      # método de classe ou propriedade de objeto: "sym(" no começo da linha
      if (line ~ ("^[[:space:]]*(public|private|protected|static|async|get|set)?[[:space:]]*" s "[[:space:]]*\\(")) return 1
      return 0
    }
    !found && decl($0, sym) {
      found = 1
      match($0, /^[[:space:]]*/)
      indent = RLENGTH
      print
      # one-liner (type alias, const simples): termina na própria linha
      if ($0 !~ /\{/ && $0 ~ /;[[:space:]]*$/) exit
      next
    }
    found {
      count++
      print
      match($0, /^[[:space:]]*/)
      cind = RLENGTH
      tail = $0
      sub(/^[[:space:]]*/, "", tail)
      sub(/[[:space:]]*$/, "", tail)
      # fechamento na mesma indentação da declaração: } }; }) }); ),
      if (cind == indent && tail ~ /^[})\]]+[;,]?$/) exit
      if (count > 400) exit
    }
  ' "$file")
  [[ -z "$body" ]] && return 1
  # normalização: remove indentação, linhas vazias e linhas de comentário.
  printf '%s\n' "$body" \
    | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//' \
    | grep -vE '^$|^//|^/\*|^\*' \
    | $SHA_CMD | cut -c1-8
}

# ---------------------------------------------------------------------------
# Revalidação
# ---------------------------------------------------------------------------

TOTAL=0; OK_N=0; UPDATED=0; FROZEN=0; SKIPPED=0; BODY_CHANGED=0
declare -a REPORT_OK=()
declare -a REPORT_CHANGED=()
declare -a REPORT_FROZEN=()
declare -a REPORT_ALREADY_FROZEN=()

while IFS= read -r card; do
  [[ -z "$card" ]] && continue
  stage=$(frontmatter_get "$card" stage)
  [[ -z "$stage" ]] && stage=$(basename "$card" .md)
  is_placeholder "$stage" && continue

  DIRECTIVES=""
  while IFS= read -r line; do
    [[ -z "$line" ]] && continue
    IFS='|' read -r unit anchor astatus <<<"$line"
    is_placeholder "$unit" && continue
    if is_placeholder "$anchor"; then
      continue
    fi
    apath="${anchor%%#*}"
    asym="${anchor#*#}"
    [[ "$asym" == "$anchor" ]] && asym=""

    if [[ $ALL -eq 0 && -z "${CHANGED_FILES[$apath]:-}" ]]; then
      SKIPPED=$((SKIPPED + 1))
      continue
    fi

    TOTAL=$((TOTAL + 1))

    if [[ "$astatus" != "active" ]]; then
      REPORT_ALREADY_FROZEN+=("$stage/$unit → $anchor")
      continue
    fi

    stored_sha=$(awk -v u="$unit" '
      $0 ~ "^-[[:space:]]+id:" { cur = $0; gsub(/[`"]/, "", cur); sub(/^-[[:space:]]+id:[[:space:]]*/, "", cur); gsub(/^[[:space:]]+|[[:space:]]+$/, "", cur) }
      cur == u && /^[[:space:]]+anchor_sha:/ { v = $0; sub(/^[[:space:]]+anchor_sha:[[:space:]]*/, "", v); gsub(/[`"]/, "", v); gsub(/^[[:space:]]+|[[:space:]]+$/, "", v); print v; exit }
    ' "$card")

    if [[ ! -f "$apath" ]]; then
      REPORT_FROZEN+=("$stage/$unit → $anchor · arquivo inexistente")
      DIRECTIVES+="$unit	-	frozen"$'\n'
      FROZEN=$((FROZEN + 1))
      continue
    fi

    if [[ -z "$asym" ]]; then
      # âncora só de arquivo: fingerprint do arquivo inteiro normalizado
      new_sha=$(sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//' "$apath" \
        | grep -vE '^$|^//|^/\*|^\*' | $SHA_CMD | cut -c1-8)
    else
      new_sha=$(symbol_fingerprint "$apath" "$asym" || true)
    fi

    if [[ -z "$new_sha" ]]; then
      REPORT_FROZEN+=("$stage/$unit → $anchor · símbolo não encontrado")
      DIRECTIVES+="$unit	-	frozen"$'\n'
      FROZEN=$((FROZEN + 1))
      continue
    fi

    if [[ "$stored_sha" == "$new_sha" ]]; then
      REPORT_OK+=("$stage/$unit")
      OK_N=$((OK_N + 1))
    else
      if is_placeholder "$stored_sha"; then
        REPORT_CHANGED+=("$stage/$unit → $anchor · fingerprint inicial ($new_sha)")
      else
        REPORT_CHANGED+=("$stage/$unit → $anchor · corpo mudou ($stored_sha → $new_sha) · revisar 'resumo'")
        BODY_CHANGED=$((BODY_CHANGED + 1))
      fi
      DIRECTIVES+="$unit	$new_sha	active"$'\n'
      UPDATED=$((UPDATED + 1))
    fi
  done < <(l3_entries "$card")

  if [[ $WRITE -eq 1 && -n "$DIRECTIVES" ]]; then
    DFILE=$(mktemp)
    printf '%s' "$DIRECTIVES" > "$DFILE"
    TMP=$(mktemp)
    awk -F'\t' -v dfile="$DFILE" '
      BEGIN {
        while ((getline line < dfile) > 0) {
          n = split(line, a, "\t")
          if (n >= 3) { sha[a[1]] = a[2]; st[a[1]] = a[3] }
        }
      }
      {
        line = $0
        if (line ~ /^-[[:space:]]+id:/) {
          cur = line; gsub(/[`"]/, "", cur)
          sub(/^-[[:space:]]+id:[[:space:]]*/, "", cur)
          gsub(/^[[:space:]]+|[[:space:]]+$/, "", cur)
        }
        if (cur in sha) {
          if (line ~ /^[[:space:]]+anchor_sha:/ && sha[cur] != "-") {
            match(line, /^[[:space:]]*/)
            print substr(line, 1, RLENGTH) "anchor_sha: `" sha[cur] "`"
            next
          }
          if (line ~ /^[[:space:]]+status:/) {
            match(line, /^[[:space:]]*/)
            print substr(line, 1, RLENGTH) "status: " st[cur]
            next
          }
        }
        print line
      }
    ' "$card" > "$TMP"
    mv "$TMP" "$card"
    rm -f "$DFILE"
  fi
done < <(find "$BEHAVIORS_DIR" -maxdepth 1 -name '*.md' 2>/dev/null | sort)

# ---------------------------------------------------------------------------
# Relatório
# ---------------------------------------------------------------------------

MODE="dry-run"; [[ $WRITE -eq 1 ]] && MODE="write"
SCOPE="Δ contra $BASE"; [[ $ALL -eq 1 ]] && SCOPE="auditoria completa (--all)"

echo "behavior-sync — $MODE · $SCOPE"
echo

if [[ ${#REPORT_OK[@]} -gt 0 ]]; then
  ok "revalidadas sem mudança: ${#REPORT_OK[@]}"
fi

if [[ ${#REPORT_CHANGED[@]} -gt 0 ]]; then
  echo
  if [[ $WRITE -eq 1 ]]; then
    info "anchor_sha atualizado (${#REPORT_CHANGED[@]}):"
  else
    info "anchor_sha desatualizado (${#REPORT_CHANGED[@]}) — --write atualiza:"
  fi
  for r in "${REPORT_CHANGED[@]}"; do echo "    $r"; done
  if [[ $BODY_CHANGED -gt 0 ]]; then
    echo
    warn "corpo mudou em $BODY_CHANGED unidade(s) ⇒ o 'resumo' pode ter ficado falso."
    warn "  Revise o resumo na mesma sessão (passo semântico — não é do script)."
  fi
fi

if [[ ${#REPORT_FROZEN[@]} -gt 0 ]]; then
  echo
  if [[ $WRITE -eq 1 ]]; then
    fail "congeladas (${#REPORT_FROZEN[@]}) — excluídas da localização (R2):"
  else
    fail "não resolvem (${#REPORT_FROZEN[@]}) — --write marcaria status: frozen:"
  fi
  for r in "${REPORT_FROZEN[@]}"; do echo "    $r"; done
  echo
  echo "  Cole no coverage record (§3 de docs/memory/codemap/BEHAVIORS.md):"
  echo
  for r in "${REPORT_FROZEN[@]}"; do
    ref="${r%% →*}"
    printf '  | `%s` | `frozen` — âncora não revalida | %s |\n' "$ref" "$(date -u +%F)"
  done
fi

if [[ ${#REPORT_ALREADY_FROZEN[@]} -gt 0 ]]; then
  echo
  warn "já congeladas, aguardando refresh (${#REPORT_ALREADY_FROZEN[@]}):"
  for r in "${REPORT_ALREADY_FROZEN[@]}"; do echo "    $r"; done
fi

echo
info "entradas avaliadas: $TOTAL · ok: $OK_N · sha atualizado: $UPDATED · congeladas: $FROZEN · fora do Δ: $SKIPPED"

if [[ $UPDATED -gt 0 || $FROZEN -gt 0 ]]; then
  echo
  info "depois de endereçar: bash <skill>/references/scripts/codemap-graph.sh"
fi

[[ ${#REPORT_FROZEN[@]} -gt 0 ]] && exit 1
exit 0
