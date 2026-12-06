# AI Review & Multi-Model Orchestration Skills (v4)

A suite of **11 custom Agent Skills** for **Google Antigravity** and **Claude Code** powered by [`scripts/ai-flow.ps1`](./scripts/ai-flow.ps1) — a deterministic **0-token PowerShell engine** enforcing the **Universal Cascading Hierarchy (`Claude > Codex > Gemini`)**, `v1`-grade anti-drift role presets, atomic 1-turn spec/audit/delegation pipelines, Clean-CWD static-prefix KV caching (`90%` cached-read discount on Claude), plugin-stripped native CLI execution, sub-second (`~500–700 ms` warm-index on typical Windows repos; `~1.8 s` warmed with `200` tracked `.pem` secrets) secret-safe Git snapshots, conflict-guarded worktree Waves, and unattended overnight execution.

## Universal Cascading Hierarchy (`Claude > Codex > Gemini`)

- **Multi-Model Rule ($\ge 2$ models active)**: Higher-ranked models present (**`Claude` [Rank 1] > `Codex` [Rank 2] > `Gemini` [Rank 3]**) **NEVER directly edit project source files**. They strictly architect, audit read-only, rule on disputes, and verify — delegating all source/test edits downward to the **lowest-ranked model present**, then re-auditing its work:
  - **`Claude + Codex + Gemini`** (`gemini-claude-codex`, `orchestrator` `balanced`/`council`, `claude-codex-review`, 3-model `max-optimize`): **Claude** (Architect/Judge/Sign-Off, `0` edits) > **Codex** (Read-Only Critic/Auditor, `0` edits; Stage-2 fallback writer in `overnight-runner.ps1` **only** after confirmed Stage-1 Gemini quota exhaustion) > **Gemini** (Sole Worker & `verify` runner).
  - **`Claude + Gemini`** (`claude-anti`, `max-optimize` `claude+gemini`, and `agy-review` inside Claude Code): **Claude** (Architect/Reviewer/Judge, `0` edits) > **Gemini** (Sole Worker — native Antigravity in `claude-anti`, or `ask-agy -Mode write` / `agy --mode auto` in `agy-review`, verified by Claude).
  - **`Codex + Gemini`** (`codex-review`, `orchestrator` `eco`, `max-optimize` `codex+gemini`): **Codex** (Read-Only Planner/Auditor, `0` edits) > **Gemini** (Sole Worker & `verify` runner).
  - **`Claude + Codex`** (`claude-codex`, with Gemini as zero-touch host relay): **Claude** (Planner, Dispute Judge & Sign-Off, `0` edits) > **Codex** (Sole Writer via `ask-codex -Mode write`).
- **`Gemini Carbon` Re-Analysis Privilege**: Whenever the active/host Gemini model is **`Gemini Carbon`**, Gemini retains full authority to **re-analyze (`phân tích lại`)** specs, diffs, and findings against real callers/tests — logging `REJECTED(1-line code proof)` in `ISSUES_LEDGER.md` for provable Codex false positives, or writing evidence-backed `GEMINI_DESIGN_REVIEW.md` / `GEMINI_REBUTTAL.md` for **Claude**'s binding ruling.
- **Explicit Single-Worker Routes** (`claude`, `codex`, 1-model `native` mode, standalone `skill-update`): The explicitly requested single worker executes directly.

## Workflow Overview

![AI Review & Multi-Model Orchestration Workflows](./assets/workflows.svg)

## Available Skills

