---
name: claude-anti
description: >-
  Run a fully autonomous, hands-off dual-model project & coding pipeline on
  Antigravity mixing Claude CLI (`claude -p`) as Chief Brain and Gemini
  (Antigravity) as Reviewer, Debater, and Strict Worker. Claude receives the
  user's raw command FIRST to create the structured prompt & plan Markdown
  (`.ai-workflow/PLAN_PROMPT.md`), then drafts the design, Gemini reviews and
  analyzes it, Claude refines and locks the spec, Gemini implements strictly
  and writes a compact Markdown report, then enters a continuous Claude Review
  -> Gemini Rebuttal -> Claude Final Decision -> Gemini Fix loop until Claude
  approves with zero remaining issues. Use when the user asks for
  `claude-anti`, Claude+Gemini debate/review loop, or autonomous building
  without Codex.
---

# Claude ↔ Antigravity (`claude-anti`) Autonomous Debate & Build Pipeline

Orchestrate an end-to-end, hands-off project build and iterative refinement loop
between **Claude CLI (`claude -p`)** and **Gemini (Antigravity — YOU)** until
every requirement is verified complete — with **no Codex dependency** and strict
token-saving Markdown handoffs.

## Strict Role Boundaries (Non-Negotiable)

1. **Claude (`claude -p`) — SOLE CHIEF BRAIN & FINAL DECISION MAKER**
   - Owns architectural design, final specification, milestone breakdown,
     code/deliverable review, and final verdicts after debate.
   - **Strictly read-only**: Always invoke with:
     `-p --permission-mode plan --no-session-persistence --disallowedTools "Edit,Write,NotebookEdit"`.
     Claude NEVER edits files directly.
   - **Token-saving diet**: NEVER ask Claude to scan or explore the whole
     repository. Always feed Claude compact, high-density Markdown digests under
     `.ai-workflow/` (written by Gemini). Claude may only inspect specific
     source lines explicitly cited when strictly necessary.

2. **Gemini (Antigravity — YOU) — CRITIC, DEBATER, STRICT WORKER & ORCHESTRATOR**
   - Refines the user's request and produces compact Markdown summaries of the
     codebase and implementation changes so Claude spends minimal tokens.
   - **Active technical critic & debater**:
     - During design: critically reviews Claude's draft against real repo
       constraints, toolchains, and edge cases before Claude locks the spec.
     - During implementation review: critically evaluates Claude's findings and
       writes an evidence-based **rebuttal/analysis** (agreeing with valid
       issues and countering false positives or suboptimal suggestions with
       concrete code/test evidence) before Claude locks the final fix plan.
   - **Strict execution after Claude locks a decision**:
     - Once Claude issues a locked `DESIGN_SPEC.md` or `CLAUDE_DECISION_*.md`,
       implement **exactly** what Claude decided — never silently deviate or
       keep re-arguing a settled decision unless a concrete build/test failure
       proves it unworkable.
   - **Hands-off orchestrator**: Drive all phases and loops continuously
     **without pausing to ask the user** until `PROJECT_COMPLETE`.

## Workflow State Directory (`.ai-workflow/`)

Store all handoff Markdown files in `.ai-workflow/` inside the project root:
- If inside a git repo, add `.ai-workflow/` to `.git/info/exclude` (local-only
  ignore, does not dirty `.gitignore`).
- Update `.ai-workflow/STATE.md` after every phase/milestone/round (current
  phase, milestone, round, completed items, latest verification status, next
  step) so long or overnight runs can resume cleanly if interrupted.

---

## End-to-End Autonomous Workflow

### Phase 0: Claude Receives Command First → Plan/Prompt `.md` → Compact Codebase Digest

