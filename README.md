# AI Review & Multi-Model Orchestration Skills

A collection of **11 custom Agent Skills** for **Google Antigravity** and **Claude Code** that orchestrate multiple models (**Gemini + Claude + Codex/GPT**) with adaptive DAG Wave routing, sharded review councils, Static-Prefix KV-cache prompts, zero-bloat CLI flags, and unattended overnight execution support.

## Workflow Overview

![AI Review & Multi-Model Orchestration Workflows](./assets/workflows.svg)

## Available Skills

| Skill | Runs On | Core Workflow | Best Used For |
|---|---|---|---|
| [`orchestrator`](./antigravity-skills/orchestrator/SKILL.md) | **Antigravity** | Adaptive master router (`native` / `eco` / `balanced` / `council`): runs pre-flight CLI checks, classifies complexity (**Tier S / M / L**), executes independent **Wave DAG** tasks in parallel (`run_workflow` branches / `--worktree`), and converges via `ISSUES_LEDGER.md`. | Hands-off routing that automatically picks the leanest workflow and model tier for any task. |
| [`max-optimize`](./antigravity-skills/max-optimize/SKILL.md) | **Antigravity** | 6-dimension perfection loop (**Sharded Cold-Eye Council** via `run_workflow` `parallel()` on multi-module targets → **Delta-Slice** follow-ups → **Monotonic Ratchet**) until `PERFECT_CONVERGED`. Supports cascading `M1 → M2 → M3` models or `100% Native` mode. | Pushing critical codebases, concurrent systems, algorithms, or RTL/embedded designs to zero-defect perfection. |
| [`gemini-claude-codex`](./antigravity-skills/gemini-claude-codex/SKILL.md) | **Antigravity** | Token-optimized tri-model overnight pipeline (**Gemini 4 Neon** + **0-tool Claude** `--tools ""` + **lean `gpt-6.2-sol`** `-c 'mcp_servers={}' --ephemeral`) with Tier-S Fast-Path, Wave milestones, Static-Prefix KV caching, and [`overnight-runner.ps1`](./antigravity-skills/gemini-claude-codex/scripts/overnight-runner.ps1) v2 (~70% Gemini → ~70% GPT fallback + stall guard). | Full end-to-end unattended/overnight project builds (pair with `/goal`). |
| [`claude-anti`](./antigravity-skills/claude-anti/SKILL.md) | **Antigravity** | Dual-model **Claude + Gemini** pipeline (no Codex): 0-tool Claude brain (`--tools ""`) + KV-cache-preserving `--exclude-dynamic-system-prompt-sections`, Tier-S Fast-Path, and continuous **Claude review ↔ Gemini rebuttal ↔ Claude ruling** tracked in `ISSUES_LEDGER.md`. | High-precision Claude architecture & review paired with Gemini execution without needing Codex. |
| [`claude-codex`](./antigravity-skills/claude-codex/SKILL.md) | **Antigravity** | Zero-touch Gemini orchestrator: lean **Claude** locks `CLAUDE_PLAN.md` → **Codex** (`--full-auto --ephemeral`) implements & verifies → **Parallel Phase 3 Dual Review** (`claude` + `codex review` running concurrently, ~50% faster) until both output `APPROVED_NO_ISSUES`. | Claude planning + Codex implementation + parallel Claude/Codex dual review without Gemini touching source files. |
| [`codex`](./antigravity-skills/codex/SKILL.md) | **Antigravity** | **Gemini** acts as Chief Brain, **Pre-Sliced Context Packer** (`stdin` slicing cuts Codex shell loops by 50%–75%), and Reviewer while **Codex** (`--full-auto --ephemeral`, optional `--worktree` Waves) handles heavy implementation and testing. | Offloading heavy coding & test runs to Codex while Gemini plans, slices context, and reviews. |
| [`claude`](./antigravity-skills/claude/SKILL.md) | **Antigravity** | 100% delegation to **Claude Code CLI (`claude -p`)** via `stdin` with KV-cache-preserving, zero-bloat flags (`--disable-slash-commands --strict-mcp-config --no-chrome --exclude-dynamic-system-prompt-sections`) and concise chat context relay. | Delegating an entire task directly to Claude with conversation context while keeping Gemini zero-touch. |
| [`codex-review`](./antigravity-skills/codex-review/SKILL.md) | **Antigravity** | Autonomous zero-nitpick `codex review` loop (`-c 'mcp_servers={}'`, Static-Prefix `stdin` prompts, and append-only `ISSUES_LEDGER.md`) fixing all valid `[P0]`/`[P1]`/`[P2]` issues until `APPROVED_NO_ISSUES`. | Fast, thorough single-model code review & polish with high KV-cache reuse. |
| [`claude-codex-review`](./antigravity-skills/claude-codex-review/SKILL.md) | **Antigravity** | Dual-reviewer pipeline launching **Claude + Codex in parallel** for the opening council scan, converging through lean Codex rounds + `ISSUES_LEDGER.md`, and closing with a final Claude regression gate. | Two-tier pre-merge / pre-release / pre-submission deep audit. |
| [`skill-update`](./antigravity-skills/skill-update/SKILL.md) | **Antigravity** | Full-stack maintenance workflow for adding, editing, renaming, or deleting skills: syncs global directories, updates `README.md`, `assets/workflows.svg`, `CHAT_CONTEXT.md`, and Web Profile (`D:\W3bPro5` SVGs + `index.html` + `script.js`), validates XML/JS syntax, and pushes both repos. | Keeping skills, diagrams, global installs, and the portfolio website 100% synchronized. |
| [`agy-review`](./claude-code-skills/agy-review/SKILL.md) | **Claude Code** | Reverse-direction review inside Claude Code invoking `agy -p --mode plan --disable-slash-commands --json-schema` with closed `stdin`, Static-Prefix ordering, and strict `[P0]`/`[P1]` anti-spam gates. | Coding primarily in Claude Code while getting structured, low-token cross-review from Antigravity. |

