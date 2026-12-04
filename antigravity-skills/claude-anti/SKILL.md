---
name: claude-anti
description: >-
  Run a fully autonomous, token-optimized dual-model pipeline on Antigravity
  mixing Claude CLI (`claude -p`) as Chief Brain and Gemini (Antigravity) as
  Critic, Debater, and Strict Worker (no Codex). Uses 0-tool Claude brain calls
  (`--tools ""`), KV-cache-preserving `--exclude-dynamic-system-prompt-sections`,
  Static-Prefix `stdin` prompts, Fast-Path triage for small tasks, and
  `ISSUES_LEDGER.md` across the Claude Review -> Gemini Rebuttal -> Claude
  Decision -> Gemini Fix loop. Use when the user asks for `claude-anti` or
  autonomous Claude+Gemini debate/building without Codex.
---

# Claude ↔ Antigravity (`claude-anti`) v2 — Token-Optimized Debate & Build

Orchestrate an end-to-end, hands-off build and debate pipeline between **Claude
CLI (`claude -p`)** and **Gemini (Antigravity — YOU)** with **zero Codex
dependency**, **0-tool Claude brain calls**, and **90% KV Prompt Cache reuse**.

## Strict Role Boundaries & Zero-Bloat Claude Profiles

1. **Claude (`claude -p`) — SOLE CHIEF BRAIN & FINAL JUDGE**
   - **Pure-Brain Profile (`0-Tool`, 1-Turn — for `PLAN_PROMPT`, `DESIGN_SPEC`, `CLAUDE_DECISION`, `FINAL_SIGN_OFF`)**:
     ```powershell
     $prompt | claude -p --tools "" --disable-slash-commands --strict-mcp-config --no-chrome --exclude-dynamic-system-prompt-sections --no-session-persistence --effort medium
     ```
     *(Removes ~10k–15k tool-schema tokens, guarantees 0 shell/file wandering,
     and keeps System Prompt byte-identical across edits for 90% KV-cache hits).*
   - **Scoped Reviewer Profile (ONLY if Round `k` review requires inspecting cited source lines beyond `IMPL_REPORT`)**:
     ```powershell
     $prompt | claude -p --permission-mode plan --tools "Read,Grep,Glob" --disable-slash-commands --strict-mcp-config --no-chrome --exclude-dynamic-system-prompt-sections --no-session-persistence --effort medium
     ```
   - Claude **NEVER** edits files or scans the full repo. Always pass multiline
     prompts via PowerShell here-string `@'...'@` piped to `stdin` (never inline
     `"..."` arguments).

2. **Gemini (Antigravity — YOU) — SCOUT, DEBATER, LOG COMPRESSOR & STRICT WORKER**
   - Offloads noisy multi-file scouting or build-log parsing to `flash`/`flash_lite`
     subagents when the repo is large so the main thread stays `< 40k` tokens.
   - Critically reviews Claude's draft design and rebuts false-positive review
     items with concrete code/test evidence — then executes Claude's locked
     `DESIGN_SPEC.md` and `CLAUDE_DECISION` faithfully without silent drift.

## Workflow State & KV-Cache Ordering (`.ai-workflow/`)

- Add `.ai-workflow/` to `.git/info/exclude` inside git repos.
- Maintain `.ai-workflow/STATE.md` and append-only `.ai-workflow/ISSUES_LEDGER.md`
  (`F-01 | [P0/P1/P2] | file:line | rationale | OPEN / FIXED(Rk) / REJECTED(proof)`).
- **Static-Prefix First Law**: Every `stdin` payload piped to `claude -p` MUST
  place `[Static Role Rules] -> [Locked PLAN_PROMPT / DESIGN_SPEC] -> [Append-Only ISSUES_LEDGER.md]`
  at the top and `[Current Round IMPL_REPORT / GEMINI_REBUTTAL]` at the very bottom.

---

## End-to-End Autonomous Workflow

### Phase 0 & 1: Adaptive Plan, Critique & Locked Spec

