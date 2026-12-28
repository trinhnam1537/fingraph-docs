# Kịch bản demo: đi hết luồng từng nguồn (bản 27-12-2026)

Phần này bổ sung cho [KICH-BAN-DEMO-LAKEHOUSE.md](KICH-BAN-DEMO-LAKEHOUSE.md):
- bản kia trình bày **khung** chung (điều phối, lưu trữ, phân quyền) qua một bảng core banking;
- bản này đi **theo từng nguồn**: dữ liệu đến từ đâu, lấy bằng cách nào, rơi vào bảng nào ở mỗi tầng, và cuối cùng hiện lên trang nào của app.

| Phần | Phút | Nội dung |
|---|---|---|
| 0 | trước giờ | Kéo file CSV và Excel vào OneDrive, dọn thư mục, mở tab |
| 1 | 2 | Bản đồ 12 nguồn |
| 2 | 4 | Core banking: Postgres → … → gợi ý trên app |
| 3 | 3 | Berka: CSDL công khai trên Internet, ảnh chụp toàn phần |
| 4 | 4 | Thẻ: Kafka + nhãn đến trễ → baseline → rule realtime; bảo trì Iceberg streaming |
| 5 | 3 | Rửa tiền: IBM AML + OpenSanctions → cảnh báo, trùng tên cấm vận |
| 6 | 5 | **OneDrive: người dùng kéo thả file CSV và Excel, chạy trực tiếp** |
| 7 | 2 | Các nguồn còn lại (nói nhanh) |

Số dòng lấy từ `ops.table_health` ngày 26-12 (job `ops-spark` chụp mỗi sáng), trừ chỗ ghi ngày khác.

---

## 0. Chuẩn bị

### 0.1 Dọn thư mục OneDrive "banking source" (làm một lần, ngay bây giờ)

Ngày 10-12, hai file Santander được đặt vào thư mục này: `train_ver2.csv` (2,3 GB) và `test_ver2.csv` (110 MB). Hậu quả:
- job `src.onedrive_uploads` cố tải file 2,3 GB, nên 2 lần chạy ngày 27-12 đều lỗi: một lần reset kết nối, một lần timeout ở phút 15;
- từ ETL #84, job dừng sau 20 giây và báo `file qua lon (> max_file_mb=200): banking source/train_ver2.csv (2293 MB)`. Mốc giữ nguyên, không nạp gì.

**Việc cần làm:** chuyển cả 2 file ra khỏi "banking source", hoặc vào một thư mục con (job không đọc thư mục con, `recursive: false`). Santander đã được nạp qua `landing/_inbox/santander/` (13,6 triệu dòng), nên không mất dữ liệu.

Cũng chuyển file thử `KET_QUA_HSG12_2021-2022_NEW_…xlsx` (đặt vào ngày 27-12) ra thư mục con:
- entry Excel `src.onedrive_uploads_xlsx` chưa có mốc, nên lần chạy đầu sẽ nạp **mọi** file `.xlsx` trong thư mục;
- file đó không phải dữ liệu ngân hàng, và có thể có thông tin cá nhân, không nên hiện trên màn chiếu;
- nếu vẫn để lại thì ở bước X4 log sẽ báo "2 file moi" thay vì 1.

### 0.2 File CSV để kéo thả

File mẫu: [demo-files/chi_tieu_chi_nhanh_2027-01.csv](demo-files/chi_tieu_chi_nhanh_2027-01.csv), 14 dòng chỉ tiêu chi nhánh tháng 1-2027:
- cột: `ma_chi_nhanh, district_id, thang, chi_tieu_mo_tai_khoan, chi_tieu_the_moi, chi_tieu_giai_ngan_czk, uu_tien, ghi_chu`;
- `district_id` khớp 77 quận của Berka / core banking;
- dữ liệu tự đặt, không có thông tin cá nhân.

File Excel mẫu: [demo-files/ket_qua_chi_nhanh_2027-01.xlsx](demo-files/ket_qua_chi_nhanh_2027-01.xlsx), kết quả thực hiện tháng 1-2027 của đúng 14 chi nhánh trên:
- sheet `ket_qua` (sheet đầu, được nạp) có các cột `ma_chi_nhanh, district_id, thang, tk_mo_thuc_te, the_moi_thuc_te, giai_ngan_czk_thuc_te, ngay_chot, dat_chi_tieu, ghi_chu`;
- sheet `ghi_chu` (sheet thứ hai) bị bỏ qua, dùng để minh hoạ "chỉ đọc sheet đầu";
- ô có đủ kiểu: số, ngày (`31/01/2027`), đúng/sai, chữ, ô trống;
- số liệu = chỉ tiêu nhân một hệ số cố định, nên đối chiếu được với file CSV.

**Kéo cả 2 file vào "banking source" ít nhất 5 phút trước khi bấm chạy** (mục 6). Job bỏ qua file vừa sửa dưới 5 phút (`min_age_seconds: 300`), để không nạp nửa file đang upload. Kéo lúc mở đầu buổi demo là vừa.

### 0.3 Tab cần mở thêm

Ngoài các tab của [KICH-BAN-DEMO-LAKEHOUSE.md](KICH-BAN-DEMO-LAKEHOUSE.md) mục 0:

