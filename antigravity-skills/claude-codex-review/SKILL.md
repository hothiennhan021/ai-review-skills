---
name: claude-codex-review
description: >-
  Run a fully autonomous, hands-off 3-phase dual-reviewer pipeline: (1) initial
  read-only review by Claude CLI (`claude -p`), (2) strict autonomous review-fix
  loop using `codex review -c 'model_reasoning_effort="medium"'` until Codex
  fully approves with zero remaining issues, and (3) a final read-only Claude
  review to catch and fix any remaining issues or regressions. Use when the user
  asks for `claude-codex-review`, dual review with Claude and Codex, or the
  Claude -> Codex -> Claude review workflow.
---

# Claude → Codex → Claude Strict Review & Fix Pipeline

Orchestrate **two independent read-only external reviewers** — **Claude CLI**
(`claude -p`) and **Codex CLI** (`codex review`) — in a 3-phase hands-off loop.
You (Antigravity) own all code inspection, trade-off analysis, edits, and local
verification. Neither Claude nor Codex may edit files directly.

## Core Behavior

- **Hands-off execution**: Run Phase 1 → Phase 2 → Phase 3 continuously without
  pausing to ask the user between rounds or phases. Deliver one clear report at
  the end.
- **Strictly read-only reviewers**:
  - Claude is always invoked with `-p --permission-mode plan --no-session-persistence --disallowedTools "Edit,Write,NotebookEdit"`.
  - Codex is always invoked with `codex review -c 'model_reasoning_effort="medium"'` (never `codex exec`).
- **Zero-nitpick bar**: Fix all valid findings (`[P0]`, `[P1]`, and `[P2]`).
  Reject a finding only if it is demonstrably false (misread code or breaks
  spec/tests).

## Parameters (Defaults)

- **Scope**: Auto-detect unless the user specifies one:
  1. If `git status --porcelain` is non-empty → uncommitted changes (`--uncommitted` for Codex; `git diff` + untracked files for Claude).
  2. If user specifies a branch → `--base <BRANCH>` (Codex) / `git diff <BRANCH>...HEAD` (Claude).
  3. If user specifies a commit → `--commit <SHA>` (Codex) / `git show <SHA>` (Claude).
  4. If working tree is clean and no target was given → check if `HEAD` is ahead
     of `main` or `master` and review against `<default-branch>`. If there is no
     diff at all, report and stop immediately.
- **Codex loop safety cap (Phase 2)**: `MAX_CODEX_ROUNDS = 8` (user can
  override explicitly). Normal exit is Codex returning `APPROVED_NO_ISSUES`.

## Guardrails

1. **Batch edits per round**: Apply all accepted fixes from a review pass
   together in one cohesive batch before running verification or the next
   review.
2. **Local verification before every next review**: After any batch of edits,
   run fast local checks (compile/build, simulation, unit tests, typecheck, or
   linter) and ensure they pass before calling the next reviewer.
3. **No ping-pong after Phase 3**: Phase 3 is a single final Claude check +
   fix + local verification pass (do not bounce back into Codex after Phase 3
   unless the user explicitly asks).
4. **Deadlock & CLI fail-fast**: Stop early and report if:
   - `claude` or `codex` fails due to auth, quota/rate limit, or network error
     (never retry in a tight loop), OR
   - Phase 2 hits `MAX_CODEX_ROUNDS`, zero-diff deadlock with repeated
     rejection, or literal A → B → A oscillation.

## Workflow

### Step 0: Pre-flight

1. Confirm you are inside a git repository (`git rev-parse --is-inside-work-tree`)
   and determine `<SCOPE_FLAGS>` (for Codex) and `<SCOPE_DESC>` (for Claude).
2. Confirm there is a non-empty diff to review.

---

### Phase 1: Claude Receives Command First → Review Plan `.md` → Fix → Verify

1. Pass the user's review instruction/focus directly to `claude -p` FIRST in
   read-only plan mode so Claude produces `.ai-workflow/REVIEW_PLAN.md` (with
   both the fix plan for Antigravity AND the focused review prompt for Codex in
   Phase 2):
   ```powershell
   claude -p --permission-mode plan --no-session-persistence --disallowedTools "Edit,Write,NotebookEdit" "You are the lead reviewer receiving the user's review request first. User request/focus: <RAW_USER_PROMPT>. Perform a thorough, read-only code review of <SCOPE_DESC> in this repository (inspect git status/diff and surrounding code; do NOT edit any files). Output an EXTREMELY DETAILED, zero-ambiguity Markdown plan (.ai-workflow/REVIEW_PLAN.md) so Gemini cannot drift when fixing: (1) Exact Review Scope, Invariants & DO-NOTs, (2) Findings tagged [P0]/[P1]/[P2] with exact file path, line range, root cause, and step-by-step fix instructions, (3) Exact local verification commands to confirm fixes, and (4) a focused Codex Review Prompt for Phase 2. If and ONLY if there are zero P0, P1, or P2 issues, state clearly: APPROVED_NO_ISSUES (still include the focused Phase 2 Codex prompt)."
   ```
   - Save Claude's output to `.ai-workflow/REVIEW_PLAN.md` (add `.ai-workflow/`
     to `.git/info/exclude` so it does not pollute `git diff`).
