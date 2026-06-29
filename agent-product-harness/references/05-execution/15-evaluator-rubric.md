# Evaluator Rubric & Quality Document

> Avaliação reproduzível e saúde rastreável por módulo. A rubrica torna o
> "está bom?" uma pontuação estruturada (avaliadores diferentes chegam a
> notas próximas). O Quality Document (acoplado ao CodeMap) torna a
> degradação **visível e priorizável** — só se conserta o que se sabe que
> está apodrecendo.

## 1. Por que rubrica

Sem rubrica, avaliar qualidade vira misticismo: cada review usa um critério
implícito e o resultado não é comparável entre stories nem entre
avaliadores. A rubrica transforma julgamento subjetivo em **evidência
estruturada** — as mesmas dimensões, a mesma escala, toda vez.

Ela complementa o Evidence Bundle (Gate 2): o Bundle diz *o que foi
verificado*; a rubrica atribui uma *nota por dimensão* a partir dessa
evidência.

## 2. A rubrica (dimensões × escala A–D)

| Dimensão | A | B | C | D |
|----------|---|---|---|---|
| **Correção** | todos os testes passam (unit+integ+e2e relevante) | fluxo principal passa | parcial | build/test falha |
| **Conformidade arquitetural** | sem violação de fronteira | desvio menor | desvio óbvio | violação séria (ex.: import proibido) |
| **Cobertura de teste** | principal + edge | só principal | esqueleto | nenhuma |
| **Legibilidade p/ agente** | interface óbvia, codemap atual | mínima fricção | exige reler código | indecifrável sem autor |
| **Estabilidade** | sem teste flaky | 1 flaky conhecido | flaky recorrente | quebra intermitente |
| **Simplicidade** | corpo curto, baixa ciclomática, 1 responsabilidade | corpo modesto, branches localizados | "god module" parcial; precisa segmentar | spaghetti, alta ciclomática, múltiplas responsabilidades |
| **Custo de contexto** | módulo legível em ≤ 1 leitura de arquivo principal | precisa de 2–3 arquivos para entender | rede de deps obriga muitas leituras | exige carregar metade do módulo para qualquer mudança |

> **As 2 últimas dimensões** (Simplicidade, Custo de contexto) foram
> adicionadas inspiradas no eixo de "context cost" da Pareto frontier
> em Lee et al. 2026 (Meta-Harness §3, Figura 3): a métrica isolada de
> correção esconde módulos que custam caro para o agente operar mesmo
> que funcionem. Ambas são opcionais para módulos legados — quando não
> avaliadas, ficam `?` e não pesam no Pareto.

**Nota agregada do módulo (`quality:`) = a pior dimensão** (o elo fraco
define a saúde). Um módulo com Correção A mas Conformidade D é **D** — a
violação arquitetural é o que vai custar caro depois.

### 2.1 Pareto frontier (camada complementar)

A nota "worst dimension" é boa para um sinal de alarme único, mas
esconde trade-offs reais: um módulo `(A, A, A, A, A, C, C)` e outro
`(B, B, B, B, B, A, A)` recebem notas únicas D e B mesmo que **nenhum
domine o outro** quando se olha todas as dimensões. Lee et al. 2026 §3
mostra que comprometer-se com um escalar único antes da hora descarta
candidatos legitimamente bons em eixos diferentes.

**Regra de dominância:** módulo X domina módulo Y se X é ≥ Y em **toda**
dimensão e estritamente > Y em **pelo menos uma**. Módulo é **Pareto
frontier** quando nenhum outro o domina.

Cada módulo carrega no frontmatter, além de `quality:`, um campo
adicional **opcional**:

```yaml
quality: A | B | C | D | ?
quality_rationale: <1 linha — qual dimensão puxou a nota>
quality_reviewed_at: <YYYY-MM-DD>
quality_dims:                # opcional, mas necessário para entrar no Pareto
  correction: A | B | C | D | ?
  architecture: A | B | C | D | ?
  coverage: A | B | C | D | ?
  agent_readability: A | B | C | D | ?
  stability: A | B | C | D | ?
  simplicity: A | B | C | D | ?
  context_cost: A | B | C | D | ?
pareto_status: frontier | dominated | ?    # computado por quality-report.sh
```

`quality-report.sh` lê `quality_dims` e calcula `pareto_status` para
cada módulo, imprimindo dois blocos: a distribuição clássica
(pior-dimensão) **e** a lista de módulos na fronteira. Módulos sem
`quality_dims` ficam `?` no Pareto e aparecem apenas no bloco clássico.

## 3. Quando se avalia