1. **Claude receives the user's raw command FIRST (Mandatory)**:
   - Pass the user's exact request directly to `claude -p` (do NOT let Gemini
     rewrite or pre-plan before Claude sees it) so Claude outputs an
     **ultra-detailed, zero-ambiguity** `.ai-workflow/PLAN_PROMPT.md`:
     ```powershell
     claude -p --permission-mode plan --no-session-persistence --disallowedTools "Edit,Write,NotebookEdit" "You are the Chief Architect receiving the user's raw request first. Do NOT scan the repo yet and do NOT edit files. Raw user request: <RAW_USER_PROMPT>. Output an EXTREMELY DETAILED, zero-ambiguity Markdown plan and prompt (.ai-workflow/PLAN_PROMPT.md) so Gemini CANNOT drift from the user's intent. Include: (1) Exact Functional & Non-Functional Requirements + Explicit Non-Goals / DO-NOTs, (2) Detailed Architecture & Invariants (exact interfaces, data/control flow, ports/schemas/timing as applicable), (3) Explicit Edge-Case & Error-Handling Rules (zero room for guessing), (4) Objective Verification & Acceptance Criteria, and (5) a focused Inspection Prompt/Checklist telling Gemini specifically what to read and summarize from the workspace."
     ```
   - Save Claude's output to `.ai-workflow/PLAN_PROMPT.md`.
2. **Gemini summarizes workspace per Claude's Inspection Prompt (Save Claude tokens)**:
   - If the workspace already has code/docs, Gemini inspects ONLY what Claude
     requested in `.ai-workflow/PLAN_PROMPT.md` and writes a concise,
     high-density `.ai-workflow/PROJECT_SUMMARY.md` (under 250 lines):
     directory tree, key modules/interfaces, build/test/sim commands,
     dependencies, and gaps vs `PLAN_PROMPT.md`.
   - If the workspace is brand new / empty, write a short 5–10 line
     `.ai-workflow/PROJECT_SUMMARY.md` noting the empty repo and available local
     toolchains.

---

### Phase 1: Design → Gemini Review & Analysis → Claude Finalize Spec

1. **Claude Drafts Initial Architecture & Plan**:
   ```powershell
   claude -p --permission-mode plan --no-session-persistence --disallowedTools "Edit,Write,NotebookEdit" "You are the Chief Architect. Read ONLY .ai-workflow/PLAN_PROMPT.md and .ai-workflow/PROJECT_SUMMARY.md. Do NOT scan the whole repo. Produce a complete Markdown design draft covering: architecture, exact module/file breakdown, interfaces/APIs/contracts, edge cases, verification commands, and an ordered list of small, independently testable milestones (M1..Mk) with explicit worker instructions for Gemini. Output the full Markdown document."
   ```
   - Save Claude's output to `.ai-workflow/DESIGN_DRAFT.md`.

2. **Gemini Reviews & Analyzes the Draft**:
   - Critically inspect `.ai-workflow/DESIGN_DRAFT.md` against
     `.ai-workflow/PLAN_PROMPT.md`, real workspace files, and local toolchains.
   - Check for architectural gaps, missing edge cases, interface ambiguities,
     toolchain incompatibilities, performance/correctness risks, or overly large
     milestones.
   - Write a structured, concise technical analysis (under 150 lines) to
     `.ai-workflow/GEMINI_DESIGN_REVIEW.md` tagging each point
     `[P0]` / `[P1]` / `[P2]` with concrete reasoning and proposed adjustments.

3. **Claude Analyzes Gemini's Review & Locks Final Spec**:
   ```powershell
   claude -p --permission-mode plan --no-session-persistence --disallowedTools "Edit,Write,NotebookEdit" "You are the Chief Architect. Read ONLY .ai-workflow/PLAN_PROMPT.md, .ai-workflow/DESIGN_DRAFT.md, and .ai-workflow/GEMINI_DESIGN_REVIEW.md. Critically evaluate each point in Gemini's review: accept valid points, reject invalid ones with brief rationale, and produce the FINAL locked Markdown specification (architecture, exact modules/interfaces, edge cases, verification commands, and ordered milestones M1..Mk with unambiguous instructions for Gemini). Output the full final Markdown document."
   ```
   - Save Claude's locked output to `.ai-workflow/DESIGN_SPEC.md`.
   - Update `.ai-workflow/STATE.md` with the locked milestone list `M1..Mk`.