| Tab | Mở gì |
|---|---|
| 10 | OneDrive web, thư mục "banking source" |
| 11 | IDE repo ETL: `sourcing_etl/sources/` (12 thư mục nguồn), `silver_etl/entries/`, `apps/web/lineage.py` |

---

## 1. Bản đồ 12 nguồn (2 phút)

**Cách đọc:**
- *CDC1* = lấy phần mới theo mốc (khoá tăng dần, `updated_at`, tên file, offset Kafka);
- *CDC5* = mỗi lần chụp lại toàn bộ, silver so ảnh để biết dòng nào thêm, sửa, xoá;
- *_inbox* = simulator hoặc người vận hành thả file vào `landing/_inbox/<nguồn>/`, entry `s3file` nạp theo tên file.

| # | Nguồn | Gốc dữ liệu | Cách lấy | Entry bật | Silver (dòng, 26-12) | Đi tiếp | Trang app |
|---|---|---|---|---|---|---|---|
| 1 | Core banking | Postgres trên máy Kafka, simulator `corebank` ghi hằng ngày | JDBC, CDC1 (`updated_at` lùi 300 s; `trans_id` chia khúc 50.000) | 9 | `silver_corebank`: 9 bảng; `trans` 1.737.267; SCD2 cho client, account, card, disp, loan, standing_order | gold `corebank_*`, pretrain `uc2_next_product_corebank(_live)`, vòng gợi ý tuần → `reco_*` | Tư vấn khách, Chiến dịch |
| 2 | Berka (CTU) | MariaDB công khai của ĐH Kỹ thuật Séc, CSDL `financial` | JDBC qua Internet; CDC5 (7 bảng), CDC1 `trans_id` (trans, Spark) | 9 | `silver_berka`: 8 bảng; `trans` 1.056.320 | gold `berka_*`, pretrain `uc2_next_product`, ontology | Tài khoản của tôi (khách) |
| 3 | Thẻ | Simulator `cards` → Kafka `card.authorizations`; nhãn chargeback qua _inbox, trễ 20 ngày | Kafka (kafka-sink 5 phút/lô trên máy Kafka) + `s3file` | 2 | `card_authorization` 733.744; `chargeback` 150.340 | gold `card_spend_baseline`, `card_rule_eval_*`; ClickHouse; `stg_stream` → DynamoDB | Gian lận thẻ, Grafana |
| 4 | IBM AML | Bộ dữ liệu IBM AML, simulator `aml` phát lại qua _inbox | `s3file` (Spark cho file lớn) | 4 | `transfer` 31.891.251; `account` 2.087.786; `laundering_attempt` 22.743 | gold `aml_alert` 196.493 | Cảnh báo rửa tiền, Tổng quan tuân thủ |
| 5 | OpenSanctions | `data.opensanctions.org`, bộ `sanctions` | HTTP; CDC5 (targets, entities), CDC1 theo phiên bản delta | 3 | `entity` 309.003; `target` 73.803 (SCD2); `entity_change` 120.541 | ontology → `same_as_review` 19 cặp | Trùng tên cấm vận |
| 6 | Santander | Kaggle Santander Product Recommendation, qua _inbox | `s3file` Spark, CDC5 | 1 | `customer_month` 13.647.309 | pretrain `uc2_next_product_santander` | Santander (mô hình) |
| 7 | Bank Marketing | UCI, file zip lồng zip | HTTP, CDC5 | 2 | `contact_full` 45.211; `contact_additional` 41.188 | ontology | (Trợ lý AI) |
| 8 | Tỷ giá | CNB (CSV theo năm), Vietcombank (API theo ngày) | HTTP CDC5; API CDC1 theo cửa sổ ngày | 2 | `cnb_czk_rate` 3.990; `vcb_vnd_rate` 8.000 | catalog của trợ lý AI | (Trợ lý AI) |
| 9 | MBD | Hugging Face `ai-lab/MBD-mini`, parquet trong tar.gz | HTTP, CDC5 | 2 (3 bảng chi tiết tắt) | `target_month` 1.202.688; `client_split` 100.224 | ontology, `recsys/mbd.py` | (Trợ lý AI) |
| 10 | PaySim | Simulator `paysim`: file đối soát cuối ngày của đối tác ví | `s3file`, CDC1 tên file | 2 | `transaction` 6.362.620; `fraud_label` 6.362.620 | catalog trợ lý AI | (Trợ lý AI) |
| 11 | Cho vay | Simulator `lending` | Nhãn vỡ nợ qua _inbox; 7 entry JDBC **tắt** (cần Glue trong VPC, profile `src-vpc`) | 1 | chưa có entry silver | landing | |
| 12 | OneDrive | Thư mục OneDrive người dùng kéo thả | Microsoft Graph, refresh token trong Secrets Manager; CDC1 `<lúc sửa>\|<đường dẫn>` | 1 | chưa có entry silver: lược đồ đổi theo file | landing | |

**Tổng:**
- 49 entry sourcing, 38 đang bật;
- 35 bảng silver ở 10 database;
- gold 21 bảng, pretrain 9, ontology 10 (`entity` 3.399.192, `triple` 8.457.721).

