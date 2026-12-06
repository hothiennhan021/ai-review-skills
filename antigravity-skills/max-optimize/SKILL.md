---
name: max-optimize
description: >-
  Autonomous 6D audit, refactor & benchmark loop to `PERFECT_CONVERGED` (native
  or 1–3 models). Use for `max-optimize`, "tối ưu tuyệt đối", "review phân tích
  và sửa lại tới khi hoàn hảo", "lặp tới khi hoàn hảo nhất"; not review-only.
---

# Max Optimize v4 (`max-optimize`)

Engine: `$af = "$env:USERPROFILE\.gemini\config\ai-flow.ps1"; if (!(Test-Path -LiteralPath $af)) { $af = "D:\ai-review-skills\scripts\ai-flow.ps1" }` *(fallback: `ai-flow-fallback.md`)*.

## 1. Strict Hierarchy (`Claude > Codex > Gemini`) & 6D Rubric
- **Role Resolution** *(canonical rank regardless of input order; higher models NEVER edit source files)*:
  - **Native (`Gemini` only)**: Gemini Brain/Worker + `flash` digests + fresh Cold-Eye Reviewers (`run_workflow` `parallel()` / `invoke_subagent` `inherit`).
  - **Pair**: `Claude+Gemini` = Claude Brain/Judge (`0` edits) → Gemini Worker; `Codex+Gemini` = Codex Brain/Auditor (`0` edits) → Gemini Worker; `Claude+Codex` = Claude Brain/Judge (`0` edits) → `ask-codex -Mode write` Worker (Gemini zero-touch relay).
  - **Tri-Model (`Claude + Codex + Gemini`)**: **Claude** (Brain/Judge, `0` edits) > **Codex** (`audit-codex -Preset optimize`, `0` edits) > **Gemini** (Sole Worker). **`Gemini Carbon`** retains full authority to re-analyze findings against code/benchmarks, log `REJECTED(1-line proof)` for provable Codex false positives, or escalate contested `[P0]`/`[P1]` items via `ask-claude -Preset fix-plan`.
- **6D Rubric**: `[P0]` Correctness/FSM/Bounds/Race/Timing; `[P1]` Complexity/Alloc/Batching/Disposal/Hardware(LUT/FF/Fmax); `[P1]` Clean Architecture/Zero Dead Code; `[P1]` Security & Secret Hygiene (tree+history); `[P1]` Regression Tests & Benchmarks vs `BASELINE.md`; `[P2]` `0` Warnings & Accurate Docs.

## 2. Perfection Loop (`MAX_ROUNDS = 10`, Hands-Off)
1. **Phase 0 (Controlled Baseline)**: Run `& $af -Action init`, `map -Targets <files_or_dirs>`, `snapshot -Round 0`, and `verify -CommandLine "<cmd>"` → record exact commands, seeds/inputs, environment, fixture SHA, repetitions, and baseline metrics in `.ai-workflow/BASELINE.md` + `STATE.md`.
2. **Step 1 (Audit → Delta → Mandatory Cold-Eye Gate)**:
   - **`<= 15` files (R1)**: Run participating higher auditor(s) (`audit-claude` / `audit-codex` / `audit-dual -Preset optimize -Round 1 -Targets <files_or_dirs> -ExtraFiles .ai-workflow/BASELINE.md`, or fresh `inherit` Cold-Eye subagent in Native mode; use `-Effort high` on `[P0]` concurrency/timing/algorithmic hotspots).
   - **`> 15` files (R1)**: Fan out 4 parallel shards (`Core/FSM`, `Concurrency`, `Security/Secrets`, `Perf/Tests`) emitting JSONL `{"id","s","f","w","x"}` (reuse shard handles `h(delta)` only within one `run_workflow` call).
   - **Follow-Up (`R2+`) & Convergence Gate**: Re-run the controlled benchmark/test suite into `.ai-workflow/FINAL_BENCH.md` and run participating auditor(s) with `-Preset optimize -Round $k -ExtraFiles .ai-workflow/BASELINE.md,.ai-workflow/FINAL_BENCH.md`; once Delta Slice hits `0` open issues, run **1 fresh cold-eye audit with `-Preset optimize -Round $next -FullCumulative -Targets <files_or_dirs> -ExtraFiles .ai-workflow/BASELINE.md,.ai-workflow/FINAL_BENCH.md`** (certified by highest participating judge) for **`PERFECT_CONVERGED`**.
3. **Step 2 (Worker Fix & Monotonic Ratchet)**: Designated lowest-ranked Worker applies all validated `[P0]`–`[P2]` fixes + deterministic regression tests, runs `-Action verify`, and appends `FIXED(R$k)` / `REJECTED(proof)` via `ledger-append` (revert/rework any benchmark regression or `A → B → A` churn; fail-fast to `STATE.md` on quota/auth error).

**Report**: (1) Active hierarchy & shards, (2) Rounds & ledger totals, (3) Fixes by dimension, (4) `BASELINE.md` vs `FINAL_BENCH.md` metrics.
