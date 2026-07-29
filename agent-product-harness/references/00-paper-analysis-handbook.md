# Análise: Wang et al. (2026) — Harness Handbook e Implicações para Este Harness

> Análise do paper **"Harness Handbook: Making Evolving Agent Harnesses
> Readable, Navigable, and Editable"** (Ruhan Wang, Yucheng Shi, Zongxia Li,
> Zhongzhi Li, Yue Yu, Junyao Yang, Kishan Panaganti, Haitao Mi, Dongruo
> Zhou, Leoweiliang — Tencent HY LLM Frontier / Indiana University —
> arXiv:2607.13285v1, julho/2026) e as 6 mudanças que ele motivou.

> **Terceiro documento de análise.** Os anteriores atacam dimensões
> diferentes:
>
> | Paper | Pergunta | Documento |
> |---|---|---|
> | Zhou et al. 2026 | Como **organizar** o harness | [`00-paper-analysis.md`](00-paper-analysis.md) |
> | Lee et al. 2026 | Como **otimizar** o harness ao longo do tempo | [`00-paper-analysis-meta-harness.md`](00-paper-analysis-meta-harness.md) |
> | **Wang et al. 2026** | Como **navegar** o harness para poder mudá-lo | este arquivo |

---

## 1. O que o paper propõe

A capacidade de evoluir um harness não é limitada pela geração do diff. É
limitada por achar **onde** editar.

> *"a modification request describes what behavior should change, but it
> does not identify where that behavior is implemented"* (§1)

O paper batiza esse passo de **behavior localization**: encontrar *todos* os
sites de código que implementam o comportamento descrito num pedido em
linguagem natural. E argumenta (§2.3) que as representações existentes —
repo maps, code search, repository memory, indexação — não resolvem, porque
são **implementation-centric**: organizam por arquivo, função e módulo,
enquanto o pedido fala em comportamento. Elas apontam peças; não mostram
como as peças se combinam nem se você achou todas.

Três componentes:

**1. A representação (§3.1).** Um Handbook com árvore de documentos L1→L3
mais uma view complementar `Z`:

| Nível | Conteúdo |
|---|---|
| **L1** | visão de sistema: arquitetura, modelo de execução, stages, fluxo global de dados |
| **L2** | por stage: responsabilidade, gatilho, entradas/saídas, dependências, estado local, **casos excepcionais** |
| **L3** | por unidade: detalhe de implementação com **locator de código** |
| **`Z`** | **state register** — estados que cruzam fronteiras de stage |

Duas regras a sustentam: **progressive disclosure** (desce a L3 só quando a
tarefa exige) e **behavior–implementation alignment** (todo locator L3 ativo
tem de resolver no repo atual; o que não revalida é **congelado** e sai da
localização).

**2. A construção (§3.2, Apêndice A).** Três fases. Fase I extrai fatos
estáticos de forma **determinística**, sem LLM (grafo de programa: funções,
fronteiras externas nomeadas, arestas de chamada, acessos a estado);
chamadas não resolvidas vão para log de auditoria, **nunca** recebem alvo
adivinhado. Fase II organiza as unidades em stages (loop propose-review,
com budget; leaf mode `function` ou `file`). Fase III sintetiza L1–L3,
valida cada locator contra a fonte e empacota o estado de resync `K_g`.

**3. A modificação (§3.3).** **BGPD — Behavior-Guided Progressive
Disclosure:** stages via L1/L2 → **expandir por `Z`** para pegar stages
acoplados por estado → entradas L3 → expandir pelo grafo de chamadas →
**verificar contra o repositório**. O resultado é evidência verificada
`Ê_q` (path + âncora + excerto atual). O plano então declara ações
`Γ = (modify, add, remove)` — rename é um remove mais um add. `Δ = Diff(R,R')`
é o registro factual e **dispara resync**; `Γ` serve só para auditar se a
execução seguiu o plano.

## 2. Os achados que justificam a mudança

**Melhor plano com menos tokens** (§4.2.1, Figura 3):