**Nói:** "Mười hai nguồn có đủ kiểu thật của một ngân hàng:
- CSDL nghiệp vụ đọc tăng dần;
- CSDL bên ngoài chỉ chụp được toàn phần;
- API theo ngày; file thả vào;
- luồng sự kiện;
- file người dùng tự upload.

Kiểu nào cũng đi qua cùng một khung, khác nhau ở một khối YAML. Thêm nguồn là thêm thư mục YAML, không thêm job."

Trên app, mỗi entry có tab **Flow** (Workspace › Job & luồng chạy) dựng đúng chuỗi trên, từ `apps/web/lineage.py`. Mục 2–6 dùng tab đó làm sơ đồ.

---

## 2. Core banking: từ Postgres tới gợi ý trên app (4 phút)

```
simulator corebank (ghi Postgres hằng ngày)
  → src.corebank_*  JDBC, CDC1          → landing/corebank/<bảng>/ingest_date=…  + manifest
  → slv.corebank_*  SCD2 / append       → silver_corebank (9 bảng)
  → gold corebank_uc2, corebank_customer_card → track_a_gold.corebank_client_month (244.724), corebank_product_event (9.305),
                                                corebank_customer_card (6.731)
  → pretrain uc2_next_product_corebank  → track_a_pretrain.uc2_next_product_corebank_live (1.013.617)
  → vòng gợi ý tuần (Fargate)           → reco_score (20.357), reco_topk (19.831), reco_reason (97.326)
  → DynamoDB reco-serving → Reco API (Lambda) → trang Tư vấn khách, Chiến dịch
  ↺ sự kiện kênh (xem / bấm / nhận / bỏ qua) từ Reco API → landing/_inbox/reco/events → silver_corebank.reco_event
```

| # | Làm | Kỳ vọng | Nói |
|---|---|---|---|
| C1 | Tab 11: `sourcing_etl/sources/corebank/corebank_client.yml` và `corebank_trans.yml` | `client`: mốc `updated_at`, lùi 300 giây. `trans`: mốc `trans_id`, mỗi khúc 50.000 dòng | "Hai cách tăng dần. Bảng có sửa thì theo thời điểm sửa và lùi 5 phút để không sót giao dịch commit trễ. Bảng chỉ thêm thì theo khoá, chia khúc để không kéo một lần cả triệu dòng" |
| C2 | NT: Workspace › Job, mở `src.corebank_client` → tab **Checkpoint** | Mốc `updated_at` hiện hành và lịch sử các mốc | "Mốc nằm ở DynamoDB, không nằm trong code. Lần sau chỉ lấy dòng có `updated_at` lớn hơn" |
| C3 | NT: SQL `SELECT client_id, ds_record_status, ds_valid_from, ds_valid_to FROM silver_corebank.client WHERE client_id = (SELECT client_id FROM silver_corebank.client GROUP BY 1 HAVING count(*) > 1 LIMIT 1) ORDER BY ds_valid_from` Ví dụ khách 4767 (đo 27-12): dòng `I` 2026-10-14 → 2026-12-20, dòng `U` từ 2026-12-20, `ds_valid_to = 9999-12-31` (đang hiệu lực) | "SCD2: sửa địa chỉ không ghi đè, mà đóng phiên bản cũ, mở phiên bản mới. Hỏi được 'khách ở đâu vào ngày X'" |
| C4 | NT: `SELECT month, count(*) FROM track_a_gold.corebank_client_month GROUP BY 1 ORDER BY 1 DESC LIMIT 3` | 2023-11: 6.091 khách; 2023-10: 6.056; 2023-09: 5.859 (giờ nghiệp vụ của simulator) | "Gold gom silver thành bảng khách × tháng: số dư, dòng tiền, sản phẩm đang giữ. Đây là đầu vào của mô hình" |
| C5 | NV: trang **Tư vấn khách**, chọn một khách | Top gợi ý, điểm, lý do (từ `reco_reason`) | "Ba tầng phía sau một dòng trên màn hình. Lý do không bao giờ nêu tuổi, giới tính, vùng" |
| C6 | (nói) | `silver_corebank.reco_event`: 6 sự kiện | "Vòng phản hồi: khách bấm hay bỏ qua gợi ý thì Reco API ghi sự kiện, sự kiện quay lại lake như một nguồn, để vòng tuần sau học tiếp" |

Kích thử một bảng trực tiếp trên app: xem [KICH-BAN-DEMO-LAKEHOUSE.md](KICH-BAN-DEMO-LAKEHOUSE.md) mục 2.2. Đừng kích cả 9 bảng trên màn chiếu.

---

## 3. Berka: CSDL công khai, chỉ chụp được toàn phần (3 phút)

```
MariaDB của ĐH Kỹ thuật Séc (Internet, chỉ đọc, CSDL "financial")
  → src.berka_* JDBC: 7 bảng CDC5 (chụp toàn phần), trans CDC1 theo trans_id bằng Spark (1 triệu dòng)
  → landing/berka/… → slv.berka_* (overwrite_table; trans append theo khoá)  → silver_berka (8 bảng)
  → gold berka_uc2 → berka_client_month (185.615), berka_product_event (5.381)
  → pretrain uc2_next_product (797.737)       → ontology: same_as 5.369 cặp (khách Berka ↔ khách core banking)
  → app: Tài khoản của tôi (khách 2, lọc dòng ở Lake Formation)
```

