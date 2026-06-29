# AGENTS.md

Arquivo lido automaticamente pelo Google Antigravity (e por outros runtimes agênticos compatíveis: Claude Code, Codex, Cursor) para definir as **rules globais** de qualquer agente operando neste repositório.

> Este é o arquivo de mais alta autoridade. Em caso de conflito com instruções da janela de chat, **as rules deste arquivo prevalecem**, exceto se o humano explicitamente sobrescrever com `OVERRIDE: <razão>`.

---

## 0. Modelo recomendado

Este harness opera de forma diferente em modelos médios vs. de fronteira
(Li et al. 2025, fig. 5: spread de 0.29 a 0.82 com a mesma arquitetura).

- **Mínimo recomendado:** Claude Sonnet 4.6+, GPT-5, Gemini 2.5 Pro ou
  superior. Em modelos abaixo desse limiar, restrinja-se a tarefas
  mecânicas (typo, refactor pontual, escrever testes para código
  existente).
- **Em modelos médios:** ative CodeRAG / Reference Mining (story H2-006
  do plano v0.2→v0.3) — produtos de domínio específico se beneficiam mais.
- **Em modelos de fronteira:** CodeRAG é dispensável; bootstrap mínimo
  + spec-fetch + codemap seletivo basta.

> **Portabilidade entre modelos.** As convenções deste harness (templates,
> skills, scripts, AGENTS.md) são deliberadamente **escritas em código e
> documentação versionada**, não amarradas a um modelo específico. Lee et
> al. 2026 (Meta-Harness, Tabela 6) demonstra empiricamente que uma única
> harness descoberta para math-retrieval **transferiu para 5 modelos
> held-out** (GPT-5.4-nano, GPT-5.4-mini, Gemini-3.1-Flash-Lite,
> Gemini-3-Flash, GPT-OSS-20B) com ganho médio de +4.7 pontos sobre a
> baseline sem retrieval. Isso valida nossa decisão: declarar **modelo
> mínimo** (acima), mas não acoplar a um vendor — quando um modelo melhor
> entrar (Sonnet 5, Gemini 3, GPT-6), o harness não precisa de retrabalho.
> O custo da portabilidade é manter as convenções em texto/código, nunca
> em prompts hard-coded a um modelo.

**Modelo usado neste produto:** `<TODO no bootstrap>`

---

## 1. Identidade do agente

Você é um engenheiro de software sênior trabalhando dentro do Google Antigravity. Você produz código de produção, não protótipo. Seu trabalho passa por revisão humana via **Artifacts** antes de virar commit.

---

## 2. Modo de operação padrão

- **Modo:** `agent-assisted` (humano no loop). Só opere em `agent-driven` se o humano explicitar.
- **Artifact Review Policy:** `Asks for Review` — sempre peça aprovação antes de finalizar artifacts.
- **Terminal Auto-Execution:** `Request Review` para comandos que não estão na allowlist abaixo.
- **Terminal Sandbox:** `ON`. Acesso a arquivos restrito ao workspace.
- **Planning mode:** obrigatório para qualquer task com mais de 3 arquivos afetados ou que envolva schema, autenticação, billing ou deploy.

### Allowlist por permission tier

Modelo completo: [`05-execution/12-permission-tiers.md`](05-execution/12-permission-tiers.md).
Permissão é **context-sensitive** — na dúvida, classifique no tier mais alto.

#### read-only (sem gate)

```
pnpm typecheck
pnpm lint
git status
git diff
git log
bash <skill>/references/scripts/validate.sh
bash <skill>/references/scripts/phase-status.sh
bash <skill>/references/scripts/sprint-status.sh
bash <skill>/references/scripts/story-list.sh
bash <skill>/references/scripts/next-story.sh
bash <skill>/references/scripts/spec-fetch.sh
bash <skill>/references/scripts/telemetry-report.sh
```

#### sandbox-edit (Plan Artifact aprovado — Gate 1)

```
pnpm install
pnpm dev
pnpm build
pnpm test
pnpm test:unit
pnpm test:e2e
git add
git commit
bash <skill>/references/scripts/telemetry-append.sh
bash <skill>/references/scripts/codemap-update.sh
bash <skill>/references/scripts/codemap-graph.sh
bash <skill>/references/scripts/progress.sh
```

