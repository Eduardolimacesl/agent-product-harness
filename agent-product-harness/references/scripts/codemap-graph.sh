#!/usr/bin/env bash
# codemap-graph.sh — regenerate docs/memory/codemap/graph.json.
#
# Schema v2 (multicamada). O grafo deixou de ser só o índice de imports
# entre módulos e passou a carregar as três camadas do Harness Handbook
# (Wang et al. 2026, arXiv:2607.13285):
#
#   nós    kind = module   ← docs/memory/codemap/modules/*.md
#          kind = behavior ← docs/memory/codemap/behaviors/*.md   (stage L2)
#          kind = state    ← docs/memory/codemap/state-register.md (view Z)
#          kind = file     ← path de âncora L3 sem entrada de módulo
#
#   arestas kind = imports            module   → module   (v1, preservado)
#           kind = implements         behavior → module|file  (âncora L3)
#           kind = writes             behavior → state
#           kind = reads              behavior → state
#           kind = couples_via_state  behavior ↔ behavior (fecho por Z)
#
# `couples_via_state` é o que o grafo de imports não consegue expressar:
# um valor escrito num stage e lido vários stages depois. É a aresta que o
# passo 2 do BGPD percorre (references/05-execution/17-state-register-protocol.md).
#
# Compatibilidade retroativa: nós de módulo continuam expondo o campo
# "module", então consumidores v1 seguem funcionando.
#
# Determinístico — não invoca LLM.
#
# Usage:
#   codemap-graph.sh

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=_lib.sh
source "$SCRIPT_DIR/_lib.sh"

ROOT="$(repo_root)" || exit 1
cd "$ROOT"

CODEMAP_DIR="docs/memory/codemap"
MODULES_DIR="$CODEMAP_DIR/modules"
BEHAVIORS_DIR="$CODEMAP_DIR/behaviors"
STATE_REGISTER="$CODEMAP_DIR/state-register.md"
OUT="$CODEMAP_DIR/graph.json"

if [[ ! -d "$MODULES_DIR" ]]; then
  fail "$MODULES_DIR não existe — rode codemap-update.sh primeiro"
  exit 1
fi

NOW=$(now)

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
# path_to_slug, is_placeholder, fm_list, l3_entries e state_blocks vivem em
# _lib.sh — compartilhados com behavior-localize.sh e behavior-sync.sh.

jsonq() {
  local s="$1"
  s="${s//\\/\\\\}"
  s="${s//\"/\\\"}"
  printf '"%s"' "$s"
}

# ---------------------------------------------------------------------------
# Camada 1 — módulos (v1)
# ---------------------------------------------------------------------------

declare -a MOD_NODES=()
declare -A SLUGS=()

while IFS= read -r f; do
  [[ -z "$f" ]] && continue
  slug=$(basename "$f" .md)
  [[ "$slug" == "_archive" ]] && continue
  status=$(frontmatter_get "$f" status)
  [[ -z "$status" ]] && status="active"
  MOD_NODES+=("$slug|$status|$f")
  SLUGS["$slug"]=1
done < <(find "$MODULES_DIR" -maxdepth 1 -name '*.md' 2>/dev/null | sort)

declare -a EDGES=()