| # | Làm | Kỳ vọng | Nói |
|---|---|---|---|
| B1 | Tab 11: `berka_client.yml` (`mode: cdc5`) cạnh `berka_trans.yml` (`cdc1`, `profile: src-spark`) | Hai chế độ trong cùng một nguồn | "Nguồn ngoài không cho đọc log thay đổi. Bảng nhỏ thì chụp toàn bộ mỗi lần. Bảng giao dịch thì theo khoá, và chạy Spark vì cả triệu dòng" |
| B2 | NT: `SELECT count(*) FROM silver_berka.trans` | 1.056.320 | |
| B3 | NT: `SELECT count(*) FROM track_a_onto.same_as` | 5.369 | "Core banking được dựng từ Berka, nên mỗi khách có mặt ở hai nguồn. Ontology nối hai bản ghi thành một thực thể. Trợ lý AI hỏi 'khách này' là thấy cả hai phía" |
| B4 | KH: trang **Tài khoản của tôi** | Tài khoản, giao dịch, khoản vay của khách 2 | "Câu SQL phía sau đọc thẳng `silver_berka.trans` không có `WHERE`. Lake Formation lọc dòng theo mã khách trong token" |

---

## 4. Thẻ: Kafka, nhãn đến trễ, rule realtime, bảo trì Iceberg (4 phút)

```
simulator cards (≈30–270 giao dịch/phút) ─► Kafka card.authorizations (3 partition)
  ├─ ClickHouse (vài giây) → rt.card_events → 3 rule → rt.card_alerts → Grafana
  ├─ stream-iceberg (lô 60 s) → stg_stream.card_events → stream-dynamo → DynamoDB txn-state, card-profile
  └─ kafka-sink (5 phút) → landing/cards/authorizations → slv.cards_authorization → silver_cards.card_authorization (733.744)
simulator cards → _inbox/cards/labels (chargeback, trễ 20 ngày) → silver_cards.chargeback (150.340)
gold card_baseline   → card_spend_baseline (914 thẻ), card_category_baseline (14 nhóm) ─► ngưỡng rule ClickHouse (nạp mỗi giờ)
gold card_fraud_eval → card_rule_eval_txn / _daily / _summary                        ─► trang Gian lận thẻ
```

| # | Làm | Kỳ vọng | Nói |
|---|---|---|---|
| T1 | NT: Workspace › Job, `src.cards_authorizations` → tab Checkpoint | Offset từng partition (0, 1, 2), nhãn "chạy trên máy Kafka" | "Cùng một khung sourcing, nhưng mốc là offset Kafka từng partition. Lô chạy trên máy Kafka mỗi 5 phút, không tốn Glue" |
| T2 | NT: `SELECT count(*) FROM silver_cards.chargeback` | 150.340 | "Nhãn gian lận không đến cùng giao dịch, mà đến trễ 20 ngày qua chargeback. Vì vậy không đo precision trên ClickHouse (chỉ giữ 14 ngày), mà chạy lại rule trên lịch sử silver" |
| T3 | NT: `SELECT * FROM track_a_gold.card_spend_baseline LIMIT 3` | p50 / p90 / `night_ratio` từng thẻ | "Gold tính hành vi bình thường của từng thẻ. ClickHouse nạp bảng này mỗi giờ làm ngưỡng: rule so với chính thẻ đó, không so một ngưỡng chung" |
| T4 | NV: trang **Gian lận thẻ** | Backtest 3 rule so với nhãn: kết hợp hai rule precision 0,97, recall 0,995 | Nói rõ: dữ liệu và nhãn là mô phỏng |
| T5 | NT: SQL engine ClickHouse `SELECT count(), max(ingested_at) FROM rt.card_events` | 237.027 dòng (đo 27-12 14:31), tin cuối cách vài giây | Chi tiết ba đường: [KICH-BAN-DEMO-LAKEHOUSE.md](KICH-BAN-DEMO-LAKEHOUSE.md) mục 6 |

**Bảo trì Iceberg cho bảng streaming (mới 27-12, 1 phút).** Bảng `stg_stream.card_events` được commit mỗi phút, nên mỗi ngày sinh khoảng 1.440 file 23 KB và chừng ấy snapshot. Job Glue `fingraph-dev-stream-iceberg-maint` chạy 02:00 mỗi đêm:
- gộp file nhỏ;
- dọn snapshot cũ hơn 1 ngày (giữ ít nhất 60);
- xoá file mồ côi.

| # | Làm | Kỳ vọng | Nói |
|---|---|---|---|
| T6 | Tab 7: Glue → Jobs → `fingraph-dev-stream-iceberg-maint` → Runs | Lần chạy 27-12 SUCCEEDED, 389 giây | |
| T7 | Output log, dòng `[maint] TONG` | `data_files [1275, 5]`, `data_mb [29.2, 11.3]`, `failed_steps 0` | "1.275 file nhỏ gộp còn 5. Luồng sink vẫn ghi trong lúc gộp, nên job không so tổng số dòng mà so từng snapshot gộp với snapshot cha: gộp không được làm mất hay nhân đôi dòng nào" |
| T8 | NT: `SELECT count(*) FROM "stg_stream"."card_events$files"` | 70 file (đo tối 27-12, sau lần gộp buổi chiều), thay vì hơn 1.200 file trước khi gộp | "Không bảo trì thì Athena và job DynamoDB đọc chậm dần theo từng ngày" |

