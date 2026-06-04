# Change Contract — Alinhamento com Learn Harness Engineering

**Data:** 2026-06-04
**Severidade:** `major` (regras obrigatórias novas + mudança no fluxo de fechar story).
**Status:** proposta de PR contra o repositório da skill `agent-product-harness`.
**Origem:** avaliação cruzada dos 12 conceitos de *Learn Harness Engineering*
(LHE) contra a aplicação no APH. Três conceitos estavam corretos porém com
mecanismo divergente ou lacuna; este contrato fecha os três.

> Auto-aplicação do Change Contract
> ([`references/12-harness-evolution/00-change-contract.md`](../references/12-harness-evolution/00-change-contract.md)
> §6): toda mutação `minor`/`major` no harness preenche os 6 campos.

---

## 1. Componente modificado

**Novos:**
- `references/00-bootstrap-contract.md`
- `references/scripts/bootstrap-check.sh`
- `references/05-execution/14-done-gate.md`
- `references/scripts/close-story.sh`
- `references/05-execution/15-evaluator-rubric.md`
- `references/scripts/quality-report.sh`

**Alterados:**
- `references/scripts/validate.sh` (+checks #12 runnabilidade, #13 done→Evidence
  Bundle, #14 quality warn)
- `references/scripts/help.sh`, `references/scripts/README.md` (catálogo)
- `SKILL.md` (§A passo 8; §C refs 14–16; §D passos 7 e 10; §E passo 7; §F)
- `references/README.md` (índice transversal + bootstrap contract)
- `references/05-execution/10-codemem-protocol.md` (nota de qualidade no ritual)
- `references/05-execution/05-phase-summary-template.md` (§5 quality snapshot)
- `references/05-execution/06b-final-artifact-template.md` (integração Done Gate / Quality)
- `references/templates/codemap/module-template.md` (frontmatter `quality:` + §Quality)
- `templates/docs/memory/codemap/README.md` (Quality Document)

## 2. Modo de falha que ataca

Três divergências entre o que o LHE prescreve e o que o APH fazia:

1. **Lição 06 (init é fase com alvo próprio).** O bootstrap do APH validava
   só convenções de `docs/` — não garantia esqueleto rodável + 1 teste. A
   primeira story herdava o custo de provar que o ambiente roda.
2. **Lições 07/08 (feature list é primitivo; pass-state gating).** O LHE é
   explícito: *o agente não muda o estado da feature; a verificação muda.*
   No APH o agente editava `status: done` à mão e só então rodava
   `progress.sh` — o registro de `done` não carregava prova objetiva.
3. **Lições 11/12 (avaliação reproduzível; saúde rastreável).** Faltavam o
   *Evaluator Rubric* (avaliação virava julgamento subjetivo, não
   comparável) e o *Quality Document* (degradação invisível → não
   priorizável).

Evidência: avaliação documentada na sessão de origem; sem telemetria de
produção ainda (harness novo), os modos de falha são derivados do gap
conceitual, não de `telemetry-report.sh`.

## 3. Melhoria prevista

- Bootstrap só fecha com `bootstrap-check.sh` verde (ou INFO documental
  justificado) — esqueleto comprovadamente rodável antes da story-1.
- `status: done` passa a exigir gates verdes + Evidence Bundle via
  `close-story.sh`; impossível "declarar vitória" por edição de frontmatter
  (CI #13 pega a porta dos fundos).
- Qualidade por módulo fica visível e ordenável (`quality-report.sh`),
  alimentando priorização de refactor por dado, não por intuição.

## 4. Invariantes que devem ser preservadas

- **Bootstrap mínimo continua bootando**: produto sem `package.json`
  (bootstrap documental) **não** falha — `bootstrap-check.sh` e
  `validate.sh` #12 só exigem o gate quando `package.json` existe.
- **Gates de CI continuam falhando pelos mesmos motivos**: os checks #1–#11
  de `validate.sh` ficam intactos; #12–#14 são aditivos.
- **Telemetria emite os 7 tipos canônicos**: `close-story.sh` reusa
  `gate_failed` e `story_closed` — não inventa eventos novos.
- **Hard rules de permission tier seguem valendo**: `close-story.sh` é
  `sandbox-edit` (roda após Gate 1/Gate 2), não `full-access`.
- **CodeMap continua sendo fonte única**: a qualidade vive no frontmatter
  do módulo, sem documento paralelo.

## 5. Como falsificar

- `validate.sh` em produto bootstrapado v0.3 **sem** `package.json`: tem que
  continuar saindo 0 (não pode quebrar bootstrap documental). ✅ verificado
  em fixture `/tmp/aph-fixture`.
- `close-story.sh` numa story **sem** Evidence Bundle: tem que recusar e
  **não** tocar o frontmatter. ✅ verificado (status permaneceu `doing`).
- `close-story.sh` com Evidence Bundle + gates verdes: flipa `done`,
  recalcula `progress`, emite `story_closed`. ✅ verificado (progress 100%).
- `validate.sh` #13 com story `done` sem log de execução: tem que falhar.
  ✅ verificado.
- `quality-report.sh` ordena D→C→B→A→? e conta a distribuição. ✅ verificado.

Se qualquer um desses inverter, a mudança piorou — reverter.

## 6. Rollback

`git revert` do PR no repositório da skill remove refs, scripts e edições.
**Impacto em produtos já bootstrapados:** os scripts são chamados via symlink
da skill (não copiados para o produto), então o revert os desativa
automaticamente. As únicas cópias materializadas no produto são o template
de módulo do CodeMap (campo `quality:` passa a ser ignorado, inócuo) e o
`AGENTS.md` (sem alteração estrutural). Nenhum passo extra de migração é
necessário além do revert.
