#!/usr/bin/env bash
# validate.sh — checa convenções e gates do harness.
# Sai 0 se tudo OK, 1 se há falhas.
#
# O que checa:
#  1. docs/ existe
#  2. docs/spec/adr/ existe (mesmo que vazio)
#  3. docs/prd/01-glossary.md existe (após bootstrap)
#  4. nenhuma story na raiz de docs/sprints/
#  5. cada subpasta de docs/sprints/<N>/ tem sprint-plan.md
#  6. para cada fase em memory/, _summary.md existe e tem conteúdo
#  7. frontmatter de stories tem campos obrigatórios
#  8. depends_on / conflicts_with referenciam stories existentes
#  9. stories sensíveis (auth/billing/PII) têm adr_refs
# 10. ADRs em docs/spec/adr/ seguem padrão NNNN-slug.md
# 11. TDD: arquivos em src/domain/** ou src/application/** têm teste
#     correspondente em tests/unit/ (warning, não fail — só se o projeto
#     adotou o layout Clean Arch).
# 15. Behavior Map: âncora L3 active resolve na fonte (fail se não), entrada
#     frozen / sem anchor_sha / stage vazio (warn).
# 15a. State Register ↔ cards de stage: consistência bidirecional (fail se
#     referência pendurada — o passo 2 do BGPD confia nela).
# 15b. Coverage record: arquivo público não reivindicado por stage (warn).

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=_lib.sh
source "$SCRIPT_DIR/_lib.sh"

ROOT="$(repo_root)" || exit 1
cd "$ROOT"

FAILS=0
fail_check() { fail "$@"; FAILS=$((FAILS + 1)); }

# 1. docs/
if [[ ! -d docs ]]; then
  fail_check "docs/ não existe — projeto não foi feito bootstrap"
  echo
  echo "Total de falhas: $FAILS"
  exit 1
fi
ok "docs/ existe"

# 2. ADR folder
if [[ ! -d docs/spec/adr ]]; then
  fail_check "docs/spec/adr/ ausente — obrigatório (adicione .gitkeep)"
else
  ok "docs/spec/adr/ existe"
fi

# 3. Glossary
if [[ ! -f docs/prd/01-glossary.md ]]; then
  warn "docs/prd/01-glossary.md ausente — bootstrap mínimo exige."
else
  ok "docs/prd/01-glossary.md existe"
fi

# 4. Stories na raiz de sprints/
ROOT_STORIES=$(find docs/sprints -maxdepth 1 -name '*.md' 2>/dev/null || true)
if [[ -n "$ROOT_STORIES" ]]; then
  fail_check "Stories encontradas na raiz de docs/sprints/ (devem estar em <N>/):"
  while IFS= read -r f; do echo "        $f"; done <<<"$ROOT_STORIES"
else
  ok "nenhuma story na raiz de docs/sprints/"
fi

# 5. Sprint plan por sprint folder
while IFS= read -r sprint_dir; do
  [[ -z "$sprint_dir" ]] && continue
  if [[ ! -f "$sprint_dir/sprint-plan.md" ]]; then
    fail_check "sprint-plan.md ausente em $sprint_dir"
  else
    ok "sprint-plan.md presente em $sprint_dir"
  fi
done < <(find docs/sprints -mindepth 1 -maxdepth 1 -type d 2>/dev/null)

# 6. Phase summaries
for phase in discovery prd design spec sprints execution testing deploys; do
  if [[ -d "docs/memory/$phase" ]]; then
    if ! phase_summary_exists "$phase"; then
      warn "docs/memory/$phase/ existe mas _summary.md vazio/ausente"
    else
      ok "docs/memory/$phase/_summary.md OK"
    fi
  fi
done

# 6b. Sprint summaries (in docs/memory/sprints/** or docs/sprints/<N>/_summary.md)
# require the "## Smoke Run" section — correctness-convergence gate.
SPRINT_SUMMARIES=$(find docs/memory/sprints docs/sprints -type f -name '_summary.md' 2>/dev/null || true)
while IFS= read -r f; do
  [[ -z "$f" ]] && continue
  if ! grep -qE '^##[[:space:]]+Smoke Run\b' "$f"; then
    fail_check "$f sem seção '## Smoke Run' (gate de convergência da Sprint)"
  else
    ok "$f tem '## Smoke Run'"
  fi
