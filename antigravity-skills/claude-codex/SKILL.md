---
name: claude-codex
description: >-
  Zero-touch dual-model pipeline: Claude plans, Codex builds, Claude+Codex
  review in parallel (Gemini never edits code). Use for `claude-codex` or "gọi
  claude codex"; not review-only (`claude-codex-review`).
---

# Claude Plans → Codex Builds → Parallel Review v4 (`claude-codex`)

Engine: `$af = "$env:USERPROFILE\.gemini\config\ai-flow.ps1"; if (!(Test-Path -LiteralPath $af)) { $af = "D:\ai-review-skills\scripts\ai-flow.ps1" }` *(fallback: `ai-flow-fallback.md`)*. **Gemini NEVER edits/creates/deletes project source files.**

## Autonomous Workflow (`.ai-workflow/`)
1. **Phase 1 (1-Turn Grounded Plan)**: Run `& $af -Action spec-claude -Preset plan -Targets <files_or_dirs> -Context "<chat_context>" -Prompt "<verbatim_request>" -OutFile .ai-workflow/CLAUDE_PLAN.md` (auto-uses Clean-CWD `brain` when `truncated=False`, else `review`; run `ask-codex -Mode readonly -Effort low` scout first only if `> 3` files have hidden cross-module dataflow).
2. **Phase 2 (1-Turn Pre-Sliced Codex Build)**: Run `& $af -Action ask-codex -Mode write -Effort medium -Header "Implement CLAUDE_PLAN.md strictly and run verification commands." -SpecFile .ai-workflow/CLAUDE_PLAN.md -ExtraFiles .ai-workflow/SPEC_REQUEST.md,.ai-workflow/REPO_MAP.md,.ai-workflow/TARGET_SLICE.md -OutFile .ai-workflow/CODEX_IMPL_REPORT.md`.
3. **Phase 3 (1-Turn Parallel Dual Review, `MAX_ROUNDS = 6`)**:
   - Run `& $af -Action audit-dual -Round $r -SpecFile .ai-workflow/CLAUDE_PLAN.md [-FullCumulative:$isFinalCheck]`.
   - If **BOTH** `CLAUDE` and `CODEX` emit `APPROVED_NO_ISSUES` (verified with `-FullCumulative` if `deltaMode=True` was used on `r >= 2`) → write `PROJECT_COMPLETE` in `STATE.md` and report!
   - Otherwise `ledger-append` deduplicated `[P0]`–`[P2]` items, run `& $af -Action ask-codex -Mode write -Header "Batch-fix all valid [P0]-[P2] findings per CLAUDE_PLAN.md, skip provable false positives with 1-line proof, and re-run verification." -SpecFile .ai-workflow/CLAUDE_PLAN.md -ExtraFiles .ai-workflow/CLAUDE_REVIEW.md -TailFile .ai-workflow/CODEX_REVIEW.md`, and repeat (fail-fast to `STATE.md` on quota/auth error or `A → B → A` deadlock).

**Report**: (1) Plan highlights, (2) Changed files, (3) Dual-review rounds & fixes, (4) Passing verification results.
