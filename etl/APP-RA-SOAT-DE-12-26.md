# Rà soát app dưới góc nhìn data engineer (26-12-2026)

Bản rà soát này đọc code trên `main` của repo ETL ở commit `01ee797`, gồm workspace (#61) và Giám sát v2 (#63). Câu hỏi đặt ra:
một data engineer mở app, chế độ nhóm `data-platform`, có làm được việc hằng ngày không, hay vẫn phải mở AWS Console và terminal?

## 1. Đang có gì

| Nhu cầu của DE | Trên app | Đánh giá |
|---|---|---|
| Biết hệ thống có ổn không | Giám sát → Tổng quan: sự cố đang mở, cảnh báo CloudWatch, dự báo vượt ngân sách | Tốt |
| Lịch sử chạy, lỗi | Giám sát → Lần chạy: sức khoẻ từng job, p50/p95, 12 lần gần nhất, **nhóm lỗi theo chữ ký** | Tốt |
| Độ tươi dữ liệu | Giám sát → Độ tươi: ngưỡng `alert.max_age_hours`, backlog manifest silver, `ops.table_health` | Tốt |
| Chi phí | Giám sát → Chi phí: CUR theo thành phần, chi phí lần chạy lỗi, gợi ý | Tốt |
| Tài nguyên Spark | Giám sát → Spark: CPU, heap, đọc / ghi GB, DPU-giờ, gợi ý chỉnh worker | Tốt |
| Ai làm gì | Giám sát → Nhật ký truy cập, CloudTrail có SourceIdentity | Tốt |
| Chạy / dừng / tạm dừng job | Workspace → Job & luồng chạy: chạy, chạy thử, kiểm cấu hình, dừng, tạm dừng lịch. Phải xác thực lại (step-up), phiên mang tên người bấm | Tốt, an toàn |
| Log Glue | Mở ngay trong từng lần chạy (output / error) | Tốt |
| Cấu hình entry | Xem YAML đã đồng bộ, `config_sha`; sửa bằng PR (đúng nguyên tắc) | Tốt |
| Streaming | Bật / tắt / xem tình trạng qua SSM; Grafana, Redpanda Console qua proxy đăng nhập | Tốt |
| Truy vấn dữ liệu | Dữ liệu: cây database → bảng → cột theo quyền của role, ô SQL, CSV | **Cơ bản**, xem mục 2 |
| Đường dữ liệu | Entry cấu hình: nguồn → silver (nối bằng dataset) | **Chỉ một chặng**, xem mục 2 |

Phần vận hành (chạy, theo dõi, chi phí, quyền) đã ngang một workspace nội bộ thật. Phần thiếu nằm ở **dữ liệu bên trong bảng**: chất lượng, lineage
đầy đủ, chi tiết bảng Iceberg, báo cáo đã dựng, và trải nghiệm truy vấn.

## 2. Còn thiếu (theo mức ưu tiên)

### P0: lỗi hoặc lỗ hổng thật, nên sửa trước demo

| # | Vấn đề | Bằng chứng | Sửa |
|---|---|---|---|
| 1 | **Câu SQL quá 60 giây trả 504 thay vì kết quả hay lỗi rõ ràng** | `data.run_sql` chờ tới 90 giây; CloudFront `origin_read_timeout = 60` (`modules/portal/public.tf`). Câu nặng trên `silver_corebank.trans` hay Santander 13,6 triệu dòng dễ quá 60 giây. Athena vẫn chạy tiếp và tính tiền tới giây thứ 90 | Ngắn hạn: timeout web 50 giây, báo "chạy lâu, thêm điều kiện lọc". Đúng cách: chạy bất đồng bộ (`POST` trả `query_id`, trang hỏi lại trạng thái, nút **Huỷ** gọi `StopQueryExecution`) |
| 2 | **Kết quả kiểm chất lượng silver đã ghi mà app không hiện** | `silver/runner.py` ghi `metrics` vào job-log (rows_in, rows_out, duplicate_keys, cast_errors, null_violations, warnings, số dòng writer). `workspace._recent` không lấy cột `metrics` | Lấy `metrics` trong trang job, thêm cột "vào → ra, trùng, lỗi ép kiểu, null" cho từng lần chạy, và một khối "Luật chất lượng" đọc `quality:` trong YAML |
| 3 | Truy vấn không cho thấy **dung lượng quét và chi phí** | `PF.query` chỉ trả số giây | Đọc `Statistics.DataScannedInBytes` của `GetQueryExecution`, hiện "quét X GB ≈ Y USD", kèm trần quét của workgroup |

### P1: thiếu chức năng cốt lõi của DE

| # | Thiếu | Vì sao cần | Cách làm |
|---|---|---|---|
| 4 | **Lineage đầu cuối**: nguồn → landing → silver → gold → pre-train → ontology → ứng dụng | Trả lời "bảng này từ đâu ra, sửa nó thì hỏng gì". Hiện chỉ có chặng nguồn → silver | Dựng đồ thị tĩnh: entry YAML (src/slv) + bảng mà mỗi transform đọc / ghi (`table(spark, …)` trong `transforms/`, khai thành `INPUTS/OUTPUTS` trong `REGISTRY`) + bảng mà app / recsys đọc. Trang Lineage: chọn một bảng để thấy thượng nguồn, hạ nguồn và job ghi nó |
| 5 | **Trang chi tiết bảng** | DE cần biết bảng to cỡ nào, ai ghi, lần cuối khi nào, có phải bảo trì không | Từ danh mục, bấm bảng để thấy: schema có kiểu và cột phân vùng; cột PII bị che với ai (`analyst_pii_tables`); số dòng, file, file xoá từ `ops.table_health`; **snapshot gần nhất** (`"t$snapshots"`), lịch sử ghi (`ds_etl_job_id`); job ghi bảng này; xem trước 20 dòng |
| 6 | **Trung tâm báo cáo** | Báo cáo đã dựng nằm rải rác: `recsys/v2/reports/*` (offline, drift, online_sim), đánh giá AML / gian lận (bảng gold), `iceberg-maintenance`, `onto-acceptance`, `cq-coverage`, `PERF` (fingraph-docs). App chỉ hiện offline / drift của corebank và trang Santander tạm | Một trang "Báo cáo": danh sách báo cáo, ngày sinh, phiên bản, xem markdown ngay trong app. Báo cáo sinh từ pipeline ghi lên S3 `_ops/reports/`, app đọc từ đó, không đóng gói vào image |
| 7 | **Kiểm chất lượng theo thời gian** | Biết `null_violations` tăng dần, số dòng sụt bất thường trước khi watchdog báo | Thêm bảng `ops.dq_run` (ops.collect gom `metrics` từ job-log), biểu đồ rows_out và tỉ lệ lỗi theo ngày cho từng entry |
| 8 | **Backfill trên app** | `scripts/backfill.py plan` hiện chỉ chạy được từ terminal | Nút "Lập kế hoạch backfill" (chỉ đọc: số manifest, số lần Glue, có gộp ngày được không). Chạy thật vẫn qua terminal hoặc có duyệt |
| 9 | **Ô SQL cho DE** | Chỉ `SELECT / WITH`; giá trị trả về đều là chuỗi; không lịch sử, không lưu câu | Cho `EXPLAIN`, `SHOW CREATE TABLE`, `DESCRIBE` (vẫn chỉ đọc); giữ kiểu cột từ `ResultSetMetadata` để sắp xếp số đúng; lịch sử 20 câu và câu đã lưu (localStorage); mẫu câu Iceberg (`$snapshots`, `FOR TIMESTAMP AS OF`) |

### P2: nên có cho bản production

| # | Thiếu | Ghi chú |
|---|---|---|
| 10 | Ma trận quyền Lake Formation (role × database × bảng × cột / dòng) | Hiện chỉ có `lf-check.py` ở terminal; trang Truy cập AWS chỉ có session policy của app |
| 11 | Duyệt landing và manifest của một lô | Xem file, số dòng, mốc CDC của lô mà silver đã đọc; nối từ lần chạy silver sang manifest |
| 12 | Phát hiện đổi schema nguồn | So cột trong manifest với entry, cảnh báo cột lạ (đã ghi là "chưa làm" trong kịch bản lakehouse mục 8) |
| 13 | Hợp đồng dữ liệu, SLA theo bảng hạ nguồn | Hiện ngưỡng độ tươi chỉ có ở entry silver; gold / pre-train chưa có |
| 14 | Bản phát hành và CI | SHA đang chạy, PR tương ứng, CI xanh hay đỏ, entry nào đổi trong bản |
| 15 | Bật / tắt Neptune theo phiên | Đang chạy bằng `neptune-session.ps1`; trang Chi phí đã gợi ý nhưng không có nút |
| 16 | Quản lý người nhận cảnh báo SNS | Hiện sửa bằng Terraform |
| 17 | Thông báo khi job của mình lỗi | Ngoài email chung của SNS |

## 3. Ghi chú kỹ thuật khác

- `operator_policy` cho `ssm:SendCommand` trên `instance/*`. Quyền thật bị chặn ở role data-engineer (`ops_instance_ids`), nhưng nên ghi rõ ARN
  máy Kafka trong session policy luôn, để phiên không bao giờ rộng hơn ý định kể cả khi role bị nới.
- Danh mục dữ liệu quét mọi database bằng `GetTables` mỗi 10 phút một role; với 16 database vẫn ổn. Khi thêm nguồn nên phân trang theo database.
- `run_sql` lấy kết quả bằng `GetQueryResults`, tối đa 1.000 dòng, nên CSV cũng chỉ 1.000 dòng. Muốn xuất lớn thì trả link tải file kết quả
  Athena trên S3 (presigned), có ghi nhật ký.

## 4. Đề xuất thứ tự (hạn đồ án 27-12)

| Khi | Làm | Công |
|---|---|---|
| Trước demo | P0 #1 (timeout 50 giây), #2 (chất lượng từng lần chạy), #3 (dung lượng quét) | Khoảng 2–3 giờ, chỉ repo ETL, không đổi hạ tầng |
| Nếu còn thời gian | P1 #4 Lineage (đồ thị tĩnh), #5 Chi tiết bảng | Khoảng nửa ngày mỗi việc |
| Sau demo | Phần còn lại của P1, rồi P2 | |

Khi demo có thể nói thẳng phần chưa có: lineage hiện dừng ở chặng nguồn → silver, chất lượng dữ liệu đang được kiểm và chặn ở silver nhưng
chưa vẽ xu hướng.