- **Fast-Path (`<= 2` target files, clear local scope)**:
  1. Gemini prepares a `< 120`-line `.ai-workflow/PROJECT_SUMMARY.md` (relevant
     slices + build/test command).
  2. Pipe `[Role Rules] + [Verbatim User Request] + [PROJECT_SUMMARY.md]` via
     `stdin` to **Pure-Brain Claude (`--tools ""`)** to lock
     `.ai-workflow/DESIGN_SPEC.md` (`M1`) in **1 call**, then jump directly to
     **Phase 2**.

- **Full Project Mode (`> 2` files / architectural work)**:
  1. **Claude Receives Verbatim Prompt First (`--tools ""`)** → outputs
     `.ai-workflow/PLAN_PROMPT.md` (requirements, `DO-NOTs`, invariants, edge
     cases, acceptance criteria, and focused Inspection Checklist).
  2. **Gemini Summarizes Workspace** per Claude's checklist →
     `.ai-workflow/PROJECT_SUMMARY.md` (`< 220` lines).
  3. **Claude Drafts `DESIGN_DRAFT.md` (`--tools ""`)** → **Gemini Critiques** in
     `GEMINI_DESIGN_REVIEW.md` (`< 120` lines, `[P0]`/`[P1]`/`[P2]`) → **Claude
     Locks Final `DESIGN_SPEC.md` (`--tools ""`)** with ordered milestones `M1..Mk`
     (including disjoint `owned_files` where parallel Wave execution applies).

---

### Phase 2: Milestone Implementation & Debate Loop (`MAX_ROUNDS_PER_MILESTONE = 6`)

For each milestone `Mi`:
1. **Gemini Implements `Mi` & Compresses Checks**:
   - Implement `Mi` strictly per `DESIGN_SPEC.md`; run local checks through a
     `< 40`-line deduplicated log filter; write `< 160`-line `IMPL_REPORT_Mi_R1.md`
     (key diffs + check results).
2. **Continuous Debate Loop (`k = 1..6`)**:
   - **Claude Reviews**: Pipe `[Static Role] + [DESIGN_SPEC Mi] + [ISSUES_LEDGER.md] + [IMPL_REPORT_Mi_Rk.md]`
     to Claude → `CLAUDE_REVIEW_Mi_Rk.md`. If `MILESTONE_APPROVED` with zero open
     items → mark `Mi` complete!
   - **Gemini Rebuts (`GEMINI_REBUTTAL_Mi_Rk.md`, `< 120` lines)**: Address each
     item objectively (`AGREE` + planned fix, or `REBUT` + exact line/test proof;
     if 100% of items are clear `AGREE` bugs with an unambiguous single fix,
     Gemini may apply them directly and advance to `k + 1` to save an extra
     ruling call!).
   - **Claude Locks Ruling (`--tools ""` — only when >= 1 item is disputed/ambiguous)**:
     Pipe Static-Prefix + `CLAUDE_REVIEW` + `GEMINI_REBUTTAL` →
     `CLAUDE_DECISION_Mi_Rk.md`. If `MILESTONE_APPROVED`, advance; otherwise
     Gemini applies every mandated fix in one batch, updates `ISSUES_LEDGER.md`,
     re-verifies locally, writes delta `IMPL_REPORT_Mi_R(k+1).md`, and loops.

---

### Phase 3: Final Full Verification & 0-Tool Claude Sign-Off

1. Gemini runs full build/test/acceptance checks → `< 150`-line `FINAL_REPORT.md`.
2. Pure-Brain Claude (`--tools ""`) verifies `PLAN_PROMPT.md` + `DESIGN_SPEC.md`
   + `FINAL_REPORT.md` → `PROJECT_COMPLETE` (or one final fix pass if needed).

---

## Guardrails

- **Hands-off & fail-fast**: Never pause to ask the user mid-loop; on CLI
  auth/quota/rate-limit error or `A → B → A` deadlock, checkpoint `STATE.md` and
  report immediately without tight-loop retries.
