---
name: claude-codex-review
description: >-
  Run a fully autonomous, token-optimized dual-reviewer pipeline combining
  read-only Claude CLI (`claude -p`) and Codex CLI (`codex review`). Supports
  parallel Round-1 council scanning, KV-cache-preserving Static-Prefix `stdin`
  prompts, lean tool/MCP flags (`--tools "Read,Grep,Glob"`, `-c
  'mcp_servers={}'`), and `ISSUES_LEDGER.md` until both reviewers approve with
  zero remaining issues. Use when the user asks for `claude-codex-review` or
  strict dual review with Claude and Codex.
---

# Claude + Codex Strict Dual-Reviewer Pipeline v2 (`claude-codex-review`)

Orchestrate **Claude CLI (`claude -p`)** and **Codex CLI (`codex review`)** as
**lean, read-only external reviewers** while you (Antigravity) own code edits
and compressed local verification until zero `[P0]`/`[P1]`/`[P2]` issues remain.

## Core Behavior & Zero-Bloat Flags

- **Hands-off zero-nitpick bar**: Fix all valid `[P0]`, `[P1]`, and `[P2]`
  findings without pausing to ask the user (`MAX_CODEX_ROUNDS = 8`).
- **Lean Read-Only Reviewers (Windows PowerShell 5.1 Safe — Always Pipe `stdin`)**:
  - **Claude**:
    ```powershell
    $prompt | claude -p --permission-mode plan --tools "Read,Grep,Glob" --disable-slash-commands --strict-mcp-config --no-chrome --exclude-dynamic-system-prompt-sections --no-session-persistence --effort medium
    ```
  - **Codex**:
    ```powershell
    $prompt | codex review -c 'mcp_servers={}' -c 'model_reasoning_effort="medium"' <SCOPE_FLAGS> -
    ```
- **Static-Prefix First + `ISSUES_LEDGER.md`**: Exclude `.ai-workflow/` via
  `.git/info/exclude`. Place `[Static Review Rules & Scope] -> [ISSUES_LEDGER.md]`
  at the top of `stdin` and round deltas at the bottom so Round `2+` hits 75%–90%
  KV Prompt Cache.

## Scope Auto-Detection
1. Dirty working tree → `--uncommitted` (Codex) / uncommitted diff + untracked files (Claude).
2. Branch target → `--base <BRANCH>` / `git diff <BRANCH>...HEAD`.
3. Commit target → `--commit <SHA>` / `git show <SHA>`.
4. Clean tree → `<default-branch>...HEAD` if ahead; stop immediately if diff is empty.

---

## End-to-End Autonomous Workflow

### Phase 1: Parallel Council Opening Scan (Cuts Initial Latency by ~50%)
Run **Claude** (producing `.ai-workflow/REVIEW_PLAN.md` with invariants,
`DO-NOTs`, and `[P0]`–`[P2]` findings) and **Codex Round 1** (`.ai-workflow/CODEX_R1.md`)
**in parallel** via PowerShell `Start-Job` on the initial diff:
- If **BOTH** already return `APPROVED_NO_ISSUES` → done! Jump directly to
  **Final Report** (saves an entire extra Claude sign-off round!).
- Otherwise, deduplicate all valid findings from both reviewers into
  `.ai-workflow/ISSUES_LEDGER.md`, apply fixes in **one cohesive batch**, and run
  compressed local verification (build/sim/tests/lint must pass).

### Phase 2: Lean Codex Convergence Loop (`round = 2..MAX_CODEX_ROUNDS`)
1. Pipe `[Static Review Rules + Invariants from REVIEW_PLAN.md] + [ISSUES_LEDGER.md] + [Round k Delta]`
   via `stdin` to `codex review -c 'mcp_servers={}' -c 'model_reasoning_effort="medium"' <SCOPE_FLAGS> -`.
2. If `APPROVED_NO_ISSUES` → exit Phase 2 to **Phase 3**.
3. Triage findings against real code, update `ISSUES_LEDGER.md` (`FIXED` /
   `REJECTED(proof)`), apply batch fixes, verify locally, and repeat until
   `APPROVED_NO_ISSUES` (or circuit-breaker triggers).

### Phase 3: Final Claude Regression Sign-Off (`0-Tool` When Diff Fits in `stdin`)
1. Pipe `[Static Sign-Off Rules + REVIEW_PLAN Invariants] + [ISSUES_LEDGER.md] + [Final git diff]`
   to `claude -p` (use `--tools ""` when the full diff fits cleanly in `stdin`,
   otherwise `--tools "Read,Grep,Glob"`).
2. If `APPROVED_NO_ISSUES` → deliver **Final Report**; otherwise apply any valid
   final fix in one pass and run final local verification (no ping-pong back to
   Phase 2).

## Guardrails & Final Report
- **Fail-fast**: Stop immediately on CLI auth/quota/rate-limit error, zero-diff
  deadlock, or `A → B → A` oscillation.
- **Final Report**: Summarize Phase 1 Council findings, Phase 2 Codex convergence
  rounds, Phase 3 Claude sign-off, rejected false positives, and passing checks.
