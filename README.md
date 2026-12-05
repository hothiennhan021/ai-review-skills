# AI Review & Multi-Model Orchestration Skills (v3)

A suite of **11 custom Agent Skills** for **Google Antigravity** and **Claude Code** powered by [`scripts/ai-flow.ps1`](./scripts/ai-flow.ps1) — a deterministic **0-token PowerShell engine** providing Clean-CWD 90% KV caching, plugin-stripped native CLI execution, `< 40 ms` secret-safe warm Git snapshots, inter-round 1-hop caller slicing, dirty-safe detached worktree Waves, and unattended overnight execution.

## Workflow Overview

![AI Review & Multi-Model Orchestration Workflows](./assets/workflows.svg)

## Available Skills

| Skill | Runs On | Core Workflow | Best Used For |
|---|---|---|---|
| [`orchestrator`](./antigravity-skills/orchestrator/SKILL.md) | **Antigravity** | Adaptive master router (`native` / `eco` / `balanced` / `council`): classifies complexity (**Tier S / M / L**), locks 1-call Grounded Wave specs, isolates concurrent workers via `wave-init` / `wave-merge` or `run_workflow` branches, and converges via `ISSUES_LEDGER.md`. | Automatic task routing at minimum token burn and full rigor. |
| [`max-optimize`](./antigravity-skills/max-optimize/SKILL.md) | **Antigravity** | 6-dimension perfection loop (**Sharded Cold-Eye Council** → stateful `run_workflow` / **Delta-Slice** follow-ups → **Fresh Cold-Eye Gate**) until `PERFECT_CONVERGED`. Supports cascading `M1 → M2 → M3` models or `100% Native` mode. | Pushing critical codebases, concurrent systems, algorithms, or RTL/embedded designs to zero-defect perfection. |
| [`gemini-claude-codex`](./antigravity-skills/gemini-claude-codex/SKILL.md) | **Antigravity** | Tri-model overnight pipeline (**Gemini 4 Neon** + **Clean-CWD 0-tool Claude** `--tools=""` + **plugin-stripped `gpt-6.2-sol`**) with Grounded 1-Call Spec, Milestone Spec Slicing, 4-Gate Local Fix Triage, and [`overnight-runner.ps1`](./antigravity-skills/gemini-claude-codex/scripts/overnight-runner.ps1) v3. | Full end-to-end unattended/overnight project builds (pair with `/goal`). |
| [`claude-anti`](./antigravity-skills/claude-anti/SKILL.md) | **Antigravity** | Dual-model **Claude + Gemini** pipeline (no Codex): Clean-CWD `--tools=""` Claude brain (90% KV cache), Milestone Spec Slicing, 4-Gate Local Fix Triage, and **Claude review ↔ Gemini rebuttal ↔ Claude ruling** tracked in `ISSUES_LEDGER.md`. | High-precision Claude architecture & rulings paired with Gemini implementation without Codex. |
| [`claude-codex`](./antigravity-skills/claude-codex/SKILL.md) | **Antigravity** | Zero-touch Gemini relay: Grounded 1-Call `CLAUDE_PLAN.md` → pre-sliced `TARGET_SLICE.md` fed to **Codex** (`-s workspace-write`) → **Parallel Dual Review** (`ai-flow.ps1 -Action parallel-review`, ~50% faster) until both output `APPROVED_NO_ISSUES`. | Claude planning + Codex implementation + parallel dual review without Gemini touching source files. |
| [`codex`](./antigravity-skills/codex/SKILL.md) | **Antigravity** | **Gemini** designs architecture, packs `0`-token `REPO_MAP.md + TARGET_SLICE.md` (cutting Codex shell loops by 50%–75%), and reviews while **Codex** executes code & tests (supports `wave-init` / `wave-merge` detached worktree Waves). | Offloading implementation & test runs to Codex while Gemini plans, slices context, and reviews. |
| [`claude`](./antigravity-skills/claude/SKILL.md) | **Antigravity** | Zero-touch 100% delegation to **Claude Code CLI (`claude -p`)** staging I/O strictly in `$env:TEMP` (`-ZeroTouchTemp`) with `--exclude-dynamic-system-prompt-sections` and concise chat context relay. | Delegating an entire task directly to Claude while keeping `$ProjectDir` 100% untouched by Gemini. |
| [`codex-review`](./antigravity-skills/codex-review/SKILL.md) | **Antigravity** | Zero-nitpick read-only Codex review loop (`codex.exe exec -s read-only` + `slice-diff` 4-scope snapshots + inter-round 1-hop caller deltas + EOF-append `ISSUES_LEDGER.md`) until `APPROVED_NO_ISSUES`. | Fast, thorough single-model code review & polish with high KV-cache reuse. |
| [`claude-codex-review`](./antigravity-skills/claude-codex-review/SKILL.md) | **Antigravity** | Dual-reviewer loop launching **Claude + Codex in parallel** (`parallel-review`), fast-collapsing `[P2]`-only (`<= 15`-line) fixes, converging via Codex deltas, and closing with 0-tool Claude sign-off. | Two-tier pre-merge / pre-release / pre-submission deep audit. |
| [`skill-update`](./antigravity-skills/skill-update/SKILL.md) | **Antigravity** | End-to-end skill lifecycle via `ai-flow.ps1 -Action sync-skills`: non-destructively syncs global folders + `ai-flow.ps1`, updates `README.md`, `assets/workflows.svg`, `CHAT_CONTEXT.md`, and `D:\W3bPro5`, validates XML/JS, and pushes both repos. | Keeping skills, helper scripts, diagrams, global installs, and the portfolio site synchronized. |
| [`agy-review`](./claude-code-skills/agy-review/SKILL.md) | **Claude Code** | Reverse-direction review inside Claude Code invoking `agy --mode plan --disable-slash-commands --output-format json --json-schema` with non-empty `stdin` guard, reading `.structured_output`, and stopping once `[P0]`/`[P1] = 0`. | Coding primarily in Claude Code while getting schema-validated cross-review from Antigravity. |

