# Análise: Lee et al. (2026) — Meta-Harness e Implicações para Este Harness

> Análise do paper **"Meta-Harness: End-to-End Optimization of Model
> Harnesses"** (Lee, Nair, Zhang, Lee, Khattab, Finn — arXiv:2603.28052v1,
> março/2026) e as 6 mudanças que ele motivou no nosso harness.

> **Documento complementar a [`00-paper-analysis.md`](00-paper-analysis.md)**
> (análise do Zhou et al. 2026, que cobre as 4 dimensões de externalização).
> Lee et al. ataca uma dimensão diferente: como **otimizar** o harness ao
> longo do tempo, não como organizá-lo de partida.

---

## 1. O que o paper propõe

Meta-Harness é um sistema que **otimiza harnesses automaticamente** via
busca em código:

1. Cada harness avaliada deixa um diretório no filesystem com `code/`,
   `traces/`, `scores.json`.
2. Um **coding agent** (Claude Code + Opus-4.6) age como **proposer**:
   lê via `grep`/`cat` o que quiser do histórico e gera um novo harness.
3. O loop mantém uma **Pareto frontier** sobre múltiplos objetivos
   (acurácia × custo de contexto).

Resultados-chave:
- **TerminalBench-2:** #1 entre todos os agentes Claude Haiku 4.5
  (37.6%), #2 entre Opus 4.6 (76.4%).
- **Text classification:** +7.7 pts sobre ACE com 4× menos contexto.
- **Math retrieval:** +4.7 pts médios; uma única harness transfere para
  5 modelos held-out.

## 2. O achado central que aplicamos

Tabela 3 do paper compara três condições para o proposer:

| Condição | Median acc | Best acc |
|---|---|---|
| Só scores | 34.6 | 41.3 |
| Scores + summary (sumário comprimido) | 34.9 | 38.7 |
| **Filesystem completo (raw traces)** | **50.0** | **56.7** |

> "Summaries do not recover the missing signal, and may even hurt by
> compressing away diagnostically useful details."

Isso ataca diretamente a nossa decisão de comprimir cada fase em
`_summary.md` antes de iniciar a próxima. **Não removemos** o sumário —
ele continua sendo o índice de entrada — mas adicionamos a regra
explícita: o sumário **aponta** para os traces brutos
(`docs/memory/execution/*.md`), o agente da próxima fase tem direito de
inspecioná-los, e a "limpeza entre fases" se aplica à Camada 4
(context window) e não à Camada 3 (logs persistentes).

## 3. As 6 mudanças que o paper motivou

> Detalhes operacionais em cada arquivo citado.

### P0-A — Traces raw acessíveis, não só sumário

- [`05-execution/00-context-protocol.md`](05-execution/00-context-protocol.md): novo princípio 5 ("sumário é índice, não substituto"). Bootstrap step 7 esclarece que `_summary.md` é entry point para `grep`/`cat` em traces.
- [`05-execution/05-phase-summary-template.md`](05-execution/05-phase-summary-template.md): nova §9 "Trace Index" obrigatória; anti-padrão explícito contra apagar `docs/memory/execution/*.md`.

### P0-B — Causal Record no Final Artifact

- [`05-execution/06b-final-artifact-template.md`](05-execution/06b-final-artifact-template.md): nova §5 com 3 campos obrigatórios — `hypothesis`, `confounds_suspected`, `next_iteration_safer_pivot`. Inspirado em §A.2 do paper, onde o proposer leva 3 iterações para isolar um confound entre prompt-rewrite e bugfix estrutural.

### P1-A — Pareto frontier no Evaluator Rubric

- [`05-execution/15-evaluator-rubric.md`](05-execution/15-evaluator-rubric.md): adicionadas dimensões `simplicity` e `context_cost`; nova §2.1 introduz `pareto_status` (`frontier | dominated | ?`).
- [`scripts/quality-report.sh`](scripts/quality-report.sh): imprime dois blocos — worst-dimension snapshot (existente) **e** Pareto frontier (novo).

### P1-B — alternatives_considered no Change Contract

