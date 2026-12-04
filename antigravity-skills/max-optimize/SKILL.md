---
name: max-optimize
description: >-
  Run an autonomous, relentless review -> deep analysis -> refactor/optimize ->
  verify loop until the code/design reaches peak perfection (`PERFECT_CONVERGED`).
  Uses Sharded Cold-Eye Councils via `run_workflow` `parallel()` on multi-module
  targets, Delta-Slice follow-ups, `ISSUES_LEDGER.md`, and zero-bloat token-safe
  CLI flags. Supports cascading models (`Model 1` Brain -> `Model 2` -> `Model 3`)
  or runs 100% on the native model when omitted. Use when the user asks for
  `max-optimize`, "tối ưu tuyệt đối", "review phân tích và sửa lại tới khi hoàn
  hảo", or "lặp tới khi hoàn hảo nhất".
---

# Max Optimize v2 — Sharded Council & Perfection Loop (`max-optimize`)

Drive any codebase, module, RTL/embedded design, or system configuration through
an autonomous, hands-off **Sharded Audit → Root-Cause Plan → Cohesive Optimize →
Monotonic Ratchet** loop until all 6 dimensions hit **`PERFECT_CONVERGED`** —
with minimal rounds and strict token efficiency.

---

## 1. Cascading Model Resolution & Tiered Subagent Routing

Parse explicit model names in order (`claude`, `codex`, `gemini` / `anti`, or
aliases like `claude:opus`, `codex:o3`):

| Models Specified | Role Assignment (Strict Hierarchy) |
|---|---|
| **None (Default)** | **100% Native Mode**: Active Antigravity model acts as Chief Brain & Worker; uses `flash_lite`/`flash` subagents for mechanical digests/log checks and spawns fresh-context **Sharded Cold-Eye Reviewers** (`run_workflow` `parallel()` or `invoke_subagent` `Model: "inherit"`) so you never rubber-stamp your own edits. |
| **1 Model (`M1`)** | **`M1` = Chief Brain & Final Judge** (read-only audit, `OPTIMIZE_PLAN`, final sign-off). **Native Model** executes all code edits, tests, and benchmarks. |
| **2 Models (`M1`, `M2`)** | **`M1` = Chief Brain & Final Judge** (analyzes, locks plan, signs off). **`M2` = Delegated Executor & Verifier** (applies edits, runs checks, writes compact `.md` delta). |
| **3 Models (`M1`, `M2`, `M3`)** | **`M1` (Chief Brain)** → **`M2` (Lead Inspector / Sub-Planner)** → **`M3` (Hands-On Worker & Verifier)**. |

### Zero-Bloat CLI Invocation Bindings (Windows PowerShell 5.1 Safe — Always Pipe `stdin`)

- **`claude` (Read-Only Pure Brain — `0-Tool`, 1-Turn when digest is provided)**:
  ```powershell
  $prompt | claude -p [--model <alias>] --tools "" --disable-slash-commands --strict-mcp-config --no-chrome --exclude-dynamic-system-prompt-sections --no-session-persistence --effort medium
  ```
  *(If `M1`/`M2` needs direct line lookup during audit, replace `--tools ""` with `--permission-mode plan --tools "Read,Grep,Glob"`).*
- **`claude` (Delegated Writer — `M2` in 2-model or `M3` in 3-model mode)**:
  ```powershell
  $prompt | claude -p [--model <alias>] --permission-mode bypassPermissions --disable-slash-commands --strict-mcp-config --no-chrome --exclude-dynamic-system-prompt-sections --no-session-persistence --effort medium
  ```
- **`codex` (Read-Only Scout `low` / Auditor `medium`–`high`)**:
  ```powershell
  $prompt | codex exec -s read-only --ephemeral -c 'mcp_servers={}' [-m <model>] -c 'model_reasoning_effort="medium"' [--output-schema .ai-workflow/findings.schema.json] -o <out.md> -
  ```
  *(Use `low` for repo digests, `medium` for standard audits, and `high` only on disputed `[P0]` concurrency/timing/algorithmic hotspots).*
- **`codex` (Delegated Writer)**:
  ```powershell
  $prompt | codex exec --full-auto --ephemeral -c 'mcp_servers={}' [-m <model>] -c 'model_reasoning_effort="medium"' -o <out.md> -
  ```

---

## 2. Six-Dimension Perfection Rubric

