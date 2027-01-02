# Kế hoạch 01-2027: trợ lý dữ liệu qua Claude CLI, lineage có link tới job và cấu hình

Ngày lập: 2027-01-02. Nối tiếp KE-HOACH-SAU-REVIEW.md.

Đã chốt 2027-01-02: không làm trợ lý sản phẩm riêng; Claude CLI chạy local trước (đánh giá + demo trên máy),
app trên EC2 giữ Bedrock, đưa CLI lên EC2 sau nếu còn thời gian.

## 0. Phạm vi báo cáo

| Giữ, viết sâu | Lược bỏ khỏi báo cáo (code vẫn giữ, không gỡ) |
|---|---|
| Data platform: nguồn -> landing -> silver -> gold / ontology (đã ổn, chỉ bổ sung lineage) | Phát hiện rủi ro (AML, gian lận thẻ, cấm vận) |
| Trợ lý dữ liệu (agent/loop.py + ontology + grounding) | Marketing / chiến dịch |
| | Kịch bản demo gợi ý (KICH-BAN-DEMO-GOI-Y.md) |
| Lineage đầu cuối có link tới job / entry / cấu hình | |

Lưu ý: tên đề tài trên phiếu giao nhiệm vụ có cụm "đánh giá phát hiện rủi ro". Bỏ hẳn chương rủi ro thì nên giữ
một mục ngắn (trợ lý trả lời câu hỏi rủi ro trên KG, có trích dẫn) để tên đề tài vẫn khớp nội dung.

## 1. Thay Bedrock bằng Claude CLI

### Hiện trạng
- `agent/loop.py` tự viết vòng lặp Messages API; `make_client` có 3 provider: `anthropic`, `bedrock`, `bedrock-runtime`
  (mặc định web: `bedrock-runtime`, Opus 4.6).
- Tool chạy trong tiến trình (`Tools.call`), grounding kiểm `[uid:..]/[triple:..]` so với `tools.seen_ids`.
- Đã có `agent/mcp_server.py` (stdio) bọc cùng bộ tool + `check_citations`.
- Tốn nhất: một lượt đánh giá 60 câu khoảng 4-6 USD, 20 phút, phải chạy tuần tự vì 429.

### Thiết kế: provider thứ tư `claude-cli`
Gọi `claude -p` dùng chính MCP server đã có, không viết lại tool:

```
claude -p "<câu hỏi>" --output-format stream-json --verbose \
  --system-prompt-file <RULES + catalog> --tools "" \
  --mcp-config <fingraph.json> --strict-mcp-config --allowedTools "mcp__fingraph__*" \
  --setting-sources "" --no-session-persistence --max-turns 12 --model opus
```

- `--tools ""` tắt mọi tool có sẵn (Bash, Read, Web...), chỉ còn tool FinGraph: trợ lý không đụng được máy chủ.
- Tiến trình cha đọc stream-json: sự kiện `assistant` text -> `emit({"type":"text"})` (giữ nguyên SSE trên web);
  `tool_use` -> `emit({"type":"tool"})`; `tool_result` -> gom id xuất hiện trong kết quả thành `seen_ids`;
  `result` -> câu trả lời cuối + `usage` + `total_cost_usd`.
- Grounding vẫn chạy ở tiến trình cha (`G.check(text, seen_ids)`), không dựa vào `check_citations` tự nguyện.
  Bị chặn thì gọi lại một lần với `--resume <session>` + lời nhắc sửa trích dẫn (tương đương `retried`).
- Trả về cùng `Answer`, nên `agent/eval/run.py`, `baseline.py`, `customer.py`, `apps/web/assistant.py` chỉ đổi
  `--provider claude-cli`. Bedrock giữ làm dự phòng.

### Việc cần làm
| # | Việc | File |
|---|---|---|
| C1 | `agent/cli.py`: dựng lệnh, đọc stream-json, map sang `Answer` | mới |
| C2 | `mcp_server.py` nhận thêm `--mode staff|customer|baseline`, `--asker`, `--client-id` để MCP dùng đúng bộ tool (StaffTools, tool khách, tool text-to-SQL) và quyền của người hỏi | agent/mcp_server.py |
| C3 | Thêm `claude-cli` vào `PROVIDERS`, nhánh trong `ask()` | agent/loop.py |
| C4 | Web: `FINGRAPH_PROVIDER=claude-cli` khi có CLI, lỗi thì rơi về bedrock-runtime | apps/web/assistant.py |
| C5 | Test: stream-json mẫu (ghi sẵn) -> Answer; lệnh không có Bash/Read; grounding chặn id lạ | tests/agent/test_cli.py |
| C6 | Chạy lại đánh giá 60 câu bằng CLI trên máy cá nhân, so với số Bedrock đã có | agent/eval |

### Triển khai và giới hạn
- **Máy cá nhân (đánh giá, demo local):** dùng luôn phiên `claude` đã đăng nhập. Đây là chỗ tiết kiệm chính.
- **Trên EC2 (app web):** image cần Node + `@anthropic-ai/claude-code`, token `claude setup-token` cất ở SSM
  SecureString, nạp vào container bằng biến `CLAUDE_CODE_OAUTH_TOKEN`. Việc này cần platform-architect (Dockerfile,
  IAM đọc SSM) và ghi SETUP-LOG.
