# State Register Protocol — `docs/memory/codemap/state-register.md`

> A view **`Z`** do Harness Handbook: estados que **cruzam fronteiras de
> stage**. Recupera acoplamento que o grafo de imports não mostra.
>
> Origem: Wang et al. 2026, *Harness Handbook* (arXiv:2607.13285) §3.1 e
> §3.3.1. Protocolo irmão:
> [`16-behavior-map-protocol.md`](16-behavior-map-protocol.md).

## 1. Por que esta view existe separada

O grafo de imports responde "A chama B". Ele é **cego** para o caso em que
A escreve um valor e B o lê muitos stages depois, sem nunca se importarem.
O paper descreve exatamente esse caso:

> *"This step recovers behavior that is structurally distant yet mutually
> dependent, such as a value written in one stage and consumed several
> stages later."* (§B.1)

É a razão de o ganho maior do paper aparecer em requests **Search-Hostile**
(+33,3 pts de win rate no Terminus-2): o comportamento relevante está em
lugar que busca por keyword e grafo de chamada não alcançam.

No stack deste harness (Next.js 16 + RSC + Supabase) esse acoplamento é a
regra, não a exceção:

| Estado compartilhado típico | Escrito em | Lido em |
|---|---|---|
| cache tag (`revalidateTag`) | Server Action de mutação | RSC de listagem, N stages depois |
| cookie de sessão | stage de auth | todo stage autenticado |
| política RLS | migration | toda query, implicitamente |
| feature flag | config/env | qualquer branch de comportamento |
| `searchParams` | navegação/URL | RSC + Server Action |
| coluna de status de domínio | transição de estado | guards de outras transições |
| fila / job pendente | enqueue | worker, fora do request |

Nenhum desses aparece como aresta `imports`. **Todos** aparecem como
aresta `reads`/`writes` no `graph.json` v2.

## 2. Formato de um registro

Um bloco por estado, em `docs/memory/codemap/state-register.md`:

```markdown
- id: `inspection-list-cache`
  kind: cache-tag
  locator: `tag:inspections`
  written_by: [`inspection-create`, `inspection-approve`]
  read_by: [`inspection-list`, `dashboard-metrics`]
  invariant: toda mutação que muda a lista precisa invalidar esta tag.
  evidence: US-014
```

| Campo | Regra |
|---|---|
| `id` | slug estável. Referenciado por `reads_state:`/`writes_state:` nos stages e por `graph.json` |
| `kind` | `cache-tag` \| `cookie` \| `db-column` \| `db-policy` \| `search-param` \| `env-flag` \| `queue` \| `module-singleton` |
| `locator` | como o estado é nomeado no código: nome da tag, nome do cookie, `tabela.coluna`, nome da policy, chave do param. **Não** é path de arquivo |
| `written_by` | lista de `stage-id` que escrevem/invalidam |
| `read_by` | lista de `stage-id` que dependem do valor |
| `invariant` | 1 linha: a regra que faz o acoplamento importar. Se você não consegue escrever, provavelmente não é estado compartilhado |
| `evidence` | story/bug que registrou |

**Consistência bidirecional é obrigatória.** Se `stage-A` aparece em
`written_by` de `S`, então `S` tem de estar em `writes_state:` do
frontmatter de `stage-A`. `validate.sh` falha quando as duas pontas
divergem — referência pendurada de um lado é pior que ausência dos dois,
porque o BGPD confia nela para expandir.

## 3. Quando registrar

**Sim, registra** quando o valor é escrito num stage e lido em outro:

- nova cache tag ou `revalidatePath`;
- novo campo de sessão/cookie;
- nova coluna que outros fluxos usam como guard (`status`, `approved_at`,
  `deleted_at`);
- nova policy RLS;
- nova flag que muda comportamento;
- nova fila/job.

**Não registra**: estado local do stage (variável, state de componente,
resultado intermediário), tipo/constante sem semântica de runtime, cache
puramente interno a uma função.

Regra de corte: **se ninguém fora do stage depende do valor, é estado
local** — vai em §2 do card do stage, não aqui.

## 4. Ritual

Nasce na **fase Spec** junto com o seed do Behavior Map (a partir de
`00-tech-spec.md` §contratos e `02-domain-model.md` §invariantes). Depois:

1. Story que cria estado compartilhado adiciona o bloco e atualiza
   `reads_state:`/`writes_state:` dos stages envolvidos — **na mesma
   sessão**.
2. `bash <skill>/references/scripts/codemap-graph.sh` regenera as arestas
   `reads`/`writes` e o fecho `couples_via_state` no `graph.json`.
3. `bash <skill>/references/scripts/validate.sh` verifica a consistência
   bidirecional e referências a stages inexistentes.

## 5. Como o BGPD consome

Passo 2 do BGPD (`16-behavior-map-protocol.md` §5): dado o conjunto de
stages-semente, incluir todo stage que **lê ou escreve** qualquer estado
tocado pelos stages-semente. Determinístico:

```bash
bash <skill>/references/scripts/behavior-localize.sh inspection-approve
# → stages-semente: inspection-approve
# → +couples_via_state: inspection-list (via inspection-list-cache)
#                       dashboard-metrics (via inspection-list-cache)
```

Esse é o passo que impede o modo de falha clássico: mudar a transição de
aprovação e esquecer de invalidar a listagem.

## 6. Anti-padrões

- ❌ Registrar estado local para "ficar completo". `Z` inflado devolve
  meio produto no passo 2 e o BGPD perde poder de discriminação.
- ❌ `locator` apontando para arquivo. O locator é o **nome do estado**
  no runtime; onde ele é tocado é a âncora L3 do stage.
- ❌ `invariant` vazio ou genérico ("mantém consistência"). Sem a regra,
  o próximo agente não sabe o que quebra.
- ❌ Atualizar `written_by`/`read_by` sem atualizar o frontmatter do
  stage. Fica pendurado e `validate.sh` falha — corretamente.
