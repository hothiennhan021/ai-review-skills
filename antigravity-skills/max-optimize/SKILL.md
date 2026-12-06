---
name: max-optimize
description: >-
  Autonomous 6D audit, refactor & benchmark loop to `PERFECT_CONVERGED` (native
  or 1–3 models). Use for `max-optimize`, "tối ưu tuyệt đối", "review phân tích
  và sửa lại tới khi hoàn hảo", "lặp tới khi hoàn hảo nhất"; not review-only.
---

# Max Optimize v4 (`max-optimize`)

Engine: `$af = "$env:USERPROFILE\.gemini\config\ai-flow.ps1"; if (!(Test-Path -LiteralPath $af)) { $af = "D:\ai-review-skills\scripts\ai-flow.ps1" }` *(fallback: `ai-flow-fallback.md`)*.

## 1. Cascading Chain & 6D Rubric
- **Models**: **None** = Native Brain/Worker + `flash` digests + fresh Cold-Eye Reviewers (`run_workflow` `parallel()` / `invoke_subagent` `inherit`); **`M1`** = `M1` Brain/Judge + Native Worker; **`M1,M2`** = `M1` Brain + `M2` Worker; **`M1,M2,M3`** = `M1` Brain → `M2` Inspector → `M3` Worker (`audit-claude`/`audit-codex -Preset optimize -Effort medium|high`; use `high` for `M1` deep root-cause or `[P0]` concurrency/timing/algorithmic hotspots).
- **6D Rubric**: `[P0]` Correctness/FSM/Bounds/Race/Timing; `[P1]` Complexity/Alloc/Batching/Disposal/Hardware(LUT/FF/Fmax); `[P1]` Clean Architecture/Zero Dead Code; `[P1]` Security & Secret Hygiene (tree+history); `[P1]` Regression Tests & Benchmarks vs `BASELINE.md`; `[P2]` `0` Warnings & Accurate Docs.

## 2. Perfection Loop (`MAX_ROUNDS = 10`, Hands-Off)
1. **Phase 0 (Baseline)**: Run `& $af -Action init`, `map -Targets <files_or_dirs>`, `snapshot -Round 0`, and `verify -CommandLine "<cmd>"` → save `.ai-workflow/BASELINE.md` + `STATE.md`.
2. **Step 1 (Audit → Delta → Mandatory Cold-Eye Gate)**:
   - **`<= 15` files (R1)**: Run `audit-claude` / `audit-codex` / `audit-dual -Preset optimize -Round 1 -Targets <files_or_dirs> -ExtraFiles .ai-workflow/BASELINE.md` (or fresh `inherit` Cold-Eye subagent in Native mode).
   - **`> 15` files (R1)**: Fan out 4 parallel shards (`Core/FSM`, `Concurrency`, `Security/Secrets`, `Perf/Tests`) emitting `.ai-workflow/strict-schema.json` or JSONL `{"id","s","f","w","x"}`. Inside one `run_workflow` script, keep shard handles (`h = agent(...)`) and pass deltas via `h(delta)` (handles never cross separate `run_workflow` calls).
   - **Follow-Up (`R2+`)**: Run `audit-claude` / `audit-codex -Preset optimize -Round $k -ExtraFiles .ai-workflow/BASELINE.md`.
   - **Convergence Gate**: When Delta Slice hits `0` open issues, run **1 fresh cold-eye audit with `-FullCumulative -Targets <files_or_dirs>`** to certify **`PERFECT_CONVERGED`**.
3. **Step 2 (Cohesive Fix & Monotonic Ratchet)**: `ledger-append` deduplicated items, apply all `[P0]`–`[P2]` fixes + regression tests in one batch, and run `-Action verify`. Revert/rework any edit that adds warnings, drops assertions, regresses `BASELINE.md`, or flip-flops `A → B → A`. Fail-fast to `STATE.md` on CLI quota/auth error (never swap user-chosen models).

**Report**: (1) Models/shards, (2) Rounds & ledger totals, (3) Fixes by dimension, (4) `BASELINE.md` vs Final metrics.
