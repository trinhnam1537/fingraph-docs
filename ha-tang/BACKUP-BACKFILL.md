# Backup, khôi phục và backfill

Review ngày 19-12-2026, dựa trên kiểm thực tế trên AWS. Code nằm ở hai nhánh:
- Repo hạ tầng, nhánh `feat/ops-alerting-backup`: `modules/lakehouse`, `modules/kafka/backup.tf`, `modules/silver`, `envs/dev`.
- Repo ETL, nhánh `feat/alert-backfill`: `scripts/backfill.py`.

## 1. Hiện trạng trước khi sửa

| Thành phần | Có gì để khôi phục | Đánh giá |
|---|---|---|
| Bucket lakehouse (~62 GB: landing, silver, gold, onto, pretrain) | Versioning **Suspended**; chỉ có snapshot Iceberg (giữ 7 ngày, tối thiểu 5) | Xoá nhầm prefix S3, `DROP TABLE ... PURGE`, hay `remove_orphan_files` xoá nhầm thì **không lấy lại được** |
| `landing/` (dữ liệu thô, nguồn để phát lại) | Lifecycle **xoá sau 30 ngày** | File cũ nhất còn lại là ngày 18-11. Mọi bản thô trước đó đã mất. **Silver giờ là bản duy nhất của lịch sử Berka/corebank cũ**, mà silver lại không có backup |
| `src-job-log` (checkpoint `CKPT#LATEST`, offset Kafka) | PITR chỉ bật cho prd, dev **tắt** | Mất bảng thì mọi job cdc1 kéo lại từ `initial_watermark`, Kafka đọc lại từ offset sớm nhất |
| `slv-job-log` (`TRIG#`: manifest nào đã vào silver) | Không có PITR | Mất bảng thì không biết gì đã xử lý; chạy lại có thể áp trùng |
| `job_config` (src, slv) | Không cần | `config-sync` dựng lại từ YAML trong git |
| `reco-serving` | PITR tắt có chủ ý | Dựng lại được bằng `push_serving` từ `_exports/reco_offers` / gold |
| EBS `kafka-data` (Postgres core banking, log Redpanda, ClickHouse, mật khẩu SCRAM) | Chỉ có `prevent_destroy`, **không snapshot** | Postgres là **nguồn** của mọi entry `corebank_*`. Hỏng ổ hoặc xoá nhầm trong máy thì mất nguồn |
| Glue Data Catalog | Không | Bảng Iceberg có thể đăng ký lại từ `metadata.json` trên S3, nhưng chỉ khi file còn |
| Neptune | Backup tự động 1 ngày | Đủ: đồ thị dựng lại được từ tầng onto bằng `export_neptune` |
| Terraform state | Bucket tfstate có versioning | Đủ |
| Secrets Manager | Cửa sổ khôi phục 30 ngày (mặc định) | Đủ |
| Code ETL | Git + zip release theo SHA trong `_ops/etl/releases/` | Đủ |

## 2. Sau khi sửa

| Thay đổi | Cấu hình | Chi phí ước tính |
|---|---|---|
| **Bật versioning** bucket lakehouse | Bản cũ (bị ghi đè hoặc xoá) giữ `noncurrent_days = 14` ngày rồi tự xoá; dọn delete marker mồ côi | Chỉ tính phần dữ liệu bị thay trong 14 ngày (compaction, expire, orphan): vài GB, **< 1 USD/tháng** |
| **Landing không xoá sau 30 ngày nữa** | Sau 30 ngày chuyển **Glacier Instant Retrieval** (đọc tức thì, Spark đọc như thường); xoá sau **400 ngày**. File < 128 KB (manifest) để ở Standard | ~3 GB, vài cent/tháng |
| **PITR** cho `src-job-log` (cả dev) và `slv-job-log` | Khôi phục về bất kỳ giây nào trong 35 ngày | Bảng vài MB, ~0 |
| **Snapshot EBS hằng ngày** (DLM) | 18:00 UTC (01:00 VN, sau simulator core banking 17:00 UTC), giữ 7 bản, snapshot tăng dần | < 1 USD/tháng; máy tắt thì phần thay đổi gần như 0 |

