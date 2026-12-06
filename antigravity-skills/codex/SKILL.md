---
name: codex
description: >-
  Dual-model build pipeline: Gemini plans, pre-slices context & reviews while
  Codex CLI implements & tests (zero Gemini code edits). Use for `codex`, "gọi
  codex", "nhờ codex làm", "codex làm chính"; not review-only (`codex-review`).
---

# Gemini ↔ Codex v4 (`codex`)

Engine: `$af = "$env:USERPROFILE\.gemini\config\ai-flow.ps1"; if (!(Test-Path -LiteralPath $af)) { $af = "D:\ai-review-skills\scripts\ai-flow.ps1" }` *(fallback: `ai-flow-fallback.md`)*. **Gemini NEVER edits project source files.**

## Autonomous Workflow (`.ai-workflow/`)
1. **Phase 0 & 1 (Map & Wave Spec)**:
   - Run `& $af -Action init` and `& $af -Action map -Targets <files_or_dirs>` (`flash` subagent on large repos to keep main context `< 35k` tok); write `.ai-workflow/REQUIREMENTS.md` (goals, constraints, `DO-NOTs`, acceptance criteria).
   - **Fast-Path (`<= 2` files)**: Write `.ai-workflow/DESIGN_SPEC.md` (`M1`) directly → Phase 2.
   - **Full Mode (`> 2` files)**: Draft `DESIGN_DRAFT.md` (`## Global Invariants & Shared Contracts` with exact interfaces/contracts & edge cases, `## Milestone M1..Mk` with disjoint `owned_files`, `## Acceptance Checklist`), run `& $af -Action ask-codex -Mode readonly -Effort low -Preset design-critique -SpecFile .ai-workflow/DESIGN_DRAFT.md`, and lock `DESIGN_SPEC.md`.
2. **Phase 2 (Codex Build & Gemini Review, `MAX_ROUNDS = 6`)**:
   - **Single task**: `& $af -Action ask-codex -Mode write -Header "Implement Milestone Mi strictly per DESIGN_SPEC.md and run verification." -SpecFile .ai-workflow/DESIGN_SPEC.md -Milestone Mi -ExtraFiles .ai-workflow/REPO_MAP.md,.ai-workflow/TARGET_SLICE.md -OutFile .ai-workflow/CODEX_REPORT.md` (cuts Codex shell loops by 50%–75%).
   - **Parallel Wave tasks**: `wave-init -WaveTask <id>` → concurrent `codex.exe` workers in detached worktrees → `wave-merge -WaveTask <id> -OwnedFiles <list>`.
   - **Review**: Run `-Action verify` and `slice-diff -Round $k`. Inspect `DIFF_SLICE.md` (plus real cited lines if needed) + `CODEX_REPORT.md` against `DESIGN_SPEC.md` + `ISSUES_LEDGER.md`. If clean → mark `MILESTONE_APPROVED`; else `ledger-append`, write `FIX_PLAN.md` (optional `ask-codex -Mode readonly` rebuttal on disputed trade-offs), and run `ask-codex -Mode write -Header "Apply FIX_PLAN.md strictly and re-run verification." -SpecFile .ai-workflow/DESIGN_SPEC.md -Milestone Mi -TailFile .ai-workflow/FIX_PLAN.md -OutFile .ai-workflow/CODEX_REPORT.md`.
3. **Phase 3 (Sign-Off)**: Full `-Action verify` + `slice-diff -FullCumulative` check against `REQUIREMENTS.md` → `PROJECT_COMPLETE` in `STATE.md` (fail-fast on quota/auth error or `A → B → A` churn).
