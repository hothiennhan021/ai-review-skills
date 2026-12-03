---
name: codex
description: >-
  Run a fully autonomous, hands-off dual-model project & coding pipeline on
  Antigravity where Gemini (Antigravity) acts as Chief Brain, Planner, and
  Reviewer (taking the Claude role) while Codex CLI (`codex exec --full-auto`)
  does the heavy lifting as primary Worker & Implementer. Gemini drafts the
  plan/spec, Codex critiques it read-only, Gemini locks the final spec, Codex
  implements and verifies in `workspace-write` mode, then enters a continuous
  Gemini Review -> Codex Rebuttal/Fix -> Gemini Final Decision loop until
  approved. Use when the user asks for `codex`, "gọi codex", "nhờ codex làm",
  "codex làm chính", or wants Gemini to direct & review while Codex executes.
---

# Gemini ↔ Codex Autonomous Delegation & Review Pipeline (`codex`)

Orchestrate an end-to-end, hands-off project build where **Gemini (Antigravity —
YOU)** takes the **Chief Architect & Reviewer role** (the same brain/review role
Claude plays in `claude-anti`) and **Codex CLI (`codex exec`)** handles the
majority of the hands-on coding, editing, and verification.

## Strict Role Boundaries (Non-Negotiable)

1. **Gemini (Antigravity — YOU) — CHIEF BRAIN, PLANNER & FINAL REVIEWER**
   - Owns requirements refinement, architecture design, milestone breakdown,
     explicit `DO-NOTs`, code/diff review, and final approval verdicts.
   - **No direct project code edits**: Gemini writes ONLY workflow handoff
     documents under `.ai-workflow/` (`DESIGN_DRAFT.md`, `DESIGN_SPEC.md`,
     `GEMINI_REVIEW_*.md`, `FIX_PLAN_*.md`, `STATE.md`). Leave all source code
     implementation, refactoring, and fixes to **Codex**.
   - **Hands-off orchestrator**: Drive all phases and review loops continuously
     **without pausing to ask the user** until `PROJECT_COMPLETE`.

2. **Codex (`codex exec`, `medium` effort) — PRIMARY WORKER & EXECUTOR**
   - Performs the heavy lifting: repo scouting, design sanity-check, writing and
     editing project files, running local builds/simulations/unit tests, and
     applying fixes.
   - **Read-only phases** (design critique & rebuttal):
     `codex exec -s read-only -c 'model_reasoning_effort="medium"' -o <out.md> "<prompt>"`
   - **Implementation & fix phases** (`workspace-write` via `--full-auto`):
     `codex exec --full-auto -c 'model_reasoning_effort="medium"' -o <out.md> "<prompt>"`
   - Must execute strictly within Gemini's locked `DESIGN_SPEC.md` and
     `FIX_PLAN_*.md` — no unauthorized scope creep or silent spec deviations.

## Workflow State Directory (`.ai-workflow/`)

Store all handoff Markdown files in `.ai-workflow/` inside the project root:
- If inside a git repo, add `.ai-workflow/` to `.git/info/exclude` (local-only
  ignore, does not dirty `.gitignore`) so `git diff` reflects only real project
  changes.
- Maintain `.ai-workflow/STATE.md` after every phase/milestone/round so long or
  overnight runs can resume cleanly if interrupted.

---

## End-to-End Autonomous Workflow

### Phase 0: Requirements & Context Digest (Gemini)

1. Inspect the workspace and user request (including relevant conversation
   context).
2. Write `.ai-workflow/REQUIREMENTS.md` capturing goals, functional &
   non-functional requirements, constraints, explicit `DO-NOTs`, and objective
   acceptance criteria.

---

### Phase 1: Design → Codex Critique → Gemini Locks Final Spec

1. **Gemini Drafts Initial Design & Plan (`.ai-workflow/DESIGN_DRAFT.md`)**:
   - Write a clear, unambiguous design draft: architecture, exact module/file
     breakdown, interfaces/APIs/contracts, edge cases, verification commands,
     and ordered small milestones (`M1..Mk`) with explicit worker instructions
     for Codex.

2. **Codex Reviews & Analyzes the Draft (Read-Only)**:
   ```powershell
   codex exec -s read-only -c 'model_reasoning_effort="medium"' -o .ai-workflow/CODEX_DESIGN_REVIEW.md "Read-only design critique of .ai-workflow/DESIGN_DRAFT.md against .ai-workflow/REQUIREMENTS.md and the real workspace. Flag architectural gaps, missing edge cases, interface ambiguities, or toolchain/build risks tagged [P0]/[P1]/[P2] with concrete recommendations. If solid, output DESIGN_APPROVED. Do NOT edit any project files."
   ```

3. **Gemini Evaluates Critique & Locks `.ai-workflow/DESIGN_SPEC.md`**:
   - Accept valid points from `CODEX_DESIGN_REVIEW.md`, reject invalid ones with
     brief rationale, and write the final locked `.ai-workflow/DESIGN_SPEC.md`.
   - Update `.ai-workflow/STATE.md` with the locked milestone list `M1..Mk`.

---

### Phase 2: Codex Implementation & Continuous Gemini Review Loop

Repeat for each milestone `Mi` in `M1..Mk` (for small single-milestone tasks,
`M1` is the entire task):

