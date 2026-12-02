---
name: codex-review
description: >-
  Run a fully autonomous, hands-off, strict code review and fix loop using
  `codex review -c 'model_reasoning_effort="medium"'` strictly as a read-only
  reviewer. Loops continuously without asking the user until Codex completely
  approves with zero remaining issues (including minor/nit issues). Use when the
  user asks to run Codex review, `codex-review`, auto-review and fix changes
  with Codex, or keep iterating until Codex fully approves.
---

# Codex Strict Review & Fix Loop (Medium Effort)

Use the local `codex review` CLI with **`model_reasoning_effort="medium"`**
strictly as a **read-only reviewer**. You (Antigravity) own all code analysis,
design decisions, edits, and local verification. Never invoke `codex exec` or
let Codex edit files directly.

## Core Behavior (Hands-Off Until Full Approval)

- **Zero user interruptions**: Do **NOT** pause between rounds to ask the user
  for confirmation or approval. Keep looping autonomously until the exit
  condition is met, then deliver one final summary.
- **Zero-nitpick bar**: Unlike lightweight review loops, fix **all valid
  findings across every severity**: `[P0]` (critical/bug/security), `[P1]`
  (logic/edge-case/perf/design), **and valid `[P2]` minor/nit issues**
  (warnings, dead code, clarity, minor edge cases, style inconsistencies).
- **Only finalize when Codex fully approves**: Do not stop just because P0/P1
  are gone — continue until Codex explicitly reports **`APPROVED_NO_ISSUES`**
  with zero remaining valid issues.

## Parameters (Defaults)

- **Reasoning effort**: Always pass `-c 'model_reasoning_effort="medium"'`.
- **Scope**: Auto-detect unless the user specifies one:
  1. If `git status --porcelain` is non-empty → `--uncommitted`
  2. If user specifies a branch → `--base <BRANCH>`
  3. If user specifies a commit → `--commit <SHA>`
  4. If working tree is clean and no target was given → check if `HEAD` is ahead
     of `main` or `master` and use `--base <default-branch>`. If there is no
     diff at all, report and stop immediately.
- **Safety cap**: `MAX_ROUNDS = 8` (user can override explicitly). This is only
  a deadlock circuit-breaker — the normal exit is Codex returning
  `APPROVED_NO_ISSUES`.

## Guardrails (Prevent Deadlocks Without Prematurely Stopping)

1. **One review per batch**: Fix *all* valid findings from a round together
   before calling `codex review` again. Never call `codex review` after every
   individual file edit.
2. **Local verification before every re-review**: Run the project's fast local
   checks (compile/build, simulation, unit tests, typecheck, or linter) after
   applying fixes and confirm they pass *before* starting the next `codex review`
   round.
3. **Critical verification (no blind edits)**: Read the real code around every
   Codex finding. Only reject a finding if it is demonstrably false
   (misread code, breaks spec/tests, or contradicts project constraints). Record
   any rejected false positives so you can explain them briefly in the next
   round's prompt.
4. **Deadlock circuit-breakers**: Stop and report to the user ONLY if:
   - `round == MAX_ROUNDS` and issues still remain, OR
   - No files changed in the current round (zero actionable edits left) and
     Codex still disagrees after seeing your rationale, OR
   - Literal oscillation (A → B → A flip-flop on the same lines across rounds),
     OR
   - `codex review` fails due to auth, rate limit, or network error (fail-fast,
     never retry in a tight loop).

## Workflow

### Step 0: Pre-flight

1. Confirm you are inside a git repository (`git rev-parse --is-inside-work-tree`)
   and determine `<SCOPE_FLAGS>`.
2. Confirm there is a non-empty diff to review.
3. Initialize tracking: `round = 1`, `applied_fixes = []`,
   `rejected_findings = []`.

### Step 1: Run `codex review` at `medium` Reasoning Effort

Execute non-interactively in PowerShell (keep the prompt single-line):

- **Round 1**:
  ```powershell
  codex review -c 'model_reasoning_effort="medium"' <SCOPE_FLAGS> "Perform a thorough, strict code review of all changes. Check for bugs, logic errors, edge cases, timing/concurrency/security issues, design flaws, AND minor/nit issues (dead code, warnings, unclear naming, small cleanup). Tag every finding as [P0], [P1], or [P2] with file path, line, and concise fix guidance. If and ONLY if the code is completely solid with zero remaining P0, P1, or P2 issues, output clearly: APPROVED_NO_ISSUES."
  ```
- **Round 2+** (include brief summary of fixes applied and any verified false
  positives so Codex converges cleanly):
  ```powershell
  codex review -c 'model_reasoning_effort="medium"' <SCOPE_FLAGS> "Follow-up strict review (Round N). Fixes just applied: <1-line summary>. Verified non-issues kept as-is: <none or 1-line rationale>. Verify all fixes, check for regressions, and flag ANY remaining [P0], [P1], or [P2] issues. If the changes are now completely clean with zero remaining issues, output clearly: APPROVED_NO_ISSUES."
  ```

Wait for `codex review` to finish completely before proceeding.

### Step 2: Check Full Approval

- If Codex explicitly outputs **`APPROVED_NO_ISSUES`** and lists zero remaining
  P0/P1/P2 findings → **DONE**. Proceed directly to the Final Report.

### Step 3: Analyze & Select the Best Fix for Every Valid Finding

For each finding reported by Codex:
1. Read the actual code and surrounding context.
2. Decide:
   - **Valid (`[P0]`, `[P1]`, or `[P2]`)**: Analyze trade-offs and choose the
     cleanest, root-cause fix (not a fragile workaround).
   - **Demonstrably false positive**: Only reject if provably incorrect or
     spec-breaking; record a crisp 1-line rationale in `rejected_findings` to
     pass to Codex on the next round.

### Step 4: Batch Fix & Local Verification

1. Apply all accepted fixes for this round in one cohesive batch.
2. Run local verification (tests, build, simulation, typecheck, lint). If
   anything fails, fix it locally *before* calling `codex review` again.
3. Check deadlock conditions (zero diff with repeated rejection, A → B → A
   oscillation, or `round >= MAX_ROUNDS`).

### Step 5: Loop Autonomously (No User Prompting)

- If not approved and no deadlock circuit-breaker triggered: increment `round`
  and immediately return to **Step 1** without asking the user.

## Final Report Format

Present the final result only once the loop finishes:

1. **Final Status**: e.g. `APPROVED_NO_ISSUES after 3 rounds` (or exact
   deadlock reason if stopped early).
2. **Round-by-Round Summary**: Concise list of what Codex flagged and what was
   fixed in each round.
3. **Rejected False Positives** (if any): Brief justification.
4. **Final Verification**: Exact local build/test/sim commands run and their
   passing results.