Cột metadata như `committed_at` phải đọc từ bảng `"card_events$snapshots"`. Đọc từ bảng dữ liệu thì app báo cột không tồn tại.

**Xem các version của bảng Iceberg streaming (mới 28-12, 3 phút).** Mỗi lô 60 giây của `stream-iceberg` là một commit, tức một version (snapshot) của `stg_stream.card_events`. Job bảo trì ban đêm thêm một version `replace` (gộp file) và xoá version cũ hơn 1 ngày (giữ ít nhất 60). Các câu dưới chạy trong SQL editor của app (engine Athena), bộ lọc SQL coi là câu đọc. Số đo lúc 14:55–14:59Z ngày 28-12, khoảng 5 phút sau khi bật lại streaming.

V1. Danh sách version, mới nhất trước:
```sql
SELECT committed_at, snapshot_id, parent_id, operation,
       summary['added-records'] AS them, summary['total-records'] AS tong
FROM "stg_stream"."card_events$snapshots"
ORDER BY committed_at DESC LIMIT 10
```

V2. Chuỗi version đang hiệu lực (nhánh `main`):
```sql
SELECT made_current_at, snapshot_id, parent_id, is_current_ancestor
FROM "stg_stream"."card_events$history"
ORDER BY made_current_at DESC LIMIT 10
```

V3. Đếm version theo loại:
```sql
SELECT operation, count(*) AS so_version, min(committed_at) AS tu, max(committed_at) AS den
FROM "stg_stream"."card_events$snapshots" GROUP BY operation
```

V4. Offset Kafka ghi kèm từng version (dùng để chạy tiếp sau khi máy chết):
```sql
SELECT committed_at, summary['added-records'] AS them,
       summary['fingraph.kafka.offsets'] AS offset_kafka
FROM "stg_stream"."card_events$snapshots"
WHERE operation = 'append' ORDER BY committed_at DESC LIMIT 5
```

V5. Time travel: so số dòng bây giờ với 10 phút trước, và với một version cụ thể. Chép `snapshot_id` từ V1; Athena chỉ nhận số viết thẳng, không nhận câu con.
```sql
SELECT (SELECT count(*) FROM stg_stream.card_events) AS bay_gio,
       (SELECT count(*) FROM stg_stream.card_events
          FOR TIMESTAMP AS OF (current_timestamp - INTERVAL '10' MINUTE)) AS truoc_10_phut,
       (SELECT count(*) FROM stg_stream.card_events
          FOR VERSION AS OF <snapshot_id từ V1>) AS tai_version
```

V6. Dòng nào mới có từ một version (so khoá Kafka partition + offset):
```sql
SELECT count(*) AS dong_moi FROM (
  SELECT kafka_partition, kafka_offset FROM stg_stream.card_events
  EXCEPT
  SELECT kafka_partition, kafka_offset FROM stg_stream.card_events FOR VERSION AS OF <snapshot_id từ V1>)
```

V7. File theo phân vùng ngày (thấy tác dụng của job gộp file):
```sql
SELECT partition, record_count, file_count, round(total_size / 1e6, 2) AS mb
FROM "stg_stream"."card_events$partitions" ORDER BY 1 DESC
```

V8. Độ trễ từ Kafka tới Iceberg theo phút:
```sql
SELECT date_trunc('minute', kafka_ts) AS phut, count(*) AS giao_dich,
       round(avg(to_unixtime(ingested_at) - to_unixtime(kafka_ts)), 1) AS tre_giay
FROM stg_stream.card_events
WHERE ingested_at >= current_timestamp - INTERVAL '30' MINUTE
GROUP BY 1 ORDER BY 1 DESC
```

| # | Câu | Kỳ vọng (đo 28-12) | Nói |
|---|---|---|---|
| V1 | Danh sách version | Mỗi phút một dòng `append`, `them` 260–500. Giữa 16:10Z ngày 27-12 và 14:54Z ngày 28-12 có một dòng `replace` lúc 19:04Z (job bảo trì đêm, `them` 111.223) | "Mỗi lô là một version, có cha, có số dòng thêm. Dòng `replace` là job gộp file: dữ liệu không đổi, chỉ đổi file" |
| V2 | Chuỗi version | Mọi dòng `is_current_ancestor = true` | "Bảng chỉ append, không có nhánh rẽ hay rollback. Nếu từng rollback thì version bị bỏ hiện `false`" |
| V3 | Đếm theo loại | `append` 71, `replace` 1, version cũ nhất 27-12 14:52Z | "Chỉ giữ khoảng 1 ngày version. Giữ hết thì metadata phình theo từng phút" |
| V4 | Offset Kafka | `{"0": 374694, "1": 381048, "2": 362746}`, tăng dần qua từng version | "Offset nằm ngay trong commit Iceberg. Máy chết thì job đọc tiếp từ offset của version cuối: không mất, không ghi đôi" |
| V5 | Time travel | 290.127 bây giờ, 288.349 lúc 10 phút trước | "Hỏi bảng ở một thời điểm cũ mà không cần bản sao. Dùng để kiểm lại một báo cáo đã chạy hôm qua" |
| V6 | Dòng mới | 1.193 dòng mới so với version `replace` đêm 27-12 | |
| V7 | File theo ngày | 12-26: 1 file 177.126 dòng; 12-27: 1 file 111.223 dòng; 12-28: 5 file, tăng mỗi phút | "Ngày cũ đã gộp còn một file. Ngày đang ghi thì mỗi phút thêm một file nhỏ, đêm nay job gộp tiếp" |
| V8 | Độ trễ | Khoảng 270 giao dịch/phút, trễ 20–60 giây | "Lô 60 giây, nên trễ trung bình nửa phút: đủ cho tra cứu, còn cảnh báo tức thời là việc của ClickHouse" |

