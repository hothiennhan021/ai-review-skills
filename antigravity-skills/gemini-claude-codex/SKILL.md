---
name: gemini-claude-codex
description: >-
  Run a fully autonomous, overnight-capable tri-model project pipeline mixing
  Gemini (Antigravity), Claude CLI (`claude -p`), and Codex CLI (`codex`).
  Claude receives the user's raw command FIRST to generate the structured
  prompt/plan Markdown (`.ai-workflow/PLAN_PROMPT.md`) and acts as sole Chief
  Architect making all design and fix decisions without editing files; Codex
  operates strictly read-only to summarize the codebase per Claude's scout
  prompt (saving Claude tokens) and review design/code (2 rounds per
  milestone); Gemini executes strictly under Claude's orders. Loops hands-off
  without asking the user until all project requirements are complete. Use when
  the user asks for `gemini-claude-codex`, tri-model project execution, or
  autonomous overnight project building with Gemini + Claude + Codex.
---

# Tri-Model Autonomous Project Pipeline (Gemini + Claude + Codex)

Orchestrate an end-to-end, hands-off project build across **three strictly
separated roles** until every requirement is verified complete — suitable for
long unattended / overnight runs (best combined with `/goal`).

## Strict Role Boundaries (Non-Negotiable)

Default model stack (all at **`medium`** reasoning effort):
- **Gemini**: Gemini 4 Neon (`medium`)
- **Claude**: Opus 5.5 (`medium`)
- **Codex / GPT**: `gpt-6.2-sol` (`-c 'model="gpt-6.2-sol"' -c 'model_reasoning_effort="medium"'`)

1. **Claude (`claude -p`) — SOLE CHIEF BRAIN (Architect & Decision Maker)**
   - Owns **every** architectural decision, design specification, milestone
     plan, work order, and analysis/resolution of review findings.
   - **Strictly read-only**: Always invoke with
     `-p --permission-mode plan --no-session-persistence --disallowedTools "Edit,Write,NotebookEdit"`.
     Claude NEVER edits files directly.
   - **Strict token-saving diet**: NEVER ask Claude to scan or explore the whole
     repository. Always pre-summarize project state, diffs, reviews, and test
     logs into compact Markdown files under `.ai-workflow/` (via Codex
     `read-only` or Gemini) so Claude only reads concise `.md` digests (and at
     most specific cited lines).

2. **Codex / GPT (`gpt-6.2-sol`) — READ-ONLY SCOUT & REVIEWER (Stage 1) / FALLBACK WORKER (Stage 2)**
   - **Stage 1 (Normal mode — Gemini active)**: **NEVER modifies project files.**
     Only ever run:
     - `codex exec -s read-only -c 'model="gpt-6.2-sol"' -c 'model_reasoning_effort="medium"' -o <out.md> "<prompt>"`
       to read the codebase and generate compact `.md` summaries for Claude, or
       to review design specs.
     - `codex review -c 'model="gpt-6.2-sol"' -c 'model_reasoning_effort="medium"' <SCOPE_FLAGS> "<prompt>"`
       to review code changes.
   - **Stage 2 (Overnight Fallback ONLY — after Gemini hits its ~70% budget cap or quota error)**:
     `gpt-6.2-sol` may take over as **Strict Worker** (`codex exec -s workspace-write -c 'model="gpt-6.2-sol"' -c 'model_reasoning_effort="medium"'`)
     strictly following Claude's `.ai-workflow/DESIGN_SPEC.md`, `STATE.md`, and
     `FIX_PLAN_*.md`. In Stage 2, `gpt-6.2-sol` NEVER reviews its own code —
     **Claude** reviews compact diffs + `VERIFY_LOG.md` instead.

3. **Gemini 4 Neon (Antigravity — YOU) — PROMPT REFINER, ORCHESTRATOR & STRICT WORKER**
   - Refines the user's raw prompt into a clean `.ai-workflow/PLAN_PROMPT.md`.
   - Orchestrates all phases and calls to Claude/Codex continuously **without
     asking the user**.
   - **STRICT WORKER RULE (No Overstepping)**:
     - Implement **ONLY** what Claude explicitly specifies in `DESIGN_SPEC.md`,
       `WORK_ORDERS.md`, and `FIX_PLAN_*.md`.
     - **NEVER** change architecture, interfaces, protocols, data formats, or
       design trade-offs on your own.
     - **NEVER** independently decide how to resolve Codex design/logic review
       findings — always send Codex's review to **Claude** to analyze and issue
       a concrete `FIX_PLAN`, then execute Claude's `FIX_PLAN` faithfully.
     - If any requirement or spec detail is ambiguous during implementation,
       write a concise question to `.ai-workflow/BLOCKER.md` and ask **Claude**
       to decide — do not guess.