Audit and optimize across all 6 dimensions (ranked `[P0]` → `[P1]` → `[P2]`):
1. **`[P0]` Correctness & Edge Cases**: Logic/rule flaws, off-by-one, null/overflow, race conditions, lock-order/re-entrancy hazards, clock/reset/timing (RTL).
2. **`[P1]` Algorithmic, Runtime & Resource Efficiency**: Complexity, hot-path allocations, I/O/query batching, GDI/socket/stream/timer disposal, LUT/FF/DSP/BRAM/Fmax.
3. **`[P1]` Architecture & Modularity**: Clean boundaries, zero dead/duplicate files, single source of truth.
4. **`[P1]` Safety, Determinism & Secret Hygiene**: Parameterized queries, input bounds, redacted logs, zero hardcoded secrets in working tree (and git history/PR refs when publishing).
5. **`[P1]` Verification & Benchmark Coverage**: Deterministic tests locking every fixed edge case + reproducible metrics vs. `BASELINE.md`.
6. **`[P2]` Zero-Nit Polish**: `0` compiler/linter/NuGet/type warnings, accurate docs matching final code.

---

## 3. Token-Smart State, `ISSUES_LEDGER.md` & Monotonic Ratchet (`.ai-workflow/`)

Exclude `.ai-workflow/` via `.git/info/exclude` inside git repos:
- **`BASELINE.md` & `STATE.md`**: Baseline vs. current build/warning/test/perf metrics, active model chain, round `k`.
- **Append-Only `ISSUES_LEDGER.md`**: Every finding gets a permanent ID (`F-01 | [P0] | file:line | failure_trace | OPEN / FIXED(Rk) / REJECTED(proof)`). Append updates at the bottom so prefix KV-cache stays intact and reviewers never re-litigate closed items.
- **Static-Prefix Prompt Order**: Always structure prompts as `[Static Rubric & Schema] -> [BASELINE.md] -> [ISSUES_LEDGER.md] -> [Round k Delta Slice]`.
- **Shell-Edge Log Filter**: Save full build/test output to `.ai-workflow/logs/raw.log` and surface at most `40` deduplicated summary lines in context.
- **Monotonic Non-Regression Ratchet & Anti-Churn**: Never retain an edit that breaks a check, adds warnings, decreases assertion coverage, or performs subjective `A → B → A` cosmetic churn.

---

## 4. End-to-End Perfection Loop (`MAX_ROUNDS = 10`)

Run continuously **without pausing to ask the user** until `PERFECT_CONVERGED`:

### Phase 0: Scope Lock & Compressed Baseline
1. Run existing build, unit/integration tests, simulation, typecheck/linter, and benchmarks through a compressed log filter.
2. Record exact baseline counts in `.ai-workflow/BASELINE.md` and `.ai-workflow/STATE.md` (if `M1` is external `claude`, generate a `< 220`-line `CODE_DIGEST.md` via `flash` subagent or `codex` `low`).

### Phase 1..N: Sharded Audit → Cohesive Fix → Delta & Cold-Eye Gate

#### Step 1 — Sharded Cold-Eye Audit (Eliminates Multi-Round Blind Spots)
- **Large Scope (`> 15` files, Round 1)**: Instead of one auditor skimming everything, fan out **3–4 parallel read-only shards** via `run_workflow` (`parallel()` with structured JSON schema `{severity, file, lines, scenario, fix}`) or parallel CLI jobs:
  1. *Shard A — Core Domain, Algorithms & FSM/Rule Edge Cases*
  2. *Shard B — Concurrency, Lock Hierarchy, Async Lifecycles & Protocol Ordering*
  3. *Shard C — Security, Auth, SQL/Input Validation & Secret Hygiene*
  4. *Shard D — UI/Resource Disposal, Dependencies, Warnings & Test Gaps*
- **Focused Follow-Up (`Round k >= 2`)**: Audit the **Delta Slice** (`modified files + 1-hop callers/callees`) against `ISSUES_LEDGER.md` first. Once the Delta Slice returns `0` open issues, run **one Full Cold-Eye Convergence Sweep** to certify **`PERFECT_CONVERGED`**.
- Synthesize deduplicated valid findings into `.ai-workflow/OPTIMIZE_PLAN_Rk.md` + `ISSUES_LEDGER.md` with strict invariants and conflict-free work orders.

#### Step 2 — Cohesive Execution & Compressed Verification
- Apply all accepted `[P0]`/`[P1]`/`[P2]` fixes and regression tests for Round `k` in one clean pass.
- Run all build/test/sim/lint/benchmark checks, verify monotonic improvement vs. `BASELINE.md`, write `.ai-workflow/EXEC_REPORT_Rk.md` (`< 120` lines), update `ISSUES_LEDGER.md` + `STATE.md`, and loop immediately to `k + 1`.

---

## 5. Circuit-Breakers & Final Sign-Off Report

- **Stop early ONLY if**: External CLI hits auth/quota/rate-limit error (never silently swap user-selected models; checkpoint `STATE.md` and report) OR `k > MAX_ROUNDS` / zero-diff deadlock.
- **Final Report (on `PERFECT_CONVERGED`)**: (1) Model Chain & Shards Used, (2) Convergence Summary (total rounds & total defects resolved), (3) Key Fixes & Optimizations by category, and (4) Baseline vs. Final Metrics table.
