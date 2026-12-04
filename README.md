# AI Review & Multi-Model Orchestration Skills

A collection of custom **Agent Skills** for **Google Antigravity** and **Claude Code** that orchestrate multiple models (**Gemini + Claude + Codex/GPT**) with strict read-only reviewers, clear role boundaries, anti-spam guardrails, and unattended overnight execution support.

## Workflow Overview

![AI Review & Multi-Model Orchestration Workflows](./assets/workflows.svg)

## Available Skills

| Skill | Runs On | Core Workflow | Best Used For |
|---|---|---|---|
| [`codex-review`](./antigravity-skills/codex-review/SKILL.md) | **Antigravity** | Runs `codex review` (`medium` effort, read-only) in a hands-off autonomous loop, fixing all valid `[P0]`/`[P1]`/`[P2]` issues until Codex returns `APPROVED_NO_ISSUES`. | Fast, thorough code review & polish with a single Codex reviewer. |
| [`claude-codex-review`](./antigravity-skills/claude-codex-review/SKILL.md) | **Antigravity** | 3-phase Claude-first pipeline: **Claude** receives the raw command first to write an ultra-detailed `REVIEW_PLAN.md` (with `DO-NOTs`, step-by-step fix plan & Codex prompt) → **Codex** strict review-fix loop until `APPROVED_NO_ISSUES` → **Claude** final sign-off review. | Two-tier deep review before merging PRs, submitting assignments, or releasing. |
| [`gemini-claude-codex`](./antigravity-skills/gemini-claude-codex/SKILL.md) | **Antigravity** | Tri-model overnight pipeline (`medium` stack: **Gemini 4 Neon** + **Claude Opus 5.5** + **`gpt-6.2-sol`**): **Claude** receives the raw command FIRST to create an ultra-detailed anti-drift `PLAN_PROMPT.md` & `DESIGN_SPEC.md` (read-only); **Codex** scouts the repo to compact `.md` (saving Claude tokens) + reviews 2 rounds/milestone; **Gemini** executes strictly under Claude's orders. Includes [`overnight-runner.ps1`](./antigravity-skills/gemini-claude-codex/scripts/overnight-runner.ps1) for 2-stage ~70% Gemini → ~70% `gpt-6.2-sol` fallback (preserving ~20% buffer). | Full end-to-end unattended/overnight project builds (pair with `/goal`). |
| [`claude-anti`](./antigravity-skills/claude-anti/SKILL.md) | **Antigravity** | Dual-model Claude-first pipeline (**Claude + Gemini**, no Codex): **Claude** receives the raw command FIRST to write an ultra-detailed anti-drift `PLAN_PROMPT.md` & design draft → **Gemini** summarizes & critiques → **Claude** locks `DESIGN_SPEC.md` → **Gemini** implements & reports `.md` → continuous **Claude review → Gemini rebuttal → Claude final decision → Gemini fix** loop until approved. | Autonomous Claude ↔ Gemini build & debate loop without needing Codex. |
| [`claude`](./antigravity-skills/claude/SKILL.md) | **Antigravity** | Full 100% delegation to **Claude Code CLI (`claude -p --permission-mode bypassPermissions`)**: Gemini attaches concise conversation context alongside the verbatim raw prompt, never touches or edits any project files, and returns Claude's final output directly. | When you want Claude to handle a task end-to-end from Antigravity with chat context, without Gemini touching the code. |
| [`codex`](./antigravity-skills/codex/SKILL.md) | **Antigravity** | Dual-model pipeline where **Gemini** acts as Chief Brain & Reviewer (like Claude in `claude-anti`) and **Codex (`codex exec --full-auto`, `medium`)** does the heavy implementation: Gemini drafts spec → Codex critiques read-only → Gemini locks spec → Codex builds & tests → continuous **Gemini review → Codex rebuttal/fix → Gemini sign-off** loop until approved. | Offloading heavy coding & test execution to Codex while Gemini plans, directs, and reviews. |
| [`claude-codex`](./antigravity-skills/claude-codex/SKILL.md) | **Antigravity** | Zero-touch Gemini orchestrator: **Claude** (read-only) receives context + prompt to analyze & write `CLAUDE_PLAN.md` → **Codex** (`--full-auto`, `medium`) implements & verifies → continuous **Claude + Codex dual review-fix loop** until both return `APPROVED_NO_ISSUES`. | End-to-end Claude analysis + Codex implementation + Claude/Codex dual review without Gemini editing code. |
| [`max-optimize`](./antigravity-skills/max-optimize/SKILL.md) | **Antigravity** | Relentless 6-dimension **Audit → Deep Analysis → Refactor/Optimize → Non-Regression Ratchet** loop until `PERFECT_CONVERGED`. Supports cascading models (**Model 1** as Chief Brain delegating down to **Model 2 / Model 3**), or runs 100% on the **native base model** when no model is specified. | Pushing critical code, algorithms, or RTL/embedded modules to peak correctness & efficiency. |
| [`skill-update`](./antigravity-skills/skill-update/SKILL.md) | **Antigravity** | Meta-workflow for adding, editing, renaming, or deleting skills: syncs global folders, updates English `README.md`, `assets/workflows.svg`, `CHAT_CONTEXT.md`, updates Web Profile (`D:\W3bPro5` SVG + `script.js`), and pushes both repos. | Keeping skills, diagrams, docs, and the portfolio web profile 100% in sync automatically. |
| [`agy-review`](./claude-code-skills/agy-review/SKILL.md) | **Claude Code** | Invokes Antigravity CLI (`agy -p --mode plan`) as a read-only external reviewer for Claude Code with anti-spam and convergence guardrails. | Coding primarily in Claude Code while getting independent review from Antigravity. |

## Directory Structure

```text
ai-review-skills/
├── README.md
├── CHAT_CONTEXT.md
├── assets/
│   └── workflows.svg
├── antigravity-skills/
│   ├── codex-review/SKILL.md
│   ├── claude-codex-review/SKILL.md
│   ├── gemini-claude-codex/
│   │   ├── SKILL.md
│   │   └── scripts/overnight-runner.ps1
│   ├── claude-anti/SKILL.md
│   ├── claude/SKILL.md
│   ├── codex/SKILL.md
│   ├── claude-codex/SKILL.md
│   ├── max-optimize/SKILL.md
│   └── skill-update/SKILL.md
└── claude-code-skills/
    └── agy-review/SKILL.md
```

## Quick Install (Windows PowerShell)

Copy the skills into the global skill directories for Antigravity and Claude Code:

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
  - *"Run `codex-review` on the current uncommitted changes."*
  - *"Run `claude-codex-review` against the `main` branch."*
  - *`/goal run gemini-claude-codex to build: <project description>`*
  - *`/goal run claude-anti to build: <project description>`*
  - *"Call `claude`: `<your exact task for Claude>`"* (or *"gọi claude `<yêu cầu>`"*)
  - *"Run `codex` to build: `<project/task description>`"* (or *"gọi codex `<yêu cầu>`"*)
  - *"Run `claude-codex` to build: `<project/task description>`"* (or *"gọi claude codex `<yêu cầu>`"*)
  - *"Run `max-optimize` `[optional: claude codex gemini]` on `<target>`"* (or *"chạy tối ưu tuyệt đối `<target>`"*)
  - *"Run `skill-update` to `<add/edit/rename/delete a skill>`"*
- In **Claude Code**:
  - `/agy-review` or *"run `agy-review` and auto-fix the findings"*