Mục tiêu khôi phục sau thay đổi (môi trường dev, một region):

| Sự cố | RPO (mất tối đa) | RTO (dựng lại trong) |
|---|---|---|
| Ghi sai qua Iceberg (job lỗi logic) | 0: rollback snapshot | Vài phút |
| Xoá nhầm object / prefix S3 | 0 nếu phát hiện trong 14 ngày | 30 phút – vài giờ (mục 3.1) |
| Silver hỏng nặng, dựng lại từ thô | 0 trong 400 ngày landing | Vài giờ Glue (mục 4) |
| Mất bảng checkpoint / TRIG# | 0 (PITR) | 15–30 phút |
| Mất ổ dữ liệu máy nguồn | ≤ 24 giờ (snapshot ngày) | ~30 phút (mục 3.3) |
| Mất cả region | Không che (ngoài phạm vi đồ án) | Phương án production: S3 Cross-Region Replication + DynamoDB global table |

## 3. Khôi phục

### 3.1 Khôi phục object bị xoá (S3 versioning)

```powershell
$B = "fingraph-lakehouse-dev-439024108643"
# Xem phiên bản và delete marker của một prefix
aws s3api list-object-versions --bucket $B --prefix track-a/silver_corebank.db/trans/ --profile fingraph `
  --query "DeleteMarkers[?IsLatest].[Key,VersionId]" --output text
