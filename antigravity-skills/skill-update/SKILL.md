---
name: skill-update
description: >-
  End-to-end maintenance workflow for creating, editing, renaming, or deleting
  custom Agent Skills in `D:\ai-review-skills`. Automatically applies the skill
  change, syncs global Antigravity/Claude Code/Agents skill folders, updates
  `README.md` (English), `assets/workflows.svg`, and deduplicated
  `CHAT_CONTEXT.md`, updates the Web Profile (`D:\W3bPro5` — per-skill SVG,
  `index.html` count chip, and `script.js`), validates XML/JS syntax, and
  commits & pushes both repositories with English commit messages. Use when the
  user asks for `skill-update`, "cập nhật skill", "thêm skill", "sửa skill",
  "đổi tên skill", or "xóa skill".
---

# Skill Update & Full-Stack Sync v2 (`skill-update`)

Automate the full lifecycle whenever adding, editing, renaming, or deleting a
skill so local installations, `D:\ai-review-skills`, workflow SVGs, and the Web
Profile (`D:\W3bPro5`) stay 100% synchronized in one clean pass.

## Canonical Paths

- **Skills Repository**: `D:\ai-review-skills` (`origin/main`)
  - Antigravity skills: `D:\ai-review-skills\antigravity-skills\<skill-name>\SKILL.md`
  - Claude Code skills: `D:\ai-review-skills\claude-code-skills\<skill-name>\SKILL.md`
  - Overview diagram: `D:\ai-review-skills\assets\workflows.svg`
  - Documentation: `D:\ai-review-skills\README.md` (English), `D:\ai-review-skills\CHAT_CONTEXT.md`
- **Global Installed Skills (Windows)**:
  - Antigravity: `%USERPROFILE%\.gemini\config\skills\`
  - Claude Code: `%USERPROFILE%\.claude\skills\` (and `%USERPROFILE%\.agents\skills\` if present)
- **Web Profile Repository**: `D:\W3bPro5` (`hothiennhan021.github.io`, `origin/main`)
  - Per-skill SVGs: `D:\W3bPro5\assets\skill-<skill-name>.svg`
  - Skill count chip: `D:\W3bPro5\index.html` (`<span class="spec-chip"><N> skills</span>`)
  - Skill registry & i18n copy: `D:\W3bPro5\script.js` (`skillKeys`, `skillMeta`, `projectsData["ai-review-skills"]`)

---

## Mandatory 5-Step Workflow

Execute all 5 steps continuously without pausing (batch independent file reads,
copies, and validation checks in parallel):

### Step 1: Apply the Skill Change in `D:\ai-review-skills`
- **Add / Edit**: Write or update `SKILL.md` under `antigravity-skills/<name>/`
  or `claude-code-skills/<name>/` with valid YAML frontmatter (`name`,
  `description` including EN/VI trigger phrases) and Windows PowerShell 5.1-safe
  `stdin` CLI invocations.
- **Rename / Delete**: Remove obsolete skill folders cleanly so zero dead copies
  remain.

### Step 2: Sync Global Skill Directories
- Copy updated Antigravity skill folders into `%USERPROFILE%\.gemini\config\skills\`
  and Claude Code skill folders into `%USERPROFILE%\.claude\skills\` (plus
  `%USERPROFILE%\.agents\skills\` when present).
- On rename or delete, remove obsolete folders from global directories as well.

### Step 3: Update `D:\ai-review-skills` Docs & Overview SVG
1. **`README.md` (English only)**: Update `Available Skills`, `Directory
   Structure`, and `Quick Usage`.
2. **`assets/workflows.svg` (GitHub-safe pure SVG)**: Never use `<script>` or
   `<foreignObject>`; use `#0B1120` canvas, `#111827` cards, `#1E293B` steps, and
   reusable `#icon-claude` / `#icon-gemini` / `#icon-codex` defs; update outer
   `viewBox`, `height`, and background `<rect>` height so nothing clips.
3. **`CHAT_CONTEXT.md`**: Ensure **exact 1-to-1 rows** in the skill table (zero
   duplicate or stale rows).

### Step 4: Update Web Profile (`D:\W3bPro5`) & Validate Syntax
1. **Per-skill SVG (`D:\W3bPro5\assets\skill-<name>.svg`)**: Create/update/delete
   `940px`-wide dark-slate pure SVG (`940×132` single-row or `940×232` two-row).
2. **`D:\W3bPro5\index.html` & `script.js`**: Update `<N> skills` chip in
   `index.html`, `skillKeys` / `skillMeta` height rule, and EN/VI summaries in
   `projectsData["ai-review-skills"]`.
3. **Mandatory Local Validation**: Parse every modified `.svg` with XML parser
   and run `node --check "D:\W3bPro5\script.js"` before committing.

### Step 5: Commit & Push Both Repositories
Unless the user explicitly asks to keep changes local, commit and push both
repositories with concise English commit messages (using `;` + `$LASTEXITCODE`
checks in PowerShell 5.1 — never `&&`):
```powershell
git -C "D:\ai-review-skills" add -A
git -C "D:\ai-review-skills" commit -m "<Concise English summary>"
if ($LASTEXITCODE -eq 0) { git -C "D:\ai-review-skills" push origin main }

git -C "D:\W3bPro5" add -A
git -C "D:\W3bPro5" commit -m "<Concise English summary>"
if ($LASTEXITCODE -eq 0) { git -C "D:\W3bPro5" push origin main }
```
