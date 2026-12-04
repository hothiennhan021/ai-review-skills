---
name: max-optimize
description: >-
  Run an autonomous, relentless review -> deep analysis -> refactor/optimize ->
  verify loop until the code/design reaches peak perfection (`PERFECT_CONVERGED`).
  Supports flexible cascading model assignment: Model 1 acts as Chief Brain,
  while Model 2 and Model 3 execute tasks delegated by the preceding model; if
  no model is specified, runs 100% on the current native base model. Use when
  the user asks for `max-optimize`, "tối ưu tuyệt đối", "review phân tích và sửa
  lại tới khi hoàn hảo", "lặp tới khi hoàn hảo nhất", or multi-model cascading
  optimization.
---

# Max Optimize — Cascading Review, Analysis & Perfection Loop (`max-optimize`)

Drive any codebase, module, RTL/embedded design, or feature through an
autonomous, hands-off **Audit → Deep Analysis → Delegated Fix/Optimize →
Adversarial Re-Review** loop until every correctness, performance, architecture,
and polish dimension converges to **`PERFECT_CONVERGED`**.

---

## 1. Cascading Model Resolution (`Model 1` → `Model 2` → `Model 3` or Native)

Parse the user's prompt for explicit model names in order (`claude`, `codex`,
`gemini` / `anti`, or specific aliases like `claude:opus`, `codex:o3`):

| Models Specified | Role Assignment (Strict Hierarchy) |
|---|---|
| **None (Default)**<br>*(e.g., "chạy `max-optimize` cho module này")* | **100% Native Base Model (`inherit`)**: Your current Antigravity model acts as Chief Brain and Worker, and spawns a fresh-context `self`/`research` subagent (`Model: "inherit"`) each round as a cold-eye adversarial reviewer so you never rubber-stamp your own edits. |
| **1 Model (`M1`)**<br>*(e.g., "`max-optimize` dùng `claude` làm não")* | **`M1` = Chief Brain & Final Judge** (read-only audit, optimization plan, final sign-off).<br>**Native Base Model** executes all delegated code edits, benchmarks, and tests assigned by `M1`. |
| **2 Models (`M1`, `M2`)**<br>*(e.g., "`max-optimize` `claude` `codex`")* | **`M1` = Chief Brain & Final Judge** (analyzes, writes exact optimization/fix plan, signs off).<br>**`M2` = Delegated Executor & Verifier** (executes everything assigned by `M1`, runs tests/benchmarks, and reports `.md` back to `M1`). |
| **3 Models (`M1`, `M2`, `M3`)**<br>*(e.g., "`max-optimize` `claude` `codex` `gemini`")* | **Strict Chain (`M1` → `M2` → `M3`)**:<br>• **`M1` (Chief Brain)**: Root-cause & bottleneck analysis, perfection rubric, high-level spec, delegates audit/sub-planning to `M2`, makes final `PERFECT_CONVERGED` ruling.<br>• **`M2` (Lead Inspector / Coordinator)**: Executes `M1`'s scout & deep-review tasks, stress-tests edge cases, breaks down concrete patch orders for `M3`, and audits `M3`'s diff/metrics before reporting to `M1`.<br>• **`M3` (Hands-On Worker)**: Applies `M2`/`M1`'s delegated edits & micro-optimizations, runs all builds/sims/tests/benchmarks, and writes compact execution reports. |

### Exact Model Invocation Bindings

- **`claude` (or `claude:<alias>`)**:
  - *Read-only Brain / Inspector (`M1`, or `M2` in 3-model mode)*:
    ```powershell
    $prompt | claude -p [--model <alias>] --permission-mode plan --no-session-persistence --disallowedTools "Edit,Write,NotebookEdit"
    ```
  - *Delegated Writer (`M2` in 2-model mode, or `M3` in 3-model mode)*:
    ```powershell
    $prompt | claude -p [--model <alias>] --permission-mode bypassPermissions --no-session-persistence
    ```
- **`codex` (or `codex:<model>`)**:
  - *Read-only Brain / Scout / Inspector*:
    ```powershell
    codex exec -s read-only [-m <model>] -c 'model_reasoning_effort="high"' -o <out.md> "<prompt>"
    ```
    *(or `codex review -c 'model_reasoning_effort="high"' <SCOPE_FLAGS> "<prompt>"` for diff audits).*
  - *Delegated Writer*:
    ```powershell
    codex exec --full-auto [-m <model>] -c 'model_reasoning_effort="high"' -o <out.md> "<prompt>"
    ```
- **`gemini` / `anti` / Native (or omitted)**:
  - Execute directly in Antigravity on your active model. When acting as cold-eye
    reviewer in 0-model native mode, call `invoke_subagent` (`TypeName: "research"`
    or `"self"`, `Model: "inherit"`) with a strict adversarial audit prompt.

---

## 2. Six-Dimension Perfection Rubric

Every round must audit and optimize across all 6 dimensions (ranked `[P0]` →
`[P1]` → `[P2]`):

1. **`[P0]` Correctness & Edge Cases**: Logic flaws, off-by-one, null/empty/overflow,
   race conditions, clock/reset/timing hazards (for RTL/embedded), error handling,
   and strict adherence to functional contracts.
2. **`[P1]` Algorithmic, Runtime & Resource Efficiency**: Time/space complexity,
   hot-path allocations, I/O & query batching, cache friendliness, latency/throughput,
   or LUT/FF/DSP/BRAM/Fmax/cycle count on hardware targets.
3. **`[P1]` Architecture & Modularity**: Clean boundaries, zero dead code or
   redundant state, minimal coupling, single source of truth.
4. **`[P1]` Safety, Determinism & Hygiene**: Memory/descriptor leaks, security
   validation, deterministic builds/tests, cross-platform/shell safety.