**Lưu ý:**
- Version cũ hơn khoảng 1 ngày bị job bảo trì xoá. `FOR TIMESTAMP AS OF` về trước version cũ nhất (xem V3) sẽ báo lỗi, nên lấy mốc trong khoảng V3.
- `snapshot_id` ở bảng trên đổi mỗi ngày; lúc demo chép lại từ V1.
- Bảng không có cột phân vùng `ingested_day` để lọc: phân vùng ẩn `day(ingested_at)`, nên lọc theo `ingested_at` (V8). Lọc `ingested_day` thì Athena báo `COLUMN_NOT_FOUND`.

---

## 5. Rửa tiền: IBM AML và OpenSanctions (3 phút)

```
IBM AML (simulator aml phát lại qua _inbox)
  → aml_accounts / aml_transfers_history / aml_labels (Spark) + aml_patterns
  → silver_aml: transfer 31.891.251, account 2.087.786, label 31.891.251, laundering_attempt 22.743
  → gold aml_detect → aml_alert (196.493), aml_alert_txn (10.218.714), aml_rule_eval_summary / _typology
  → trang Cảnh báo rửa tiền, Tổng quan tuân thủ; đồ thị Neptune (bật theo phiên)

OpenSanctions (data.opensanctions.org, bộ sanctions)
  → targets CDC5 (CSV phẳng), entities CDC5, delta CDC1 theo phiên bản (mốc = chuỗi phiên bản, vd 20261010194704-euu)
  → silver_opensanctions: target SCD2 (73.803), entity SCD2 (309.003), entity_change (120.541)
  → ontology: so tên khách với đối tượng cấm vận → same_as_review (19 cặp chờ duyệt)
  → trang Trùng tên cấm vận
```

| # | Làm | Kỳ vọng | Nói |
|---|---|---|---|
| A1 | Tab 11: `opensanctions_delta.yml` (`index_url`, `index_follow: [delta_url]`, `require_contiguous`) | | "Nguồn chỉ giữ vài phiên bản delta gần nhất. Nếu mốc cũ hơn phiên bản cũ nhất còn lại, tức đã mất delta, job báo lỗi thay vì âm thầm bỏ qua. Lúc đó chạy lại bản toàn phần" |
| A2 | NT: `SELECT delta_version, count(*) FROM silver_opensanctions.entity_change GROUP BY 1 ORDER BY 1 DESC LIMIT 3` | `20261101194958-ois` 1; `20261101134705-cns` 3; `20261101074705-bmp` 101 | "Mỗi phiên bản delta của OpenSanctions là một lô: biết đối tượng nào bị thêm, sửa, gỡ ở phiên bản nào. Bảng `target` là SCD2: hiện 73.803 phiên bản đều đang hiệu lực (`ds_valid_to = 9999-12-31`), vì từ 01-11 chưa nạp lại bản toàn phần" |
| A3 | NV: **Cảnh báo rửa tiền**, mở một cảnh báo | Giao dịch liên quan, kiểu (FAN-OUT, CYCLE…) | "`laundering_attempt` là ground truth của IBM: đo được rule bắt đúng bao nhiêu theo từng kiểu" |
| A4 | NV: **Trùng tên cấm vận** | 19 cặp khách ↔ đối tượng cấm vận chờ người duyệt | "Máy chỉ đề xuất. Người duyệt quyết định, và quyết định được ghi lại" |

Luồng AML đầy đủ (từ cảnh báo tới hồ sơ): [KICH-BAN-DEMO.md](KICH-BAN-DEMO.md) mục 4b.

---

## 6. OneDrive: người dùng kéo thả CSV và Excel, chạy trực tiếp (5 phút)

Bạn đã kéo `chi_tieu_chi_nhanh_2027-01.csv` và `ket_qua_chi_nhanh_2027-01.xlsx` vào "banking source" từ đầu buổi (mục 0.2).

Cùng một thư mục nhưng có **hai entry**, mỗi entry lọc một loại file và giữ checkpoint riêng:

| Entry | Lọc | Đọc | Ghi vào |
|---|---|---|---|
| `src.onedrive_uploads` | `*.csv` | CSV, UTF-8 | `landing/onedrive/uploads/` |
| `src.onedrive_uploads_xlsx` | `*.xlsx` | sheet đầu, dòng 1 là tên cột (openpyxl, `data_only`: ô công thức lấy giá trị đã tính) | `landing/onedrive/uploads_xlsx/` |

