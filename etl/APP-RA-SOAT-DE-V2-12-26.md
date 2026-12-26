# Rà soát app dưới góc nhìn data engineer, lần 2 (26-12-2026, chiều)

Bản này thay cho [APP-RA-SOAT-DE-12-26.md](APP-RA-SOAT-DE-12-26.md). Từ bản đó đến nay main của repo ETL đã có thêm:
- SQL bất đồng bộ;
- chất lượng silver;
- lineage;
- trang chi tiết bảng;
- trung tâm báo cáo;
- backfill;
- Giám sát nhanh (#73).

Lần này đọc code ở commit `bcb2dc2` (CI xanh). Ngoài ra **app được chạy trên máy với dữ liệu AWS thật, ở cả 3 chế độ**, và gọi từng API mà giao diện dùng.

## 1. Cách kiểm

- Đối chiếu mọi đường dẫn `/api/...` trong `apps/web/ui/src` với route FastAPI. Có 80 lời gọi, **không lời gọi nào trỏ sai route**.
- Chạy `uvicorn apps.web.main:app` với `FINGRAPH_LOCAL_MODE=platform|staff|customer`, rồi gọi 38 API GET. Mỗi lời gọi ghi lại mã trả về, thời gian và kích thước.
- Chạy luồng SQL như giao diện làm: gửi câu, hỏi trạng thái, trang tiếp theo, huỷ, tải CSV. Thử cả câu bị chặn.
- So khoá JSON trả về với kiểu TypeScript trong `api.ts` (25 API).
- `pytest tests/web`: 191 qua. `vitest`: 7 qua. `tsc --noEmit`: sạch.

Không bấm nút nào có ghi (chạy job, duyệt mô hình, backfill thật). Kế hoạch backfill chỉ lập, không chạy.

## 2. Kết quả gọi API

### 2.1 Phân quyền theo chế độ: đúng hết

| Chế độ | Kết quả |
|---|---|
| data-platform | 18 database. Bảng `silver_corebank.client` đủ 24 cột, kèm grant Lake Formation, snapshot Iceberg và job ghi bảng |
| staff | 14 database. Bảng `client` còn 19 cột vì cột PII bị che. Không có grant / snapshot. `ops.job_run` trả 404. Giám sát, Workspace, Báo cáo, Lineage trả 403 |
| customer | Chỉ `/api/my/account` (1 tài khoản, 50 giao dịch, 1 khoản vay, 71 tháng số dư) và `/api/my/offers`. Mọi API khác trả 403 |

Câu lỗi đều là tiếng Việt và dễ hiểu, ví dụ: "Bạn không có quyền xem cột a.customer_code (dữ liệu cá nhân được che theo vai trò)".

Ngoài ra, POST thiếu header chống CSRF (`x-fingraph`) trả 403.

### 2.2 Ô SQL: các lỗ P0 của bản trước đã đóng

| Kiểm | Kết quả |
|---|---|
| Câu dài (CloudFront cắt ở 60 giây) | Đã chạy bất đồng bộ: POST trả mã truy vấn ngay, giao diện hỏi trạng thái, không còn 504 |
| Kiểu dữ liệu | Có kiểu (`integer`, `date`, `bigint`, `double`), sắp xếp số đúng |
| Dung lượng quét, chi phí | Có (`scanned_bytes`, `usd`, thời gian engine / hàng đợi) |
| `EXPLAIN`, `DESCRIBE`, `SHOW TABLES`, `"$snapshots"` | Chạy được |
| `SHOW CREATE TABLE` trên bảng Iceberg | Athena không hỗ trợ; app báo rõ và gợi ý dùng `DESCRIBE` |
| `DROP`, `INSERT`, hai câu trong một lần gửi | 400, bị chặn trước khi chạm AWS |
| Huỷ | API trả 200. Câu đã chạy 3 giây vẫn chạy xong ở 9,3 giây vì Athena dừng không tức thì. Giao diện hiện trạng thái cuối thật, chấp nhận được |
| CSV | Tải đủ những dòng câu trả về. Câu không có `LIMIT` được tự thêm `LIMIT 1000` nên CSV cũng chỉ 1.000 dòng, xem mục 3 #5 |
| Nhật ký | Mỗi câu ghi `[audit]` kèm role |

### 2.3 Thời gian và kích thước (máy cá nhân → AWS, lần gọi đầu, chưa có cache)

| API | Thời gian | Kích thước | Ghi chú |
|---|---|---|---|
| `/api/customers/{id}/graph` | 11,8 s | 1 KB | Chậm nhất; trang Hồ sơ 360 chờ lâu |
| `/api/customers/{id}/reco` | 5–11 s | 1,5 KB | |
| `/api/my/offers` (khách) | 9,7 s | 0,5 KB | Khách đăng nhập xong phải chờ gần 10 giây |
| `/api/monitor/audit` | 7,6 s | 4 KB | |
| `/api/monitor/runs?days=7` | 0,1 s (cache) | **268 KB** | Tự làm mới mỗi 30 giây khi tab đang mở |
| `/api/ws/jobs` | 4–6 s | 90 KB | Tự làm mới mỗi 30 giây |
| `/api/monitor/cost` | 3,2 s | 39 KB | Có trường `daily` (323 dòng) mà giao diện không dùng |
| Còn lại | dưới 6 s | dưới 110 KB | |

### 2.4 Hợp đồng API ↔ kiểu TypeScript

Khớp. Chỉ có hai trường thừa:
- `as_of`: mọi tab Giám sát trả về, nhưng **giao diện không hiện**.
- `daily` của `/api/monitor/cost`: không dùng.

Các trường tuỳ chọn (`client_id`, `*_error`, `glue_job`) đều đã khai `?`.

## 3. Còn thiếu / lỗi tìm thấy lần này

### P0: nên sửa trước demo (nhỏ, chỉ repo ETL)

| # | Vấn đề | Bằng chứng | Sửa |
|---|---|---|---|
| 1 | **Workspace hiện 3 job không tồn tại.** `xfm.gold/onto/pretrain.iceberg_maintenance` có nút Chạy, nhưng Glue job `fingraph-dev-*-iceberg-maintenance` chưa được tạo | `/api/ws/jobs` có 3 job này. `glue list-jobs` không có. Log ghi `EntityNotFoundException`. Giám sát đã lọc bỏ chúng (`monitor.py:157`), Workspace thì không | Workspace dùng cùng bộ lọc `deployed` như Giám sát, hoặc hiện "chưa triển khai" và tắt nút Chạy |
| 2 | **Giám sát dùng cache bản cũ nhưng không nói số liệu lấy lúc nào.** API trả `as_of`, giao diện bỏ qua | Đối chiếu kiểu (mục 2.4). `grep as_of ui/src` không ra kết quả | Hiện "Số liệu lúc HH:MM" ở đầu mỗi tab, cộng nút làm mới |
| 3 | **Tab Độ tươi không theo dõi gì.** `tracked: 0`: 70 job không có ngưỡng, 3 job có ngưỡng nhưng lịch tắt | Chỉ 3 entry corebank có `alert.max_age_hours`. Silver, gold, pre-train không có SLA | Thêm `max_age_hours` cho các nguồn chính và silver tương ứng. Khi lịch tắt (demo), hiện rõ "SLA tạm ngưng vì lịch tắt" thay vì bảng trống |

### P1: chức năng DE còn thiếu

| # | Vấn đề | Chi tiết |
|---|---|---|
| 4 | **Kiểm chất lượng chỉ có ở silver.** Transform gold / pre-train / onto không ghi số dòng (`records: null`) hay kết quả kiểm | 35/35 job silver có `quality` và xu hướng. `xfm.gold.aml_detect` chỉ có thời gian và DPU. DE không biết `reco_topk` hay `aml_alert` có sụt dòng không |
| 5 | **CSV bị giới hạn bởi `LIMIT 1000` tự thêm.** Nút "Tải CSV" (tối đa 100.000 dòng) gần như luôn chỉ ra 1.000 dòng | Thêm lựa chọn "Tải đủ (tối đa 100.000 dòng)" chạy lại câu với `LIMIT 100000`. Hoặc ghi rõ cạnh nút rằng muốn nhiều hơn thì tự viết `LIMIT` |
| 6 | **Trung tâm báo cáo thiếu báo cáo AML / gian lận, bảo trì Iceberg, nghiệm thu ontology, độ phủ câu hỏi năng lực.** Hiện có 41 báo cáo trong 5 nhóm; nhóm Backfill đang trống | Báo cáo đánh giá AML (23-12) và gian lận chỉ có dạng bảng trên trang Tuân thủ. Nhiều mục trùng tên (`online_sim.md` ×2), nên tên phải kèm nhóm |
| 7 | **Lineage chưa có lớp phục vụ.** `reco_topk` → "Tư vấn khách" bỏ qua DynamoDB và Reco API (Lambda). Bảng pre-train Santander không nối tới trang "Gợi ý trên Santander". 7/80 bảng không có trong sơ đồ (4 `ops`, 1 `stg_stream`, 2 gold) | Transform khai tay trong `lineage.py`, dễ lệch với code. Nên thêm test so `lineage.py` với `transforms/main.py` REGISTRY |
| 8 | **4 bảng có quá nhiều file nhỏ** (`silver_berka.trans`, `silver_cards.card_authorization`, `silver_corebank.trans`, `track_a_onto.triple`), trong khi job bảo trì chưa triển khai (#1) | Tab Độ tươi đã cảnh báo; việc còn lại là triển khai `iceberg-maintenance` bên hạ tầng |
| 9 | **API chậm ở trang khách.** `graph` 11,8 s, `my/offers` 9,7 s | Nạp sẵn cho khách mẫu khi app khởi động, hoặc trả phần reco trước rồi đồ thị sau |

### P2: hoàn thiện

| # | Vấn đề |
|---|---|
| 10 | `/api/monitor/runs` 268 KB, làm mới mỗi 30 giây: khoảng 32 MB/giờ cho một tab. Nên cắt `runs` theo trang, hoặc chỉ gửi phần thay đổi |
| 11 | Test giao diện chỉ có 7 test cho hàm tiện ích, chưa có test trang nào. Kiểu TS viết tay, chưa sinh từ OpenAPI của FastAPI, nên lệch thì chỉ phát hiện khi chạy |
| 12 | Session policy `operator_policy` cho `ssm:SendCommand` trên `instance/*`. Quyền thực tế là phần giao với role, nhưng nên ghi ARN máy Kafka cho rõ |
| 13 | Câu SQL đang chạy được giữ trong bộ nhớ một tiến trình. Hiện chỉ chạy một uvicorn nên đúng; nếu tăng số worker sẽ bị 404 khi hỏi trạng thái |
| 14 | `DESCRIBE`, `EXPLAIN` hiện chi phí `5,2e-05 USD` (mức tối thiểu 10 MB của Athena), trong khi câu DDL / utility không bị tính tiền |
| 15 | Đầu kết quả SQL ghi "999+ dòng" và nút "Tải thêm 1.000 dòng" chỉ tải thêm 1 dòng, vì trang đầu của Athena có dòng tiêu đề |

## 4. Đã đóng so với bản trước

| Mục bản trước | Hiện tại |
|---|---|
| P0 #1: SQL > 60 s ra 504 | Đóng: chạy bất đồng bộ, có huỷ, huỷ khi rời trang |
| P0 #2: chất lượng silver không hiện | Đóng: `quality` trên từng lần chạy, xu hướng ‰ trên trang job |
| P0 #3: không hiện dung lượng quét / chi phí | Đóng |
| P1 #4: lineage | Phần lớn: 355 nút, nguồn → landing → silver → transform → gold / pre-train / onto → trang app. Thiếu lớp phục vụ (#7) |
| P1 #5: chi tiết bảng | Đóng: schema, grant, snapshot, job ghi, xem trước |
| P1 #6: trung tâm báo cáo | Phần lớn (#6) |
| P1 #7: xu hướng chất lượng | Đóng cho silver (#4 cho các tầng khác) |
| P1 #8: backfill trên app | Đóng: lập kế hoạch, chạy, huỷ, xem tiến độ |
| P1 #9: `EXPLAIN` / `DESCRIBE`, kiểu kết quả | Đóng. Lịch sử câu và câu đã lưu vẫn chưa có |

## 5. Trạng thái hệ thống lúc kiểm (26-12, khoảng 16:00 giờ VN)

- Máy Kafka `i-0f1064eac4a064a7e` (spot) đang chạy từ 12:25 giờ VN hôm nay. Batch streaming gần nhất cách đó 176 phút; 898 bản ghi trong 24 giờ.
- 141 lần chạy trong 7 ngày, 0 lỗi. Không job nào có lịch (tắt từ trước demo).
- Có một sự cố đang mở: backlog manifest của `slv.cards_authorization`.
- Champion `v2-20261205-1600`; chưa có sự kiện phản hồi online (`/api/mlops/online` trống).

## 6. Đề xuất thứ tự

1. P0 #1–#3, khoảng 1–2 giờ, chỉ repo ETL. Merge rồi deploy là xong.
2. Nếu còn thời gian trước hạn 27-12: #5 (CSV) và #9 (trang khách chậm), vì cả hai lộ ra ngay khi demo.
3. Sau bảo vệ: #4, #6, #7, #8 (cần hạ tầng), rồi P2.
