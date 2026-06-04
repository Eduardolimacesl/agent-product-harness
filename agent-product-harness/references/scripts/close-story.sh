#!/usr/bin/env bash
# close-story.sh <sprint-N> <story-id> — única porta para status: done.
#
# Pass-state gating (references/05-execution/14-done-gate.md): uma story só
# transita para 'done' quando os gates objetivos passam. O agente não
# edita 'status: done' à mão — este script edita, e só se tudo verde.
#
# Faz, em ordem:
#   1. valida que a story existe e tem Evidence Bundle (log de execução).
#   2. roda typecheck → lint → test:unit (gates objetivos).
#   3. roda validate.sh.
#   4. só se tudo verde: status: done + updated + progress.sh + telemetria.
#
# Uso:
#   close-story.sh <sprint-N> <story-id> [--no-tests]
#
# --no-tests pula a execução de pnpm (use só quando o runner roda em CI
# separado); o Evidence Bundle e validate.sh continuam exigidos.
#
# Saídas:
#   0  story fechada (done).
#   1  algum gate vermelho — frontmatter NÃO tocado.
#   2  uso inválido / pré-condição ausente.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=_lib.sh
source "$SCRIPT_DIR/_lib.sh"
# shellcheck source=_safety.sh
source "$SCRIPT_DIR/_safety.sh"

SPRINT=""; STORY=""; RUN_TESTS=1
while [[ $# -gt 0 ]]; do
  case "$1" in
    --no-tests) RUN_TESTS=0; shift ;;
    -h|--help) sed -n '2,22p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *)
      if [[ -z "$SPRINT" ]]; then SPRINT="$1"; shift
      elif [[ -z "$STORY" ]]; then STORY="$1"; shift
      else echo "ERRO: arg extra: $1" >&2; exit 2; fi ;;
  esac
done

if [[ -z "$SPRINT" || -z "$STORY" ]]; then
  fail "uso: close-story.sh <sprint-N> <story-id> [--no-tests]"
  exit 2
fi

ROOT="$(repo_root)" || exit 1
cd "$ROOT"

STORY_FILE="docs/sprints/$SPRINT/$STORY.md"
if [[ ! -f "$STORY_FILE" ]]; then
  fail "story não encontrada: $STORY_FILE"
  exit 2
fi

# Helper: emite gate_failed na telemetria (best-effort, não bloqueia).
emit_gate_failed() {
  local gate="$1"
  bash "$SCRIPT_DIR/telemetry-append.sh" \
    --event gate_failed --story "$STORY" --phase execution \
    --data "{\"gate\":\"$gate\",\"origin\":\"close-story\"}" >/dev/null 2>&1 || true
}

FAILS=0

# 1. Evidence Bundle obrigatório.
if ls "docs/memory/execution/"*"-${STORY}.md" >/dev/null 2>&1; then
  ok "Evidence Bundle presente (docs/memory/execution/*-${STORY}.md)"
else
  fail "sem Evidence Bundle: docs/memory/execution/<data>-${STORY}.md ausente"
  info "  escreva o Final Artifact antes de fechar (06b-final-artifact-template.md)"
  emit_gate_failed "evidence_bundle"
  exit 1
fi

# 2. Gates objetivos.
run_gate() {
  local name="$1"; shift
  if "$@" >/tmp/aph-gate-"$name".log 2>&1; then
    ok "gate '$name' verde"
  else
    fail "gate '$name' vermelho — ver /tmp/aph-gate-$name.log"
    emit_gate_failed "$name"
    FAILS=$((FAILS + 1))
  fi
}

if [[ $RUN_TESTS -eq 1 ]]; then
  if command -v pnpm >/dev/null 2>&1 && [[ -f package.json ]]; then
    pnpm_has() { jq -e --arg s "$1" '.scripts[$s] // empty' package.json >/dev/null 2>&1; }
    pnpm_has typecheck && run_gate typecheck pnpm typecheck || warn "sem script typecheck — pulado"
    pnpm_has lint      && run_gate lint      pnpm lint      || warn "sem script lint — pulado"
    if pnpm_has test:unit; then
      run_gate test pnpm test:unit
    elif pnpm_has test; then
      run_gate test pnpm test
    else
      fail "package.json sem script de teste (test:unit/test)"
      FAILS=$((FAILS + 1))
    fi
  else
    warn "pnpm/package.json ausente — pulando gates de código (bootstrap documental?)"
  fi
else
  info "--no-tests: pulando execução de pnpm (gates rodam em CI separado)"
fi

# 3. validate.sh.
if bash "$SCRIPT_DIR/validate.sh" >/tmp/aph-validate.log 2>&1; then
  ok "validate.sh saiu 0"
else
  fail "validate.sh falhou — ver /tmp/aph-validate.log"
  emit_gate_failed "validate"
  FAILS=$((FAILS + 1))
fi

# Veredito.
if [[ $FAILS -gt 0 ]]; then
  echo
  fail "close-story: $FAILS gate(s) vermelho(s) — story '$STORY' continua aberta"
  exit 1
fi

# 4. Transição verificada para done.
CURRENT=$(frontmatter_get "$STORY_FILE" status)
frontmatter_set "$STORY_FILE" status done
frontmatter_set "$STORY_FILE" updated "$(now)"
ok "status: $CURRENT → done em $STORY_FILE"

bash "$SCRIPT_DIR/progress.sh" "$SPRINT" || warn "progress.sh falhou (recalcule manualmente)"

bash "$SCRIPT_DIR/telemetry-append.sh" \
  --event story_closed --story "$STORY" --phase execution \
  --data '{"status_final":"done","gated_by":"close-story"}' >/dev/null 2>&1 \
  && ok "telemetria: story_closed emitido" \
  || warn "telemetria: não foi possível emitir story_closed"

echo
ok "close-story: '$STORY' fechada com gates verdes"
