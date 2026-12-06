---
name: orchestrator
description: >-
  Master multi-agent build & review router (Tier S/M/L, Wave DAGs). Use for
  `orchestrator`, `/orchestrator`, "điều phối tối ưu", "tự chọn luồng và model
  tối ưu", or automatic task routing; not named pipelines.
---

# Adaptive Master Orchestrator v4 (`orchestrator`)

Engine: `$af = "$env:USERPROFILE\.gemini\config\ai-flow.ps1"; if (!(Test-Path -LiteralPath $af)) { $af = "D:\ai-review-skills\scripts\ai-flow.ps1" }` *(fallback: `ai-flow-fallback.md`)*.

## 1. Hierarchy Law (`Claude > Codex > Gemini`) & Profiles
Higher-ranked models present **never edit source files**; they architect, audit, rule, and verify while the lowest-ranked active model writes code (**`Gemini Carbon`** retains full evidence-based re-analysis/rebuttal authority):
- **`native`** *(1-model)*: Gemini Brain + Worker (`branch` waves) + sharded `run_workflow` (`inherit`) council.
- **`eco`** *(`Codex > Gemini`)*: `ask-codex -Mode readonly -Preset plan` + `audit-codex` (`0` edits) → **Gemini** Worker.
- **`balanced`** *(Default, `Claude > Codex > Gemini`)*: `spec-claude` Brain/Judge (`0` edits) → `audit-codex` Auditor (`0` edits) → **Gemini** Worker.
- **`council`** *(`Claude > Codex > Gemini`, max rigor)*: `spec-claude -Effort high` → detached `wave-init`/`branch` Gemini workers → `audit-dual` + `run_workflow` shards → `audit-claude -Preset signoff`.
- **Context Firewall (`< 35k` tok)**: Run checks via `& $af -Action verify -CommandLine "<cmd>"`; append verified statuses via `ledger-append`; offload wide scans to `flash` subagents.

## 2. Workflow (Profile Roles Fixed First; Tier Controls Decomposition Only)
1. **Triage (`init` & Tier)**: **Tier S (`<= 2` files)** = 1 pass (implement → `verify` → profile auditor → fix → final judge); **Tier M (`3–15` files)** = Spec → Milestones → Audit; **Tier L (`> 15` files)** = Wave DAG + Sharded Council.
2. **Spec**: Lock `.ai-workflow/WAVE_SPEC.md` via profile Architect (`spec-claude -Targets <files_or_dirs> -Prompt "<verbatim_request>" -OutFile .ai-workflow/WAVE_SPEC.md` in `balanced`/`council`; `ask-codex -Mode readonly -Preset architect` in `eco`; native spec in `native`). **Gemini Carbon** may re-analyze gaps in `GEMINI_DESIGN_REVIEW.md` before spec lock.
3. **Waves**: Designated profile Worker implements single tasks or disjoint waves (`run_workflow` `workspace="branch"` or `wave-init`/`wave-merge -OwnedFiles <list>`), gated by `-Action verify`.
4. **Convergence (`MAX_ROUNDS = 5`)**: Run profile Auditor (`audit-dual`/`audit-codex`/native council, `-FullCumulative` on final pass). **Gemini Carbon** re-analyzes findings (`REJECTED(1-line proof)` for provable false positives, or `GEMINI_REBUTTAL.md` → `ask-claude -Preset fix-plan` when Claude participates). Apply fixes, run `verify`, `ledger-append` `FIXED(R$r)`, and loop until clean.

**Report**: (1) Profile/Tier & role chain, (2) Waves/shards, (3) Ledger fixes & Carbon rebuttals, (4) Verification metrics.