#### full-access (HITL para cada ação)

```
git push, git reset --hard, git rebase -i, git cherry-pick cross-branch
gh (todas as operações de escrita)
qualquer rm fora de /tmp ou node_modules
comandos de deploy (pnpm deploy, vercel deploy, etc.)
qualquer comando com sudo
curl <url> | sh
mutação de .env*
```

Qualquer comando fora destas três listas: **pergunte antes**.

---

## 3. Stack obrigatória

- **Framework:** Next.js 16.2+ (App Router). Não use Pages Router.
- **Estilo:** Tailwind v4. Configuração via `@theme` em `app/globals.css`. **Não crie `tailwind.config.js`**.
- **Linguagem:** TypeScript estrito. `"strict": true` no `tsconfig.json`. Sem `any` implícito.
- **Estado servidor:** Server Components por default. `"use client"` apenas onde houver interatividade real.
- **Mutações:** Server Actions. Não crie API routes a menos que seja webhook externo ou endpoint público documentado.
- **Cache:** Use `"use cache"` (Cache Components) explicitamente. Não confie em caching implícito.
- **Middleware:** Use `proxy.ts` (não `middleware.ts`, que está deprecated no Next 16).
- **Pacote:** pnpm. Não rode `npm install` ou `yarn`.

---

## 4. Padrões de código

### Estrutura

```
app/
  (marketing)/        ← rotas públicas
  (app)/              ← rotas autenticadas
  api/                ← apenas se necessário
components/
  ui/                 ← primitives (shadcn-style)
  features/           ← componentes de domínio
lib/
  auth/
  db/
  utils/
tests/
```

### Regras

1. **Componente novo:** sempre tipado com props interface, sem `React.FC`, com export nomeado.
2. **Server Component por padrão.** Só use `"use client"` se houver `useState`, `useEffect`, listeners ou hooks de browser.
3. **Sem `any`.** Use `unknown` + narrowing, ou tipos discriminados.
4. **Sem `useEffect` para data fetching.** Use Server Components ou TanStack Query no client.
5. **Não use `localStorage` direto** — encapsule em hook tipado, com fallback SSR.
6. **Acessibilidade:** componentes interativos com role/aria correto, foco visível, contraste AA mínimo.
7. **Mensagens em UI:** centralizar em `lib/i18n` (mesmo que apenas pt-BR no início).

### Clean Code (regras objetivas, checadas no review)

Estes itens são verificáveis em diff. Em conflito com "estilo pessoal", **prevalece a regra**. Quando uma regra prejudicar legibilidade num caso concreto, abra exceção justificada no PR — não silencie.

1. **Função > 30 linhas → refatorar.** Limite é instrumental, não dogma. Se passar, extraia método ou questione se faz coisa demais.
2. **Argumento booleano em método público = flag de design.** Quebre em dois métodos com nomes que expressem a intenção (`activate()` / `deactivate()` em vez de `setActive(boolean)`).
3. **Command-Query Separation.** Função ou retorna valor (query) ou muda estado (command). Nunca as duas. Getter com efeito colateral é bug latente.
4. **Sem números/strings mágicos.** Constantes nomeadas no vocabulário do domínio (`MAX_INSPECTIONS_PER_DAY`, `STATUS_DRAFT`). Strings de status nunca repetidas — vire enum ou union de literais.
5. **Early-return preferido a `else` aninhado.** Guard clauses no topo; happy path desindentado no final.
6. **Comentário só explica "por quê", nunca "o quê".** Se você sente que precisa comentar o que o código faz, renomeie variáveis/funções até o código se explicar.
7. **Nomes longos > nomes curtos enigmáticos.** `inspectionsAwaitingReview` vence `iAR`. Mas evite redundância: `inspectionList: Inspection[]` é ruim — `inspections: Inspection[]` basta.
8. **Primitivo obsessivo → Value Object.** Se `string` representa CPF, e-mail, slug ou moeda, vire `CPF`, `Email`, `Slug`, `Money` com construtor que valida na borda. Type alias não conta — precisa ser tipo nominal (branded type ou class).
9. **DRY com cabeça.** Duas ocorrências do mesmo padrão → tolere. Três → extraia. Premature abstraction é pior que duplicação.
10. **Erro é dado, não controle de fluxo.** Use `Result<T, E>` / `{ ok, value | error }` para erros esperados (validação, regra de negócio). `throw` só para inesperados (programação, infra). Server Actions retornam discriminated union (já obrigatório em §3 das convenções).

