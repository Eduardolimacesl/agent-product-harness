# Bootstrap Contract — esqueleto rodável antes de feature

> O bootstrap (`SKILL.md` §A) não termina quando o `docs/` está scaffoldado.
> Termina quando um agente novo, lendo **só o repositório**, consegue
> iniciar, testar, ver progresso e continuar. Inicialização é uma fase com
> alvo próprio — separá-la da implementação evita fundação mal curada
> (lição: "init precisa da própria fase").

## 1. Princípio — init é fase, não preâmbulo

Inicializar e implementar otimizam coisas diferentes. Misturar produz
fundação frágil sob a qual toda feature herda dívida. Despeje a fundação
primeiro (fase separada), deixe curar, depois levante as paredes.

O bootstrap do APH já scaffolda `docs/` e roda `validate.sh`. Isso garante
o **contrato documental**. Falta o **contrato de runnabilidade**: para
produto greenfield, o esqueleto de código tem que bootar e ter ≥1 teste
passando **antes** da primeira story. Sem isso, a primeira story carrega o
custo de provar que o ambiente roda — exatamente o que a fase de init
deveria ter resolvido.

## 2. As quatro condições (todas verificáveis pelo repo)

Um produto está "bootstrapado" quando um agente novo consegue, **sem
perguntar a ninguém**:

| # | Condição | Onde a resposta vive | Como se verifica |
|---|----------|----------------------|------------------|
| 1 | **Iniciar** | `AGENTS.md` (comando de install + dev) | `pnpm install` e `pnpm dev` documentados e funcionando |
| 2 | **Testar** | `AGENTS.md` + `package.json` script `test` | `pnpm test` roda e tem ≥1 teste passando |
| 3 | **Ver progresso** | `docs/sprints/01/sprint-plan.md` | sprint-plan existe com ≥1 story (DoR pendente OK) |
| 4 | **Continuar** | `docs/discovery/00-discovery-brief.md` + próximo passo no output | há um "próximo passo" inequívoco |

Condições 3 e 4 já saem do scaffold documental. Condições 1 e 2 são o
**gate de runnabilidade** que este contrato acrescenta.

## 3. Gate de runnabilidade (greenfield)

Para produto greenfield (`pnpm create next-app`), o bootstrap só fecha
quando:

- [ ] `package.json` existe com scripts `dev`, `build`, `test`,
      `typecheck`, `lint`.
- [ ] Existe **≥1 arquivo de teste** em `tests/` (ou `*.test.ts`/`*.spec.ts`).
- [ ] `pnpm test` sai 0 com pelo menos um teste passando (um teste-canário
      `expect(true).toBe(true)` conta — prova que o runner está cabeado).
- [ ] `pnpm dev` sobe e a rota raiz renderiza em ≤30s.
- [ ] `AGENTS.md` documenta install/dev/test/validate na seção de comandos.

O script [`scripts/bootstrap-check.sh`](scripts/bootstrap-check.sh)
verifica isso de forma determinística e é chamado por `validate.sh`.

> **Warm start, não cold start.** Não comece de diretório vazio escrevendo
> tudo à mão: `create-next-app` + o teste-canário já entregam o esqueleto
> rodável. O tempo gasto aqui se paga nas 3–4 stories seguintes, que
> herdam um ambiente que comprovadamente boota.

## 4. "Adicionar harness a repo existente" (brownfield)

Quando o produto **já tem** código e se está apenas acoplando o harness:

- O gate de runnabilidade aplica-se ao estado atual: se `package.json`
  existe, `pnpm test` tem que estar verde com ≥1 teste **antes** de abrir
  a primeira story sob o harness. Se o repo herdado não tem teste, a
  story-0 da sprint 01 é "cabear o test runner + 1 teste-canário" — não se
  abre feature antes disso.
- Se ainda **não há** `package.json` (bootstrap puramente documental de um
  produto que será codado depois), `bootstrap-check.sh` registra
  `INFO: bootstrap documental` e não falha — mas `validate.sh` passa a
  exigir o gate assim que um `package.json` aparece.

## 5. Critério de aceite do bootstrap (checklist de saída)

```markdown
- [ ] `validate.sh` sai 0 (contrato documental).
- [ ] `bootstrap-check.sh` sai 0 (contrato de runnabilidade) OU registra
      INFO de bootstrap documental justificado.
- [ ] `docs/sprints/01/sprint-plan.md` tem ≥1 story.
- [ ] Agente novo responde "como rodo?" e "como testo?" só com o repo.
- [ ] Nada commitado pelo agente — humano revisa primeiro.
```

## 6. Por que não medir "linhas de código"

A validação do bootstrap não é "quanto código foi escrito", e sim se as
quatro condições estão satisfeitas. Um bootstrap bom pode ter quase nenhum
código de produto — apenas o esqueleto que prova que o ambiente está
cabeado. O sinal operacional é `bootstrap-check.sh` verde, não volume.