for entry in ${MOD_NODES[@]+"${MOD_NODES[@]}"}; do
  IFS='|' read -r from status file <<<"$entry"
  in_imports=0
  while IFS= read -r line; do
    if [[ "$line" =~ ^###[[:space:]]+Imports ]]; then
      in_imports=1
      continue
    fi
    if [[ $in_imports -eq 1 && "$line" =~ ^###[[:space:]] ]]; then
      in_imports=0
    fi
    if [[ $in_imports -eq 1 && "$line" =~ ^-[[:space:]]+\`([^\`]+)\`[[:space:]]+—[[:space:]]+usa:[[:space:]]+(.*)$ ]]; then
      dep_path="${BASH_REMATCH[1]}"
      symbols="${BASH_REMATCH[2]}"
      # Arestas externas (npm:) não entram — só intra-repo com as duas
      # pontas mapeadas no codemap.
      [[ "$dep_path" == npm:* ]] && continue
      dep_slug=$(path_to_slug "$dep_path")
      if [[ -n "${SLUGS[$dep_slug]:-}" ]]; then
        EDGES+=("module|$from|module|$dep_slug|imports|$symbols|")
      fi
    fi
  done < "$file"
done

# ---------------------------------------------------------------------------
# Camada 2 — behaviors (stages L2 + âncoras L3)
# ---------------------------------------------------------------------------

declare -a BEH_NODES=()
declare -A KNOWN_STAGES=()
declare -a FILE_NODES=()
declare -A FILE_SEEN=()
# STATE_STAGES[<state-id>] = lista de stages (espaço-separada) que tocam o estado
declare -A STATE_STAGES=()

if [[ -d "$BEHAVIORS_DIR" ]]; then
  while IFS= read -r f; do
    [[ -z "$f" ]] && continue
    stage=$(frontmatter_get "$f" stage)
    [[ -z "$stage" ]] && stage=$(basename "$f" .md)
    is_placeholder "$stage" && continue
    bstatus=$(frontmatter_get "$f" status)
    [[ -z "$bstatus" ]] && bstatus="active"
    border=$(frontmatter_get "$f" order)
    BEH_NODES+=("$stage|$bstatus|$border")
    KNOWN_STAGES["$stage"]=1

    # arestas reads / writes
    for key in reads_state writes_state; do
      kind="reads"; [[ "$key" == "writes_state" ]] && kind="writes"
      while IFS= read -r sid; do
        [[ -z "$sid" ]] && continue
        is_placeholder "$sid" && continue
        is_valid_id "$sid" || { warn "$f: token inválido em $key: '$sid'"; continue; }
        EDGES+=("behavior|$stage|state|$sid|$kind||")
        STATE_STAGES["$sid"]="${STATE_STAGES[$sid]:-} $stage"
      done < <(fm_list "$f" "$key")
    done

    # arestas implements (âncoras L3)
    while IFS= read -r line; do
      [[ -z "$line" ]] && continue
      IFS='|' read -r unit anchor astatus <<<"$line"
      is_placeholder "$unit" && continue
      is_placeholder "$anchor" && continue
      apath="${anchor%%#*}"
      asym="${anchor#*#}"
      [[ "$asym" == "$anchor" ]] && asym=""
      target_kind="module"
      target=$(path_to_slug "$apath")
      if [[ -z "${SLUGS[$target]:-}" ]]; then
        # Âncora sem entrada de módulo: registra como nó de arquivo em vez
        # de forçar num módulo inexistente (coverage record, não chute).
        target_kind="file"
        target="$apath"
        if [[ -z "${FILE_SEEN[$apath]:-}" ]]; then
          FILE_SEEN["$apath"]=1
          FILE_NODES+=("$apath")
        fi
      fi
      EDGES+=("behavior|$stage|$target_kind|$target|implements|$asym|$unit:$astatus")
    done < <(l3_entries "$f")
  done < <(find "$BEHAVIORS_DIR" -maxdepth 1 -name '*.md' 2>/dev/null | sort)
fi

# ---------------------------------------------------------------------------
# Camada 3 — state register (view Z) + fecho couples_via_state
# ---------------------------------------------------------------------------

declare -a STATE_NODES=()

if [[ -f "$STATE_REGISTER" ]]; then
  while IFS= read -r line; do
    [[ -z "$line" ]] && continue
    IFS='|' read -r sid skind sloc swb srb <<<"$line"
    is_placeholder "$sid" && continue
    STATE_NODES+=("$sid|$skind|$sloc")
    for stage in ${swb//,/ } ${srb//,/ }; do
      [[ -z "$stage" ]] && continue
      is_placeholder "$stage" && continue
      is_valid_id "$stage" || { warn "State Register: '$sid' tem token inválido em written_by/read_by: '$stage'"; continue; }
      STATE_STAGES["$sid"]="${STATE_STAGES[$sid]:-} $stage"
    done
  done < <(state_blocks "$STATE_REGISTER")
fi

# Stage citado pelo State Register sem card em behaviors/: entra no grafo como
# nó `unmapped` em vez de virar ponta pendurada. O paper (§A.2.2) é explícito —
# atribuição a stage desconhecido fica **visível** no coverage record, não é
# forçada no stage mais próximo.
declare -a UNMAPPED_STAGES=()
if [[ ${#STATE_STAGES[@]} -gt 0 ]]; then
  declare -A UNMAPPED_SEEN=()
  for sid in "${!STATE_STAGES[@]}"; do
    for stage in ${STATE_STAGES[$sid]}; do
      [[ -n "${KNOWN_STAGES[$stage]:-}" ]] && continue
      [[ -n "${UNMAPPED_SEEN[$stage]:-}" ]] && continue
      UNMAPPED_SEEN["$stage"]=1
      UNMAPPED_STAGES+=("$stage")
    done
  done
fi

# Fecho: para cada estado, todo par distinto de stages que o tocam fica
# acoplado. Aresta não direcionada, emitida uma vez por par ordenado
# lexicograficamente.
declare -A COUPLE_SEEN=()
if [[ ${#STATE_STAGES[@]} -gt 0 ]]; then
  for sid in "${!STATE_STAGES[@]}"; do
    # deduplica stages do estado
    declare -A seen=()
    uniq_stages=()
    for stage in ${STATE_STAGES[$sid]}; do
      [[ -n "${seen[$stage]:-}" ]] && continue
      seen["$stage"]=1
      uniq_stages+=("$stage")
    done
    unset seen
    n=${#uniq_stages[@]}
    for ((i = 0; i < n; i++)); do
      for ((j = i + 1; j < n; j++)); do
        a="${uniq_stages[$i]}"; b="${uniq_stages[$j]}"
        if [[ "$a" > "$b" ]]; then t="$a"; a="$b"; b="$t"; fi
        key="$a|$b|$sid"
        [[ -n "${COUPLE_SEEN[$key]:-}" ]] && continue
        COUPLE_SEEN["$key"]=1
        EDGES+=("behavior|$a|behavior|$b|couples_via_state|$sid|")
      done
    done
  done
fi

# ---------------------------------------------------------------------------
# Emissão
# ---------------------------------------------------------------------------

N_NODES=$(( ${#MOD_NODES[@]} + ${#BEH_NODES[@]} + ${#STATE_NODES[@]} + ${#FILE_NODES[@]} + ${#UNMAPPED_STAGES[@]} ))

{
  echo "{"
  printf '  "$schema": "https://agent-product-harness.dev/schemas/codemap-graph-v2.json",\n'
  printf '  "version": 2,\n'
  printf '  "generated_at": %s,\n' "$(jsonq "$NOW")"
  printf '  "nodes": ['
  first=1
  emit_sep() { [[ $first -eq 0 ]] && printf ','; first=0; }
  for entry in ${MOD_NODES[@]+"${MOD_NODES[@]}"}; do
    IFS='|' read -r slug status file <<<"$entry"
    emit_sep
    # "module" preservado para consumidores do schema v1.
    printf '\n    { "kind": "module", "id": %s, "module": %s, "status": %s }' \
      "$(jsonq "$slug")" "$(jsonq "$slug")" "$(jsonq "$status")"
  done
  for entry in ${BEH_NODES[@]+"${BEH_NODES[@]}"}; do
    IFS='|' read -r stage status border <<<"$entry"
    emit_sep
    printf '\n    { "kind": "behavior", "id": %s, "status": %s, "order": %s }' \
      "$(jsonq "$stage")" "$(jsonq "$status")" "$(jsonq "$border")"
  done
  for stage in ${UNMAPPED_STAGES[@]+"${UNMAPPED_STAGES[@]}"}; do
    emit_sep
    printf '\n    { "kind": "behavior", "id": %s, "status": "unmapped" }' "$(jsonq "$stage")"
  done
  for entry in ${STATE_NODES[@]+"${STATE_NODES[@]}"}; do
    IFS='|' read -r sid skind sloc <<<"$entry"
    emit_sep
    printf '\n    { "kind": "state", "id": %s, "state_kind": %s, "locator": %s }' \
      "$(jsonq "$sid")" "$(jsonq "$skind")" "$(jsonq "$sloc")"
  done
  for p in ${FILE_NODES[@]+"${FILE_NODES[@]}"}; do
    emit_sep
    printf '\n    { "kind": "file", "id": %s, "unmapped_module": true }' "$(jsonq "$p")"
  done
  if [[ $N_NODES -gt 0 ]]; then printf '\n  '; fi
  echo "],"
  printf '  "edges": ['
  first=1
  for edge in ${EDGES[@]+"${EDGES[@]}"}; do
    IFS='|' read -r fkind from tkind to ekind syms unit <<<"$edge"
    emit_sep
    printf '\n    { "kind": %s, "from": %s, "from_kind": %s, "to": %s, "to_kind": %s' \
      "$(jsonq "$ekind")" "$(jsonq "$from")" "$(jsonq "$fkind")" \
      "$(jsonq "$to")" "$(jsonq "$tkind")"
    [[ -n "$syms" ]] && printf ', "symbols": %s' "$(jsonq "$syms")"
    if [[ -n "$unit" ]]; then
      printf ', "unit": %s, "anchor_status": %s' \
        "$(jsonq "${unit%%:*}")" "$(jsonq "${unit#*:}")"
    fi
    printf ' }'
  done
  if [[ ${#EDGES[@]} -gt 0 ]]; then printf '\n  '; fi
  echo "]"
  echo "}"
} > "$OUT"

ok "graph.json v2 regenerado: $OUT"
info "nós: ${#MOD_NODES[@]} module, ${#BEH_NODES[@]} behavior, ${#STATE_NODES[@]} state, ${#FILE_NODES[@]} file (sem entrada de módulo)"
info "arestas: ${#EDGES[@]} (imports + implements + reads/writes + couples_via_state)"

if [[ ${#UNMAPPED_STAGES[@]} -gt 0 ]]; then
  warn "stages citados no State Register sem card em $BEHAVIORS_DIR (${#UNMAPPED_STAGES[@]}):"
  for s in "${UNMAPPED_STAGES[@]}"; do warn "  · $s"; done
  warn "  crie o card ou corrija o State Register — coverage record em BEHAVIORS.md §3"
fi

if [[ ${#BEH_NODES[@]} -eq 0 ]]; then
  warn "nenhum stage em $BEHAVIORS_DIR — o BGPD (Gate 0) não tem por onde começar"
  warn "  seed inicial: references/05-execution/16-behavior-map-protocol.md §4.1"
fi
