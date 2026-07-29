#!/usr/bin/env bash
# behavior-localize.sh <stage-id> [<stage-id>…] — BGPD, passos 2 a 4.
#
# Behavior-Guided Progressive Disclosure (Wang et al. 2026, arXiv:2607.13285
# §3.3.1) tem cinco passos. Dois são semânticos e ficam com o agente; três
# são determinísticos e são estes:
#
#   1. seleção de stage        ← AGENTE (lê docs/memory/codemap/BEHAVIORS.md)
#   2. expansão por estado     ← ESTE SCRIPT (view Z: couples_via_state)
#   3. seleção de entradas L3   ← AGENTE (lê os cards que este script listou)
#   4. expansão por chamada    ← ESTE SCRIPT (1-hop no grafo de imports)
#   5. verificação na fonte    ← AGENTE (abre o repo; o repo é a autoridade)
#
# O invariante do paper (§B.4) é que chamadas de modelo se limitem aos passos
# semânticos. Este script portanto NÃO invoca LLM e NÃO adivinha stage a
# partir de texto livre: ele recebe os stages que o agente escolheu.
#
# Saída: o conjunto candidato de localização — stages acoplados por estado,
# âncoras L3 `active` (as `frozen` são listadas mas EXCLUÍDAS, regra R2) e
# módulos alcançados a 1 hop.
#
# Usage:
#   behavior-localize.sh <stage-id> [<stage-id>…]
#   behavior-localize.sh --list                 # índice de stages disponíveis
#   behavior-localize.sh --paths <stage-id>…    # só os paths, um por linha
#
# Exit codes:
#   0  conjunto candidato impresso
#   1  Behavior Map ausente / stage inexistente
#   2  uso inválido

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=_lib.sh
source "$SCRIPT_DIR/_lib.sh"

PATHS_ONLY=0
LIST_ONLY=0
declare -a SEEDS=()

while [[ $# -gt 0 ]]; do
  case "$1" in
    --paths) PATHS_ONLY=1; shift ;;
    --list) LIST_ONLY=1; shift ;;
    -h|--help) sed -n '2,32p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    -*) echo "ERRO: flag desconhecida: $1" >&2; exit 2 ;;
    *) SEEDS+=("$1"); shift ;;
  esac
done

ROOT="$(repo_root)" || exit 1
cd "$ROOT"

CODEMAP_DIR="docs/memory/codemap"
BEHAVIORS_DIR="$CODEMAP_DIR/behaviors"
MODULES_DIR="$CODEMAP_DIR/modules"
STATE_REGISTER="$CODEMAP_DIR/state-register.md"

if [[ ! -d "$BEHAVIORS_DIR" ]]; then
  fail "$BEHAVIORS_DIR não existe — sem Behavior Map não há Gate 0"
  info "seed inicial: references/05-execution/16-behavior-map-protocol.md §4.1"
  exit 1
fi

# ---------------------------------------------------------------------------
# Carrega o Behavior Map
# ---------------------------------------------------------------------------

declare -A STAGE_FILE=()      # stage-id → path do card
declare -A STAGE_STATUS=()
declare -A STAGE_STATES=()    # stage-id → "state-id …" (reads ∪ writes)
declare -A STATE_TOUCHERS=()  # state-id → "stage-id …"
declare -A STATE_KIND=()
declare -A STATE_LOCATOR=()

while IFS= read -r f; do
  [[ -z "$f" ]] && continue
  stage=$(frontmatter_get "$f" stage)
  [[ -z "$stage" ]] && stage=$(basename "$f" .md)
  is_placeholder "$stage" && continue
  STAGE_FILE["$stage"]="$f"
  st=$(frontmatter_get "$f" status); [[ -z "$st" ]] && st="active"
  STAGE_STATUS["$stage"]="$st"
  for key in reads_state writes_state; do
    while IFS= read -r sid; do
      [[ -z "$sid" ]] && continue
      is_placeholder "$sid" && continue
      is_valid_id "$sid" || continue
      STAGE_STATES["$stage"]="${STAGE_STATES[$stage]:-} $sid"
      STATE_TOUCHERS["$sid"]="${STATE_TOUCHERS[$sid]:-} $stage"
    done < <(fm_list "$f" "$key")
  done
