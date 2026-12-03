---
name: claude
description: >-
  Delegate a task 100% to Claude Code CLI (`claude -p`) for end-to-end
  autonomous execution from raw prompt to final implementation and verification.
  Gemini (Antigravity) acts strictly as a zero-touch relay: forwards the user's
  prompt verbatim to Claude, never edits project files, never rewrites the plan,
  and returns Claude's output directly. Use whenever the user asks for `claude`,
  "gọi claude", "nhờ claude", "call claude", "gọi claude làm hoàn toàn", or
  wants Claude Code to handle the entire task untouched by Gemini.
---

# Claude — Full End-to-End Delegation (`claude`)

Hand off the **entire task** to the local **Claude Code CLI (`claude -p`)** so
Claude handles everything from interpreting the raw prompt to planning,
editing files, running commands/tests, and delivering the final result.

## Strict Zero-Touch Rule for Gemini (Non-Negotiable)

- **Gemini MUST NOT edit, create, or delete any project files** (before, during,
  or after calling Claude).
- **Gemini MUST NOT rewrite, summarize, or pre-digest the user's prompt** —
  pass the user's exact request verbatim to Claude.
- **Gemini MUST NOT inspect the codebase, write plans, run local fixes, or
  "help out"** if Claude hits an issue.
- **Gemini MUST NOT fall back to doing the task itself** if `claude` fails.

Gemini's sole job is:
1. Forward the user's prompt verbatim to `claude -p`.
2. Wait for Claude to finish.
3. Relay Claude's final output and exit code back to the user cleanly.

## Invocation Command (Windows PowerShell)

Pass the prompt via a single-quoted PowerShell here-string (`@'...'@`) piped to
`claude -p` so quotes, backticks, `$variables`, and multiline text are never
corrupted by shell escaping:

```powershell
$prompt = @'
<USER_RAW_PROMPT_VERBATIM>
'@
$prompt | claude -p --permission-mode bypassPermissions --no-session-persistence
```

### Optional Modes (Only If User Explicitly Requests)
- **Keep session history** (for later `claude --resume`): omit
  `--no-session-persistence`.
- **Safer permission mode**: if the user explicitly asks to restrict shell/write
  permissions, replace `bypassPermissions` with `acceptEdits` or `auto` (or
  `plan` for read-only). Default is `bypassPermissions` so Claude can complete
  edits and run build/test commands end-to-end without hanging on interactive
  prompts.

## Execution & Guardrails

1. **Single-shot delegation**: Invoke `claude -p` once with the full verbatim
   prompt and let Claude run to completion (for long tasks, let the command run
   in the background and wait for completion rather than killing it early).
2. **Fail-fast on CLI errors**: If `claude` is not installed, unauthenticated,
   rate-limited, or exits with a non-zero error code:
   - Do **NOT** retry in a tight loop.
   - Do **NOT** touch any project files or attempt to finish the task as Gemini.
   - Report the exact CLI error/exit code and stop.
3. **Final Relay**: Present Claude's final summary/response directly to the
   user. Optionally mention `git status -s` only if the user explicitly asks
   for a change list.
