# Dynamic Workflows — orquestração como código gerado por tarefa

> O harness estático prescreve a orquestração **em prosa** (matriz de
> delegação, árvore de paralelização, tabelas de roteamento do `SKILL.md`);
> quem executa é o agente lendo a árvore de decisão. Um **dynamic workflow**
> materializa essa orquestração como **artefato executável gerado sob medida
> para a tarefa** — escolha de modelo por subagente, isolamento por worktree,
> topologia de subagents e estado resumível. Não substitui a governança do
> APH: é a camada de execução que faltava **sob** ela.
>
> Lastro: Pan et al. 2026 (*Natural-Language Agent Harnesses* — harness como
> objeto executável e portável), Seong et al. 2026 (*The Last Harness*:
> `Agent = Model + Harness`, model config é parte do harness), Ning et al.
> 2026 (Code-as-Harness — o **P12**: executável/inspecionável/stateful/
> governado). É a forma de produto disso: dynamic workflows no Claude Code.

---

## 1. Estático vs. dinâmico — a fronteira

| Eixo | Harness estático (APH hoje) | Dynamic workflow |
|---|---|---|
| Orquestração | prescrita em markdown, lida pelo agente | **código gerado** por tarefa |
| Topologia de subagents | escolhida na hora pelo agente | declarada e spawnada pelo workflow |
| Modelo por subtarefa | implícito (1 modelo) | **roteado** (barato p/ mecânico, caro p/ plan/spec) |
| Isolamento | worktree manual (`09-parallel-streams §4`) | por-subagente, declarado no workflow |
| Interrupção | recomeça do zero | **resume** de estado durável |
| Auditabilidade | alta (templates versionados) | alta **somente se** o workflow é persistido como artefato (§5) |

A regra-mãe segue valendo: **o default é estático.** Pan et al. (RQ2)
mostram que *dynamic orchestration* foi "solved-set replacer", não expansor
de fronteira — "mais estrutura nem sempre é melhor" (corolário direto do
**P6**: externalização não é grátis). Gere um workflow só quando o ganho de
orquestração supera o custo de coordenação **e** de auditoria.

---

## 2. Quando o APH gera um workflow dinâmico

Gere um dynamic workflow **apenas** se **todas** valerem:

+ A tarefa é `size = M`+ **e** tem **≥ 3 streams ortogonais** com escopo de
  arquivos travável (pré-condição de `09-parallel-streams §1`), **ou** é de
  uma **família que o harness default não cobre**: *research*,
  *security analysis*, *agent team*, *code review* de repo desconhecido.
+ Você consegue declarar o **contrato do workflow** (§4) **antes** de spawnar.
+ O runtime expõe spawn/coordenação de subagents programável (Claude Code
  dynamic workflows; Antigravity Agent Manager; etc. — ler doc do runtime).

Se qualquer condição falhar → caminho estático (`09-parallel-streams` ou
single-agent linear). Gatilho explícito do usuário (`ultracode` no Claude
Code, ou "gere um workflow para isto") **não** dispensa as pré-condições —
ele só sinaliza a intenção; o gate de §4 ainda se aplica.

---

## 3. Famílias de tarefa que justificam um workflow

| Família | Por que o harness default não basta | Forma típica |
|---|---|---|
| **Story M+ multi-stream** | paralelismo real com isolamento e roteamento de modelo | 1 stream → 1 subagente em worktree (`09-parallel-streams`) |
| **Research** | fan-out de busca → extração → síntese, com verificação adversarial | mapeia a skill `deep-research` em orquestração explícita |
| **Security analysis** | varredura ampla + verificação de cada achado | subagentes read-only + agregação |
| **Agent team (Spec M+)** | Concept + Algorithm split já é um time pequeno (`01-subagent-delegation`) | 2 subagentes paralelos + reconciliação humana |
| **Code review** | review distribuído por arquivo/módulo em repo grande | subagentes escopados + consolidação |

