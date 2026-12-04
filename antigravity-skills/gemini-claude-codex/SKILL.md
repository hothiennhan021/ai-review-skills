---
name: gemini-claude-codex
description: >-
  Run a fully autonomous, token-optimized, overnight-capable tri-model project
  pipeline mixing Gemini (Antigravity), Claude CLI (`claude -p`), and Codex CLI
  (`codex`). Features Fast-Path triage for small tasks, Wave DAG milestones,
  Claude 0-tool pure-brain calls (`--tools ""`), lean Codex (`-c 'mcp_servers={}'
  --ephemeral`), Static-Prefix KV-cache prompts, `ISSUES_LEDGER.md`, and
  `overnight-runner.ps1` v2 (~70% Gemini -> ~70% `gpt-6.2-sol` fallback). Use
  when the user asks for `gemini-claude-codex`, tri-model project execution, or
  autonomous overnight building with Gemini + Claude + Codex.
---

# Tri-Model Autonomous Pipeline v2 — Gemini + Claude + Codex (`gemini-claude-codex`)

Orchestrate an end-to-end, hands-off project build across **three strictly
separated roles** with **Static-Prefix KV-Cache alignment**, **0-tool Claude
brain calls**, and **Wave-capable milestones** (best paired with `/goal`).

## Strict Role Boundaries & Token Diet (Non-Negotiable)

Default model stack:
- **Claude (`claude -p`)**: Opus (`medium` effort) — **SOLE CHIEF ARCHITECT & RULER**
  - **0-Tool Pure-Brain Mode** (when reading `.ai-workflow/*.md` via `stdin`):
    ```powershell
    $prompt | claude -p --tools "" --disable-slash-commands --strict-mcp-config --no-chrome --exclude-dynamic-system-prompt-sections --no-session-persistence --effort medium
    ```
    Strips 100% of built-in/MCP tool schemas (`-10k..20k` tokens/call), locks
    1-turn execution, and preserves Anthropic's 90% KV Prompt Cache across edits.
    *(Only switch `--tools ""` to `--permission-mode plan --tools "Read,Grep,Glob"`
    if Claude explicitly needs to inspect a cited line not included in the digest).*
  - Claude **NEVER** edits files directly and **NEVER** scans raw repositories.
- **Codex / GPT (`gpt-6.2-sol`)**: **LEAN SCOUT (`low`), REVIEWER (`medium`) & STAGE-2 FALLBACK WORKER**
  - **Stage 1 (Normal — Gemini active, strictly read-only, MCP-stripped)**:
    - Scout (`low` effort):
      ```powershell
      $prompt | codex exec -s read-only --ephemeral -c 'mcp_servers={}' -c 'model="gpt-6.2-sol"' -c 'model_reasoning_effort="low"' -o .ai-workflow/PROJECT_SUMMARY.md -
      ```
    - Design / Code Review (`medium` effort):
      ```powershell
      $prompt | codex review -c 'mcp_servers={}' -c 'model="gpt-6.2-sol"' -c 'model_reasoning_effort="medium"' --uncommitted -
      ```
  - **Stage 2 (Overnight Fallback ONLY — after Gemini ~70% cap or quota stop)**:
    `codex exec -s workspace-write --ephemeral -c 'mcp_servers={}' -c 'model="gpt-6.2-sol"' -c 'model_reasoning_effort="medium"' -`
    executes strictly under Claude's `DESIGN_SPEC.md` + `FIX_PLAN`, while
    **Claude** reviews compact diffs + `VERIFY_LOG.md` (GPT never self-reviews).
- **Gemini (Antigravity — YOU)**: **ORCHESTRATOR, SHELL-LOG COMPRESSOR & STRICT WORKER**
  - Implements **strictly** what Claude locks in `DESIGN_SPEC.md` / `FIX_PLAN`
    (zero unauthorized architectural improvisation; route any spec ambiguity to
    Claude via `.ai-workflow/BLOCKER.md`).
  - Compresses all build/test/sim stdout at the shell edge (`< 40` deduplicated
    lines in `VERIFY_LOG.md`; full raw log saved to `.ai-workflow/logs/`).

## Workflow State & KV-Cache Ordering (`.ai-workflow/`)

- Add `.ai-workflow/` to `.git/info/exclude` so `codex review --uncommitted`
  inspects only real project code.
- Maintain `.ai-workflow/STATE.md` and append-only `.ai-workflow/ISSUES_LEDGER.md`
  (`F-01 | [P0/P1/P2] | file:line | trace | OPEN / FIXED(Rk) / REJECTED(proof)`).
- **Static-Prefix First Law**: Every `stdin` prompt piped to `claude` or `codex`
  MUST place static instructions + `PLAN_PROMPT.md` + `DESIGN_SPEC.md` +
  `ISSUES_LEDGER.md` **before** dynamic milestone/round deltas so Round `2+`
  achieves 75%–90% KV-cache hits.

---

## End-to-End Autonomous Workflow

### Phase 0 & 1: Adaptive Plan, Low-Cost Scout & Locked Wave Spec

