# Standalone CLI Fallbacks (Load ONLY if `ai-flow.ps1` is absent)

All commands below are Windows PowerShell 5.1 safe (`cmd --% /d /s /c` bypasses PS quote/brace parsing and UTF-16LE `>` redirection). Write `in.md` via `[System.IO.File]::WriteAllText($p, $s, [System.Text.UTF8Encoding]::new($false))`.

## 1. Claude CLI (`claude.exe`)
- **Pure-Brain (`0-tool`, run from `C:\Users\Public\ai-flow-clean-cwd` ONLY when 100% of target files are untruncated in `in.md`)**:
  ```powershell
  cmd --% /d /s /c ""claude.exe" -p --tools="" --disable-slash-commands --strict-mcp-config --no-chrome --exclude-dynamic-system-prompt-sections --no-session-persistence --effort medium < in.md > out.md 2> err.log"
  ```
- **Scoped Read-Only Reviewer (run in `$ProjectDir` when full-file reads or callers outside slice/diff are needed)**:
  ```powershell
  cmd --% /d /s /c ""claude.exe" -p --permission-mode plan --tools="Read,Grep,Glob" --disable-slash-commands --strict-mcp-config --no-chrome --exclude-dynamic-system-prompt-sections --no-session-persistence --effort medium < in.md > out.md 2> err.log"
  ```
- **Zero-Touch Delegated Writer (stage `in.md`/`out.md`/`err.log` strictly in `$env:TEMP` and remove in `finally`)**:
  ```powershell
  cmd /d /s /c "`"claude.exe`" -p --permission-mode bypassPermissions --disable-slash-commands --strict-mcp-config --no-chrome --exclude-dynamic-system-prompt-sections --no-session-persistence --effort medium < `"$tmpIn`" > `"$tmpOut`" 2> `"$tmpErr`""
  ```

## 2. Codex CLI (`codex.exe`, never `--full-auto` or `codex review <scope> -`)
- **Read-Only Audit / Scout**:
  ```powershell
  cmd --% /d /s /c ""codex.exe" exec -s read-only --ephemeral -c "mcp_servers={}" -c "plugins={}" -c "notify=[]" --disable plugins --disable apps --disable browser_use --disable computer_use --disable image_generation -c "model_reasoning_effort='medium'" -o out.md - < in.md > stdout.log 2> err.log"
  ```
- **Workspace Writer**:
  ```powershell
  cmd --% /d /s /c ""codex.exe" exec -s workspace-write -c "approval_policy='never'" --ephemeral -c "mcp_servers={}" -c "plugins={}" -c "notify=[]" --disable plugins --disable apps --disable browser_use --disable computer_use --disable image_generation -c "model_reasoning_effort='medium'" -o out.md - < in.md > stdout.log 2> err.log"
  ```

## 3. Antigravity Headless CLI (`agy`, Bash / Cross-Platform)
```bash
AGY_BIN=$(command -v agy || echo "$LOCALAPPDATA/agy/bin/agy.exe"); mkdir -p .ai-workflow
EXCL=$(git rev-parse --git-path info/exclude 2>/dev/null); [ -n "$EXCL" ] && { mkdir -p "$(dirname "$EXCL")"; grep -qxF '.ai-workflow/' "$EXCL" 2>/dev/null || echo '.ai-workflow/' >> "$EXCL"; }
BASE=$(git rev-parse --verify HEAD 2>/dev/null || echo 4b825dc642cb6eb9a060e54bf8d69288fbee4904)
SEC_SPEC=(-- . ':(exclude).ai-workflow' ':(exclude,icase,glob)**/.env' ':(exclude,icase,glob)**/.env.*' ':(exclude,icase,glob)**/*.pem' ':(exclude,icase,glob)**/*.key' ':(exclude,icase,glob)**/*.pfx' ':(exclude,icase,glob)**/*.p12')
UNTRACKED=$(git ls-files --others --exclude-standard 2>/dev/null | grep -Eiv '(^|/)\.ai-workflow/|(^|/)\.env(\..+)?$|\.(pem|key|pfx|p12)$' | head -n 30 | while IFS= read -r f; do git diff --no-index /dev/null "$f" 2>/dev/null || true; done)
DIFF="$(git diff "$BASE" "${SEC_SPEC[@]}" 2>/dev/null)${UNTRACKED:+$'\n'$UNTRACKED}"; [ -n "$DIFF" ] || DIFF=$(git diff origin/main...HEAD "${SEC_SPEC[@]}" 2>/dev/null)
[ -n "$DIFF" ] || { echo "NO_CHANGES"; exit 0; }
{ printf '%s\n\n' "Read-only review of the diff below (inspect surrounding callers only if needed; NEVER edit files). Respect FIXED/REJECTED ledger items."; [ -f .ai-workflow/ISSUES_LEDGER.md ] && cat .ai-workflow/ISSUES_LEDGER.md && echo; printf '%s\n' "$DIFF"; } > .ai-workflow/AGY_IN.md
printf '%s' '{"type":"object","properties":{"ok":{"type":"boolean"},"items":{"type":"array","items":{"type":"object","properties":{"id":{"type":"string"},"s":{"type":"string","enum":["P0","P1","P2"]},"f":{"type":"string"},"w":{"type":"string"},"x":{"type":"string"}},"required":["id","s","f","w","x"],"additionalProperties":false}}},"required":["ok","items"],"additionalProperties":false}' > .ai-workflow/strict-schema.json
grep -q '[^[:space:]]' .ai-workflow/AGY_IN.md && "$AGY_BIN" --mode plan --disable-slash-commands --effort medium --output-format json --json-schema .ai-workflow/strict-schema.json < .ai-workflow/AGY_IN.md > .ai-workflow/agy-raw.json 2> .ai-workflow/agy.err
grep -q '"status"[[:space:]]*:[[:space:]]*"SUCCESS"' .ai-workflow/agy-raw.json || { cat .ai-workflow/agy.err >&2; exit 1; }
# Read findings from .structured_output.{ok, items}
```
