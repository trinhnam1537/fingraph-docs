# Cảnh báo vận hành qua email

Mọi cảnh báo đổ về một SNS topic `fingraph-dev-alerts`, rồi gửi email (Gmail hoặc Outlook). Tài liệu này nói
mỗi loại cảnh báo nghĩa là gì và xử lý ra sao.

Code:
- Repo hạ tầng: `terraform/modules/ops/` (`main.tf`, `watchdog.tf`, `watchdog/watchdog.py`).
- Repo hạ tầng: `modules/orchestrator/main.tf` (on_failure của Lambda trigger).
- Repo ETL: khối `alert:` trong entry.

## 1. Nhận email ở đâu

| Việc | Cách làm |
|---|---|
| Thêm / đổi người nhận | Sửa `alert_emails` trong `terraform/envs/dev/terraform.tfvars`, ví dụ `["ban@gmail.com", "ban@outlook.com"]`, rồi `terraform apply` |
| Xác nhận | AWS gửi thư "AWS Notification - Subscription Confirmation". **Phải bấm link**, nếu không cảnh báo sẽ không tới |
| Kiểm đã xác nhận chưa | `aws sns list-subscriptions-by-topic --topic-arn <arn> --profile fingraph`. Nếu thấy `PendingConfirmation` nghĩa là chưa bấm link |
| Thư vào spam | Gmail: tạo filter `from:no-reply@sns.amazonaws.com` → Never send to spam. Outlook: thêm địa chỉ này vào Safe senders |
| Slack | Đặt `slack_webhook_url` (module ops đã có sẵn) |

Gmail và Outlook đều dùng được ngay qua SNS email, không cần SES.

## 2. Ai bắn cảnh báo

| Nguồn | Bắt gì | Tần suất |
|---|---|---|
| EventBridge `glue-job-failed` | Glue job `FAILED` / `TIMEOUT` / `ERROR` (sourcing, silver, transforms, ops) | Ngay khi xảy ra |
| EventBridge `sfn-failed` | Step Functions `fingraph-dev-*` `FAILED` / `TIMED_OUT` / `ABORTED`: job-runner (kể cả LOCKED) và MLOps recsys | Ngay khi xảy ra |
| Lambda trigger `on_failure` | Sự kiện kích job bị rơi sau khi hết lượt retry. Trước đây manifest nằm trên S3 nhưng silver không bao giờ chạy, và không ai biết | Ngay khi xảy ra. Thư chứa nguyên event để kích lại |
| **Watchdog dữ liệu** (Lambda `fingraph-dev-data-watchdog`) | Đọc nhật ký job (`src-job-log`, `slv-job-log`), gồm cả **kafka-sink chạy trên EC2** và các lần chạy tay. Xem mục 3 | 15 phút một lần |
| Alarm `kafka-status-check` | EC2 máy nguồn không qua status check (spot bị thu hồi) | 3 phút |
| Alarm `data-watchdog-errors` / `-not-running` | Chính watchdog bị lỗi hoặc không chạy. Khi đó cảnh báo dữ liệu đang **mù** | 1 giờ |
| AWS Budgets | Chi phí thực vượt 50% / 80% ngân sách, hoặc dự báo vượt 100% | Theo ngày |

## 3. Watchdog: các loại cảnh báo

Mỗi lượt chạy gom mọi phát hiện vào **một** email. Tiêu đề có dạng `[FinGraph dev] 2 canh bao: slv.x, src.y`
(SNS chỉ nhận tiêu đề ASCII, nên tiêu đề không dấu). Nội dung thư có dấu và có dòng "Xử lý".

| Loại | Điều kiện | Gửi | Xử lý |
|---|---|---|---|
| `fail` | Có lần chạy `FAILED` trong 26 giờ qua | Một lần cho mỗi lần chạy | Đọc dòng lỗi trong thư. Checkpoint chưa tiến nên chạy lại không mất dữ liệu. Silver gặp `OutOfOrderError` thì làm theo [BACKUP-BACKFILL.md](BACKUP-BACKFILL.md) mục 4 |
| `stuck` | Lần chạy ở `RUNNING` quá `alert.stuck_minutes` (mặc định là số lớn hơn giữa 180 phút và 2 lần timeout) | Một lần | Máy hoặc Glue chết giữa chừng. Khoá LOCK tự hết hạn; chạy lại bằng trigger |
| `stale` | Lần chạy tốt gần nhất cũ hơn `alert.max_age_hours`. **Chỉ kiểm khi job đang có lịch** (`schedule.enabled`) hoặc khi entry đặt `alert.always: true` | Khi chuyển sang xấu, nhắc lại sau 24 giờ, và một thư "ĐÃ HỒI PHỤC" khi hết | Kiểm lịch EventBridge và Glue run gần nhất |
| `nodata` | Sink vẫn chạy đều (có lần chạy trong 1 giờ) nhưng `alert.max_no_data_streak` lần liền `NO_DATA` | Như trên | Producer chết: trên máy nguồn chạy `sudo /opt/fingraph/bin/streaming.sh status` |
| `backlog` | Manifest trong `landing/_manifests/<dataset>/` (7 ngày gần nhất) cũ hơn `alert.backlog_hours` (mặc định 6) mà silver chưa xử lý (`TRIG#` không phải `SUCCESS` / `NO_DATA`) | Như trên | Chuỗi kích silver tắt hoặc hỏng. Chạy bù: `python scripts/backfill.py run --entry <silver> --from <ngày> --by-day` |