| | Codex | Terminus-2 |
|---|---|---|
| Win rate baseline → handbook | 28,3% → 38,3% (**+10,0**) | 26,7% → 45,6% (**+18,9**) |
| Tokens de planner por request | 0,102M → 0,089M (**−12,7%**) | 0,058M → 0,053M (**−8,6%**) |

Win rate sobe **e** custo cai. Isso mata a explicação alternativa óbvia (o
ganho vindo de mais budget de contexto) e é o que torna a mudança defensável
sob P2 (contexto mínimo viável) e P10 (SNR): a representação comportamental
não é contexto adicional, é contexto **melhor roteado**.

**Planner fraco alcança modelo forte** (§4.2.2, Tabela 1): todas as **24**
comparações de Recall/Precision/F1 melhoram, com ganho de F1 de 5,0 a 18,8
pts. Precision e recall sobem **juntos** — não é o caso de devolver mais
candidatos. E `Wrong` (fração de requests com zero overlap contra o plano de
referência) **nunca** aumenta, caindo até 25,9 pts.

**Onde o ganho aparece** (§4.2.3, Figura 5): as 6 comparações
harness × tipo favorecem o Handbook, de +16,3 a +33,3 pts. O maior ganho do
Terminus-2 é em requests **Search-Hostile** (+33,3) — aqueles cuja
implementação está onde busca por keyword não alcança. Esse é exatamente o
caso que a view `Z` cobre, e é o argumento central para HB-2.

## 3. O gap no nosso harness — diagnóstico por grafo

Antes desta mudança, a memória estrutural do harness era um grafo de **uma
camada**:

```
tipos de nó:     { module }
tipos de aresta: { imports }
origem:          prosa escrita à mão nos cards de módulo
validação:       nenhuma
```

O Handbook exige quatro tipos de nó e cinco de aresta. Formalmente
faltavam **3 tipos de nó** (`behavior`, `state`, âncora de unidade) e
**4 tipos de aresta** (`implements`, `reads`, `writes`,
`couples_via_state`).

Cobertura antes → depois:

| Conceito do paper | Antes | Depois |
|---|---|---|
| L1 visão de sistema | 🟡 Tech Spec (design-time) | 🟢 `BEHAVIORS.md` (modelo de execução) |
| L2 stages | 🔴 ausente | 🟢 `behaviors/<stage>.md` |
| L3 locators | 🟡 assinaturas em prosa | 🟢 `anchor` + `anchor_sha` |
| `Z` state register | 🔴 ausente | 🟢 `state-register.md` |
| Freeze de locator (R2) | 🔴 ausente | 🟢 `behavior-sync.sh` + check 15 |
| BGPD | 🔴 ausente | 🟢 Gate 0 + `behavior-localize.sh` |
| `Γ` (declarações de ação) | 🟡 coluna "Operação" | 🟢 coluna Γ + auditoria Γ-vs-Δ |
| Δ → resync | 🟢 `codemap-update.sh` | 🟢 + `behavior-sync.sh` |
| Coverage record `Y` | 🟡 warn parcial | 🟢 `BEHAVIORS.md` §3 + checks 15a/15b |
| Fase I por análise estática | 🔴 prosa, não AST | 🔴 **assumido** — ver §5 |

### O sintoma concreto: uma circularidade

O gap não era teórico. O bootstrap mínimo de story
([`05-execution/00-context-protocol.md`](05-execution/00-context-protocol.md))
mandava carregar o card de codemap **de cada path que o Plan Artifact
declara que vai tocar** — mas a §3 do Plan Artifact é justamente onde os
paths são declarados. Nada no harness guiava a descoberta inicial. O agente
resolvia por `grep` e intuição, sem registro, e o gate humano não tinha como
avaliar se a localização foi completa. É o gargalo do §1 do paper,
reproduzido no nosso fluxo. O Gate 0 (HB-4) é o que quebra o ciclo.

## 4. As 6 mudanças que o paper motivou

> Detalhes operacionais em cada arquivo citado.

### HB-1 — Behavior Map: a camada L1–L3 do CodeMap