2. If Claude outputs `APPROVED_NO_ISSUES` → proceed directly to **Phase 2**
   using Claude's focused Codex Review Prompt from `.ai-workflow/REVIEW_PLAN.md`.
3. Otherwise:
   - Inspect the actual code for each finding in `.ai-workflow/REVIEW_PLAN.md`,
     apply all valid `[P0]`/`[P1]`/`[P2]` fixes in one batch per Claude's plan,
     and note any demonstrably false positives.
   - Run local verification (build, simulation, tests, typecheck, lint) and
     confirm everything passes before entering Phase 2.

---

### Phase 2: Codex Strict Loop (Until Full Approval)

Initialize `round = 1`, `codex_rejected = []`.

1. **Run `codex review` at `medium` effort**:
   - **Round 1**:
     ```powershell
     codex review -c 'model_reasoning_effort="medium"' <SCOPE_FLAGS> "Perform a thorough, strict code review of all changes. Check for bugs, logic errors, edge cases, timing/concurrency/security issues, design flaws, AND minor/nit issues (dead code, warnings, unclear naming, small cleanup). Tag every finding as [P0], [P1], or [P2] with file path, line, and concise fix guidance. If and ONLY if the code is completely solid with zero remaining P0, P1, or P2 issues, output clearly: APPROVED_NO_ISSUES."
     ```
   - **Round 2+**:
     ```powershell
     codex review -c 'model_reasoning_effort="medium"' <SCOPE_FLAGS> "Follow-up strict review (Round N). Fixes just applied: <1-line summary>. Verified non-issues kept as-is: <none or 1-line rationale>. Verify all fixes, check for regressions, and flag ANY remaining [P0], [P1], or [P2] issues. If the changes are now completely clean with zero remaining issues, output clearly: APPROVED_NO_ISSUES."
     ```
2. **Check approval**: If Codex outputs `APPROVED_NO_ISSUES` with zero
   remaining P0/P1/P2 findings → exit Phase 2 and proceed to **Phase 3**.
3. **Analyze & Batch Fix**:
   - Inspect real code for every finding; apply cleanest root-cause fixes for
     all valid `[P0]`/`[P1]`/`[P2]` issues in one batch; record any provable
     false positives in `codex_rejected`.
   - Run local verification (build/sim/tests/lint) and confirm it passes.
4. **Loop**: If no deadlock circuit-breaker triggered (`round < MAX_CODEX_ROUNDS`,
   non-zero diff, no A → B → A oscillation), increment `round` and repeat
   Step 1 of Phase 2 without asking the user.

---

### Phase 3: Final Claude Review (Read-Only) → Final Fix → Verify

1. Call `claude` one final time to verify the converged diff after Codex
   approval:
   ```powershell
   claude -p --permission-mode plan --no-session-persistence --disallowedTools "Edit,Write,NotebookEdit" "Final read-only review of <SCOPE_DESC> after completing an initial Claude pass and a full Codex review-fix loop. Summary of changes made so far: <1-2 line summary>. Verify there are no regressions, spec drift, missed edge cases, or remaining [P0]/[P1]/[P2] issues. Do NOT edit files. If everything is completely clean, output clearly: APPROVED_NO_ISSUES."
   ```
2. If Claude outputs `APPROVED_NO_ISSUES` → proceed to **Final Report**.
3. Otherwise:
   - Inspect the actual code for each finding, apply the cleanest root-cause
     fixes for all valid remaining issues in one batch.
   - Run final local verification (build, simulation, tests, typecheck, lint)
     and confirm everything passes.

---

## Final Report Format

Deliver one concise summary only after all 3 phases finish:

1. **Overall Status**: e.g. `Completed all 3 phases — Phase 1 (Claude) -> Phase 2 (Codex APPROVED_NO_ISSUES in 2 rounds) -> Phase 3 (Claude final check clean / fixed N items)`.
2. **Phase 1 (Claude Initial Review)**: Issues found and fixes applied.
3. **Phase 2 (Codex Strict Loop)**: Round-by-round fixes and approval status.
4. **Phase 3 (Claude Final Review)**: Final findings and fixes (or clean sign-off).
5. **Rejected False Positives** (if any): Brief justification.
6. **Final Verification**: Local build/test/sim commands run and their passing results.