5. **`[P1]` Verification & Benchmark Coverage**: Tests covering tricky boundary
   conditions plus reproducible before/after measurements where applicable.
6. **`[P2]` Zero-Nit Polish**: Zero compiler/linter/type warnings, crisp naming,
   accurate comments/docs matching the final code.

---

## 3. Workflow State & Monotonic Ratchet (`.ai-workflow/`)

Store compact Markdown handoffs in `.ai-workflow/` (if in a git repo, add
`.ai-workflow/` to `.git/info/exclude` so `git diff` stays clean):

- **`STATE.md`**: Active model chain (`M1` / `M2` / `M3`), current round `k`,
  baseline vs latest metrics, open/closed findings, resume checkpoint.
- **Monotonic Non-Regression Ratchet (Mandatory)**:
  - Never keep a change that breaks any existing test/build/simulation or
    worsens measured performance/resource metrics without an explicit correctness
    fix justification. If a round regresses checks or metrics, revert/rework that
    change before proceeding!
  - **Anti-Churn Rule**: Forbid purely subjective A → B → A cosmetic rewrites
    that yield zero correctness, measurable efficiency, or structural clarity gain.

---

## 4. End-to-End Autonomous Perfection Loop

Run continuously **without pausing to ask the user** until `PERFECT_CONVERGED`
(safety circuit-breaker: `MAX_ROUNDS = 10` unless user overrides):

### Phase 0: Scope Lock & Baseline Snapshot

1. Determine target scope (user-specified files/modules, uncommitted git diff,
   branch diff, or whole project).
2. Run existing build, testbench/simulation, unit tests, typecheck, linter, and
   any available benchmark/resource report.
3. Record exact baseline status and numbers in `.ai-workflow/BASELINE.md` and
   `.ai-workflow/STATE.md` (if external `claude` is `M1`, pre-summarize target
   files into `.ai-workflow/CODE_DIGEST.md` under 250 lines to save tokens).

### Phase 1..N: Iterative Cycle (Repeat for `k = 1, 2, ...` Until `PERFECT_CONVERGED`)

#### Step 1 — Deep Review & Root-Cause Analysis (`M1` Brain + `M2` Inspector)
- **3-model mode**: `M2` first performs a read-only deep scan + diff/metric audit
  (`.ai-workflow/M2_AUDIT_Rk.md`), then `M1` reads ONLY compact `.md` digests
  (opening specific cited lines only if needed) to synthesize the master analysis.
- **0 / 1 / 2-model modes**: The Reviewer + `M1` Brain audits the current code,
  diff, and verification/benchmark logs across all **6 Perfection Dimensions**.
- **Early Convergence Gate**:
  - If Round `k >= 2` (or Round `1` if already genuinely optimal), all local
    checks pass 100%, metrics are >= `BASELINE.md`, and **zero** valid `[P0]`,
    `[P1]`, or non-cosmetic `[P2]` improvements remain → `M1` outputs
    **`PERFECT_CONVERGED`** → jump to **Final Sign-Off Report**!
- Otherwise, `M1` outputs `.ai-workflow/OPTIMIZE_PLAN_Rk.md` containing:
  1. Ranked findings `[P0]` / `[P1]` / `[P2]` with root cause & expected gain.
  2. Strict invariants & `DO-NOTs` (what must NOT break).
  3. Concrete, conflict-free work orders delegated to `M2` (and `M2` → `M3` in
     3-model mode).

#### Step 2 — Cascaded Execution & Local Verification (`M2` / `M3` Worker)
- In **3-model mode**, `M2` translates `OPTIMIZE_PLAN_Rk.md` into exact file/line
  patch instructions (`.ai-workflow/M3_TASK_Rk.md`) and delegates execution to
  `M3`; in **1 / 2 / 0-model modes**, the designated Worker executes
  `OPTIMIZE_PLAN_Rk.md` directly.
- Apply all accepted optimizations and fixes for Round `k` in one cohesive batch.
- Run **all** local verification checks (compile/build, simulation, unit tests,
  typecheck, linter) AND re-measure performance/size/timing metrics against
  `BASELINE.md`.
- Write a compact report `.ai-workflow/EXEC_REPORT_Rk.md` (< 180 lines): changes
  made, before/after metrics, and exact verification outputs.

#### Step 3 — Adversarial Check & Ratchet Gate
- Verify no regressions against `BASELINE.md` and prior rounds.
- In **3-model mode**, `M2` verifies `M3`'s diff and test outputs against
  `OPTIMIZE_PLAN_Rk.md` before handing the verified digest back to `M1` for
  Round `k + 1`.
- Update `.ai-workflow/STATE.md`, increment `k = k + 1`, and immediately loop
  back to **Step 1** without asking the user.

---

## 5. Circuit-Breakers & Final Report

- **Stop early ONLY if**:
  1. Any external CLI (`claude` / `codex`) hits auth, quota/rate-limit, or
     network failure → do **NOT** loop or silently swap out the user's chosen
     models; checkpoint `.ai-workflow/STATE.md` and report immediately.
  2. `k > MAX_ROUNDS` or zero-diff / A → B → A oscillation is detected.
- **Final Report (on `PERFECT_CONVERGED`)**:
  1. **Model Chain Used**: `M1` (Brain) → `M2` → `M3` (or `100% Native Base Model`).
  2. **Convergence Summary**: Total rounds run to reach `PERFECT_CONVERGED`.
  3. **Key Optimizations & Fixes Applied**: Grouped by Correctness, Efficiency,
     Architecture, and Polish.
  4. **Before vs. After Verification & Metrics**: Baseline vs. final test/build
     status and measurable improvements.