---

## 4. Contrato de um workflow gerado (ingredientes NLAH)

Todo workflow gerado pelo APH **expõe** os seis ingredientes de Pan et al.
2026 §2.3 — sem eles, o workflow é um script opaco, não um harness
inspecionável (viola **P12**):

1. **Contracts** — inputs/outputs exigidos, gates de validação, budget
   (token/tempo/iterações), permission scope por ação. **Inclui os gates do
   APH:** Gate 1 (Plan Artifact aprovado) antes de qualquer escrita; Done
   Gate (`close-story.sh`) ao fechar.
2. **Roles** — papéis com responsabilidade não-sobreposta (solver,
   verifier, researcher, orchestrator). Reusa os briefings de
   `01-subagent-delegation` (objetivo / pronto-quando / não-faça / leia-apenas).
3. **Stage structure** — topologia explícita (ex.: `plan → fan-out →
   verify → reconcile`). O agente-pai é **orquestrador**, não worker
   (Pan et al., Apêndice C: "runtime-only parent role").
4. **Adapters & scripts** — hooks determinísticos nomeados: os scripts do
   harness (`validate.sh`, `telemetry-append.sh`, `codemap-update.sh`),
   testes, linters. NL carrega a orquestração; **código** carrega o
   determinístico.
5. **State semantics** — o que persiste entre passos/branches e **como
   reabrir por path** (§5). `fork_context=false` para branches
   independentes (contexto limpo + pacote mínimo); `true` só quando o
   filho precisa herdar o contexto acumulado.
6. **Failure taxonomy** — modos de falha nomeados que dirigem recuperação:
   `missing_artifact`, `wrong_path`, `verifier_failed`, `tool_error`,
   `timeout`. Um drift de spec detectado **não** é falha do workflow → cai
   no Spec Drift Protocol (`04-sprints/04-spec-drift-protocol.md`), não em
   retry cego.

Template pronto: [`../05-execution/16-dynamic-workflow-template.md`](../05-execution/16-dynamic-workflow-template.md).

---

## 5. Workflow-como-artefato (o que torna isto auditável)

Dinamismo sem persistência mata a auditabilidade — o princípio "artifacts,
não prosa" exige que o workflow gerado vire artefato:

+ **Persistir** o workflow gerado em
  `docs/sprints/<N>/<story-id>-workflow.{js,md}` (`.js` se o runtime executa
  JS; `.md` com o NLAH se interpreta NL). Para tarefas fora de story
  (research, security), em `docs/runbooks/<slug>-workflow.{js,md}`.
+ **Revisar no Gate 1** como um Plan Artifact estendido: o humano aprova a
  **topologia** (quem spawna o quê, com qual modelo, em qual worktree)
  antes de qualquer escrita. Sem aprovação, o workflow não roda.
+ **Estado de resume** vive em `docs/memory/` (ledger append-only do estilo
  `task_history.jsonl` de Pan et al. Apêndice B). Se o workflow é
  interrompido, o resume lê o ledger e retoma — sem refazer passos verdes.

---

## 6. Permission tiers das ações de orquestração

As ações novas que um workflow introduz mapeiam nos três tiers de
[`../05-execution/12-permission-tiers.md`](../05-execution/12-permission-tiers.md):

| Ação de orquestração | Tier | Gate |
|---|---|---|
| Spawnar subagente read-only (busca, análise estática) | sandbox-edit | Gate 1 (topologia aprovada) |
| Spawnar subagente que edita arquivos em worktree isolado | sandbox-edit | Gate 1 |
| Rotear subtarefa para modelo diferente | sandbox-edit | Gate 1 (declarado no workflow) |
| Criar/remover worktree | sandbox-edit | Gate 1 |
| Subagente faz `git push`, deploy, rede fora do allowlist | **full-access** | **HITL por ação** (mesmo dentro do workflow) |