- [`05-execution/16-behavior-map-protocol.md`](05-execution/16-behavior-map-protocol.md): protocolo novo. Define stage, contrato de âncora (`anchor`/`anchor_sha`/`status`), as regras R1/R2, e o ritual de criação/atualização/congelamento.
- [`templates/codemap/behavior-template.md`](templates/codemap/behavior-template.md): card L2 (propósito, gatilho, I/O, **casos excepcionais**, vizinhos) + entradas L3.
- [`../templates/docs/memory/codemap/BEHAVIORS.md`](../templates/docs/memory/codemap/BEHAVIORS.md): L1 — modelo de execução, índice de stages e o **coverage record `Y`** (§3).

Âncora é `<path>#<símbolo>`, **sem número de linha**, de propósito: o paper
(§B.4) usa fingerprint de corpo justamente para que um símbolo que só se
move conte como inalterado.

### HB-2 — State Register (`Z`)

- [`05-execution/17-state-register-protocol.md`](05-execution/17-state-register-protocol.md): protocolo da view `Z`, com a taxonomia de `kind` adaptada ao stack (cache-tag, cookie, db-column, db-policy, search-param, env-flag, queue, module-singleton).
- [`../templates/docs/memory/codemap/state-register.md`](../templates/docs/memory/codemap/state-register.md).

Esta é a mudança de maior alavancagem no nosso stack específico. Em
Next.js 16 + RSC + Supabase, o acoplamento que **importa** é quase sempre
invisível no grafo de imports: `revalidateTag`, cookie de sessão, política
RLS, feature flag, `searchParams`, coluna de status usada como guard. O modo
de falha clássico — mudar a transição de aprovação e esquecer de invalidar a
listagem — é precisamente uma aresta `couples_via_state` que ninguém
percorreu.

### HB-3 — `graph.json` v2 multicamada + traversal determinístico

- [`scripts/codemap-graph.sh`](scripts/codemap-graph.sh): nós ganham `kind` (`module` \| `behavior` \| `state` \| `file`), arestas ganham `implements`, `reads`, `writes` e o fecho `couples_via_state`. Compatibilidade retroativa preservada: nó de módulo mantém o campo `module`.
- [`scripts/behavior-localize.sh`](scripts/behavior-localize.sh): passos 2 e 4 do BGPD.
- [`scripts/_lib.sh`](scripts/_lib.sh): parsers compartilhados (`fm_list`, `l3_entries`, `state_blocks`, `module_imports`, `path_to_slug`).

