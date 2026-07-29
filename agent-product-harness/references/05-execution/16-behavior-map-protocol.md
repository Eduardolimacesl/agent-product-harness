# Behavior Map Protocol — `docs/memory/codemap/behaviors/`

> Camada **comportamental** do CodeMap. Responde *"onde vive o comportamento
> X?"* — pergunta que o índice de módulos (`modules/*.md`) não responde.
>
> Origem: Wang et al. 2026, *Harness Handbook* (arXiv:2607.13285) §3.1.
> Racional e escopo do que **não** trouxemos:
> [`../00-paper-analysis-handbook.md`](../00-paper-analysis-handbook.md).

## 1. O problema — behavior localization

Um pedido de mudança descreve **o que** o sistema deve fazer. O repositório
está organizado por **arquivo, função e módulo**. Antes de planejar
qualquer edição, alguém tem de recuperar esse mapeamento: encontrar
*todos* os sites que implementam o comportamento pedido. O paper chama isso
de **behavior localization** e mostra que é o gargalo — não a geração do
diff (§1).

O CodeMap de módulos (`10-codemem-protocol.md`) é **implementation-centric**:
indexa interface pública por path. Ele é excelente para "quem consome este
símbolo?" e inútil para "onde está o fluxo de aprovação de inspeção?".
Wang et al. §2.3 classifica representações desse tipo como insuficientes
justamente por não mostrarem como as peças se combinam para produzir o
comportamento.

Sintoma concreto que este protocolo corrige: havia uma **circularidade**
entre [`10-codemem-protocol.md`](10-codemem-protocol.md) §6 ("carregue o
codemap de cada path que o plano declara") e o Plan Artifact §3 (que
precisa declarar os paths). Nada guiava a descoberta inicial. O Behavior
Map é a entrada que faltava.

## 2. A representação — L1 → L2 → L3 + Z

Quatro artefatos, três níveis de disclosure progressivo:

| Nível | Arquivo | Responde |
|---|---|---|
| **L1** | `docs/memory/codemap/BEHAVIORS.md` | modelo de execução do produto + índice de stages |
| **L2** | `docs/memory/codemap/behaviors/<stage-id>.md` (frontmatter + §1–§4) | responsabilidade, gatilho, I/O, estados e vizinhos de **um** stage |
| **L3** | seção `## Unidades (L3)` dentro do arquivo do stage | entradas com **âncora de código** verificável |
| **Z** | `docs/memory/codemap/state-register.md` | estados que **cruzam** fronteiras de stage |

`Z` tem protocolo próprio: [`17-state-register-protocol.md`](17-state-register-protocol.md).

Template do L2/L3: [`../templates/codemap/behavior-template.md`](../templates/codemap/behavior-template.md).

### 2.1 O que é um "stage"

Um stage é uma **etapa observável do modelo de execução do produto**, não
uma pasta. Regra prática para Next.js: um stage é um ponto onde o controle
troca de mão ou o estado muda de forma observável.

Exemplos válidos de stage-id:

```
request-auth          ← proxy.ts + verificação de sessão
inspection-create     ← form → Server Action → domínio → persistência
inspection-approve    ← transição de estado + efeitos (notificação, cache)
cache-revalidation    ← revalidateTag / revalidatePath e quem os dispara
billing-webhook       ← ingestão de evento externo → reconciliação
```

Anti-exemplos (são módulos, não stages): `lib-utils`, `components-ui`,
`domain-types`.

Granularidade: **8–25 stages** para um produto de porte médio. Menos que 8
e o L2 não discrimina nada; mais que 25 e a seleção de stage no BGPD volta
a ser busca.

### 2.2 Duas regras que sustentam a representação

Ambas vêm do paper §3.1 e são **não negociáveis** — sem elas o Behavior
Map viraja prosa que envelhece.

**R1 — Progressive disclosure.** O leitor desce de L1 a L3 **só** quando a
tarefa exige. O corpo de uma entrada L3 (excerto, invariantes) é aberto
por demanda; o índice expõe apenas resumo + âncora. Isto é a aplicação de
P2 (contexto mínimo viável) e P8 (módulos competem pelo context window) à
nova camada.