```
Người dùng kéo CSV / Excel vào OneDrive "banking source"
  → Lambda fingraph-dev-trigger → Step Functions job-runner → Glue Python shell (src-shell, 1/16 DPU)
  → đổi refresh token (Secrets Manager) lấy access token Microsoft Graph, ghi lại token mới
  → liệt kê /me/drive/items/<folder_id>/children (chỉ thư mục gốc)
     lọc theo đuôi file; bỏ file < 5 phút tuổi, file khoá tạm ~$; file quá lớn thì dừng trước khi tải
     (CSV > 200 MB, Excel > 64 MB)
  → tải về file tạm (thử lại 3 lần) → đọc thành từng dòng, thêm _src_file, _src_row, _src_item_id, _src_modified
  → landing/onedrive/<uploads | uploads_xlsx>/ingest_date=…/  + manifest
  → mốc = "<lúc sửa>|banking source/<tên file>"  (ghi SAU khi dữ liệu đã nằm trên S3)
```

**CSV (O1–O7):**

| # | Làm | Kỳ vọng | Nói |
|---|---|---|---|
| O1 | Tab 10: OneDrive web, thư mục "banking source" | 2 file vừa kéo (cùng `cafef_articles.csv` đã nạp 30-10) | "Người nghiệp vụ không cần biết S3 hay Glue. Họ thả file vào thư mục quen thuộc" |
| O2 | Tab 11: `sourcing_etl/sources/onedrive/onedrive_uploads.yml` | `folder_id`, `name_pattern: "*.csv"`, `min_age_seconds: 300`, `secret_name` | "Trong file chỉ có tên secret. Refresh token nằm ở Secrets Manager và tự xoay mỗi lần chạy. Thư mục theo ID, nên đổi tên vẫn đọc đúng" |
| O3 | NT: Workspace › Job, `src.onedrive_uploads` → tab Checkpoint | Mốc `2026-10-27T15:15:50Z\|banking source/cafef_articles.csv` | "Mốc là thời điểm sửa cộng đường dẫn. File mới hơn mốc thì nạp. Upload đè file cùng tên thì thời điểm sửa đổi, nên file được nạp lại" |
| O4 | Nút **Chạy ngay** | Lần chạy RUNNING, xong khoảng 1–2 phút | |
| O5 | Tab **Lần chạy**, mở log CloudWatch | `1 file moi: banking source/chi_tieu_chi_nhanh_2027-01.csv (0.00 MB, …)`, SUCCESS, 14 dòng. File `.xlsx` không xuất hiện | "Log ghi rõ file nào, bao nhiêu dòng, ai bấm. Entry CSV không đụng tới file Excel" |
| O6 | Tab Checkpoint lần nữa | Mốc mới trỏ tới file vừa nạp | "Bấm lại thì ra NO_DATA: không nạp trùng" |
| O7 | Tab 6: S3 `landing/onedrive/uploads/ingest_date=2026-12-…/` | File `.ndjson.gz` mới; mở xem thấy 14 dòng kèm `_src_file`, `_src_row` | "Mọi dòng biết nó đến từ file nào, dòng thứ mấy: truy được ngược tới tận file người dùng thả" |

**Excel (X1–X6):**

| # | Làm | Kỳ vọng | Nói |
|---|---|---|---|
| X1 | Tab 10: mở `ket_qua_chi_nhanh_2027-01.xlsx` trên Excel web | 2 sheet `ket_qua`, `ghi_chu`; cột ngày dạng `31/01/2027`, cột đúng/sai | "Phòng kinh doanh làm báo cáo bằng Excel, không ai xuất sang CSV cho mình" |
| X2 | Tab 11: `sourcing_etl/sources/onedrive/onedrive_uploads_xlsx.yml` | Cùng `folder_id`, khác `name_pattern: "*.xlsx"`, `file_format: xlsx`, `sheet: ""`, `header_row: 1`, `max_file_mb: 64` | "Thêm một loại file là thêm một file YAML, không viết code. Tách entry để CSV và Excel có mốc riêng: nạp lỗi bên này không làm lệch bên kia" |
| X3 | NT: Workspace › Job, `src.onedrive_uploads_xlsx` → tab Checkpoint | Chưa có mốc | "Lần chạy đầu nạp mọi file Excel trong thư mục" |
| X4 | Nút **Chạy ngay**, rồi tab **Lần chạy** › log | `1 file moi: banking source/ket_qua_chi_nhanh_2027-01.xlsx (0.01 MB, …)`, SUCCESS, 14 dòng | |
| X5 | Tab 6: S3 `landing/onedrive/uploads_xlsx/ingest_date=2026-12-…/`, mở file `.ndjson.gz` | `"tk_mo_thuc_te": 448` (số), `"dat_chi_tieu": true`, `"ngay_chot": "2027-01-31T00:00:00"`, không có dòng nào của sheet `ghi_chu` | "Khác CSV: Excel giữ kiểu dữ liệu. Số vẫn là số, ngày thành ISO, đúng/sai thành boolean. Chỉ sheet đầu được đọc" |
| X6 | Kể (không làm): file có dòng tiêu đề phía trên bảng, hoặc dữ liệu ở sheet khác | Sửa `header_row: 3` hoặc `sheet: "ket_qua"` trên app (Config & YAML › hotfix), chạy lại | "Excel thật thường có dòng tên báo cáo ở trên. Khai dòng tên cột là đọc đúng, không phải sửa file của người dùng" |