A divisão de trabalho no `behavior-localize.sh` é a tradução direta do
invariante do paper (§B.4: *"model calls are limited to … classification,
file assignment, within-stage organization, and description revision. All
other operations are deterministic"*): o agente faz os passos **semânticos**
(1 e 3 — escolher stages e entradas) e a verificação (5); o script faz os
**determinísticos** (2 e 4). Nenhum script deste conjunto invoca LLM.

Stage citado no State Register sem card entra no grafo como nó
`status: unmapped` em vez de virar ponta pendurada — o paper (§A.2.2) é
explícito que atribuição a stage desconhecido fica **visível**, não é
forçada no stage mais próximo.

### HB-4 — BGPD como Gate 0 do Plan Artifact

- [`05-execution/06-plan-artifact-template.md`](05-execution/06-plan-artifact-template.md): nova **§0** com 5 blocos — stages-semente justificados, saída do script colada, **âncoras verificadas na fonte**, candidatos descartados **com motivo**, lacunas de localização declaradas. §3 ganha a coluna **Γ**; o checklist e o roteiro do Gate 1 humano passam a cobrar os dois.
- [`05-execution/06b-final-artifact-template.md`](05-execution/06b-final-artifact-template.md): §2 passa a comparar **Γ real vs. Γ declarado** e nova seção de integração com o Behavior Map (Δ não-vazio ⇒ resync).

§0.4 (descartados com motivo) é a parte que parece burocracia e não é:
descarte silencioso é exatamente como se perde o site espalhado, que é onde
o paper mede o maior ganho.

A auditoria Γ-vs-Δ tem um uso específico: **arquivo tocado que não estava no
plano é sinal de que o Gate 0 não localizou tudo**. Isso vira correção do
Behavior Map na mesma sessão — o único jeito de a representação melhorar em
vez de apodrecer.

### HB-5 — Revalidação de âncora, freeze e coverage record

- [`scripts/behavior-sync.sh`](scripts/behavior-sync.sh): Δ-driven (`git diff`), recalcula o fingerprint do corpo do símbolo, atualiza `anchor_sha`, marca `status: frozen` no que não resolve e imprime o bloco pronto para o coverage record. `--all` para auditoria completa; sem `--write` é dry-run.
- [`scripts/validate.sh`](scripts/validate.sh): checks 15, 15a e 15b — âncora `active` apontando para arquivo inexistente é **fail**; referência pendurada entre State Register e card de stage é **fail**; congelada, sem `anchor_sha`, stage sem âncora ativa e arquivo público não reivindicado são **warn**.

O fingerprint é `sha256` do corpo do símbolo normalizado (indentação, linhas
vazias e comentários removidos), 8 hex. Propriedade verificada em fixture:
mover o símbolo no arquivo **não** muda o fingerprint; alterar uma linha do
corpo muda. É a propriedade que o paper obtém com AST, alcançada aqui com
varredura de indentação.

Por que referência pendurada é fail e não warn: o passo 2 do BGPD **confia**
nela para expandir. Uma aresta `Z` que aponta para stage que não declara o
estado de volta produz expansão silenciosamente incompleta — pior que a
ausência das duas pontas, porque parece cobertura.

### HB-6 — Princípio, diagramas e wiring

- [`00-architecture-and-flow.md`](00-architecture-and-flow.md): novo **P13 — Localização de comportamento precede planejamento**; §5 (camadas de memória) passa a distinguir a sub-camada comportamental da estrutural; §6 (ciclo da story) ganha o Gate 0.
- [`00-architecture-diagrams.md`](00-architecture-diagrams.md): diagrama do grafo multicamada + diagrama do traversal BGPD.
- [`../SKILL.md`](../SKILL.md): §C item 19, §D passo de Gate 0 e de resync, §F tabela de scripts.
- [`README.md`](README.md), [`../../CHANGELOG.md`](../../CHANGELOG.md), e a nota de referência em `kaizen/references/`.

## 5. O que o paper traz e nós **não** implementamos

Por honestidade intelectual — e porque a diferença muda o que se pode
esperar da nossa versão.

**A Fase I não é análise estática.** O paper constrói o grafo de programa
com adaptadores de parsing por linguagem, extraindo funções, assinaturas,
line ranges, classes envolventes e acessos a estado observados. Nosso
`codemap-graph.sh` deriva o grafo da **prosa** dos cards do CodeMap. A
consequência é direta: **as âncoras são declaradas pelo agente da story, não
descobertas pelo pipeline.** Mantivemos R2 (revalidação e freeze
determinísticos) e Δ→resync; abrimos mão da construção automática.

Isso é uma degradação real, não uma equivalência disfarçada. O que ela
custa: uma âncora que *deveria* existir e nunca foi declarada é invisível —
nenhum script a inventa. O que a mitiga: o check 15b (arquivo público não
reivindicado por nenhum stage) transforma essa ausência em warn visível, e o
Γ-vs-Δ do Final Artifact transforma cada surpresa de execução em correção do
mapa. É vigilância por coverage, não por parsing.

**A Fase II não tem loop propose-review.** O paper roda rodadas de proposta
e revisão por modelo, com budget em `Θ`, revisando tanto as atribuições
quanto a própria estrutura de stages (adicionar, remover, fundir, dividir).
Nós fazemos o seed na fase Spec, à mão, e refinamos por story. Custo: a
qualidade do skeleton de stages depende de quem escreveu a Spec.

**Sem regiões contíguas dentro de função.** O paper permite que uma função
seja dividida em regiões, cada uma atribuída a um stage diferente
(§A.2.1). Nossa unidade mínima é o símbolo. Um símbolo que serve a dois
comportamentos de forma confusa é, para nós, sinal de refactor — não motivo
para âncora mais fina.

**Sem detecção de rename por fingerprint cross-repo.** O paper casa
assinatura e corpo para detectar rename e normalizá-lo como remove+add
(§B.4). Nós tratamos rename como freeze: a âncora antiga não resolve, congela,
e o agente declara a nova. Mais barulhento, mas nunca silenciosamente errado.

**Sem rebuild completo automático.** Quando o stage skeleton não acomoda mais
a mudança, o paper re-roda a Algoritmo 2 inteira. Nós dependemos do humano
decidir reorganizar os stages — o que, num harness de produto onde o skeleton
tem 8–25 stages e muda por sprint, é razoável.

**A escala avaliada é outra.** Codex tem 2.267 arquivos e 34.363 funções;
Terminus-2 tem 6 arquivos. Nosso alvo é um produto Next.js de porte médio —
mais perto do Terminus-2, que no paper é justamente onde o ganho foi maior
(+18,9 pts vs. +10,0). Isso é encorajador mas não é evidência: não medimos o
nosso caso.

## 6. Como falsificar esta mudança

O Change Contract
([`12-harness-evolution/00-change-contract.md`](12-harness-evolution/00-change-contract.md))
exige critério de falsificação. Para HB-1…HB-5, três sinais, todos
disponíveis na telemetria e nos artefatos que já produzimos:

1. **Γ-vs-Δ.** Se depois de 2 sprints com Behavior Map a taxa de "arquivo
   tocado fora do plano" **não** cair, o Gate 0 não está localizando — está
   só documentando o que o agente já ia fazer. Sintoma esperado nesse caso:
   §0.4 (descartados) vazia em quase todo plano.
2. **`gate_failed` e `human_intervention` por sprint.** O mecanismo alegado é
   plano melhor. Se a contagem de correção no Gate 2 ficar estável, o ganho
   do paper não transferiu para o nosso regime (que é HITL e de escala
   menor).
3. **Custo de manutenção do mapa.** Se o número de entradas `frozen`
   crescer monotonicamente sprint após sprint, o Behavior Map está sendo
   escrito e não mantido — vira a prosa envelhecida que P6
   ("externalização não é gratuita") existe para prevenir. Nesse caso a
   ação é **reduzir** o número de stages, não abandonar a camada.

Rollback: as 6 mudanças são aditivas. Remover `behaviors/`,
`state-register.md`, os dois scripts novos e os checks 15/15a/15b devolve o
harness ao estado anterior; o `graph.json` v2 degrada para v1 sozinho (sem
cards de behavior, o script emite apenas nós `module` e arestas `imports`).
A §0 do Plan Artifact aceita explicitamente a declaração "Behavior Map
ausente".

## 7. Próximos passos sugeridos

Só depois de ≥2 sprints com Behavior Map em produção:

1. Medir os três sinais da §6. Se (1) e (2) forem positivos e (3) estável,
   a próxima fronteira é a **Fase I real**: um script de análise estática
   (tree-sitter ou o compilador de TS) que descubra âncoras em vez de
   confiar na declaração. É o gap que mais nos separa do paper.
2. Catalogar os `couples_via_state` que mais aparecem em §0.2. Padrão
   recorrente (ex.: "toda mutação de lista invalida tag") vira invariante em
   ADR ou lint, não entrada de mapa.
3. Avaliar se o número de stages converge. Oscilação entre sprints indica
   que o conceito de stage não está claro para o produto — o que se corrige
   na Spec, não no protocolo.

O paper fecha (§5) apontando para *harness self-evolving*: usar o handbook
como memória comportamental compartilhada para um agente fechar sozinho o
ciclo localizar → planejar → executar → resincronizar. Isso converge com o
"Evolution Agent autônomo" já no nosso roadmap v1.0 via Lee et al. — e o
Behavior Map é a estrutura de dados que faltava para ele ter onde pisar. A
pré-condição continua a mesma: dados de ≥2 sprints antes de automatizar.
