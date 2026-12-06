# Chat Context & Design Notes (v4)

> Reference conversation: [Original Setup Chat](conversation://58ffc9ca-f701-4618-ad4e-ee2c2629e2f0) | [v4 Absolute Token Optimization](conversation://bcee1f32-fcaa-4513-9ed8-5364112000eb)
> Repository: https://github.com/hothiennhan021/ai-review-skills

Tài liệu này tóm tắt kiến trúc **Zero-Loss Token Optimization (v4 — 100% `v1` Quality Parity)** cùng bảng phân vai chính thức của **11 Agent Skills** và bộ máy thực thi 0-token [`scripts/ai-flow.ps1`](./scripts/ai-flow.ps1) + [`scripts/ai-flow-fallback.md`](./scripts/ai-flow-fallback.md) (`%USERPROFILE%\.gemini\config\`).

## 1. Động cơ `ai-flow.ps1` v4 (0 LLM Token) & 5 Trụ Cột Tối Ưu Tuyệt Đối

1. **Preset chuẩn `v1` 0-token & Pipeline 1-Turn nguyên tử (`spec-claude`, `audit-codex`, `audit-dual`, `audit-claude`, `audit-agy`, `delegate-claude`):**
   - Nhúng nguyên văn bộ khung đặc tả chống trôi (`Anti-Drift`), kỷ luật ngữ cảnh (`Context Discipline`) và tiêu chuẩn review của `v1` vào `Get-PresetHeader` trong `ai-flow.ps1` (`0` LLM token lưu trong `SKILL.md`, `0` output token sinh lại mỗi vòng, cố định tuyệt đối byte đầu tiên để đạt **90% KV Cache**), đồng thời tích hợp `Resolve-OrAutoPackInput` gộp 3–4 lượt gọi tool xuống **1 lượt duy nhất** mỗi bước (thoát tức thì `NO_CHANGES` ở `0` CLI token nếu cây sạch).
2. **Bảo toàn 100% tầm nhìn toàn file (`AllFilesComplete` / `truncated` Auto-Switch) & Phân nhánh `REPO_MAP.md`:**
   - `spec-claude` và `audit-claude` tự động chạy Clean-CWD `--tools=""` khi toàn bộ nội dung mục tiêu hiện diện đầy đủ trong prompt (`truncated=False` / `AllFilesComplete=True`), và tự động mở `--permission-mode plan --tools="Read,Grep,Glob"` khi file dài bị cắt lát, thiếu `-Targets`, hoặc diff chỉ chứa ngữ cảnh `-U5` — đảm bảo **0% điểm mù** so với `v1`. `REPO_MAP.md` dùng bộ duyệt cây cắt tỉa nhanh (`< 5 ms`), gom file theo thư mục (`dir/ a, b, c`) và nhúng sẵn manifest build gốc (`<= 20` dòng).
3. **Codex (`codex.exe exec`) — Native Rust Binary & Tắt Sạch Bloat:**
   - Gọi trực tiếp `codex.exe` kèm `--ephemeral -c "mcp_servers={}" -c "plugins={}" -c "notify=[]" --disable plugins --disable apps --disable browser_use --disable computer_use --disable image_generation` (tiết kiệm `3.000–8.000` cold input token/lệnh; dùng `-s workspace-write -c "approval_policy='never'"` thay cho `--full-auto` đã bị gỡ).
4. **Antigravity Headless (`agy.exe`) & Strict JSON Schema / JSONL:**
   - Đặt toàn bộ cờ trước `-p` (hoặc bỏ `-p` khi truyền `stdin` sau khi kiểm tra diff/chuỗi khác rỗng), dùng `--output-format json --json-schema .ai-workflow/strict-schema.json`, kiểm tra `"status": "SUCCESS"` và đọc từ `.structured_output`. Các vòng review CLI xuất `APPROVED_NO_ISSUES` hoặc JSONL 1 dòng `{"id","s","f","w","x"}` kèm sổ cái chỉ-nối-cuối-file `ISSUES_LEDGER.md`.
5. **Tách Fallback sang Tầng 3 Lazy-Load & Nén Metadata Cực Đại:**
   - Tách toàn bộ lệnh dự phòng CLI độc lập sang `ai-flow-fallback.md` (chỉ đọc khi thiếu `ai-flow.ps1` → `0` token ở 100% lượt chạy chuẩn), kéo tổng dung lượng 11 `SKILL.md` xuống còn **`~7.570` tok** (`~688` tok/skill — **giảm ~70% tổng thể dù tăng từ 10 lên 11 skill, tương đương giảm ~72.5% mỗi skill** và **giảm ~60% thuế YAML/skill so với `v1`**).

## 2. Bảng 11 Skill Chính Thức (v4 — 1-to-1)

| Skill | Đường dẫn nguồn (Repo) | Đường dẫn cài đặt (Global) | Quyết định kiến trúc & Tối ưu chính (v4) |
|---|---|---|---|
| `orchestrator` | `antigravity-skills/orchestrator/SKILL.md` | `%USERPROFILE%\.gemini\config\skills\orchestrator\SKILL.md` | **Meta-skill điều phối trung tâm:** phân tầng **Tier S / M / L**, khóa đặc tả 1-turn qua `spec-claude -Targets`, cô lập nhánh song song bằng `wave-init` / `wave-merge` (`OwnedFiles`) hoặc `run_workflow` và hội tụ bằng `audit-dual`. |
| `max-optimize` | `antigravity-skills/max-optimize/SKILL.md` | `%USERPROFILE%\.gemini\config\skills\max-optimize\SKILL.md` | Vòng lặp hoàn hảo 6 chiều tới `PERFECT_CONVERGED`: hỗ trợ `audit-* -Preset optimize -Targets` (`<= 15` file) hoặc **4 Shard song song** (`> 15` file, giữ handle `h(delta)`), Vòng 2+ quét **Delta Slice + 1-hop caller**, và bắt buộc qua **1 vòng Fresh Cold-Eye trên `-FullCumulative -Targets`**. |
| `gemini-claude-codex` | `antigravity-skills/gemini-claude-codex/SKILL.md` | `%USERPROFILE%\.gemini\config\skills\gemini-claude-codex\SKILL.md` | Pipeline 3 model chạy xuyên đêm: `spec-claude` 1-turn khóa `DESIGN_SPEC.md`, cắt lát đặc tả theo Milestone, lọc sửa nhanh 4 cổng an toàn, `audit-claude -Preset signoff` và `overnight-runner.ps1` v4 (đo chính xác weighted token `agy`/`codex`/`claude`). |
| `claude-anti` | `antigravity-skills/claude-anti/SKILL.md` | `%USERPROFILE%\.gemini\config\skills\claude-anti\SKILL.md` | Pipeline 2 model **Claude ↔ Gemini** (không cần Codex): `spec-claude` + `audit-claude` giữ 90% KV Cache, cắt lát Milestone, lọc sửa nhanh 4 cổng và tranh biện 1-turn qua `ask-claude -Preset fix-plan` + `ISSUES_LEDGER.md`. |
| `claude-codex` | `antigravity-skills/claude-codex/SKILL.md` | `%USERPROFILE%\.gemini\config\skills\claude-codex\SKILL.md` | Gemini điều phối 0-chạm: `spec-claude -Preset plan` lập `CLAUDE_PLAN.md` → auto-pack `TARGET_SLICE.md` cho `ask-codex -Mode write` → **Phase 3 chạy `audit-dual` 1-turn (`claude` + `codex` song song)** tới khi cả 2 cùng `APPROVED_NO_ISSUES`. |
| `codex` | `antigravity-skills/codex/SKILL.md` | `%USERPROFILE%\.gemini\config\skills\codex\SKILL.md` | Gemini thiết kế + trích xuất 0-token `REPO_MAP.md + TARGET_SLICE.md` bơm thẳng vào `ask-codex -Mode write` (giảm 50%–75% vòng tìm kiếm của Codex) + hỗ trợ `wave-init` / `wave-merge`. |
| `claude` | `antigravity-skills/claude/SKILL.md` | `%USERPROFILE%\.gemini\config\skills\claude\SKILL.md` | Giao trọn gói 100% cho `claude -p` trong 1 turn qua `delegate-claude` (lưu file tạm hoàn toàn ở `$env:TEMP`, khóa ghi vào `$ProjectDir`, giữ workspace sạch tuyệt đối 100%). |
| `codex-review` | `antigravity-skills/codex-review/SKILL.md` | `%USERPROFILE%\.gemini\config\skills\codex-review\SKILL.md` | Vòng lặp review chỉ đọc 1-turn qua `audit-codex` (tự nhận diện 4 scope, thoát tức thì `NO_CHANGES` ở 0 CLI token, snapshot lọc sạch secret đã stage `< 40 ms`, delta + 1-hop caller) tới `APPROVED_NO_ISSUES`. |
| `claude-codex-review` | `antigravity-skills/claude-codex-review/SKILL.md` | `%USERPROFILE%\.gemini\config\skills\claude-codex-review\SKILL.md` | Mở màn 1-turn bằng `audit-dual` (Claude + Codex quét đồng thời), gộp nhanh 1 lượt `low` khi chỉ có lỗi `[P2]` nhỏ (`<= 15` dòng diff), hội tụ qua `audit-codex` và khóa sổ bằng `audit-claude -FullCumulative`. |
| `skill-update` | `antigravity-skills/skill-update/SKILL.md` | `%USERPROFILE%\.gemini\config\skills\skill-update\SKILL.md` | Đồng bộ trọn gói không phá hủy qua `ai-flow.ps1 -Action sync-skills` (làm sạch từng thư mục con được quản lý, bảo toàn `humanizer`/`stop-slop`, chép `ai-flow.ps1` + `ai-flow-fallback.md`), kiểm tra YAML + bảng 1-to-1 + XML SVG + `node --check script.js` rồi push cả 2 repo. |
| `agy-review` | `claude-code-skills/agy-review/SKILL.md` | `%USERPROFILE%\.claude\skills\agy-review\SKILL.md` | Chiều ngược lại trong **Claude Code**: chạy `audit-agy` (hoặc Bash độc lập có kiểm tra diff rỗng + `"status": "SUCCESS"`), ép `--json-schema`, đọc `.structured_output` và dừng ngay khi `[P0]`/`[P1] = 0`. |

## 3. Quy trình đồng bộ chuẩn (`sync-skills`)

1. Chạy `& "D:\ai-review-skills\scripts\ai-flow.ps1" -Action sync-skills -SkillsRepo "D:\ai-review-skills" -WebRepo "D:\W3bPro5"` để đồng bộ skill toàn cục + `%USERPROFILE%\.gemini\config\ai-flow.ps1` + `ai-flow-fallback.md` và tự động kiểm tra YAML, bảng `CHAT_CONTEXT.md`, XML của mọi file `.svg` và `node --check` trên `D:\W3bPro5\script.js`.
2. Commit & push cả hai repository (`D:\ai-review-skills` và `D:\W3bPro5`) lên `origin/main` với commit message tiếng Anh súc tích.
