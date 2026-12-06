---
name: agy-review
description: >-
  Antigravity CLI (`agy`) review & delegated-fix loop inside Claude Code
  (`Claude > Gemini`). Use for Antigravity review, `agy review`, or auto-review
  and fix changes with `agy`; not inside Antigravity IDE.
---

# Antigravity (`agy`) Review & Delegated-Fix Loop v4 (`agy-review`)

Strict Hierarchy (`Claude > Gemini` inside Claude Code): **Claude Code (Rank 1)** is Chief Judge & Verifier (**never edits project source files directly** during `agy-review`); **`agy` (Gemini, Rank 3)** scans read-only via `--mode plan` (`audit-agy`) and executes authorized fixes via `--mode auto` (`ask-agy -Mode write`). When `agy` runs on **`Gemini Carbon`**, it may return evidence-backed rebuttals against any unsafe/incorrect proposed change in `.ai-workflow/AGY_WORKER_OUT.md` (`agy-fix.json`) for **Claude**'s binding ruling before applying contested edits.

## Workflow (`MAX_ROUNDS = 3`, Stop Once `P0 = 0 & P1 = 0`)
1. **Read-Only Audit (`r = 1..3`, run `-Action init` once before `r = 1`)**:
   - **Windows PS 5.1 (`ai-flow.ps1`)**:
     ```powershell
     $af = "$env:USERPROFILE\.gemini\config\ai-flow.ps1"; if (!(Test-Path -LiteralPath $af)) { $af = "D:\ai-review-skills\scripts\ai-flow.ps1" }
     & $af -Action audit-agy -Round $r -Effort medium
     ```
   - **Standalone Bash** *(only if `ai-flow.ps1` is absent)*: Read and execute **Section 3** of `$env:USERPROFILE/.gemini/config/ai-flow-fallback.md` (or `D:/ai-review-skills/scripts/ai-flow-fallback.md`), which performs NUL-safe secret-filtered diffing, schema-enforced `agy --mode plan`, and JSON `status === "SUCCESS"` + `{ok:bool, items:array}` verification.
2. **Claude Ruling → Delegated `agy` Fix / Carbon Rebuttal → Claude Verification**:
   - If user requested `"review only"` / `"chỉ xem"`, report R1 findings without edits.
   - Otherwise **Claude** inspects surrounding code, stops immediately on `NO_CHANGES`, `ok == true`, or `0` valid `[P0]`/`[P1]`, or writes `.ai-workflow/FIX_PLAN.md` (instructing `agy` to apply unambiguous fixes and, if running on **`Gemini Carbon`**, return a 1-line code/test rebuttal in its output for any provably false or unsafe item instead of forcing a broken edit).
   - Delegate via `& $af -Action ask-agy -Mode write -Preset worker -TailFile .ai-workflow/FIX_PLAN.md` (or the JSON-validated `agy --mode auto` command in `ai-flow-fallback.md` Section 3, checking exit `0` and `status === "SUCCESS"`).
   - If `AGY_WORKER_OUT.md` contains a `Gemini Carbon` rebuttal, **Claude** makes the binding ruling (`REJECTED(proof)` in ledger or refined `FIX_PLAN.md`). **Claude** then inspects `git diff`, runs `& $af -Action verify -CommandLine "<cmd>"`, appends `FIXED(R$r)` / `REJECTED(proof)` via `ledger-append`, and re-audits (`-Effort low` on final check) while `r < 3`.

**Report**: (1) Stop status & rounds, (2) Claude rulings & `agy` fixes, (3) Carbon rebuttals / rejections, (4) Passing checks.
