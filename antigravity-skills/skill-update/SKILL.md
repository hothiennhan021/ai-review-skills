---
name: skill-update
description: >-
  End-to-end maintenance workflow for creating, editing, renaming, or deleting
  custom Agent Skills in `D:\ai-review-skills`. Automatically applies the skill
  change, syncs to global Antigravity/Claude Code skill folders, updates
  `README.md` (English), `assets/workflows.svg`, and `CHAT_CONTEXT.md`, updates
  the Web Profile repository (`D:\W3bPro5` — per-skill SVG + `script.js`), and
  commits & pushes both repositories with English commit messages. Use when the
  user asks for `skill-update`, "cập nhật skill", "thêm skill", "sửa skill",
  "đổi tên skill", or "xóa skill".
---

# Skill Update & Full-Stack Sync (`skill-update`)

Automate the full lifecycle whenever adding, editing, renaming, or deleting a
skill so the local installation, `D:\ai-review-skills` repo, workflow SVGs, and
Web Profile (`D:\W3bPro5`) always stay 100% in sync.

## Canonical Paths

- **Skills Repository**: `D:\ai-review-skills` (`origin/main`)
  - Antigravity skills: `D:\ai-review-skills\antigravity-skills\<skill-name>\SKILL.md`
  - Claude Code skills: `D:\ai-review-skills\claude-code-skills\<skill-name>\SKILL.md`
  - Overview diagram: `D:\ai-review-skills\assets\workflows.svg`
  - Documentation: `D:\ai-review-skills\README.md` (always English), `D:\ai-review-skills\CHAT_CONTEXT.md`
- **Global Installed Skills (Windows)**:
  - Antigravity: `%USERPROFILE%\.gemini\config\skills\`
  - Claude Code: `%USERPROFILE%\.claude\skills\`
- **Web Profile Repository**: `D:\W3bPro5` (`hothiennhan021.github.io`, `origin/main`)
  - Per-skill SVGs: `D:\W3bPro5\assets\skill-<skill-name>.svg`
  - Skill registry & copy: `D:\W3bPro5\script.js` (`skillImages` + `projectsData["ai-review-skills"]`)

---

## Mandatory 5-Step Workflow

Execute all 5 steps continuously without pausing to ask the user (unless a
requirement is genuinely ambiguous):

### Step 1: Apply the Skill Change in `D:\ai-review-skills`
- **Add / Edit**: Write or update `SKILL.md` under `antigravity-skills/<name>/`
  (or `claude-code-skills/<name>/` for Claude Code skills). Ensure valid YAML
  frontmatter (`name`, `description` with clear EN/VI trigger phrases).
- **Rename**: Create the new folder/file, update internal `name` and references,
  and remove the old skill folder.
- **Delete**: Remove the target skill folder cleanly.

### Step 2: Sync to Global Skill Directory
- Copy the updated skill folder into `%USERPROFILE%\.gemini\config\skills\` (for
  Antigravity skills) or `%USERPROFILE%\.claude\skills\` (for Claude Code
  skills).
- On **rename** or **delete**, remove the obsolete skill folder from the global
  directory as well so no stale duplicate remains.
- Verify the target `SKILL.md` exists in the global directory.

### Step 3: Update `D:\ai-review-skills` Docs & Overview SVG
1. **`README.md` (English only)**:
   - Update the `Available Skills` table, `Directory Structure` tree, and
     `Quick Usage` examples.
2. **`assets/workflows.svg` (GitHub-safe pure SVG)**:
   - Never use `<script>` or `<foreignObject>` (stripped by GitHub).
   - Add, update, rename, or remove the skill's card using the existing palette
     (`#0B1120` canvas, `#111827` cards, `#1E293B` step boxes) and reusable app
     icons (`#icon-claude`, `#icon-gemini`, `#icon-codex`).
   - Adjust the outer `<svg>` `viewBox`, `height`, and background `<rect>`
     height cleanly so no cards clip or overlap.
3. **`CHAT_CONTEXT.md`**:
   - Update the skill table entry to match the latest path, global location, and
     behavior.

### Step 4: Update Web Profile (`D:\W3bPro5`)
1. **Per-skill SVG (`D:\W3bPro5\assets\skill-<name>.svg`)**:
   - Create/update/rename/delete `assets/skill-<name>.svg` matching the existing
     `940px`-wide dark-slate SVG template (pure SVG, crisp brand icons).
2. **`D:\W3bPro5\script.js`**:
   - Update the `skillImages` map (`"<name>": "assets/skill-<name>.svg"`).
   - Update the total skill count and summary highlights in both `en` and `vi`
     sections of `projectsData["ai-review-skills"]`.

### Step 5: Commit & Push Both Repositories
- Skip pushing ONLY if the user explicitly asks to keep changes local (e.g.,
  *"chưa đẩy lên git"* / *"don't push yet"*).
- Otherwise, commit and push **both** repositories with concise **English**
  commit messages:
  ```powershell
  git -C "D:\ai-review-skills" add -A
  git -C "D:\ai-review-skills" commit -m "<Concise English summary of skill change>"
  git -C "D:\ai-review-skills" push origin main

  git -C "D:\W3bPro5" add -A
  git -C "D:\W3bPro5" commit -m "<Concise English summary of web profile update>"
  git -C "D:\W3bPro5" push origin main
  ```
- Report both commit hashes, synced local paths, and modified files concisely.
