# Phase Summary Template — `docs/memory/<fase>/_summary.md`

> Cada fase termina com um `_summary.md` em sua pasta de memória. Este arquivo é o **gate de transição**: sem ele, a próxima fase não começa.

> Se o `_summary.md` não existe ou está incompleto, o agente recusa avançar (veja [`SKILL.md`](../../SKILL.md) §B e [`00-context-protocol.md`](00-context-protocol.md)).

---

## Por que existe

Resumos de fase resolvem três problemas:

1. **Continuidade entre sessões** — o agente da fase seguinte não relê o histórico de chat; lê o `_summary.md` **e tem direito de inspecionar os traces brutos que ele indexa** (§9 Trace Index abaixo).
2. **Auditoria** — o humano consegue, em 2 minutos, saber o que foi decidido sem reabrir tudo.
3. **Knowledge Base candidata** — o que aparece em `_summary.md` repetidamente vira padrão promovido para a Camada 1.

> **Princípio operacional (Lee et al. 2026, Tabela 3):** `_summary.md` é
> **índice + ponteiros**, não substituto do trace. Sumário extremamente
> comprimido apaga sinal diagnóstico — o paper mostra empiricamente uma
> queda de **15 pontos de mediana** (50.0 → 34.9) quando o proposer de
> harness só vê sumário em vez de traces brutos. No nosso fluxo, isso se
> traduz em: o sumário diz o que decidi e aponta onde está o trace; o
> agente da próxima fase lê o sumário para orientar e abre o trace
> quando precisa de detalhe causal (por exemplo, "por que essa decisão
> regrediu na primeira tentativa?").

---

## Estrutura obrigatória

Cada `_summary.md` segue este esqueleto. Campos vazios são proibidos: ou tem conteúdo, ou está marcado `n/a` com justificativa.

```markdown
# Resumo de <fase> — <YYYY-MM-DD>

**Owner da fase:** <nome>
**Sessões envolvidas:** <links para logs em docs/memory/execution/ se aplicável>
**Status de saída:** ✅ aprovado | 🟡 aprovado com ressalvas | ❌ retornou para fase anterior

## 1. O que foi decidido

> Liste decisões em forma de afirmação. Uma por linha. Vincule ao artefato/ADR onde a decisão vive.

- <decisão 1> → [ADR-0001](../../spec/adr/0001-...md)
- <decisão 2> → seção 4.2 do PRD
- ...

## 2. O que ficou em aberto (carregar para próxima fase)

> Itens que dependem da próxima fase para resolver. Cada um vira input do bootstrap da fase seguinte.

- <item 1> — <quem resolve, quando>
- <item 2> — <...>

## 3. ADRs criados nesta fase

| ADR | Título | Status |
|-----|--------|--------|
| 0001 | <título> | accepted |

> Se nenhum ADR foi criado em uma fase que tipicamente os produz (Spec, Design Foundations), justifique aqui.

## 4. Padrões salvos na Knowledge Base

- <padrão 1> — link/snippet
- <padrão 2> — ...

> Se nenhum padrão entrou na KB, escreva por quê. KB curada > KB cheia.

## 5. Métricas / artefatos verificáveis

> Para fases que produzem artefato verificável: link e como verificar.

- Discovery: brief ✅ aprovado pelo sponsor em <data>
- PRD: critérios Given/When/Then todos preenchidos
- Design Foundations: screenshot do starter kit em <link>
- Spec: tech-spec aprovado, ADRs accepted
- Sprint planning: sprint-plan.md com DoR satisfeito em todas as stories
- Sprint (fechamento): **Quality snapshot** — cole a saída de
  `bash <skill>/references/scripts/quality-report.sh` (distribuição A/B/C/D
  dos módulos). O módulo de pior nota é candidato nº 1 a refactor na
  próxima sprint. Ver [`15-evaluator-rubric.md`](15-evaluator-rubric.md).

## 6. Avisos para o próximo agente

> O que economiza tempo ou evita armadilha. Curto e específico.

- <aviso 1>
- <aviso 2>

## 7. Harness debt observada

> Padrões/lacunas que apareceram aplicando o harness. Viram PR contra a skill.

- <observação 1> — proposta
- <observação 2> — ...

## 8. Smoke Run

> **Obrigatório ao fechar uma sprint** (fase com app executável). Em fases sem
> app rodável (Discovery, PRD, Design Foundations, Spec, Sprint planning),
> registrar `n/a` com justificativa de uma linha.

Critério de convergência: a sprint está convergida quando todos os itens abaixo
estão verdes em ambiente limpo (≠ ambiente do agente que implementou).

- [ ] `pnpm install` em ambiente limpo: sem erros, sem warnings de peer-dep.
- [ ] `pnpm typecheck` verde.
- [ ] `pnpm lint` verde.
- [ ] `pnpm test` verde (unit + integration).
- [ ] `pnpm dev` sobe e responde em ≤30s; rota principal renderiza.
- [ ] README reflete o estado atual (comandos, pré-requisitos, variáveis).
- [ ] Output do smoke anexado abaixo (≤30 linhas, truncar se preciso).

```
<colar output do smoke, truncado>
```

## 9. Trace Index

> **Obrigatório.** Ponteiros para os traces brutos que esta fase produziu.
> A próxima fase tem direito de fazer `grep`/`cat` nestes arquivos —
> nunca comprima a ponto de eliminar a consulta possível. (Lee et al.
> 2026, Tabela 3.)

| Trace | Caminho | O que está lá |
|-------|---------|---------------|
| Logs de execução por story | `docs/memory/execution/*.md` | hipótese, desvios do plano, decisões pequenas, comandos, confounds suspeitos |
| Eventos estruturados | `docs/memory/telemetry.jsonl` | plan_submitted/approved/rejected, gate_failed, iteration_outcome, story_closed |
| Aprovações HITL | `docs/memory/approvals.jsonl` | full-access decisions, evidências, riscos surfaceados |
| Drift reports | `docs/sprints/<n>/*-drift.md` | onde a Spec/PRD/ADR contradisse a realidade |

> **Anti-padrão:** apagar `docs/memory/execution/*.md` "para limpar a
> sprint". A limpeza entre fases é da Camada 4 (context window), não da
> Camada 3 (logs persistentes). Veja [`00-context-protocol.md`](00-context-protocol.md) §"Limpeza entre fases".
```

---

## Tamanho-alvo

**≤ 200 linhas.** Se passou disso, está consolidando demais — separe em arquivos auxiliares dentro da mesma pasta de memória.

---

## Por fase, o que costuma entrar

| Fase | Decisões típicas | ADR esperado? |
|------|-----------------|---------------|
| Discovery | go/pivot/no-go, hipótese travada, métrica primária | não |
| PRD | escopo v1, critérios de aceite, plano de lançamento | não (raramente) |
| Design Foundations | paleta, tipografia, tokens, princípios UX | sim, se decisão polêmica (ex.: dark-first) |
| Spec | stack, contratos, modelo de domínio | **sim, sempre** |
| Sprint planning | stories selecionadas, capacidade, riscos da sprint | não |
| Execução (por story) | log de sessão em arquivo separado, não em `_summary.md` | situacional |
| Deploy | versão promovida, smoke pós-deploy, rollback usado? | não |

---

## Anti-padrões

- ❌ Copiar e colar o documento da fase no `_summary.md`. → o resumo é **destilado**, não duplicação.
- ❌ Deixar seções vazias "para preencher depois". → ou está pronto, ou não está.
- ❌ Escrever em prosa narrativa (>200 linhas). → vira ilegível na próxima sessão.
- ❌ Misturar resumos de múltiplas fases no mesmo arquivo. → 1 arquivo por fase, sempre.
- ❌ Tratar o `_summary.md` como **substituto** dos traces. → ele é índice + ponteiros (§9 Trace Index). Comprimir até o trace ficar inacessível apaga sinal diagnóstico — empiricamente confirmado em Lee et al. 2026, Tabela 3 (gap de 15 pontos entre sumário-comprimido e trace-acessível).
- ❌ Excluir `docs/memory/execution/*.md` "para limpar". → a limpeza é do context window (Camada 4), não dos logs persistentes (Camada 3).
