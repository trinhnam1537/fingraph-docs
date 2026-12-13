# Phát hiện gian lận thẻ realtime: Redpanda → ClickHouse → Grafana

Luồng realtime cho topic `card.authorizations`. Phát hiện bằng **rule** (chưa có model). Rule đọc
baseline hành vi từng thẻ, do tầng Gold tính sẵn.

```
                                   consumer group fingraph-src-cards (5 phút/lần, đã có)
simulators.cards.stream ──► Redpanda ──┬──────────────► landing/ ─► silver_cards ─► Gold ─┐
  (2 giao dịch/giây)   card.authorizations                                                 │ gold.card_baseline
                                       │                                                   ▼ (Parquet, ghi đè)
                                       │                         s3://<bucket>/serving/realtime/
                                       │                                                   │ mỗi giờ
                                       └──► ClickHouse ◄──────────────────────────────────┘
                                     consumer group fingraph-rt-clickhouse
                                            │ rule (MV + refreshable MV)
                                            ▼
                                         Grafana  (refresh 5 s)
```

- **Không bỏ lake.** Kafka là điểm rẽ nhánh: hai consumer group đọc cùng topic, mỗi group giữ offset riêng.
  ClickHouse là kho nóng (giữ giao dịch 14 ngày, cảnh báo 30 ngày). Lake vẫn là nguồn đầy đủ.
- **ClickHouse không phải job phải chạy.** Bảng `ENGINE = Kafka` cộng materialized view tự consume
  khi container đang chạy.
- Chạy **cùng máy nguồn EC2** (t3.medium, đã có Redpanda và Postgres), không thêm dịch vụ trả phí.
  ClickHouse giới hạn 1,2 GB, Grafana 300 MB. Đo ngày 11-08: máy còn trống khoảng 2,3 GB trước khi thêm.

## Rule

| Rule | Bắn khi | Kiểu | Trễ |
|---|---|---|---|
| `AMOUNT_SPIKE` | Thẻ có ≥ 20 giao dịch baseline: `amt > max(2,5 × p90 của thẻ, 100)`. Thẻ mới: `amt > p99 của nhóm merchant`. Chưa có baseline: `amt > 500`. `high` khi vượt gấp đôi ngưỡng | MV trên `card_events` | ≈ 2 s |
| `NIGHT_HIGH_RISK` | 0h–4h59 (UTC, đúng như simulator sinh), nhóm `shopping_net`, `misc_net` hoặc `grocery_pos`, `amt > p90 của nhóm`. `high` khi thẻ này có < 5% giao dịch đêm trong baseline | MV | ≈ 2 s |
| `VELOCITY_2H` | Giao dịch thứ ≥ 4 của một thẻ trong cửa sổ trượt 2 giờ. `high` khi ≥ 6 | Refreshable MV mỗi phút, `APPEND` | ≤ 1 phút |
| Tổng hợp (`rt.v_card_risk`) | Một thẻ dính nhiều rule khác nhau trong 2 giờ: 3 rule là `critical`, 2 là `high` | View | Lúc truy vấn |

**Vì sao chọn các ngưỡng này.** Simulator sinh gian lận theo đợt: thẻ bị lộ có 3–8 giao dịch lúc 0–3h, cách
nhau 2–50 phút, ở `shopping_net`/`misc_net`/`grocery_pos`, 250–1.300 CZK. Giao dịch thường có số tiền
theo phân phối gamma, trung vị 30–120 CZK tuỳ nhóm. Một đợt gian lận điển hình dính cả 3 rule.

**Vì sao so với p90 chứ không với p99 hay trung bình + k·độ lệch chuẩn.** Nhãn gian lận đến trễ 20 ngày, nên
baseline lẫn cả gian lận cũ. Một đợt 3–8 giao dịch gian lận trong khoảng 200 giao dịch của thẻ đẩy p99 và
độ lệch chuẩn lên đúng mức của gian lận. p90 chỉ bị lệch khi hơn 10% giao dịch là gian lận.

