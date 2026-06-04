#!/usr/bin/env bash
# quality-report.sh — snapshot de qualidade dos módulos do CodeMap.
#
# Lê o frontmatter 'quality:' de docs/memory/codemap/modules/*.md e imprime
# a distribuição (A/B/C/D/?) e a lista ordenada do pior para o melhor.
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

declare -A COUNT=( [A]=0 [B]=0 [C]=0 [D]=0 ["?"]=0 )
ROWS=()

while IFS= read -r f; do
  [[ -z "$f" ]] && continue
  slug=$(basename "$f" .md)
  q=$(frontmatter_get "$f" quality)
  [[ -z "$q" ]] && q="?"
  case "$q" in A|B|C|D) ;; *) q="?" ;; esac
  COUNT["$q"]=$(( ${COUNT["$q"]} + 1 ))
  why=$(frontmatter_get "$f" quality_rationale)
  ROWS+=("$(rank "$q")|$q|$slug|$why")
done < <(find "$MODULES_DIR" -maxdepth 1 -name '*.md' 2>/dev/null | sort)

if [[ ${#ROWS[@]} -eq 0 ]]; then
  warn "nenhum módulo em $MODULES_DIR"
  exit 0
fi

echo "Quality snapshot — $MODULES_DIR/"
printf "  A: %d   B: %d   C: %d   D: %d   ?: %d\n" \
  "${COUNT[A]}" "${COUNT[B]}" "${COUNT[C]}" "${COUNT[D]}" "${COUNT["?"]}"
echo "Pior → melhor:"

# ordena por rank asc (D primeiro), depois por slug
while IFS='|' read -r _rank q slug why; do
  if [[ -n "$why" ]]; then
    printf "  [%s] %-32s (%s)\n" "$q" "$slug" "$why"
  else
    printf "  [%s] %-32s\n" "$q" "$slug"
  fi
done < <(printf '%s\n' "${ROWS[@]}" | sort -t'|' -k1,1n -k3,3)

# Aviso acionável se há módulos fracos.
WEAK=$(( ${COUNT[D]} + ${COUNT[C]} ))
if [[ $WEAK -gt 0 ]]; then
  echo
  info "$WEAK módulo(s) em C/D — candidatos a refactor na próxima sprint."
fi
