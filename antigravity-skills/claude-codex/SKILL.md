---
name: claude-codex
description: >-
  Run a fully autonomous, hands-off dual-model build & review pipeline where
  Gemini (Antigravity) acts strictly as a zero-touch orchestrator/context relay
  (never editing project code): (1) Claude CLI (`claude -p`, read-only) receives
  conversation context + the verbatim prompt to analyze and write an exact
  execution plan, (2) Codex CLI (`codex exec --full-auto`, `medium`) implements
  and verifies the plan in `workspace-write` mode, and (3) Claude + Codex run a
  strict dual review-and-fix loop (Claude read-only review + Codex read-only
  review -> Codex applies fixes & re-verifies) until both approve with zero
  remaining issues. Use when the user asks for `claude-codex`, "gọi claude
  codex", or wants Claude to analyze/plan, Codex to implement, and Claude +
  Codex to review together without Gemini editing code.
---

# Claude Plans → Codex Builds → Claude + Codex Review (`claude-codex`)

Orchestrate an end-to-end, hands-off pipeline combining **Claude CLI** (Chief
Analyst & Lead Reviewer) and **Codex CLI** (Primary Implementer & Second
Reviewer). **Gemini (Antigravity — YOU)** acts strictly as a **zero-touch
orchestrator and context relay** — Gemini NEVER edits project source files.

## Strict Role Boundaries (Non-Negotiable)

1. **Gemini (Antigravity — YOU) — ZERO-TOUCH ORCHESTRATOR & CONTEXT RELAY**
   - Packages concise factual context from the current conversation alongside
     the user's verbatim raw prompt.
   - Manages `.ai-workflow/*.md` handoff files and runs `claude` / `codex` CLI
     commands continuously without pausing to ask the user.
   - **NEVER edits, creates, or deletes project source files** and NEVER falls
     back to writing code itself if Claude or Codex fails.

2. **Claude (`claude -p`, read-only) — CHIEF ANALYST, PLANNER & LEAD REVIEWER**
   - Always invoked read-only:
     `-p --permission-mode plan --no-session-persistence --disallowedTools "Edit,Write,NotebookEdit"`.
   - Analyzes the user's request + context, designs the exact implementation
     plan (`.ai-workflow/CLAUDE_PLAN.md`), and performs lead code reviews in
     Phase 3.

3. **Codex (`codex`, `medium` effort) — PRIMARY IMPLEMENTER & SECOND REVIEWER**
   - **Scout (optional token-saver)** & **Review**:
     - `codex exec -s read-only -c 'model_reasoning_effort="medium"'`
     - `codex review -c 'model_reasoning_effort="medium"'`
   - **Implementation & Fixes (`workspace-write` via `--full-auto`)**:
     - `codex exec --full-auto -c 'model_reasoning_effort="medium"'`
   - Owns all code edits, build/simulation/unit test runs, and fix batches.

## Workflow State Directory (`.ai-workflow/`)

- Store handoff Markdown files in `.ai-workflow/` inside the project root.
- If inside a git repo, add `.ai-workflow/` to `.git/info/exclude` (local-only
  ignore) so `git diff` and `codex review --uncommitted` only inspect real
  project code.
- Maintain `.ai-workflow/STATE.md` across phases so long runs can resume cleanly.

---

## End-to-End Autonomous Workflow

### Phase 0: Context Relay & Optional Repo Digest

1. Write `.ai-workflow/CONTEXT_AND_PROMPT.md` containing:
   - `## Conversation Context (from Antigravity)`: concise factual summary of
     relevant prior chat context, files, errors, or decisions (or `None (fresh task).`).
   - `## User Request (Verbatim)`: the user's exact raw prompt untouched.
2. **Token-saving repo digest (for non-empty repos)**:
   ```powershell
   codex exec -s read-only -c 'model_reasoning_effort="medium"' -o .ai-workflow/PROJECT_SUMMARY.md "Read-only inspection of this workspace. Write a concise Markdown technical summary (under 250 lines) covering directory tree, key modules/interfaces, build/test commands, and gaps relative to .ai-workflow/CONTEXT_AND_PROMPT.md. Do NOT edit files."
   ```

---

### Phase 1: Claude Analyzes & Writes Execution Plan (Read-Only)

```powershell
claude -p --permission-mode plan --no-session-persistence --disallowedTools "Edit,Write,NotebookEdit" "You are the Chief Analyst and Architect. Read .ai-workflow/CONTEXT_AND_PROMPT.md and .ai-workflow/PROJECT_SUMMARY.md (if present; open only specific files needed, do NOT scan the entire repo). Produce an ultra-detailed, zero-ambiguity Markdown execution plan for Codex covering: (1) Problem analysis & exact requirements, (2) Architecture, exact files to create/modify, interfaces/contracts, and edge cases, (3) Explicit DO-NOTs to prevent drift, (4) Step-by-step implementation order, and (5) Exact local verification commands (build, simulation, tests, lint). Output the full Markdown plan."
```
- Save Claude's output to `.ai-workflow/CLAUDE_PLAN.md`.

