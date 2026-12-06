---
name: gemini-claude-codex
description: >-
  Tri-model overnight build pipeline (Claude Brain, Gemini Worker, Codex
  Reviewer/Fallback). Use for `gemini-claude-codex`, tri-model project
  execution, or autonomous overnight Gemini+Claude+Codex builds; not dual-model
  or review-only.
---

# Tri-Model Autonomous Pipeline v4 (`gemini-claude-codex`)

Engine: `$af = "$env:USERPROFILE\.gemini\config\ai-flow.ps1"; if (!(Test-Path -LiteralPath $af)) { $af = "D:\ai-review-skills\scripts\ai-flow.ps1" }` *(fallback: `ai-flow-fallback.md`; pair with `/goal`)*.

## 1. Strict Roles
- **Claude (`spec-claude`/`audit-claude`, Opus `medium`)**: Sole Architect & Ruler (never edits files; auto-uses Clean-CWD `brain` when `truncated=False` or scoped `review` when `truncated=True`/external callers needed).
- **Codex (`gpt-6.2-sol`)**: Stage 1 strictly read-only scout (`low`) & reviewer (`audit-codex`, `medium`); Stage 2 overnight fallback worker (`-Mode write`, reviewed by **Claude**).
- **Gemini (YOU)**: Strict Worker & Orchestrator (zero architectural improvisation; log-compressed `-Action verify`).

## 2. Autonomous Workflow (`.ai-workflow/`)
1. **Phase 0 & 1 (1-Turn Grounded Spec)**:
   - Run `& $af -Action spec-claude -Targets <files_or_dirs> -Prompt "<verbatim_request>"` (locks `DESIGN_SPEC.md` with `Global Invariants`, interfaces/ports/FSM/schemas, edge cases, `DO-NOTs`, `Milestone M1..Mk`, `Acceptance Checklist`; run `ask-codex -Mode readonly -Model "gpt-6.2-sol" -Effort low` scout first only if `> 3` files have hidden dataflow).
   - If `> 2` files / new architecture: run `& $af -Action ask-codex -Mode readonly -Model "gpt-6.2-sol" -Preset design-critique -SpecFile .ai-workflow/DESIGN_SPEC.md`; Claude updates `DESIGN_SPEC.md` if `[P0]`/`[P1]` gaps appear (skip on `<= 2`-file Fast-Path).
2. **Phase 2 (Milestone / Wave Loop `Mi`, `<= 2` Rounds)**:
   - Disjoint wave milestones may use `wave-init`/`wave-merge`. Implement `Mi` strictly and run `-Action verify`.
   - Run `& $af -Action audit-codex -Round $r -Model "gpt-6.2-sol" -SpecFile .ai-workflow/DESIGN_SPEC.md -Milestone Mi`.
   - **4-Gate Triage**: Fix directly **ONLY if all 4 hold**: (1) zero `[P0]` and zero `[P1]` design/logic/interface trade-offs (mechanical/guard fixes only), (2) `100% AGREE`, (3) single-function local fix preserving `DESIGN_SPEC.md`, (4) audited in Phase 3. Otherwise run `& $af -Action ask-claude -Preset fix-plan -SpecFile .ai-workflow/DESIGN_SPEC.md -Milestone Mi -TailFile .ai-workflow/CODEX_OUT.md` → `ledger-append` → batch-fix → `verify`.
3. **Phase 3 (Sign-Off)**: Full `-Action verify` + `& $af -Action audit-claude -Preset signoff -FullCumulative -SpecFile .ai-workflow/DESIGN_SPEC.md` → `PROJECT_COMPLETE` in `STATE.md`.

## 3. Overnight Runner ([overnight-runner.ps1](./scripts/overnight-runner.ps1))
`.\overnight-runner.ps1 -ProjectDir "<dir>" -Prompt "<task>"` — Stage 1 `gemini-4-neon` (~70% cap) → Stage 2 `gpt-6.2-sol` (~70% cap) with milestone-scoped `TURN_INPUT.md` and stall/quota guards.
