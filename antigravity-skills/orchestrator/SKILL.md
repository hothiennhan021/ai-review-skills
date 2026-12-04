---
name: orchestrator
description: >-
  Adaptive master multi-agent & multi-model orchestrator for Google Antigravity.
  Automatically runs pre-flight CLI/quota checks, classifies task complexity
  (Tier S / M / L), decomposes large builds into Wave DAGs with disjoint file
  ownership (`run_workflow` parallel branches or `--worktree`), enforces
  Static-Prefix KV-cache prompts, 0-tool/lean-MCP CLI flags, shell-edge log
  compression, and `ISSUES_LEDGER.md` convergence gates. Use when the user asks
  for `orchestrator`, `/orchestrator`, "điều phối tối ưu", "tự chọn luồng và
  model tối ưu", or wants automatic task routing with minimum token burn.
---

# Adaptive Master Orchestrator (`orchestrator`)

Route and execute any engineering task at **minimum token/quota cost** and
**maximum correctness** by combining **Adaptive Complexity Triage**, **DAG Wave
Parallelism**, **Context Firewalling**, and **Zero-Bloat CLI Profiles**.

---

## 1. Execution Profiles & Model Routing

Parse optional profile hints from the user prompt (`native`, `eco`, `balanced`,
`council`); default to **`balanced`** when external CLIs are healthy, or
**`native`** if running solo inside Antigravity:

| Profile | Chief Brain (Spec & Rulings) | Scout / Fast Helper | Worker(s) | Review Gate |
|---|---|---|---|---|
| **`native`** *(0 external CLI cost)* | Active Antigravity Model (`inherit`) | `run_workflow` / subagent (`flash_lite` / `flash`) | `inherit` (or parallel `workspace="branch"` workers) | Sharded `run_workflow` Cold-Eye Council (`inherit`) |
| **`eco`** *(Low cost, no Claude)* | Active Antigravity Model (`inherit`) | Subagent `flash_lite` or `codex` (`low`) | Gemini (`inherit`) or `codex exec` (`medium`) | `codex review` (`medium`, `-c 'mcp_servers={}'`) |
| **`balanced`** *(Default — Peak ROI)* | `claude -p` (`--tools ""`, `medium`) | Subagent `flash` or `codex` (`low`) | Gemini (`inherit`) or `codex exec` (`medium`) | Parallel `codex review` + `claude` final gate |
| **`council`** *(Mission-critical)* | `claude -p` (`medium`/`high`) | `codex` (`low`) + subagent `flash` | Parallel Wave workers (`--worktree` / `branch`) | Parallel `claude` + `codex` + Sharded `run_workflow` |

---

## 2. Four-Layer Token Economy Law (Mandatory Across Every Call)

1. **Main-Thread Context Firewall (< 40k Tokens)**:
   - Never dump full multi-file explorations or raw compiler/test logs into the
     main conversation. Delegate repo scouting and log-heavy verification to
     `invoke_subagent` / `run_workflow` (`flash_lite` or `flash` for mechanical
     digests; `inherit` for deep reasoning) returning compact JSON (`< 300`
     tokens via `schema=...`).
2. **Zero-Bloat CLI Invocations (Windows PowerShell 5.1 Safe — Always Pipe via `stdin`, Never Inline Multiline `"..."`, Never `&&`/`||`)**:
   - **Claude Pure-Brain (`0-Tool`, 1-Turn Guaranteed)**:
     ```powershell
     $prompt | claude -p --tools "" --disable-slash-commands --strict-mcp-config --no-chrome --exclude-dynamic-system-prompt-sections --no-session-persistence --effort medium
     ```
   - **Claude Scoped Read-Only Reviewer**:
     ```powershell
     $prompt | claude -p --permission-mode plan --tools "Read,Grep,Glob" --disable-slash-commands --strict-mcp-config --no-chrome --exclude-dynamic-system-prompt-sections --no-session-persistence --effort medium
     ```
   - **Codex Lean Scout (`low`) / Reviewer (`medium`) / Worker**:
     ```powershell
     $prompt | codex exec -s read-only --ephemeral -c 'mcp_servers={}' -c 'model_reasoning_effort="low"' -o .ai-workflow/SCOUT.md -
     $prompt | codex review -c 'mcp_servers={}' -c 'model_reasoning_effort="medium"' <SCOPE_FLAGS> -
     $prompt | codex exec --full-auto --ephemeral -c 'mcp_servers={}' -c 'model_reasoning_effort="medium"' -o .ai-workflow/EXEC_REPORT.md -
     ```
3. **Static-Prefix First Prompt Ordering (75%–90% KV Cache Hit Rate)**:
   - Every `stdin` prompt MUST place invariant blocks first and round-varying
     deltas last:
     `[1. Static Role & Schema] -> [2. Locked SPEC.md] -> [3. Append-Only ISSUES_LEDGER.md] -> [4. Current Wave/Round Delta & Pre-Sliced Diff]`.
   - Never place `Round N` or timestamps at the top of a prompt.