done < <(find "$BEHAVIORS_DIR" -maxdepth 1 -name '*.md' 2>/dev/null | sort)

if [[ -f "$STATE_REGISTER" ]]; then
  while IFS= read -r line; do
    [[ -z "$line" ]] && continue
    IFS='|' read -r sid skind sloc swb srb <<<"$line"
    is_placeholder "$sid" && continue
    STATE_KIND["$sid"]="$skind"
    STATE_LOCATOR["$sid"]="$sloc"
    for stage in ${swb//,/ } ${srb//,/ }; do
      [[ -z "$stage" ]] && continue
      is_placeholder "$stage" && continue
      is_valid_id "$stage" || continue
      STATE_TOUCHERS["$sid"]="${STATE_TOUCHERS[$sid]:-} $stage"
      STAGE_STATES["$stage"]="${STAGE_STATES[$stage]:-} $sid"
    done
  done < <(state_blocks "$STATE_REGISTER")
fi

if [[ $LIST_ONLY -eq 1 ]]; then
  echo "Stages disponíveis (L2) — escolha os semente e passe como argumento:"
  echo
  for stage in $(printf '%s\n' "${!STAGE_FILE[@]}" | sort); do
    printf '  %-28s %-10s %s\n' "$stage" "[${STAGE_STATUS[$stage]}]" "${STAGE_FILE[$stage]}"
  done
  echo
  info "L1 (modelo de execução + propósito de cada stage): $CODEMAP_DIR/BEHAVIORS.md"
  exit 0
fi

if [[ ${#SEEDS[@]} -eq 0 ]]; then
  fail "usage: behavior-localize.sh <stage-id> [<stage-id>…]  (--list para o índice)"
  exit 2
fi

BAD=0
for s in "${SEEDS[@]}"; do
  if [[ -z "${STAGE_FILE[$s]:-}" ]]; then
    fail "stage inexistente: $s"
    BAD=1
  fi
done
if [[ $BAD -eq 1 ]]; then
  info "rode 'behavior-localize.sh --list' para ver os stages válidos"
  exit 1
fi

# ---------------------------------------------------------------------------
# Passo 2 — expansão por estado (1 hop na view Z)
# ---------------------------------------------------------------------------

declare -A SELECTED=()
for s in "${SEEDS[@]}"; do SELECTED["$s"]=seed; done

declare -a COUPLINGS=()
declare -A COUPLE_SEEN=()
declare -a UNMAPPED_COUPLINGS=()
declare -A UNMAPPED_SEEN=()
for s in "${SEEDS[@]}"; do
  for sid in ${STAGE_STATES[$s]:-}; do
    for other in ${STATE_TOUCHERS[$sid]:-}; do
      [[ "$other" == "$s" ]] && continue
      # Stage citado no State Register sem card: não entra na seleção (não há
      # âncora para localizar), mas fica VISÍVEL — nunca silenciosamente
      # descartado (paper §A.2.2, coverage record).
      if [[ -z "${STAGE_FILE[$other]:-}" ]]; then
        key="$other|$sid"
        if [[ -z "${UNMAPPED_SEEN[$key]:-}" ]]; then
          UNMAPPED_SEEN["$key"]=1
          UNMAPPED_COUPLINGS+=("$other|$sid")
        fi
        continue
      fi
      [[ "${SELECTED[$other]:-}" == "seed" ]] && continue
      SELECTED["$other"]=coupled
      # STATE_TOUCHERS acumula a mesma dupla pelas duas pontas (frontmatter do
      # stage + State Register): deduplica por (stage, estado).
      ckey="$other|$sid"
      [[ -n "${COUPLE_SEEN[$ckey]:-}" ]] && continue
      COUPLE_SEEN["$ckey"]=1
      COUPLINGS+=("$other|$sid|${STATE_KIND[$sid]:-?}|${STATE_LOCATOR[$sid]:-?}")
    done
  done
done

# ---------------------------------------------------------------------------
# Passo 3 (insumo) — âncoras L3 dos stages selecionados
# ---------------------------------------------------------------------------

declare -a ACTIVE_ANCHORS=()   # stage|unit|anchor
declare -a FROZEN_ANCHORS=()
declare -A ANCHOR_PATHS=()
declare -A ANCHOR_SLUGS=()

for stage in $(printf '%s\n' "${!SELECTED[@]}" | sort); do
  f="${STAGE_FILE[$stage]}"
  while IFS= read -r line; do
    [[ -z "$line" ]] && continue
    IFS='|' read -r unit anchor astatus <<<"$line"
    is_placeholder "$unit" && continue
    is_placeholder "$anchor" && continue
    if [[ "$astatus" != "active" ]]; then
      FROZEN_ANCHORS+=("$stage|$unit|$anchor|$astatus")
      continue
    fi
    ACTIVE_ANCHORS+=("$stage|$unit|$anchor")
    apath="${anchor%%#*}"
    ANCHOR_PATHS["$apath"]=1
    slug=$(path_to_slug "$apath")
    ANCHOR_SLUGS["$slug"]="$apath"
  done < <(l3_entries "$f")
done

# ---------------------------------------------------------------------------
# Passo 4 — expansão 1-hop no grafo de imports do CodeMap
# ---------------------------------------------------------------------------

declare -a EXPANDED=()

if [[ -d "$MODULES_DIR" ]]; then
  declare -A MOD_FILE=()
  while IFS= read -r m; do
    [[ -z "$m" ]] && continue
    MOD_FILE["$(basename "$m" .md)"]="$m"
  done < <(find "$MODULES_DIR" -maxdepth 1 -name '*.md' 2>/dev/null | sort)

  for slug in "${!ANCHOR_SLUGS[@]}"; do
    # callees: o que o módulo da âncora importa
    if [[ -n "${MOD_FILE[$slug]:-}" ]]; then
      while IFS= read -r dep; do
        [[ -z "$dep" ]] && continue
        dslug=$(path_to_slug "$dep")
        [[ -n "${ANCHOR_SLUGS[$dslug]:-}" ]] && continue
        [[ -z "${MOD_FILE[$dslug]:-}" ]] && continue
        EXPANDED+=("$dslug|importado por $slug|${MOD_FILE[$dslug]}")
      done < <(module_imports "${MOD_FILE[$slug]}")
    fi
    # callers: quem importa o módulo da âncora
    for other in "${!MOD_FILE[@]}"; do
      [[ "$other" == "$slug" ]] && continue
      [[ -n "${ANCHOR_SLUGS[$other]:-}" ]] && continue
      while IFS= read -r dep; do
        [[ -z "$dep" ]] && continue
        if [[ "$(path_to_slug "$dep")" == "$slug" ]]; then
          EXPANDED+=("$other|importa $slug|${MOD_FILE[$other]}")
          break
        fi
      done < <(module_imports "${MOD_FILE[$other]}")
    done
  done
fi

# dedup de EXPANDED por slug
declare -A EXP_SEEN=()
declare -a EXPANDED_UNIQ=()
for e in ${EXPANDED[@]+"${EXPANDED[@]}"}; do
  k="${e%%|*}"
  [[ -n "${EXP_SEEN[$k]:-}" ]] && continue
  EXP_SEEN["$k"]=1
  EXPANDED_UNIQ+=("$e")
done

# ---------------------------------------------------------------------------
# Saída
# ---------------------------------------------------------------------------

if [[ $PATHS_ONLY -eq 1 ]]; then
  {
    for p in "${!ANCHOR_PATHS[@]}"; do echo "$p"; done
    for stage in "${!SELECTED[@]}"; do echo "${STAGE_FILE[$stage]}"; done
    for e in ${EXPANDED_UNIQ[@]+"${EXPANDED_UNIQ[@]}"}; do echo "${e##*|}"; done
  } | sort -u
  exit 0
fi

echo "BGPD — conjunto candidato de localização"
echo "========================================"
echo
echo "Passo 1 · stages-semente (escolha do agente)"
for s in "${SEEDS[@]}"; do
  printf '  · %-28s %s\n' "$s" "${STAGE_FILE[$s]}"
done
echo
echo "Passo 2 · expansão por estado compartilhado (view Z)"
if [[ ${#COUPLINGS[@]} -eq 0 ]]; then
  echo "  (nenhum stage acoplado por estado)"
  if [[ ! -f "$STATE_REGISTER" ]]; then
    echo "  ⚠ $STATE_REGISTER ausente — este passo é o que recupera"
    echo "    acoplamento invisível no grafo de imports. Ver 17-state-register-protocol.md"
  fi
else
  for c in "${COUPLINGS[@]}"; do
    IFS='|' read -r stage sid skind sloc <<<"$c"
    printf '  + %-28s via %s (%s: %s)\n' "$stage" "$sid" "$skind" "$sloc"
    printf '    %s\n' "${STAGE_FILE[$stage]}"
  done
fi
if [[ ${#UNMAPPED_COUPLINGS[@]} -gt 0 ]]; then
  echo
  echo "  Acoplados mas SEM card (sem âncora para localizar):"
  for c in "${UNMAPPED_COUPLINGS[@]}"; do
    IFS='|' read -r stage sid <<<"$c"
    printf '  ? %-28s via %s\n' "$stage" "$sid"
  done
  warn "estes stages estão no State Register e não têm card em behaviors/ —"
  warn "  o comportamento acoplado existe e você está cego para ele. Crie o card."
fi
echo
echo "Passo 3 · âncoras L3 dos stages selecionados"
if [[ ${#ACTIVE_ANCHORS[@]} -eq 0 ]]; then
  echo "  (nenhuma âncora active — os cards de stage não têm entradas L3)"
else
  for a in "${ACTIVE_ANCHORS[@]}"; do
    IFS='|' read -r stage unit anchor <<<"$a"
    printf '  [active] %-24s %-22s %s\n' "$stage" "$unit" "$anchor"
  done
fi
if [[ ${#FROZEN_ANCHORS[@]} -gt 0 ]]; then
  echo
  echo "  EXCLUÍDAS da localização (regra R2 — âncora não revalida):"
  for a in "${FROZEN_ANCHORS[@]}"; do
    IFS='|' read -r stage unit anchor astatus <<<"$a"
    printf '  [%s] %-24s %-22s %s\n' "$astatus" "$stage" "$unit" "$anchor"
  done
  warn "há âncora congelada nos stages selecionados — rode behavior-sync.sh --write"
fi
echo
echo "Passo 4 · expansão 1-hop no grafo de imports"
if [[ ${#EXPANDED_UNIQ[@]} -eq 0 ]]; then
  echo "  (nenhum módulo adicional a 1 hop)"
else
  for e in "${EXPANDED_UNIQ[@]}"; do
    IFS='|' read -r slug why file <<<"$e"
    printf '  + %-32s (%s)\n    %s\n' "$slug" "$why" "$file"
  done
fi
echo
echo "Passo 5 · VERIFICAÇÃO — sua responsabilidade, não do script"
echo "  Abra cada âncora acima e confirme que o símbolo existe e que o"
echo "  comportamento ainda é relevante para o pedido. Só o que sobrevive"
echo "  a essa verificação entra na §0 do Plan Artifact. O Behavior Map"
echo "  guia a busca; o repositório é a autoridade sobre a implementação."
echo
info "stages selecionados: ${#SELECTED[@]} · âncoras active: ${#ACTIVE_ANCHORS[@]} · congeladas: ${#FROZEN_ANCHORS[@]} · módulos a 1 hop: ${#EXPANDED_UNIQ[@]}"