#### Step 2.1: Codex Implements Milestone `Mi` (`--full-auto`)
```powershell
codex exec --full-auto -c 'model_reasoning_effort="medium"' -o .ai-workflow/CODEX_REPORT_Mi_R1.md "Implement Milestone Mi strictly according to .ai-workflow/DESIGN_SPEC.md and .ai-workflow/REQUIREMENTS.md. Do NOT deviate from locked interfaces or DO-NOTs. After editing files, run all relevant local verification commands (build, simulation, unit tests, lint) and ensure they pass. End with a concise Markdown report listing changed files, verification outputs, and any edge cases noticed."
```

#### Step 2.2: Continuous Loop (Gemini Reviews → Codex Rebuts/Fixes → Gemini Approves)

Set round counter `k = 1`, safety cap `MAX_ROUNDS_PER_MILESTONE = 6` (deadlock
circuit-breaker only; normal exit is Gemini approval).

Loop continuously without pausing to ask the user:

1. **Gemini Reviews Code, Diff & Report (`.ai-workflow/GEMINI_REVIEW_Mi_Rk.md`)**:
   - Inspect `git status`, `git diff`, real changed source lines, and
     `.ai-workflow/CODEX_REPORT_Mi_Rk.md` against `DESIGN_SPEC.md` and
     `REQUIREMENTS.md`.
   - Check strictly for bugs, logic/timing/edge-case/security flaws, spec
     deviations, missing tests, and valid `[P2]` nit/clarity issues.
   - If Milestone `Mi` is completely clean with zero remaining valid issues →
     write `MILESTONE_APPROVED` in `.ai-workflow/STATE.md` and immediately
     advance to `M(i+1)`.
   - Otherwise → write numbered findings tagged `[P0]`/`[P1]`/`[P2]` with exact
     file/line citations and expected fix behavior into
     `.ai-workflow/GEMINI_REVIEW_Mi_Rk.md`.

2. **Codex Rebuttal / Counter-Analysis (Optional on Disputed Design/Logic Items)**:
   - If findings are straightforward bugs/missing pieces, proceed directly to
     Step 3 with a concrete `FIX_PLAN`.
   - If any finding involves a subtle trade-off, toolchain constraint, or
     potential false positive, let Codex counter-analyze read-only first:
     ```powershell
     codex exec -s read-only -c 'model_reasoning_effort="medium"' -o .ai-workflow/CODEX_REBUTTAL_Mi_Rk.md "Read .ai-workflow/GEMINI_REVIEW_Mi_Rk.md and inspect the cited code/tests. For each item, respond AGREE (with exact fix) or REBUT/ALTERNATIVE (with hard code/test/spec evidence). Do NOT edit files."
     ```
   - Gemini weighs `CODEX_REBUTTAL_Mi_Rk.md` objectively and locks the final
     verdict in `.ai-workflow/FIX_PLAN_Mi_Rk.md` (dropping verified false
     positives, locking exact fixes for all remaining valid items — or outputting
     `MILESTONE_APPROVED` if nothing needs changing).

3. **Codex Executes Locked Fixes Strictly & Re-Verifies (`--full-auto`)**:
   - Increment `k = k + 1`.
   ```powershell
   codex exec --full-auto -c 'model_reasoning_effort="medium"' -o .ai-workflow/CODEX_REPORT_Mi_Rk.md "Apply EVERY fix in .ai-workflow/FIX_PLAN_Mi_R(k-1).md (or .ai-workflow/GEMINI_REVIEW_Mi_R(k-1).md if no rebuttal step) strictly in one cohesive batch. Re-run all local build/simulation/unit test/lint checks and confirm they pass. Output a concise Markdown delta report."
   ```
   - Loop back to **Step 2.2.1** until Gemini outputs `MILESTONE_APPROVED`.

4. **Deadlock Circuit-Breaker**:
   - Stop and report to the user ONLY if `k > MAX_ROUNDS_PER_MILESTONE` without
     approval, literal A → B → A oscillation occurs, or Codex CLI fails due to
     auth/quota/rate-limit error.

---

### Phase 3: Final Full-Project Verification & Gemini Sign-Off

1. Ask Codex (`--full-auto`) to run the complete build, full test suite /
   simulation, and acceptance checks from `.ai-workflow/REQUIREMENTS.md`, saving
   the final summary to `.ai-workflow/FINAL_REPORT.md`.
2. Gemini inspects `git diff`, `FINAL_REPORT.md`, and every requirement in
   `REQUIREMENTS.md`:
   - If all requirements and checks pass cleanly → mark `PROJECT_COMPLETE` in
     `.ai-workflow/STATE.md` and deliver the final report to the user.
   - Otherwise → issue `.ai-workflow/FINAL_FIX_PLAN.md`, have Codex apply and
     re-verify, and re-check until `PROJECT_COMPLETE`.

---

## Guardrails & Overnight Safety

- **Zero user interruptions**: Run Phase 0 → Phase 1 → Phase 2 → Phase 3
  continuously without asking the user between rounds or milestones (pairs well
  with `/goal`).
- **Strict role separation**: Gemini plans, directs, and reviews; Codex writes
  code and runs fixes.
- **Fail-fast & checkpoint on CLI errors**: If `codex` fails due to auth,
  quota/rate limit, or network error, do **NOT** retry in a tight loop and do
  **NOT** silently switch to Gemini editing code. Save exact resume state to
  `.ai-workflow/STATE.md`, report the exact error and progress so far, and stop.
