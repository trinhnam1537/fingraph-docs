# Luồng streaming: Redpanda, SASL, topic, consumer, cách bật

Tài liệu vận hành cho mọi thứ đi qua Kafka (Redpanda) trên **máy nguồn EC2** (`modules/kafka`).
Phần rule gian lận và dashboard ở [`REALTIME-FRAUD.md`](REALTIME-FRAUD.md); nhật ký từng lần apply ở
[`SETUP-LOG.md`](SETUP-LOG.md).

> **Trạng thái 11-18: ĐANG CHẠY trên dev** (`streaming_autostart = true`). Producer thẻ 2 tin/giây, kafka-sink 5 phút/lần
> (lô đầu 14:17 UTC: `SUCCESS doc=1416 ghi=1416`), ClickHouse ingest lag 0, rule bắn cảnh báo. Topic AML vẫn rỗng,
> silver chain vẫn tắt. Tắt bằng `streaming.sh stop`, xem [mục 6](#6-bật--tắt).

## 1. Kiến trúc

```
                         máy nguồn EC2 t3.medium spot (VPC, subnet private)
 ┌──────────────────────────────────────────────────────────────────────────────────────────┐
 │  Postgres core banking ──(chủ thẻ)──┐                                                     │
 │                                     ▼                                                     │
 │  fingraph-cards-stream ──SASL──► Redpanda ──┬─SASL─► fingraph-kafka-sink (5 phút/lần) ────┼──► S3 landing/
 │   (user cards-producer)   card.authorizations│        user lake-sink, mốc ở DynamoDB      │    → silver → Gold
 │                                             │                                             │
 │  (chưa có unit) aml replay ──SASL──► aml.interbank.transfers                             │
 │   (user aml-producer)                        └─SASL─► ClickHouse (Kafka engine) ─► Grafana │
 │                                                       user clickhouse, group fingraph-rt-*  │
 │  Redpanda Console :8080 ──SASL (user console, chỉ đọc)                                     │
 └──────────────────────────────────────────────────────────────────────────────────────────┘
   Glue Streaming: CHƯA tạo (enable_streaming = false), xem mục 5.3

   Nguồn LAKE (mục 5.4): ClickHouse đọc thẳng S3, không qua Kafka
   landing/_manifests (mỗi lô kafka-sink) ──► lake.landing_batches  (5 phút) ─┐
   silver_cards.card_authorization (Iceberg) ─► lake.silver_*        (15 phút) ├─► Grafana "Lake — thẻ"
   rt.card_events (Kafka) ───────────────────► lake.v_reconcile_hourly ─────────┘   (đối soát Kafka ↔ lake)
```

**Grafana có hai nguồn, hai vai trò:** dashboard "Gian lận thẻ — realtime" chỉ đọc `rt.*` (Kafka → ClickHouse,
trễ vài giây). Dashboard "Lake — giao dịch thẻ theo micro-batch" đọc `lake.*`: dữ liệu đã **chốt** trong lake, thay đổi
theo từng lô (phút/giờ), và đối chiếu với `rt.*` để biết lake có đủ không.

- **Một topic, nhiều consumer.** Mỗi consumer có user và consumer group riêng, giữ offset riêng; dừng
  consumer này không ảnh hưởng consumer kia.
- **Nhãn gian lận không đi qua Kafka.** Producer ghi nhãn thành file trễ 20 ngày (`landing/_inbox/cards/labels/`),
  giống chargeback thật. Kafka chỉ chở sự kiện.
- Mọi thứ chạy **trên một máy**, không dùng MSK hay Glue Streaming: chi phí ở [mục 8](#8-tài-nguyên-và-chi-phí).

## 2. Nguồn dữ liệu

| Topic | Producer (code repo ETL) | Nội dung | Key | Tốc độ | Trạng thái |
|---|---|---|---|---|---|
| `card.authorizations` | `simulators.cards.stream generate --live --rate 2`, unit `fingraph-cards-stream` | Giao dịch thẻ kiểu Sparkov: số thẻ đã che, `card_token`, merchant, nhóm, số tiền, toạ độ. Không có `is_fraud` | `card_token` | 2 tin/giây (~170 nghìn/ngày), `event_ts` theo giờ thật | Topic có sẵn, còn 255.754 tin cũ (ngày tương lai tới 2027-02, retention 7 ngày tự xoá). Producer **tắt** |
| `aml.interbank.transfers` | `simulators.aml.replay stream --dataset HI-Small`, **chưa có unit** | IBM AML: giao dịch liên ngân hàng, không có `is_laundering` | `from_account` | Tuỳ `--speed`; HI-Small ~6 tin/giây ở tốc độ thật | Topic **rỗng**, mới tạo 11-14 |

Chi tiết schema: repo ETL `docs/sourcing/cards.md`, `docs/sourcing/ibm-aml.md`.

Nguồn đi kèm, không qua Kafka:

| Nguồn | Vai trò |
|---|---|
| Postgres core banking (cùng máy) | Producer thẻ đọc `core.card` + `client` để lấy chủ thẻ thật (919 thẻ). Thiếu thì thêm chủ thẻ Faker (số thẻ `5299990…`) cho đủ nhịp |
| `landing/_inbox/cards/labels/` | Nhãn gian lận, trễ 20 ngày (entry `cards_chargebacks`) |
| `serving/realtime/*.parquet` | Baseline từng thẻ từ Gold, ClickHouse nạp mỗi giờ (`REALTIME-FRAUD.md`) |

## 3. Topic

Do `kafka-init.sh` tạo khi máy khởi động. Topic đã có thì script **ép lại** cấu hình: sửa trong repo, boot sau tự áp.

| Topic | Partition | Replica | `retention.ms` | `retention.bytes` (mỗi partition) | Khác |
|---|---|---|---|---|---|
| `card.authorizations` | 3 | 1 | 7 ngày | 4 GiB | `cleanup.policy=delete`, `compression.type=producer`, `max.message.bytes=1 MiB` |
| `aml.interbank.transfers` | 3 | 1 | 7 ngày | 4 GiB | như trên |

- **3 partition**: Redpanda chạy `--smp=1` (1 lõi), thêm partition không tăng thông lượng. Đủ cho 3 consumer song song sau này.
- **Replica 1**: một broker. Mất máy không mất dữ liệu vì dữ liệu nằm trên EBS rời (`/data/redpanda`), chỉ ngừng dịch vụ.
- **`retention.bytes`**: chặn trên khi producer chạy nhanh bất thường (sự cố 11-09). 2 topic × 3 partition × 4 GiB = 24 GiB tối đa, trên đĩa 50 GB dùng chung với ClickHouse/Postgres.
- Producer dùng gzip (`compression.type=producer` giữ nguyên cách nén của producer).

## 4. Xác thực và phân quyền

### 4.1 Cơ chế

- **SASL/SCRAM-SHA-512**, chỉ user + mật khẩu, **không TLS**. Broker chỉ nghe trong VPC: Security Group mở 19092 cho
  CIDR VPC và `admin_cidrs`. SHA-512 thay vì 256 vì Glue Kafka connection chỉ hỗ trợ SCRAM-SHA-512.
- Bật bằng cluster config `enable_sasl=true`: **mọi** listener Kafka (9092 trong mạng compose, 19092 trong VPC)
  bắt buộc đăng nhập, và ACL có hiệu lực. Kết nối không đăng nhập bị broker đóng ngay.
- Superuser duy nhất: `fingraph-admin`.
- **Admin API (9644)** không cần đăng nhập, nên chỉ nghe `127.0.0.1` trên máy, Security Group không mở cổng này.
  Ai vào được máy (SSM, quyền root) mới quản lý được user và cluster.

### 4.2 User và quyền

| User | Dùng bởi | Topic | Consumer group | Cluster |
|---|---|---|---|---|
| `fingraph-admin` | `kafka-init.sh`, `/opt/fingraph/bin/rpk` | tất cả (superuser) | tất cả | tất cả |
| `fingraph-cards-producer` | `cards-stream.sh` | `card.authorizations`: WRITE, DESCRIBE | — | IDEMPOTENT_WRITE |
| `fingraph-aml-producer` | replay AML (chạy tay) | `aml.interbank.transfers`: WRITE, DESCRIBE | — | IDEMPOTENT_WRITE |
| `fingraph-lake-sink` | `kafka-sink.sh` → `sourcing.main` | cả 2 topic: READ, DESCRIBE | tiền tố `fingraph-src-`: READ, DESCRIBE | — |
| `fingraph-clickhouse` | ClickHouse Kafka engine | `card.authorizations`: READ, DESCRIBE | tiền tố `fingraph-rt-`: READ, DESCRIBE | — |
| `fingraph-console` | Redpanda Console | `*`: READ, DESCRIBE, DESCRIBE_CONFIGS | `*`: DESCRIBE | DESCRIBE, DESCRIBE_CONFIGS |

`IDEMPOTENT_WRITE` cần vì producer bật `enable.idempotence` (thử lại không sinh bản trùng). Thiếu quyền này
producer chết ngay với `CLUSTER_AUTHORIZATION_FAILED`.

Đã kiểm (Redpanda v24.2.7 local, 11-14): producer thẻ ghi được topic thẻ nhưng ghi topic AML bị chặn
(`TOPIC_AUTHORIZATION_FAILED`); `lake-sink` đọc được nhưng không ghi được; user `clickhouse` dùng group
`fingraph-src-cards` bị chặn (`GROUP_AUTHORIZATION_FAILED`); sai mật khẩu hoặc không đăng nhập đều bị từ chối.

### 4.3 Mật khẩu ở đâu

| Nơi | Nội dung |
|---|---|
| `/data/kafka-secrets/<user>` (EBS rời, root, 600) | Mật khẩu gốc, 48 ký tự hex, sinh **một lần** bằng `openssl rand`. Máy spot bị thay thì vẫn khớp với user lưu trong `/data/redpanda` |
| `/opt/fingraph/secrets/kafka-console.env` (600) | `KAFKA_SASL_*` cho Console (`env_file` của compose) |
| `/opt/fingraph/realtime/clickhouse/config.d/kafka-auth.xml` (uid 101, 400) | `<kafka><sasl_*>` cho mọi bảng `ENGINE = Kafka`. Do `realtime-sync.sh pre` sinh |
| Biến môi trường của tiến trình | `cards-stream.sh`, `kafka-sink.sh` đọc file rồi `export KAFKA_SASL_USERNAME/PASSWORD` |

**Không có** trong Terraform state, repo, S3, hay DynamoDB: entry sourcing chỉ ghi `"${KAFKA_SASL_PASSWORD}"`,
config-sync lưu YAML thô, giá trị thật chỉ có lúc chạy (`sourcing/config.py`, `_expand_env`).

```bash
sudo cat /data/kafka-secrets/fingraph-lake-sink            # xem mật khẩu một user
# Đổi mật khẩu: xoá file rồi chạy lại init (user được đặt lại theo file). Sau đó restart client dùng user đó
sudo rm /data/kafka-secrets/fingraph-lake-sink && sudo /opt/fingraph/bin/kafka-init.sh pre && sudo /opt/fingraph/bin/kafka-init.sh post
```

### 4.4 Code phía client (repo ETL, từ `2c56cda`)

```yaml
# sourcing_etl/sources/cards/cards_authorizations.yml
kafka:
  bootstrap_servers: "${KAFKA_BOOTSTRAP}"
  topic: card.authorizations
  group_id: fingraph-src-cards           # phải bắt đầu bằng fingraph-src- (ACL tiền tố)
  sasl_username: "${KAFKA_SASL_USERNAME}"
  sasl_password: "${KAFKA_SASL_PASSWORD}"
  # sasl_mechanism: SCRAM-SHA-512        # mặc định
```

- Biến chưa đặt (chạy local với Redpanda không xác thực) thì reader và producer tự dùng PLAINTEXT.
- Producer (`simulators.common.kafka_producer`) đọc `KAFKA_SASL_USERNAME` / `KAFKA_SASL_PASSWORD` / `KAFKA_SASL_MECHANISM`.
- Client ngoài Python (librdkafka, Java…): `security.protocol=SASL_PLAINTEXT`, `sasl.mechanism=SCRAM-SHA-512`.

## 5. Các "job" của luồng

| Thành phần | Chạy ở đâu | Kích hoạt | Đọc / ghi | Trạng thái 11-14 |
|---|---|---|---|---|
| `kafka-init.sh pre/post` | máy nguồn, trong `fingraph.service` | mỗi lần boot | user, SASL, topic, ACL | **đã chạy** |
| `fingraph-cards-stream.service` | máy nguồn, systemd | liên tục, `Restart=always`, tự restart mỗi ngày để nhận code ETL mới | ghi `card.authorizations` | cài, **tắt** |
| `fingraph-kafka-sink.timer` → `.service` | máy nguồn, systemd | 3 phút sau boot, rồi 5 phút sau lần trước xong | đọc topic → `landing/cards/authorizations/` (entry `cards_authorizations`, profile `edge`) | cài, **tắt** |
| ClickHouse `rt.mv_kafka_card_events` | container ClickHouse | liên tục khi MV tồn tại | đọc topic → `rt.card_events` → rule | bảng có, **MV chưa gắn** |
| Entry `aml_transfers` | (profile `src-vpc`, Glue) | — | đọc topic AML | `enabled: false`, chưa có đường chạy (xem 5.2) |
| ClickHouse `lake.rmv_landing_batches` | container ClickHouse | refreshable MV 5 phút | đọc manifest `landing/_manifests/cards/authorizations/` | **đang chạy** (chỉ đọc S3, không phải luồng Kafka) |
| ClickHouse `lake.rmv_silver_batches`, `rmv_silver_hourly` | container ClickHouse | refreshable MV 15 phút | đọc Iceberg `silver_cards.card_authorization` | **đang chạy** |
| Landing → silver (`kafka_sink_silver_chain`) | `kafka-sink.sh` → Lambda `fingraph-dev-trigger` → Glue `slv-spark` | sau mỗi lô kafka-sink có manifest | landing → silver Iceberg | cài, **tắt** (`{}`), xem 5.5 |
| Glue Streaming `rt_ohlc` | Glue | — | — | **không tạo** (`enable_streaming = false`), script cũ (Binance) đã bỏ |

Trên broker còn 3 topic của nguồn Binance cũ (`fingraph.trades`, `fingraph.quotes`, `fingraph.dlq`), không còn ai đọc
hay ghi, không có user/ACL. Xoá được: `sudo /opt/fingraph/bin/rpk topic delete fingraph.trades fingraph.quotes fingraph.dlq`.

### 5.1 Consumer vào lake: vì sao micro-batch trên máy nguồn

`kafka-sink.sh` chạy **cùng framework sourcing như Glue** (`sourcing.main`): đọc cấu hình từ bảng `job_config`,
mốc là offset từng partition trong `job_log` (DynamoDB), ghi `ndjson.gz` + manifest như mọi nguồn khác.

- Đọc bằng `assign()` tới high-watermark **chụp lúc bắt đầu**, ghi S3 xong mới lưu mốc: at-least-once, lần
  chạy bị ngắt thì lần sau đọc lại từ mốc cũ.
- Không dùng Glue: Glue Python Shell ngoài VPC không tới được broker IP riêng; Glue trong VPC cần NAT
  (~33 USD/tháng). Glue Streaming tối thiểu 2 DPU chạy liên tục (~21 USD/ngày).
- Thêm topic vào lake: thêm entry `profile: edge` ở repo ETL, group bắt đầu bằng `fingraph-src-`, rồi thêm
  tên entry vào `kafka_sink_jobs` (tfvars).

### 5.2 AML: còn thiếu gì

Topic, user `fingraph-aml-producer` và quyền đọc của `fingraph-lake-sink` đã có. Còn thiếu:
1. Dữ liệu IBM AML trên máy (`HI-Small_Trans.csv` ~450 MB, tải từ Kaggle, hoặc đọc từ S3).
2. Unit producer thường trực, hoặc chạy tay (dưới đây).
3. Entry `aml_transfers` đổi `runtime.profile: edge`, `enabled: true`, rồi thêm vào `kafka_sink_jobs`.

```bash
# Chạy tay trên máy (sau khi có dữ liệu ở /data/ibm-aml), dùng đúng code release hiện tại
source /opt/fingraph/.env; source /opt/fingraph/bin/etl-code.sh; etl_code
export KAFKA_BOOTSTRAP=$HOST_PRIVATE_IP:19092 KAFKA_SASL_USERNAME=fingraph-aml-producer
export KAFKA_SASL_PASSWORD=$(sudo cat /data/kafka-secrets/fingraph-aml-producer) DATA_DIR=/data
cd $CODE && /opt/fingraph/edge-venv/bin/python -m simulators.aml.replay stream --dataset HI-Small --speed 600
```

### 5.3 Glue Streaming (nếu cần sau này)

`modules/glue_jobs` còn khai `aws_glue_connection.kafka` + job `rt_ohlc` (tắt). Muốn dùng: viết script mới,
đặt `KAFKA_SASL_MECHANISM = "SCRAM-SHA-512"` và `KAFKA_SASL_SCRAM_USERNAME/PASSWORD` (hoặc secret) trong
connection, tạo thêm user + ACL group riêng trong `kafka-init.sh`. Chi phí ~21 USD/ngày: chỉ bật theo phiên.

### 5.4 Nguồn lake cho Grafana: ClickHouse đọc Iceberg

File `modules/kafka/realtime/clickhouse/sql/50_lake.sql.tftpl` (database `lake`), dashboard
`realtime/grafana/dashboards/lake-cards.json` (uid `fingraph-lake-cards`, 14 panel, refresh 1 phút, mặc định 30 ngày).

| Đối tượng | Đọc | Refresh | Nội dung |
|---|---|---|---|
| `lake.landing_batches` | `s3()` manifest JSON, chỉ 2 ngày gần nhất (`use_hive_partitioning`, lọc `ingest_date`) | 5 phút, `APPEND` + `ReplacingMergeTree` | Mỗi dòng = một lô kafka-sink: `run_id`, lúc ghi, số tin, dung lượng, release ETL. Lần áp SQL đầu tiên (bảng rỗng) nạp toàn bộ lịch sử |
| `lake.silver_batches` | `icebergS3()` snapshot mới nhất | 15 phút, dựng lại nguyên bảng | Mỗi dòng = một lần job silver ghi (`ds_etl_job_id`): số dòng, số thẻ, số tiền, khoảng thời gian giao dịch, manifest nguồn |
| `lake.silver_hourly` | `icebergS3()` | 15 phút | Theo giờ giao dịch × nhóm merchant: số giao dịch, `trans_num` khác nhau (phát hiện bản trùng), số tiền |
| `lake.v_reconcile_hourly` | `rt.card_events` ⟗ `lake.silver_hourly` | lúc truy vấn | Theo giờ: Kafka bao nhiêu, silver bao nhiêu, còn thiếu |
| `lake.v_lake_health` | các bảng trên + `system.view_refreshes` | lúc truy vấn | Mỗi tầng mới tới đâu |

- **Vì sao đọc Iceberg bằng ClickHouse chứ không Athena:** Grafana đã nói chuyện với ClickHouse; `icebergS3` đọc
  metadata Iceberg rồi chỉ đọc cột cần (Parquet), không tốn phí quét như Athena (5 USD/TB), không thêm datasource.
- **Iceberg đọc snapshot mới nhất** (file `metadata/NNNNN-*.metadata.json` số lớn nhất). Silver commit xong thì
  lần refresh sau thấy, không cần Glue Catalog.
- **Bảo mật:** đọc thẳng S3 bằng role EC2 (statement `RealtimeLakeRead`, chỉ 2 prefix) nên **Lake Formation không áp
  dụng**. SQL chỉ chọn cột không PII; bảng silver có họ tên, địa chỉ, ngày sinh, nghề, không bao giờ SELECT ở đây.
  User Grafana chỉ đọc được `rt`, `lake`, `system`.
- Số đo 11-14 (trước khi luồng chạy lại): landing 1.045 lô / 752.623 tin; silver 234.305 dòng từ **2 lần chạy tay**
  (10-31, 11-01). Dashboard báo **518.318 tin chưa vào silver**: đúng thực tế, vì trước 11-14 không có gì kích silver
  cho lô của kafka-sink (mục 5.5).
- Dữ liệu cũ mang ngày giao dịch tương lai (tới 2027-02, sự cố 11-09): panel theo giờ giao dịch cần chọn khoảng thời gian rộng.

```bash
cd /opt/fingraph
docker compose exec clickhouse clickhouse-client -q "SELECT * FROM lake.v_lake_health FORMAT Vertical"
docker compose exec clickhouse clickhouse-client -q "SELECT view, status, last_success_time, exception FROM system.view_refreshes WHERE database='lake'"
docker compose exec clickhouse clickhouse-client -q "SYSTEM REFRESH VIEW lake.rmv_silver_batches"   # đọc lại silver ngay
```

### 5.5 Landing → silver cho lô kafka-sink

Nguồn chạy trên Glue tự kích silver qua Step Functions (`chain`). kafka-sink chạy trên máy nguồn, ngoài SFN, nên
**không** có gì kích silver: đó là lý do silver dừng ở 11-01.

`kafka_sink_silver_chain = { cards_authorizations = "cards_authorization" }` (tfvars) bật bước nối: sau mỗi lô có
manifest, `kafka-sink.sh` gọi Lambda `fingraph-dev-trigger` **không đồng bộ** với
`{"job_id": "slv.cards_authorization", "manifest": "<key>"}`. Trigger claim theo manifest (DynamoDB), nên gọi lại
không chạy trùng; silver ghi lỗi thì lô đó chạy lại được bằng `"force": true`.

| Nhịp kafka-sink (`kafka_sink_interval`) | Lần chạy silver/ngày | Chi phí Glue (~0,03 USD/lần) | Silver trễ so với Kafka |
|---|---|---|---|
| 5 phút (hiện tại) | 288 | ~8,6 USD/ngày (~260 USD/tháng) | 5–10 phút |
| 30 phút | 48 | ~1,4 USD/ngày (~43 USD/tháng) | 30–35 phút |
| 1 giờ | 24 | ~0,7 USD/ngày (~22 USD/tháng) | ~1 giờ |
| tắt (`{}`), chạy tay hằng ngày | 1 | ~0,03 USD/ngày | đến 1 ngày |

Luồng realtime (Grafana `rt.*`) không phụ thuộc lựa chọn này. Khuyến nghị: bật cùng `kafka_sink_interval = "30min"`.
Đổi một trong hai biến là đổi user_data, nên **EC2 được dựng lại** (dữ liệu giữ trên EBS, trạng thái streaming giữ theo cờ).

```powershell
# Chạy tay silver cho một lô (hoặc bù các lô cũ, mỗi manifest một lần)
aws lambda invoke --profile fingraph --function-name fingraph-dev-trigger --cli-binary-format raw-in-base64-out `
  --payload '{\"job_id\": \"slv.cards_authorization\", \"manifest\": \"landing/_manifests/cards/authorizations/ingest_date=2026-11-08/ff8943d50a1f4919.json\"}' out.json
```

Bù 518 nghìn tin cũ: **không** chạy theo `data_date` cho các ngày đã chạy (10-31, 11-01): writer `append` sẽ ghi trùng.
Chạy theo từng manifest của ngày 11-02 trở đi (~800 lô, ~24 USD), hoặc chấp nhận lỗ hổng lịch sử và chỉ nối từ lúc bật.

## 6. Bật / tắt

Mọi lệnh trên máy chạy qua SSM:

```powershell
aws ssm start-session --profile fingraph --target <kafka_instance_id>     # terraform output kafka_instance_id
```

```bash
sudo /opt/fingraph/bin/streaming.sh status   # trạng thái, lag từng consumer group, danh sách topic
sudo /opt/fingraph/bin/streaming.sh start    # bật: ClickHouse ingest -> producer -> consumer lake
sudo /opt/fingraph/bin/streaming.sh stop     # tắt cả ba; offset giữ trong Redpanda/DynamoDB
```

- Trạng thái lưu ở file `/data/streaming/ENABLED` trên EBS rời. Máy spot bị thay thì máy mới **giữ đúng trạng thái
  cũ**: đang bật thì bật lại, đang tắt thì để tắt.
- `streaming_autostart = true` (tfvars) tạo file này lúc boot. Để `false` (hiện tại) thì chỉ `streaming.sh start` mới bật.
  `false` **không** tắt luồng đang chạy: muốn tắt hẳn thì `streaming.sh stop`.
- `stop` không mất dữ liệu: producer ngừng phát; consumer lake đọc tiếp từ mốc DynamoDB, ClickHouse đọc tiếp từ
  offset group `fingraph-rt-clickhouse` khi bật lại.

### 6.1 Checklist trước khi bật lần đầu

1. **Code ETL** có SASL: `aws ssm get-parameter --name /fingraph/dev/etl/release` phải là `2c56cda` hoặc mới hơn
   (nhánh `feat/kafka-sasl`; deploy `main` trước khi merge PR thì mất SASL, producer bị broker từ chối).
2. `sudo /opt/fingraph/bin/rpk security user list` có đủ 6 user; `sudo /opt/fingraph/bin/rpk security acl list` có ACL.
3. `sudo /opt/fingraph/bin/rpk topic list` có 2 topic.
4. Dọn dữ liệu cũ nếu muốn (không bắt buộc): topic thẻ còn tin mang ngày tương lai tới 2027-02. Retention 7 ngày
   tự xoá theo giờ ghi; muốn xoá ngay: `sudo /opt/fingraph/bin/rpk topic trim-prefix card.authorizations -o end`
   Mốc của consumer lake khi đó nằm trước đầu topic: Kafka trả `OFFSET_OUT_OF_RANGE` và client nhảy về `earliest`
   (tin đầu còn lại). Lần chạy đầu sau khi xoá, xem `journalctl -u fingraph-kafka-sink` cho chắc.
5. Baseline Gold cho rule số tiền: chạy `gold.card_baseline` (`REALTIME-FRAUD.md`, mục Vận hành).

### 6.2 Kiểm sau khi bật

```bash
sudo /opt/fingraph/bin/streaming.sh status                       # lag fingraph-rt-clickhouse ~0
journalctl -u fingraph-cards-stream -n 20                       # producer: không có lỗi SASL/ACL
journalctl -u fingraph-kafka-sink -n 30                         # consumer lake: "manifest s3://..."
sudo /opt/fingraph/bin/rpk topic consume card.authorizations -n 2 -o -2
cd /opt/fingraph && docker compose exec clickhouse clickhouse-client -q "SELECT * FROM rt.v_pipeline_health FORMAT Vertical"
```

```powershell
aws s3 ls --profile fingraph s3://fingraph-lakehouse-dev-439024108643/landing/cards/authorizations/ --recursive | Select-Object -Last 3
```

### 6.3 Xem bằng giao diện

| Giao diện | Cách vào | Đăng nhập |
|---|---|---|
| Redpanda Console | `http://<IP riêng>:8080` từ `admin_cidrs`, hoặc SSM port forward `portNumber=8080` | không cần (Console tự đăng nhập Kafka bằng user `fingraph-console`, chỉ đọc) |
| Grafana | SSM port forward `portNumber=3000` → `http://localhost:3000`. Thư mục FinGraph: "Gian lận thẻ — realtime" (Kafka) và "Lake — giao dịch thẻ theo micro-batch" (lake) | `admin` / `sudo cat /data/realtime-secrets/grafana_admin_password` |

```powershell
aws ssm start-session --profile fingraph --target <kafka_instance_id> `
  --document-name AWS-StartPortForwardingSession --parameters "portNumber=8080,localPortNumber=8080"
```

## 7. Thay đổi cấu hình

| Muốn | Sửa | Áp dụng |
|---|---|---|
| Thêm topic, user, ACL; đổi retention | `modules/kafka/scripts/kafka-init.sh` (`TOPICS`, `USERS`, các dòng `acl`) | `terraform apply` (user_data đổi → **EC2 dựng lại**, dữ liệu giữ trên EBS). Gấp: chép script mới lên máy rồi `kafka-init.sh pre && kafka-init.sh post` |
| Đổi nhịp producer | `cards_stream_rate` (tfvars) | apply (dựng lại máy) |
| Đổi lịch consumer lake | `kafka_sink_interval` (tfvars) | apply (dựng lại máy) |
| Tự bật luồng khi máy lên | `streaming_autostart = true` | apply (dựng lại máy), hoặc chỉ `streaming.sh start` |
| Rule, dashboard ClickHouse/Grafana, SQL nguồn lake | `modules/kafka/realtime/**` | apply (chỉ đẩy S3) + `systemctl start fingraph-realtime-sync` |
| Kích silver sau mỗi lô kafka-sink | `kafka_sink_silver_chain` (+ nên tăng `kafka_sink_interval`) | apply (dựng lại máy) |
| Thêm bảng lake khác vào Grafana | thêm `icebergS3(...)` vào `50_lake.sql.tftpl`, thêm prefix vào `RealtimeLakeRead` (`modules/kafka/main.tf`) | apply + `fingraph-realtime-sync` |

Giới hạn: user_data gzip phải dưới 16 KB (EC2). Đo 11-14: 12,8 KB. Thêm script lớn thì chuyển sang kéo từ S3
như `realtime/`.

## 8. Tài nguyên và chi phí

### 8.1 Máy nguồn

| | |
|---|---|
| EC2 | `t3.medium` (2 vCPU, 4 GB, không swap), **spot** `ap-southeast-1a` |
| Đĩa dữ liệu | EBS gp3 50 GB, 3000 IOPS, `/data` (Redpanda, ClickHouse, Grafana, Postgres, mật khẩu, cờ streaming). **Không** bị xoá khi máy bị thay |
| Mạng | subnet private trong VPC; SG: 19092 từ VPC + `admin_cidrs`, 8080 từ `admin_cidrs`, 5432 cho Glue (SSL + scram) |

Giới hạn bộ nhớ (RAM 4 GB phải đủ cho tất cả khi luồng chạy):

| Tiến trình | Giới hạn | Ghi chú |
|---|---|---|
| Redpanda | `--memory=1500M` | Redpanda tự cấp phát trước phần này |
| ClickHouse | `mem_limit 1200m`, `max_server_memory_usage` 900 MB | OOM thì chết ClickHouse, không chết Redpanda |
| Grafana | `mem_limit 300m` | |
| Postgres core banking | `shared_buffers=256MB` | |
| Console | không giới hạn | ~100 MB |
| Producer thẻ (Python) | | Giữ ~98 nghìn chủ thẻ Faker trong RAM |
| kafka-sink (Python) | | Chạy 5 phút/lần, lô 10.000 tin |

Đo trên dev 11-14, **luồng đang tắt** (5 container chạy, chưa có producer/consumer):

| Container | RAM |
|---|---|
| Redpanda | 692 MB |
| ClickHouse | 263 MB |
| Grafana | 113 MB |
| Console | 110 MB |
| Postgres | 36 MB |
| **Máy** | dùng 1,5 GB, **còn khả dụng 2,0 GB** |

Khi luồng chạy (đo 11-09, producer + ClickHouse ingest + rule): còn khả dụng ~1,4 GB. Đĩa `/data`: dùng 1,9 GB / 50 GB
(Redpanda 1,1 GB, Postgres 380 MB, ClickHouse 22 MB).

Chạy thêm producer AML ở tốc độ cao cùng lúc với producer thẻ: theo dõi `free -m`; dưới ~500 MB khả dụng thì
nâng `kafka_instance_type` lên `t3.large` (8 GB, spot ~0,045 USD/giờ).

### 8.2 Chi phí (giá `ap-southeast-1`, 11-14)

| Hạng mục | Đơn giá | Tháng |
|---|---|---|
| EC2 t3.medium spot | ~0,022 USD/giờ (on-demand 0,0528) | **~16 USD** (on-demand ~39) |
| EBS gp3 50 GB dữ liệu + 8 GB root | 0,096 USD/GB-tháng | ~5,6 USD |
| ClickHouse đọc lake (GET S3 ~200–1.000 mỗi refresh) | 0,0004 USD/1.000 GET | < 1 USD |
| Landing → silver (`kafka_sink_silver_chain`, nếu bật) | ~0,03 USD/lần Glue | 0 (tắt) / ~43 (30 phút) / ~260 (5 phút) |
| S3 landing (cards, 2 tin/giây, gzip) | ~0,025 USD/GB-tháng | < 0,1 USD |
| DynamoDB `job_log` (288 lần chạy/ngày) | on-demand | < 0,1 USD |
| Redpanda, ClickHouse, Grafana, consumer | chạy trên máy trên | 0 |
| **Tổng khi luồng chạy 24/7** (silver chain tắt) | | **~23 USD** |
| *So sánh:* Glue Streaming 2 × G.1X | 0,44 USD/DPU-giờ | ~640 USD |
| *So sánh:* MSK Serverless | ~0,75 USD/cluster-giờ + phí partition | > 550 USD |

Chi phí gần như **không đổi** giữa bật và tắt luồng: máy và đĩa chạy suốt. Muốn giảm thật thì tắt cả máy
(`kafka_enabled = false`, SETUP-LOG "Tắt máy Kafka để giảm chi phí"), EBS vẫn giữ dữ liệu (~5 USD/tháng).

## 9. Sự cố thường gặp

| Triệu chứng | Nguyên nhân | Xử lý |
|---|---|---|
| Producer: `SASL authentication error` / broker đóng kết nối | Code ETL cũ (không SASL) hoặc mật khẩu lệch | Kiểm release ≥ `2c56cda`; `sudo /opt/fingraph/bin/kafka-init.sh post` đặt lại mật khẩu theo file |
| `CLUSTER_AUTHORIZATION_FAILED ... idempotence` | User producer thiếu `IDEMPOTENT_WRITE` | Thêm `acl <user> idempotent_write --cluster` |
| `GROUP_AUTHORIZATION_FAILED` | Tên consumer group không đúng tiền tố ACL | Group lake: `fingraph-src-*`; ClickHouse: `fingraph-rt-*` |
| `TOPIC_AUTHORIZATION_FAILED` | User không có quyền topic đó | Sửa ACL trong `kafka-init.sh` |
| `rpk`: `is SASL missing?` | Gọi `docker exec ... rpk` không đăng nhập | Dùng `sudo /opt/fingraph/bin/rpk` |
| Console trống, lỗi kết nối | Thiếu `kafka-console.env` (init chưa chạy) | `sudo /opt/fingraph/bin/kafka-init.sh pre && cd /opt/fingraph && sudo docker compose up -d console` |
| Máy biến mất, Grafana/Console không vào được | Spot bị thu hồi (`BidEvictedEvent`, sự cố 11-14); spot one-time không tự lên lại | `terraform apply` dựng máy mới, dữ liệu giữ trên EBS |
