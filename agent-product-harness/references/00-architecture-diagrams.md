# Arquitetura do Harness — Diagramas Formais

> Companheiro formal de [`00-architecture-and-flow.md`](00-architecture-and-flow.md).
> Aquele documento narra **por quê** as peças existem; este modela **a forma**
> delas com diagramas de classe, entidade-relacionamento, fluxo de dados e
> condução do processo de produção.

> **Como ler:** todos os diagramas são [Mermaid](https://mermaid.js.org/) —
> renderizam direto no GitHub e em qualquer viewer compatível. Os campos das
> entidades vêm dos schemas reais: [`00-conventions.md`](00-conventions.md) §2
> (frontmatters), [`templates/telemetry-event-schema.json`](templates/telemetry-event-schema.json),
> [`templates/approval-entry-schema.json`](templates/approval-entry-schema.json),
> [`templates/codemap/graph-template.json`](templates/codemap/graph-template.json).

---

## Índice

1. [Visão de componentes (3 planos)](#1-visão-de-componentes)
2. [Diagrama de classe — entidades de artefato](#2-diagrama-de-classe--entidades-de-artefato)
3. [Diagrama de classe — runtime e agentes](#3-diagrama-de-classe--runtime-e-agentes)
4. [Diagrama ER — relacionamentos entre entidades](#4-diagrama-er--relacionamentos-entre-entidades)
5. [Diagrama ER — memória estruturada](#5-diagrama-er--memória-estruturada)
6. [Fluxo de dados — as 4 camadas de memória](#6-fluxo-de-dados--as-4-camadas-de-memória)
7. [Fluxo de dados — scripts × artefatos](#7-fluxo-de-dados--scripts--artefatos)
8. [Processo de produção — macro (8 fases)](#8-processo-de-produção--macro-8-fases)
9. [Processo de produção — ciclo de uma story](#9-processo-de-produção--ciclo-de-uma-story)
10. [Máquina de estados — story](#10-máquina-de-estados--story)
11. [Máquina de estados — ADR](#11-máquina-de-estados--adr)
12. [Decisão — delegação a subagentes](#12-decisão--delegação-a-subagentes)
13. [Fluxo — Done Gate](#13-fluxo--done-gate)
14. [Fluxo — telemetria e evolução do harness](#14-fluxo--telemetria-e-evolução-do-harness)
15. [Matriz de permissão (tiers)](#15-matriz-de-permissão-tiers)
16. [Glossário de entidades](#16-glossário-de-entidades)
17. [Grafo multicamada — CodeMap v2](#17-grafo-multicamada--codemap-v2)
18. [Fluxo — BGPD (Gate 0) e resincronização](#18-fluxo--bgpd-gate-0-e-resincronização)

---

## 1. Visão de componentes

Os três planos (humano, agêntico, produção) e a mediação por documentos.

```mermaid
flowchart TB
    subgraph HUM["🧑 Plano Humano"]
        H["Sponsor / PO / Eng Lead / Release Manager"]
    end

    subgraph AG["🤖 Plano Agêntico — Runtime (Antigravity / Claude Code)"]
        direction TB
        MAIN["Agente Principal\n(1 por workspace/story)"]
        BROW["Browser Subagent\n(validação visual)"]
        PAR["Subagente Paralelo\n(workspace separado)"]
        KB["Knowledge Base\n(Camada 1 — long-term)"]
        MAIN --> BROW
        MAIN --> PAR
        MAIN <--> KB
    end

    subgraph REPO["📦 Plano de Produção — Repositório (source of truth)"]
        direction TB
        AGENTS["AGENTS.md\n(rules globais)"]
        DOCS["docs/\n(discovery · prd · spec · sprints · memory · runbooks)"]
        CODE["app/ · components/ · lib/ · tests/\nproxy.ts · globals.css"]
        SKILLS["skills/ + scripts/"]
    end

    subgraph CICD["⚙️ CI / CD"]
        PIPE["typecheck · lint · unit · integration · e2e · a11y · perf\naudit · gitleaks · SAST · build · staging · canary · prod"]
    end

    H -->|"define objetivo, aprova Artifacts"| MAIN
    MAIN -->|"lê regras"| AGENTS
    MAIN -->|"lê/escreve artefatos"| DOCS
    MAIN -->|"escreve código"| CODE
    MAIN -->|"usa"| SKILLS
    CODE --> PIPE
    PIPE -->|"gate verde"| H
    DOCS -. "mediação por documentos\n(nunca chat efêmero)" .- H
```

---

## 2. Diagrama de classe — entidades de artefato

As entidades versionadas em `docs/`, com os campos reais do frontmatter
([`00-conventions.md`](00-conventions.md) §2). `Story` e `Bug` compartilham o
mesmo schema; `Bug` estende com `bug_for`.

```mermaid
classDiagram
    class PRD {
        +string name
        +string description
        +enum status  «draft|approved|superseded»
        +string sponsor
        +datetime created
        +datetime updated
    }
    class Glossary {
        +Term[] terms
        +string code_reflex
    }
    class DesignSystem {
        +Token[] tokens
        +string theme_block
        +string starter_kit_screenshot
    }
    class TechSpec {
        +Blueprint b1_file_hierarchy
        +Blueprint b2_component_spec
        +Blueprint b3_verification
        +Blueprint b4_environment
        +Blueprint b5_staged_plan
    }
    class ADR {
        +string id  «NNNN»
        +string title
        +enum status  «proposed|accepted|superseded|deprecated»
        +string supersedes
        +string superseded_by
        +string[] tags
    }
    class SprintPlan {
        +int sprint
        +string goal
        +date start
        +date end
        +enum status  «planning|active|closed»
        +percent progress
    }
    class Story {
        +string id  «us|ts|spike|chore-NN-slug»
        +string name
        +enum type  «story|tech-task|spike|chore»
        +enum priority  «P0|P1|P2»
        +enum size  «XS|S|M|L»
        +int sprint
        +enum status  «todo|doing|review|done|blocked-spec-drift|cancelled»
        +string owner
        +string[] depends_on
        +bool parallel
        +string[] conflicts_with
        +string[] adr_refs
    }
    class Bug {
        +enum type  «bug»
        +string bug_for
    }
    class PlanArtifact {
        +FileChange[] files
        +Step[] steps
        +Subagent[] subagents
        +string[] adr_refs
        +Risk[] risks
        +string negative_scope
    }
    class FinalArtifact {
        +string summary
        +FileChange[] files
        +EvidenceBundle evidence
        +CausalRecord causal
        +string next_step
    }
    class EvidenceBundle {
        +Check[] checks_run
        +string[] invariants_preserved
        +string[] regions_not_tested
        +Risk[] remaining_risks
    }
    class CausalRecord {
        +string hypothesis
        +string[] confounds_suspected
        +string next_iteration_safer_pivot
    }
    class PhaseSummary {
        +enum phase
        +enum status_de_saida
        +string[] adrs_criados
        +TraceIndex trace_index
    }
    class ExecutionLog {
        +string story
        +date date
        +int duration_min
        +enum status  «completed|partial|aborted»
        +int files_changed
        +bool gate_1_approved
        +bool gate_2_approved
    }

    Bug --|> Story : estende
    Story *-- PlanArtifact : contém
    Story *-- FinalArtifact : contém
    FinalArtifact *-- EvidenceBundle
    FinalArtifact *-- CausalRecord
    PRD *-- Glossary
    TechSpec ..> ADR : registra decisões
```

---

## 3. Diagrama de classe — runtime e agentes

Os atores executáveis e como se relacionam com permissões, skills e scripts.

```mermaid
classDiagram
    class Agent {
        <<abstract>>
        +string workspace
        +PermissionTier tier
        +read(artifact)
        +write(artifact)
    }
    class MainAgent {
        +bootstrapMinimo()
        +producePlanArtifact()
        +execute()
        +produceFinalArtifact()
        +emitTelemetry()
    }
    class BrowserSubagent {
        +captureScreenshot()
        +smokeVisual()
    }
    class ParallelSubagent {
        +string objetivo
        +string pronto_quando
        +string nao_faca
        +string[] leia_apenas
    }
    class PermissionTier {
        <<enumeration>>
        read_only
        sandbox_edit
        full_access
    }
    class Skill {
        +string name
        +Manifest SKILL_md
        +Guide GUIDE_md
        +discover()
        +progressiveDisclosure()
    }
    class Script {
        +string name
        +bool deterministic
        +run(args) ExitCode
    }
    class Gate {
        <<interface>>
        +evaluate() bool
    }

    Agent <|-- MainAgent
    Agent <|-- BrowserSubagent
    Agent <|-- ParallelSubagent
    Agent --> PermissionTier : opera sob
    MainAgent --> BrowserSubagent : delega validação
    MainAgent --> ParallelSubagent : delega ortogonal
    MainAgent ..> Skill : invoca
    MainAgent ..> Script : executa
    MainAgent ..> Gate : passa por
    Skill "1" *-- "1" Manifest
    Skill "1" *-- "0..1" Guide
```

---

## 4. Diagrama ER — relacionamentos entre entidades

Cardinalidades entre os artefatos de produto. Lê-se: um PRD origina muitas
Stories; uma Story referencia zero-ou-mais ADRs; um Bug aponta para a Story de
origem.

```mermaid
erDiagram
    PRD ||--|| GLOSSARY : "define vocabulário"
    PRD ||--o{ TECHSPEC : "traduz em"
    TECHSPEC ||--o{ ADR : "registra"
    TECHSPEC ||--o| DOMAINMODEL : "inclui se domínio rico"
    PRD ||--o{ SPRINTPLAN : "decompõe em"
    SPRINTPLAN ||--o{ STORY : "contém"
    STORY ||--o{ BUG : "origina"
    STORY }o--o{ ADR : "adr_refs"
    STORY }o--o{ STORY : "depends_on"
    STORY ||--|| PLANARTIFACT : "Gate 1"
    STORY ||--|| FINALARTIFACT : "Gate 2"
    STORY ||--o{ EXECUTIONLOG : "gera"
    STORY }o--o{ CODEMAPMODULE : "toca"
    SPRINTPLAN ||--|| PHASESUMMARY : "fecha com"
    DESIGNSYSTEM ||--o{ STORY : "UI consome tokens"

    PRD {
        string name
        enum status
        string sponsor
    }
    STORY {
        string id
        enum type
        enum status
        int sprint
        array adr_refs
        array depends_on
    }
    BUG {
        string id
        string bug_for
    }
    ADR {
        string id
        enum status
        array tags
    }
    SPRINTPLAN {
        int sprint
        enum status
        percent progress
    }
    EXECUTIONLOG {
        string story
        date date
        bool gate_1_approved
        bool gate_2_approved
    }
    CODEMAPMODULE {
        string module
        enum quality
        enum pareto_status
    }
```

---

## 5. Diagrama ER — memória estruturada

As três séries estruturadas e agregáveis da memória (Camada 2/3), com seus
schemas JSON reais. Ligadas por `story_id`/`module`.

```mermaid
erDiagram
    STORY ||--o{ TELEMETRYEVENT : "emite"
    STORY ||--o{ APPROVALENTRY : "registra HITL"
    STORY }o--o{ CODEMAPMODULE : "atualiza"
    CODEMAPMODULE ||--o{ CODEMAPEDGE : "afferent/efferent"
    APPROVALENTRY ||--o| POLICYRULE : "becomes_rule promove"

    TELEMETRYEVENT {
        datetime ts
        enum event "9 tipos"
        string story_id
        enum phase
        object data
    }
    APPROVALENTRY {
        datetime ts
        enum tier
        string action_proposed
        string evidence_shown
        string risks_surfaced
        enum decision
        string decided_by
        string becomes_rule
        string promoted_to
    }
    CODEMAPMODULE {
        string module
        enum status
        enum quality
        object quality_dims
        enum pareto_status
    }
    CODEMAPEDGE {
        string from
        string to
        enum kind
        array symbols
    }
    POLICYRULE {
        string target "AGENTS.md|tiers"
        string commit
    }
```

> Os 9 tipos de `TelemetryEvent`: `plan_submitted`, `plan_approved`,
> `plan_rejected`, `gate_failed`, `subagent_dispatched`, `human_intervention`,
> `story_closed`, `spec_drift_detected`, `iteration_outcome`. Ver
> [`11-telemetry-protocol.md`](05-execution/11-telemetry-protocol.md) §3.

---

## 6. Fluxo de dados — as 4 camadas de memória

O que cada camada lê, escreve e descarta. A Camada 4 (context window) zera a
cada troca de fase/story; as outras persistem.

```mermaid
flowchart TB
    subgraph L1["Camada 1 — Knowledge Base (long-term, curada)"]
        KB["padrões aprovados · ADRs accepted · snippets"]
    end
    subgraph L2["Camada 2 — Repositório (source of truth, git)"]
        AGENTS["AGENTS.md"]
        ARTS["docs/ (PRD, Spec, ADR, Stories)"]
        STRUCT["telemetry.jsonl · approvals.jsonl · codemap/"]
    end
    subgraph L3["Camada 3 — Logs de fase (auditáveis)"]
        SUM["memory/&lt;fase&gt;/_summary.md"]
        EXEC["memory/execution/*.md (traces brutos)"]
    end
    subgraph L4["Camada 4 — Context window (efêmero)"]
        CW["recorte mínimo da story atual"]
    end

    KB -->|"recall→recognition"| CW
    AGENTS -->|"sempre"| CW
    ARTS -->|"só a seção (spec-fetch)"| CW
    SUM -->|"índice de transição"| CW
    EXEC -. "grep/cat sob demanda\n(traces brutos, não só sumário)" .-> CW
    CW -->|"ao fechar story"| EXEC
    CW -->|"ao fechar fase"| SUM
    CW -->|"padrão aprovado (via PR)"| KB
    CW -->|"evento estruturado"| STRUCT
    CW -. "descartado ao trocar fase/story" .-> X((🗑️))

    classDef ephemeral fill:#fde,stroke:#c39
    class L4 ephemeral
```

> **Regra central (Lee et al. 2026, Tabela 3):** o `_summary.md` é índice +
> ponteiros para `execution/*.md`, não substituto. A limpeza entre fases é da
> Camada 4, nunca da Camada 3 — traces brutos permanecem consultáveis.

---

## 7. Fluxo de dados — scripts × artefatos

Quais scripts determinísticos leem e escrevem cada artefato. Setas cheias =
escreve; tracejadas = lê.

```mermaid
flowchart LR
    subgraph SCRIPTS["scripts/ (determinísticos, sem LLM)"]
        VAL["validate.sh"]
        CLOSE["close-story.sh"]
        PROG["progress.sh"]
        TAPP["telemetry-append.sh"]
        TREP["telemetry-report.sh"]
        AAPP["approvals-append.sh"]
        CMU["codemap-update.sh"]
        CMG["codemap-graph.sh"]
        QREP["quality-report.sh"]
        SFETCH["spec-fetch.sh"]
        DRIFT["check-spec-drift.sh"]
    end

    STORY[("Story .md")]
    PLAN[("sprint-plan.md")]
    TEL[("telemetry.jsonl")]
    APP[("approvals.jsonl")]
    CM[("codemap/modules/*.md")]
    GRAPH[("codemap/graph.json")]
    SPEC[("tech-spec.md")]
    EXECLOG[("execution/*.md")]

    VAL -.->|valida| STORY
    VAL -.->|valida| TEL
    CLOSE -.->|gates| STORY
    CLOSE -->|"status: done"| STORY
    CLOSE -->|story_closed| TEL
    CLOSE --> PROG
    PROG -->|"progress %"| PLAN
    TAPP -->|append evento| TEL
    TREP -.->|agrega| TEL
    AAPP -->|append HITL| APP
    TREP -.->|conta becomes_rule| APP
    CMU -.->|git diff| STORY
    CMU -->|lista módulos| CM
    CMG -.->|parse| CM
    CMG -->|regenera| GRAPH
    QREP -.->|quality_dims| CM
    SFETCH -.->|seção| SPEC
    DRIFT -.->|compara| SPEC
    CLOSE -.->|exige| EXECLOG
```

---

## 8. Processo de produção — macro (8 fases)

Cada seta é um **gate**: não se avança sem o `_summary.md` da fase anterior.
Design Foundations entra entre PRD e Spec apenas para produtos com UI.

```mermaid
flowchart LR
    D["1. Discovery\nbrief + canvas"] -->|gate| P["2. PRD\nPRD + glossário"]
    P -->|gate UI?| DF["2.5 Design\nFoundations\ntokens + starter kit"]
    P -->|gate sem UI| S
    DF -->|gate| S["3. Spec\nTech Spec + ADRs"]
    S -->|gate| SP["4. Sprint Plan\nstories + DoR"]
    SP -->|gate| E["5. Execução\ncódigo + Artifacts"]
    E -.->|transversal| T["6. Testes\nsuíte + budgets"]
    E -->|gate DoD| DEP["7. Deploy\ncanário + smoke"]

    D -.-> DSUM[["memory/discovery/_summary.md"]]
    P -.-> PSUM[["memory/prd/_summary.md"]]
    S -.-> SSUM[["memory/spec/_summary.md"]]
    SP -.-> SPSUM[["memory/sprints/_summary.md"]]
    DEP -.-> DEPSUM[["memory/deploys/_summary.md"]]

    classDef gate fill:#eef,stroke:#447
    class D,P,DF,S,SP,E,T,DEP gate
```

> Critério de convergência nomeado: **correctness convergence** (Ning et al.
> 2026 §4.3.2) — sprint converge quando o `## Smoke Run` está verde em ambiente
> limpo, não quando o agente julga "pronto".

---

## 9. Processo de produção — ciclo de uma story

Sequência completa com os dois gates humanos, emissão de telemetria e os dois
cleanups de contexto. Esta é a "condução do processo" no nível mais fino.

```mermaid
sequenceDiagram
    actor H as Humano
    participant M as Agente Principal
    participant B as Browser Subagent
    participant R as Repositório
    participant TEL as telemetry.jsonl

    H->>M: seleciona story do sprint-plan
    Note over M: Nova sessão — bootstrap mínimo\n(AGENTS.md + spec-fetch + ADRs + story)
    M->>R: lê só o recorte necessário
    M->>H: Plan Artifact (arquivos, passos, riscos, escopo negativo)
    M->>TEL: plan_submitted

    alt Plano rejeitado
        H-->>M: rejeita (Gate 1)
        M->>TEL: plan_rejected
        M->>H: refina e reenvia
    else Plano aprovado
        H->>M: aprova (Gate 1)
        M->>TEL: plan_approved
    end

    loop A cada passo
        M->>R: implementa
        M->>M: typecheck + lint + test:unit
        opt falha
            M->>TEL: gate_failed
        end
        opt tem UI
            M->>B: valida visual
            B-->>M: screenshot
            M->>TEL: subagent_dispatched
        end
    end

    M->>H: Final Artifact (Evidence Bundle + Causal Record)
    H->>R: revisa diff (Gate 2) e merge
    opt fix solicitado
        M->>TEL: human_intervention
    end
    M->>R: escreve execution/<data>-<id>.md
    M->>TEL: iteration_outcome
    M->>R: close-story.sh (Done Gate)
    M->>TEL: story_closed
    Note over M: Sessão ENCERRADA — Camada 4 zera\nPadrões aprovados → Knowledge Base
```

---

## 10. Máquina de estados — story

Estados do frontmatter `status:` e as transições permitidas. `done` só é
alcançável via `close-story.sh` (nunca edição manual).

```mermaid
stateDiagram-v2
    [*] --> todo
    todo --> doing : agente inicia (Gate 1 ok)
    doing --> review : Final Artifact pronto
    review --> done : close-story.sh (gates verdes)
    review --> doing : Gate 2 pede fix
    doing --> blocked_spec_drift : Spec/PRD/ADR contradiz código
    blocked_spec_drift --> doing : decisão A (corrige spec) ou B (ajusta story)
    blocked_spec_drift --> cancelled : decisão C (cancela)
    todo --> cancelled : descopado
    done --> [*]
    cancelled --> [*]

    note right of done
        Pass-state gating:
        typecheck→lint→test→validate
        + Evidence Bundle obrigatório
    end note
    note right of blocked_spec_drift
        Spec Drift Protocol:
        pausa, drift report,
        espera decisão humana
    end note
```

---

## 11. Máquina de estados — ADR

```mermaid
stateDiagram-v2
    [*] --> proposed
    proposed --> accepted : aprovado por eng lead
    proposed --> deprecated : descartado antes de aceitar
    accepted --> superseded : novo ADR o substitui
    superseded --> [*]
    deprecated --> [*]

    note right of accepted
        Só ADR accepted entra
        na Knowledge Base (Camada 1)
        e é carregado no bootstrap
    end note
```

---

## 12. Decisão — delegação a subagentes

O default é **não delegar**. Delegação é decisão consciente: só quando o ganho
de paralelismo supera o custo de coordenação.

```mermaid
flowchart TD
    START["Tarefa para o agente"] --> Q1{"Cabe em 1 sessão?"}
    Q1 -->|sim| ONE["1 agente, sem subagentes"]
    Q1 -->|não| Q2{"Tem UI a validar?"}
    Q2 -->|sim| BROW["+ Browser Subagent"]
    Q2 -->|não| Q3
    BROW --> Q3{"Subtarefas tocam\narquivos sobrepostos?"}
    Q3 -->|sim| SEQ["1 agente sequencial\n(paralelizar = merge hell)"]
    Q3 -->|não| Q4{"Subtarefas são\nortogonais?"}
    Q4 -->|sim| WS["Workspaces separados\n(Agent Manager)\n+ &lt;story-id&gt;-analysis.md"]
    Q4 -->|não| DEF["Default: 1 agente sequencial"]

    classDef decision fill:#ffe,stroke:#aa4
    class Q1,Q2,Q3,Q4 decision
```

---

## 13. Fluxo — Done Gate

`close-story.sh` é a **única porta** para `status: done`. Pass-state gating:
nenhum gate verde, nenhum fechamento.

```mermaid
flowchart TD
    START["close-story.sh &lt;N&gt; &lt;story-id&gt;"] --> EVD{"Evidence Bundle\nexiste?"}
    EVD -->|não| REJ1["❌ recusa\n(escreva execution/*.md)"]
    EVD -->|sim| TC{"typecheck?"}
    TC -->|falha| REJF["❌ gate_failed\nrecusa, conserte, re-rode"]
    TC -->|ok| LINT{"lint?"}
    LINT -->|falha| REJF
    LINT -->|ok| TEST{"test?"}
    TEST -->|falha| REJF
    TEST -->|ok| VAL{"validate.sh = 0?"}
    VAL -->|falha| REJF
    VAL -->|ok| FLIP["✅ status: done"]
    FLIP --> PROG["progress.sh recalcula"]
    PROG --> EMIT["emite story_closed"]
    EMIT --> DONE["fim"]

    classDef bad fill:#fdd,stroke:#c44
    classDef good fill:#dfd,stroke:#4a4
    class REJ1,REJF bad
    class FLIP,DONE good
```

---

## 14. Fluxo — telemetria e evolução do harness

O loop de feedback: traces estruturados alimentam diagnóstico, que alimenta o
Change Contract, que evolui o harness. O Evolution Agent autônomo (v1.0+)
fecha o loop quando há dados suficientes.

```mermaid
flowchart TB
    subgraph PROD["Execução de stories"]
        EV["eventos: plan_*, gate_failed,\niteration_outcome, story_closed"]
    end
    EV --> JSONL[("telemetry.jsonl")]
    JSONL --> REP["telemetry-report.sh\n(plan-rejection rate,\nregression rate, confound ratio)"]
    REP --> DIAG{"sintoma\nrecorrente?"}
    DIAG -->|não| OK["harness segue estável"]
    DIAG -->|sim| CC["Change Contract\n(7 campos + alternativas)"]
    CC --> PR["PR contra a skill\n(minor/major)"]
    PR --> HARNESS["harness atualizado"]
    HARNESS -. "muda regras de" .-> PROD

    CC -. "v1.0+: Evolution Agent\nautônomo lê alternativas\nprévias e propõe" .-> REP

    classDef future fill:#eef,stroke:#88a,stroke-dasharray:4
    class CC future
```

> Pré-condição do Evolution Agent autônomo: ≥2 sprints de `iteration_outcome`
> reais (Lee et al. 2026 §3 e
> [`00-paper-analysis-meta-harness.md`](00-paper-analysis-meta-harness.md) §6).

---

## 15. Matriz de permissão (tiers)

Permissão é **context-sensitive** — o mesmo comando muda de tier conforme
argumento e ambiente. Na dúvida, classifique no tier mais alto.

```mermaid
flowchart LR
    subgraph RO["read-only — sem gate"]
        A1["typecheck · lint · git status/diff/log\nvalidate.sh · phase-status · spec-fetch\ntelemetry-report"]
    end
    subgraph SE["sandbox-edit — Plan Artifact aprovado (Gate 1)"]
        A2["install · dev · build · test\ngit add/commit · telemetry-append\ncodemap-* · progress.sh"]
    end
    subgraph FA["full-access — HITL por ação + Approvals Ledger"]
        A3["git push/reset --hard/rebase\ngh write · deploy · sudo · curl|sh\nmutação .env"]
    end

    RO -->|"escala se argumento perigoso"| SE
    SE -->|"escala se irreversível/externo"| FA
    FA -.->|"registra em"| LED[("approvals.jsonl")]
    LED -.->|"becomes_rule"| POL["política → AGENTS.md / tiers"]

    classDef ro fill:#dfd,stroke:#4a4
    classDef se fill:#ffe,stroke:#aa4
    classDef fa fill:#fdd,stroke:#c44
    class RO ro
    class SE se
    class FA fa
```

---

## 16. Glossário de entidades

| Entidade | Onde vive | Schema | Diagramas |
|----------|-----------|--------|-----------|
| **PRD** | `docs/prd/00-prd.md` | conventions §2.1 | §2, §4 |
| **Glossary** | `docs/prd/01-glossary.md` | — | §2, §4 |
| **DesignSystem** | `docs/spec/01-design-system.md` | — | §2, §4 |
| **TechSpec** | `docs/spec/00-tech-spec.md` | 5 blueprints (Li 2025) | §2, §4 |
| **ADR** | `docs/spec/adr/<NNNN>-*.md` | conventions §2.2 | §2, §4, §11 |
| **SprintPlan** | `docs/sprints/<N>/sprint-plan.md` | conventions §2.3 | §2, §4 |
| **Story** | `docs/sprints/<N>/<id>.md` | conventions §2.4 | §2, §4, §10 |
| **Bug** | `docs/sprints/<N>/<bug-id>.md` | conventions §2.5 | §2, §4 |
| **PlanArtifact** | inline na story / chat | 06-plan-artifact | §2, §9 |
| **FinalArtifact** | inline + execution log | 06b-final-artifact | §2, §9 |
| **EvidenceBundle** | §4 do Final Artifact | 06b §4 | §2 |
| **CausalRecord** | §5 do Final Artifact | 06b §5 (Lee 2026) | §2 |
| **PhaseSummary** | `docs/memory/<fase>/_summary.md` | conventions §2.6 | §6, §8 |
| **ExecutionLog** | `docs/memory/execution/*.md` | conventions §2.7 | §4, §6 |
| **TelemetryEvent** | `docs/memory/telemetry.jsonl` | telemetry-event-schema.json | §5, §14 |
| **ApprovalEntry** | `docs/memory/approvals.jsonl` | approval-entry-schema.json | §5, §15 |
| **CodeMapModule** | `docs/memory/codemap/modules/*.md` | module-template + rubric §2.1 | §4, §5 |
| **CodeMapGraph** | `docs/memory/codemap/graph.json` | graph-template.json (v2) | §5, §17 |
| **BehaviorMap (L1)** | `docs/memory/codemap/BEHAVIORS.md` | 16-behavior-map-protocol §2 | §17, §18 |
| **BehaviorStage (L2/L3)** | `docs/memory/codemap/behaviors/*.md` | behavior-template | §17, §18 |
| **StateRegister (Z)** | `docs/memory/codemap/state-register.md` | 17-state-register-protocol §2 | §17, §18 |
| **Skill** | `skills/<name>/{SKILL,GUIDE}.md` | 04-skill-template | §3 |
| **Script** | `references/scripts/*.sh` | scripts/README | §3, §7, §13 |

---

## 17. Grafo multicamada — CodeMap v2

`graph.json` deixou de ser um grafo de uma camada (`module` ligado por
`imports`) e passou a carregar as três camadas do Harness Handbook. Gerado
por `codemap-graph.sh`; nenhuma aresta é escrita à mão.

```mermaid
graph TD
    subgraph L1["L1 · BEHAVIORS.md — modelo de execução + índice"]
        IDX[["índice de stages<br/>+ coverage record Y"]]
    end

    subgraph L2["L2 · behaviors/&lt;stage&gt;.md — nós kind=behavior"]
        SA["stage: inspection-approve"]
        SB["stage: inspection-list"]
        SC["stage: dashboard-metrics"]
    end

    subgraph Z["Z · state-register.md — nós kind=state"]
        ST1(["inspection-list-cache<br/>cache-tag"])
        ST2(["inspections.status<br/>db-column"])
    end

    subgraph L3["L3 · âncoras — nós kind=module | file"]
        MA{{"domain-inspections-inspection<br/>#approve · sha bd50582c"}}
        MB{{"application-…-approve-use-case"}}
    end

    IDX --- SA
    IDX --- SB
    IDX --- SC

    SA -- writes --> ST1
    SA -- writes --> ST2
    SA -- reads --> ST2
    SB -- reads --> ST1
    SB -- reads --> ST2
    SC -- reads --> ST1

    SA -. couples_via_state .- SB
    SA -. couples_via_state .- SC
    SB -. couples_via_state .- SC

    SA -- implements --> MA
    MB -- imports --> MA

    classDef beh fill:#1e3a5f,stroke:#4a90d9,color:#e8f0fe
    classDef st fill:#4a2b5c,stroke:#a06cc4,color:#f5e8fe
    classDef mod fill:#1f4529,stroke:#5cb85c,color:#e8fee8
    class SA,SB,SC beh
    class ST1,ST2 st
    class MA,MB mod
```

**Por que a aresta pontilhada é a que importa.** `couples_via_state` é o
fecho derivado da view `Z`: dois stages ficam acoplados quando tocam o mesmo
estado, **mesmo sem nenhuma aresta `imports` entre eles**. Mudar
`inspection-approve` sem olhar `inspection-list` é o modo de falha clássico
(esquecer de invalidar a listagem) — e o grafo de imports é cego para ele.
No paper (Wang et al. 2026, Figura 5) é onde o ganho é maior: requests
*Search-Hostile*, +33,3 pts de win rate.

| Tipo de nó | Origem | Quem cria |
|---|---|---|
| `behavior` | `behaviors/*.md` (frontmatter `stage:`) | agente da story / seed na Spec |
| `state` | `state-register.md` | agente da story / seed na Spec |
| `module` | `modules/*.md` | ritual de codemap (v1, inalterado) |
| `file` | path de âncora L3 sem card de módulo | derivado — sinaliza lacuna |

| Tipo de aresta | De → Para | Derivação |
|---|---|---|
| `imports` | module → module | seção `### Imports` do card |
| `implements` | behavior → module\|file | âncora L3 (`anchor`) |
| `reads` / `writes` | behavior → state | `reads_state:` / `writes_state:` |
| `couples_via_state` | behavior ↔ behavior | **fecho** sobre os estados comuns |

Stage citado no State Register sem card entra como nó `status: unmapped` em
vez de virar ponta pendurada — o paper (§A.2.2) exige que atribuição
desconhecida fique **visível**, não forçada no stage mais próximo.

---

## 18. Fluxo — BGPD (Gate 0) e resincronização

Cinco passos, dois semânticos (agente) e três determinísticos (script). O
invariante do paper (§B.4) é que chamadas de modelo se limitem aos passos
semânticos.

```mermaid
flowchart TD
    Q(["pedido: 'mude a regra de prazo da aprovação'"]) --> P1

    P1["<b>Passo 1 · seleção de stage</b><br/>agente lê BEHAVIORS.md (L1)<br/><i>SEMÂNTICO</i>"]
    P1 --> P2["<b>Passo 2 · expansão por estado</b><br/>behavior-localize.sh<br/>segue Z → couples_via_state<br/><i>DETERMINÍSTICO</i>"]
    P2 --> P3["<b>Passo 3 · seleção de entradas L3</b><br/>agente abre os cards listados<br/>frozen ficam de fora (R2)<br/><i>SEMÂNTICO</i>"]
    P3 --> P4["<b>Passo 4 · expansão por chamada</b><br/>1-hop no grafo de imports<br/><i>DETERMINÍSTICO</i>"]
    P4 --> P5{"<b>Passo 5 · verificação</b><br/>agente ABRE a fonte:<br/>símbolo existe?<br/>ainda é relevante?"}

    P5 -- não --> DESC["§0.4 · descartado<br/>com motivo"]
    P5 -- sim --> EV["Ê_q · evidência verificada<br/>path + âncora + excerto"]

    EV --> G0["<b>Plan Artifact §0</b><br/>+ §3 com coluna Γ"]
    G0 --> G1{"Gate 1 · humano"}
    G1 -- rejeita --> P1
    G1 -- aprova --> EX["execução passo a passo"]

    EX --> D{"Δ = Diff(R, R')<br/>vazio?"}
    D -- sim --> FIM(["nada a resincronizar"])
    D -- não --> SY["<b>behavior-sync.sh --write</b><br/>recalcula fingerprint do corpo<br/>(ignora nº de linha)"]

    SY --> C1{"âncora resolve?"}
    C1 -- "não" --> FRZ["status: frozen<br/>+ coverage record Y"]
    C1 -- "sim, sha mudou" --> REV["atualiza anchor_sha<br/>⚠ revisar 'resumo'<br/><i>SEMÂNTICO</i>"]
    C1 -- "sim, sha igual" --> OKN["inalterada<br/>(símbolo só se moveu)"]

    FRZ --> GR["codemap-graph.sh<br/>regenera graph.json v2"]
    REV --> GR
    OKN --> GR
    GR --> AUD["Final Artifact §2<br/>Γ real vs. Γ declarado"]
    AUD --> LEARN{"tocou arquivo<br/>fora do plano?"}
    LEARN -- sim --> FIX["o Gate 0 não localizou tudo<br/>➜ corrige o Behavior Map AGORA"]
    LEARN -- não --> DONE(["Done Gate"])
    FIX --> DONE

    classDef sem fill:#1e3a5f,stroke:#4a90d9,color:#e8f0fe
    classDef det fill:#1f4529,stroke:#5cb85c,color:#e8fee8
    classDef alert fill:#5c2b2b,stroke:#d9534f,color:#fee8e8
    class P1,P3,REV sem
    class P2,P4,SY,GR det
    class FRZ,FIX alert
```

**O ciclo de aprendizagem é o nó `LEARN`.** Sem ele o Behavior Map só
envelhece: é a auditoria Γ-vs-Δ que transforma cada surpresa de execução em
correção do mapa, na mesma sessão em que o contexto ainda existe. É também o
sinal de falsificação nº 1 da mudança
([`00-paper-analysis-handbook.md`](00-paper-analysis-handbook.md) §6) — se a
taxa de "arquivo fora do plano" não cair em 2 sprints, o Gate 0 está
documentando em vez de localizar.

---

## Referências cruzadas

- Narrativa e princípios: [`00-architecture-and-flow.md`](00-architecture-and-flow.md)
- Convenções mecânicas (schemas): [`00-conventions.md`](00-conventions.md)
- Protocolo de contexto e memória: [`05-execution/00-context-protocol.md`](05-execution/00-context-protocol.md)
- Telemetria: [`05-execution/11-telemetry-protocol.md`](05-execution/11-telemetry-protocol.md)
- Permissão por tier: [`05-execution/12-permission-tiers.md`](05-execution/12-permission-tiers.md)
- Behavior Map e BGPD: [`05-execution/16-behavior-map-protocol.md`](05-execution/16-behavior-map-protocol.md); State Register: [`05-execution/17-state-register-protocol.md`](05-execution/17-state-register-protocol.md)
- Análises de fundamentação: [`00-paper-analysis.md`](00-paper-analysis.md) (Zhou 2026), [`00-paper-analysis-meta-harness.md`](00-paper-analysis-meta-harness.md) (Lee 2026), [`00-paper-analysis-handbook.md`](00-paper-analysis-handbook.md) (Wang 2026)
