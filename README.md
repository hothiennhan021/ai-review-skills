# AI Review & Multi-Model Orchestration Skills (v4)

A suite of **11 custom Agent Skills** for **Google Antigravity** and **Claude Code** powered by [`scripts/ai-flow.ps1`](./scripts/ai-flow.ps1) — a deterministic **0-token PowerShell engine** with built-in `v1`-grade anti-drift role presets, atomic 1-turn spec/audit/delegation pipelines, Clean-CWD 90% KV caching, plugin-stripped native CLI execution, `< 40 ms` secret-safe warm Git snapshots, directory-grouped repo maps, inter-round 1-hop caller slicing, dirty-safe detached worktree Waves, and unattended overnight execution.

## Workflow Overview

![AI Review & Multi-Model Orchestration Workflows](./assets/workflows.svg)

## Available Skills

| Skill | Runs On | Core Workflow | Best Used For |
|---|---|---|---|
| [`orchestrator`](./antigravity-skills/orchestrator/SKILL.md) | **Antigravity** | Adaptive master router (`native` / `eco` / `balanced` / `council`): classifies complexity (**Tier S / M / L**), locks 1-call Grounded Wave specs, isolates concurrent workers via `wave-init` / `wave-merge` or `run_workflow` branches, and converges via `ISSUES_LEDGER.md`. | Automatic task routing at minimum token burn and full rigor. |
| [`max-optimize`](./antigravity-skills/max-optimize/SKILL.md) | **Antigravity** | 6-dimension perfection loop (**Sharded Cold-Eye Council** → stateful `run_workflow` / **Delta-Slice** follow-ups → **Fresh Cold-Eye Gate**) until `PERFECT_CONVERGED`. Supports cascading `M1 → M2 → M3` models or `100% Native` mode. | Pushing critical codebases, concurrent systems, algorithms, or RTL/embedded designs to zero-defect perfection. |
| [`gemini-claude-codex`](./antigravity-skills/gemini-claude-codex/SKILL.md) | **Antigravity** | Tri-model overnight pipeline (**Gemini 4 Neon** + **Claude** `spec-claude`/`audit-claude` + **plugin-stripped `gpt-6.2-sol`**) with Grounded 1-Turn Spec, Milestone Spec Slicing, 4-Gate Local Fix Triage, and [`overnight-runner.ps1`](./antigravity-skills/gemini-claude-codex/scripts/overnight-runner.ps1) v4. | Full end-to-end unattended/overnight project builds (pair with `/goal`). |
| [`claude-anti`](./antigravity-skills/claude-anti/SKILL.md) | **Antigravity** | Dual-model **Claude + Gemini** pipeline (no Codex): `spec-claude`/`audit-claude` brain (90% KV cache), Milestone Spec Slicing, 4-Gate Local Fix Triage, and **Claude review ↔ Gemini rebuttal ↔ Claude ruling** tracked in `ISSUES_LEDGER.md`. | High-precision Claude architecture & rulings paired with Gemini implementation without Codex. |
| [`claude-codex`](./antigravity-skills/claude-codex/SKILL.md) | **Antigravity** | Zero-touch Gemini relay: 1-Turn `spec-claude -Preset plan` (`CLAUDE_PLAN.md`) → auto-packed `TARGET_SLICE.md` fed to **Codex** (`-Mode write`) → **1-Turn Parallel Dual Review** (`audit-dual`, ~50% faster) until both output `APPROVED_NO_ISSUES`. | Claude planning + Codex implementation + parallel dual review without Gemini touching source files. |
| [`codex`](./antigravity-skills/codex/SKILL.md) | **Antigravity** | **Gemini** designs architecture, auto-packs `0`-token `REPO_MAP.md + TARGET_SLICE.md` (cutting Codex shell loops by 50%–75%), and reviews while **Codex** executes code & tests (supports `wave-init` / `wave-merge` detached worktree Waves). | Offloading implementation & test runs to Codex while Gemini plans, slices context, and reviews. |
| [`claude`](./antigravity-skills/claude/SKILL.md) | **Antigravity** | Zero-touch 100% delegation to **Claude Code CLI (`claude -p`)** via 1-turn `delegate-claude`, staging I/O strictly in `$env:TEMP` with `--exclude-dynamic-system-prompt-sections` and `< 60`-line chat context relay. | Delegating an entire task directly to Claude while keeping `$ProjectDir` 100% untouched by Gemini. |
| [`codex-review`](./antigravity-skills/codex-review/SKILL.md) | **Antigravity** | Zero-nitpick 1-turn read-only Codex review loop (`audit-codex`: 0-token `NO_CHANGES` fast-exit, 4-scope secret-safe snapshots, inter-round 1-hop caller deltas, EOF-append `ISSUES_LEDGER.md`) until `APPROVED_NO_ISSUES`. | Fast, thorough single-model code review & polish with high KV-cache reuse. |
| [`claude-codex-review`](./antigravity-skills/claude-codex-review/SKILL.md) | **Antigravity** | Dual-reviewer loop launching **Claude + Codex in parallel** (`audit-dual`), fast-collapsing `[P2]`-only (`<= 15`-line) fixes, converging via `audit-codex`, and closing with `audit-claude -FullCumulative` sign-off. | Two-tier pre-merge / pre-release / pre-submission deep audit. |
| [`skill-update`](./antigravity-skills/skill-update/SKILL.md) | **Antigravity** | End-to-end skill lifecycle via `ai-flow.ps1 -Action sync-skills`: validates XML/JS/YAML upfront, atomically syncs global folders + `ai-flow.ps1` + `ai-flow-fallback.md`, updates `README.md`, `assets/workflows.svg`, `CHAT_CONTEXT.md`, and `D:\W3bPro5`, and pushes both repos. | Keeping skills, helper scripts, diagrams, global installs, and the portfolio site synchronized. |
| [`agy-review`](./claude-code-skills/agy-review/SKILL.md) | **Claude Code** | Reverse-direction review inside Claude Code via `audit-agy` (or Bash fallback with unborn-HEAD + empty-diff + `"status": "SUCCESS"` guards), enforcing `--json-schema`, reading `.structured_output`, and stopping once `[P0]`/`[P1] = 0`. | Coding primarily in Claude Code while getting schema-validated cross-review from Antigravity. |