- Điều khoản: gói Claude Pro/Max là cho một người dùng. Bạn tự hỏi trên app để demo thì ổn; mở cho nhiều người dùng
  thật thì phải quay về API / Bedrock. Báo cáo nên ghi rõ CLI là chế độ dev/demo.
- Giới hạn gói tính theo cửa sổ 5 giờ: đánh giá 60 câu x 2 agent có thể chạm trần, chạy tuần tự như hiện nay.
- Mỗi câu khởi động một tiến trình `claude` (khoảng 1-2 giây) và nạp lại MCP server: chấp nhận được cho demo.

## 2. Lineage có link tới job, entry, cấu hình

### Hiện trạng
`apps/web/lineage.py` dựng nút `src / slv / tbl / xfm / app` và cạnh `{from, to}`. UI (`ui/src/lineage.tsx`) chỉ
cho bấm vào nút. Cạnh không mang thông tin chạy bằng job nào, cấu hình nào.

### Mục tiêu
Mỗi **cạnh** cho biết: bước nào (source -> raw/landing, raw -> silver, silver -> gold, gold -> pretrain,
silver -> ontology, bảng -> trang app), chạy bằng Glue job / Step Function nào, entry hay transform nào, cấu hình
ở đâu, lần chạy gần nhất ra sao, và có link mở từng thứ.

### Dữ liệu gắn vào cạnh
| Bước | Cạnh | Gắn thêm |
|---|---|---|
| S2R (source -> landing) | `src:<job>` -> `tbl:landing/<ds>` | entry `src.<job>`, `source_type`, Glue job chạy (`<prefix>-src-spark` hoặc job theo loại nguồn), bảng cấu hình `<prefix>-src-job-config` (khoá `job_name`), link YAML/config, lịch, lần chạy cuối |
| Raw -> silver | `tbl:landing/<ds>` -> `slv:<job>` -> `tbl:silver_*.<t>` | entry `slv.<job>`, `writer` (merge/scd2/append), Glue job của silver, `<prefix>-slv-job-config`, khoá merge, DDL, lần chạy cuối, chất lượng |
| Silver -> gold / pretrain / onto | `tbl:...` -> `xfm:<name>` -> `tbl:...` | transform `xfm.<name>`, Glue job `<prefix>-<tầng>-spark` + tham số `--TRANSFORM`, file code `transforms/<tầng>/<name>.py`, mapping (`transforms/onto/mappings.json`) với onto.build_graph, lần chạy Glue cuối |
| Ra app | `tbl:...` -> `app:<trang>` | đường dẫn trang, file SQL đọc bảng |

Cấu trúc trả về thêm vào mỗi cạnh: `{"from", "to", "step": "s2r|r2s|s2g|g2p|s2o|app", "job": {"id", "glue_job",
"runner"}, "config": {"table", "key", "path"}, "code": "<đường dẫn repo>", "last_run": {"status", "at", "glue_run_id"},
"links": [{"label", "href"}]}`. `links` gồm link nội bộ (`/jobs/<id>`, `/jobs/<id>?tab=cau-hinh`,
`/jobs/<id>/runs/<run>`) và link console AWS (Glue job, lần chạy, CloudWatch log, DynamoDB item) + GitHub (file code
theo SHA release).

### Việc cần làm
| # | Việc | File |
|---|---|---|
| L1 | Bảng `STEP_RUNNER`: layer -> Glue job / Step Function; lấy từ `workspace.transform_job` và `glue_job` có trong ORCH# để khỏi khai hai nơi | apps/web/lineage.py |
| L2 | `graph()` gắn `step / job / config / code / links` vào cạnh; nút giữ như cũ | apps/web/lineage.py |
| L3 | `last_run` cho cạnh: dùng lại `job_catalog` (đã cache) thay vì gọi Glue mỗi lần | apps/web/main.py |
| L4 | UI: bấm cạnh (hoặc mũi tên giữa hai cột) mở khung chi tiết: bước, job, cấu hình, lần chạy, danh sách link; thêm chế độ xem toàn hệ theo tầng (nguồn -> landing -> silver -> gold -> ontology -> app) | ui/src/lineage.tsx, api.ts |
| L5 | Trang `/du-lieu/dong-du-lieu` xem cả sơ đồ, lọc theo domain | ui/src/pages/data.tsx |
| L6 | Test: mọi cạnh có `step` và ít nhất một link; mọi transform có file code tồn tại; link console đúng mẫu ARN | tests/web/test_lineage.py |
| L7 | Trợ lý dữ liệu dùng được lineage: tool `lineage(table)` trả cạnh + job + cấu hình, để hỏi "bảng X đến từ đâu, job nào ghi" | agent/tools.py |

L7 nối hai phần: trợ lý dữ liệu trả lời câu hỏi dòng dữ liệu từ đúng nguồn với trang lineage.

## 3. Thứ tự

1. L1-L3, L6 (backend lineage, có test) -> L4-L5 (UI) -> deploy app.
2. C1-C3, C5 (CLI provider, chạy local) -> C6 (đánh giá lại bằng CLI).
3. L7 (tool lineage cho trợ lý).
4. C4 + image có CLI trên EC2 (nếu muốn demo trên link thật; không thì demo local).
5. Báo cáo: sửa mục lục theo bảng ở mục 0, thêm hình lineage và bảng so sánh chi phí Bedrock / CLI.
