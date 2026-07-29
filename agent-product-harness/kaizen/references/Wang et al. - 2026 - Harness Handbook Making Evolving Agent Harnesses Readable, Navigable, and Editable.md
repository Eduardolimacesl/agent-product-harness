Ruhan Wang

## Harness Handbook: Making Evolving Agent Harnesses Readable, Navigable, and Editable

Ruhan Wang 1,2 Yucheng Shi 1 Zongxia Li 1,3 Zhongzhi Li 1,4 Yue Yu 2 Junyao Yang 1,5 Kishan Panaganti 1 Haitao Mi 1 Dongruo Zhou 2 Leoweiliang 1

1 Tencent HY LLM Frontier 2 Indiana University 3 University of Maryland, College Park 4 University of Georgia 5 National University of Singapore

ruhwang@iu.edu, yuchengshi@tencent.com

arXiv:2607.13285v1 [cs.AI] 14 Jul 2026 — https://ruhan-wang.github.io/Harness-Handbook/

## Abstract

The capability of a modern AI agent depends not only on its foundation model but also on its harness, which constructs prompts, manages state, invokes tools, and coordinates execution. As models, APIs, execution environments, and application requirements change, the harness must be continually modified to add capabilities or adapt existing behaviors. Before a human developer or coding agent can make such a change, they must identify all code locations that implement the target behavior. This is difficult because production harnesses are often large, tightly coupled, and behaviorally distributed across files, functions, execution stages, and state transitions, whereas modification requests describe what the system should do and repositories are organized by files, functions, and modules. Existing approaches to code search, repository indexing, and long-context processing make code easier to inspect, but they still leave developers and coding agents to recover this mapping themselves. Behavior localization is therefore a central bottleneck in harness evolution. We introduce the Harness Handbook, a behavior-centric representation synthesized automatically from a harness codebase through static program analysis and LLM-assisted behavioral structuring, which organizes implementation knowledge around system behaviors and links each behavior to the corresponding source code. We also introduce Behavior-Guided Progressive Disclosure (BGPD), which guides coding agents from high-level behavior descriptions to relevant implementation details and verifies candidate locations against the current source. We evaluate Harness Handbook on diverse modification requests from two open-source agent harnesses. Handbook-Assisted planning improves behavior localization and edit-plan quality while using fewer planner tokens. The largest gains appear for changes involving scattered implementation sites, rarely executed code paths, and cross-module interactions. These findings indicate that evolving complex agentic systems depends not only on generating edits, but also on determining where those edits should be made.

## Contributions

- Defines **behavior localization** as finding all code locations that implement the behavior described in a modification request. Necessary before a complete edit can be planned.
- Introduces the **Harness Handbook**, which organizes implementation knowledge by what the harness does and links each behavior directly to its source code, plus an automated framework that builds Handbook instances from existing codebases via static program analysis and LLM-assisted behavioral structuring.
- Introduces **Behavior-Guided Progressive Disclosure (BGPD)**, a workflow that guides coding agents from high-level behavior descriptions to relevant implementation details in stages.
- Evaluates on 60 modification requests across two open-source harnesses (Terminus-2, Codex), comparing Handbook-Assisted BGPD planning against planning without Handbook access.

## 3.1 Representation

Document tree D (L1–L3) plus a complementary state-register view Z.

- **L1 system overview** — architecture, execution model, major stages, global data flow.
- **L2 component overview** — per stage: responsibilities, inputs, outputs, dependencies, local state, exceptional cases.
- **L3 unit deep dive** — source-grounded implementation entries with locators.
- **Z state register** — state relationships that cross stage boundaries.

Two rules: **progressive disclosure** (readers move L1→L3 only when the task requires more detail) and **behavior–implementation alignment** (every active L3 locator must still resolve to the current repository; a locator that cannot be revalidated is *frozen* and excluded from localization until refreshed — the repository remains the authority).

## 3.2 Construction

Leaf mode g ∈ {function, file}, fixed for the handbook's lifetime. `function-as-leaf` starts from a trusted seed skeleton S0; `file-as-leaf` infers the skeleton from file cards.

- **Phase I — Static Fact Extraction.** Deterministic, no LLM calls. Language adapters extract functions, named external boundaries, source locations, signatures, call edges. The program graph G keeps only calls resolving to an internal function or named boundary; unresolved calls are logged rather than assigned guessed targets.
- **Phase II — Behavioral Organization.** Source units mapped into the execution-stage skeleton S. Function mode proposes function-to-stage assignments refined by iterative review (a function may belong to several stages, whole or as contiguous regions). File mode summarizes files as cards, infers S, then organizes files per stage. Uncovered files and unresolved issues stay explicitly recorded in the coverage record Y.
- **Phase III — Hierarchical Synthesis and Packaging.** Builds L1–L3 plus the register view; every L3 entry linked to a statically identified location and validated against the current repo; renders V and packages the resync state K_g.

