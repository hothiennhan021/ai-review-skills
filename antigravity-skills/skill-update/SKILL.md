---
name: skill-update
description: >-
  Maintain skills in `D:\ai-review-skills`, non-destructively sync globals,
  update `D:\W3bPro5`, validate XML/JS & push. Use for `skill-update`, "cập nhật
  skill", "thêm skill", "sửa skill", "đổi tên skill", "xóa skill"; not code
  builds.
---

# Skill Update & Full-Stack Sync v4 (`skill-update`)

## Paths & 5-Step Workflow
- **Repo (`D:\ai-review-skills`)**: `scripts\ai-flow.ps1` + `scripts\ai-flow-fallback.md` (synced to `%USERPROFILE%\.gemini\config\` outside `skills\`), `antigravity-skills\<name>\SKILL.md`, `claude-code-skills\<name>\SKILL.md`, `README.md` (EN), `CHAT_CONTEXT.md` (1-to-1 rows), `assets\workflows.svg`.
- **Web (`D:\W3bPro5`)**: `assets\skill-<name>.svg` (`940×132` / `940×232`), `index.html` (`<N> skills` chip), `script.js` (`skillKeys`, `skillMeta`, `projectsData["ai-review-skills"]`).

1. **Edit Skill(s)**: Compact 3-part YAML `description` (role split + verbatim EN/VI triggers + negative boundary) + `ai-flow.ps1` 1-turn actions. If renaming/deleting, remove old repo folder and pass `-Remove <oldName>` in Step 4.
2. **Update Repo Docs & SVG**: Refresh `README.md`, `CHAT_CONTEXT.md` (1-to-1 rows), and pure SVG `assets/workflows.svg` (no `<script>`/`<foreignObject>`, exact `viewBox`/`height`).
3. **Update Web Profile**: Sync `assets\skill-<name>.svg`, `index.html` chip, and `script.js` EN/VI copy.
4. **Sync & Validate** (preserves unrelated global skills like `humanizer`/`stop-slop`, checks YAML, 1-to-1 `CHAT_CONTEXT.md` rows, SVG XML, and `node --check script.js`):
   ```powershell
   & "D:\ai-review-skills\scripts\ai-flow.ps1" -Action sync-skills -SkillsRepo "D:\ai-review-skills" -WebRepo "D:\W3bPro5" [-Remove "<old-name>"]
   ```
5. **Commit & Push** (unless local-only requested; never use `&&` in PS 5.1):
   ```powershell
   git -C "D:\ai-review-skills" add -A; git -C "D:\ai-review-skills" commit -m "<English summary>"; if ($LASTEXITCODE -eq 0) { git -C "D:\ai-review-skills" push origin main }
   git -C "D:\W3bPro5" add -A; git -C "D:\W3bPro5" commit -m "<English summary>"; if ($LASTEXITCODE -eq 0) { git -C "D:\W3bPro5" push origin main }
   ```
