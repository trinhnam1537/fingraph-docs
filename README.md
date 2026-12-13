# Tài liệu FinGraph

Toàn bộ tài liệu của đồ án FinGraph. Từ 13-12-2026, tài liệu không còn nằm trong hai repo code:

- Hạ tầng (Terraform, IAM, CI/CD): `trinhnam1537/lakehouse_ontology_project`
- ETL, ontology, hệ gợi ý, AI agent, ứng dụng: `trinhnam1537/banking_lakehouse_etl-`

Repo code chỉ còn README cạnh từng module, cùng những file `.md` mà code đọc khi chạy:

- Báo cáo `recsys/v2/reports/<miền>/*.md`: portal và app web hiển thị.
- `agent/catalog/catalog.md`: system prompt của trợ lý AI.

Thư mục `bao-cao/` ở đây là bản chép của các báo cáo đó.

Đường dẫn trong tài liệu kiểu `../recsys/...` hay `apps/portal/...` là đường dẫn **trong repo ETL**. Đường dẫn `terraform/...`, `scripts/...`
là **trong repo hạ tầng**.

## Bố cục

| Thư mục | Nội dung | Trước đây ở |
|---|---|---|
| [`ha-tang/`](ha-tang/) | Nhật ký dựng hạ tầng (`SETUP-LOG.md`), IAM, streaming, phát hiện gian lận realtime | repo hạ tầng `docs/` |
| [`etl/`](etl/) | Kiến trúc, sourcing, silver, transforms, ontology, KG, Neptune, hệ gợi ý, MLOps, AI agent, sản phẩm, kịch bản demo | repo ETL `docs/` |
| [`bao-cao/`](bao-cao/) | Báo cáo do code sinh: đánh giá hệ gợi ý, kết quả đánh giá agent | repo ETL `recsys/**/reports/`, `agent/eval/results/` |

## Đọc theo việc

| Việc | Tài liệu |
|---|---|
| **Demo** | [etl/KICH-BAN-DEMO-LAKEHOUSE.md](etl/KICH-BAN-DEMO-LAKEHOUSE.md) (phần lakehouse) → [etl/KICH-BAN-DEMO.md](etl/KICH-BAN-DEMO.md) (gợi ý, trợ lý AI) · [etl/DEMO-KIEN-TRUC.md](etl/DEMO-KIEN-TRUC.md) |
| Kiến trúc tổng | [etl/BAO-CAO-KY-THUAT.md](etl/BAO-CAO-KY-THUAT.md), [etl/SOURCING-ARCHITECTURE.md](etl/SOURCING-ARCHITECTURE.md), [etl/SILVER-ARCHITECTURE.md](etl/SILVER-ARCHITECTURE.md), [etl/TRANSFORMS.md](etl/TRANSFORMS.md) |
| Dựng / vận hành hạ tầng | [ha-tang/SETUP-LOG.md](ha-tang/SETUP-LOG.md), [ha-tang/iam-setup.md](ha-tang/iam-setup.md) |
| Streaming, gian lận thẻ | [ha-tang/STREAMING.md](ha-tang/STREAMING.md), [ha-tang/REALTIME-FRAUD.md](ha-tang/REALTIME-FRAUD.md) |
| Ontology, KG | [etl/ONTOLOGY.md](etl/ONTOLOGY.md), [etl/ONTOLOGY-BUILD.md](etl/ONTOLOGY-BUILD.md), [etl/KG-ONTOLOGY-THEORY.md](etl/KG-ONTOLOGY-THEORY.md), [etl/NEPTUNE.md](etl/NEPTUNE.md), [etl/cq-coverage.md](etl/cq-coverage.md), [etl/onto-acceptance.md](etl/onto-acceptance.md) |
| Hệ gợi ý, huấn luyện | [etl/RECSYS-V2.md](etl/RECSYS-V2.md), [etl/RECSYS-SANTANDER.md](etl/RECSYS-SANTANDER.md), [etl/RECSYS-BENCH.md](etl/RECSYS-BENCH.md), [etl/RECSYS-PILOT.md](etl/RECSYS-PILOT.md), [etl/MLOPS.md](etl/MLOPS.md), [bao-cao/recsys/](bao-cao/recsys/) |
| AI agent | [etl/AI-AGENT.md](etl/AI-AGENT.md), [etl/ARCHITECTURE-ROLES.md](etl/ARCHITECTURE-ROLES.md), [bao-cao/agent/eval/results/](bao-cao/agent/eval/results/) |
| Hiệu năng | [etl/PERF.md](etl/PERF.md), [etl/iceberg-maintenance.md](etl/iceberg-maintenance.md) |
| Sản phẩm cuối, kiểm thử | [etl/SAN-PHAM-CUOI.md](etl/SAN-PHAM-CUOI.md), [etl/KIEM-THU-APP.md](etl/KIEM-THU-APP.md) |

## Báo cáo do script ghi thẳng vào đây

Các script dưới đây ghi kết quả vào repo này. Mặc định chúng tìm thư mục `fingraph-docs` **cạnh** repo code; đặt biến `FINGRAPH_DOCS`
nếu để chỗ khác.

| Script (repo ETL) | Ghi ra |
|---|---|
| `scripts/onto_acceptance.py` | `etl/onto-acceptance.md` |
| `scripts/iceberg_maintenance.py` | `etl/iceberg-maintenance.md`, `.json` |
| `scripts/perf_bench.py` | `etl/PERF.md`, `.json` |
| `scripts/cq_coverage.py` | `etl/cq-coverage.md`, `.json` |

Báo cáo hệ gợi ý và đánh giá agent vẫn được code ghi cạnh code. Ở repo ETL:

- `agent/eval/results/*.md`, `recsys/reports/*.md` và `recsys/bench/reports/*.md` đã bỏ khỏi git (có trong `.gitignore`).
- `recsys/v2/reports/**/*.md` vẫn nằm trong git vì portal đọc.

Chạy lại thì chép sang `bao-cao/` rồi commit ở đây.
