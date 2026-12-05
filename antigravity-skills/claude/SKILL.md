---
name: claude
description: >-
  Zero-touch 100% delegation to Claude Code CLI (`claude -p`; Gemini relays
  context only and never touches project files). Use for `claude`, "gọi claude",
  "nhờ claude", "call claude", "gọi claude làm hoàn toàn"; not `claude-anti` or
  `claude-codex`.
---

# Claude v3 — Zero-Touch Delegation (`claude`)

## 1. Strict Zero-Touch Rules
- **Never touch `$ProjectDir`**: Do NOT edit/create/delete any file or `.ai-workflow/` inside `$ProjectDir`; stage temp I/O strictly in `$env:TEMP` and delete in `finally`.
- **Verbatim Relay**: Prepend `< 60` lines of factual `## Conversation Context` before `<USER_RAW_PROMPT_VERBATIM>` unaltered.
- **No Silent Fallback**: On CLI auth/quota/exit error, never retry in a loop and never implement as Gemini — report the exact error and stop.

## 2. Invocation (Windows PowerShell 5.1 — UTF-8 No-BOM & 90% KV Cache)
```powershell
$u8 = [System.Text.UTF8Encoding]::new($false)
$tmpIn = Join-Path $env:TEMP "claude-in-$PID.md"
$payload = @'
## Conversation Context (from Antigravity)
<Concise factual summary of prior decisions, paths, or errors — or "None (fresh task).">

## User Request (Verbatim)
<USER_RAW_PROMPT_VERBATIM>
'@
try {
  [System.IO.File]::WriteAllText($tmpIn, $payload, $u8)
  $af = if (Test-Path -LiteralPath "$env:USERPROFILE\.gemini\config\ai-flow.ps1") { "$env:USERPROFILE\.gemini\config\ai-flow.ps1" } else { "D:\ai-review-skills\scripts\ai-flow.ps1" }
  if (Test-Path -LiteralPath $af) {
    & $af -Action ask-claude -Profile write -ZeroTouchTemp -Effort medium -InFile $tmpIn
  } else {
    $o = Join-Path $env:TEMP "claude-out-$PID.md"; $e = Join-Path $env:TEMP "claude-err-$PID.log"
    cmd /d /s /c "`"claude.exe`" -p --permission-mode bypassPermissions --disable-slash-commands --strict-mcp-config --no-chrome --exclude-dynamic-system-prompt-sections --no-session-persistence --effort medium < `"$tmpIn`" > `"$o`" 2> `"$e`""
    if ($LASTEXITCODE -ne 0) { throw [System.IO.File]::ReadAllText($e, $u8) }
    [System.IO.File]::ReadAllText($o, $u8)
    Remove-Item -LiteralPath $o, $e -Force -ErrorAction SilentlyContinue
  }
} finally {
  Remove-Item -LiteralPath $tmpIn -Force -ErrorAction SilentlyContinue
}
```
- **Flags**: `-Effort low|medium|high`; add `-AllowMcp` ONLY if the user explicitly requests MCP tools; add `-KeepSession` ONLY if `--resume` is requested. Return Claude's output directly.