## Workflow State Directory (`.ai-workflow/`)

Store all handoff Markdown files in `.ai-workflow/` inside the project root:
- If inside a git repo, add `.ai-workflow/` to `.git/info/exclude` (local-only
  ignore, does not dirty `.gitignore`) so `codex review --uncommitted` reviews
  only real project code.
- Maintain `.ai-workflow/STATE.md` after every phase/milestone (current
  milestone, completed milestones, latest verification status, next step) so
  long overnight runs never lose track and can resume cleanly if quota runs out.

---

## End-to-End Autonomous Workflow

### Phase 0: Claude Receives Command First → Plan/Prompt `.md` → Low-Cost Codebase Digest

1. **Claude receives the user's raw command FIRST (Mandatory)**:
   - Pass the user's exact request directly to `claude -p` (do NOT let Gemini
     rewrite or filter the user's prompt first) so Claude immediately produces
     an **ultra-detailed, zero-ambiguity** `.ai-workflow/PLAN_PROMPT.md`:
     ```powershell
     claude -p --permission-mode plan --no-session-persistence --disallowedTools "Edit,Write,NotebookEdit" "You are the Chief Architect receiving the user's raw project request first. Do NOT scan the repo yet and do NOT edit files. Raw user request: <RAW_USER_PROMPT>. Output an EXTREMELY DETAILED, zero-ambiguity Markdown plan and worker prompt (.ai-workflow/PLAN_PROMPT.md) so the worker (Gemini) CANNOT drift from the user's intent. Include: (1) Exact Functional & Non-Functional Requirements + Explicit Non-Goals / DO-NOTs, (2) Detailed Architecture & Invariants (exact data/control flow, interfaces/ports/bit-widths/timing/APIs/schemas as applicable), (3) Exact Edge-Case & Error-Handling Rules (leave ZERO room for guessing), (4) Objective Verification & Acceptance Criteria, and (5) a laser-focused Scout Prompt telling Codex (read-only) specifically what to inspect in the workspace to produce a compact summary for you."
     ```
   - Save Claude's output to `.ai-workflow/PLAN_PROMPT.md` (this is the
     authoritative requirements & anti-drift baseline for the entire run).
2. **Generate compact project summary via Codex Read-Only per Claude's Scout Prompt (Save Claude tokens)**:
   - If the workspace already has files/code/docs, run Codex read-only using
     the scout instructions Claude wrote in `.ai-workflow/PLAN_PROMPT.md`:
     ```powershell
     codex exec -s read-only -c 'model="gpt-6.2-sol"' -c 'model_reasoning_effort="medium"' -o .ai-workflow/PROJECT_SUMMARY.md "Read-only inspection of this workspace following the Scout Prompt inside .ai-workflow/PLAN_PROMPT.md. Write a concise, high-density Markdown technical summary (under 250 lines) for the Chief Architect: directory tree, existing modules/interfaces/specs, build/test/simulation commands, dependencies, and current gaps relative to .ai-workflow/PLAN_PROMPT.md. Do NOT edit any files."
     ```
   - If the workspace is brand new / empty, Gemini writes a 5-line
     `.ai-workflow/PROJECT_SUMMARY.md` noting an empty repo and available local
     toolchains.

---

### Phase 1: Design & Idea Convergence (Claude Designs ↔ Codex Reviews)

Loop until Codex approves the design (safety cap: 4 design rounds):

1. **Claude designs (token-efficient, ultra-detailed anti-drift spec)**:
   ```powershell
   claude -p --permission-mode plan --no-session-persistence --disallowedTools "Edit,Write,NotebookEdit" "You are the Chief Architect. Read ONLY .ai-workflow/PLAN_PROMPT.md and .ai-workflow/PROJECT_SUMMARY.md (plus .ai-workflow/DESIGN_REVIEW.md if it exists). Do NOT scan the whole repo. Produce an EXTREMELY DETAILED, zero-ambiguity Markdown design specification so the worker (Gemini) cannot drift or improvise: exact file/module map, exact interfaces/signatures/ports/bit-widths/clock-reset/latency/FSM/schemas, exact data flow, explicit edge-case behavior, explicit DO-NOTs, exact verification/test commands, and an ordered list of small, independently testable milestones (M1..Mk) with step-by-step worker prompts for Gemini. Output the full Markdown document."
   ```
   - Save Claude's output to `.ai-workflow/DESIGN_SPEC.md`.
