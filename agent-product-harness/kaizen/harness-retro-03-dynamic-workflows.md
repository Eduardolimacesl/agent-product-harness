# Change Contract — Dynamic Workflows (harness dinâmico)

**Data:** 2026-06-07
**Severidade:** `major` (conceito de 1ª classe novo + novo gate de decisão
no fluxo de execução + regra de permissão para orquestração).
**Status:** proposta de PR contra o repositório da skill `agent-product-harness`.
**Origem:** análise do artigo *"A harness for every task: dynamic workflows in
Claude Code"* (Anthropic) contra o APH, cruzada com os papers já no repo:
Pan et al. 2026 (*Natural-Language Agent Harnesses*), Seong et al. 2026
(*The Last Harness You'll Ever Build*), Ning et al. 2026 (Code-as-Harness).

> Auto-aplicação do Change Contract
> ([`references/12-harness-evolution/00-change-contract.md`](../references/12-harness-evolution/00-change-contract.md)
> §6): toda mutação `major` preenche os 6 campos.

---

## 1. Componente modificado

**Novos:**
- `references/12-harness-evolution/01-dynamic-workflows.md` — doc-conceito.
- `references/05-execution/16-dynamic-workflow-template.md` — template
  (NLAH + JS) com gates embutidos.

**Alterados:**
- `references/00-architecture-and-flow.md` (novo princípio **P13**;
  cross-ref em §12).
- `SKILL.md` (Quick Reference; §C ref nova; §D passo 3 gate de decisão; §F).
- `references/05-execution/09-parallel-streams.md` (§1 aponta o caminho
  dinâmico quando há ≥3 streams).
- `references/05-execution/11-telemetry-protocol.md` (`subagent_dispatched`
  ganha `data.tipo = "workflow"` — sem evento novo).
- `references/05-execution/12-permission-tiers.md` (mapa de ações de
  orquestração).
- `references/README.md` (índice transversal).
- `CHANGELOG.md` / `README.md` (Unreleased).

## 2. Modo de falha que ataca

O APH só tem orquestração **estática, prescrita em prosa** (matriz de
delegação, árvore de paralelização, tabelas do `SKILL.md`). Três lacunas:

1. **Orquestração não-executável.** `09-parallel-streams` descreve streams
   em texto; o agente reconstrói a coordenação a cada sessão. Não há
   artefato executável, resumível, com roteamento de modelo — exatamente o
   objeto que Pan et al. 2026 §2.3 prescrevem (NLAH executável).
2. **Famílias não-coding sem harness.** Research, security, code review,
   agent-team caem no harness default de coding (o ponto central do artigo).
3. **Evolution Agent sem substrato declarado.** O roadmap v1.0 cita o
   Evolution Agent (CaH §3.5.2 / Seong et al.) sem definir o substrato de
   execução que o viabiliza.

Evidência: sem telemetria de produção para dynamic workflows (recurso
novo); os modos de falha derivam do gap conceitual artigo×APH, não de
`telemetry-report.sh`.

## 3. Melhoria prevista

- Existe um **gate de decisão** (default = estático) e um **contrato de 6
  ingredientes** que torna todo workflow gerado inspecionável (P12), em vez
  de script opaco.
- Workflow gerado é **persistido como artefato** e aprovado no Gate 1 —
  mantém "artifacts, não prosa" mesmo com orquestração dinâmica.
- Famílias não-coding ganham caminho explícito sem inflar o harness default.
- Evolution Agent (mantido em v1.0) passa a ter substrato e ponte
  documentados (§9 do doc-conceito).

## 4. Invariantes que devem ser preservadas

- **Default é não-delegar/estático**: o gate só libera dinâmico quando ganho
  > custo (P6). Story XS/S e mudança de 1 camada **nunca** geram workflow.
- **Telemetria emite os 7 tipos canônicos**: reusa `subagent_dispatched`
  (`tipo: "workflow"`); nenhum evento novo.
- **Permission tiers seguem valendo**: workflow **não eleva privilégio** —
  ação `full-access` continua HITL ação-a-ação; `agent-driven + full-access`
  segue proibido.
- **Done Gate intacto**: fechamento por `close-story.sh`; proibido editar
  `status: done` à mão dentro do workflow.
- **Numeração de princípios contígua**: P13 adicionado após P12, mapeado a
  Pan et al. 2026.
- **Convergência nomeada**: loops do workflow usam critério test-gated
  (recusa do tipo-6, `00-architecture §4.6`).
- **Gates de CI** (`validate.sh` #1–#14) intactos — esta mudança é
  documental, não toca scripts.

## 5. Como falsificar

- Pedir um workflow para story XS/1-camada: o gate (§2 do doc-conceito) tem
  que **recusar** e mandar para o caminho estático. Se gerar, a mudança
  piorou (incentivou over-orchestration).
- Workflow com ação `full-access` embutida sem pausa: o tier (§6) tem que
  marcá-lo como violação. Se passar, regrediu a segurança.
- Workflow gerado sem persistência: viola §5; perdeu auditabilidade.
- `validate.sh` em produto bootstrapado: tem que continuar saindo 0 (mudança
  é só de referências; nenhum check novo).
- Telemetria: `telemetry-report.sh` continua reconhecendo só os 7 tipos.

Se qualquer um inverter, reverter.

## 6. Rollback

`git revert` do PR remove os 2 arquivos novos e as edições. **Impacto em
produtos já bootstrapados:** nenhum artefato é copiado para o produto — os
docs vivem na skill (lidos via symlink) e os workflows gerados ficam no
`docs/` do produto, inertes se a referência some. Nenhum passo extra de
migração além do revert. Workflows já gerados continuam válidos como
artefatos históricos; só deixam de ser regenerados pela skill.
