# CodeMap — `docs/memory/codemap/`

> Índice estrutural do produto. Camada 2 da memória do harness.
> Protocolo: `<skill>/references/05-execution/10-codemem-protocol.md`.

## Estrutura

Duas camadas complementares: **estrutural** (por módulo) e
**comportamental** (por stage de execução).

```
docs/memory/codemap/
├── README.md            ← este arquivo
├── modules/             ← ESTRUTURAL: um .md por módulo público
│                           "qual a interface e quem consome"
├── BEHAVIORS.md         ← COMPORTAMENTAL L1: modelo de execução + índice
├── behaviors/           ← COMPORTAMENTAL L2/L3: um .md por stage
│                           "onde vive o comportamento X" + âncoras de código
├── state-register.md    ← view Z: estado compartilhado entre stages
└── graph.json           ← grafo multicamada (gerado; não editar à mão)
```

As duas camadas **não** competem. O BGPD começa comportamental (stage →
âncora) e termina estrutural (expansão 1-hop no grafo de imports).
Protocolos:
`<skill>/references/05-execution/16-behavior-map-protocol.md`
e
`<skill>/references/05-execution/17-state-register-protocol.md`.

## Allowlist de "módulos públicos"

Apenas paths nesta lista geram entrada em `modules/`. Editar via PR.

```yaml
include:
  - src/domain/**/*
  - src/application/**/*
  - src/contracts/**/*
  - app/(app)/**/actions.ts
exclude:
  - "**/*.test.ts"
  - "**/*.spec.ts"
  - "**/__fixtures__/**"
  - "**/*.d.ts"
```

## Ritual

Toda story que cria/altera interface pública em path da allowlist roda
`codemap-update.sh <story-id>` antes de fechar (via `close-story.sh`), e
atribui a nota `quality:` à entrada (Gate 2).

Na mesma passada, resincroniza a camada comportamental — diff não-vazio
sempre dispara:

```bash
bash <skill>/references/scripts/behavior-sync.sh --write
bash <skill>/references/scripts/codemap-graph.sh
```

## Uso em stories futuras

O bootstrap mínimo carrega **`BEHAVIORS.md`** (L1) — é por ali que o Gate 0
começa. Depois carrega **seletivamente** os cards de stage que
`behavior-localize.sh` listou e os módulos das âncoras verificadas. Nunca
carregue `behaviors/` nem `modules/` inteiro: a razão de existir de um índice
é não precisar disso.

```bash
# 1. leia BEHAVIORS.md e escolha os stages-semente
bash <skill>/references/scripts/behavior-localize.sh <stage-id>…
# 2. abra os cards e as âncoras listadas; VERIFIQUE na fonte
# 3. preencha a §0 do Plan Artifact
```

## Quality Document

Cada `modules/<slug>.md` carrega a saúde do módulo no frontmatter
(`quality: A|B|C|D|?`) — o CodeMap **é** o Quality Document. Para o
snapshot agregado (distribuição + pior-para-melhor):

```
bash <skill>/references/scripts/quality-report.sh
```

Rubrica e dimensões: `<skill>/references/05-execution/15-evaluator-rubric.md`.