2. **Codex reviews the design (read-only)**:
   ```powershell
   codex exec -s read-only -c 'model="gpt-6.2-sol"' -c 'model_reasoning_effort="medium"' -o .ai-workflow/DESIGN_REVIEW.md "Read-only design review of .ai-workflow/DESIGN_SPEC.md against .ai-workflow/PLAN_PROMPT.md and .ai-workflow/PROJECT_SUMMARY.md. Check for architectural flaws, missing edge cases, ambiguous interfaces/specs that could cause worker mistakes, or untestable milestones. Tag issues [P0]/[P1]/[P2]. If the design is solid and unambiguous enough to implement cleanly, output clearly: DESIGN_APPROVED."
   ```
3. **Convergence check**:
   - If `.ai-workflow/DESIGN_REVIEW.md` contains `DESIGN_APPROVED` (or zero
     valid P0/P1 flaws) → lock `.ai-workflow/DESIGN_SPEC.md` and proceed to
     **Phase 2**.
   - Otherwise → loop back to Step 1 so Claude updates `DESIGN_SPEC.md` based
     on `DESIGN_REVIEW.md`.

Update `.ai-workflow/STATE.md` with the locked milestone list `M1..Mk`.

---

### Phase 2: Milestone Execution Loop (Hands-Off Until All Milestones Done)

Repeat for each milestone `Mi` in `M1..Mk`:

#### Step 2.1: Gemini Implements Milestone `Mi` (Strict Worker Mode)
1. Implement **strictly** what Claude specified for `Mi` in
   `.ai-workflow/DESIGN_SPEC.md` (no unauthorized architectural changes).
2. Run local verification (compile, build, simulation, unit tests, lint).
   Fix purely mechanical syntax/typo errors locally until local checks run
   cleanly.
3. Write a concise summary of changes + verification command outputs to
   `.ai-workflow/VERIFY_LOG.md` (keep under ~80 lines to save Claude tokens).

#### Step 2.2: Codex Review Round 1 (Read-Only) → Claude Analyzes → Gemini Fixes
1. **Codex Review Round 1**:
   ```powershell
   codex review -c 'model_reasoning_effort="medium"' --uncommitted "Milestone Mi Review (Round 1). Strictly review all changes against .ai-workflow/DESIGN_SPEC.md and .ai-workflow/PLAN_PROMPT.md. Report real bugs, logic/timing/edge-case/security flaws, spec deviations, and minor/nit issues tagged [P0]/[P1]/[P2] with file path and line. If completely clean, output: APPROVED_NO_ISSUES."
   ```
   - Save Codex's output to `.ai-workflow/CODEX_REVIEW_R1.md`.
   - If `APPROVED_NO_ISSUES` → skip Round 2, mark `Mi` complete in
     `.ai-workflow/STATE.md`, and advance to `M(i+1)`.
2. **Claude Analyzes Round 1 & Writes Exact `FIX_PLAN` (Token-Saving)**:
   ```powershell
   claude -p --permission-mode plan --no-session-persistence --disallowedTools "Edit,Write,NotebookEdit" "You are the Chief Architect reviewing Codex's Round 1 findings for Milestone Mi. Read ONLY .ai-workflow/CODEX_REVIEW_R1.md, .ai-workflow/VERIFY_LOG.md, and .ai-workflow/DESIGN_SPEC.md (only open specific source lines explicitly cited in the review if needed; do NOT scan the repo). Decide which findings are valid vs false positives, and output a concise, unambiguous step-by-step FIX_PLAN telling the worker (Gemini) exactly which files/lines to edit and how, plus any verified false positives to explain to Codex."
   ```
   - Save Claude's output to `.ai-workflow/FIX_PLAN_R1.md`.
3. **Gemini Executes `FIX_PLAN_R1.md` Strictly**:
   - Apply every edit exactly as Claude instructed in `.ai-workflow/FIX_PLAN_R1.md`.
   - Re-run local verification and update `.ai-workflow/VERIFY_LOG.md`.

#### Step 2.3: Codex Review Round 2 (Read-Only) → Claude Analyzes → Gemini Fixes
1. **Codex Review Round 2**:
   ```powershell
   codex review -c 'model_reasoning_effort="medium"' --uncommitted "Milestone Mi Follow-up Review (Round 2). Previous fixes applied per architect plan: <1-line summary>. Architect-verified non-issues: <none or 1-line rationale>. Verify fixes, check for regressions, and report any remaining [P0]/[P1]/[P2] issues. If clean, output: APPROVED_NO_ISSUES."
   ```
   - Save Codex's output to `.ai-workflow/CODEX_REVIEW_R2.md`.
   - If `APPROVED_NO_ISSUES` → mark `Mi` complete in `.ai-workflow/STATE.md`
     and advance to `M(i+1)`.
