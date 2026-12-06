---
name: claude-codex
description: >-
  Zero-touch dual-model pipeline: Claude plans, Codex builds, Claude+Codex
  review in parallel (Gemini never edits code). Use for `claude-codex` or "gọi
  claude codex"; not review-only (`claude-codex-review`).
---

# Claude Plans → Codex Builds → Parallel Review v4 (`claude-codex`)

Engine: `$af = "$env:USERPROFILE\.gemini\config\ai-flow.ps1"; if (!(Test-Path -LiteralPath $af)) { $af = "D:\ai-review-skills\scripts\ai-flow.ps1" }` *(fallback: `ai-flow-fallback.md`)*.

## Strict Hierarchy (`Claude > Codex`; Gemini = Zero-Touch Relay)
- **Claude (Rank 1)**: Sole Planner, Dispute Adjudicator (`fix-plan`), & Final Sign-Off (**never edits source files**).
- **Codex (Rank 2 — Lowest Active Worker)**: Sole code/test writer (`ask-codex -Mode write`).
- **Gemini (Host Relay)**: **NEVER edits/creates/deletes project source files** (**`Gemini Carbon`** may write read-only workspace/dispute notes into `.ai-workflow/` artifacts for Claude's ruling).

## Autonomous Workflow (`.ai-workflow/`)
1. **Phase 1 (1-Turn Grounded Plan)**: Run `& $af -Action init` and `& $af -Action spec-claude -Preset plan -Targets <files_or_dirs> -Context "<chat_context>" -Prompt "<verbatim_request>" -OutFile .ai-workflow/CLAUDE_PLAN.md`.
2. **Phase 2 (1-Turn Pre-Sliced Codex Build)**: Run `& $af -Action ask-codex -Mode write -Effort medium -Preset worker -SpecFile .ai-workflow/CLAUDE_PLAN.md -ExtraFiles .ai-workflow/SPEC_REQUEST.md,.ai-workflow/REPO_MAP.md,.ai-workflow/TARGET_SLICE.md -OutFile .ai-workflow/CODEX_IMPL_REPORT.md`.
3. **Phase 3 (Parallel Dual Review & Claude Sign-Off, `MAX_ROUNDS = 6`)**:
   - Run `& $af -Action audit-dual -Round $r -SpecFile .ai-workflow/CLAUDE_PLAN.md` (add `-FullCumulative` on final pass if `deltaMode=True`).
   - If contested `[P0]`/`[P1]` findings or reviewer disagreements arise, run `& $af -Action ask-claude -Preset fix-plan -SpecFile .ai-workflow/CLAUDE_PLAN.md -ExtraFiles .ai-workflow/CLAUDE_REVIEW.md -TailFile .ai-workflow/CODEX_REVIEW.md -OutFile .ai-workflow/FIX_PLAN.md` first, then delegate `.ai-workflow/FIX_PLAN.md` to `ask-codex -Mode write -Preset worker -SpecFile .ai-workflow/CLAUDE_PLAN.md -TailFile .ai-workflow/FIX_PLAN.md`; otherwise feed uncontested findings directly to `ask-codex -Mode write` and record verified statuses via `ledger-append`.
   - Once **BOTH** emit `APPROVED_NO_ISSUES`, run `-Action verify` + `& $af -Action audit-claude -Preset signoff -FullCumulative -SpecFile .ai-workflow/CLAUDE_PLAN.md` → `PROJECT_COMPLETE` in `STATE.md`!

**Report**: (1) Plan highlights, (2) Changed files, (3) Dual-review rounds & Claude rulings, (4) Passing verification results.