**Đối chiếu nhanh (nếu còn thời gian):** chỉ tiêu (CSV) và thực hiện (Excel) cùng khoá `ma_chi_nhanh + thang`. Chi nhánh `CN023`: chỉ tiêu 80 tài khoản, thực hiện 59, `dat_chi_tieu = false`, ghi chú "duoi 85% chi tieu". Đây chính là chỗ một entry silver sẽ ghép hai nguồn.

**Nói thêm (nếu bị hỏi vì sao chưa có silver):** lược đồ của file upload do người dùng quyết định, mỗi file một kiểu. Khi một loại file ổn định (ví dụ chỉ tiêu chi nhánh hằng tháng), ta viết một entry silver cho đúng mẫu tên đó, khai khoá `ma_chi_nhanh` + `thang`. Lúc đó dữ liệu vào được ontology và app. Bản ghi thô nằm sẵn ở landing.

**Chuyện thật để kể (27-12):**
- 2 file Santander 2,3 GB đặt nhầm vào thư mục làm job treo tới timeout. Log trống vì Python shell đệm stdout.
- Sau đó sửa (ETL #83, #84):
  - tải file về file tạm, thử lại 3 lần;
  - in log từng dòng;
  - dừng ngay khi có file vượt 200 MB, báo đúng tên file.
- Mốc không bao giờ tiến khi chưa nạp xong, nên không mất file nào.

**Dự phòng:**
- Nếu lần chạy báo `qua lon`: còn file lớn trong thư mục, chuyển nó ra rồi bấm lại.
- Nếu entry Excel báo `khong co sheet`: tên ở `sheet` sai. Log in sẵn danh sách sheet đang có, nên chép đúng tên vào hoặc để rỗng.
- Nếu entry Excel báo `cot trung ten`: dòng tên cột có hai cột trùng tên. Job dừng chứ không ghi đè cột (mất dữ liệu im lặng). Sửa tên cột trong file, hoặc đổi `header_row`.
- Nếu log Excel báo "2 file moi": file thử `KET_QUA_HSG12…xlsx` vẫn còn trong thư mục (mục 0.1). Không sao, nói "lần đầu nạp hết file Excel đang có".
- Nếu báo `NO_DATA`: file kéo chưa đủ 5 phút, chờ rồi bấm lại.
- Nếu báo `onedrive_login.py`: refresh token hết hạn (không dùng quá 90 ngày). Đăng nhập lại bằng `python scripts/onedrive_login.py --secret fingraph/src/oauth/onedrive` từ máy có credential quản trị, **không làm trên màn chiếu**.

---

## 7. Các nguồn còn lại (nói nhanh, 2 phút)

| Nguồn | Điểm kỹ thuật đáng nói |
|---|---|
| Santander | File 2,3 GB, 13,6 triệu dòng, đọc bằng Spark (`src-spark`). Silver kiểm 0 trùng khoá, 0 sai kiểu; nạp nhầm file cắt bớt thì dừng. Pretrain chia theo thời gian (train / valid / test / live). Chi tiết: [KICH-BAN-DEMO.md](KICH-BAN-DEMO.md) mục 1 |
| Bank Marketing (UCI) | Đọc thẳng file zip lồng zip qua HTTP (`archive_members: "bank-additional.zip!…"`), không giải nén tay. Khoá là `source_file + source_row`, vì dữ liệu không có khoá tự nhiên |
| Tỷ giá CNB | Một file CSV mỗi năm, CDC5: chụp lại cả năm, silver tự biết dòng nào đổi |
| Tỷ giá Vietcombank | API chỉ trả một ngày mỗi lần gọi. Mốc là **ngày đã gọi xong** (`_window`), không lấy từ bản ghi, nên ngày nghỉ không có dữ liệu vẫn tiến mốc |
| MBD (Hugging Face) | Parquet nằm trong tar.gz, đọc tuần tự, không tải hết vào RAM. 3 bảng chi tiết (hội thoại, vị trí, giao dịch) tắt vì lớn mà chưa dùng |
| PaySim | File đối soát cuối ngày của đối tác ví, nhãn gian lận file riêng. 6,36 triệu giao dịch, trợ lý AI truy vấn được |
| Cho vay | Nhãn vỡ nợ nạp được. 7 bảng JDBC tắt: Postgres của nguồn này nằm trong VPC, nên cần Glue trong VPC (NAT khoảng 32 USD/tháng, ngoài ngân sách) |

**Câu chốt:** "Mỗi nguồn có một cái khó riêng:
- CSDL không cho đọc log thì chụp toàn phần;
- API chỉ trả từng ngày thì mốc theo cửa sổ;
- nhãn đến trễ thì đánh giá trên lịch sử;
- file người dùng có thể to bất thường thì chặn sớm.

Cái khó nằm trong cấu hình và reader, còn luồng phía sau giống hệt nhau: landing bất biến, manifest, silver khử trùng theo khoá, Iceberg có lịch sử."