## Zero-Loss Token Optimization Highlights (v3)

- **Deterministic 0-Token Engine ([`scripts/ai-flow.ps1`](./scripts/ai-flow.ps1))**: Handles `.NET` CWD sync, UTF-8 No-BOM I/O, handle-safe `cmd.exe /d /s /c` redirection, `< 40 ms` secret-safe warm snapshots (`GIT_INDEX_FILE` + `core.excludesFile`), 4-scope & ancestor-isolated `--commit` diffs, 1-hop caller extraction, milestone spec slicing, and shell log compression at **0 LLM token cost**.
- **Clean-CWD 90% KV Caching & Plugin-Stripped CLIs**: Runs 0-tool Claude (`--tools=""`) from `C:\Users\Public\ai-flow-clean-cwd` (eliminating mutating `git status` prefix headers) and strips global MCPs, 10 Desktop plugins, apps, and browser/computer/image tools from `codex.exe` (`-3,000..8,000` cold tokens/call saved).
- **Compact Metadata & Collision-Free JSONL**: Cuts idle `<skills>` YAML prompt overhead by **55.6%** and active `SKILL.md` body tokens by **43.9%** while standardizing 1-line JSONL (`{"id","s","f","w","x"}`) and OpenAI/AGY-strict JSON schemas.

## Directory Structure

```text
ai-review-skills/
├── README.md
├── CHAT_CONTEXT.md
├── assets/
│   └── workflows.svg
├── scripts/
│   └── ai-flow.ps1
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

## Quick Install (Windows PowerShell — Non-Destructive)

```powershell
# Syncs managed Antigravity & Claude Code skills + %USERPROFILE%\.gemini\config\ai-flow.ps1
& ".\scripts\ai-flow.ps1" -Action sync-skills -SkillsRepo (Get-Location).Path
```

## CLI Prerequisites

- **Antigravity CLI (`agy`)**: `irm https://antigravity.google/cli/install.ps1 | iex`
- **Codex CLI (`codex`)**: installed and authenticated (`codex exec --help`)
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
