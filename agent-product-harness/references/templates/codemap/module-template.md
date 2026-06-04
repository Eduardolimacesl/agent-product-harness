---
module: <nome-do-modulo>
last_touched_story: <story-id>
last_touched_at: <YYYY-MM-DD>
status: active
quality: ?                     # A | B | C | D | ?  (pior dimensão; ver §Quality)
quality_rationale: <1 linha>   # qual dimensão puxou a nota
quality_reviewed_at: <YYYY-MM-DD>
---

# Module: <nome-do-modulo>

## Core Purpose
<Uma frase. Responsabilidade primária. Não copiar README.>

## Public Interface

### Functions / Hooks / Server Actions
- `<assinatura completa>` — <propósito em 1 linha>

### Classes / Components
- `<Nome>` — <propósito>; props/métodos públicos: <lista>

### Constants / Types exportados
- `<NOME>` — <uso>

## Dependencies

### Imports (afferent — o que ESTE módulo usa)
- `<path interno>` — usa: <símbolos>
- `npm:<pacote>` — uso: <para que>

### Consumed by (efferent — quem usa ESTE módulo)
- `<path>` (story `<id>`) — consome: <símbolos>

## Quality
<Nota = pior dimensão (Evaluator Rubric, 05-execution/15-evaluator-rubric.md).
Avaliada no Gate 2 de cada story que toca este módulo.>

| Dimensão | Nota | Nota |
|----------|------|------|
| Correção | <A–D> | <evidência: testes/checks> |
| Conformidade arquitetural | <A–D> | <fronteiras respeitadas?> |
| Cobertura de teste | <A–D> | <principal/edge/nenhuma> |
| Legibilidade p/ agente | <A–D> | <interface óbvia?> |
| Estabilidade | <A–D> | <flaky?> |

## Notes
<Apenas invariante não óbvia. ≤3 linhas.>
