---
name: orchestrator
description: >-
  Master multi-agent build & review router (Tier S/M/L, Wave DAGs). Use for
  `orchestrator`, `/orchestrator`, "điều phối tối ưu", "tự chọn luồng và model
  tối ưu", or automatic task routing; not named pipelines.
---

# Adaptive Master Orchestrator v4 (`orchestrator`)

Engine: `$af = "$env:USERPROFILE\.gemini\config\ai-flow.ps1"; if (!(Test-Path -LiteralPath $af)) { $af = "D:\ai-review-skills\scripts\ai-flow.ps1" }` *(fallback: `ai-flow-fallback.md`)*.

## 1. Profiles & Token Law
- **`native`**: Antigravity Brain/Worker + `flash` scouts + sharded `run_workflow` (`inherit`) council.
- **`eco`**: Antigravity Brain + `map`/`codex low` scout + `inherit`/`ask-codex -Mode write` + `audit-codex`.
- **`balanced`** *(Default)*: `spec-claude` Brain + `inherit`/`ask-codex -Mode write` + `audit-dual` (`claude`+`codex`).
- **`council`**: `spec-claude -Effort high` + detached `wave-init`/`branch` workers + `audit-dual` + `run_workflow` shards.
- **Context Firewall (`< 35k` tok)**: Run builds/tests strictly via `& $af -Action verify -CommandLine "<cmd>"`; append findings at EOF via `-Action ledger-append`; offload wide scans to `flash` subagents.

## 2. Workflow
1. **Phase 0 (`init` & Triage)**:
   - **Tier S (`<= 2` files)**: Edit → `verify` → `& $af -Action audit-codex -Round 1` → fix any `[P0]`–`[P2]`.
   - **Tier M (`3–15` files)**: `spec-claude` → build → `audit-dual` → batch fix.
   - **Tier L (`> 15` files)**: Full Wave DAG + Sharded Council below.
2. **Phase 1 (1-Turn Grounded Spec)**: Run `& $af -Action spec-claude -Targets <files_or_dirs> -Prompt "<verbatim_request>" -OutFile .ai-workflow/WAVE_SPEC.md` (auto-uses Clean-CWD `brain` when `truncated=False`, else scoped `review`; run `ask-codex -Mode readonly -Effort low` scout first only if `> 3` files have hidden dataflow).
3. **Phase 2 (Wave Execution)**: Single task runs in workspace (`ask-codex -Mode write -SpecFile .ai-workflow/WAVE_SPEC.md -Milestone <W> -ExtraFiles .ai-workflow/REPO_MAP.md,.ai-workflow/TARGET_SLICE.md` or native worker). Disjoint concurrent tasks use `run_workflow` `workspace="branch"` (`native`) or `wave-init -WaveTask <id>` → worker → `wave-merge -WaveTask <id> -OwnedFiles <list>`, gated by `-Action verify`.
4. **Phase 3 (Convergence, `MAX_ROUNDS = 5`)**: Loop `& $af -Action audit-dual -Round $r -SpecFile .ai-workflow/WAVE_SPEC.md` (`-FullCumulative` on final pass if `deltaMode=True`) → `ledger-append` → batch fix → `verify` until both emit `APPROVED_NO_ISSUES` (fail-fast to `STATE.md` on quota/auth error or 2 zero-diff rounds).

**Report**: (1) Profile/Tier, (2) Waves/shards, (3) Ledger fixes/rejections, (4) Verification metrics.
