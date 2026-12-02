---
name: agy-review
description: >-
  Run an autonomous, anti-spam code review and fix loop using the Antigravity
  CLI (`agy`) strictly as a read-only external reviewer. Use when the user asks
  to run Antigravity review, `agy review`, auto-review and fix changes with
  Antigravity, or iterate on code quality using `agy`.
---

# Antigravity (`agy`) Auto-Review & Fix Loop

Use the local Antigravity CLI (`agy`) strictly as a **read-only reviewer** via
headless plan mode (`agy -p --mode plan`). You (Claude Code) own all code
inspection, trade-off analysis, edits, and local verification. Never invoke
`agy` with `--mode auto`, `--mode accept-edits`, or
`--dangerously-skip-permissions`.

## Parameters (Defaults)

- **Scope**: Auto-detect unless the user specifies one:
  1. If `git status --porcelain` is non-empty → review uncommitted changes
     (staged, unstaged, and untracked files).
  2. If the user specifies a base branch (e.g. `main`) → review changes against
     `<branch>...HEAD`.
  3. If the user specifies a commit SHA → review that commit (`git show <SHA>`).
  4. If the working tree is clean and no target was given → check whether
     `HEAD` is ahead of `main` or `master` and review `<default-branch>...HEAD`.
     If there is no diff to review, stop immediately without calling `agy`.
- **Max rounds**: `3` (unless the user explicitly sets another limit, e.g.
  "max 5 rounds").
- **Mode**: Autonomous loop by default (review → triage → pick best fix →
  apply batch → verify locally → re-review). If the user asks for
  "review only" / "chỉ xem không sửa", run Round 1 and report without editing.

## Anti-Spam & Convergence Rules (Mandatory)

Follow every rule below to avoid burning tokens on useless review loops:

1. **Hard cap**: Never exceed `MAX_ROUNDS` (default `3`).
2. **One review per batch**: Apply *all* accepted fixes from a round together
   before calling `agy` again. Never call `agy` after every individual file
   edit.
3. **Local checks first**: Before calling `agy` on Round 2+, run fast local
   verification (typecheck, lint, or relevant unit tests if available). Never
   spend a review round on syntax errors or failing tests.
4. **Diff-change gate**: Before each `agy` call, check the current git
   diff/status. If there are no changes since the previous round (or zero diff),
   **STOP** immediately.
5. **Severity gate**: Stop as soon as a round returns **0 P0 and 0 P1** valid
   issues. Never start another round solely for P2 stylistic nits.
6. **Anti-oscillation**: Track findings and rejected suggestions across rounds.
   If `agy` repeats a finding you already verified as a false positive, or
   flip-flops on a subjective preference (A → B → A), **STOP** and surface it
   to the user instead of looping.
7. **Fail-fast on CLI errors**: If `agy` fails due to missing binary, auth,
   rate limit, or network error, **STOP** and report the exact error — do not
   retry in a tight loop.

## Workflow

### Step 0: Pre-flight

1. Confirm you are inside a git repository (`git rev-parse --is-inside-work-tree`)
   and determine the review scope.
2. Confirm there is an actual diff to review. If empty, inform the user and
   stop.
3. Locate the `agy` binary: use `agy` if available on `PATH`, otherwise fall
   back to `"$LOCALAPPDATA/agy/bin/agy.exe"` (Windows).
4. Initialize tracking in your reasoning: `round = 1`, `rejected_findings = []`,
   `applied_fixes = []`.

### Step 1: Call `agy` (Read-Only Headless Review)

Run `agy` non-interactively in read-only `plan` mode with slash commands
disabled so it stays fast, focused, and never modifies files:

- **Round 1**:
  ```bash
  AGY_BIN=$(command -v agy || echo "$LOCALAPPDATA/agy/bin/agy.exe")
  "$AGY_BIN" -p --mode plan --disable-slash-commands "Read-only code review of <SCOPE_DESCRIPTION> in this repo (inspect git diff/status and relevant surrounding code; do NOT edit any files). Report only real bugs, logic errors, edge cases, security issues, regressions, and meaningful design flaws. Tag every finding as [P0] (critical/bug/security), [P1] (important logic/edge-case/perf/maintainability), or [P2] (minor nit). Include file path, line, and concise rationale. If no P0/P1 issues exist, state clearly: NO_MAJOR_ISSUES."
  ```
- **Round 2+** (include brief context of what changed so `agy` verifies fixes
  instead of inventing new nits):
  ```bash
  "$AGY_BIN" -p --mode plan --disable-slash-commands "Follow-up read-only review (Round N) of <SCOPE_DESCRIPTION>. Previous fixes applied: <short 1-line summary>. Verify these fixes and check only for regressions or remaining [P0]/[P1] bugs/edge cases. Do NOT edit files and do not raise new stylistic [P2] nits. If no P0/P1 issues remain, state clearly: NO_MAJOR_ISSUES."
  ```

Optional flags when requested by the user: `--model <model>` or
`--effort <low|medium|high|max>`.

### Step 2: Critical Triage & Best-Approach Analysis

Do **not** blindly accept every `agy` comment. For each finding:

1. **Inspect the actual code** around the cited file and lines (and callers if
   relevant).
2. **Classify**:
   - **Accept (P0 / P1)**: Verified real bug, edge case, security flaw, data
     loss risk, broken contract, or clear maintainability/correctness win.
   - **Reject (False positive / Out of scope)**: Misread code, invalid
     assumption, breaks project conventions, or unrelated to the current
     change. Record in `rejected_findings` with a 1-line reason.
   - **Defer (P2 nit)**: Subjective style or trivial nit. Only apply if
     zero-risk and you are already editing that file for a P0/P1 fix. Never
     trigger a new round for P2 items alone.
3. **Choose the best fix direction**:
   - When multiple fixes are possible, compare root-cause cleanliness, blast
     radius, performance, and consistency with the existing codebase.
   - Pick the simplest root-cause fix — avoid hacks or over-engineering.

### Step 3: Check Stop Conditions

Stop the loop **before editing or re-reviewing** if any of the following holds:

- `agy` reported `NO_MAJOR_ISSUES` (or no valid P0/P1 findings remain after
  triage).
- All remaining findings are rejected false positives or pure P2 nits.
- Every remaining finding is a repeat of an already-rejected/oscillating item.

### Step 4: Batch Fix & Local Verification

1. Apply all accepted fixes for this round in one cohesive batch.
2. Run relevant local checks (tests, typecheck, build, or linter) if available
   in the workspace. If a check fails, fix it locally *before* considering
   another `agy` review round.
3. Verify the working tree actually changed compared to before this round.

### Step 5: Decide Whether to Repeat

- If `round < MAX_ROUNDS` AND at least one P0/P1 fix was applied in this round:
  increment `round` and return to **Step 1**.
- Otherwise, stop and present the final report.

## Final Report Format

When the loop ends, give the user a concise summary:

1. **Status & Stop Reason**: e.g. `Clean after 2 rounds (NO_MAJOR_ISSUES)` or
   `Stopped at max 3 rounds`.
2. **Fixes Applied**: Bullet list grouped by round — what was fixed and why the
   chosen approach was best.
3. **Rejected / Deferred Findings**: Any `agy` comments intentionally skipped,
   with brief justification.
4. **Verification**: Local tests/lint/build commands run and their results.
