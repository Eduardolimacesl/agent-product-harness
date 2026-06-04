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

**Nota do módulo = a pior dimensão** (o elo fraco define a saúde). Um módulo
com Correção A mas Conformidade D é **D** — a violação arquitetural é o que
vai custar caro depois.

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

Lê o frontmatter `quality:` de todos os módulos do CodeMap e imprime a
distribuição (quantos A/B/C/D) e a **lista ordenada do pior para o melhor**.
Uma sessão nova lê isso e sabe, em segundos, onde aplicar esforço de
limpeza primeiro — sem reabrir o histórico.

```
Quality snapshot — docs/memory/codemap/modules/
  A: 4   B: 2   C: 1   D: 1   ?: 0
Pior → melhor:
  [D] application-billing-charge   (conformidade: import direto de infra)
  [C] domain-pricing               (cobertura: sem edge cases)
  [B] ...
```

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
