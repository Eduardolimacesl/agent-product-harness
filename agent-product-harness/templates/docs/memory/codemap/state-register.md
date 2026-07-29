# State Register (`Z`)

> Estados que **cruzam fronteiras de stage** — escritos num stage e lidos
> em outro. É o que o grafo de imports não mostra.
>
> Protocolo: `<skill>/references/05-execution/17-state-register-protocol.md`.
> Origem: Wang et al. 2026, *Harness Handbook* (arXiv:2607.13285) §3.1.

## Regras

- Um bloco por estado. `written_by` / `read_by` citam **`stage-id`** do
  Behavior Map, nunca paths.
- Consistência bidirecional é obrigatória: o `state-id` daqui tem de
  aparecer em `reads_state:` / `writes_state:` do frontmatter de cada
  stage citado. `validate.sh` falha se divergir.
- Estado **local** ao stage não entra aqui — vai em §2 do card do stage.

## Registros

- id: `<state-id>`
  kind: `<cache-tag | cookie | db-column | db-policy | search-param | env-flag | queue | module-singleton>`
  locator: `<nome no runtime: tag:..., cookie name, tabela.coluna, nome da policy>`
  written_by: [`<stage-id>`]
  read_by: [`<stage-id>`]
  invariant: <1 linha — a regra que faz este acoplamento importar>
  evidence: `<story-id>`

<!-- Adicione novos blocos abaixo, mantendo o formato exato acima:
     codemap-graph.sh faz o parse por linha e behavior-localize.sh
     depende dele para o passo 2 do BGPD. -->
