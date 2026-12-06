---
name: claude-codex-review
description: >-
  Parallel read-only Claude + Codex code review & fix loop (Gemini fixes under
  Claude > Codex > Gemini). Use for `claude-codex-review` or strict dual review
  with Claude and Codex; not feature builds (`claude-codex`).
---

# Claude + Codex Dual-Reviewer Loop v4 (`claude-codex-review`)

Engine: `$af = "$env:USERPROFILE\.gemini\config\ai-flow.ps1"; if (!(Test-Path -LiteralPath $af)) { $af = "D:\ai-review-skills\scripts\ai-flow.ps1" }` *(fallback: `ai-flow-fallback.md`)*.

## Strict Hierarchy (`Claude > Codex > Gemini`)
- **Claude (Rank 1) & Codex (Rank 2)**: Strictly read-only Reviewers/Judges (**never edit source files**; Claude owns binding rulings on contested `[P0]`/`[P1]` items and final regression sign-off).
- **Gemini (YOU, Rank 3 — Sole Fixer)**: Executes all authorized fixes & `-Action verify` (`0` edits if user asked for review-only). **`Gemini Carbon`** re-analyzes every finding against real surrounding code/tests, logging `REJECTED(1-line proof)` for provable Codex false positives or escalating contested `[P0]`/`[P1]` trade-offs via `ask-claude -Preset fix-plan`.

## Autonomous 3-Phase Workflow (`MAX_CODEX_ROUNDS = 8`)
1. **Phase 1 (1-Turn Parallel Council)**:
   - Set `$nextR = 2`; run `& $af -Action init` (fresh run) and `& $af -Action audit-dual -Round 1` (pass `-Base $b` or `-Commit $c` if requested; exits immediately on `NO_CHANGES`; report without edits if review-only).
   - If **BOTH** emit `APPROVED_NO_ISSUES` → done!
   - Re-analyze surrounding code (escalate contested `[P0]`/`[P1]` items via `ask-claude -Preset fix-plan`), batch-fix valid `[P0]`–`[P2]` items, run `& $af -Action verify -CommandLine "<cmd>"`, and append verified `FIXED(R1)` / `REJECTED(proof)` via `ledger-append`.
   - **Fast `[P2]` Shortcut**: If Phase 1 had **only `[P2]` nits** and fix diff `<= 15` lines, jump directly to **Phase 3** (keeping `$nextR = 2`)!
2. **Phase 2 (Codex Convergence, `$r = 2..8`)**: Loop `& $af -Action audit-codex -Round $r` (`$nextR = $r + 1`) → advance to Phase 3 on `APPROVED_NO_ISSUES`; else fix valid items, run `-Action verify`, and `ledger-append` `FIXED(R$r)` / `REJECTED(proof)`.
3. **Phase 3 (Claude Mandatory Post-Fix Gate)**: Run `& $af -Action audit-claude -Round $nextR -FullCumulative`. Finish only when Claude outputs `APPROVED_NO_ISSUES` on the verified post-fix tree (if 1 final local fix is needed, apply + `verify` + re-run `audit-claude -Round ($nextR + 1) -FullCumulative` once to confirm; fail-fast on quota/auth error or `A → B → A`).

**Report**: Phase 1 Council findings, Phase 2 Codex rounds, Phase 3 Claude sign-off, Carbon rejections/rulings, and passing checks.
