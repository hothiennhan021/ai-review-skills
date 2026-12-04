---
name: codex
description: >-
  Run a fully autonomous, token-optimized dual-model pipeline on Antigravity
  where Gemini acts as Chief Brain, Context Slicer, and Reviewer while Codex CLI
  (`codex exec --full-auto --ephemeral`) does the heavy coding and verification.
  Pre-slices target code via `stdin` (slashing Codex exploratory shell turns by
  50%-75%), strips unused MCP servers (`-c 'mcp_servers={}'`), supports parallel
  `--worktree` Wave builds, and tracks findings in `ISSUES_LEDGER.md`. Use when
  the user asks for `codex`, "gọi codex", "nhờ codex làm", or "codex làm chính".
---

# Gemini ↔ Codex (`codex`) v2 — Pre-Sliced & Wave-Capable Pipeline

Orchestrate an end-to-end build where **Gemini (Antigravity — YOU)** owns
architecture, **Pre-Sliced Context Packing**, and final review while **Codex CLI
(`codex exec`)** handles all source edits and verification at minimal token cost.

## Strict Role Boundaries & Lean Codex Bindings

1. **Gemini (YOU) — CHIEF BRAIN, CONTEXT SLICER & FINAL REVIEWER**
   - Writes only `.ai-workflow/*.md` (`REQUIREMENTS.md`, `DESIGN_SPEC.md`,
     `CONTEXT_SLICE.md`, `ISSUES_LEDGER.md`, `FIX_PLAN.md`, `STATE.md`); never
     edits project source files directly.
   - **Pre-Slice Rule (Cuts Codex Shell Loops by 50%–75%)**: Before calling
     `codex exec`, bundle relevant directory paths, public interfaces, and target
     file slices into `.ai-workflow/CONTEXT_SLICE.md` and pipe via `stdin` (`-`)
     so Codex does not burn 15+ turns running exploratory shell searches.
2. **Codex (`codex exec`) — LEAN PRIMARY WORKER (`--ephemeral -c 'mcp_servers={}'`)**
   - **Design Critique / Rebuttal (`read-only`, `low` or `medium`)**:
     ```powershell
     $prompt | codex exec -s read-only --ephemeral -c 'mcp_servers={}' -c 'model_reasoning_effort="low"' -o .ai-workflow/CODEX_CRITIQUE.md -
     ```
   - **Implementation & Fixes (`--full-auto`, `medium`; optional `--worktree` for parallel Wave tasks)**:
     ```powershell
     $prompt | codex exec --full-auto --ephemeral -c 'mcp_servers={}' -c 'model_reasoning_effort="medium"' -o .ai-workflow/CODEX_REPORT.md -
     ```

## Workflow State & Static-Prefix Ordering (`.ai-workflow/`)

- Add `.ai-workflow/` to `.git/info/exclude` inside git repos.
- Maintain `.ai-workflow/STATE.md` and append-only `.ai-workflow/ISSUES_LEDGER.md`.
- Always place `[Static Rules] -> [REQUIREMENTS.md] -> [DESIGN_SPEC.md] -> [ISSUES_LEDGER.md]`
  at the top of `stdin` and milestone/round deltas at the bottom for KV-cache hits.

---

## End-to-End Autonomous Workflow

### Phase 0 & 1: Pre-Sliced Requirements & Locked Wave Spec
1. Inspect target scope (use `flash` subagent on large repos to keep main thread
   `< 40k` tokens) and write `.ai-workflow/REQUIREMENTS.md` + `CONTEXT_SLICE.md`.
2. **Fast-Path (`<= 2` files)**: Lock `.ai-workflow/DESIGN_SPEC.md` (`M1`)
   directly and jump to **Phase 2**.
3. **Full Project Mode (`> 2` files)**: Draft `DESIGN_DRAFT.md` → pipe to lean
   read-only Codex (`low`/`medium`) for sanity critique → lock `DESIGN_SPEC.md`
   with milestones `M1..Mk` (marking disjoint `owned_files` for parallel Wave
   execution via `codex exec --worktree` when independent).

### Phase 2: Codex Execution & Gemini Review Loop (`MAX_ROUNDS_PER_MILESTONE = 6`)

For each milestone/wave `Mi`:
1. **Codex Implements `Mi`**: Pipe Static-Prefix + `CONTEXT_SLICE.md` to
   `codex exec --full-auto --ephemeral -c 'mcp_servers={}' -c 'model_reasoning_effort="medium"' -o .ai-workflow/CODEX_REPORT.md -`
   (instructing Codex to keep build/test report output `< 60` deduplicated lines).
2. **Continuous Review Loop (`k = 1..6`)**:
   - Gemini inspects `git status`, `git diff`, changed callers, and
     `CODEX_REPORT.md` against `DESIGN_SPEC.md` and `ISSUES_LEDGER.md`.
   - If zero valid `[P0]`/`[P1]`/`[P2]` issues remain → record `MILESTONE_APPROVED`
     in `STATE.md` and advance!
   - Otherwise, record findings in `ISSUES_LEDGER.md` + `FIX_PLAN_Mi_Rk.md`
     (run an optional read-only Codex rebuttal only on genuinely disputed
     trade-offs), pipe Static-Prefix + `FIX_PLAN` to `codex exec --full-auto ... -`,
     and re-verify.

### Phase 3: Full Verification & Sign-Off
1. Codex runs full build/test/acceptance suite → `< 80`-line `FINAL_REPORT.md`.
2. Gemini verifies `git diff` + `FINAL_REPORT.md` against `REQUIREMENTS.md` →
   marks `PROJECT_COMPLETE` in `STATE.md`.

## Guardrails
- **Zero user interruptions & fail-fast**: On CLI auth/quota/rate-limit error or
  `A → B → A` oscillation, checkpoint `STATE.md` and stop cleanly without Gemini
  editing project code.
