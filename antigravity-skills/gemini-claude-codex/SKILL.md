---
name: gemini-claude-codex
description: >-
  Tri-model overnight build pipeline (Claude Brain, Codex Auditor/Failover,
  Gemini Worker). Use for `gemini-claude-codex`, tri-model project execution, or
  autonomous overnight Gemini+Claude+Codex builds; not dual-model or review-only.
---

# Tri-Model Autonomous Pipeline v4 (`gemini-claude-codex`)

Engine: `$af = "$env:USERPROFILE\.gemini\config\ai-flow.ps1"; if (!(Test-Path -LiteralPath $af)) { $af = "D:\ai-review-skills\scripts\ai-flow.ps1" }` *(fallback: `ai-flow-fallback.md`; pair with `/goal`)*.

## 1. Strict Hierarchy (`Claude > Codex > Gemini`)
- **Claude (`spec-claude`/`audit-claude`, Rank 1)**: Sole Architect, Dispute Judge & Final Sign-Off (**never edits source files**).
- **Codex (`gpt-6.2-sol`, Rank 2)**: Stage-1 strictly read-only Design Critic & Milestone Auditor (`audit-codex`, **never edits source files** while Gemini is active); Stage-2 overnight fallback writer **only** after confirmed Stage-1 Gemini quota exhaustion (supervised read-only by **Claude**).
- **Gemini (YOU, Rank 3)**: Sole Stage-1 Worker & `-Action verify` runner. **`Gemini Carbon`** retains full authority to re-analyze specs (`GEMINI_DESIGN_REVIEW.md`) & review findings against cited code/tests — logging `REJECTED(1-line proof)` for provable Codex false positives or submitting `GEMINI_REBUTTAL.md` to **Claude** for binding rulings.

## 2. Autonomous Workflow (`.ai-workflow/`)
1. **Phase 0 & 1 (Grounded Spec)**:
   - Run `& $af -Action init` and `& $af -Action spec-claude -Targets <files_or_dirs> -Prompt "<verbatim_request>"` (locks `DESIGN_SPEC.md` with `Global Invariants`, interfaces/FSM/schemas, `DO-NOTs`, `Milestone M1..Mk`, `Acceptance Checklist`).
   - If `> 2` files / new architecture: run `& $af -Action ask-codex -Mode readonly -Model "gpt-6.2-sol" -Preset design-critique -SpecFile .ai-workflow/DESIGN_SPEC.md` (+ optional `GEMINI_DESIGN_REVIEW.md` on **Gemini Carbon**); Claude updates `DESIGN_SPEC.md` if `[P0]`/`[P1]` gaps appear.
2. **Phase 2 (Milestone / Wave Loop `Mi`, `<= 2` Rounds)**:
   - Gemini implements `Mi` strictly (disjoint waves via `wave-init`/`wave-merge`) and runs `-Action verify -CommandLine "<cmd>"`.
   - Run `& $af -Action audit-codex -Round $r -Model "gpt-6.2-sol" -SpecFile .ai-workflow/DESIGN_SPEC.md -Milestone Mi`.
   - **Triage**: **Gemini Carbon** may log `REJECTED(1-line proof)` via `ledger-append` for provable false positives; fix mechanical `[P2]`/local guards directly when all 4 gates hold (`0` `[P0]`/`[P1]` design/interface trade-offs, `100% AGREE`, local to `Mi`, audited in Phase 3); otherwise run `& $af -Action ask-claude -Preset fix-plan -SpecFile .ai-workflow/DESIGN_SPEC.md -Milestone Mi -TailFile .ai-workflow/CODEX_OUT.md` (attach `GEMINI_REBUTTAL.md` in `-ExtraFiles` if contested) → fix → `verify` → `ledger-append`.
3. **Phase 3 (Sign-Off)**: Full `-Action verify` + `& $af -Action audit-claude -Preset signoff -FullCumulative -SpecFile .ai-workflow/DESIGN_SPEC.md` → `PROJECT_COMPLETE` in `STATE.md`.

## 3. Overnight Runner ([overnight-runner.ps1](./scripts/overnight-runner.ps1))
`.\overnight-runner.ps1 -ProjectDir "<dir>" -Prompt "<task>"` — Stage 1 `Claude > Codex > Gemini` → quota-confirmed Stage 2 `Claude > Codex` failover (`exit 0` complete, `2` resumable pause, `1` error/stall).