- **No Gate 2 de cada story** que tocou um módulo público: o agente propõe
  a nota por dimensão a partir do Evidence Bundle; o humano confirma/ajusta.
- **No fechamento da sprint** (`_summary.md` §5): roda-se
  `quality-report.sh` para um snapshot agregado. O módulo de pior nota é o
  candidato nº 1 a refactor na próxima sprint.

A nota é **descritiva**, não punitiva: serve para priorizar, não para
culpar. Um C honesto é melhor que um A otimista.

## 4. Quality Document = CodeMap + nota

Não criamos um documento de qualidade separado — ele seria mais um arquivo
para apodrecer fora de sincronia. A nota vive **onde o módulo já é
descrito**: no frontmatter da entrada do CodeMap
(`docs/memory/codemap/modules/<slug>.md`), nos campos:

```yaml
quality: A | B | C | D | ?        # ? = ainda não avaliado
quality_rationale: <1 linha — qual dimensão puxou a nota>
quality_reviewed_at: <YYYY-MM-DD>
```

E numa seção `## Quality` com as cinco dimensões. Assim a saúde do módulo é
atualizada **no mesmo ritual** que já atualiza sua interface (CodeMem
Protocol §5) — uma fonte de verdade, não duas.

> Módulo sem `quality:` (ou `?`) gera **warn** em `validate.sh` (#14): a
> nota é esperada, mas não bloqueia (um módulo recém-criado pode ainda não
> ter sido avaliado).

## 5. Como priorizar — `quality-report.sh`

```bash
bash <skill>/references/scripts/quality-report.sh
```

Lê o frontmatter `quality:` e `quality_dims:` de todos os módulos do
CodeMap e imprime **dois blocos**:

1. **Quality snapshot (worst-dimension)** — distribuição A/B/C/D + lista
   pior→melhor. Sinal de alarme rápido: módulos D/C são candidatos a
   refactor imediato.
2. **Pareto frontier (trade-off honesto)** — módulos não-dominados em
   `quality_dims`. Lista a fronteira; os demais são marcados
   `dominated by <slug>`. Quando há trade-off legítimo (ex.: módulo
   simples mas com cobertura média vs. módulo robusto mas complexo),
   os dois aparecem na frontier — não força escolha falsa.

```
Quality snapshot — docs/memory/codemap/modules/
  A: 4   B: 2   C: 1   D: 1   ?: 0
Pior → melhor:
  [D] application-billing-charge   (conformidade: import direto de infra)
  [C] domain-pricing               (cobertura: sem edge cases)
  [B] ...

Pareto frontier (sobre quality_dims; 6 módulos avaliados):
  ★ domain-pricing                (A,A,C,A,A,A,A — domina cobertura média mas simples)
  ★ application-checkout          (A,A,A,B,A,B,A — robusto, custo de contexto OK)
  ★ ui-button                     (A,A,A,A,A,A,A)
  · application-billing-charge    dominated by application-checkout
  · ...
  ? legacy-export                 sem quality_dims preenchido — fora da análise

Pareto: 3 módulos na fronteira / 6 avaliados.
```

> A fronteira não é "melhor que o ranking de pior-dimensão" — é
> **complementar**. Quando os dois apontam o mesmo módulo (D no
> worst-dim **e** dominado no Pareto), refactor desse é prioridade
> máxima. Quando divergem (ex.: módulo B no worst-dim mas na frontier
> Pareto), o módulo está "no trade-off certo" mesmo sem ser perfeito.

## 6. Relação com a telemetria

A rubrica é qualitativa (por módulo, atribuída por humano+agente); a
telemetria é quantitativa (eventos do processo: plan-rejection, gates
falhados). São complementares: telemetria mostra *onde o processo trava*;
a rubrica mostra *onde o código está fraco*. Juntas alimentam o Change
Contract quando uma área concentra dívida.

## 7. Anti-padrões

- ❌ Criar um `quality.md` paralelo ao CodeMap — duas fontes divergem.
- ❌ Nota média em vez do pior caso — esconde o elo fraco.
- ❌ Inflar nota para "fechar" a story — a nota não é gate de `done`
  (isso é o Done Gate); é instrumento de priorização honesto.
- ❌ Deixar `quality: ?` para sempre — avalie no Gate 2 da próxima story
  que tocar o módulo.
- ❌ Usar Pareto frontier para esconder D na worst-dimension — "está
  na frontier" não cancela "tem D em conformidade". Pareto é
  complementar, não absolvição.
- ❌ Preencher `quality_dims` sem ter olhado o código — A em todas as
  dimensões "por reflexo" é pior que `?` (que pelo menos sinaliza
  honestidade).