---

### Phase 2: Codex Implements & Verifies (`--full-auto`)

```powershell
codex exec --full-auto -c 'model_reasoning_effort="medium"' -o .ai-workflow/CODEX_IMPL_REPORT.md "Implement the task strictly according to .ai-workflow/CLAUDE_PLAN.md and .ai-workflow/CONTEXT_AND_PROMPT.md. Respect every interface and DO-NOT constraint. After making all edits, run every verification command specified in CLAUDE_PLAN.md (build, simulation, unit tests, lint) and fix any compile/test failures until everything passes cleanly. End with a concise Markdown report listing changed files, key logic summary, and exact verification outputs."
```

---

### Phase 3: Claude + Codex Strict Dual Review & Fix Loop

Set `round = 1`, safety cap `MAX_REVIEW_ROUNDS = 6`. Loop continuously without
pausing to ask the user:

1. **Claude Lead Review (Read-Only)**:
   ```powershell
   claude -p --permission-mode plan --no-session-persistence --disallowedTools "Edit,Write,NotebookEdit" "You are the Lead Reviewer (Round k). Read .ai-workflow/CLAUDE_PLAN.md, .ai-workflow/CODEX_IMPL_REPORT.md, and inspect the current git diff (plus specific cited lines if needed). Do NOT edit files. Check strictly for bugs, logic/edge-case/timing/security flaws, spec deviations, missing tests, and valid [P2] nit/clarity issues. Tag findings [P0]/[P1]/[P2] with exact file/line and concrete fix instructions. If and ONLY if completely clean with zero remaining issues, output clearly: APPROVED_NO_ISSUES."
   ```
   - Save output to `.ai-workflow/CLAUDE_REVIEW_Rk.md`.

2. **Codex Independent Review (Read-Only, `medium`)**:
   ```powershell
   codex review -c 'model_reasoning_effort="medium"' --uncommitted "Dual Review Pass (Round k). Strictly review all uncommitted changes against .ai-workflow/CLAUDE_PLAN.md and .ai-workflow/CONTEXT_AND_PROMPT.md. Flag any bugs, edge cases, regressions, or valid [P2] minor/nit issues tagged [P0]/[P1]/[P2] with file and line. If completely clean with zero remaining issues, output clearly: APPROVED_NO_ISSUES."
   ```
   - Save output to `.ai-workflow/CODEX_REVIEW_Rk.md`.

3. **Convergence Check**:
   - If **BOTH** `.ai-workflow/CLAUDE_REVIEW_Rk.md` and
     `.ai-workflow/CODEX_REVIEW_Rk.md` report `APPROVED_NO_ISSUES` with zero
     unresolved findings → mark `PROJECT_COMPLETE` in `.ai-workflow/STATE.md`
     and deliver the final report!

4. **Codex Fixes All Valid Findings & Re-Verifies (`--full-auto`)**:
   ```powershell
   codex exec --full-auto -c 'model_reasoning_effort="medium"' -o .ai-workflow/CODEX_IMPL_REPORT.md "Review .ai-workflow/CLAUDE_REVIEW_Rk.md and .ai-workflow/CODEX_REVIEW_Rk.md. Apply cleanest root-cause fixes for ALL valid [P0]/[P1]/[P2] findings in one cohesive batch (only skip a finding if demonstrably false, and briefly explain why). Re-run all local build/simulation/unit test/lint checks and confirm they pass. Output a concise Markdown delta report."
   ```
   - Increment `round = round + 1` and loop back to Step 1 of Phase 3 (stop and
     report if `round > MAX_REVIEW_ROUNDS`, zero-diff deadlock, or A → B → A
     oscillation).

---

## Guardrails & Fail-Fast Rules

- **Zero user interruptions**: Run Phase 0 → Phase 1 → Phase 2 → Phase 3
  continuously until both Claude and Codex approve.
- **Fail-fast on CLI errors**: If `claude` or `codex` fails due to auth,
  quota/rate limit, or network error, do **NOT** retry in a tight loop and do
  **NOT** have Gemini edit project files. Save resume state to
  `.ai-workflow/STATE.md`, report the exact error and progress, and stop.
- **Final Report**: Summarize (1) Claude's plan highlights, (2) files changed by
  Codex, (3) Phase 3 dual-review rounds and fixes, and (4) final passing
  verification outputs.