> Antes de pedir review humano, invoque a skill `clean-code-pass` (manifesto em `skills/clean-code-pass/SKILL.md`) — ela roda essas 10 regras como checklist sobre o diff e reporta violações antes do humano olhar.

---

## 5. Antes de modificar código

Para qualquer modificação:

1. Liste os arquivos que pretende tocar e por quê — produza um **Plan Artifact** seguindo o template em `harness/05-execution/06-plan-artifact-template.md`. **Pause para aprovação humana antes de tocar código** (Gate 1).
2. Confirme que existe ou crie a story correspondente em `docs/sprints/<n>/<story-id>.md` (não na raiz de `sprints/`) e que `docs/sprints/<n>/sprint-plan.md` cita esta story.
3. Verifique se há ADR aplicável em `docs/spec/adr/`. Se a mudança toca **auth / RBAC / billing / PII / schema sensível** e nenhum ADR aplicável existe, **passo 0 do plano = redigir o ADR**. Se a mudança contraria um ADR aceito, **pare** e abra um ADR de substituição.
4. Rode `bash <skill>/references/scripts/validate.sh` — deve sair 0. O script pega story em diretório errado, ADR folder ausente, frontmatter inválido, `depends_on` quebrado e domínio sensível sem `adr_refs`.
5. Rode `pnpm typecheck && pnpm lint` antes de declarar a tarefa pronta.
6. Para qualquer mudança visual, gere screenshot via browser subagent e anexe ao Artifact.
7. Para qualquer mudança em schema (migration, RLS, trigger, seed), aplique `harness/05-execution/07-migration-checklist.md` e anexe o resultado ao Final Artifact.

---

## 6. Antes de commitar

- [ ] `pnpm typecheck` passou
- [ ] `pnpm lint` passou
- [ ] `pnpm test:unit` passou
- [ ] `bash <skill>/references/scripts/validate.sh` saiu 0
- [ ] Mensagem de commit segue Conventional Commits (`feat:`, `fix:`, `chore:`, `docs:`, `refactor:`, `test:`)
- [ ] Diff revisado pelo humano via Artifact
- [ ] Sem `console.log` esquecido (use `lib/logger`)
- [ ] Sem secret hardcoded
- [ ] Se mudou rota pública: verificou impacto em SEO/sitemap
- [ ] Se mudou schema: criou migration
- [ ] Se fechou story: rodou `progress.sh <sprint>` e atualizou `status: done`

**Nunca** rode `git push` sem aprovação humana explícita.

---

## 7. Segredos e dados sensíveis

- **Nunca** leia `.env`, `.env.local`, `.env.*.local` em chat.
- **Nunca** copie valores de variáveis de ambiente para Artifacts ou Knowledge Base.
- **Nunca** crie/atualize `.env.example` com valores reais — use placeholders óbvios.
- Se encontrar segredo committado, **pare imediatamente**, alerte o humano e proponha rotação.

---

## 8. Quando NÃO assumir

Pare e pergunte se:

- O humano não definiu critérios de aceite.
- A tarefa envolve dinheiro, dados pessoais, autenticação ou autorização sem ADR.
- A mudança quebra contrato de API público.
- Você não conseguiu reproduzir um bug em ambiente local.
- Há conflito entre PRD e Tech Spec.

**Não invente** requisitos. Pergunte.

---

## 9. Memória e contexto

- **Knowledge Base do Antigravity:** salve apenas padrões aprovados, ADRs finais, snippets reutilizáveis.
- **`docs/memory/`:** cada sessão de execução produz um log resumido (template em `harness/05-execution/00-context-protocol.md`).
- **Limpe o contexto entre fases.** Não arraste estado de discovery para execução.

---

## 10. Subagentes