Tóm tắt ngày: 08:00 giờ VN watchdog gửi một thư "tom tat ngay", gồm số lần chạy theo trạng thái của từng job trong
24 giờ qua. Thư này cũng là bằng chứng watchdog còn sống. Tắt bằng `watchdog_digest_hour_utc = -1`.

### Khai ngưỡng trong entry (repo ETL)

```yaml
alert:
  max_age_hours: 26          # stale: chỉ khi schedule.enabled (hoặc always: true)
  always: false
  max_no_data_streak: 3      # nodata: chỉ cho sink streaming
  backlog_hours: 2           # backlog: chỉ entry silver; 0 = tắt
  stuck_minutes: 120         # stuck
  ok_statuses: [SUCCESS, NO_DATA, PARTIAL]
```

Sau khi sửa: merge thì CI chạy `config-sync` và ghi vào `job_config`. Watchdog đọc lại ở lượt sau, không cần deploy Lambda.

Các entry đang khai (19-12):

| Entry | Khai gì |
|---|---|
| `cards_authorizations` (sink Kafka) | `max_no_data_streak: 3` |
| `cards_authorization` (silver) | `backlog_hours: 2` |
| `corebank_trans` / `client` / `account` | `max_age_hours: 26` (chỉ có tác dụng khi bật lịch) |

### Chống spam

Trạng thái lưu ở bảng `fingraph-dev-ops-alert-state`:
- Sự kiện (`fail`, `stuck`): khoá `fail#<job>#<run_key>`, ghi có điều kiện, nên mỗi lần chạy chỉ gửi đúng một thư.
- Trạng thái (`stale`, `nodata`, `backlog`): khoá `<loại>#<job>`, lưu `ALERT` / `OK`.

Xoá bảng này thì chỉ bị gửi lại một lượt.

Muốn tạm im một cảnh báo trạng thái (ví dụ chủ ý tắt chuỗi thẻ → silver để tiết kiệm), đặt `backlog_hours: 0`
trong entry. Đừng tắt cả watchdog.

## 4. Kiểm cảnh báo có chạy không

```powershell
# Chạy watchdog ngay (không đợi 15 phút)
aws lambda invoke --function-name fingraph-dev-data-watchdog --profile fingraph out.json; cat out.json
# Log
aws logs tail /aws/lambda/fingraph-dev-data-watchdog --since 1h --profile fingraph
# Gửi thử một thư qua topic
aws sns publish --topic-arn arn:aws:sns:ap-southeast-1:<acct>:fingraph-dev-alerts --subject "test" --message "thu canh bao" --profile fingraph
```

Chạy thử trên dữ liệu thật ngày 19-12 (chỉ đọc, chưa gửi):
- Có 73 entry.
- Bắt đúng cảnh báo `backlog` cho `slv.cards_authorization`: 29 manifest ngày 13-12 chưa vào silver. Đây chính là sự cố "52 nghìn bản tin thẻ chưa vào silver" trong kịch bản demo.
- Quét lùi 60 ngày thì bắt được các lần `FAILED` cũ, gồm `vcb_vnd_rate` (QualityError) và `cards_authorizations` (Kafka timeout trên EC2).

## 5. Giới hạn còn lại

- **Sink chết hẳn mà máy vẫn sống** (systemd timer hỏng, không còn lần chạy nào): watchdog không thấy, vì không có RUN# mới.
  - Hiện được che một phần bởi alarm EC2 và cảnh báo `backlog` (khi đã có manifest).
  - Cách triệt để là cho `streaming.sh` ghi cờ bật/tắt lên SSM để watchdog biết khi nào sink phải chạy. Cách này đòi thay `user_data`, tức là dựng lại máy nguồn, nên để sau demo.
- **Consumer lag ở mức Kafka** (chưa thành manifest): chưa đo. Xem bằng tay qua `streaming.sh status` hoặc Redpanda Console.
- **Thay đổi schema ở nguồn**: manifest có ghi `columns` nhưng silver chưa so sánh. Đây là việc tiếp theo.