**Producer (`simulators.cards.stream generate --live --rate 2`, repo ETL từ `fb774a7`).** `event_ts` theo đúng giờ thật.
Nhịp 2 giao dịch/giây đạt được bằng cách thêm khoảng 98 nghìn chủ thẻ Faker (số thẻ `5299990…`, không có trong
`core.card`) bên cạnh 919 thẻ core banking. Mỗi thẻ vẫn 0,5–3 giao dịch/ngày nên ngưỡng rule không phụ thuộc nhịp. Khoảng
150 thẻ bị lộ mỗi ngày, và chỉ phát lúc 0–3h UTC (7–10h giờ Việt Nam). Panel "Tin cuối từ Kafka" có thêm `dong_ho_lech`:
khác 0 nghĩa là producer lại phát giờ tương lai (lỗi trước ngày 11-09).

**Giới hạn đã biết.**
- `VELOCITY_2H` chỉ xét 3 giờ gần nhất. Tồn đọng cũ hơn (ví dụ lần đầu ClickHouse đọc lại 7 ngày từ Kafka) không được chấm rule này.
- Producer phát lại cả ngày mỗi lần khởi động lại (`RuntimeMaxSec=1d`). Giao dịch trùng `trans_num` được
  `ReplacingMergeTree` gộp; mọi truy vấn cần số đúng đều dùng `FINAL`.
- Precision/recall đo trên Gold (backtest), không đo trực tiếp trên ClickHouse, vì nhãn đến sau 20 ngày. Xem mục "Đánh giá rule" bên dưới.

## Baseline Gold

`gold.card_baseline` (repo ETL `transforms/gold/card_baseline.py`, job `fingraph-dev-gold-spark`) tính trên
90 ngày `silver_cards.card_authorization`:

| Bảng | Khoá | Cột chính |
|---|---|---|
| `track_a_gold.card_spend_baseline` | `card_token` | `n_txn`, `avg_amt`, `std_amt`, `p50/p90/p95/p99_amt`, `night_ratio`, `online_ratio`, `avg/p95_distance_km`, `as_of` |
| `track_a_gold.card_category_baseline` | `category` | `n_txn`, `avg_amt`, `std_amt`, `p50/p90/p95/p99_amt` |

Job ghi thêm bản Parquet một file vào `serving/realtime/{card_baseline,category_baseline}/`. ClickHouse
nạp bản này mỗi giờ bằng refreshable MV (`rt.rmv_card_baseline`): lần nạp lỗi thì giữ bản cũ. Dictionary
(`rt.dict_card_baseline`) đọc bảng local, không đọc thẳng S3, vì dictionary lỗi thì `dictGet` ném lỗi
làm MV rule hỏng và Kafka ngừng consume.

## Đối tượng trong ClickHouse (database `rt`)

| Đối tượng | File | Ghi chú |
|---|---|---|
| `kafka_card_authorizations` (Kafka engine) + `mv_kafka_card_events` | `90_ingest.sql` | Không khai cột PII (họ tên, địa chỉ, nghề, ngày sinh), nên PII không bao giờ vào ClickHouse. `kafka_handle_error_mode='stream'`: tin hỏng vào `kafka_errors` |
| `card_events` | `10_tables.sql` | `ReplacingMergeTree`, TTL 14 ngày |
| `card_alerts` | `10_tables.sql` | Mỗi dòng là một giao dịch dính một rule. `detail` giải thích lý do. `created_at - alert_ts` là độ trễ phát hiện |
| `card_baseline`, `category_baseline`, `dict_*`, `rmv_*_baseline` | `10_tables.sql`, `20_baseline.sql.tftpl` | |
| `mv_rule_*`, `rmv_rule_velocity` | `30_rules.sql` | DROP và CREATE lại mỗi lần đồng bộ |
| `v_card_risk`, `v_pipeline_health` | `40_views.sql` | |