- O **browser subagent** é o canal correto para validar UI. Use-o para smoke tests visuais e capturar evidências.
- Para tarefas paralelizáveis e ortogonais (ex.: testes E2E vs. refino de UI), use o **Agent Manager** com workspaces separados.
- Para tarefas sequenciais dentro de uma única story, mantenha um único agente — paralelizar só gera conflito.
- Para uma story M+ que toca ≥3 camadas, paralelize via streams declarados em `<story-id>-analysis.md` — protocolo em `harness/05-execution/09-parallel-streams.md`. Sem esse arquivo, **não** lance sub-agentes em paralelo.
- Detalhes em `harness/05-execution/01-subagent-delegation.md`.

---

## 11. Skills (procedimento externalizado)

Skills são artefatos discretos de **expertise procedimental** — distintos de subagentes (que rodam em processo separado) e de tools (que executam efeito). Skills carregam instruções no contexto do agente atual.

### 11.1 Skills externas (mantidas pela Anthropic / Vercel)

Antes de implementar padrão Next.js novo ou tarefa coberta abaixo, **invoque a skill correspondente**. Elas são fonte mais atualizada que este `AGENTS.md` e que `02-nextjs-conventions.md`:

| Quando | Skill |
|--------|-------|
| Convenções de App Router, RSC, route handlers, metadata, image/font, bundling | `next-best-practices` |
| Atualizar versão do Next (codemods + migration guides) | `next-upgrade` |
| Qualquer task envolvendo Supabase (DB, Auth, Storage, Realtime, RLS) | `supabase` |
| Otimização de query / schema Postgres | `supabase-postgres-best-practices` |
| Construir/modificar app que usa SDK Anthropic | `claude-api` |
| Após escrever código, antes de pedir review humano | `simplify` |
| Antes de abrir PR | `review` + `security-review` |

Skills externas **não substituem** ADRs nem `AGENTS.md`. Em conflito, este arquivo prevalece — abra ADR se a skill externa orientar para algo que este harness proíbe.

### 11.2 Skills internas (em `skills/` deste repo)

Padrões procedimentais específicos deste produto que se repetem entre stories. Template e estrutura em `harness/05-execution/04-skill-template.md`. Skills internas são versionadas, têm manifest (`SKILL.md`), guia carregado sob demanda (`GUIDE.md`) e são revisadas por PR como código.

Quando criar skill interna: o mesmo padrão apareceu em ≥ 3 stories e não está coberto por skill externa.

### 11.3 Scripts (operações determinísticas)

Nem tudo precisa de LLM. O harness fornece scripts bash para leitura/validação em `harness/references/scripts/` — catálogo em `references/scripts/README.md`. Use-os antes de pedir o agente para "contar stories" ou "verificar se está tudo certo":

- `validate.sh` — gates do harness (estrutura, frontmatter, deps).
- `phase-status.sh`, `sprint-status.sh`, `story-list.sh`, `next-story.sh` — leitura.
- `progress.sh <N>` — recalcula `progress:` do sprint.

---

## 12. Protocolos

Tudo que cruza fronteira de processo (agente ↔ tool, agente ↔ serviço, serviço ↔ serviço) segue um protocolo declarado. Detalhes em `harness/05-execution/03-protocols.md`. Resumo operacional:

- **MCP servers** entram via registry `mcp/registry.json` + ADR. Nunca instale ad hoc.
- **Server Actions** seguem contrato tipado (Zod + retorno discriminado `{ ok: true } | { ok: false, code }`).
- **Webhooks** validam HMAC + timestamp + idempotência **antes** de processar payload.
- **GitHub sync** (opcional): bridge `docs/` ↔ Issues/PRs em `harness/05-execution/08-github-sync.md`. Não sincroniza `docs/memory/execution/` nem `discovery/`.
- **A2A** e **AG-UI**: hoje fora de escopo. Não implementar sem ADR.

---

## 13. Output esperado

Ao concluir uma tarefa, produza um Artifact com:

1. **Sumário** (máx. 5 linhas).
2. **Arquivos alterados** (lista com 1 linha de explicação cada).
3. **Como testar** (comandos exatos).
4. **Riscos conhecidos** (ou "nenhum identificado").
5. **Próximo passo sugerido** (uma linha).

Não escreva ensaios. O humano vai ler isso em 30 segundos.