4. **Shell-Edge Log Compression & Dynamic `effort` Ladder**:
   - Redirect full build/test/sim output to `.ai-workflow/logs/raw.log` and emit
     at most `40` deduplicated lines (unique warning/error codes + counts +
     first failing locations) to stdout.
   - Use `low` effort for scouting/formatting, `medium` for standard design/code/review,
     and escalate to `high` ONLY on unresolved `[P0]` concurrency/timing/algorithmic
     defects.

---

## 3. End-to-End Adaptive Workflow

Store state in `.ai-workflow/` (append `.ai-workflow/` to `.git/info/exclude` in
git repos so `git diff` stays clean). Run continuously **without asking the
user** unless requirements have a material architectural/destructive ambiguity.

### Phase 0: Pre-Flight Inventory & Complexity Triage

1. **Fast Pre-Flight**: Check git status, workspace size, and (if using external
   CLIs) verify binary availability with `$null | <cli> --version` so non-interactive
   calls never hang on `stdin`.
2. **Classify Task Complexity Tier**:
   - **Tier S (Quick Fix / <= 2 files, clear contract)**: Skip multi-file spec
     ceremony → execute directly → run local check + 1-pass read-only review →
     done.
   - **Tier M (Feature / Single Module, 3–15 files)**: Compact `CONTEXT_PACK.md`
     → Brain locks single `SPEC_COMPACT.md` → Worker implements → Parallel
     Review Gate → `ISSUES_LEDGER.md` fix batch → done.
   - **Tier L (Multi-Module / Full Project / Deep Audit, > 15 files)**: Full
     **DAG Wave Execution + Sharded Council** below.

### Phase 1 (Tier M/L): Low-Cost Scout → Locked Wave DAG Spec

1. **Pre-Sliced Scout (`flash` subagent or `codex` `low`)**: Produce
   `.ai-workflow/PROJECT_SUMMARY.md` (`< 200` lines: tree, public interfaces,
   build/test commands, target slice).
2. **Brain Locks `.ai-workflow/WAVE_SPEC.md` (`0-Tool` Claude or Native Brain)**:
   - Exact invariants, interfaces, edge cases, and explicit `DO-NOTs`.
   - Decompose work into **Waves (`Wave 1`, `Wave 2`, ...)** where tasks inside
     the same Wave declare **strictly disjoint `owned_files`** (`depends_on: []`
     within a wave) so concurrent workers can never collide.

### Phase 2: Wave Execution (Parallel Isolated Workers + Barrier Gate)

For each `Wave w`:
1. **Single task in wave**: Execute directly in the workspace with the chosen
   Worker (`Gemini` or `codex exec --full-auto`).
2. **Multiple independent tasks in wave**:
   - In `native` mode, fan out via `run_workflow` (`parallel(wave_tasks, ...)`
     with `workspace="branch"` and structured JSON finish schema), then merge
     verified branches cleanly.
   - In CLI worker mode, run concurrent workers in isolated git worktrees
     (`codex exec --worktree` or `git worktree add`), run targeted checks per
     worktree, and merge into the integration branch at the wave barrier.
3. **Wave Barrier Check**: Run compressed build/test verification across the
   integrated wave before starting `Wave w + 1`.

### Phase 3: Parallel Sharded Review Council & `ISSUES_LEDGER.md` Convergence

Loop (`round = 1..MAX_ROUNDS`, default `5`) until zero open `[P0]`/`[P1]`/`[P2]`
findings remain:
1. **Parallel Read-Only Audit**:
   - Launch independent review shards or dual models (`claude` read-only +
     `codex review`, or `run_workflow` `parallel()` shards: *Logic/FSM*,
     *Concurrency/State*, *Security/Secrets*, *UI/Perf*) **simultaneously**.
2. **Update Append-Only `.ai-workflow/ISSUES_LEDGER.md`**:
   - Record each unique finding once (`F-01 | [P0] | file:line | failure_trace | OPEN/FIXED/REJECTED(proof)`).
3. **Cohesive Fix Batch & Monotonic Ratchet**:
   - Apply all valid `OPEN` fixes in one pass, re-run compressed local checks,
     and verify zero regressions against baseline warning/test counts.
   - On `round >= 2`, review ONLY the **Delta Slice** (`changed files + 1-hop
     callers`) plus `ISSUES_LEDGER.md`, finishing with a clean verification
     gate.

---

## 4. Guardrails & Final Report

- **Fail-fast & checkpoint**: On CLI auth/quota/rate-limit errors or 2 consecutive
  zero-diff rounds, save resume state to `.ai-workflow/STATE.md` and report
  immediately without tight-loop retries.
- **Final Report**: State (1) Profile & Tier selected, (2) Wave DAG & parallel
  shards executed, (3) Key fixes/decisions from `ISSUES_LEDGER.md`, and
  (4) Baseline vs. final verification metrics.
