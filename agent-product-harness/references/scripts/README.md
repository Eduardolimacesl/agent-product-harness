# Scripts — Operações determinísticas

Scripts bash para operações que **não** precisam de LLM: contar, listar,
validar, calcular progresso. Análogo a `ccpm/references/scripts/`.

## Filosofia

> Use o LLM para o que requer raciocínio (escrever PRD, decompor stories,
> revisar diff). Use scripts para o que requer apenas leitura e regra fixa.

Isso reduz custo de tokens, padroniza output e elimina variação entre
sessões.

---

## Como rodar

De dentro do diretório do projeto (onde `docs/` vive):

```bash
bash <skill_path>/scripts/<script>.sh [args]
```

Quando a skill está symlinked em `.gemini/antigravity/skills/agent-product-harness/`:

```bash
bash .gemini/antigravity/skills/agent-product-harness/agent-product-harness/references/scripts/validate.sh
```

Dica: criar alias no projeto:

```bash
alias aph='bash <skill_path>/scripts'
aph/validate.sh
```

---

## Catálogo

| Script | O que faz | Argumentos |
|--------|-----------|------------|
| `help.sh` | Lista todos os scripts disponíveis. | — |
| `validate.sh` | Checa convenções e gates do harness. Sai 0/1. | — |
| `bootstrap-check.sh` | Gate de runnabilidade do bootstrap: package.json com scripts, ≥1 teste, AGENTS.md com comandos. Sai 0/1. (`00-bootstrap-contract.md`) | `[--run]` |
| `close-story.sh` | Única porta para `status: done`: roda typecheck/lint/test + validate, exige Evidence Bundle, e só então fecha + progress + telemetria. Sai 0/1/2. (`05-execution/14-done-gate.md`) | `<sprint-N> <story-id> [--no-tests]` |
| `quality-report.sh` | Snapshot de qualidade dos módulos do CodeMap: distribuição A/B/C/D e lista pior→melhor. (`05-execution/15-evaluator-rubric.md`) | — |
| `check-spec-drift.sh` | Detecta drift entre Tech Spec / Domain Model e o código de contratos (Server Actions, Domain Events, Webhooks). Lê ADR-0001 para detectar variante de layout. Sai 0/1/2. | — |
| `phase-status.sh` | Mostra qual fase está concluída e qual é a próxima. | — |
| `sprint-status.sh` | Resumo de stories por status na sprint. | `<sprint-N>?` |
| `story-list.sh` | Lista stories com badges. | `<sprint-N>?` |
| `next-story.sh` | Próxima story pronta (sem dep não-resolvida). | `<sprint-N>?` |
| `progress.sh` | Recalcula `progress:` no `sprint-plan.md`. | `<sprint-N>` |
| `spec-fetch.sh` | Emite uma seção do Tech Spec (heading + corpo). Hierarchical Content Segmentation, Li et al. 2025. | `"<heading>" [<file>]` |
| `spec-index.sh` | Gera índice JSON de headings do Tech Spec em `docs/spec/.00-tech-spec.index.json`. | `[<file>]` |
| `telemetry-append.sh` | Anexa um evento ao `docs/memory/telemetry.jsonl`. Valida tipo, fase, JSON. | `--event <t> --phase <p> --data '<json>' [--story <id>]` |
| `telemetry-report.sh` | Agrega telemetria: total, taxa de plan-rejection, gates falhados, drift ratio, duração média. | `[<jsonl-file>...]` |
| `codemap-update.sh` | Detecta módulos públicos alterados pela story e lista entradas de codemap a (re)gerar. Determinístico, sem LLM. | `<story-id> [--base <ref>]` |
| `codemap-graph.sh` | Regenera `docs/memory/codemap/graph.json` (schema v2, multicamada) a partir de `modules/*.md`, `behaviors/*.md` e `state-register.md`. Emite nós `module`/`behavior`/`state`/`file` e arestas `imports`/`implements`/`reads`/`writes`/`couples_via_state`. | — |
| `behavior-localize.sh` | BGPD passos 2 e 4: dados os stages-semente, expande por estado compartilhado (view `Z`) e 1-hop no grafo de imports, listando as âncoras L3 `active`. Insumo da §0 do Plan Artifact. Determinístico, sem LLM. (`05-execution/16-behavior-map-protocol.md`) | `<stage-id>… \| --list \| --paths <stage-id>…` |
| `behavior-sync.sh` | Revalida as âncoras L3 contra a fonte (fingerprint do corpo do símbolo, invariante a movimentação). Atualiza `anchor_sha`, congela o que não resolve, imprime o coverage record. Δ-driven. Sai 0/1/2. (`05-execution/16-behavior-map-protocol.md` §4.2) | `[--base <ref>] [--all] [--write]` |
| `approvals-append.sh` | Anexa uma entrada ao `docs/memory/approvals.jsonl` (HITL ledger). Valida tier, decisão, JSON. | `--tier <t> --action "<>" --evidence "<>" --risks "<>" --decision <d> --by <name> [--story <id>] [--condition "<>"] [--becomes-rule "<>"]` |
| `_lib.sh` | Helpers (sourced por outros scripts). | — |
| `_safety.sh` | Bloqueia escrita no próprio repo da skill. | — |

---

## Quando usar o LLM em vez do script

+ Output do script tem erro ou ambiguidade.
+ Usuário pergunta "o que isso significa" sobre o output.
+ Tarefa requer escrever conteúdo (não só ler/contar).
+ Decisão envolve trade-off ou prioridade subjetiva.

Fora desses casos: rode o script primeiro, sempre.
