---
name: claude
description: >-
  Delegate a task 100% to Claude Code CLI (`claude -p`) for end-to-end
  autonomous execution with zero-bloat KV-cache-friendly flags. Gemini acts
  strictly as a zero-touch relay: attaches concise factual conversation context
  alongside the user's verbatim prompt via `stdin`, strips unused system/MCP
  overhead, never edits project files, and returns Claude's output directly. Use
  whenever the user asks for `claude`, "gọi claude", "nhờ claude", "call claude",
  or "gọi claude làm hoàn toàn".
---

# Claude v2 — Lean Zero-Touch End-to-End Delegation (`claude`)

Hand off the **entire task** to **Claude Code CLI (`claude -p`)** with relevant
Antigravity conversation context and **KV-cache-preserving, zero-bloat flags** so
Claude executes end-to-end without wasting tokens on unused system/MCP schemas.

## Strict Zero-Touch Rule for Gemini (Non-Negotiable)

- **Gemini MUST NOT edit, create, or delete any project files** (before, during,
  or after calling Claude).
- **Gemini MUST NOT alter or rewrite the user's request** — include the exact
  raw prompt verbatim.
- **Gemini MUST attach concise factual context** (`< 80` lines) from the current
  conversation when relevant (prior decisions, exact file paths, condensed error
  excerpts — never dump multi-hundred-line raw logs).
- **Gemini MUST NOT fall back to doing the task itself** if `claude` fails.

## Invocation Command (Windows PowerShell 5.1 — Token-Lean & Escape-Safe)

Place static context before the request via single-quoted here-string `@'...'@`
piped to `claude -p`, using `--exclude-dynamic-system-prompt-sections` (preserves
Anthropic's 90% KV cache across multi-turn internal edits), `--disable-slash-commands`,
`--no-chrome`, and `--strict-mcp-config` (omit `--strict-mcp-config` ONLY when
the user's prompt explicitly asks Claude to use an external MCP server):

```powershell
$prompt = @'
## Conversation Context (from Antigravity)
<Concise factual summary of relevant prior chat context, files, or errors — or "None (fresh task).">

## User Request (Verbatim)
<USER_RAW_PROMPT_VERBATIM>
'@
$prompt | claude -p --permission-mode bypassPermissions --disable-slash-commands --strict-mcp-config --no-chrome --exclude-dynamic-system-prompt-sections --no-session-persistence --effort medium
```

### Adaptive Effort & Optional Flags
- **Effort scaling (`--effort`)**: Use `low` for trivial mechanical edits/docs,
  `medium` (default) for standard coding/debugging, or `high` when the user
  requests deep architectural/concurrency root-cause work.
- **Keep session history** (for later `claude --resume`): omit
  `--no-session-persistence` only if requested.
- **Restricted permissions**: replace `bypassPermissions` with `acceptEdits`,
  `auto`, or `plan` only if the user explicitly requests restricted execution.

## Guardrails

1. **Single-shot delegation**: Run to completion (allow background execution for
   long builds/tests; do not kill early).
2. **Fail-fast**: On missing binary, auth error, quota/rate limit, or non-zero
   exit, do **NOT** retry in a tight loop and do **NOT** edit files as Gemini —
   report the exact error and stop.
3. **Final Relay**: Return Claude's final response directly to the user.