**Invariante crítica:** um workflow **não** eleva privilégio. Ação
`full-access` continua exigindo HITL ação-a-ação ainda que orquestrada por
código — o workflow pausa e pede. `agent-driven + full-access` segue
**proibido** (`12-permission-tiers §6`). O workflow gerado é **código que
roda** → herda o sandbox e o review que o harness cobra do código de produto
(Pan et al., *Broader impact*: harness portável amplia superfície de prompt
injection / tool grafting).

---

## 7. Roteamento de modelo (operacionaliza P8/P11)

Cada subagente compete pelo context window (**P8**) e o harness escala
roteando, não inflando (**P11**). Heurística de roteamento no workflow:

+ Modelo **barato/rápido** → subagentes mecânicos: atualização de CodeMap,
  agregação de telemetria, extração estruturada, smoke read-only.
+ Modelo **forte** → planejamento, modelagem de domínio, reconciliação de
  Spec, diagnóstico de falha.
+ Declare o modelo de cada role **no workflow** (vira parte do artefato
  revisado no Gate 1), nunca implícito.

---

## 8. Telemetria

Sem evento novo — preserva o invariante dos **7 tipos** canônicos
(`../05-execution/11-telemetry-protocol.md`). Cada subagente spawnado pelo
workflow emite `subagent_dispatched` com `data.tipo = "workflow"` e
`data.objetivo`. Gates dentro do workflow reusam `gate_failed`. O fechamento
segue por `story_closed` via Done Gate. A agregação (`telemetry-report.sh`)
passa a enxergar workflows pelo `tipo`.

---

## 9. Ponte com o Evolution Agent (mantido em v1.0)

O *Harness Evolution Loop* de Seong et al. 2026 (Worker → Evaluator →
Evolution) é um dynamic workflow cujo alvo é **o próprio harness**. O APH já
tem o substrato: `telemetry.jsonl` (observação), `approvals.jsonl` com
`becomes_rule` (mutação de política), Evaluator Rubric (`15-evaluator-rubric`)
e o Change Contract (mutação controlada). O que **fica para v1.0** (não-escopo
agora, por **P6** e pelo gate "≥2 sprints de telemetria real" de
[`00-change-contract.md`](00-change-contract.md) §5) é o **Evolution Agent
autônomo** que muta o harness sozinho. Até lá:

+ Dynamic workflows são substrato **manual/HITL**: o humano aprova a
  topologia e cada mutação do harness segue pelo Change Contract.
+ Um **retro de harness assistido por workflow** já é possível hoje: um
  workflow read-only que lê `telemetry-report.sh` + `quality-report.sh` e
  **propõe** um Change Contract — sem aplicá-lo.

---

## 10. Anti-padrões

+ ❌ Gerar workflow para story XS/S ou de 1 camada — overhead > ganho.
+ ❌ Workflow sem os 6 ingredientes de §4 — script opaco, não harness.
+ ❌ Não persistir o workflow (§5) — perde auditoria; vira "prosa que roda".
+ ❌ Workflow que executa `full-access` sem pausar para HITL — viola tier.
+ ❌ Subagentes em arquivos sobrepostos (mesmo via código) — merge hell
  (`09-parallel-streams §7`).
+ ❌ Loop execution-error-fix sem critério de parada nomeado — é a
  convergência tipo-6 que o `00-architecture §4.6` recusa por design.
+ ❌ Tratar workflow gerado como permanente — é por-tarefa; reavalie a cada
  uso (a fronteira ótima é móvel, **P9**).

---

## 11. Quando NÃO usar

+ Story XS/S, ou mudança em 1 camada.
+ Bug em produção (1 agente, foco máximo — `01-subagent-delegation`).
+ Runtime sem spawn programável de subagents.
+ Tarefa onde o caminho estático (`09-parallel-streams`) já resolve — não
  troque um template auditado por código gerado só por novidade.