---

### Phase 2: Implementation & Continuous Review–Rebuttal–Decision Loop

Repeat for each milestone `Mi` in `M1..Mk` (for small single-milestone tasks,
`M1` is the entire task):

#### Step 2.1: Gemini Implements Milestone `Mi` & Writes Compact `.md` Report
1. Implement **strictly** what Claude specified for `Mi` in
   `.ai-workflow/DESIGN_SPEC.md`.
2. Run local verification (compile/build, simulation, unit tests, typecheck,
   lint). Fix purely mechanical syntax/typo errors locally until checks run
   cleanly.
3. Write a concise, high-density Markdown report to
   `.ai-workflow/IMPL_REPORT_Mi_R1.md` (target < 200 lines) containing:
   - Summary of changes per file (paths + line ranges + key logic/interface
     snippets).
   - How each requirement/spec item for `Mi` was satisfied.
   - Exact local verification commands run and their pass/fail outputs.
   - Any edge cases, trade-offs, or uncertainties noticed during implementation.

#### Step 2.2: Continuous Loop (Claude Review → Gemini Rebuttal → Claude Locks → Gemini Fixes)

Set round counter `k = 1`, safety cap `MAX_ROUNDS_PER_MILESTONE = 6` (deadlock
circuit-breaker only; normal exit is Claude approval).

Loop continuously without pausing to ask the user:

1. **Claude Reviews the `.md` Report**:
   ```powershell
   claude -p --permission-mode plan --no-session-persistence --disallowedTools "Edit,Write,NotebookEdit" "You are the Chief Architect reviewing Milestone Mi (Round k). Read ONLY .ai-workflow/DESIGN_SPEC.md (Milestone Mi section) and .ai-workflow/IMPL_REPORT_Mi_Rk.md (only open specific cited source lines if strictly necessary; do NOT scan the whole repo). Check strictly for bugs, logic/timing/edge-case/security flaws, spec deviations, missing tests, and clarity/nit issues. Tag every finding [P0]/[P1]/[P2] with file/line and clear reasoning. If Milestone Mi is completely solid with zero remaining valid issues, output clearly: MILESTONE_APPROVED."
   ```
   - Save output to `.ai-workflow/CLAUDE_REVIEW_Mi_Rk.md`.
   - If output contains `MILESTONE_APPROVED` (and no unresolved `[P0]`/`[P1]`/`[P2]`
     action items) → mark `Mi` complete in `.ai-workflow/STATE.md` and
     immediately advance to `M(i+1)`.

2. **Gemini Rebuts & Counter-Analyzes (`GEMINI_REBUTTAL_Mi_Rk.md`)**:
   - Inspect the real code and test outputs around every finding in
     `.ai-workflow/CLAUDE_REVIEW_Mi_Rk.md`.
   - Write a concise, evidence-based response to
     `.ai-workflow/GEMINI_REBUTTAL_Mi_Rk.md` (under 150 lines) addressing every
     numbered item:
     - **AGREE**: Confirm the issue and state the exact planned fix.
     - **REBUT / ALTERNATIVE**: If Claude misread code, overlooked a constraint,
       or a cleaner/safer fix exists, present hard evidence (exact code lines,
       spec reference, or verification output) and propose the better option.
   - Be objective and concise — never agree blindly and never argue stubbornly
     without technical evidence.

