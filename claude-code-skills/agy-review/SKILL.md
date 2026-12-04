---
name: agy-review
description: >-
  Run an autonomous, token-lean, anti-spam code review and fix loop inside Claude
  Code using the Antigravity CLI (`agy`) strictly as a read-only external
  reviewer. Uses `--disable-slash-commands`, closed `stdin`, optional
  `--json-schema` structured findings, Static-Prefix prompt ordering, and strict
  severity/oscillation gates. Use when the user asks to run Antigravity review,
  `agy review`, or auto-review and fix changes with `agy`.
---

# Antigravity (`agy`) Lean Auto-Review & Fix Loop v2 (`agy-review`)

Use the local Antigravity CLI (`agy`) strictly as a **token-lean, read-only
external reviewer** via `agy -p --mode plan --disable-slash-commands`. You
(Claude Code) own all code inspection, trade-off decisions, edits, and local
verification. Never invoke `agy` with `--mode auto`, `--mode accept-edits`, or
`--dangerously-skip-permissions`.

## Defaults & Anti-Spam Token Rules (Mandatory)

1. **Scope auto-detection**: Uncommitted changes if `git status --porcelain` is
   non-empty; `--base` branch (`<branch>...HEAD`) or `<SHA>` if specified;
   `<default-branch>...HEAD` if clean and ahead; stop immediately if diff is empty.
2. **Hard cap**: `MAX_ROUNDS = 3` (unless user explicitly overrides).
3. **Zero skill/prompt bloat & closed `stdin`**: Always pass
   `--disable-slash-commands` (prevents injecting ~40 skill/plugin descriptions
   into `agy`'s context) and close `stdin` (`< /dev/null` in bash or `$null |` in
   PowerShell) so headless `agy -p` never hangs.
4. **Structured JSON output (`--json-schema`)**: Request compact JSON findings so
   `agy` emits zero conversational filler into Claude Code's context window.
5. **Static-Prefix First**: Keep static instructions + append-only ledger at the
   top of the prompt and put the Round `k` delta at the very end for KV-cache hits.
6. **Batch edits + local gate + severity stop**: Fix all accepted `[P0]`/`[P1]`
   issues in one batch, run local checks *before* Round `2+`, and **STOP
   immediately** once `0` valid `[P0]` and `0` valid `[P1]` issues remain (never
   burn a round for `[P2]` nits alone, zero diff, or `A → B → A` oscillation).

## End-to-End Workflow

### Step 0: Pre-Flight
Confirm git repo, non-empty diff, and locate `agy` (`command -v agy` or
`"$LOCALAPPDATA/agy/bin/agy.exe"` on Windows).

### Step 1: Call Headless Read-Only `agy` (Compact Structured Output)

```bash
AGY_BIN=$(command -v agy || echo "$LOCALAPPDATA/agy/bin/agy.exe")
SCHEMA='{"type":"object","properties":{"status":{"type":"string","enum":["NO_MAJOR_ISSUES","ISSUES_FOUND"]},"findings":{"type":"array","items":{"type":"object","properties":{"severity":{"type":"string","enum":["P0","P1","P2"]},"file":{"type":"string"},"line":{"type":"integer"},"issue":{"type":"string"},"fix":{"type":"string"}},"required":["severity","file","issue","fix"]}}},"required":["status","findings"]}'

"$AGY_BIN" -p --mode plan --disable-slash-commands --effort medium --json-schema "$SCHEMA" \
  "Read-only code review of <SCOPE_DESCRIPTION> (inspect git diff/status and cited callers only; do NOT edit files). Report only real [P0] critical/security/bug, [P1] logic/edge-case/perf, or [P2] minor issues. Prior resolved/rejected ledger: <LEDGER_SUMMARY>. Round delta: <ROUND_DELTA>." < /dev/null
```
*(Use `--effort low` on final follow-up rounds when verifying straightforward fixes).*

### Step 2: Critical Triage, Batch Fix & Stop Check
1. Inspect real code around each finding: accept valid `[P0]`/`[P1]` (and
   zero-risk `[P2]` in already-touched files); reject false positives with a
   1-line rationale in `LEDGER_SUMMARY`.
2. Stop immediately if `status == "NO_MAJOR_ISSUES"`, zero valid `[P0]`/`[P1]`
   remain, or findings repeat rejected items.
3. Apply accepted fixes in one batch, verify local build/tests/lint pass, and
   repeat **Step 1** if `round < MAX_ROUNDS`.

## Final Report Format
Summarize: (1) Stop status & round count, (2) Fixes applied per round,
(3) Rejected/deferred items with brief rationale, and (4) Passing local checks.
