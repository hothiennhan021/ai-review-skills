---
name: codex-review
description: >-
  Run a fully autonomous, token-optimized strict code review and fix loop using
  `codex review` strictly as a read-only reviewer. Uses MCP-stripped `-c
  'mcp_servers={}'`, Static-Prefix `stdin` prompts (`-`) for 75%-90% KV-cache
  reuse, append-only `ISSUES_LEDGER.md` to eliminate repeated false positives,
  and compressed local checks until `APPROVED_NO_ISSUES`. Use when the user asks
  to run Codex review, `codex-review`, or auto-review and fix changes with Codex.
---

# Codex Strict Review & Fix Loop v2 (`codex-review`)

Use `codex review` strictly as a **lean, read-only reviewer** while you
(Antigravity) own root-cause analysis, batch fixes, and compressed local
verification until Codex outputs **`APPROVED_NO_ISSUES`**.

## Core Behavior & Token Optimizations

- **Hands-off zero-nitpick bar**: Fix **all valid `[P0]`, `[P1]`, and `[P2]`
  findings** without pausing to ask the user until `APPROVED_NO_ISSUES`
  (`MAX_ROUNDS = 8` safety circuit-breaker).
- **Zero MCP overhead**: Always pass `-c 'mcp_servers={}'` so Codex skips
  starting/injecting external MCP tool schemas during local code review.
- **Static-Prefix First via `stdin` (`-`)**: Never put `"Follow-up review (Round
  N)"` at line 1 (which invalidates prefix KV-cache at token #5). Always pipe
  invariant review rules first, followed by append-only `ISSUES_LEDGER.md`, and
  place the Round `k` delta summary at the very end!
- **Dynamic effort**: Default `-c 'model_reasoning_effort="medium"'`; drop to
  `"low"` on a final verification round when the prior round fixed only minor
  `[P2]` nits.

## Scope Auto-Detection

1. Non-empty `git status --porcelain` → `--uncommitted` (ensure `.ai-workflow/`
   is in `.git/info/exclude` so ledger files never pollute `--uncommitted`).
2. User specifies branch → `--base <BRANCH>`.
3. User specifies commit → `--commit <SHA>`.
4. Clean working tree → if `HEAD` is ahead of `main`/`master`, use `--base <default-branch>`;
   if diff is empty, stop immediately without calling `codex`.

## End-to-End Autonomous Workflow

### Step 0: Pre-Flight
Confirm git repo, non-empty diff, exclude `.ai-workflow/` in `.git/info/exclude`,
and initialize `.ai-workflow/ISSUES_LEDGER.md` (`round = 1`).

### Step 1: Run Lean `codex review` via `stdin` (`Static-Prefix First`)

```powershell
$reviewPrompt = @'
Perform a strict, read-only code review of the target diff.
Check for bugs, logic/edge-case/concurrency/security flaws, regressions, AND valid minor/nit issues (warnings, dead code, naming).
Tag every new finding as [P0], [P1], or [P2] with exact file path, line, and concise fix guidance.
Respect verified entries in the Issues Ledger below (do NOT re-raise REJECTED items with valid proof).
Output ONLY concise findings, or if and ONLY if zero P0/P1/P2 issues remain, output clearly: APPROVED_NO_ISSUES.

## Issues Ledger (Append-Only)
<Contents of .ai-workflow/ISSUES_LEDGER.md, or "None (Round 1).">

## Current Round Delta
Round <k>: <"Initial pass." or 1-line summary of fixes applied in Round k-1>
'@
$reviewPrompt | codex review -c 'mcp_servers={}' -c 'model_reasoning_effort="medium"' <SCOPE_FLAGS> -
```

### Step 2: Convergence Gate
If Codex outputs **`APPROVED_NO_ISSUES`** with zero open findings → proceed to
**Final Report**.

### Step 3: Root-Cause Triage, Batch Fix & Compressed Verification
1. Inspect real surrounding code for every finding; record each in
   `.ai-workflow/ISSUES_LEDGER.md` as `FIXED(Rk)` or `REJECTED(1-line code/test proof)`.
2. Apply all accepted fixes in one cohesive batch.
3. Run fast local verification (build/sim/unit tests/typecheck/lint) with shell
   log compression (`< 40` deduplicated lines); fix any local failure before
   re-calling `codex review`.
4. Stop early only on `round >= MAX_ROUNDS`, zero-diff deadlock, `A → B → A`
   oscillation, or CLI auth/quota/rate-limit error; otherwise increment `round`
   and loop immediately to **Step 1**.

## Final Report Format
1. **Final Status** (`APPROVED_NO_ISSUES after k rounds` or circuit-breaker reason).
2. **Round-by-Round Summary** & **Rejected False Positives** (from `ISSUES_LEDGER.md`).
3. **Final Verification** (commands run and passing metrics).