| Skill | Runs On | Core Workflow | Best Used For |
|---|---|---|---|
| [`orchestrator`](./antigravity-skills/orchestrator/SKILL.md) | **Antigravity** | Adaptive master router (`native` / `eco` / `balanced` / `council`) enforcing `Claude > Codex > Gemini`: classifies **Tier S / M / L**, locks 1-turn specs via highest-rank brain, delegates edits to lowest-rank worker (`wave-init` / conflict-checked `wave-merge` or `run_workflow`), and converges via higher-rank gates + `ISSUES_LEDGER.md`. | Automatic task routing at minimum token burn and strict cascading hierarchy. |
| [`max-optimize`](./antigravity-skills/max-optimize/SKILL.md) | **Antigravity** | 6-dimension perfection loop (**Higher-Rank Sharded Council** → **Lowest-Rank Worker Fix** + `Gemini Carbon` re-analysis → **Delta-Slice** follow-ups → **Fresh Cold-Eye Gate**) until `PERFECT_CONVERGED`. Supports cascading `Claude > Codex > Gemini` subsets or `100% Native` mode. | Pushing critical codebases, concurrent systems, algorithms, or RTL/embedded designs to zero-defect perfection. |
| [`gemini-claude-codex`](./antigravity-skills/gemini-claude-codex/SKILL.md) | **Antigravity** | Tri-model overnight pipeline (`Claude > Codex > Gemini`): **Claude** `spec-claude`/`fix-plan`/`signoff` + **Codex** read-only design/code critique + **Gemini** worker (`Gemini Carbon` re-analysis), backed by [`overnight-runner.ps1`](./antigravity-skills/gemini-claude-codex/scripts/overnight-runner.ps1) v4 with **quota-confirmed** Stage-2 `Claude > Codex` failover. | Full end-to-end unattended/overnight project builds (pair with `/goal`). |
| [`claude-anti`](./antigravity-skills/claude-anti/SKILL.md) | **Antigravity** | Dual-model `Claude > Gemini` pipeline (no Codex): **Claude** read-only brain/judge (`spec-claude`/`audit-claude`, static-prefix KV cache, `0` edits) + **Gemini** sole worker (`Gemini Carbon` design critique & rebuttal) tracked in `ISSUES_LEDGER.md`. | High-precision Claude architecture & rulings paired with Gemini implementation without Codex. |
| [`claude-codex`](./antigravity-skills/claude-codex/SKILL.md) | **Antigravity** | Zero-touch Gemini relay (`Claude > Codex`): 1-Turn **Claude** `spec-claude -Preset plan` (`0` edits) → auto-packed `TARGET_SLICE.md` fed to **Codex** (`ask-codex -Mode write`) → **1-Turn Parallel Dual Review** (`audit-dual` + Claude dispute ruling) until both output `APPROVED_NO_ISSUES`. | Claude planning + Codex implementation + parallel dual review without Gemini touching source files. |
| [`codex`](./antigravity-skills/codex/SKILL.md) | **Antigravity** | Explicit single-worker **Codex** pipeline: zero-touch Gemini host packs `0`-token `REPO_MAP.md + TARGET_SLICE.md` (cutting Codex shell loops by 50%–75%) while **Codex** plans (`> 2` files), implements (`-Mode write`), and audits (`audit-codex` + `Gemini Carbon` re-analysis). | Offloading implementation & test runs to Codex with zero Gemini source edits. |
| [`claude`](./antigravity-skills/claude/SKILL.md) | **Antigravity** | Explicit single-worker 100% delegation to **Claude Code CLI (`claude -p`)** via 1-turn `delegate-claude`, staging I/O strictly in `$env:TEMP` with `--exclude-dynamic-system-prompt-sections` and `< 60`-line chat context relay. | Delegating an entire task directly to Claude while keeping `$ProjectDir` 100% untouched by Gemini. |
| [`codex-review`](./antigravity-skills/codex-review/SKILL.md) | **Antigravity** | Read-only `Codex > Gemini` review loop (`audit-codex`: 0-token `NO_CHANGES` fast-exit, 4-scope `--no-renames` secret-safe snapshots, inter-round 1-hop caller deltas) where **Codex** audits (`0` edits) and **Gemini** fixes/verifies (`Gemini Carbon` rejects false positives with proof) until `APPROVED_NO_ISSUES`. | Fast, thorough single-auditor code review & polish with high KV-cache reuse. |
| [`claude-codex-review`](./antigravity-skills/claude-codex-review/SKILL.md) | **Antigravity** | Cascading `Claude > Codex > Gemini` review loop: **Claude + Codex** scan read-only in parallel (`audit-dual`, `0` edits), **Gemini** fixes & verifies (`Gemini Carbon` re-analyzes disputes for Claude ruling), **Codex** converges deltas, and **Claude** runs mandatory `-FullCumulative` sign-off. | Two-tier pre-merge / pre-release / pre-submission deep audit. |
| [`skill-update`](./antigravity-skills/skill-update/SKILL.md) | **Antigravity** | End-to-end skill lifecycle via `ai-flow.ps1 -Action sync-skills`: validates YAML/tables/SVG-dimensions/JS upfront, performs atomic backup-and-rollback global sync (`ai-flow.ps1` + `ai-flow-fallback.md`), updates docs & `D:\W3bPro5`, and pushes both repos. | Keeping skills, helper scripts, diagrams, global installs, and the portfolio site synchronized. |
| [`agy-review`](./claude-code-skills/agy-review/SKILL.md) | **Claude Code** | Reverse-direction `Claude > Gemini` loop inside Claude Code: **`agy --mode plan`** (`audit-agy`, strict JSON schema) reviews read-only, **Claude** rules & writes `FIX_PLAN.md` (`0` direct source edits), **`ask-agy -Mode write`** (`agy --mode auto`) applies fixes, and **Claude** verifies until `[P0]`/`[P1] = 0`. | Orchestrating in Claude Code while delegating schema-validated audits and authorized fixes to Antigravity. |

