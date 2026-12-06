---
name: skill-update
description: >-
  Maintain skills in `D:\ai-review-skills`, non-destructively sync globals,
  update `D:\W3bPro5`, validate XML/JS & push. Use for `skill-update`, "cập nhật
  skill", "thêm skill", "sửa skill", "đổi tên skill", "xóa skill"; not code
  builds.
---

# Skill Update & Full-Stack Sync v4 (`skill-update`)

*(Standalone = single-worker execution; inside a multi-model session, honor the active `Claude > Codex > Gemini` writer/auditor assignment).*

## Paths & 5-Step Workflow
- **Repo (`D:\ai-review-skills`)**: `scripts\ai-flow.ps1` + `scripts\ai-flow-fallback.md` (synced to `%USERPROFILE%\.gemini\config\` outside `skills\`), `antigravity-skills\<name>\SKILL.md`, `claude-code-skills\<name>\SKILL.md`, `README.md` (EN), `CHAT_CONTEXT.md` (1-to-1 rows), `assets\workflows.svg`.
- **Web (`D:\W3bPro5`)**: `assets\skill-<name>.svg` (`940×132` / `940×232`), `index.html` (`<N> skills` chip), `script.js` (`skillKeys`, `skillMeta`, `projectsData["ai-review-skills"]`).

1. **Edit Skill(s)**: Compact 3-part YAML `description` (role split + verbatim EN/VI triggers + negative boundary) + `ai-flow.ps1` 1-turn actions. If renaming/deleting, remove old repo folder first and pass `-Remove "<old-name>"` in Step 4.
2. **Update Repo Docs & SVG**: Refresh `README.md`, `CHAT_CONTEXT.md` (1-to-1 rows), and pure SVG `assets/workflows.svg` (no `<script>`/`<foreignObject>`, valid `viewBox`/`width`/`height`).
3. **Update Web Profile**: Sync `assets\skill-<name>.svg`, `index.html` chip, and `script.js` EN/VI copy.
4. **Validate & Atomic Sync** (validates YAML, 1-to-1 `CHAT_CONTEXT.md` rows, SVG XML, and `node --check script.js` upfront, then swaps global folders with backup-and-rollback while preserving `humanizer`/`stop-slop`):
   ```powershell
   & "D:\ai-review-skills\scripts\ai-flow.ps1" -Action sync-skills -SkillsRepo "D:\ai-review-skills" -WebRepo "D:\W3bPro5" # add -Remove "<old-name>" on rename/delete
   ```
5. **Checked Commit & Push** (verify `git status --short` first; never use `&&` in PS 5.1):
   ```powershell
   foreach ($r in @("D:\ai-review-skills", "D:\W3bPro5")) {
     if ((git -C $r status --porcelain)) {
       git -C $r add -A; if ($LASTEXITCODE -ne 0) { throw "git add failed on $r" }
       git -C $r commit -m "<English summary>"; if ($LASTEXITCODE -ne 0) { throw "git commit failed on $r" }
       git -C $r push origin main; if ($LASTEXITCODE -ne 0) { throw "git push failed on $r" }
     }
   }
   ```
