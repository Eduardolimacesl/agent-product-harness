# Dynamic Workflow Template — esqueleto com gates do APH embutidos

> Template do artefato que um workflow dinâmico gera (conceito em
> [`../12-harness-evolution/01-dynamic-workflows.md`](../12-harness-evolution/01-dynamic-workflows.md)).
> Dois formatos: o **NLAH** (natural language, runtime-agnóstico — Antigravity,
> Cursor, Codex) e o **JS** (runtimes que executam workflows em JavaScript,
> ex.: Claude Code). Gere o que o runtime interpreta; persista como artefato
> (`<story-id>-workflow.{md,js}`) e aprove no Gate 1 **antes** de rodar.

---

## Formato A — NLAH (natural language, runtime-agnóstico)

```yaml
---
workflow: <story-id ou slug>
family: story-multistream | research | security | agent-team | code-review
generated: <ISO 8601 UTC>
budget: { iterations: <n>, wall_min: <n> }
state_ledger: docs/memory/<...>/<workflow>-history.jsonl
---
```

### Contracts
- Inputs: <arquivos/links exigidos>
- Outputs: <artefatos designados + paths>
- Gates: Gate 1 (Plan Artifact aprovado) ANTES de escrever; Done Gate
  (`close-story.sh`) ao fechar; typecheck/lint/test por passo.
- Permission scope: <tier por ação — ver §6 do conceito>

### Roles
| Role | Modelo | fork_context | Objetivo (1 frase) | Pronto-quando | Não-faça | Leia-apenas |
|---|---|---|---|---|---|---|
| orchestrator | forte | — | coordena, não executa | todos os filhos `completed` | tocar código | ledger + analysis |
| <worker-1> | <barato/forte> | false | <…> | <critério> | <fora de escopo> | <arquivos> |
| verifier | forte | false | verificar adversarialmente | report + score | editar código | trace dos workers |

### Stages
```
plan → fan-out(workers) → verify → reconcile(humano) → close
```

### Adapters & scripts
- `validate.sh`, `telemetry-append.sh`, `codemap-update.sh`, `close-story.sh`
- testes/linters do produto

### State semantics
- Persistir progresso em `state_ledger` (append-only, path-addressable).
- `fork_context=false` é o default (contexto limpo + pacote mínimo).
- Resume: ler o ledger, pular passos já `completed`.

### Failure taxonomy
`missing_artifact | wrong_path | verifier_failed | tool_error | timeout`
→ recuperação nomeada por modo. Drift de spec → Spec Drift Protocol, não retry.
```
```

---

## Formato B — JS (Claude Code dynamic workflows)

> As funções de spawn/coordenação são **providas pelo runtime** (nomes
> ilustrativos abaixo — confira a doc do runtime). JS padrão (`JSON`,
> `Math`, `Array`) processa dados. O workflow é resumível: cheque o ledger
> antes de re-executar um passo.

```javascript
// docs/sprints/<N>/<story-id>-workflow.js
// Gerado e aprovado no Gate 1. NÃO eleva privilégio: ações full-access pausam p/ HITL.

const LEDGER = "docs/memory/.../<workflow>-history.jsonl";
const BUDGET = { iterations: 3, wallMin: 30 };

async function workflow(ctx) {
  const done = readLedger(LEDGER);            // resume: passos já completed

  // STAGE 1 — plan (orchestrator, modelo forte). Gate 1 já aprovou a topologia.
  // STAGE 2 — fan-out: 1 stream ortogonal -> 1 subagente em worktree isolado.
  const streams = [
    { role: "db",   model: "forte",  worktree: true,  files: ["lib/db/**"] },
    { role: "ui",   model: "forte",  worktree: true,  files: ["app/**"] },
    { role: "tests",model: "barato", worktree: true,  files: ["tests/**"] },
  ];

  const results = [];
  for (const s of streams) {
    if (done.includes(s.role)) continue;      // idempotente no resume
    const child = await ctx.spawnAgent({       // função do runtime
      brief: brief(s),                         // objetivo/pronto-quando/não-faça/leia-apenas
      model: s.model,
      worktree: s.worktree,
      forkContext: false,
    });
    ctx.telemetry("subagent_dispatched", { tipo: "workflow", objetivo: s.role });
    results.push(await ctx.waitAgent(child));  // função do runtime
    appendLedger(LEDGER, { role: s.role, status: "completed" });
  }

  // STAGE 3 — verify (verifier adversarial); STAGE 4 — reconcile é HUMANO (não delegar).
  // STAGE 5 — close: gates verdes -> close-story.sh (Done Gate). Nunca editar status à mão.
}

function brief(s) {
  return [
    `OBJETIVO: implementar o stream ${s.role} da story.`,
    `NÃO FAÇA: tocar arquivos fora de ${JSON.stringify(s.files)}.`,
    `PRONTO QUANDO: gates verdes + Final Artifact ≤ 5 linhas.`,
    `LEIA APENAS: AGENTS.md, a story, a analysis, os arquivos do escopo.`,
  ].join("\n");
}
```

---

## Checklist de geração (antes de submeter ao Gate 1)

- [ ] Os 6 ingredientes NLAH presentes (contracts, roles, stages, adapters,
      state, failure taxonomy).
- [ ] Modelo declarado por role; isolamento (worktree) declarado por stream.
- [ ] Nenhum par de streams toca o mesmo arquivo.
- [ ] Ações `full-access` pausam para HITL (não embutidas em loop).
- [ ] Budget (iterations/wall) e critério de parada **nomeado** (test-gated),
      não convergência implícita.
- [ ] Workflow persistido como artefato; ledger de resume definido.
- [ ] Gate 1 e Done Gate referenciados explicitamente.
