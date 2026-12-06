---
name: codex
description: >-
  Explicit Codex CLI worker pipeline: deterministic context slicing & Codex
  execution/testing (zero Gemini source edits). Use for `codex`, "gọi codex",
  "nhờ codex làm", "codex làm chính"; not review-only (`codex-review`).
---

# Explicit Single-Worker Codex Pipeline v4 (`codex`)

Engine: `$af = "$env:USERPROFILE\.gemini\config\ai-flow.ps1"; if (!(Test-Path -LiteralPath $af)) { $af = "D:\ai-review-skills\scripts\ai-flow.ps1" }` *(fallback: `ai-flow-fallback.md`)*.

## Role Contract (Explicit Single-Worker Delegation to `Codex`)
- **Codex (`codex.exe`, Delegated Worker & Planner)**: Plans (`> 2` files), implements all source/test edits (`-Mode write`), and audits its own diffs (`audit-codex`).
- **Gemini (Zero-Touch Host Router)**: **NEVER edits project source files**; prepares `0`-token `REPO_MAP.md + TARGET_SLICE.md` and runs `-Action verify`. **`Gemini Carbon`** retains full authority to re-analyze specs/diffs in `.ai-workflow/` artifacts (`GEMINI_REBUTTAL.md` / `FIX_PLAN.md`) and verify root causes before sign-off.

## Autonomous Workflow (`.ai-workflow/`)
1. **Phase 0 & 1 (Map & Spec)**:
   - Run `& $af -Action init` and `& $af -Action map -Targets <files_or_dirs>`; save `.ai-workflow/SPEC_REQUEST.md` (verbatim goals, `DO-NOTs`, acceptance criteria).
   - **Fast-Path (`<= 2` files)**: Set `$specArg = @{ SpecFile = ".ai-workflow/SPEC_REQUEST.md" }` (no `-Milestone`) and proceed straight to Phase 2.
   - **Full Mode (`> 2` files)**: Run `& $af -Action ask-codex -Mode readonly -Preset architect -ExtraFiles .ai-workflow/SPEC_REQUEST.md,.ai-workflow/REPO_MAP.md,.ai-workflow/TARGET_SLICE.md -OutFile .ai-workflow/DESIGN_SPEC.md` (declaring `## Milestone M1`, `## Milestone M2`, ...; **Gemini Carbon** may audit `DESIGN_SPEC.md` for missing edge cases before Phase 2), and set `$specArg = @{ SpecFile = ".ai-workflow/DESIGN_SPEC.md"; Milestone = $mId }` for each milestone `$mId` (`M1`..`Mk`).
2. **Phase 2 (Codex Build & Verification Loop, `MAX_ROUNDS = 6`)**:
   - **Single task**: `& $af -Action ask-codex -Mode write -Preset worker @specArg -ExtraFiles .ai-workflow/REPO_MAP.md,.ai-workflow/TARGET_SLICE.md -OutFile .ai-workflow/CODEX_REPORT.md` (cuts Codex shell loops by 50%–75%).
   - **Parallel Wave tasks**: `wave-init -WaveTask <id>` → concurrent `codex.exe` workers → `wave-merge -WaveTask <id> -OwnedFiles <list>`.
   - **Verify & Audit**: Run `-Action verify -CommandLine "<cmd>"` and `& $af -Action audit-codex -Round $k @specArg` (+ **Gemini Carbon** diff re-analysis). If clean → `MILESTONE_APPROVED`; else delegate fixes to `ask-codex -Mode write`, re-verify, and `ledger-append` `FIXED(R$k)`.
3. **Phase 3 (Sign-Off)**: Full `-Action verify` + `audit-codex -Round ($k + 1) -FullCumulative -SpecFile $(if (Test-Path -LiteralPath .ai-workflow/DESIGN_SPEC.md) { '.ai-workflow/DESIGN_SPEC.md' } else { '.ai-workflow/SPEC_REQUEST.md' })` → `PROJECT_COMPLETE` in `STATE.md`.