## Zero-Loss Token Optimization & Hardening Highlights (v4)

- **Atomic 1-Turn Engine & `v1` Presets ([`scripts/ai-flow.ps1`](./scripts/ai-flow.ps1))**: Packs `v1` Gold-Standard role prompts (`architect`, `plan`, `design-critique`, `review`, `fix-plan`, `signoff`, `optimize`, `worker`, `agy-review`) at **0 LLM token cost** and collapses multi-step orchestration into single-turn actions (`spec-claude`, `audit-codex`, `audit-dual`, `audit-claude`, `audit-agy`, `delegate-claude`), saving 3–4 main-thread tool turns per round.
- **Clean-CWD Static-Prefix KV Caching & Plugin-Stripped CLIs**: Auto-selects Clean-CWD 0-tool Claude (`--tools=""`, keeping byte-0 identical for Anthropic's `90%` cached-prefix read rate) when target slices are untruncated (`truncated=False`) or `Read,Grep,Glob` when truncated, and strips global MCPs, 10 Desktop plugins, apps, and browser/computer/image tools from `codex.exe` (`-3,000..8,000` cold tokens/call saved).
- **Production Edge-Case Hardening**: Dual `stderr + stdout` CLI quota/failure diagnostics, bounded process-tree timeouts (`taskkill /T /F`), atomic staged CLI outputs, `--no-renames` + `-M25% -C25%` renamed/copied secret blocking, blob-level main-worktree conflict + reparse guards in `wave-merge`, and transactional backup-and-rollback across helpers and skill directories in `sync-skills`.
- **Level-3 Lazy Fallbacks & Directory-Grouped Maps**: Moves standalone CLI fallbacks into on-demand [`scripts/ai-flow-fallback.md`](./scripts/ai-flow-fallback.md), groups `REPO_MAP.md` paths by directory (`~50%` fewer map tokens), and cuts `SKILL.md` token footprint by **69.0% per skill** (**~66% total across 11 skills** vs. 10 in `v1` — `~7,674` tok total / `~698` tok per skill, **~60% per-skill idle `<skills>` YAML cut**, **~70% per-skill body cut**) while preserving **100% of `v1`'s anti-drift role presets and full-file visibility**.

## Directory Structure

```text
ai-review-skills/
├── README.md
├── CHAT_CONTEXT.md
├── assets/
│   └── workflows.svg
├── scripts/
│   ├── ai-flow.ps1
│   ├── ai-flow-lib.ps1
│   └── ai-flow-fallback.md
├── tests/
│   └── test-ai-flow.ps1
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
# Syncs managed Antigravity & Claude Code skills + %USERPROFILE%\.gemini\config\ai-flow.ps1, ai-flow-lib.ps1 & ai-flow-fallback.md
& ".\scripts\ai-flow.ps1" -Action sync-skills -SkillsRepo (Get-Location).Path
```

## CLI Prerequisites

- **Git (`git`)**: `2.39+` installed on `PATH` (used for sub-second warm-index snapshots, `--no-renames` secret filtering, and worktree Waves)
- **Antigravity CLI (`agy`)**: `irm https://antigravity.google/cli/install.ps1 | iex`
- **Codex CLI (`codex`)**: installed and authenticated (`codex exec --help`)
- **Claude Code CLI (`claude`)**: installed and authenticated (`claude --help`)
- **Node.js (`node`)**: required for the standalone Bash fallback (`scripts/ai-flow-fallback.md`) and for `sync-skills -WebRepo` (`node --check` validation on `script.js`)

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
