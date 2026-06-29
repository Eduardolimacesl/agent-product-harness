#!/usr/bin/env bash
# quality-report.sh — snapshot de qualidade dos módulos do CodeMap.
#
# Imprime dois blocos:
#   1. Worst-dimension snapshot — frontmatter 'quality:' (A/B/C/D/?), lista
#      pior→melhor (sinal de alarme rápido).
#   2. Pareto frontier — sobre 'quality_dims:' completo, lista módulos
#      não-dominados (trade-off honesto entre eixos competidores;
#      Lee et al. 2026, Meta-Harness §3, Figura 3).
#
# Instrumento de priorização do Evaluator Rubric
# (references/05-execution/15-evaluator-rubric.md). Determinístico, sem LLM.
#
# Uso:
#   quality-report.sh
#
# Saídas:
#   0  sempre (relatório informativo). Sai 1 só se o codemap não existe.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=_lib.sh
source "$SCRIPT_DIR/_lib.sh"

ROOT="$(repo_root)" || exit 1
cd "$ROOT"

MODULES_DIR="docs/memory/codemap/modules"
if [[ ! -d "$MODULES_DIR" ]]; then
  fail "$MODULES_DIR não existe — rode codemap-update.sh primeiro"
  exit 1
fi

# rank de uma nota: D=0 (pior) .. A=3, ?=9 (não avaliado, vai pro fim)
rank() {
  case "$1" in
    D) echo 0 ;; C) echo 1 ;; B) echo 2 ;; A) echo 3 ;; *) echo 9 ;;
  esac
}

# Dimensões do quality_dims, na ordem canônica.
DIM_KEYS=(correction architecture coverage agent_readability stability simplicity context_cost)

# read_dim <file> <dim> :: imprime A|B|C|D|? do subcampo de quality_dims.
# Aceita indentação de 2 ou 4 espaços. Devolve ? quando ausente.
read_dim() {
  local file="$1"
  local dim="$2"
  awk -v k="$dim" '
    BEGIN { infm=0; inqd=0 }
    /^---$/ { infm = !infm; next }
    !infm { next }
    /^quality_dims:/ { inqd=1; next }
    inqd && /^[^[:space:]]/ { inqd=0 }
    inqd && $1 == k":" {
      sub(/^[[:space:]]*[^:]+:[[:space:]]*/, "")
      print
      exit
    }
  ' "$file"
}

# dims_rank <file> :: imprime "r1 r2 r3 r4 r5 r6 r7" (rank por dimensão,
# 9 quando ausente). Se qualquer dimensão = 9, módulo fica fora do Pareto.
dims_rank() {
  local file="$1"
  local dim val out=""
  for dim in "${DIM_KEYS[@]}"; do
    val="$(read_dim "$file" "$dim")"
    case "$val" in A|B|C|D) ;; *) val="?" ;; esac
    out+="$(rank "$val") "
  done
  echo "${out% }"
}

