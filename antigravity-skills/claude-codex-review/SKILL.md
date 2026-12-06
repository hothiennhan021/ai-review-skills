---
name: claude-codex-review
description: >-
  Parallel read-only Claude + Codex code review & fix loop (Antigravity fixes).
  Use for `claude-codex-review` or strict dual review with Claude and Codex; not
  feature builds (`claude-codex`).
---

# Claude + Codex Dual-Reviewer Loop v4 (`claude-codex-review`)

Engine: `$af = "$env:USERPROFILE\.gemini\config\ai-flow.ps1"; if (!(Test-Path -LiteralPath $af)) { $af = "D:\ai-review-skills\scripts\ai-flow.ps1" }` *(fallback: `ai-flow-fallback.md`)*.

## Autonomous 3-Phase Workflow (`MAX_CODEX_ROUNDS = 8`)
1. **Phase 1 (1-Turn Parallel Council)**:
   - Run `& $af -Action audit-dual -Round 1 [-Base $b] [-Commit $c]` (exits immediately on `NO_CHANGES`; runs `claude` `Read,Grep,Glob` + plugin-stripped `codex` concurrently; report without edits if user asked for review-only).
   - If **BOTH** emit `APPROVED_NO_ISSUES` → done!
   - Inspect surrounding code, deduplicate valid `[P0]`–`[P2]` findings via `-Action ledger-append`, batch-fix, and run `& $af -Action verify -CommandLine "<cmd>"`.
   - **Fast `[P2]` Collapse**: If Phase 1 found **only `[P2]` nits** and fix diff `<= 15` lines, run `& $af -Action audit-codex -Round 2 -Effort low -FullCumulative` and finish!
2. **Phase 2 (Codex Convergence, `r = 2..8`)**: Loop `& $af -Action audit-codex -Round $r` → advance to Phase 3 on `APPROVED_NO_ISSUES`; else `ledger-append` (`FIXED`/`REJECTED(proof)`), batch-fix, and `-Action verify`.
3. **Phase 3 (Claude Final Regression Gate)**: Run `& $af -Action audit-claude -Round ($r + 1) -FullCumulative` (auto-uses `brain` when all files are complete in prompt, else scoped `review`). Apply at most 1 final local fix + `verify` (no ping-pong back to Phase 2; fail-fast on quota/auth error or `A → B → A`).

**Report**: Phase 1 Council findings, Phase 2 Codex rounds, Phase 3 Claude sign-off, rejections, and passing checks.
