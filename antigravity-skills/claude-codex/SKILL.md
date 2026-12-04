---
name: claude-codex
description: >-
  Run a fully autonomous, token-optimized dual-model build & review pipeline
  where Gemini acts strictly as a zero-touch orchestrator/context relay (never
  editing project code): (1) 0-tool/lean Claude CLI (`claude -p`) writes the
  execution plan, (2) lean Codex CLI (`codex exec --full-auto --ephemeral`)
  implements and verifies, and (3) Claude + Codex run IN PARALLEL during Phase 3
  dual review with Static-Prefix KV-cache prompts and `ISSUES_LEDGER.md` until
  both approve. Use when the user asks for `claude-codex` or "gọi claude codex".
---

# Claude Plans → Codex Builds → Parallel Claude + Codex Review (`claude-codex`) v2

Orchestrate **Claude CLI** (Chief Planner & Lead Reviewer) and **Codex CLI**
(Primary Implementer & Independent Reviewer) at **~50% lower review latency**
and **minimal token burn**. **Gemini (Antigravity — YOU)** is strictly a
**zero-touch orchestrator and context slicer** — Gemini NEVER edits project
source files.

## Strict Role Boundaries & Lean CLI Profiles

1. **Gemini (YOU) — ZERO-TOUCH ORCHESTRATOR, CONTEXT SLICER & LEDGER KEEPER**
   - Packages conversation context + verbatim user prompt, slices relevant file
     maps/diffs into `.ai-workflow/`, launches parallel review jobs, maintains
     `ISSUES_LEDGER.md`, and **NEVER** edits/creates/deletes project code.
2. **Claude (`claude -p`) — CHIEF PLANNER & LEAD REVIEWER**
   - **Phase 1 Planner (`0-Tool` when `PROJECT_SUMMARY.md` is sufficient, or `--tools "Read,Grep,Glob"` if targeted line reads are needed)**:
     ```powershell
     $prompt | claude -p --permission-mode plan --tools "Read,Grep,Glob" --disable-slash-commands --strict-mcp-config --no-chrome --exclude-dynamic-system-prompt-sections --no-session-persistence --effort medium
     ```
3. **Codex (`codex`) — LEAN SCOUT (`low`), IMPLEMENTER (`medium`) & REVIEWER (`medium`)**
   - Always pass `-c 'mcp_servers={}'` (and `--ephemeral` on `codex exec`) and
     pipe prompts via `stdin` (`-`) so PowerShell 5.1 never mangles quotes or
     loads unused global MCP schemas.

## Workflow State & KV-Cache Ordering (`.ai-workflow/`)

- Add `.ai-workflow/` to `.git/info/exclude` inside git repos.
- Maintain `.ai-workflow/STATE.md` and append-only `.ai-workflow/ISSUES_LEDGER.md`.
- **Static-Prefix First Law**: Always place `[Static Role Rules] -> [CONTEXT_AND_PROMPT.md] -> [CLAUDE_PLAN.md] -> [ISSUES_LEDGER.md]`
  at the top of `stdin` and round-specific diffs/reports at the bottom.

---

## End-to-End Autonomous Workflow

### Phase 0: Context Relay & Pre-Sliced Repo Digest
1. Write `.ai-workflow/CONTEXT_AND_PROMPT.md` (`## Conversation Context` +
   `## User Request (Verbatim)`).
2. For non-empty repos, generate `< 200`-line `.ai-workflow/PROJECT_SUMMARY.md`
   via `low`-effort Codex scout:
   ```powershell
   $scoutPrompt | codex exec -s read-only --ephemeral -c 'mcp_servers={}' -c 'model_reasoning_effort="low"' -o .ai-workflow/PROJECT_SUMMARY.md -
   ```
   *(Skip this step on small 1–2 file tasks by slicing the target files directly
   into `PROJECT_SUMMARY.md` at 0 CLI token cost).*

