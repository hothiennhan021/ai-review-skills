---
name: codex-review
description: >-
  Read-only Codex CLI code review & fix loop (`APPROVED_NO_ISSUES`, Gemini fixes
  under Codex > Gemini). Use for Codex review, `codex-review`, or auto-review
  and fix changes with Codex; not feature builds (`codex`).
---

# Codex Strict Review & Fix Loop v4 (`codex-review`)

Engine: `$af = "$env:USERPROFILE\.gemini\config\ai-flow.ps1"; if (!(Test-Path -LiteralPath $af)) { $af = "D:\ai-review-skills\scripts\ai-flow.ps1" }` *(fallback: `ai-flow-fallback.md`)*.

## Strict Hierarchy (`Codex > Gemini`)
- **Codex (`audit-codex`, Rank 2)**: Strictly read-only Code Auditor (**never edits source files**).
- **Gemini (YOU, Rank 3 — Sole Fixer)**: Executes all authorized fixes & `-Action verify` (`0` edits if user asked for review-only). **`Gemini Carbon`** retains full authority to re-analyze every JSONL finding against real surrounding code/callers/tests and log `REJECTED(1-line proof)` in `ISSUES_LEDGER.md` for provable false positives rather than applying flawed edits.

## Autonomous Loop (`MAX_ROUNDS = 8`, Zero-Nitpick Bar)
1. **1-Turn Audit (`r = 1..8`, run `-Action init` once before `r = 1`)**:
   ```powershell
   & $af -Action audit-codex -Round $r -Effort medium
   ```
   *(Pass `-Base $b` or `-Commit $c` on `r = 1` when requested; auto-detects uncommitted, `-Base`, ancestor-isolated `-Commit`, or `ahead` scope; exits immediately with `NO_CHANGES` on empty R1; report without edits if user asked for review-only)*.
2. **Convergence Gate**: When output is `APPROVED_NO_ISSUES` on the verified post-fix tree, run 1 final `-Effort low -FullCumulative` pass if `AUDIT_META` showed `deltaMode=True`; otherwise finish!
3. **Re-Analyze, Fix & Verify**: Inspect real surrounding code for every JSONL finding (`{"id","s","f","w","x"}`), apply all valid `[P0]`–`[P2]` root-cause fixes in one batch, run `& $af -Action verify -CommandLine "<cmd>"`, and **only after `verify` passes**, record `FIXED(R$r)` (plus any verified `REJECTED(1-line proof)`) via `& $af -Action ledger-append` before `r + 1` (drop `-Effort` to `low` after `[P2]`-only fixes; fail-fast on `r >= 8`, zero-diff deadlock, `A → B → A`, or quota/auth error).

**Report**: (1) Status & rounds, (2) Per-round fixes & Carbon-rejected false positives, (3) Passing verification metrics.