3. **Claude Weighs Rebuttal & Locks Final Verdict (`CLAUDE_DECISION_Mi_Rk.md`)**:
   ```powershell
   claude -p --permission-mode plan --no-session-persistence --disallowedTools "Edit,Write,NotebookEdit" "You are the Chief Architect making the FINAL ruling for Milestone Mi (Round k). Read ONLY .ai-workflow/CLAUDE_REVIEW_Mi_Rk.md and .ai-workflow/GEMINI_REBUTTAL_Mi_Rk.md (open cited lines only if needed). Evaluate Gemini's agreements and rebuttals objectively. If all concerns are resolved and no edits are needed, output: MILESTONE_APPROVED. Otherwise, output a concise, unambiguous FINAL FIX_PLAN listing exactly which items Gemini MUST fix (and how), and which items are dropped."
   ```
   - Save output to `.ai-workflow/CLAUDE_DECISION_Mi_Rk.md`.
   - If output contains `MILESTONE_APPROVED` → mark `Mi` complete in
     `.ai-workflow/STATE.md` and immediately advance to `M(i+1)`.

4. **Gemini Executes Claude's Locked Decision Strictly & Prepares Next `.md` Report**:
   - Apply **every** edit mandated in `.ai-workflow/CLAUDE_DECISION_Mi_Rk.md`
     together in one cohesive batch.
   - Re-run all local verification checks (build, simulation, unit tests, lint)
     and confirm they pass.
   - Increment `k = k + 1`.
   - Write the updated compact delta report `.ai-workflow/IMPL_REPORT_Mi_Rk.md`
     (what changed per Claude's decision, key updated snippets/diffs, fresh
     verification output) and loop back to **Step 2.2.1**.

5. **Deadlock Circuit-Breaker**:
   - Stop the milestone loop and report to the user ONLY if:
     - `k > MAX_ROUNDS_PER_MILESTONE` without `MILESTONE_APPROVED`, OR
     - Literal A → B → A oscillation repeats across consecutive rounds, OR
     - Local build/tests cannot pass under Claude's locked fix even after
       reporting the concrete failure back to Claude once.

---

### Phase 3: Final Full-Project Verification & Claude Sign-Off

1. **Full Local Verification & Digest (Gemini)**:
   - Run the complete build, full test suite / simulation, and every acceptance
     check in `.ai-workflow/PLAN_PROMPT.md`.
   - Write a compact `.ai-workflow/FINAL_REPORT.md` (under 200 lines)
     summarizing all completed deliverables, requirement-by-requirement
     checklist, and full verification outputs.
2. **Claude Final Sign-Off**:
   ```powershell
   claude -p --permission-mode plan --no-session-persistence --disallowedTools "Edit,Write,NotebookEdit" "You are the Chief Architect doing the final project sign-off. Read ONLY .ai-workflow/PLAN_PROMPT.md, .ai-workflow/DESIGN_SPEC.md, and .ai-workflow/FINAL_REPORT.md. Verify every requirement and acceptance criterion is met. If complete and clean, output clearly: PROJECT_COMPLETE. Otherwise list remaining gaps tagged [P0]/[P1]/[P2]."
   ```
   - If `PROJECT_COMPLETE` → finish and deliver the final report to the user.
   - Otherwise → run one **Gemini rebuttal → Claude final decision → Gemini fix
     → full re-verification** cycle and loop back to Step 1 of Phase 3 until
     `PROJECT_COMPLETE`.

---

## Guardrails & Overnight Safety

- **Zero user interruptions**: Run Phase 0 → Phase 1 → Phase 2 → Phase 3
  continuously without asking the user for permission between rounds or
  milestones.
- **No blind edits & no silent disobedience**: Gemini may challenge Claude
  during the designated Review/Rebuttal steps, but once Claude locks a decision,
  Gemini executes it faithfully.
- **Fail-fast & checkpoint on CLI errors**: If `claude` fails due to auth,
  quota/rate limit, or network error, do **NOT** retry in a tight loop.
  Immediately save exact progress and resume state to `.ai-workflow/STATE.md`,
  report the exact error and progress so far, and stop cleanly.
- **Final Report**: Summarize (1) overall completion status, (2) milestones
  completed and rounds per milestone, (3) key design/debate decisions where
  Gemini's review/rebuttal and Claude's rulings shaped the result, (4) final
  build/test/simulation outputs, and (5) any remaining items if stopped early.
