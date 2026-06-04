#!/usr/bin/env bash
# bootstrap-check.sh — gate de runnabilidade do bootstrap.
#
# Verifica o "Bootstrap Contract" (references/00-bootstrap-contract.md):
# um produto greenfield só está bootstrapado quando o esqueleto de código
# boota e tem ≥1 teste passando. Complementa validate.sh (contrato
# documental) com o contrato de runnabilidade.
#
# Determinístico, sem LLM. Não roda os testes por padrão (rápido); com
# --run executa `pnpm test` de fato.
#
# Uso:
#   bootstrap-check.sh [--run]
#
# Saídas:
#   0  contrato de runnabilidade satisfeito, OU bootstrap documental
#      (sem package.json) — registra INFO e passa.
#   1  package.json existe mas falta script/teste/comando — gate vermelho.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=_lib.sh
source "$SCRIPT_DIR/_lib.sh"

RUN=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --run) RUN=1; shift ;;
    -h|--help) sed -n '2,20p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "ERRO: flag desconhecida: $1" >&2; exit 2 ;;
  esac
done

ROOT="$(repo_root)" || exit 1
cd "$ROOT"

FAILS=0
fail_check() { fail "$@"; FAILS=$((FAILS + 1)); }

# Bootstrap documental: sem package.json, nada a exigir ainda.
if [[ ! -f package.json ]]; then
  info "bootstrap documental: package.json ausente — gate de runnabilidade"
  info "  pendente. Ao surgir package.json, este check passa a exigir o"
  info "  esqueleto rodável (ver references/00-bootstrap-contract.md §4)."
  exit 0
fi
ok "package.json existe — aplicando gate de runnabilidade"

# 1. Scripts obrigatórios no package.json.
for s in dev build test typecheck lint; do
  if jq -e --arg s "$s" '.scripts[$s] // empty' package.json >/dev/null 2>&1; then
    ok "package.json define script '$s'"
  else
    fail_check "package.json sem script '$s' (Bootstrap Contract §3)"
  fi
done

# 2. Pelo menos um arquivo de teste.
TEST_COUNT=$(find . \
  -path ./node_modules -prune -o \
  \( -name '*.test.ts' -o -name '*.test.tsx' \
     -o -name '*.spec.ts' -o -name '*.spec.tsx' \) -print 2>/dev/null \
  | grep -c . || true)
if [[ "$TEST_COUNT" -ge 1 ]]; then
  ok "encontrados $TEST_COUNT arquivo(s) de teste"
else
  fail_check "nenhum arquivo *.test.ts / *.spec.ts (precisa de ≥1 teste-canário)"
fi

# 3. AGENTS.md documenta install/dev/test.
if [[ -f AGENTS.md ]]; then
  MISSING_CMD=()
  grep -qiE 'pnpm (install|i)\b' AGENTS.md || MISSING_CMD+=("install")
  grep -qiE 'pnpm dev\b'         AGENTS.md || MISSING_CMD+=("dev")
  grep -qiE 'pnpm test\b'        AGENTS.md || MISSING_CMD+=("test")
  if [[ ${#MISSING_CMD[@]} -eq 0 ]]; then
    ok "AGENTS.md documenta install/dev/test"
  else
    warn "AGENTS.md não menciona comando(s): ${MISSING_CMD[*]}"
  fi
else
  fail_check "AGENTS.md ausente — agente novo não sabe como iniciar/testar"
fi

# 4. (opcional) rodar os testes de fato.
if [[ $RUN -eq 1 ]]; then
  if command -v pnpm >/dev/null 2>&1; then
    info "rodando 'pnpm test' (--run)..."
    if pnpm test >/tmp/aph-bootstrap-test.log 2>&1; then
      ok "pnpm test verde"
    else
      fail_check "pnpm test falhou — ver /tmp/aph-bootstrap-test.log"
    fi
  else
    warn "pnpm não disponível no PATH — pulei a execução real dos testes"
  fi
fi

echo
if [[ $FAILS -eq 0 ]]; then
  ok "bootstrap-check: contrato de runnabilidade satisfeito"
  exit 0
else
  fail "bootstrap-check: $FAILS falha(s) — bootstrap não fechado"
  exit 1
fi