## Zero-Loss Token Optimization Highlights (v4)

- **Atomic 1-Turn Engine & `v1` Presets ([`scripts/ai-flow.ps1`](./scripts/ai-flow.ps1))**: Packs `v1` Gold-Standard role prompts (`architect`, `plan`, `design-critique`, `review`, `fix-plan`, `signoff`, `optimize`, `agy-review`) at **0 LLM token cost** and collapses multi-step orchestration into single-turn actions (`spec-claude`, `audit-codex`, `audit-dual`, `audit-claude`, `audit-agy`, `delegate-claude`), saving 3–4 main-thread tool turns per round.
- **Clean-CWD 90% KV Caching & Plugin-Stripped CLIs**: Auto-selects Clean-CWD 0-tool Claude (`--tools=""`) when target slices are untruncated (`truncated=False`) or `Read,Grep,Glob` when truncated, and strips global MCPs, 10 Desktop plugins, apps, and browser/computer/image tools from `codex.exe` (`-3,000..8,000` cold tokens/call saved).
- **Level-3 Lazy Fallbacks & Directory-Grouped Maps**: Moves standalone CLI fallbacks into on-demand [`scripts/ai-flow-fallback.md`](./scripts/ai-flow-fallback.md), groups `REPO_MAP.md` paths by directory (`~50%` fewer map tokens), and cuts `SKILL.md` token footprint by **72.5% per skill** (**~70% total across 11 skills** vs. 10 in `v1`, **60% per-skill idle `<skills>` YAML cut**, **73.4% per-skill body cut**) with **100% `v1` output quality parity**.

## Directory Structure

```text
ai-review-skills/
├── README.md
├── CHAT_CONTEXT.md
├── assets/
│   └── workflows.svg
├── scripts/
│   ├── ai-flow.ps1
│   └── ai-flow-fallback.md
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
# Syncs managed Antigravity & Claude Code skills + %USERPROFILE%\.gemini\config\ai-flow.ps1 + ai-flow-fallback.md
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
