---
name: claude-anti
description: >-
  Dual-model debate & build pipeline: Claude CLI (`claude -p`) Brain + Gemini
  Critic, Debater & Worker (no Codex). Use for `claude-anti` or autonomous
  Claude+Gemini debate/building without Codex; not Codex pipelines.
---

# Claude ↔ Antigravity v4 (`claude-anti`)

Engine: `$af = "$env:USERPROFILE\.gemini\config\ai-flow.ps1"; if (!(Test-Path -LiteralPath $af)) { $af = "D:\ai-review-skills\scripts\ai-flow.ps1" }` *(fallback: `ai-flow-fallback.md`)*.

## 1. Strict Hierarchy (`Claude > Gemini`, No Codex)
- **Claude (`claude -p`, Rank 1)**: Sole Architect, Reviewer & Binding Judge (**never edits source files**; auto-uses Clean-CWD `brain` when `truncated=False` or scoped `review` when `truncated=True`/external callers needed).
- **Gemini (YOU, Rank 3 — Sole Active Worker)**: Scout (`flash` subagents on large repos `< 35k` tok), Worker & `-Action verify` runner. **`Gemini Carbon`** exercises full re-analysis authority via evidence-backed `< 100`-line `GEMINI_DESIGN_REVIEW.md` and `GEMINI_REBUTTAL.md`, then executes Claude's locked ruling strictly.

## 2. Autonomous Workflow (`.ai-workflow/`)
1. **Phase 0 & 1 (Grounded Spec & Carbon Critique)**:
   - Run `& $af -Action init`. **Fast-Path (`<= 2` files)**: `& $af -Action spec-claude -Targets <files_or_dirs> -Prompt "<verbatim_request>"` locks `DESIGN_SPEC.md` → Phase 2.
   - **Full Mode (`> 2` files)**: `spec-claude -Targets <files_or_dirs> -Prompt "<verbatim_request>" -OutFile .ai-workflow/DESIGN_DRAFT.md` → Gemini re-analyzes in `< 100`-line `GEMINI_DESIGN_REVIEW.md` (`[P0]`–`[P2]`; if zero issues, copy to `DESIGN_SPEC.md`; else `& $af -Action ask-claude -Preset architect -Header "Evaluate GEMINI_DESIGN_REVIEW.md objectively and output the complete locked DESIGN_SPEC.md." -SpecFile .ai-workflow/DESIGN_DRAFT.md -ExtraFiles .ai-workflow/SPEC_REQUEST.md -TailFile .ai-workflow/GEMINI_DESIGN_REVIEW.md -OutFile .ai-workflow/DESIGN_SPEC.md`).
2. **Phase 2 (Milestone & Debate Loop, `MAX_ROUNDS = 6`)**:
   - Gemini implements `Mi`, runs `& $af -Action verify -CommandLine "<cmd>"`, and runs `& $af -Action audit-claude -Round $k -SpecFile .ai-workflow/DESIGN_SPEC.md -Milestone Mi`.
   - **4-Gate Triage**: Skip `CLAUDE_DECISION` **ONLY when all 4 hold**: (1) zero `[P0]` and zero `[P1]` design/logic/interface trade-offs, (2) `100% AGREE`, (3) single-function local fix preserving `DESIGN_SPEC.md`, (4) audited in Phase 3.
   - **Re-Analysis & Ruling**: Write `< 100`-line `GEMINI_REBUTTAL.md` (`AGREE` or `REBUT` + line/test proof) → `& $af -Action ask-claude -Preset fix-plan -SpecFile .ai-workflow/DESIGN_SPEC.md -Milestone Mi -ExtraFiles .ai-workflow/CLAUDE_OUT.md -TailFile .ai-workflow/GEMINI_REBUTTAL.md -OutFile .ai-workflow/CLAUDE_DECISION.md` → batch-fix → `verify` → `ledger-append` `FIXED(R$k)`.
3. **Phase 3 (Sign-Off)**: Full `-Action verify` + `& $af -Action audit-claude -Preset signoff -FullCumulative -SpecFile .ai-workflow/DESIGN_SPEC.md` → `PROJECT_COMPLETE` in `STATE.md` (fail-fast on quota/auth error or `A → B → A` deadlock).

**Report**: (1) Status & rounds/milestone, (2) Key Carbon rebuttals & Claude rulings, (3) Verification metrics.
