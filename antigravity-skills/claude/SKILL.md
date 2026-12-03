---
name: claude
description: >-
  Delegate a task 100% to Claude Code CLI (`claude -p`) for end-to-end
  autonomous execution from prompt to final implementation and verification.
  Gemini (Antigravity) acts strictly as a zero-touch relay: attaches concise
  factual context from the current conversation alongside the user's verbatim
  prompt, never edits project files, never rewrites the user's request, and
  returns Claude's output directly. Use whenever the user asks for `claude`,
  "gọi claude", "nhờ claude", "call claude", "gọi claude làm hoàn toàn", or
  wants Claude Code to handle the entire task untouched by Gemini.
---

# Claude — Full End-to-End Delegation with Context (`claude`)

Hand off the **entire task** to the local **Claude Code CLI (`claude -p`)** so
Claude handles everything from planning and editing files to running
commands/tests and delivering the final result — while giving Claude the
relevant context from the current Antigravity conversation so it doesn't start
blind.

## Strict Zero-Touch Rule for Gemini (Non-Negotiable)

- **Gemini MUST NOT edit, create, or delete any project files** (before, during,
  or after calling Claude).
- **Gemini MUST NOT alter or rewrite the user's request** — always include the
  user's exact raw prompt verbatim.
- **Gemini MUST attach concise factual context** from the current conversation
  when relevant (prior messages, discussed files/paths, error logs, constraints,
  or decisions already agreed with the user). Keep it brief and objective; do
  **NOT** invent an implementation plan or take over architecture decisions.
- **Gemini MUST NOT run local fixes, review/override Claude's edits, or fall
  back to doing the task itself** if `claude` fails.

Gemini's sole job is:
1. Package concise conversation context (if any) + the user's verbatim prompt.
2. Pipe it to `claude -p` and wait for Claude to finish.
3. Relay Claude's final output and exit code back to the user cleanly.

## Invocation Command (Windows PowerShell)

Pass the context + verbatim prompt via a single-quoted PowerShell here-string
(`@'...'@`) piped to `claude -p` so quotes, backticks, `$variables`, and
multiline text are never corrupted by shell escaping:

```powershell
$prompt = @'
## Conversation Context (from Antigravity)
<Concise factual summary of relevant prior chat context, discussed files/errors/decisions — or "None (fresh task)." if no prior context>

## User Request (Verbatim)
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

1. **Single-shot delegation**: Invoke `claude -p` once with the context +
   verbatim prompt and let Claude run to completion (for long tasks, let the
   command run in the background and wait for completion rather than killing it
   early).
2. **Fail-fast on CLI errors**: If `claude` is not installed, unauthenticated,
   rate-limited, or exits with a non-zero error code:
   - Do **NOT** retry in a tight loop.
   - Do **NOT** touch any project files or attempt to finish the task as Gemini.
   - Report the exact CLI error/exit code and stop.
3. **Final Relay**: Present Claude's final summary/response directly to the
   user. Optionally mention `git status -s` only if the user explicitly asks
   for a change list.
