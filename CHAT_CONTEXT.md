# Chat Context & Design Notes

> Reference conversation: [Original Setup Chat](conversation://58ffc9ca-f701-4618-ad4e-ee2c2629e2f0)
> Repository: https://github.com/hothiennhan021/ai-review-skills

Tài liệu này tóm tắt toàn bộ bối cảnh, triết lý phân vai giữa 3 model và các quyết định đã chốt trong phiên thiết lập ban đầu, giúp các phiên chat mới mở trong Project `D:\ai-review-skills` nắm ngay ngữ cảnh mà không cần đọc lại từ đầu.

## 1. Triết lý phân vai 3 model (Tối ưu chi phí & độ chính xác)

Được đúc kết cho các đồ án kỹ thuật / thiết kế SoC (RTL, Verilog/SystemVerilog, FPGA, phần mềm hệ thống):

- **Claude (`claude -p`) — Bộ não chính (Chief Architect):**
  - Độ chính xác thiết kế cao nhất nhưng tốn chi phí nhất → **chỉ dùng cho phần "dùng não"**: lên kiến trúc/spec, chia milestone, và phân tích các báo cáo review từ Codex để chốt cách sửa.
  - Luôn chạy **read-only** (`--permission-mode plan --no-session-persistence --disallowedTools "Edit,Write,NotebookEdit"`), không trực tiếp sửa file.
  - **Tiết kiệm tối đa token Claude:** không để Claude tự quét cả repo; dùng Codex `read-only` tóm tắt repo thành `.md` gọn rồi mới đưa Claude đọc.
- **Codex / GPT (`gpt-6.2-sol`) — Thanh tra & Trinh sát (Stage 1) / Công nhân dự phòng chạy đêm (Stage 2):**
  - Chạy mặc định ở **`gpt-6.2-sol`** mức **`model_reasoning_effort="medium"`**.
  - Ở Stage 1: tuyệt đối **chỉ đọc** (`codex review` và `codex exec -s read-only`).
  - Ở Stage 2 (chỉ kích hoạt qua `scripts/overnight-runner.ps1` khi Gemini chạm ngưỡng ~70% để chừa ~20% buffer): `gpt-6.2-sol` tiếp quản làm worker theo `.ai-workflow/STATE.md` + `DESIGN_SPEC.md`, và **Claude** review thay (không để GPT tự review bài của mình) cho tới khi chạm ngưỡng ~70% GPT thì dừng sạch.
- **Gemini / Neon (Antigravity) — Công nhân thi công & Điều phối (Orchestrator & Strict Worker):**
  - Chi phí rẻ nhất, ngữ cảnh rộng, chạy nhanh → gánh phần lớn việc "tay chân": chuẩn hóa prompt, viết code theo đúng `SPEC.md`/`FIX_PLAN`, nối dây, viết & chạy testbench/build/sim, sửa lỗi theo đúng chỉ đạo của Claude, điều phối vòng lặp treo qua đêm.
  - **Không vượt quyền:** không tự ý thay đổi kiến trúc/spec hoặc tự quyết hướng sửa thiết kế khi Codex báo lỗi.

## 2. Các Skill đã xây dựng & quyết định chốt

| Skill | Đường dẫn nguồn (Repo) | Đường dẫn cài đặt (Global) | Quyết định chính |
|---|---|---|---|
| `codex-review` | `antigravity-skills/codex-review/SKILL.md` | `%USERPROFILE%\.gemini\config\skills\codex-review\SKILL.md` | Giữ **duy nhất 1 skill** Codex review (đã gộp & xóa bản cũ). Chạy mức `medium`, treo tự động không hỏi giữa chừng, sửa sạch cả lỗi vặt `[P0]`/`[P1]`/`[P2]` đến khi Codex trả `APPROVED_NO_ISSUES` (cầu chì deadlock 8 vòng). |
| `claude-codex-review` | `antigravity-skills/claude-codex-review/SKILL.md` | `%USERPROFILE%\.gemini\config\skills\claude-codex-review\SKILL.md` | Quy trình 3 pha tự động: **Claude nhận lệnh đầu tiên** tạo `REVIEW_PLAN.md` cực chi tiết (kèm `DO-NOTs` & Codex prompt) → **Codex** lặp strict tới `APPROVED_NO_ISSUES` → **Claude** review chốt lần cuối. |
| `gemini-claude-codex` | `antigravity-skills/gemini-claude-codex/SKILL.md` | `%USERPROFILE%\.gemini\config\skills\gemini-claude-codex\SKILL.md` | Pipeline treo qua đêm (mặc định `medium`: Neon / Opus 5.5 / `gpt-6.2-sol`, dùng kèm `/goal`). **Claude nhận lệnh gốc đầu tiên** tạo `PLAN_PROMPT.md` & `DESIGN_SPEC.md` siêu chi tiết chống lệch ý; Codex `read-only` quét repo theo scout prompt xuất `PROJECT_SUMMARY.md` + review 2 vòng/milestone; đi kèm `scripts/overnight-runner.ps1` (Gemini ~70% → `gpt-6.2-sol` ~70% → dừng sạch). |
| `claude-anti` | `antigravity-skills/claude-anti/SKILL.md` | `%USERPROFILE%\.gemini\config\skills\claude-anti\SKILL.md` | Pipeline 2 model không cần Codex: **Claude nhận lệnh gốc đầu tiên** tạo `PLAN_PROMPT.md` siêu chi tiết → Gemini tóm tắt & phản biện thiết kế → Claude khóa `DESIGN_SPEC.md` → vòng lặp liên tục Claude Review ↔ Gemini Rebuttal ↔ Claude Decision ↔ Gemini Fix. |
| `claude-anti` | `antigravity-skills/claude-anti/SKILL.md` | `%USERPROFILE%\.gemini\config\skills\claude-anti\SKILL.md` | Pipeline 2 model tự động trên Antigravity (không dùng Codex): Claude thiết kế → Gemini review & phân tích → Claude chốt spec → Gemini làm theo & xuất báo cáo `.md` gọn → lặp liên tục **Claude review → Gemini phản biện → Claude chốt → Gemini sửa** tới khi `MILESTONE_APPROVED` / `PROJECT_COMPLETE`. |
| `claude` | `antigravity-skills/claude/SKILL.md` | `%USERPROFILE%\.gemini\config\skills\claude\SKILL.md` | Gọi thẳng `claude -p --permission-mode bypassPermissions` để **Claude làm 100%** từ thiết kế, sửa file đến chạy test; **Gemini gửi kèm tóm tắt ngữ cảnh phiên chat hiện tại + prompt nguyên văn** và tuyệt đối không đụng vào code/file (trigger ngắn: `claude`, `"gọi claude"`, `"nhờ claude"`, `"call claude"`). |
| `codex` | `antigravity-skills/codex/SKILL.md` | `%USERPROFILE%\.gemini\config\skills\codex\SKILL.md` | Đảo vai giống `claude-anti`: **Gemini** làm bộ não lên spec, giao việc và review (không sửa code trực tiếp); **Codex (`codex exec --full-auto`, `medium`)** làm công nhân chính viết code, sửa lỗi và chạy test → lặp liên tục **Gemini review → Codex phản biện/sửa → Gemini chốt** tới khi duyệt xong. |
| `claude-codex` | `antigravity-skills/claude-codex/SKILL.md` | `%USERPROFILE%\.gemini\config\skills\claude-codex\SKILL.md` | Gemini chỉ điều phối và gửi kèm ngữ cảnh (không đụng code): **Claude (read-only)** phân tích và viết `CLAUDE_PLAN.md` → **Codex (`--full-auto`, `medium`)** thi công và chạy verify → lặp **Claude + Codex review song song → Codex sửa & verify** tới khi cả 2 cùng trả `APPROVED_NO_ISSUES`. |
| `max-optimize` | `antigravity-skills/max-optimize/SKILL.md` | `%USERPROFILE%\.gemini\config\skills\max-optimize\SKILL.md` | Vòng lặp tối ưu tuyệt đối 6 chiều (Correctness, Efficiency, Architecture, Safety, Tests, Polish) kèm chốt chặn chống tụt lùi (`BASELINE.md`) lặp tới `PERFECT_CONVERGED`. Hỗ trợ chọn chuỗi model phân cấp (**Model 1** làm não giao việc xuống **Model 2 / Model 3**), hoặc mặc định dùng **100% model gốc hiện tại** (kèm subagent đối kháng) nếu không chỉ định model. |
| `skill-update` | `antigravity-skills/skill-update/SKILL.md` | `%USERPROFILE%\.gemini\config\skills\skill-update\SKILL.md` | Meta-skill tự động hóa toàn bộ quy trình thêm/sửa/đổi tên/xóa skill: đồng bộ global, cập nhật `README.md` (EN), `assets/workflows.svg`, `CHAT_CONTEXT.md`, cập nhật Web Profile (`D:\W3bPro5` gồm SVG riêng + `script.js`), rồi commit & push cả 2 repo. |
| `agy-review` | `claude-code-skills/agy-review/SKILL.md` | `%USERPROFILE%\.claude\skills\agy-review\SKILL.md` | Chiều ngược lại cho **Claude Code**: gọi `agy -p --mode plan --disable-slash-commands` làm reviewer read-only chống spam. |

## 3. Quy trình bắt buộc mỗi lần thêm/sửa skill và push Git

Mỗi khi thêm mới hoặc chỉnh sửa skill trong `D:\ai-review-skills`, luôn làm đủ 3 bước đồng bộ:
1. **Đồng bộ thư mục global:** copy sang `%USERPROFILE%\.gemini\config\skills\` (Antigravity) hoặc `%USERPROFILE%\.claude\skills\` (Claude Code).
2. **Cập nhật repo `D:\ai-review-skills`:** cập nhật [README.md](file:///d:/ai-review-skills/README.md) (tiếng Anh), sơ đồ tổng [assets/workflows.svg](file:///d:/ai-review-skills/assets/workflows.svg), và `CHAT_CONTEXT.md`, rồi `git commit && git push`.
3. **Cập nhật Web Profile (`D:\W3bPro5` → `hothiennhan021.github.io`):** tạo/cập nhật file sơ đồ riêng `assets/skill-<name>.svg`, cập nhật `skillImages` và số lượng skill trong `script.js`, rồi `git commit && git push`.