**R2 — Behavior–implementation alignment.** Toda entrada L3 `active` tem
de **resolver no repositório atual**. Se a âncora não revalida, a entrada
é marcada `frozen` e **excluída da localização** até ser refrescada. O
repositório continua sendo a autoridade sobre implementação; o Behavior
Map só guia a busca.

> `behavior-sync.sh` implementa R2 de forma determinística. Ver §5.

## 3. Âncoras (L3) — o contrato

Cada entrada L3 carrega:

```markdown
- id: `approve-transition`
  anchor: `src/domain/inspections/inspection.ts#approve`
  anchor_sha: `a1b2c3d4`
  status: active
  evidence: US-014
  resumo: aplica a transição pending → approved e valida o invariante de prazo.
```

| Campo | Regra |
|---|---|
| `id` | slug único **dentro do stage** |
| `anchor` | `<path>#<símbolo>` — path relativo à raiz do repo; símbolo é função/action/component/hook exportado. Sem número de linha (linha envelhece; símbolo não) |
| `anchor_sha` | 8 primeiros hex do `sha256` do **corpo do símbolo** normalizado. Calculado por `behavior-sync.sh --write`; nunca à mão |
| `status` | `active` \| `frozen`. Só `active` entra na localização |
| `evidence` | story/bug que criou ou revalidou a entrada |
| `resumo` | 1 linha. É o que o BGPD lê antes de decidir abrir o corpo (R1) |

**Sem número de linha, deliberadamente.** O paper (§B.4) usa fingerprint
de corpo de função justamente para que uma função que só *se move* conte
como inalterada. Âncora por símbolo + hash de corpo dá a mesma propriedade
sem exigir parser AST.

### 3.1 Um símbolo pode estar em mais de um stage

É esperado e não é duplicação: uma Server Action pode participar de
`inspection-create` (caminho felizes) e de `cache-revalidation` (efeito).
O paper permite explicitamente que uma unidade pertença a vários stages,
inteira ou por regiões contíguas (§A.2.1). Nossa degradação: **sem
regiões** — a unidade mínima é o símbolo. Quando um símbolo serve a dois
comportamentos de forma confusa, isso é sinal de refactor, não de âncora
mais fina; registre em `## Notes` do stage.

## 4. Ritual — quando criar, atualizar, congelar

### 4.1 Criar stage

**Sim, cria** quando a story introduz uma etapa observável nova do fluxo:
novo Server Action público com efeito de domínio, novo webhook, nova
transição de estado, novo ponto de invalidação de cache.

**Não cria** para: helper interno, componente de apresentação,
refactor mecânico, teste, fixture.

O primeiro Behavior Map do produto nasce na **fase Spec** (a partir de
`00-tech-spec.md` + `02-domain-model.md`), não na primeira story — é o
`S0` (seed skeleton) do paper §A.2.1. Stories subsequentes o refinam.

### 4.2 Atualizar (DoD da story)

Ao lado do ritual de codemap de módulos, antes de `status: done`:

1. `bash <skill>/references/scripts/behavior-sync.sh --write`
   — revalida âncoras dos arquivos que a story tocou, congela o que não
   resolve, e lista o que precisa de atenção humana.
2. Para cada entrada listada como `frozen` ou `unmapped`: refrescar a
   âncora, ou registrar em `## Notes` por que o comportamento saiu.
3. Se a story criou um stage novo: criar o arquivo a partir do template e
   adicioná-lo ao índice em `BEHAVIORS.md`.
4. `bash <skill>/references/scripts/codemap-graph.sh` — regenera
   `graph.json` já com as camadas `behavior` e `state`.

O agente da story preenche **na mesma sessão** — ele já tem o contexto.
`behavior-sync.sh` **não** invoca LLM (mesma disciplina de
`codemap-update.sh`).

### 4.3 Congelar vs. remover