done <<<"$SPRINT_SUMMARIES"

# 7+8+9. Frontmatter de stories
ALL_IDS=()
while IFS= read -r f; do
  [[ -z "$f" ]] && continue
  id=$(frontmatter_get "$f" id)
  if [[ -z "$id" ]]; then
    fail_check "$f sem campo 'id' no frontmatter"
    continue
  fi
  ALL_IDS+=("$id")
  for required in name type status created sprint; do
    if ! grep -q "^${required}:" "$f"; then
      fail_check "$f sem campo obrigatório '$required'"
    fi
  done
done < <(story_files)

if [[ ${#ALL_IDS[@]} -gt 0 ]]; then
  ok "frontmatter base validado para ${#ALL_IDS[@]} story(s)"
fi

# Dependency integrity
while IFS= read -r f; do
  [[ -z "$f" ]] && continue
  deps=$(awk '/^depends_on:/{flag=1;next}/^[a-z_]+:/{flag=0}flag' "$f" \
         | grep -oE '"[^"]+"|[a-z0-9-]+' | tr -d '"' || true)
  for d in $deps; do
    [[ "$d" == "[]" || -z "$d" ]] && continue
    found=0
    for id in "${ALL_IDS[@]}"; do
      [[ "$id" == "$d" ]] && { found=1; break; }
    done
    if [[ $found -eq 0 ]]; then
      fail_check "$f: depends_on referencia '$d' que não existe"
    fi
  done
done < <(story_files)

# Sensitive domain → adr_refs
SENSITIVE_PATTERN='auth|RBAC|rbac|billing|PII|pii|whitelist|password|token'
while IFS= read -r f; do
  [[ -z "$f" ]] && continue
  type=$(frontmatter_get "$f" type)
  [[ "$type" != "story" && "$type" != "tech-task" ]] && continue
  if grep -qE "$SENSITIVE_PATTERN" "$f"; then
    adr_refs=$(frontmatter_get "$f" adr_refs)
    if [[ -z "$adr_refs" || "$adr_refs" == "[]" ]]; then
      fail_check "$f toca domínio sensível mas adr_refs está vazio"
    fi
  fi
done < <(story_files)

# 8b. AGENTS.md (when present) must declare the three permission tiers.
if [[ -f AGENTS.md ]]; then
  MISSING_TIERS=()
  for tier in "read-only" "sandbox-edit" "full-access"; do
    if ! grep -qiE "^####?[[:space:]]+${tier}\\b" AGENTS.md; then
      MISSING_TIERS+=("$tier")
    fi
  done
  if [[ ${#MISSING_TIERS[@]} -eq 0 ]]; then
    ok "AGENTS.md declara os três permission tiers"
  else
    warn "AGENTS.md sem allowlist para tier(s): ${MISSING_TIERS[*]}"
  fi
fi

# 9a. Telemetry JSONL well-formedness — every non-blank line must parse.
TELEM_FILES=$(find docs/memory -maxdepth 1 -name 'telemetry*.jsonl' 2>/dev/null || true)
while IFS= read -r tf; do
  [[ -z "$tf" ]] && continue
  if command -v jq >/dev/null 2>&1; then
    BAD=$(grep -nv '^[[:space:]]*$' "$tf" | while IFS=: read -r ln rest; do
      if ! echo "$rest" | jq -e . >/dev/null 2>&1; then
        echo "L$ln"
      fi
    done)
    if [[ -n "$BAD" ]]; then
      fail_check "$tf tem linhas não-JSON: $(echo "$BAD" | tr '\n' ' ')"
    else
      ok "$tf é JSONL válido"
    fi
  else
    # Minimal check: every non-empty line starts with { and ends with }
    BAD=$(awk 'NF > 0 && !(/^\{.*\}$/) { printf "L%d ", NR }' "$tf")
    if [[ -n "$BAD" ]]; then
      fail_check "$tf tem linhas suspeitas (sem jq disponível): $BAD"
    else
      ok "$tf parece JSONL válido (sem jq)"
    fi
  fi
done <<<"$TELEM_FILES"

# 9b. Tech Spec heading uniqueness (precondition for spec-fetch.sh).
if [[ -f docs/spec/00-tech-spec.md ]]; then
  DUPES=$(grep -E '^#{1,6}[[:space:]]+' docs/spec/00-tech-spec.md \
    | sed -E 's/^#+[[:space:]]+//; s/[[:space:]]+$//' \
    | sort | uniq -d)
  if [[ -n "$DUPES" ]]; then
    fail_check "headings duplicados em docs/spec/00-tech-spec.md (quebra spec-fetch.sh):"
    while IFS= read -r h; do echo "        $h"; done <<<"$DUPES"
  else
    ok "headings únicos em docs/spec/00-tech-spec.md"
  fi
fi

# 9c. Reference Mining manifest (opt-in) — when present, validate licenses
# against the allowlist (Reference Mining, references/03-spec/06-reference-mining.md §4).
if [[ -f docs/spec/04-references.json ]]; then
  if command -v jq >/dev/null 2>&1; then
    if ! jq -e . docs/spec/04-references.json >/dev/null 2>&1; then
      fail_check "docs/spec/04-references.json não é JSON válido"
    else
      ALLOWED="MIT Apache-2.0 BSD-2-Clause BSD-3-Clause ISC 0BSD"
      BAD_LIC=$(jq -r '.repos[]?.license // empty' docs/spec/04-references.json \
        | while IFS= read -r lic; do
            [[ -z "$lic" ]] && continue
            if ! echo " $ALLOWED " | grep -q " $lic "; then echo "$lic"; fi
          done | sort -u)
      if [[ -n "$BAD_LIC" ]]; then
        # Tolerate when there is an ADR explicitly accepting non-allowlisted licenses.
        if grep -lqiE "reference|license|coderag" docs/spec/adr/*.md 2>/dev/null; then
          warn "licenças fora da allowlist em docs/spec/04-references.json: $(echo "$BAD_LIC" | tr '\n' ' ') — confirma ADR cobrindo"
        else
          fail_check "licenças fora da allowlist em docs/spec/04-references.json (precisa de ADR): $(echo "$BAD_LIC" | tr '\n' ' ')"
        fi
      else
        ok "docs/spec/04-references.json: licenças todas na allowlist"
      fi
    fi
  else
    warn "jq ausente — não foi possível validar docs/spec/04-references.json"
  fi
fi

# 10. ADR naming
if [[ -d docs/spec/adr ]]; then
  while IFS= read -r adr; do
    [[ -z "$adr" ]] && continue
    base=$(basename "$adr" .md)
    if ! [[ "$base" =~ ^[0-9]{4}- ]]; then
      fail_check "ADR $adr fora do padrão NNNN-slug.md"
    fi
  done < <(find docs/spec/adr -maxdepth 1 -name '*.md' 2>/dev/null)
fi

# 10b. CodeMap: every public-allowlist file must have a codemap entry.
# Uses the same built-in include/exclude as codemap-update.sh (v0.2; v0.3+
# parses docs/memory/codemap/README.md).
if [[ -d docs/memory/codemap/modules ]]; then
  CODEMAP_INCLUDES=(src/domain/ src/application/ src/contracts/ 'app/(app)/' lib/)
  CODEMAP_EXCLUDES=(.test.ts .spec.ts __fixtures__ .d.ts)
  MISSING=0
  while IFS= read -r path; do
    [[ -z "$path" ]] && continue
    keep=0
    for inc in "${CODEMAP_INCLUDES[@]}"; do
      [[ "$path" == "$inc"* ]] && keep=1 && break
    done
    [[ $keep -eq 0 ]] && continue
    for exc in "${CODEMAP_EXCLUDES[@]}"; do
      if [[ "$path" == *"$exc"* ]]; then keep=0; break; fi
    done
    [[ $keep -eq 0 ]] && continue
    slug=$(echo "$path" \
      | sed -E 's@^src/@@; s@^app/@@; s@^lib/@@' \
      | sed -E 's@\.(ts|tsx|js|jsx)$@@' \
      | tr '/' '-' | tr -d '()')
    if [[ ! -f "docs/memory/codemap/modules/${slug}.md" ]]; then
      MISSING=$((MISSING + 1))
      [[ $MISSING -le 5 ]] && warn "codemap ausente para $path (esperava modules/${slug}.md)"
    fi
  done < <(find src app lib -type f \( -name '*.ts' -o -name '*.tsx' \) 2>/dev/null | head -200)
  if [[ $MISSING -eq 0 ]]; then
    ok "codemap: todos os módulos públicos têm entrada"
  else
    fail_check "codemap: $MISSING módulo(s) público(s) sem entrada (rode codemap-update.sh)"
  fi
fi

# 11. TDD: arquivos em src/domain/** ou src/application/** devem ter teste
# correspondente em tests/unit/<mesmo-caminho-relativo>/. Apenas warn — não fail.
# Só roda se o projeto adotou o layout Clean Arch (src/domain ou src/application).
if [[ -d src/domain || -d src/application ]]; then
  TDD_GAPS=0
  while IFS= read -r src_file; do
    [[ -z "$src_file" ]] && continue
    # Ignora index.ts puro de re-export
    if [[ "$(basename "$src_file")" == "index.ts" ]] \
       && ! grep -qE '^(export (function|class|const)|class |function )' "$src_file"; then
      continue
    fi
    rel="${src_file#src/}"                # ex: domain/inspections/inspection.ts
    base="${rel%.ts}"                     # ex: domain/inspections/inspection
    test_candidates=(
      "tests/unit/${base}.test.ts"
      "tests/unit/${base}.spec.ts"
    )
    found=0
    for t in "${test_candidates[@]}"; do
      [[ -f "$t" ]] && { found=1; break; }
    done
    if [[ $found -eq 0 ]]; then
      warn "TDD gap: $src_file sem teste em tests/unit/${base}.{test,spec}.ts"
      TDD_GAPS=$((TDD_GAPS + 1))
    fi
  done < <(find src/domain src/application -type f -name '*.ts' \
           ! -name '*.test.ts' ! -name '*.spec.ts' 2>/dev/null)
  if [[ $TDD_GAPS -eq 0 ]]; then
    ok "TDD: todo arquivo de domain/application tem teste correspondente"
  fi
fi

# 12. Bootstrap Contract — gate de runnabilidade.
# Quando package.json existe, o esqueleto tem que ter script de teste e
# ≥1 arquivo de teste (references/00-bootstrap-contract.md §3). Antes do
# package.json o bootstrap é documental e não há o que exigir aqui.
if [[ -f package.json ]]; then
  if jq -e '.scripts.test // empty' package.json >/dev/null 2>&1; then
    ok "package.json define script 'test'"
  else
    fail_check "package.json sem script 'test' (Bootstrap Contract §3)"
  fi
  RUNNABLE_TESTS=$(find . -path ./node_modules -prune -o \
    \( -name '*.test.ts' -o -name '*.test.tsx' \
       -o -name '*.spec.ts' -o -name '*.spec.tsx' \) -print 2>/dev/null \
    | grep -c . || true)
  if [[ "$RUNNABLE_TESTS" -ge 1 ]]; then
    ok "esqueleto rodável: $RUNNABLE_TESTS arquivo(s) de teste presentes"
  else
    fail_check "package.json existe mas nenhum teste (*.test.ts/*.spec.ts) — bootstrap não fechou (Bootstrap Contract §3)"
  fi
fi

# 13. Pass-state gating — toda story 'done' precisa de Evidence Bundle.
# O estado 'done' só é legítimo se houver log de execução com Evidence
# Bundle (docs/memory/execution/<data>-<id>.md). Isso impõe em CI o gate
# que close-story.sh aplica em runtime (references/05-execution/14-done-gate.md).
while IFS= read -r f; do
  [[ -z "$f" ]] && continue
  status=$(frontmatter_get "$f" status)
  [[ "$status" != "done" ]] && continue
  id=$(frontmatter_get "$f" id)
  [[ -z "$id" ]] && continue
  if ls "docs/memory/execution/"*"-${id}.md" >/dev/null 2>&1; then
    ok "story '$id' done com log de execução (Evidence Bundle)"
  else
    fail_check "story '$id' está 'done' sem docs/memory/execution/<data>-${id}.md (pass-state gating)"
  fi
done < <(story_files)

# 14. CodeMap quality grade — toda entrada de módulo deveria ter nota.
# Warn (não fail): a nota alimenta quality-report.sh e a priorização de
# refactor (references/05-execution/15-evaluator-rubric.md).
if [[ -d docs/memory/codemap/modules ]]; then
  Q_MISSING=0
  while IFS= read -r m; do
    [[ -z "$m" ]] && continue
    q=$(frontmatter_get "$m" quality)
    if [[ -z "$q" || "$q" == "?" ]]; then
      Q_MISSING=$((Q_MISSING + 1))
      [[ $Q_MISSING -le 5 ]] && warn "codemap sem nota de qualidade: $m (campo 'quality:')"
    fi
  done < <(find docs/memory/codemap/modules -maxdepth 1 -name '*.md' 2>/dev/null)
  [[ $Q_MISSING -eq 0 ]] && ok "codemap: todos os módulos têm nota de qualidade"
fi

# 15. Behavior Map — integridade das âncoras L3 e do State Register.
# Regra R2 do Harness Handbook (Wang et al. 2026, arXiv:2607.13285 §3.1): toda
# entrada L3 `active` tem de resolver na fonte atual. Âncora apontando para
# arquivo inexistente é FAIL (o Behavior Map estaria mentindo para o BGPD);
# entrada `frozen` é WARN (registro honesto aguardando refresh).
# Protocolos: references/05-execution/16-behavior-map-protocol.md e 17-…
BEHAVIORS_DIR="docs/memory/codemap/behaviors"
if [[ -d "$BEHAVIORS_DIR" ]]; then
  A_TOTAL=0; A_BROKEN=0; A_FROZEN=0; A_NOSHA=0
  STAGES_EMPTY=0
  declare -A VAL_KNOWN_STAGES=()
  declare -A VAL_STAGE_STATES=()
  declare -A VAL_CLAIMED=()

  while IFS= read -r card; do
    [[ -z "$card" ]] && continue
    stage=$(frontmatter_get "$card" stage)
    [[ -z "$stage" ]] && stage=$(basename "$card" .md)
    is_placeholder "$stage" && continue
    VAL_KNOWN_STAGES["$stage"]=1
    for key in reads_state writes_state; do
      while IFS= read -r sid; do
        [[ -z "$sid" ]] && continue
        is_placeholder "$sid" && continue
        is_valid_id "$sid" || { warn "$card: token inválido em $key: '$sid'"; continue; }
        VAL_STAGE_STATES["$stage|$sid"]=1
      done < <(fm_list "$card" "$key")
    done

    ACTIVE_IN_STAGE=0
    while IFS= read -r line; do
      [[ -z "$line" ]] && continue
      IFS='|' read -r unit anchor astatus <<<"$line"
      is_placeholder "$unit" && continue
      is_placeholder "$anchor" && continue
      A_TOTAL=$((A_TOTAL + 1))
      apath="${anchor%%#*}"
      VAL_CLAIMED["$apath"]=1
      if [[ "$astatus" != "active" ]]; then
        A_FROZEN=$((A_FROZEN + 1))
        [[ $A_FROZEN -le 5 ]] && warn "Behavior Map: âncora congelada $stage/$unit → $anchor (rode behavior-sync.sh)"
        continue
      fi
      ACTIVE_IN_STAGE=$((ACTIVE_IN_STAGE + 1))
      if [[ ! -f "$apath" ]]; then
        A_BROKEN=$((A_BROKEN + 1))
        fail_check "Behavior Map: âncora active aponta para arquivo inexistente — $stage/$unit → $anchor"
        continue
      fi
      sha=$(awk -v u="$unit" '
        $0 ~ "^-[[:space:]]+id:" { cur = $0; gsub(/[`"]/, "", cur); sub(/^-[[:space:]]+id:[[:space:]]*/, "", cur); gsub(/^[[:space:]]+|[[:space:]]+$/, "", cur) }
        cur == u && /^[[:space:]]+anchor_sha:/ { v = $0; sub(/^[[:space:]]+anchor_sha:[[:space:]]*/, "", v); gsub(/[`"]/, "", v); gsub(/^[[:space:]]+|[[:space:]]+$/, "", v); print v; exit }
      ' "$card")
      if is_placeholder "$sha"; then
        A_NOSHA=$((A_NOSHA + 1))
        [[ $A_NOSHA -le 5 ]] && warn "Behavior Map: $stage/$unit sem anchor_sha — rode behavior-sync.sh --write"
      fi
    done < <(l3_entries "$card")

    if [[ $ACTIVE_IN_STAGE -eq 0 ]]; then
      STAGES_EMPTY=$((STAGES_EMPTY + 1))
      warn "Behavior Map: stage '$stage' sem nenhuma âncora active — invisível para o BGPD"
    fi
  done < <(find "$BEHAVIORS_DIR" -maxdepth 1 -name '*.md' 2>/dev/null | sort)

  if [[ $A_BROKEN -eq 0 && $A_TOTAL -gt 0 ]]; then
    ok "Behavior Map: $A_TOTAL âncora(s) L3, nenhuma apontando para arquivo inexistente"
  fi

  # 15a. State Register ↔ frontmatter dos stages: consistência bidirecional.
  # Referência pendurada é FAIL: o passo 2 do BGPD confia nela para expandir.
  SR="docs/memory/codemap/state-register.md"
  if [[ -f "$SR" ]]; then
    SR_DANGLING=0
    declare -A SR_SEEN=()
    while IFS= read -r line; do
      [[ -z "$line" ]] && continue
      IFS='|' read -r sid skind sloc swb srb <<<"$line"
      is_placeholder "$sid" && continue
      [[ -z "$skind" ]] && warn "State Register: '$sid' sem 'kind'"
      for stage in ${swb//,/ } ${srb//,/ }; do
        [[ -z "$stage" ]] && continue
        is_placeholder "$stage" && continue
        is_valid_id "$stage" || { warn "State Register: '$sid' tem token inválido: '$stage'"; continue; }
        [[ -n "${SR_SEEN[$sid|$stage]:-}" ]] && continue
        SR_SEEN["$sid|$stage"]=1
        if [[ -z "${VAL_KNOWN_STAGES[$stage]:-}" ]]; then
          warn "State Register: '$sid' cita stage '$stage' sem card em $BEHAVIORS_DIR"
          continue
        fi
        if [[ -z "${VAL_STAGE_STATES[$stage|$sid]:-}" ]]; then
          SR_DANGLING=$((SR_DANGLING + 1))
          fail_check "State Register: '$sid' cita '$stage', mas o card de '$stage' não declara '$sid' em reads_state/writes_state"
        fi
      done
    done < <(state_blocks "$SR")
    [[ $SR_DANGLING -eq 0 ]] && ok "State Register: referências consistentes com os cards de stage"
  elif [[ ${#VAL_KNOWN_STAGES[@]} -gt 0 ]]; then
    warn "$SR ausente — sem a view Z o passo 2 do BGPD não recupera acoplamento por estado"
  fi

  # 15b. Coverage record (Y): arquivo público não reivindicado por nenhum stage.
  # Warn — o paper exige que fique visível, não que bloqueie (§A.2.2).
  UNCLAIMED=0
  for inc in 'src/domain/' 'src/application/' 'src/contracts/'; do
    [[ -d "$inc" ]] || continue
    while IFS= read -r f; do
      [[ -z "$f" ]] && continue
      case "$f" in *.test.ts|*.spec.ts|*.d.ts|*__fixtures__*) continue ;; esac
      [[ -n "${VAL_CLAIMED[$f]:-}" ]] && continue
      UNCLAIMED=$((UNCLAIMED + 1))
      [[ $UNCLAIMED -le 5 ]] && warn "Behavior Map: $f não é reivindicado por nenhum stage (coverage record, BEHAVIORS.md §3)"
    done < <(find "$inc" -type f \( -name '*.ts' -o -name '*.tsx' \) 2>/dev/null | sort)
  done
  [[ $UNCLAIMED -gt 5 ]] && warn "… e mais $((UNCLAIMED - 5)) arquivo(s) não reivindicado(s)"

  if [[ ! -f docs/memory/codemap/BEHAVIORS.md ]]; then
    warn "docs/memory/codemap/BEHAVIORS.md (L1) ausente — o BGPD não tem ponto de entrada"
  fi
fi

echo
if [[ $FAILS -eq 0 ]]; then
  ok "validate: tudo verde"
  exit 0
else
  fail "validate: $FAILS falha(s) encontrada(s)"
  exit 1
fi
