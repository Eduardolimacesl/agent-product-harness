# Final Artifact Template — Gate 2 de execução

> Artefato que o agente principal produz **ao terminar** uma story, antes
> de pedir o Gate 2 (review do diff pelo humano). Complementa o Plan
> Artifact ([`06-plan-artifact-template.md`](06-plan-artifact-template.md))
> de Gate 1.

## Quando produzir

Sempre que o Plan Artifact foi obrigatório. Para tarefas menores (1–2
arquivos, sem domínio sensível), 5 linhas inline no chat bastam.

## Estrutura obrigatória

```markdown
# Final Artifact — <story-id>

**Story:** docs/sprints/<n>/<story-id>.md
**Sessão:** <YYYY-MM-DD>
**Plan Artifact:** <link/anchor ao plan>

---

## 1. Sumário (≤ 5 linhas)

<o que mudou e por quê — sem repetir o plano>

## 2. Arquivos alterados

| Arquivo | Γ real | Γ declarado (Plan §3) | 1 linha de explicação |
|---------|--------|-----------------------|------------------------|
| ... | modify/add/remove | modify/add/remove | ... |

**Conformidade plano-vs-execução.** O diff é o registro **factual**; a coluna
Γ da §3 do Plan Artifact é a **intenção declarada**. Divergência não é
proibida — é informação:

- **Arquivo tocado que não estava no plano** → o Gate 0 não localizou tudo.
  Diga qual stage/estado o BGPD deixou passar, e corrija o Behavior Map
  nesta sessão. Isso é o sinal mais valioso que este bloco produz.
- **Arquivo planejado e não tocado** → escopo reduziu; diga se foi decisão
  ou esquecimento.
- **Nenhuma divergência** → escreva "Γ conforme".

> Racional: Wang et al. 2026 §3.3.2 separa Δ (o diff, que dispara
> invalidação) de Γ (as declarações, usadas **só** para auditar se a
> execução seguiu o plano). Aqui é onde essa auditoria acontece.

## 3. Como testar

```bash
# comandos exatos, copy-paste
pnpm typecheck && pnpm lint && pnpm test
pnpm test:e2e -- <spec>
```

## 4. Evidence Bundle

> Obrigatório. Sem este bloco, sem Gate 2. (Ning et al. 2026, §5.2.2)

### 4.1 Checks rodados

- [ ] `pnpm typecheck` — <verde / output relevante>
- [ ] `pnpm lint` — <verde / output relevante>
- [ ] `pnpm test:unit` — <n passados / n total>
- [ ] `pnpm test:integration` — <n passados / n total>
- [ ] `pnpm test:e2e` — <spec rodada / resultado>
- [ ] `bash <skill>/.../validate.sh` — saiu 0

### 4.2 Suposições preservadas

> Invariantes que o código assume e mantém — auth, schema, contratos
> existentes, idempotência, ordem de eventos. Liste o que esta story
> tocou e provou que continua valendo.

- <invariante 1> — provado por <teste / verificação>
- <invariante 2> — ...

### 4.3 Regiões NÃO testadas

> **Obrigatório.** Não pode ficar vazio. Se cobertura é completa, escreva
> "Cobertura completa para esta story" + justificativa de 1 linha. Se há
> lacuna, declare-a — não esconder lacuna é o ponto da seção.

- <região 1> — motivo (ex.: depende de provider externo sem mock confiável)
- <região 2> — ...

### 4.4 Riscos remanescentes

| Risco | Severidade | Mitigação proposta para futuro |
|-------|------------|--------------------------------|
| ... | A/M/B | ... |

## 5. Causal Record (hipótese, confounds, pivot)

> **Obrigatório.** Lee et al. 2026 (Meta-Harness §A.2) mostra que
> raciocínio causal sobre falhas anteriores depende de cada candidato
> registrar **o que se apostou e por quê** — para que iterações futuras
> consigam isolar a causa quando algo regredir. Sem este bloco, a
> próxima sprint não consegue distinguir confound de causa real.
> Mantenha curto: 1–3 linhas por campo.

### 5.1 Hipótese da mudança

> O que esta story aposta que vai mudar no comportamento do sistema, e
> por quê. Forma sugerida: "Mudança X em Y vai resultar em Z porque W".

- <hipótese em uma frase>

### 5.2 Confounds suspeitos

> Mudanças combinadas neste mesmo diff que, se a métrica regredir,
> dificultam atribuição. Liste o que está acoplado.

- <ex.: rewrite de prompt + mudança de retry policy no mesmo PR — se a taxa de erro mudar, não dá para saber qual mexeu>
- <ex.: refactor de schema + alteração de validação — separar em PR distinto na próxima vez>
- Se nada está confounded: "Mudança isolada — alteração só toca <X>; nenhuma outra dimensão muda neste diff."

### 5.3 Pivot mais seguro se regredir

> Se algum check regredir após merge, qual a versão **aditiva mínima**
> desta mudança que reduz risco — análogo ao "purely additive
> modification" da iteração 7 do Meta-Harness §A.2. Preencha mesmo se a
> métrica não regrediu ainda: vira insumo da próxima story se aparecer
> regressão.

- <pivot 1: ex.: manter o rewrite de prompt mas reverter retry policy — testar isolado>
- <pivot 2: ex.: aplicar só a parte aditiva (novo campo opcional) sem tocar comportamento default>

## 6. Próximo passo sugerido (1 linha)

<o que faz sentido fazer a seguir — para alimentar próxima story do sprint>
```