`frozen` **não** é lixo: é um registro honesto de "havia comportamento
aqui e a âncora não resolve mais". O paper é explícito — conteúdo que não
pode ser classificado é **congelado, não adivinhado** (§B.4, *conservative
handling*).

Remova a entrada apenas quando o comportamento deixou de existir, e
registre a remoção em `## Notes` do stage. Stage inteiro sem nenhuma
entrada `active` por 2 sprints → arquivar em `behaviors/_archive/`.

## 5. Como o agente usa — BGPD

**Behavior-Guided Progressive Disclosure** (paper §3.3.1) é o que
transforma o Behavior Map em localização. É o **Gate 0** do ciclo de story
([`06-plan-artifact-template.md`](06-plan-artifact-template.md) §0).

```
1. seleção de stage      ← agente lê L1 (BEHAVIORS.md) + índice L2      [semântico]
2. expansão por estado   ← segue Z: stages que leem/escrevem os mesmos estados
3. seleção de entradas   ← escolhe entradas L3 dos stages selecionados   [semântico]
4. expansão por chamada  ← 1-hop no grafo de imports do graph.json
5. verificação na fonte  ← abre o repo, confirma cada âncora             [obrigatório]
```

Passos 2 e 4 são **determinísticos** e rodam por script:

```bash
bash <skill>/references/scripts/behavior-localize.sh inspection-approve
```

O script recebe os stages-semente (passo 1, escolhidos pelo agente) e
imprime o conjunto candidato completo — stages acoplados por estado,
âncoras `active` e módulos alcançados a 1-hop. Passos 1 e 3 são
semânticos e ficam com o agente; passo 5 é leitura do repo. Essa divisão
é o invariante do paper: **chamadas de modelo só nos passos semânticos, o
resto determinístico** (§B.4).

O passo 2 é o que mais paga. Ele recupera acoplamento **invisível no grafo
de imports** — um valor escrito num stage e lido vários stages depois. No
paper é onde aparecem os maiores ganhos (requests *Search-Hostile*:
+33,3 pts de win rate). Em Next.js é exatamente cache tag, cookie de
sessão, política RLS e feature flag.

### 5.1 O que o agente **não** faz

- Não carrega `behaviors/` inteiro. Carrega L1 + os arquivos dos stages
  selecionados (R1 / P8).
- Não usa âncora `frozen` como site de edição (R2).
- Não confia em âncora sem abrir a fonte. O Behavior Map guia; o repo
  decide (paper §3.1: *"the repository therefore remains the authority"*).

## 6. Relação com as outras camadas

| Camada | Granularidade | Pergunta que responde |
|---|---|---|
| Tech Spec §0–§15 | decisão arquitetural | por que é assim |
| **Behavior Map (este)** | **stage → âncoras** | **onde vive o comportamento X** |
| State Register (`Z`) | estado compartilhado | quem escreve e quem lê este estado |
| CodeMap módulos | interface pública por path | qual a interface e quem consome |
| `_summary.md` por fase | narrativa | o que aconteceu na fase |
| `telemetry.jsonl` | eventos | o que o harness mediu |

Não se substituem. CodeMap de módulos é **estrutural** ("qual a forma do
código"); Behavior Map é **comportamental** ("qual a forma da execução").
O paper mantém os dois: o grafo de programa (estrutural) é insumo da
expansão por chamada, dentro de uma navegação que começa comportamental.

## 7. Anti-padrões

- ❌ Um stage por pasta. Isso reconstrói o índice de módulos com outro
  nome e não adiciona informação.
- ❌ Âncora com número de linha. Envelhece no primeiro `import` novo.
- ❌ `anchor_sha` escrito à mão. Use `behavior-sync.sh --write`.
- ❌ Deletar entrada que não revalida. Congele — a informação de que
  *havia* comportamento ali é o sinal.
- ❌ Preencher o Behavior Map como documentação retroativa ao fim da
  sprint. Ele é insumo do **próximo** Gate 0; atrasado, é só prosa.
- ❌ Pular o passo 5 do BGPD porque "a âncora está com `status: active`".
  `active` significa que resolvia no último sync, não que ainda é
  relevante para *este* pedido.
