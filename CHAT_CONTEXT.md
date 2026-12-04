# Chat Context & Design Notes

> Reference conversation: [Original Setup Chat](conversation://58ffc9ca-f701-4618-ad4e-ee2c2629e2f0)
> Repository: https://github.com/hothiennhan021/ai-review-skills

Tài liệu này tóm tắt toàn bộ bối cảnh, kiến trúc **Orchestrator + 4 tầng tối ưu Token (v2)** và bảng phân vai chính thức của **11 Agent Skills** trong `D:\ai-review-skills`.

## 1. Triết lý phân vai 3 model & 4 tầng tối ưu Token (v2)

1. **Claude (`claude -p`) — Bộ não chính (Chief Architect & Final Judge):**
   - Chạy chế độ **0-Tool Pure Brain** (`--tools "" --disable-slash-commands --strict-mcp-config --no-chrome --exclude-dynamic-system-prompt-sections --no-session-persistence --effort medium`) khi đọc digest `.md` qua `stdin` → cắt ngay 10k–20k token schema thừa, khóa cứng 1 turn và giữ nguyên **90% KV Prompt Cache** qua mọi vòng sửa code.
   - Khi cần tra cứu dòng lẻ lúc review code, chỉ mở tối thiểu `--permission-mode plan --tools "Read,Grep,Glob"`.
2. **Codex / GPT (`gpt-6.2-sol`) — Trinh sát / Thanh tra / Công nhân thực thi gọn:**
   - Luôn chạy kèm `-c 'mcp_servers={}'` (và `--ephemeral` cho `codex exec`) để tắt sạch overhead MCP ngoài; bơm sẵn **Pre-sliced Context Pack** qua `stdin` (`-`) để giảm số vòng lặp shell nội bộ từ ~15–20 bước xuống 2–3 bước (`low` cho quét repo, `medium` cho code/review, `high` chỉ khi gỡ lỗi `[P0]` hóc búa).
3. **Gemini / Antigravity — Điều phối viên trung tâm, Tường lửa ngữ cảnh & Strict Worker:**
   - Giữ luồng chính mỏng (`< 40k` token) bằng cách đẩy việc quét nhiều file / phân mảnh kiểm định sang `run_workflow` (`parallel()`, `workspace="branch"`) và subagent phân tầng (`flash_lite` / `flash` cho việc cơ học, `inherit` cho bắt lỗi sâu).
   - Nén mọi log build/test/sim tại biên Shell xuống `< 40` dòng khử trùng lặp và xếp mọi prompt theo thứ tự **Static-Prefix First** kèm sổ cái chỉ-nối-thêm `ISSUES_LEDGER.md`.

## 2. Bảng 11 Skill Chính Thức (v2)

| Skill | Đường dẫn nguồn (Repo) | Đường dẫn cài đặt (Global) | Quyết định kiến trúc & Tối ưu chính |
|---|---|---|---|
| `orchestrator` | `antigravity-skills/orchestrator/SKILL.md` | `%USERPROFILE%\.gemini\config\skills\orchestrator\SKILL.md` | **Meta-skill điều phối trung tâm:** kiểm tra Pre-flight CLI, phân loại độ khó **Tier S / M / L**, chia **DAG theo Wave** (chạy song song các nhánh độc lập `owned_files` qua `run_workflow` / `--worktree`) và tự chọn profile `native` / `eco` / `balanced` / `council`. |
| `max-optimize` | `antigravity-skills/max-optimize/SKILL.md` | `%USERPROFILE%\.gemini\config\skills\max-optimize\SKILL.md` | Vòng lặp hoàn hảo 6 chiều tới `PERFECT_CONVERGED`: Vòng 1 dùng `run_workflow` `parallel()` mở **3–4 Shard kiểm định đồng thời** (Logic, Concurrency, Security, UI/Perf) ép JSON Schema; Vòng 2+ quét **Delta Slice** + chốt 1 vòng Cold-Eye toàn cục kèm `BASELINE.md` & `ISSUES_LEDGER.md`. |
| `gemini-claude-codex` | `antigravity-skills/gemini-claude-codex/SKILL.md` | `%USERPROFILE%\.gemini\config\skills\gemini-claude-codex\SKILL.md` | Pipeline 3 model chạy xuyên đêm: thêm Fast-Path (<= 2 file), Wave Milestone, Claude `--tools ""`, Codex `low` scout + `-c 'mcp_servers={}' --ephemeral`, và `scripts/overnight-runner.ps1` v2 (Pre-flight check, đóng `stdin`, `--disable-slash-commands`, chống kẹt Zero-Progress 2 turn). |
| `claude-anti` | `antigravity-skills/claude-anti/SKILL.md` | `%USERPROFILE%\.gemini\config\skills\claude-anti\SKILL.md` | Pipeline 2 model **Claude ↔ Gemini** (không cần Codex): Fast-Path cho task nhỏ, Claude 0-tool brain + bảo toàn 90% KV Cache (`--exclude-dynamic-system-prompt-sections`), vòng lặp tranh biện quản lý qua `ISSUES_LEDGER.md`. |
| `claude-codex` | `antigravity-skills/claude-codex/SKILL.md` | `%USERPROFILE%\.gemini\config\skills\claude-codex\SKILL.md` | Gemini điều phối 0-chạm: Claude lập `CLAUDE_PLAN.md` → Codex thi công (`--full-auto --ephemeral`) → **Phase 3 chạy song song `claude` và `codex review` bằng Background Job** (giảm ~50% thời gian chờ) tới khi cả 2 cùng `APPROVED_NO_ISSUES`. |
| `codex` | `antigravity-skills/codex/SKILL.md` | `%USERPROFILE%\.gemini\config\skills\codex\SKILL.md` | Gemini làm não + đóng gói sẵn **Pre-sliced Context Pack** bơm qua `stdin` (giảm 50%–75% vòng shell của Codex) + hỗ trợ `--worktree` Wave; Codex viết code & chạy test chính. |
| `claude` | `antigravity-skills/claude/SKILL.md` | `%USERPROFILE%\.gemini\config\skills\claude\SKILL.md` | Giao trọn gói 100% cho `claude -p` qua `stdin` (`@'...'@`) kèm ngữ cảnh phiên chat gọn và bộ cờ cắt sạch overhead (`--disable-slash-commands --strict-mcp-config --no-chrome --exclude-dynamic-system-prompt-sections`). |
| `codex-review` | `antigravity-skills/codex-review/SKILL.md` | `%USERPROFILE%\.gemini\config\skills\codex-review\SKILL.md` | Vòng lặp `codex review -c 'mcp_servers={}' ... -` chỉ đọc tới `APPROVED_NO_ISSUES`, truyền prompt theo thứ tự **Static-Prefix First** và sổ cái `ISSUES_LEDGER.md` chống bắt lặp lỗi. |
| `claude-codex-review` | `antigravity-skills/claude-codex-review/SKILL.md` | `%USERPROFILE%\.gemini\config\skills\claude-codex-review\SKILL.md` | Mở đầu bằng **Hội đồng quét song song** (Claude + Codex chạy đồng thời lượt 1), hội tụ qua vòng Codex gọn + `ISSUES_LEDGER.md` và khóa sổ bằng Claude sign-off. |
| `skill-update` | `antigravity-skills/skill-update/SKILL.md` | `%USERPROFILE%\.gemini\config\skills\skill-update\SKILL.md` | Meta-skill đồng bộ trọn gói: cập nhật `SKILL.md`, copy sang global (`.gemini` / `.claude` / `.agents`), cập nhật `README.md`, `assets/workflows.svg`, `CHAT_CONTEXT.md`, Web Profile (`D:\W3bPro5` SVG + `index.html` + `script.js`), kiểm tra cú pháp XML/JS và push cả 2 repo. |
| `agy-review` | `claude-code-skills/agy-review/SKILL.md` | `%USERPROFILE%\.claude\skills\agy-review\SKILL.md` | Chiều ngược lại trong **Claude Code**: gọi `agy -p --mode plan --disable-slash-commands --json-schema` đóng `stdin`, nhận kết quả JSON cô đọng với cổng dừng ngay khi hết lỗi `[P0]`/`[P1]`. |

## 3. Quy trình bắt buộc mỗi lần thêm/sửa skill và push Git

1. **Đồng bộ thư mục global:** copy sang `%USERPROFILE%\.gemini\config\skills\` (Antigravity) và `%USERPROFILE%\.claude\skills\` (kèm `%USERPROFILE%\.agents\skills\` nếu có).
2. **Cập nhật repo `D:\ai-review-skills`:** cập nhật [README.md](file:///d:/ai-review-skills/README.md) (tiếng Anh), sơ đồ tổng [assets/workflows.svg](file:///d:/ai-review-skills/assets/workflows.svg), và [CHAT_CONTEXT.md](file:///d:/ai-review-skills/CHAT_CONTEXT.md), kiểm tra XML hợp lệ rồi commit & push.
3. **Cập nhật Web Profile (`D:\W3bPro5` → `hothiennhan021.github.io`):** tạo/cập nhật `assets/skill-<name>.svg`, số lượng skill trong `index.html` và `script.js`, chạy `node --check`, rồi commit & push.
