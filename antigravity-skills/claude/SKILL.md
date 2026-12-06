---
name: claude
description: >-
  Zero-touch 100% delegation to Claude Code CLI (`claude -p`; Gemini relays
  context only, never touches files). Use for `claude`, "gọi claude", "nhờ
  claude", "call claude", "gọi claude làm hoàn toàn"; not `claude-anti` or
  `claude-codex`.
---

# Claude v4 — Explicit Single-Worker Delegation (`claude`)

## 1. Role Contract (Single-Worker Delegation to `Claude`)
- **Claude (`delegate-claude`, Sole Delegated Worker)**: Owns 100% of analysis, source edits, and verification in `$ProjectDir`.
- **Gemini (Zero-Touch Relay)**: Do NOT edit/create/delete any file or `.ai-workflow/` inside `$ProjectDir` (`delegate-claude` stages relay I/O strictly in `$env:TEMP` and cleans up in `finally`). Pass `< 60` lines of factual `-Context` alongside `<USER_RAW_PROMPT_VERBATIM>` unaltered. Fail-fast on CLI auth/quota/exit error (never implement as Gemini).

## 2. 1-Turn Invocation (PS 5.1 UTF-8 No-BOM + 90% KV Cache)
```powershell
$af = "$env:USERPROFILE\.gemini\config\ai-flow.ps1"; if (!(Test-Path -LiteralPath $af)) { $af = "D:\ai-review-skills\scripts\ai-flow.ps1" }
& $af -Action delegate-claude -Effort medium -Context '<concise_prior_context_or_None>' -Prompt @'
<USER_RAW_PROMPT_VERBATIM>
'@
```
*(Fallback: `ai-flow-fallback.md`; scale `-Effort low|medium|high`; add `-AllowMcp` ONLY if MCP tools are requested; add `-KeepSession` ONLY if session persistence on disk is requested).* Return Claude's output directly.