## Token-Economy Highlights (v2)

- **Zero-Bloat CLI Flags**: Strips unused built-in/MCP/skill/browser schemas (`claude --tools ""` / `--tools "Read,Grep,Glob"` + `--strict-mcp-config --disable-slash-commands --no-chrome --exclude-dynamic-system-prompt-sections`; `codex --ephemeral -c 'mcp_servers={}'`; `agy --disable-slash-commands --json-schema`).
- **Static-Prefix KV Caching (75%–90% Input Discount)**: Places invariant role schemas, locked specs, and append-only `ISSUES_LEDGER.md` at the top of `stdin` and puts round deltas at the very bottom so prefix caches never bust at line 1.
- **Parallel Councils & Subagent Firewall**: Uses `run_workflow` `parallel()` shards (`flash_lite` / `flash` / `inherit`) and parallel PowerShell jobs to halve review latency while keeping the main orchestrator context `< 40k` tokens.
- **Shell-Edge Log Compression**: Deduplicates raw compiler/test/simulation output to `< 40` summary lines before feeding any model.

## Directory Structure

```text
ai-review-skills/
├── README.md
├── CHAT_CONTEXT.md
├── assets/
│   └── workflows.svg
├── antigravity-skills/
│   ├── orchestrator/SKILL.md
│   ├── max-optimize/SKILL.md
│   ├── gemini-claude-codex/
│   │   ├── SKILL.md
│   │   └── scripts/overnight-runner.ps1
│   ├── claude-anti/SKILL.md
│   ├── claude-codex/SKILL.md
│   ├── codex/SKILL.md
│   ├── claude/SKILL.md
│   ├── codex-review/SKILL.md
│   ├── claude-codex-review/SKILL.md
│   └── skill-update/SKILL.md
└── claude-code-skills/
    └── agy-review/SKILL.md
```

## Quick Install (Windows PowerShell)

```powershell
# Install skills for Antigravity
Copy-Item -Recurse -Force ".\antigravity-skills\*" "$env:USERPROFILE\.gemini\config\skills\"

# Install skill for Claude Code
Copy-Item -Recurse -Force ".\claude-code-skills\*" "$env:USERPROFILE\.claude\skills\"
```

## CLI Prerequisites

- **Antigravity CLI (`agy`)**: `irm https://antigravity.google/cli/install.ps1 | iex`
- **Codex CLI (`codex`)**: installed and authenticated (`codex review --help`)
- **Claude Code CLI (`claude`)**: installed and authenticated (`claude --help`)

## Quick Usage

- In **Antigravity**:
  - *`/orchestrator <task>`* or *"điều phối tối ưu: `<yêu cầu>`"* (`[optional: native | eco | balanced | council]`)
  - *"Run `max-optimize` `[optional: claude codex gemini]` on `<target>`"* (or *"chạy tối ưu tuyệt đối `<target>`"*)
  - *`/goal run gemini-claude-codex to build: <project description>`*
  - *`/goal run claude-anti to build: <project description>`*
  - *"Run `claude-codex` to build: `<project/task description>`"* (or *"gọi claude codex `<yêu cầu>`"*)
  - *"Run `codex` to build: `<project/task description>`"* (or *"gọi codex `<yêu cầu>`"*)
  - *"Call `claude`: `<your exact task for Claude>`"* (or *"gọi claude `<yêu cầu>`"*)
  - *"Run `codex-review` on the current uncommitted changes."*
  - *"Run `claude-codex-review` against the `main` branch."*
  - *"Run `skill-update` to `<add/edit/rename/delete a skill>`"*
- In **Claude Code**:
  - `/agy-review` or *"run `agy-review` and auto-fix the findings"*