- [`12-harness-evolution/00-change-contract.md`](12-harness-evolution/00-change-contract.md): 7º campo obrigatório — ≥2 alternativas com motivo de rejeição. Insumo para futuro Evolution Agent (v1.0).
- [`.github/PULL_REQUEST_TEMPLATE/harness-change.md`](../../.github/PULL_REQUEST_TEMPLATE/harness-change.md): refletido no PR template.

### P2-A — iteration_outcome em telemetria

- [`05-execution/11-telemetry-protocol.md`](05-execution/11-telemetry-protocol.md): 9º tipo de evento; emitido junto com `story_closed` quando há Causal Record. Carrega `outcome`, `hypothesis_label`, `delta_metric`, `confounds_suspected_n`, `pivot_used`.
- [`templates/telemetry-event-schema.json`](templates/telemetry-event-schema.json): schema atualizado com `if/then` específico para o novo evento.
- [`scripts/telemetry-report.sh`](scripts/telemetry-report.sh): agrega regression rate + confound ratio + pivots.

### P2-B — Portabilidade entre modelos em AGENTS.md §0

- [`AGENTS.md`](AGENTS.md) §0: nota citando Tabela 6 do paper (uma harness transferiu para 5 modelos held-out, +4.7 pts) como evidência empírica de que convenções escritas em código transferem entre modelos — valida a regra de declarar mínimo sem amarrar a vendor.

## 4. O que o paper NÃO traz para este harness

Por honestidade intelectual:

- **Search automática sobre o próprio harness está fora de escopo para
  v0.3.** Meta-Harness usa um proposer que gera 60 candidatos em 20
  iterações; nosso roadmap v1.0 lista "Evolution Agent autônomo", mas a
  pré-condição é acumular ≥2 sprints de telemetria com `iteration_outcome`
  antes de fazer sentido. Em v0.3, todas as 6 mudanças acima são
  **humanas e síncronas** — apenas a estrutura de dados está pronta para
  o agente automático futuro.
- **A escala de feedback (10M tokens/iteração) é especulativa para nosso
  contexto.** Meta-Harness opera em problemas com avaliação automática
  (acurácia em test set) que justifica esse budget. Nosso "feedback por
  story" é HITL (Plan + Diff), inerentemente menor.
- **Pareto frontier sobre acurácia + custo é direto; sobre dimensões
  qualitativas (correção, simplicidade) é mais ruidoso.** O paper opera
  com métricas numéricas; nosso `quality_dims` usa escala A–D. Isso é
  trade-off aceito — A–D é o que humanos conseguem atribuir com
  consistência em revisão de PR.

## 5. Relação com o paper anterior (Zhou et al. 2026)

Os dois papers são complementares, não redundantes:

| | Zhou et al. 2026 | Lee et al. 2026 |
|---|---|---|
| Pergunta | Como **organizar** o harness | Como **otimizar** o harness ao longo do tempo |
| Foco | 4 dimensões de externalização | Loop de proposal + filesystem-based feedback |
| Pra nós, motiva… | Estrutura inicial (memória, skills, protocols, harness engineering) | Como evoluir o que existe; estrutura de logs/traces para alimentar futuro Evolution Agent |
| Documento de análise | [`00-paper-analysis.md`](00-paper-analysis.md) | este arquivo |

## 6. Próximos passos sugeridos

Quando acumularmos ≥2 sprints de `iteration_outcome` em produção:

1. Análise retroativa do JSONL: existe correlação entre
   `confounds_suspected_n` ≥ 2 e `outcome=regressed`? Se sim, vira regra
   "PRs com > N confounds vão para revisão extra".
2. Catalogar `hypothesis_label` repetidos: padrões comuns viram skills
   internas (`skills/<padrão>/SKILL.md`).
3. Avaliar se o `pareto_status` do CodeMap converge: módulos que oscilam
   entre `frontier` e `dominated` indicam instrumentação ruim do
   `quality_dims`.

Só depois desses três sinais (ou ~2 sprints) faz sentido considerar a
fase v1.0 "Evolution Agent autônomo" — caso contrário estamos
otimizando sem dados, contra o aviso explícito da §6 do próprio paper
sobre `iteration_outcome` ser pré-condição para o loop autônomo.