Thứ tự áp: `00_pause_ingest` (gỡ MV Kafka nên ngừng consume, offset vẫn giữ trong Redpanda), rồi bảng,
baseline, rule, view, và cuối cùng `90_ingest` (gắn lại MV, đọc tiếp từ chỗ cũ). Đổi rule vì vậy không làm lọt
giao dịch nào.

## Dashboard "Gian lận thẻ — realtime"

Thư mục FinGraph, uid `fingraph-card-fraud-rt`, refresh 5 giây, mặc định 3 giờ gần nhất. Nguồn trong git:
`terraform/modules/kafka/realtime/grafana/dashboards/card-fraud-realtime.json`. Sửa trên UI sẽ không được lưu.

| Hàng | Panel |
|---|---|
| 1 | Giao dịch/phút · Số tiền 1 giờ · Cảnh báo 1 giờ · Thẻ nguy cơ cao (2 giờ) · Tin cuối từ Kafka (giây) · Baseline Gold (số thẻ, ngày) |
| 2 | Giao dịch và số tiền theo phút · Cảnh báo theo rule (cột chồng 5 phút) |
| 3 | **Live feed cảnh báo** (mức, rule, thẻ đã che, số tiền, lý do, trễ phát hiện) · Thẻ nguy cơ cao |
| 4 | **Live feed giao dịch** (50 gần nhất, kèm rule đã dính) · Bản đồ merchant có cảnh báo |
| 5 | Số tiền theo nhóm merchant · Hiệu quả từng rule (số cảnh báo, số thẻ, tỷ lệ, trễ trung vị) |

## Vận hành

```powershell
# Vào Grafana: SSM port forwarding (cổng 3000 chỉ nghe localhost trên máy, không mở ra mạng)
aws ssm start-session --profile fingraph --target <instance_id> `
  --document-name AWS-StartPortForwardingSession --parameters "portNumber=3000,localPortNumber=3000"
# -> http://localhost:3000, user admin. Mật khẩu (trên máy, qua SSM):
sudo cat /data/realtime-secrets/grafana_admin_password
```

```bash
# Trên máy (SSM). Sửa rule/dashboard: sửa file trong repo -> terraform apply (đẩy S3) -> lệnh này
sudo systemctl start fingraph-realtime-sync && sudo journalctl -u fingraph-realtime-sync -n 30

cd /opt/fingraph
docker compose exec clickhouse clickhouse-client -q "SELECT * FROM rt.v_pipeline_health FORMAT Vertical"
docker compose exec clickhouse clickhouse-client -q "SELECT view, status, last_success_time, exception FROM system.view_refreshes FORMAT Vertical"
docker compose exec clickhouse clickhouse-client -q "SYSTEM REFRESH VIEW rt.rmv_card_baseline"   # nạp baseline ngay
sudo /opt/fingraph/bin/rpk group describe fingraph-rt-clickhouse   # lag (Kafka bat buoc SASL tu 11-14: dung wrapper nay)
```

```powershell
# Tính lại baseline Gold (nên chạy hằng ngày; hiện chạy tay)
aws glue start-job-run --profile fingraph --job-name fingraph-dev-gold-spark `
  --arguments '{\"--TRANSFORM\":\"gold.card_baseline\"}'
```

Bật/tắt **luồng dữ liệu** (producer, consumer lake, ClickHouse đọc Kafka) mà không dựng lại máy:
`sudo /opt/fingraph/bin/streaming.sh start|stop|status`. Khi luồng tắt, `realtime-sync.sh` bỏ qua `90_ingest.sql`.
ClickHouse đăng nhập Redpanda bằng user `fingraph-clickhouse` (SASL/SCRAM, `config.d/kafka-auth.xml`), chỉ được dùng
consumer group tiền tố `fingraph-rt-`. Chi tiết: [`STREAMING.md`](STREAMING.md).

Gỡ hẳn ClickHouse/Grafana: đặt `realtime_enabled = false` trong `envs/dev/terraform.tfvars` rồi apply. EC2 được dựng lại.
Dữ liệu ClickHouse/Grafana vẫn nằm trên EBS rời (`/data/clickhouse`, `/data/grafana`).

