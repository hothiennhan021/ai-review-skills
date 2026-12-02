# AI Review & Tri-Model Orchestration Skills

Bộ sưu tập các custom **Agent Skills** dùng chung cho **Google Antigravity** và **Claude Code** để phối hợp đa mô hình (**Gemini + Claude + Codex/GPT**) theo cơ chế đọc-only reviewer, phân quyền rõ ràng, chống spam review và có thể treo tự động qua đêm.

## Danh sách Skills

| Skill | Chạy trên | Cơ chế chính | Phù hợp khi |
|---|---|---|---|
| [`codex-review`](./antigravity-skills/codex-review/SKILL.md) | **Antigravity** | Gọi `codex review` (mức `medium`, read-only) lặp tự động không hỏi người dùng, sửa sạch cả `[P0]`/`[P1]`/`[P2]` đến khi Codex duyệt `APPROVED_NO_ISSUES`. | Review & đánh bóng code nhanh gọn với 1 reviewer Codex. |
| [`claude-codex-review`](./antigravity-skills/claude-codex-review/SKILL.md) | **Antigravity** | Quy trình 3 pha: **Claude** review lần đầu → **Codex** review-fix lặp tới `APPROVED_NO_ISSUES` → **Claude** review chốt lần cuối. | Review kỹ 2 tầng trước khi chốt PR / nộp bài / release. |
| [`gemini-claude-codex`](./antigravity-skills/gemini-claude-codex/SKILL.md) | **Antigravity** | **Claude** làm bộ não duy nhất (thiết kế + chốt cách sửa, không đụng file); **Codex** chỉ đọc (tóm tắt repo ra `.md` tiết kiệm token Claude + review 2 vòng/milestone); **Gemini** nhận prompt và thi công đúng lệnh Claude xuyên suốt không hỏi giữa chừng. | Treo máy làm trọn vẹn đồ án / dự án dài qua đêm (kết hợp `/goal`). |
| [`claude-anti`](./antigravity-skills/claude-anti/SKILL.md) | **Antigravity** | Pipeline 2 model (**Claude + Gemini**, không dùng Codex): **Claude** làm não lên thiết kế → **Gemini** review & phân tích → **Claude** phân tích lại và chốt spec → **Gemini** thi công và xuất `.md` gọn → lặp liên tục **Claude review → Gemini phản biện → Claude chốt → Gemini sửa** tới khi xong. | Dự án / tính năng muốn chạy tự động 2 chiều Claude ↔ Gemini có phản biện, không cần Codex. |
| [`agy-review`](./claude-code-skills/agy-review/SKILL.md) | **Claude Code** | Gọi Antigravity CLI (`agy -p --mode plan`) làm reviewer read-only cho Claude Code với chốt chặn chống spam. | Đang code chính bằng Claude Code nhưng muốn Antigravity phản biện độc lập. |

## Cấu trúc thư mục

```text
ai-review-skills/
├── README.md
├── antigravity-skills/
│   ├── codex-review/SKILL.md
│   ├── claude-codex-review/SKILL.md
│   ├── gemini-claude-codex/SKILL.md
│   └── claude-anti/SKILL.md
└── claude-code-skills/
    └── agy-review/SKILL.md
```

## Cài đặt nhanh (Windows PowerShell)

Copy vào thư mục global skills của Antigravity và Claude Code:

```powershell
# Cài các skill cho Antigravity
Copy-Item -Recurse -Force ".\antigravity-skills\*" "$env:USERPROFILE\.gemini\config\skills\"

# Cài skill cho Claude Code
Copy-Item -Recurse -Force ".\claude-code-skills\*" "$env:USERPROFILE\.claude\skills\"
```

## Yêu cầu công cụ CLI

- **Antigravity CLI (`agy`)**: `irm https://antigravity.google/cli/install.ps1 | iex`
- **Codex CLI (`codex`)**: đã cài và đăng nhập sẵn (`codex review --help`)
- **Claude Code CLI (`claude`)**: đã cài và đăng nhập sẵn (`claude --help`)

## Cách gọi nhanh

- Trong **Antigravity**:
  - *"Chạy `codex-review` cho thay đổi hiện tại."*
  - *"Chạy `claude-codex-review` so với nhánh `main`."*
  - *`/goal chạy skill gemini-claude-codex để làm đồ án: <mô tả yêu cầu>`*
  - *`/goal chạy skill claude-anti để làm: <mô tả yêu cầu>`*
- Trong **Claude Code**:
  - `/agy-review` hoặc *"chạy `agy-review` rồi tự fix giúp mình"*
