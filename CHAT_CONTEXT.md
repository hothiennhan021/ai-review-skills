# Chat Context & Design Notes (v3)

> Reference conversation: [Original Setup Chat](conversation://58ffc9ca-f701-4618-ad4e-ee2c2629e2f0) | [v3 Zero-Loss Token Optimization](conversation://bcee1f32-fcaa-4513-9ed8-5364112000eb)
> Repository: https://github.com/hothiennhan021/ai-review-skills

Tài liệu này tóm tắt kiến trúc **Zero-Loss Token Optimization (v3)** cùng bảng phân vai chính thức của **11 Agent Skills** và bộ máy thực thi 0-token [`scripts/ai-flow.ps1`](./scripts/ai-flow.ps1) (`%USERPROFILE%\.gemini\config\ai-flow.ps1`).

## 1. Động cơ `ai-flow.ps1` (0 LLM Token) & 5 Chuẩn Tối Ưu Token v3

1. **Động cơ tất định `scripts/ai-flow.ps1` (`0` LLM token):**
   - Đồng bộ `.NET` CWD trên PowerShell 5.1, ghi UTF-8 No-BOM, đóng gói handle-safe qua `cmd.exe /d /s /c` (tách riêng `-o` và `stdout` chống xung đột file lock), chụp warm Git snapshot `< 40 ms` qua `GIT_INDEX_FILE` + `core.excludesFile` (loại trừ tuyệt đối `.env*`/private key khỏi `.git/objects/` nhưng vẫn theo dõi `.env.example`, hỗ trợ cả thư mục chưa có Git qua `.ai-workflow/shadow.git`), trích xuất diff liên vòng kèm caller 1-hop, cắt lát đặc tả theo Milestone (`pack -Milestone`), tạo detached worktree an toàn trên cây bẩn (`wave-init` / `wave-merge`) và nén log kiểm thử (`verify`).
2. **Claude (`claude.exe -p`) — Clean-CWD 0-Tool Brain & 90% KV Cache:**
   - Luôn truyền `--tools=""` (có dấu `=`, tránh lỗi nuốt cờ trên PS 5.1) và chạy từ thư mục sạch `C:\Users\Public\ai-flow-clean-cwd` kết hợp `--exclude-dynamic-system-prompt-sections` → triệt tiêu `git status` biến động ở đầu `messages[0]`, giữ nguyên **90% KV Prompt Cache** qua mọi vòng lặp.
3. **Codex (`codex.exe exec`) — Native Rust Binary & Tắt Sạch Bloat:**
   - Gọi trực tiếp `codex.exe` kèm `--ephemeral -c "mcp_servers={}" -c "plugins={}" -c "notify=[]" --disable plugins --disable apps --disable browser_use --disable computer_use --disable image_generation` (tiết kiệm `3.000–8.000` cold input token/lệnh; dùng `-s workspace-write -c "approval_policy='never'"` thay cho `--full-auto` đã bị gỡ).
4. **Antigravity Headless (`agy.exe`) & Strict JSON Schema / JSONL:**
   - Đặt toàn bộ cờ trước `-p` (hoặc bỏ `-p` khi truyền `stdin` sau khi kiểm tra chuỗi khác rỗng), dùng `--output-format json --json-schema .ai-workflow/strict-schema.json` và đọc từ `.structured_output`. Các vòng review CLI xuất `APPROVED_NO_ISSUES` hoặc JSONL 1 dòng `{"id","s","f","w","x"}` kèm sổ cái chỉ-nối-cuối-file `ISSUES_LEDGER.md`.
5. **Cắt Giảm Thuế Prompt Tĩnh (`-55,6%` YAML Description, `-43,9%` Body):**
   - Toàn bộ 11 `description` được rút gọn về cấu trúc 3 phần sắc gọn (phân vai Build/Review + giữ nguyên 100% từ khóa kích hoạt Anh/Việt + 1 ranh giới phủ định rõ ràng).

## 2. Bảng 11 Skill Chính Thức (v3 — 1-to-1)

| Skill | Đường dẫn nguồn (Repo) | Đường dẫn cài đặt (Global) | Quyết định kiến trúc & Tối ưu chính (v3) |
|---|---|---|---|
| `orchestrator` | `antigravity-skills/orchestrator/SKILL.md` | `%USERPROFILE%\.gemini\config\skills\orchestrator\SKILL.md` | **Meta-skill điều phối trung tâm:** phân tầng **Tier S / M / L**, khóa đặc tả Wave ngay ở Call #1 (`map -Targets`), cô lập nhánh song song bằng `wave-init` / `wave-merge` (`OwnedFiles`) hoặc `run_workflow` và tự chọn profile `native` / `eco` / `balanced` / `council`. |
| `max-optimize` | `antigravity-skills/max-optimize/SKILL.md` | `%USERPROFILE%\.gemini\config\skills\max-optimize\SKILL.md` | Vòng lặp hoàn hảo 6 chiều tới `PERFECT_CONVERGED`: Vòng 1 mở **4 Shard song song**, tái sử dụng handle `h(delta)` trong cùng phiên `run_workflow`, Vòng 2+ quét **Delta Slice + 1-hop caller**, và bắt buộc qua **1 vòng Fresh Cold-Eye trên `-FullCumulative`** trước khi chốt. |
| `gemini-claude-codex` | `antigravity-skills/gemini-claude-codex/SKILL.md` | `%USERPROFILE%\.gemini\config\skills\gemini-claude-codex\SKILL.md` | Pipeline 3 model chạy xuyên đêm: Grounded Call #1 khóa `DESIGN_SPEC.md`, cắt lát đặc tả theo Milestone (`pack -Milestone`), lọc sửa nhanh 4 cổng an toàn, và `overnight-runner.ps1` v3 (đồng bộ `.NET` CWD, cold-start `-Prompt`, đo chính xác weighted token `agy`/`codex`/`claude`). |
| `claude-anti` | `antigravity-skills/claude-anti/SKILL.md` | `%USERPROFILE%\.gemini\config\skills\claude-anti\SKILL.md` | Pipeline 2 model **Claude ↔ Gemini** (không cần Codex): Clean-CWD `--tools=""` giữ 90% KV Cache, cắt lát Milestone, lọc sửa nhanh 4 cổng và tranh biện qua `ISSUES_LEDGER.md` nối cuối file. |
| `claude-codex` | `antigravity-skills/claude-codex/SKILL.md` | `%USERPROFILE%\.gemini\config\skills\claude-codex\SKILL.md` | Gemini điều phối 0-chạm: Grounded Call #1 lập `CLAUDE_PLAN.md` → bơm kèm `TARGET_SLICE.md` cho Codex thi công → **Phase 3 chạy `parallel-review` (`claude` + `codex` UTF-8 handle-safe)** tới khi cả 2 cùng `APPROVED_NO_ISSUES`. |
| `codex` | `antigravity-skills/codex/SKILL.md` | `%USERPROFILE%\.gemini\config\skills\codex\SKILL.md` | Gemini thiết kế + trích xuất 0-token `REPO_MAP.md + TARGET_SLICE.md` (giảm 50%–75% vòng tìm kiếm của Codex) + hỗ trợ `wave-init` / `wave-merge`; Codex plugin-stripped thi công và chạy test. |
| `claude` | `antigravity-skills/claude/SKILL.md` | `%USERPROFILE%\.gemini\config\skills\claude\SKILL.md` | Giao trọn gói 100% cho `claude -p` qua `ask-claude -Profile write -ZeroTouchTemp` (lưu file tạm hoàn toàn ở `$env:TEMP`, giữ `$ProjectDir` sạch tuyệt đối 100%). |
| `codex-review` | `antigravity-skills/codex-review/SKILL.md` | `%USERPROFILE%\.gemini\config\skills\codex-review\SKILL.md` | Vòng lặp review chỉ đọc bằng `slice-diff` (4 scope + cô lập `--commit` tổ tiên + snapshot bảo mật `< 40 ms`) + `ask-codex -Mode readonly` + kiểm tra `-FullCumulative` cuối vòng tới `APPROVED_NO_ISSUES`. |
| `claude-codex-review` | `antigravity-skills/claude-codex-review/SKILL.md` | `%USERPROFILE%\.gemini\config\skills\claude-codex-review\SKILL.md` | Mở màn bằng `parallel-review` (Claude + Codex quét đồng thời), hỗ trợ gộp nhanh 1 lượt `low` khi chỉ có lỗi `[P2]` nhỏ (`<= 15` dòng diff), hội tụ qua Codex delta và khóa sổ bằng Claude 0-tool. |
| `skill-update` | `antigravity-skills/skill-update/SKILL.md` | `%USERPROFILE%\.gemini\config\skills\skill-update\SKILL.md` | Đồng bộ trọn gói không phá hủy qua `ai-flow.ps1 -Action sync-skills` (bảo toàn các skill ngoài như `humanizer`/`stop-slop`), kiểm tra YAML + bảng 1-to-1 + XML SVG + `node --check script.js` rồi push cả 2 repo. |
| `agy-review` | `claude-code-skills/agy-review/SKILL.md` | `%USERPROFILE%\.claude\skills\agy-review\SKILL.md` | Chiều ngược lại trong **Claude Code**: gọi `agy --mode plan --disable-slash-commands --output-format json --json-schema` (có chốt chặn `stdin` rỗng), đọc `.structured_output` và dừng ngay khi `[P0]`/`[P1] = 0`. |

## 3. Quy trình đồng bộ chuẩn (`sync-skills`)

1. Chạy `& "D:\ai-review-skills\scripts\ai-flow.ps1" -Action sync-skills -SkillsRepo "D:\ai-review-skills" -WebRepo "D:\W3bPro5"` để đồng bộ skill toàn cục + `%USERPROFILE%\.gemini\config\ai-flow.ps1` và tự động kiểm tra YAML, bảng `CHAT_CONTEXT.md`, XML của mọi file `.svg` và `node --check` trên `D:\W3bPro5\script.js`.
2. Commit & push cả hai repository (`D:\ai-review-skills` và `D:\W3bPro5`) lên `origin/main` với commit message tiếng Anh súc tích.
