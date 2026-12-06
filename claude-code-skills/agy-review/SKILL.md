---
name: agy-review
description: >-
  Read-only Antigravity CLI (`agy --mode plan`) code review & fix loop inside
  Claude Code. Use for Antigravity review, `agy review`, or auto-review and fix
  changes with `agy`; not inside Antigravity IDE.
---

# Antigravity (`agy`) Lean Review Loop v4 (`agy-review`)

Use `agy` strictly read-only (`--mode plan --disable-slash-commands`); **Claude Code** owns all edits & checks (never pass `--mode auto`, `--mode accept-edits`, or `--dangerously-skip-permissions`).

## Workflow (`MAX_ROUNDS = 3`, Stop Once `P0 = 0 & P1 = 0`)
1. **Invoke `agy` (`r = 1..3`)**:
   - **Windows PS 5.1 (`ai-flow.ps1`)**:
     ```powershell
     $af = "$env:USERPROFILE\.gemini\config\ai-flow.ps1"; if (!(Test-Path -LiteralPath $af)) { $af = "D:\ai-review-skills\scripts\ai-flow.ps1" }
     & $af -Action audit-agy -Round $r -Effort medium
     ```
   - **Standalone Bash** *(flags before `-p` or omit `-p` on `stdin`; guard non-empty diff & `"status": "SUCCESS"`; read `.structured_output`)*:
     ```bash
     AGY_BIN=$(command -v agy || echo "$LOCALAPPDATA/agy/bin/agy.exe"); mkdir -p .ai-workflow
     EXCL=$(git rev-parse --git-path info/exclude 2>/dev/null); [ -n "$EXCL" ] && { mkdir -p "$(dirname "$EXCL")"; grep -qxF '.ai-workflow/' "$EXCL" 2>/dev/null || echo '.ai-workflow/' >> "$EXCL"; }
     BASE=$(git rev-parse --verify HEAD 2>/dev/null || echo 4b825dc642cb6eb9a060e54bf8d69288fbee4904)
     SEC_SPEC=(-- . ':(exclude).ai-workflow' ':(exclude,icase,glob)**/.env' ':(exclude,icase,glob)**/.env.*' ':(exclude,icase,glob)**/*.pem' ':(exclude,icase,glob)**/*.key' ':(exclude,icase,glob)**/*.pfx' ':(exclude,icase,glob)**/*.p12')
     UNTRACKED=$(git ls-files --others --exclude-standard 2>/dev/null | grep -Eiv '(^|/)\.ai-workflow/|(^|/)\.env(\..+)?$|\.(pem|key|pfx|p12)$' | head -n 30 | while IFS= read -r f; do git diff --no-index /dev/null "$f" 2>/dev/null || true; done)
     DIFF="$(git diff "$BASE" "${SEC_SPEC[@]}" 2>/dev/null)${UNTRACKED:+$'\n'$UNTRACKED}"; [ -n "$DIFF" ] || DIFF=$(git diff origin/main...HEAD "${SEC_SPEC[@]}" 2>/dev/null); [ -n "$DIFF" ] || { echo "NO_CHANGES"; exit 0; }
     { printf '%s\n\n' "Read-only code review (NEVER edit files). Respect FIXED/REJECTED ledger items."; [ -f .ai-workflow/ISSUES_LEDGER.md ] && cat .ai-workflow/ISSUES_LEDGER.md && echo; printf '%s\n' "$DIFF"; } > .ai-workflow/AGY_IN.md
     printf '%s' '{"type":"object","properties":{"ok":{"type":"boolean"},"items":{"type":"array","items":{"type":"object","properties":{"id":{"type":"string"},"s":{"type":"string","enum":["P0","P1","P2"]},"f":{"type":"string"},"w":{"type":"string"},"x":{"type":"string"}},"required":["id","s","f","w","x"],"additionalProperties":false}}},"required":["ok","items"],"additionalProperties":false}' > .ai-workflow/strict-schema.json
     grep -q '[^[:space:]]' .ai-workflow/AGY_IN.md && "$AGY_BIN" --mode plan --disable-slash-commands --effort medium --output-format json --json-schema .ai-workflow/strict-schema.json < .ai-workflow/AGY_IN.md > .ai-workflow/agy-raw.json 2> .ai-workflow/agy.err
     grep -q '"status"[[:space:]]*:[[:space:]]*"SUCCESS"' .ai-workflow/agy-raw.json || { cat .ai-workflow/agy.err >&2; exit 1; }
     ```
2. **Triage & Stop Gate**: If user requested `"review only"` / `"chỉ xem"`, report R1 findings without editing. Otherwise inspect surrounding code; stop immediately on `NO_CHANGES`, `ok == true`, `0` valid `[P0]`/`[P1]`, or repeated rejected items (`--effort low` on final check). Batch-fix valid `[P0]`/`[P1]` (+ safe `[P2]` in touched files), append to `.ai-workflow/ISSUES_LEDGER.md`, verify build/tests/lint pass, and repeat while `r < 3`.

**Report**: (1) Stop status & rounds, (2) Fixes applied, (3) Rejections, (4) Passing checks.