# Gỡ delete marker = object hiện lại
aws s3api delete-object --bucket $B --key <key> --version-id <id-cua-delete-marker> --profile fingraph
```

Xoá nhiều object thì lặp qua danh sách delete marker có `IsLatest`, hoặc dùng S3 Batch Operations.

### 3.2 Bảng Iceberg ghi sai

1. Rollback về snapshot trước. `scripts/backfill.py` tự chụp `current_snapshot_id` vào `_ops/backfill/<entry>/*.json` trước khi chạy:
   ```sql
   -- Spark (Glue job ddl-apply, hoặc notebook có catalog glue_catalog)
   CALL glue_catalog.system.rollback_to_snapshot('silver_cards.card_authorization', <snapshot_id>);
   ```
2. Snapshot đã hết hạn (quá 7 ngày) nhưng file vẫn còn trong 14 ngày versioning: trỏ lại bảng về `metadata_location` cũ.
   - Lấy `metadata_location` từ file mốc của backfill, hoặc từ `aws glue get-table-versions`.
   - Ghi lại bằng `aws glue update-table`.
   - Khôi phục các data file đã bị xoá theo mục 3.1.
3. Trước một thao tác rủi ro mà không qua backfill.py: gắn Iceberg tag (`ALTER TABLE ... CREATE TAG ... RETAIN 30 DAYS`). Snapshot có tag không bị `expire_snapshots` xoá.

### 3.3 Khôi phục ổ dữ liệu máy nguồn

1. Tìm snapshot:
   ```powershell
   aws ec2 describe-snapshots --owner-ids self --filters Name=tag:Name,Values=fingraph-dev-kafka-data --profile fingraph
   ```
2. Tắt máy nguồn: `kafka_enabled = false`, `terraform apply`.
3. Tạo volume mới từ snapshot, cùng AZ với volume cũ:
   ```powershell
   aws ec2 create-volume --snapshot-id <snap> --availability-zone <az> --volume-type gp3 --profile fingraph
   ```
4. Đổi volume trong state Terraform:
   ```powershell
   terraform state rm module.kafka.aws_ebs_volume.data
   terraform import module.kafka.aws_ebs_volume.data <vol-moi>
   ```
   Thêm tag `Name = fingraph-dev-kafka-data` cho volume mới.
5. Bật lại máy nguồn: `kafka_enabled = true`, `terraform apply`.
6. Postgres và Redpanda tự phục hồi bằng WAL/log khi khởi động (snapshot là crash-consistent).
7. Kafka sink đọc tiếp từ offset trong `src-job-log`. Nếu offset lớn hơn high-watermark (log Redpanda bị lùi về bản snapshot), consumer sẽ dùng `auto_offset_reset`, nên phải kiểm `streaming.sh status`.

### 3.4 Khôi phục bảng DynamoDB (PITR)

```powershell
aws dynamodb restore-table-to-point-in-time --source-table-name fingraph-dev-src-job-log `
  --target-table-name fingraph-dev-src-job-log-restore --restore-date-time 2026-12-19T10:00:00Z --profile fingraph
```

PITR khôi phục ra **bảng mới**. Sau đó:
- Hoặc chép item về bảng gốc.
- Hoặc đổi tên: xoá bảng gốc, tạo lại từ backup có tên gốc, rồi `terraform import`.

## 4. Chiến lược backfill

Nguyên tắc: **landing là nguồn chân lý để phát lại**. Mọi tầng sau đều phải dựng lại được từ landing, và từ nguồn
nếu landing đã hết hạn. Mỗi tầng có một cách backfill:

```
Nguồn (Postgres, API, Kafka) ──(1) kéo lại──▶ landing/ + manifest ──(2) phát lại──▶ silver ──(3) dựng lại──▶ gold / pretrain / onto ──(4)──▶ recsys, Neptune
```

### Chọn cách nào

| Tình huống | Cách | Lệnh |
|---|---|---|
| Chuỗi kích silver hỏng hoặc tắt; manifest nằm trên S3 chưa xử lý (watchdog báo `backlog`) | (2) chế độ **pending**, gộp theo ngày | `python scripts/backfill.py run --entry cards_authorization --from 2026-12-02 --by-day` |
| Dữ liệu **đến muộn** làm SCD2 từ chối (`OutOfOrderError`) | (2) chế độ **rebuild** từ ngày của lô muộn | `python scripts/backfill.py run --entry corebank_client --from 2026-12-01 --rebuild` |
| Sửa logic silver (đổi cast, thêm cột tính, sửa key) cần tính lại lịch sử | Merge code mới, rồi (2) **rebuild** từ ngày đầu muốn tính lại | như trên, `--from` = ngày đầu |
| Nguồn gửi lại dữ liệu đã sửa / landing hết hạn / bỏ sót bản ghi (lookback CDC không đủ) | (1) kéo lại từ nguồn, rồi (2) | mục 4.2 |
| Sửa logic gold / pretrain / onto | (3) chạy lại job: các bảng này `createOrReplace` toàn bộ, nên chạy lại là tự đúng | `aws glue start-job-run --job-name fingraph-dev-gold-spark` (TRANSFORMS.md) |

### 4.1 Phát lại landing → silver (`scripts/backfill.py`)

Luôn chạy `plan` trước. Lệnh này chỉ đọc và in ra:
- Số manifest và tổng bản ghi.
- Số lần Glue sẽ chạy.
- Ngày nào được gộp.
- Manifest nào **mất file thô**.

```powershell
python scripts/backfill.py plan --entry cards_authorization --from 2026-12-01 --by-day
```

Ví dụ thật ngày 19-12 với entry `cards_authorization`:
- 43/44 manifest chưa vào silver, 49 081 bản ghi.
- Không gộp thì 43 lần Glue; `--by-day` còn **14** lần.
- Ngày 02-12 (2 manifest), 10-12 (1) và 13-12 (29) được gộp. Ngày 03-12 đã có một manifest vào silver nên không gộp.

`run` làm theo thứ tự:
1. Chụp mốc bảng đích (`metadata_location`, `current_snapshot_id`) vào `s3://…/_ops/backfill/<entry>/<thời điểm>.json`.
2. Gọi Lambda trigger **tuần tự** theo `created_at` của manifest. Mỗi bước đợi xong mới sang bước sau; một bước lỗi là **dừng**, vì thứ tự quan trọng với SCD2.
   - Chế độ `--rebuild`: bước đầu mang `rebuild_from`. Writer SCD2 xoá các phiên bản từ ngày đó và mở lại bản bị đóng, rồi mọi manifest được áp lại (`force`).
   - Chế độ `--by-day`: ngày nào **mọi** manifest đều chưa xử lý thì chạy một lần `data_date` (đọc cả partition ngày), rồi ghi `TRIG#` = SUCCESS cho các manifest đó. Nhờ vậy chuỗi kích sau này trả `DUPLICATE`, không áp trùng.
3. Chụp mốc sau và in lệnh rollback.

Vì sao an toàn khi chạy lại:
- Writer append xoá theo `ds_source` trước khi ghi.
- SCD2 hoàn tác đúng phần của manifest hoặc ngày.
- `TRIG#` chặn áp trùng.

Gộp theo ngày đọc cả file của lần chạy bị chết giữa chừng (file có nhưng manifest không có). Bản trùng khi đó
được khử bởi `dedup` theo key trong cùng lần chạy, nên **chỉ gộp ngày cho entry có khai `technical.keys`**.
Entry sự kiện không có key thì chạy từng manifest.

Chi phí: mỗi đơn vị là một lần Glue `slv-spark` (2 DPU, khoảng 1–3 phút). Plan in số lần chạy trước khi bạn xác nhận.

### 4.2 Kéo lại từ nguồn

Dùng khi landing không còn, hoặc khi nghi bỏ sót bản ghi.
- **cdc5 (ảnh chụp toàn bộ)**: chạy lại job src như thường. Mỗi lần đã là toàn bộ dữ liệu.
- **cdc1 JDBC/API (mốc thời gian)**:
  1. Ghi lại mốc hiện tại: `{"job_id": "src.<entry>", "action": "status"}`.
  2. Đặt mốc lùi về thời điểm cần kéo lại. Sửa `CKPT#LATEST.watermarks.default` trong `src-job-log`; PITR đã bật nên sửa nhầm vẫn lấy lại được.
  3. Chạy job với `chain: false`.
  4. Backfill silver bằng `--rebuild` từ ngày đó. Silver khử trùng theo `ds_key` / `ds_cdc_index`, nên phần chồng lấn với dữ liệu cũ không nhân đôi.
- **Kafka**: chỉ phát lại được trong thời gian giữ log của Redpanda (72 giờ). Lùi offset trong `CKPT#LATEST` (mỗi partition một khoá). Quá 72 giờ thì chỉ còn landing.

### 4.3 Sau khi backfill silver

1. Chạy lại gold → pretrain → onto (đúng thứ tự, mỗi tầng `createOrReplace` nên không cần dọn).
2. Nếu tầng onto đổi: `neptune-ops load`.
3. Recsys dùng dữ liệu mới từ lần chấm tuần sau, hoặc chạy pipeline MLOps bằng tay.
4. Kiểm số dòng trước/sau trên Athena; watchdog sẽ gửi thư "ĐÃ HỒI PHỤC" cho cảnh báo `backlog`.

## 5. Còn chưa làm

- Backup chéo region (CRR) và DynamoDB global table: ngoài phạm vi dev.
- Backfill tự động khi watchdog thấy `backlog`. Hiện có chủ ý để người bấm, vì backfill tốn Glue.
- Tầng gold dựng lại toàn bộ mỗi lần chạy: đơn giản và đúng với dữ liệu muộn, nhưng chi phí tăng theo dung lượng.
  Khi lớn hơn nên chuyển sang incremental theo partition bị ảnh hưởng, kèm Write-Audit-Publish (Iceberg branch).