### Phase 1: Claude Locks `.ai-workflow/CLAUDE_PLAN.md`
Pipe `[Static Planner Rules] + [CONTEXT_AND_PROMPT.md] + [PROJECT_SUMMARY.md]`
via `@'...'@` to `claude -p` (`--tools ""` if summary already includes target
code, else `--tools "Read,Grep,Glob"`) → save `.ai-workflow/CLAUDE_PLAN.md`
(exact requirements, file/interface contracts, edge cases, `DO-NOTs`, ordered
steps, and exact verification commands).

### Phase 2: Codex Implements & Verifies (`--full-auto --ephemeral`)
Pipe `[CLAUDE_PLAN.md] + [CONTEXT_AND_PROMPT.md]` via `stdin`:
```powershell
$implPrompt | codex exec --full-auto --ephemeral -c 'mcp_servers={}' -c 'model_reasoning_effort="medium"' -o .ai-workflow/CODEX_IMPL_REPORT.md -
```

### Phase 3: Parallel Claude + Codex Dual Review & Fix Loop (`MAX_REVIEW_ROUNDS = 6`)

Loop (`round = 1..6`) continuously without asking the user:

1. **Run Claude Lead Review AND Codex Review Concurrently (~50% Faster)**:
   Write the Static-Prefix review payload to `.ai-workflow/REVIEW_INPUT.md`
   (`[Static Reviewer Rules] + [CLAUDE_PLAN.md] + [ISSUES_LEDGER.md] + [CODEX_IMPL_REPORT.md + Round k Delta]`)
   and run both read-only reviewers in parallel PowerShell background jobs
   (closing/piping `stdin` cleanly):
   ```powershell
   $claudeJob = Start-Job -ScriptBlock {
     param($dir) Set-Location $dir
     Get-Content -Raw ".ai-workflow/REVIEW_INPUT.md" -Encoding UTF8 |
       claude -p --permission-mode plan --tools "Read,Grep,Glob" --disable-slash-commands --strict-mcp-config --no-chrome --exclude-dynamic-system-prompt-sections --no-session-persistence --effort medium |
       Set-Content ".ai-workflow/CLAUDE_REVIEW.md" -Encoding UTF8
   } -ArgumentList $PWD.Path

   $codexJob = Start-Job -ScriptBlock {
     param($dir) Set-Location $dir
     Get-Content -Raw ".ai-workflow/REVIEW_INPUT.md" -Encoding UTF8 |
       codex review -c 'mcp_servers={}' -c 'model_reasoning_effort="medium"' --uncommitted - |
       Set-Content ".ai-workflow/CODEX_REVIEW.md" -Encoding UTF8
   } -ArgumentList $PWD.Path

   Wait-Job $claudeJob, $codexJob | Out-Null
   Receive-Job $claudeJob; Receive-Job $codexJob
   Remove-Job $claudeJob, $codexJob
   ```
2. **Convergence Check & Ledger Update**:
   - If **BOTH** `CLAUDE_REVIEW.md` and `CODEX_REVIEW.md` output
     `APPROVED_NO_ISSUES` with zero open findings → mark `PROJECT_COMPLETE` in
     `STATE.md` and deliver the final report!
   - Otherwise, deduplicate findings into `.ai-workflow/ISSUES_LEDGER.md`.
3. **Codex Batch Fix & Re-Verify**:
   Pipe Static-Prefix + `ISSUES_LEDGER.md` + `CLAUDE_REVIEW.md` + `CODEX_REVIEW.md`
   to `codex exec --full-auto --ephemeral -c 'mcp_servers={}' -c 'model_reasoning_effort="medium"' -o .ai-workflow/CODEX_IMPL_REPORT.md -`,
   increment `round`, and repeat Step 1.

---

## Guardrails

- **Zero-touch & fail-fast**: Gemini never touches project source files; on CLI
  auth/quota/rate-limit failure or `A → B → A` deadlock, save `STATE.md` and
  report immediately.