## 3.3 Modification and Resynchronization

Algorithm 1: g ← LeafMode(H); Ê_q ← BGPD(q,H,R); (P,Γ) ← Plan(q,Ê_q); R' ← Execute(R,P); Δ ← Diff(R,R'); if Δ ≠ ∅ then H' ← Resync_g(H,R,R',Δ,Γ).

**BGPD (§3.3.1, §B.1).** Stage selection from L1/L2 → follow Z to add stages coupled through shared state ("recovers behavior that is structurally distant yet mutually dependent, such as a value written in one stage and consumed several stages later") → select L3 entries and retrieve locators → expand along call relations in G (external boundary nodes provide context but are never returned as edit sites) → open R, resolve each locator, keep only sites still relevant to q. Result: verified evidence Ê_q with file path, optional function/region anchor, and current source excerpt.

**Edit planning (§3.3.2).** Each edit block records target file, optional anchor, current source excerpt, intended change. Each also emits an action declaration; declarations collected as Γ = (Γ_modify, Γ_add, Γ_remove), with a rename encoded as one removal and one addition. Δ is the factual record and drives handbook invalidation; Γ is used only to check whether execution followed the plan.

**Resynchronization (§3.3.3, §B.4).** Every non-empty Δ triggers Resync_g, updating only affected parts where possible. Function mode matches functions by body fingerprints that ignore line numbers — a function that only moves is treated as unchanged and its locator shifted by the line offset; a rename is detected by matching the body below the signature line. File mode uses file-set differences and content hashes. If S still accommodates the change, only affected entries and their enclosing structure are refreshed; otherwise the construction algorithm is rerun with the same g and stored Θ. Conservative handling: source that cannot be parsed or classified is frozen or recorded in the coverage record, never guessed. Model calls are limited to four semantic steps — classification, file assignment, within-stage organization, and description revision; all other operations are deterministic.

## 4. Experiment

Read-only planner built with NexAU, powered by DeepSeek-V4-Pro. Baseline explores the repository directly; Handbook-Assisted uses a BGPD-consistent navigation policy. Everything else held fixed. Plan quality judged independently by GPT-5.5, Opus 4.8 and DeepSeek-V4-Pro on Localization, Scope Control and Reasoning, weighted S = 0.5·S_Loc + 0.25·S_Scope + 0.25·S_Reason; win declared at δ ≥ 3 points.

Benchmarks: **Terminus-2** (Python terminal agent, 6 source files, 103 internal functions, function-as-leaf, 20 stages / 106 L3 entries / 10 state registers) and **Codex** (Rust monorepo, 2,267 files, 34,363 internal functions, file-as-leaf, 140 stages / 2,267 L3 entries / 62 state registers). 30 requests each, grouped by type into Query (Q), Cross-file (CF) and Search-Hostile (SH), and labeled Easy / Medium / Hard.

### Results

- **Plan quality with lower cost.** Overall win rate 38.3% vs 28.3% on Codex (+10.0) and 45.6% vs 26.7% on Terminus-2 (+18.9), consistent across all three judges. Planner tokens fall from 0.102M to 0.089M per Codex request (−12.7%) and 0.058M to 0.053M on Terminus-2 (−8.6%). "The simultaneous increase in win rate and decrease in token use shows that the improvement is not explained by a larger planning-token budget."
- **A weaker planner matches stronger models.** All 24 Recall/Precision/F1 comparisons against independent reference plans from Opus 4.8 and GPT-5.5 favor the Handbook arm, F1 gains 5.0–18.8 points. Recall and precision rise together. `Wrong` (share of requests with zero overlap against the reference) never increases and falls by up to 25.9 points.
- **Consistent across request type and difficulty.** All six harness-by-type comparisons favor the Handbook (+16.3 to +33.3). Codex improves most on Query (+26.7); Terminus-2 most on Search-Hostile (+33.3). Cross-file improves +16.3 and +20.0. All six harness-by-difficulty comparisons positive (+3.7 to +33.3), non-monotonic in labeled difficulty.

## 5. Conclusion

"These results indicate that making the relationship between behavior and implementation explicit can improve both modification planning and localization efficiency without requiring a larger planning-token budget." Beyond modification planning, a behavior-centric representation that stays synchronized with the code can support behavior auditing and regression-impact analysis. Next step: harness self-evolving — using the handbook as shared behavioral memory so an agent can autonomously close the loop of localization, planning, execution and resynchronization as the repository evolves.

---

> **Nota deste harness.** Análise crítica e as 6 mudanças que este paper
> motivou (HB-1…HB-6), incluindo o que **não** implementamos e por quê:
> [`references/00-paper-analysis-handbook.md`](../../references/00-paper-analysis-handbook.md).