## Đánh giá rule: precision / recall (11-18)

Nhãn đến trễ 20 ngày, còn ClickHouse chỉ giữ giao dịch 14 ngày. Vì vậy rule được đánh giá trên lake bằng cách **chạy lại
đúng ba rule** trên lịch sử `silver_cards.card_authorization`, rồi so với nhãn `silver_cards.chargeback`. Logic nằm ở repo ETL
`transforms/gold/card_fraud_eval.py`, job `fingraph-dev-gold-spark --TRANSFORM gold.card_fraud_eval`. Baseline được tính
đúng thời điểm: chụp lại mỗi 7 ngày, mỗi bản chỉ dùng 90 ngày trước ngày chụp, nên không rò dữ liệu tương lai.

| Bảng `track_a_gold` | Nội dung |
|---|---|
| `card_rule_eval_txn` | Từng giao dịch có nhãn: cờ từng rule, ngưỡng, baseline dùng, nhãn |
| `card_rule_eval_summary` | TP/FP/FN/TN, precision, recall, F1 theo rule × mức (`any`/`high`) × cấp (`txn`/`card_day`) |
| `card_rule_eval_daily` | Như trên theo ngày, dùng cho dashboard |

**Kết quả lần chạy 11-18.** Cửa sổ đánh giá từ 2026-11-30 đến 2027-02-02 (30 ngày đầu dùng để khởi động baseline). Tập gồm
102.630 giao dịch có nhãn, trong đó 444 là gian lận (0,43%), trên 919 thẻ core banking.

| Rule | P (giao dịch) | R (giao dịch) | P (thẻ × ngày) | R (thẻ × ngày) |
|---|---:|---:|---:|---:|
| AMOUNT_SPIKE | 0,52 | 0,94 | 0,18 | 1,00 |
| NIGHT_HIGH_RISK | 0,80 | 0,81 | 0,48 | 1,00 |
| VELOCITY_2H | 0,31 | 0,44 | 0,17 | 0,87 |
| Bất kỳ rule nào | 0,33 | 1,00 | 0,09 | 1,00 |
| **≥ 2 rule trong 2 giờ** (`v_card_risk` high) | **0,97** | **1,00** | **0,94** | **1,00** |
| 3 rule (`critical`) | 0,98 | 0,43 | 1,00 | 0,87 |

Cấp thẻ × ngày có 45.976 cặp, trong đó 82 cặp có gian lận. Kết luận: từng rule riêng lẻ báo nhầm nhiều. Gộp từ 2 rule
trở lên vừa bắt đủ gian lận vừa ít báo nhầm: 12 báo nhầm trên 102.630 giao dịch. Vì vậy hàng đợi xử lý nên lấy mức
`high` của `v_card_risk`.

**Giới hạn khi đưa vào luận văn.**
- Gian lận do simulator sinh theo đúng ba kiểu mà rule nhắm tới (đợt 3–8 giao dịch, ban đêm, nhóm `_net`). Recall cao
  một phần vì vậy. Đây là đo logic rule trên dữ liệu mô phỏng, không phải hiệu năng trên gian lận thật.
- Chỉ tính luồng có nhãn (`UNIVERSE=labeled`). Landing trên dev chứa nhiều lần chạy producer độc lập chồng lên cùng thẻ,
  và chỉ một lần chạy có file nhãn.
- Backtest xét velocity trên mọi giao dịch. Realtime chỉ xét 3 giờ gần nhất, nên backtest không đo các sự cố vận hành.

**Chạy lại** (khi có thêm nhãn): sourcing `src.cards_chargebacks`, rồi silver `slv.cards_chargeback`
(chỉ manifest qua `fingraph-dev-trigger`), rồi:

```powershell
aws glue start-job-run --job-name fingraph-dev-gold-spark --arguments '{\"--TRANSFORM\":\"gold.card_fraud_eval\"}'
```