2. **Claude Analyzes Round 2 & Writes Exact `FIX_PLAN_R2.md`**:
   - Same token-saving `claude -p` call reading ONLY `.ai-workflow/CODEX_REVIEW_R2.md`,
     `.ai-workflow/VERIFY_LOG.md`, and cited lines.
   - Save output to `.ai-workflow/FIX_PLAN_R2.md`.
3. **Gemini Executes `FIX_PLAN_R2.md` Strictly & Verifies Locally**:
   - Apply Claude's exact fixes and re-run local verification.
   - If local tests/build still fail OR critical `[P0]` blockers remain, run
     one extra Codex+Claude fix pass before moving on (never advance with a
     broken build/test suite).
   - Otherwise, update `.ai-workflow/STATE.md` and immediately proceed to
     milestone `M(i+1)` without asking the user.

*(Token-saving refresh: Every 2–3 milestones on large projects, refresh
`.ai-workflow/PROJECT_SUMMARY.md` via `codex exec -s read-only` so Claude
always has an up-to-date compact map without reading raw files.)*

---

### Phase 3: Final Full-Project Verification & Claude Sign-Off

1. **Full local verification (Gemini)**: Run the complete build, full test
   suite / simulation, and any acceptance checks from `REQUIREMENTS.md`. Save
   concise results to `.ai-workflow/FINAL_VERIFY.md`.
2. **Final project digest (Codex Read-Only)**:
   ```powershell
   codex exec -s read-only -c 'model_reasoning_effort="medium"' -o .ai-workflow/FINAL_SUMMARY.md "Read-only final audit of the project against .ai-workflow/PLAN_PROMPT.md and .ai-workflow/DESIGN_SPEC.md. Summarize completed deliverables, any missing requirements, or remaining bugs/risks in under 200 lines. Do NOT edit files."
   ```
3. **Final Claude Sign-Off**:
   - Claude reads ONLY `.ai-workflow/PLAN_PROMPT.md`,
     `.ai-workflow/FINAL_SUMMARY.md`, and `.ai-workflow/FINAL_VERIFY.md`.
   - If Claude outputs `PROJECT_COMPLETE` → finish and deliver the final
     report.
   - If Claude identifies any missing requirement or final fix → Claude outputs
     `.ai-workflow/FINAL_FIX_PLAN.md`, Gemini executes it strictly, re-runs
     full verification, and loops back to Step 1 of Phase 3 until
     `PROJECT_COMPLETE`.

---

## Overnight Budget & Two-Stage Fallback (Preserve ~20% Buffer)

Because neither Antigravity nor Codex exposes exact live `%` remaining quota
via CLI, preserve a ~20% buffer on both sides by running through the bundled
PowerShell runner [overnight-runner.ps1](./scripts/overnight-runner.ps1) with
conservative ~70% budget caps (weighted tokens / max turns):

- **Weighted token estimate**:
  `Score = input_uncached + 0.1 * input_cached + 4 * (output + thinking)`
- **Stage 1 (Gemini 4 Neon `medium`)**: Runs milestones until `PROJECT_COMPLETE`,
  OR Gemini reaches its configured ~70% cap (or hits a quota error) → saves
  `.ai-workflow/STATE.md` and automatically switches to Stage 2.
- **Stage 2 (`gpt-6.2-sol` `medium` fallback)**: Resumes from
  `.ai-workflow/STATE.md` strictly under Claude's spec/fix-plans (with Claude
  reviewing compact diffs + `VERIFY_LOG.md`, never GPT self-reviewing) until
  `PROJECT_COMPLETE`, OR `gpt-6.2-sol` reaches its configured ~70% cap (or hits
  a quota error) → saves final `.ai-workflow/STATE.md` and **STOPS CLEANLY**.

## Overnight & Quota-Safety Rules

- **Never pause to ask the user** during Phases 0–3. Keep driving autonomously
  until `PROJECT_COMPLETE` or a configured budget/quota stop triggers.
- **Graceful checkpoint on budget/quota/rate-limit/CLI failure**: If `claude`,
  `agy`, or `codex` hits its configured budget cap, exhausted credits, rate
  limit, or auth error, do **NOT** retry in an infinite tight loop. Immediately
  save the exact resume state (phase, milestone, completed/pending steps, last
  review/fix file) to `.ai-workflow/STATE.md`, report the exact reason and
  progress so far, and stop (or hand off to Stage 2 if Gemini cap triggered).
- **Final Report**: Summarize (1) overall completion status, (2) milestones
  completed and which stage/model executed them, (3) key architectural & review
  decisions made by Claude/Codex, (4) final build/test/simulation results, and
  (5) any remaining items if stopped early by budget/quota.