## Por que Evidence Bundle?

O Plan Artifact (Gate 1) declara *intenção*; o Final Artifact (Gate 2)
declara *evidência*. Hoje o output esperado já cobre sumário, arquivos,
como testar e riscos — falta o explícito sobre o que **não** foi coberto.

Sem §4.3, "está pronto" vira asserção. Com §4.3 obrigatório, o humano
revisa o que **falta** — e essa é a leitura que alimenta priorização de
testes futuros e tornaria o `_summary.md` da Sprint mais honesto.

## Por que Causal Record?

§5 ataca o sintoma central documentado em Lee et al. 2026 (Meta-Harness
§A.2): quando duas mudanças entram juntas e a métrica piora, é
impossível atribuir causa sem **um registro explícito da hipótese e do
que estava acoplado**. O paper mostra o proposer levando 3 iterações
para isolar um confound (regressões 1 e 2 tinham bugfix diferente mas
mesma mudança de prompt → o prompt era o problema, não o bugfix). Em
escala humana, esse custo é maior ainda: 3 sprints depois ninguém
lembra o que estava no mesmo PR.

§5.3 (pivot mais seguro) opera o achado de que **mudanças aditivas
tendem a regredir menos** — a iteração 7 vencedora do Meta-Harness foi
explicitamente "purely additive: gather env snapshot, append to prompt,
nothing else changes". Pré-comprometer-se com o pivot aditivo antes do
merge transforma rollback em decisão rápida em vez de pânico.

## Anti-padrões

- ❌ §4.3 vazia ou "n/a" sem justificativa.
- ❌ Sumário em §1 que reproduz o plano — esta seção é resultado, não plano.
- ❌ "Como testar" sem comandos concretos.
- ❌ Misturar Plan Artifact e Final Artifact no mesmo documento — gates
  diferentes, momentos diferentes.
- ❌ §5.2 com "nenhum confound" sem ter olhado o diff — se múltiplos
  arquivos heterogêneos mudaram no mesmo PR, é altamente improvável que
  não exista nenhum acoplamento; releia o diff.
- ❌ §5.3 prometendo rollback completo em vez de pivot aditivo — pivot
  é o **subset mínimo aditivo** que mantém parte do ganho com risco
  reduzido, não "reverter tudo".

## Integração com o Done Gate

Este Final Artifact **é** o Evidence Bundle que o Done Gate exige. Sem o
arquivo `docs/memory/execution/<data>-<story-id>.md`,
[`close-story.sh`](../scripts/close-story.sh) recusa fechar a story e
`validate.sh` (#13) falha. Não se marca `status: done` à mão — o
`close-story.sh` aplica os gates objetivos e só então flipa o estado.
Ver [`14-done-gate.md`](14-done-gate.md).

## Integração com o CodeMap / Quality

Se a story tocou módulo público, a nota de qualidade (`quality:`) da
entrada do CodeMap é atribuída a partir deste Bundle, no Gate 2 — usando a
rubrica de [`15-evaluator-rubric.md`](15-evaluator-rubric.md). O §4.1
(checks) e §4.3 (regiões não testadas) alimentam as dimensões Correção e
Cobertura.

## Integração com o Behavior Map

Δ não-vazio dispara resincronização do Behavior Map — a mesma regra do
paper (§3.3.3: *"every non-empty diff triggers Resync"*). No DoD, junto com
o ritual de codemap:

```bash
bash <skill>/references/scripts/behavior-sync.sh --write
bash <skill>/references/scripts/codemap-graph.sh
```

Duas saídas do sync exigem juízo seu, não do script:

- **`anchor_sha` mudou** → o corpo do símbolo mudou; o `resumo` da unidade
  pode ter ficado falso. Reescreva-o agora, com o contexto na mão.
- **entrada congelada** → o comportamento saiu daquela âncora. Refresque a
  âncora ou registre no coverage record (`BEHAVIORS.md` §3) por que saiu.

Se a §2 acima registrou divergência de Γ, o Behavior Map é o lugar onde a
correção fica: stage novo, âncora nova, ou entrada no State Register que
faltava.

## Integração com `_summary.md` da Sprint

Quando a sprint fecha, o Smoke Run (§8 de
[`05-phase-summary-template.md`](05-phase-summary-template.md)) consome
agregando os Evidence Bundles das stories: a soma das "Regiões NÃO
testadas" alimenta priorização de testes para a próxima sprint.
