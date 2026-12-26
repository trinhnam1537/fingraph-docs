# Luồng streaming Kafka → Iceberg staging → DynamoDB

| | |
|---|---|
| Ngày | 26/12/2026 |
| Code | Repo ETL `streaming/` (PR #71, #72); repo hạ tầng `terraform/modules/kafka/stream.tf` (PR #60) |
| Vận hành | `ha-tang/SETUP-LOG.md`, mục "Luồng streaming Kafka → Iceberg staging → DynamoDB (12-26)" |
| Thiết kế tổng thể | `PHAN-TICH-THIET-KE-WEB.md` mục 10.5 và 11.3 |

## 1. Mục đích

Giao dịch thẻ trong topic `card.authorizations` đã có hai đường đi:
- ClickHouse: luật gian lận realtime và Grafana;
- kafka-sink: 5 phút một lô vào landing, sau đó vào silver.

Luồng mới thêm đường thứ ba:
1. một bảng **staging Iceberg** chỉ append, giữ 7 ngày, có offset Kafka của từng bản ghi;
2. từ staging, **hai bảng DynamoDB** để tra cứu tức thời:
   - trạng thái từng giao dịch;
   - hồ sơ hành vi từng thẻ (số giao dịch 1 giờ / 24 giờ, tổng tiền, số đơn vị chấp nhận thẻ...).

## 2. Thành phần

| Thành phần | Chạy ở | Kiểu | Job id trong `job_log` |
|---|---|---|---|
| `stream-iceberg` (`streaming/iceberg_sink.py`) | Máy Kafka, venv `/opt/fingraph/stream-venv-1` | systemd service, Restart=always, MemoryMax=700M | `stm.card_events_iceberg` (RUN# mỗi 10 phút) |
| `stream-dynamo` (`streaming/dynamo_upsert.py`) | Máy Kafka | systemd timer, 60 giây sau lần chạy trước | `stm.card_profile_dynamo` (RUN# khi có dữ liệu, CKPT#LATEST) |
| `stg_stream.card_events` | S3 `track-a/stg_stream/card_events`, Glue Catalog | Iceberg v2, phân vùng `day(ingested_at)` | không có |
| `fingraph-dev-stream-txn-state` | DynamoDB on-demand, PK `trans_num`, TTL `expires_at` 30 ngày | không có | không có |
| `fingraph-dev-stream-card-profile` | DynamoDB on-demand, PK `card_token`, TTL 30 ngày | không có | không có |

Bật tắt cùng các luồng khác bằng `streaming.sh start|stop` (hoặc nút ở Workspace › Streaming). Cờ bật nằm ở
`/data/streaming/ENABLED` trên ổ EBS rời, nên máy spot bị thay vẫn giữ đúng trạng thái.

## 3. `stream-iceberg`: exactly-once phía lake

- Consumer group `fingraph-src-stream-iceberg`, user SASL `fingraph-lake-sink` (ACL theo tiền tố `fingraph-src-`).
- Gom lô 60 giây hoặc 5.000 bản ghi. Mỗi lô thành **một snapshot**, có thuộc tính `fingraph.kafka.offsets` = offset
  kế tiếp của từng partition.
- Thứ tự: commit Iceberg trước, commit offset Kafka sau.
- Khi được giao partition (`on_assign`), tiến trình seek tới offset ghi trong snapshot mới nhất, không tin offset đã
  commit trong Kafka. Bản ghi có offset nhỏ hơn offset đã ghi bị bỏ.

Nhờ vậy, chết ở bất kỳ điểm nào cũng không mất, không trùng:

| Chết lúc | Khởi động lại |
|---|---|
| Trước khi commit Iceberg | Lô chưa có trong lake; đọc lại từ offset của snapshot trước |
| Sau Iceberg, trước Kafka | Lô đã có trong lake; snapshot mới nhất chỉ tới sau lô, nên không đọc lại |
| Xung đột commit (hai writer) | `CommitFailedException`: refresh bảng rồi thử lại |

**Dọn dẹp mỗi giờ:**
- xoá dòng có `ingested_at` cũ hơn 7 ngày (theo phân vùng ngày, chỉ sửa metadata);
- `expire_snapshots` các snapshot cũ hơn 24 giờ.

Bảng không có cột cá nhân. Chỉ giữ `card_token` (md5 số thẻ), số thẻ đã che, vị trí, số tiền.

## 4. `stream-dynamo`: upsert idempotent

1. Đọc `CKPT#LATEST.watermark` (giá trị `ingested_at` lớn nhất đã xử lý). Lần đầu: 24 giờ trước.
2. Quét staging với điều kiện `ingested_at > watermark − 2 phút`. Khoảng chồng 2 phút để không sót lô commit trễ.
   Mỗi lần tối đa 200.000 dòng, không cắt đôi một lô.
3. `stream-txn-state`: gộp bản mới nhất theo `trans_num`, rồi `BatchWriteItem` Put (ghi đè cả item, nên idempotent).
4. `stream-card-profile`: với các thẻ có giao dịch mới, tính lại cửa sổ từ 25 giờ staging: `cnt_1h`, `cnt_24h`,
   `amt_24h`, `max_amt_24h`, `merchants_24h`, `online_24h`. Ghi bằng `UpdateItem SET`, điều kiện
   `attribute_not_exists(as_of) OR as_of <= :as_of`.
   - Dùng SET, không dùng ADD, nên chạy lại cho cùng kết quả.
   - Lần chạy cũ đến muộn không ghi đè lần mới.
5. Lưu watermark mới. Ghi RUN# với số giao dịch **mới** (không tính phần đọc chồng).

## 5. Vì sao chọn cách này

| Phương án | Vì sao không chọn |
|---|---|
| Glue Streaming | Tối thiểu 2 DPU chạy liên tục, khoảng 630 USD/tháng (ngân sách 80 USD); Glue ngoài VPC không tới IP riêng của broker |
| Kafka Connect + Iceberg sink | Thêm một JVM vào máy t3.medium 4 GB vốn đã chạy Redpanda, ClickHouse, Grafana |
| Ghi thẳng Kafka → DynamoDB | Mất bản staging có offset để đối chiếu và phát lại; khó chứng minh không mất, không trùng |

pyiceberg 0.10 chạy trong một tiến trình Python khoảng 480 MB RAM trên máy sẵn có. Chi phí thêm chỉ là DynamoDB
on-demand và S3, dưới 1 USD/tháng ở lưu lượng demo.

## 6. Kiểm chứng (26/12/2026)

- **Test tự động:** `tests/streaming/test_streaming.py`, 10 test.
  - Dùng SqlCatalog SQLite + moto DynamoDB.
  - Kiểm: làm tròn số tiền; commit offset sau Iceberg; khởi động lại đọc offset từ snapshot; bỏ bản ghi trùng
    offset; điều kiện `as_of`; chạy lại không đổi kết quả; dọn dẹp.
- **Trên máy thật:**
  - Lần đầu: 45.771 dòng staging = 45.771 `trans_num` khác nhau. `stream-dynamo` ghi 45.713 giao dịch,
    33.828 thẻ trong 114 giây; các lần sau khoảng 5 giây. Trễ staging → DynamoDB 11–139 giây.
  - SIGKILL `stream-iceberg` giữa chừng. Sau khi systemd khởi động lại, ở mỗi partition số dòng = số offset khác
    nhau = max − min + 1 (15.403 / 15.155 / 15.374).

Câu kiểm lại được trên trang Dữ liệu:

```sql
SELECT kafka_partition, count(*) n, count(DISTINCT kafka_offset) d,
       max(kafka_offset) - min(kafka_offset) + 1 span
FROM stg_stream.card_events GROUP BY 1 ORDER BY 1;
-- đúng khi n = d = span ở mọi partition
```

## 7. Giới hạn

- `stream-txn-state` mới có trạng thái `AUTHORIZED`; chargeback (`card.chargebacks`) chưa được nối vào.
- Cửa sổ hồ sơ thẻ tính lại từ staging, nên chỉ đúng khi staging còn đủ 25 giờ (giữ 7 ngày, đủ).
- Lần chạy đầu sau thời gian dài tắt đọc 24 giờ dữ liệu, mất vài phút.
- Chưa có compaction cho staging (lô 60 giây cho ra khoảng 1.440 file nhỏ mỗi ngày). Ở lưu lượng demo, Athena vẫn
  đọc nhanh; khi lưu lượng lớn thì thêm `stg_stream.card_events` vào job bảo trì Iceberg.
