---
name: codex-review
description: >-
  Read-only Codex CLI code review & fix loop (`APPROVED_NO_ISSUES`, Antigravity
  fixes). Use for Codex review, `codex-review`, or auto-review and fix changes
  with Codex; not feature builds (`codex`).
---

# Codex Strict Review & Fix Loop v4 (`codex-review`)

Engine: `$af = "$env:USERPROFILE\.gemini\config\ai-flow.ps1"; if (!(Test-Path -LiteralPath $af)) { $af = "D:\ai-review-skills\scripts\ai-flow.ps1" }` *(fallback: `ai-flow-fallback.md`)*.

## Autonomous Loop (`MAX_ROUNDS = 8`, Zero-Nitpick Bar)
1. **1-Turn Audit (`r = 1..8`)**:
   ```powershell
   & $af -Action audit-codex -Round $r [-Base $b] [-Commit $c] -Effort medium [-FullCumulative:$isFinalCheck]
   ```
   *(Auto-detects uncommitted, `-Base`, ancestor-isolated `-Commit`, or `ahead` scope; exits immediately with `NO_CHANGES` on empty R1; report without edits if user asked for review-only; strips all MCPs/plugins; slices inter-round deltas + external-first 1-hop callers when `cumLines > 300`)*.
2. **Convergence Gate**: If output is `APPROVED_NO_ISSUES`, run 1 final `-Effort low -FullCumulative` pass if `AUDIT_META` showed `deltaMode=True`; otherwise finish!
3. **Root-Cause Fix & Verify**: Inspect real surrounding code for every JSONL finding (`{"id","s","f","w","x"}`), record `FIXED(R$r)` or `REJECTED(1-line proof)` via `& $af -Action ledger-append`, apply all accepted `[P0]`–`[P2]` fixes in one batch, and run `& $af -Action verify -CommandLine "<cmd>"` before `r + 1` (drop `-Effort` to `low` after `[P2]`-only fixes; fail-fast on `r >= 8`, zero-diff deadlock, `A → B → A`, or quota/auth error).

**Report**: (1) Status & rounds, (2) Per-round fixes & rejected false positives, (3) Passing verification metrics.