- **Fast-Path (Small Task `<= 2` files, no new architecture)**:
  1. Generate a `< 100`-line target file slice in `.ai-workflow/PROJECT_SUMMARY.md`.
  2. Pipe `[Role Rules] + [User Verbatim Prompt] + [PROJECT_SUMMARY.md]` via
     `stdin` (`@'...'@`) to **0-Tool Claude** (`--tools ""`) in a **single pass**
     to output `.ai-workflow/DESIGN_SPEC.md` (`M1` only), then jump straight to
     **Phase 2** (saves ~60% opening tokens).

- **Full Project Mode (`> 2` files / new architecture)**:
  1. **Claude Receives Raw Command First (`0-Tool` Pure Brain)**:
     Pipe the verbatim user request via PowerShell here-string `@'...'@` to
     `claude -p --tools "" ...` to write `.ai-workflow/PLAN_PROMPT.md`
     (exact requirements, `DO-NOTs`, invariants, edge cases, verification
     criteria, and a laser-focused Scout Prompt).
  2. **Codex `low`-Effort Read-Only Scout**:
     Pipe `PLAN_PROMPT.md`'s Scout Prompt to `codex exec -s read-only --ephemeral -c 'mcp_servers={}' -c 'model_reasoning_effort="low"' -o .ai-workflow/PROJECT_SUMMARY.md -`
     (`< 220` lines; or write a 5-line summary directly if the workspace is empty).
  3. **Claude Drafts & Locks `DESIGN_SPEC.md` ↔ Codex Design Critique** (cap 3 rounds):
     - Pipe `[Static Role] + [PLAN_PROMPT.md] + [PROJECT_SUMMARY.md] (+ [DESIGN_REVIEW.md])`
       to 0-Tool Claude → `.ai-workflow/DESIGN_SPEC.md` (with ordered milestones
       `M1..Mk` annotated with `depends_on` and disjoint `owned_files` for Wave
       grouping).
     - Pipe `[DESIGN_SPEC.md] + [PLAN_PROMPT.md]` to `codex exec -s read-only --ephemeral -c 'mcp_servers={}' -c 'model_reasoning_effort="medium"' -o .ai-workflow/DESIGN_REVIEW.md -`
       until `DESIGN_APPROVED`.

---

### Phase 2: Milestone / Wave Execution Loop

For each milestone `Mi` (independent milestones in the same Wave with disjoint
`owned_files` may be implemented concurrently via subagents/`branch` before the
review gate):

1. **Gemini Implements `Mi` Strictly & Compresses Verification**:
   - Follow `DESIGN_SPEC.md` faithfully; run local build/sim/tests/lint; write
     deduplicated `< 60`-line `.ai-workflow/VERIFY_LOG.md`.
2. **Codex Review → Claude `FIX_PLAN` (Up to 2 Rounds per Milestone)**:
   - Pipe Static-Prefix context (`DESIGN_SPEC` section + `ISSUES_LEDGER.md` +
     round delta at bottom) to `codex review -c 'mcp_servers={}' -c 'model="gpt-6.2-sol"' -c 'model_reasoning_effort="medium"' --uncommitted -`
     → `.ai-workflow/CODEX_REVIEW_Rk.md`.
   - If `APPROVED_NO_ISSUES` → mark `Mi` done in `STATE.md` and advance!
   - Otherwise, pipe `[Static Role] + [DESIGN_SPEC Mi] + [ISSUES_LEDGER.md] + [VERIFY_LOG.md] + [CODEX_REVIEW_Rk.md + cited snippets]`
     to **0-Tool Claude** → `.ai-workflow/FIX_PLAN_Rk.md` + update `ISSUES_LEDGER.md`.
   - Gemini applies `FIX_PLAN_Rk.md` in one batch and re-verifies locally before
     Round 2 (run one extra pass only if `[P0]` or build failure remains).

---

### Phase 3: Final Verification & 0-Tool Claude Sign-Off

1. Gemini runs full build/test/acceptance suite → compressed `FINAL_VERIFY.md`.
2. Codex (`low`/`medium` read-only, MCP-stripped) writes `< 180`-line `FINAL_SUMMARY.md`.
3. 0-Tool Claude reads `PLAN_PROMPT.md` + `FINAL_SUMMARY.md` + `FINAL_VERIFY.md` →
   outputs `PROJECT_COMPLETE` (or `FINAL_FIX_PLAN.md` if any gap remains).

---

## Overnight Two-Stage Runner ([overnight-runner.ps1](./scripts/overnight-runner.ps1))

Preserves a ~20% quota buffer on both workers with Pre-Flight CLI checks, closed
`stdin`, `--disable-slash-commands`, and a 2-turn Zero-Progress stall breaker:
- **Stage 1 (`Gemini 4 Neon` `medium`)** → up to configured ~70% cap → checkpoints `STATE.md` → hands off to **Stage 2 (`gpt-6.2-sol` `medium`)** → up to ~70% cap → clean stop.