# dominates "ra rb rc..." "ra rb rc..." :: 0 se A domina B.
# A domina B sse A[d] >= B[d] para todo d e A[d] > B[d] para algum d.
dominates() {
  local -a a=( $1 ) b=( $2 )
  local i strict=0
  for ((i=0; i<${#a[@]}; i++)); do
    (( a[i] < b[i] )) && return 1
    (( a[i] > b[i] )) && strict=1
  done
  (( strict == 1 ))
}

declare -A COUNT=( [A]=0 [B]=0 [C]=0 [D]=0 ["?"]=0 )
ROWS=()
PARETO_NAMES=()
PARETO_DIMS=()
EXCLUDED=()  # módulos sem quality_dims completo

while IFS= read -r f; do
  [[ -z "$f" ]] && continue
  slug=$(basename "$f" .md)
  q=$(frontmatter_get "$f" quality)
  [[ -z "$q" ]] && q="?"
  case "$q" in A|B|C|D) ;; *) q="?" ;; esac
  COUNT["$q"]=$(( ${COUNT["$q"]} + 1 ))
  why=$(frontmatter_get "$f" quality_rationale)
  ROWS+=("$(rank "$q")|$q|$slug|$why")

  dr="$(dims_rank "$f")"
  if [[ "$dr" == *"9"* ]]; then
    EXCLUDED+=("$slug")
  else
    PARETO_NAMES+=("$slug")
    PARETO_DIMS+=("$dr")
  fi
done < <(find "$MODULES_DIR" -maxdepth 1 -name '*.md' 2>/dev/null | sort)

if [[ ${#ROWS[@]} -eq 0 ]]; then
  warn "nenhum módulo em $MODULES_DIR"
  exit 0
fi

# ---- Bloco 1: worst-dimension snapshot ------------------------------------
echo "Quality snapshot — $MODULES_DIR/"
printf "  A: %d   B: %d   C: %d   D: %d   ?: %d\n" \
  "${COUNT[A]}" "${COUNT[B]}" "${COUNT[C]}" "${COUNT[D]}" "${COUNT["?"]}"
echo "Pior → melhor:"
while IFS='|' read -r _rank q slug why; do
  if [[ -n "$why" ]]; then
    printf "  [%s] %-32s (%s)\n" "$q" "$slug" "$why"
  else
    printf "  [%s] %-32s\n" "$q" "$slug"
  fi
done < <(printf '%s\n' "${ROWS[@]}" | sort -t'|' -k1,1n -k3,3)

WEAK=$(( ${COUNT[D]} + ${COUNT[C]} ))
if [[ $WEAK -gt 0 ]]; then
  echo
  info "$WEAK módulo(s) em C/D — candidatos a refactor na próxima sprint."
fi

# ---- Bloco 2: Pareto frontier --------------------------------------------
echo
N=${#PARETO_NAMES[@]}
if [[ $N -eq 0 ]]; then
  info "Pareto frontier: nenhum módulo com quality_dims completo — preencha o frontmatter para habilitar (ver 15-evaluator-rubric.md §2.1)."
else
  # Para cada módulo, descobrir se é dominado por algum outro.
  declare -a STATUS
  declare -a DOMINATOR
  for ((i=0; i<N; i++)); do
    STATUS[i]="frontier"
    DOMINATOR[i]=""
    for ((j=0; j<N; j++)); do
      (( i == j )) && continue
      if dominates "${PARETO_DIMS[j]}" "${PARETO_DIMS[i]}"; then
        STATUS[i]="dominated"
        DOMINATOR[i]="${PARETO_NAMES[j]}"
        break
      fi
    done
  done

  FRONT=0
  for ((i=0; i<N; i++)); do
    [[ "${STATUS[i]}" == "frontier" ]] && FRONT=$(( FRONT + 1 ))
  done

  echo "Pareto frontier (quality_dims; $N módulo(s) avaliado(s)):"
  # Imprime frontier primeiro
  for ((i=0; i<N; i++)); do
    if [[ "${STATUS[i]}" == "frontier" ]]; then
      printf "  ★ %-32s (%s)\n" "${PARETO_NAMES[i]}" "${PARETO_DIMS[i]}"
    fi
  done
  # Depois dominados
  for ((i=0; i<N; i++)); do
    if [[ "${STATUS[i]}" == "dominated" ]]; then
      printf "  · %-32s dominated by %s\n" "${PARETO_NAMES[i]}" "${DOMINATOR[i]}"
    fi
  done
  echo
  info "Pareto: $FRONT módulo(s) na fronteira / $N avaliado(s)."
fi

if (( ${#EXCLUDED[@]} > 0 )); then
  echo
  warn "${#EXCLUDED[@]} módulo(s) sem quality_dims completo (fora do Pareto):"
  for slug in "${EXCLUDED[@]}"; do
    printf "  ? %s\n" "$slug"
  done
fi
