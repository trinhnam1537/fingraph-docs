# Workspace nền tảng trong app (12-24)

Nhóm `data-platform` vận hành lakehouse ngay trong app FinGraph, theo kiểu workspace của Databricks: xem và chạy job, đọc cấu hình entry, bật tắt streaming, mở Grafana / Redpanda Console, mở AWS Console. Trước đây các việc này phải dùng CLI với MFA, SSM port forward hoặc Console AWS riêng.

Code: repo ETL `apps/web/workspace.py`, `apps/web/proxy.py`, `apps/web/login.py` (`operator`), `apps/web/ui/src/pages/workspace.tsx`, `orchestrator/` (cột `paused`). Hạ tầng: repo hạ tầng `modules/kafka/docker-compose.yml` (Grafana), `modules/portal/main.tf` (security group), `modules/governance/main.tf` (trust).

## 1. Các trang (menu "Workspace", chỉ nhóm data-platform)

| Trang | Đường dẫn | Làm được gì |
|---|---|---|
| Job & luồng chạy | `/jobs` | Mọi job: entry nguồn (`src.*`), entry silver (`slv.*`), transform gold / pre-train / ontology (`xfm.<tầng>.<tên>`). Lọc theo tầng, lỗi, đang chạy, có lịch, tạm dừng. |
| Chi tiết job | `/jobs/<id>` | Lần chạy (kết quả, thời gian, số dòng, ai kích), log Glue từng lần (đầu ra / lỗi, tự làm mới khi đang chạy), cấu hình YAML đã đồng bộ. Nút: Chạy ngay, Chạy thử, Kiểm cấu hình, Tạm dừng lịch / Tiếp tục lịch, Dừng lần chạy. |
| Entry cấu hình | `/entries` | Toàn bộ entry YAML theo miền dữ liệu, dataset, bảng đích, lịch; dòng chảy nguồn → silver (nối bằng `target.dataset` = `source.dataset`); báo entry silver chưa có nguồn. |
| Streaming | `/streaming` | Tình trạng máy Kafka; lệnh `streaming.sh status / start / stop` và kết quả; nút mở Grafana (`/grafana/`) và Redpanda Console (`/kafka-console/`). |
| Truy cập AWS | `/aws` | Phiên AWS app đang dùng cho bạn, thời gian còn được thao tác, quyền của từng loại phiên, nút "Mở AWS Console". |

Sửa nội dung entry vẫn đi qua pull request vào repo ETL (`sourcing_etl/sources/`, `silver_etl/entries/`). CI kiểm cấu hình và đồng bộ bảng `*-job-config` khi merge, nhờ vậy mọi thay đổi đều có review và lịch sử. App chỉ ghi được các cột tạm dừng (`paused`, `paused_by`, `paused_at`, `paused_reason`). `config_sync` không ghi các cột này, nên trạng thái tạm dừng giữ nguyên qua các lần deploy.

## 2. Xác thực AWS qua app

App không giữ khoá AWS của người dùng. Máy portal có role riêng, và từ role đó nó assume role `fingraph-dev-data-engineer`. Mỗi lần assume đều kèm một **session policy theo việc**, nên quyền thực tế là phần giao giữa quyền của role và policy đó:

| Phiên | Ai | Quyền chính | Gắn tên người |
|---|---|---|---|
| Xem | cả nhóm data-platform | Glue `Get*`, đọc bảng `*-job-*`, log `/aws-glue/*`, `ec2:DescribeInstances`, kết quả lệnh SSM | không (phiên chung) |
| Thao tác | người vừa xác thực lại | xem + `lambda:InvokeFunction` (trigger), `glue:StartJobRun/BatchStopJobRun` (`fingraph-dev-*`), `states:StopExecution`, `dynamodb:UpdateItem` chỉ trên các cột tạm dừng (điều kiện `dynamodb:Attributes`), `ssm:SendCommand` (`AWS-RunShellScript`, máy Kafka) | `SourceIdentity` = email |
| AWS Console | người vừa xác thực lại | xem Glue, Step Functions, CloudWatch, EC2, Lambda, DynamoDB (mô tả), Scheduler; **không** có `s3:GetObject` | `SourceIdentity` = email |

**Xác thực lại.** Mọi việc có ghi (chạy, dừng, tạm dừng, bật tắt streaming, mở Console) chỉ được làm trong 4 giờ (từ 12-29; trước đó 15 rồi 60 phút) sau lần gần nhất người dùng chứng minh có mã TOTP: đăng nhập Cognito, hoặc nhập mã 6 số ở cửa sổ xác thực lại. Pool đặt `mfa_configuration = "ON"`; số phút đổi bằng biến `FINGRAPH_STEPUP_MINUTES` (mặc định 240). Sau mỗi lần app khởi động lại (deploy), token để kiểm mã chỉ nằm trong RAM nên bị mất; lần xác thực lại đầu tiên khi đó chuyển sang đăng nhập đầy đủ (mật khẩu + mã).
- Quá 15 phút, API trả 403 `stepup`. Trang hiện nút "Xác thực lại", dẫn tới `/auth/login?fresh=1&next=<trang>`.
- `fresh=1` gửi `prompt=login`, nên Cognito bắt nhập lại cả khi còn phiên. Xác thực xong, người dùng quay về đúng trang cũ.

**Ghi vết.** Mỗi việc ghi ra hai bản ghi:
- Một dòng `[audit]` trong log portal. Các hành động `ws_job_run`, `ws_job_stop`, `ws_job_pause`, `ws_job_resume`, `ws_streaming_start/stop`, `ws_aws_console` được xếp vào loại nhạy cảm trên tab Nhật ký truy cập.
- Một bản ghi CloudTrail mang `SourceIdentity`. Phiên con không xoá được giá trị này.

Lần chạy kích từ app có `trigger = {"type": "app", "user": <email>}` trong `ORCH#`.

**Tạm dừng lịch** làm hai việc:
- `schedule-sync` gỡ EventBridge Schedule.
- Trigger bỏ qua các lần kích tự động: tick lịch còn sót và lượt kích `upstream` khi luồng trước chạy xong.

Chạy tay và chạy từ app vẫn được.

**Máy cá nhân.** Khi không đặt `DE_ROLE_ARN`, app dùng profile `fg-de-mcp` sinh từ `assume-all.ps1` (đã MFA). Nếu đăng nhập không bật (`FINGRAPH_AUTH_REQUIRED` khác 1), thao tác được phép, trừ khi cổng nội bộ đang khoá persona (`D.locked()`): khi đó chỉ xem.

## 3. Grafana và Redpanda Console sau đăng nhập

```
trình duyệt --HTTPS--> CloudFront --> app (máy portal) --đăng nhập Cognito, nhóm data-platform-->
     /grafana/*        --HTTP 3000--> Grafana trên máy Kafka (auth proxy, X-WEBAUTH-USER = email)
     /kafka-console/*  --HTTP 8080--> Redpanda Console (user SASL chỉ đọc)
```

- App tìm máy Kafka theo tag `Name=fingraph-dev-kafka` (cache 60 giây). Máy spot bị thay thì app vẫn tìm đúng.
- Security group máy Kafka chỉ mở cổng 3000 và 8080 cho security group của máy portal, không mở ra Internet.
- Grafana chỉ tin header `X-WEBAUTH-USER` khi request đến từ dải VPC (`GF_AUTH_PROXY_WHITELIST`). App xoá mọi header `X-WEBAUTH-*` người dùng tự gửi, rồi mới gắn header của mình.
- Cookie phiên của app (`__Host-fingraph`) không bao giờ được chuyển sang Grafana hay Console. Cookie riêng của Grafana thì được chuyển qua bình thường.
- `Host` giữ nguyên tên miền CloudFront. Grafana so `Origin` với `Host` để chống CSRF; nếu khác nhau, mọi POST bị chặn.
- Hai đường dẫn này dùng CSP của Grafana / Console, không dùng CSP của app. Cookie app đặt `SameSite=lax`, nên form POST từ trang khác không mang được đăng nhập vào đây.
- Không có app (SSM port forward) thì Grafana ở `http://localhost:3000/grafana/` với form đăng nhập admin như cũ.

Websocket (Grafana Live) không đi qua proxy; dashboard tự làm mới theo chu kỳ nên không ảnh hưởng.

## 4. Thứ tự phát hành

1. **Repo hạ tầng**, nhánh `feat/platform-ops`: `terraform plan` rồi `apply` (TerraformAdmin, MFA). Lần apply này gồm:
   - **Dựng lại máy Kafka**, vì `user_data` đổi. Ổ EBS dữ liệu Redpanda / ClickHouse / Grafana giữ nguyên. Mất khoảng 5 phút, và mã máy đổi; runbook đã tìm máy theo tag nên không cần sửa.
   - Thêm hai rule security group.
   - Thêm `sts:SetSourceIdentity` vào trust của các persona và vào quyền của role portal.
2. **Repo ETL**: merge PR `feat/platform-ops`. CI deploy cả code Lambda (`trigger`, `schedule-sync` biết cột `paused`) lẫn image app; máy portal tự lấy release mới trong vòng 2 phút.
3. Kiểm theo mục 5.

Nếu merge ETL trước khi apply hạ tầng: các trang xem vẫn chạy bình thường, nhưng thao tác báo `AccessDenied` (trust chưa có `SetSourceIdentity`), còn Grafana / Console báo không nối được.

## 5. Kiểm sau khi phát hành (thêm vào KIEM-THU-APP)

| # | Kiểm | Kỳ vọng |
|---|---|---|
| W1 | Tài khoản `staff` mở `/jobs`, `/grafana/` | 403, không có menu Workspace |
| W2 | `data-platform` mở `/jobs`, `/entries` | danh sách job / entry, lần chạy gần nhất khớp tab Giám sát › Lần chạy |
| W3 | Đăng nhập trên 15 phút, bấm Chạy ngay | "Cần xác thực lại", bấm vào thì Cognito hỏi mật khẩu + TOTP, quay về đúng job |
| W4 | Chạy ngay `xfm.gold.card_fraud_eval` | Glue run mới, log đầu ra hiện và tự làm mới; CloudTrail `StartJobRun` có `sourceIdentity` = email |
| W5 | Tạm dừng lịch một entry có lịch | EventBridge Schedule của entry biến mất; tick sau ghi `SKIPPED`; Tiếp tục thì lịch có lại |
| W6 | Streaming → Tình trạng | kết quả `streaming.sh status` trong vài giây |
| W7 | Mở Grafana từ app | dashboard gian lận realtime, góc phải là email người dùng, vai trò Editor |
| W8 | Mở Redpanda Console từ app | topic `card.authorizations`, consumer group và lag |
| W9 | Mở AWS Console | Console mở trang Glue jobs; mở một object S3 dữ liệu bị từ chối |
| W10 | Tab Nhật ký truy cập | các dòng `ws_*` đánh dấu nhạy cảm |

## 6. Giới hạn

- Không tạo / sửa / xoá định nghĩa job hay entry từ app: đó là việc của Terraform và PR YAML.
- Lệnh trên máy Kafka bị giới hạn ở `streaming.sh status|start|stop` bằng code app. IAM chỉ giới hạn được document (`AWS-RunShellScript`) và máy, không giới hạn được nội dung lệnh. Muốn chặt hơn: tạo SSM document riêng có `allowedValues`.
- Log Glue của lần chạy `src` / `slv` **đang chạy** được ghép theo thời điểm khởi động (lệch tối đa 15 phút). Khi chạy xong thì dùng `glue_run_id` lưu trong `ORCH#`.
- Grafana Live (websocket) không qua proxy.

## 7. Giám sát nền tảng (`/giam-sat`, 12-25)

Hai trang tách vai và link qua lại:
- **Giám sát** trả lời đang hỏng gì, vì sao, tốn bao nhiêu.
- **Workspace › Job** là danh mục job, chứa log đầy đủ và cấu hình.

Code: `apps/web/monitor.py` gồm các hàm thuần (test ở `tests/web/test_monitor.py`), endpoint `/api/monitor/*` trong `apps/web/main.py`, giao diện `apps/web/ui/src/pages/monitor/`. Phần thao tác dùng chung với Workspace nằm ở `operate.tsx`.

| Tab | Đường dẫn | Câu hỏi | Nội dung chính |
|---|---|---|---|
| Tổng quan | `/giam-sat` | Hệ thống có ổn không, có gì cần xử lý ngay? | KPI có so với kỳ trước (thành công 24 giờ / 7 ngày, sự cố, đang chạy, độ tươi, ngân sách, máy bật). **Sự cố đang mở**: job lỗi / treo, cộng sự cố watchdog (stale, backlog, nodata). Dải tầng pipeline. Biểu đồ lần chạy 14 ngày, bấm vào cột để xem ngày đó. |
| Lần chạy | `/giam-sat/lan-chay` | Job nào lỗi, vì sao, chạy lại thế nào? | Sức khoẻ từng job ở mọi tầng: 12 lần gần nhất, p50 / p95 kèm sparkline, cờ chậm (lần cuối > 2 × trung vị), cờ bản ghi (0 dòng hoặc giảm quá nửa). Lần chạy gần nhất. Nhóm lỗi đã chuẩn hoá. Bộ lọc nằm trên URL. |
| Độ tươi dữ liệu | `/giam-sat/do-tuoi` | Dataset nào cũ quá ngưỡng? | So với `alert.max_age_hours`, có xét lịch bật / tắt; liệt kê silver hạ nguồn. Backlog silver kèm lệnh `scripts/backfill.py --by-day`. Cờ file nhỏ / snapshot từ `ops.table_health`, kèm lệnh `scripts/iceberg_maintenance.py`. |
| Streaming | `/giam-sat/streaming` | Luồng thẻ có chảy không? | Trạng thái luồng, lô 24 giờ, độ trễ lô, sự cố, job của luồng. Bật / tắt và consumer lag nằm ở Workspace › Streaming. |
| Chi phí | `/giam-sat/chi-phi` | Tiền đi đâu, cái gì nên tắt? | Chi phí mỗi ngày xếp chồng theo 5 thành phần lớn nhất cộng "Khác". Ngày tăng đột biến (> 1,5 × TB 7 ngày). Tài nguyên tốn nhất, chi phí theo job Glue, tiền tốn cho lần chạy lỗi, gợi ý tiết kiệm. |
| Hiệu năng Spark | `/giam-sat/spark` | Job nào chậm dần, cấp máy thừa hay thiếu? | Xu hướng 30 ngày, cờ chậm dần (p50 7 ngày > 1,3 × p50 30 ngày), CPU / heap / task lỗi, USD và DPU-giờ, gợi ý cỡ máy (`number_of_workers`, `worker_type` trong YAML). |
| Nhật ký truy cập | `/giam-sat/nhat-ky` | Ai đã làm gì? | Lọc theo người, theo việc, và "mọi thao tác trên AWS" (`ws_*`). Thao tác trên job có link tới đúng lần chạy. |

**Thao tác** (Chạy lại, Dừng, Tạm dừng / Tiếp tục lịch) gọi lại `/api/ws/jobs/*`, nên vẫn đòi xác thực lại (step-up MFA) và có ghi audit. Không có endpoint ghi mới.

**Menu ⋯** của mỗi job / lần chạy gồm:
- Mở trong Workspace.
- YAML trên GitHub và link sửa YAML. Đường dẫn file lấy từ cột `config_path` do `config_sync` ghi. Mọi sửa cấu hình vẫn đi qua pull request.
- Lần chạy Glue, log CloudWatch, execution Step Functions, Glue job, item DynamoDB. Các link này mở qua `/api/ws/console` với `destination`: link đăng nhập Console 1 giờ, chỉ xem, đích phải nằm trong vùng của hệ thống, có ghi audit `ws_aws_console`.

**Kiểm bằng tay** (cần đăng nhập `data-platform` + MFA):

| # | Kiểm | Kỳ vọng |
|---|---|---|
| M1 | Tổng quan, khi `slv.cards_authorization` còn backlog | Sự cố "Silver tồn manifest chưa xử lý" kèm nút Chạy lại |
| M2 | Bấm Chạy lại một job rẻ (vd. `src.cnb_czk_rates`) | Hỏi xác thực lại nếu đã quá 15 phút; sau đó tab Lần chạy có lần chạy mới, Nhật ký có `ws_job_run` |
| M3 | Menu ⋯ → YAML trên GitHub | Mở đúng file trong `sourcing_etl/sources/…` hoặc `silver_etl/entries/…` |
| M4 | Menu ⋯ → Lần chạy Glue | AWS Console mở đúng trang run trong tab mới |
| M5 | Lần chạy → Log | `/jobs/<id>?run=<run_id>` mở sẵn log của lần chạy đó |
| M6 | Kéo trang xuống ở mọi tab | Hàng tab không đè lên bảng; menu ⋯ đóng khi cuộn |


## 8. Trợ lý AI cho data-platform (`/tro-ly`, 12-29)

Trước đây trang Trợ lý AI chỉ có tool nghiệp vụ (đồ thị tri thức, bảng gold, gợi ý sản phẩm) chạy dưới persona `analyst`. Người thuộc nhóm data-platform hỏi "job nào lỗi" thì trợ lý không có dữ liệu để trả lời. Từ PR ETL #86, cả hai nhóm dùng chung một trợ lý, nhưng bộ tool khác nhau theo chế độ đăng nhập:

| Chế độ | Tool | Quyền đọc |
|---|---|---|
| Nhân viên (`staff`) | Như cũ: `describe`, `find_entity`, `customer_360`, `recommend`, `why_not`, `metric`, `query`... | persona `analyst` (Lake Formation che cột PII) |
| Data-platform | Tool nghiệp vụ ở trên, cộng 11 tool vận hành: `platform_overview`, `list_jobs`, `job_detail` (gồm cả flow), `run_logs`, `failed_runs`, `freshness`, `checkpoint`, `streaming_status`, `lineage`, `lake_sql`, `clickhouse_sql` | Tool vận hành dùng quyền đọc của app, tức cùng dữ liệu với trang Workspace và Giám sát. `lake_sql` dùng persona data engineer chỉ đọc. `clickhouse_sql` đi qua Grafana, user `readonly_rt` (tối đa 30 giây, 256 MB). |

Nguyên tắc:
- **Trợ lý chỉ đọc.** Không có tool nào ghi. Muốn chạy, dừng, tạm dừng lịch hay sửa checkpoint / config, trợ lý chỉ ra tab cần bấm trên trang Job hoặc Streaming; người dùng tự bấm và app hỏi lại MFA.
- **Mỗi kết quả tool có `cite_id`.** Câu trả lời trích nguồn dạng `[ops:<id>]` và phải qua bước kiểm grounding như các trích dẫn `[uid:…]`. Từ PR ETL #90, giao diện không hiện các mã này nữa (không số mũ, không ô "nguồn"); server vẫn kiểm, câu không qua thì hiện cảnh báo "số liệu không khớp dữ liệu đã tra".
- Mọi câu SQL trợ lý chạy đều ghi audit `assistant_sql` (xem ở Giám sát › Nhật ký). Bảng gợi ý chỉ đọc được qua `recommend` / `why_not`, nên khách nhóm đối chứng vẫn được ẩn.
- Giờ trong kết quả tool là UTC. Trợ lý được dặn ghi rõ "UTC" trong câu trả lời.
- Hạn mức 30 câu/ngày dùng chung với chế độ nhân viên.

### Link AWS Console, ARN, lệnh AWS CLI (PR ETL #91)

Tool `aws_resources` có ở cả trợ lý dữ liệu lẫn trợ lý sử dụng, chỉ cho nhóm data-platform:
- **Danh mục đọc thật từ AWS.** Gồm Step Functions, Lambda, Glue job / trigger / crawler / workflow, bảng DynamoDB, bucket S3, Athena workgroup, máy EC2, log group, lọc theo tiền tố `fingraph-dev-`. App đọc bằng phiên chỉ liệt kê (`inventory_policy`) và nhớ kết quả 10 phút.
- **Hỏi theo job** (`src.*`, `slv.*`, `xfm.*`): trả chuỗi Lambda `fingraph-dev-trigger` → Step Functions `fingraph-dev-job-runner` → Glue job, kèm log group, bảng cấu hình / nhật ký, YAML trên GitHub và link của lần chạy gần nhất. Lệnh CLI có sẵn: chạy thử (`dry_run`), chạy thật, đọc 5 lần chạy gần nhất, xem log lỗi.
- **Chỉ giữ link có trong kết quả tool.** App bỏ mọi link khác trong câu trả lời, chỉ giữ chữ. Link trong app chỉ nhận các trang có trên menu.
- **Bấm link:** link AWS Console mở qua app (hỏi lại MFA, ghi audit `ws_aws_console`); link GitHub mở tab mới.
- **Lệnh CLI** dùng profile `fg-de-mcp` (`scripts/iam/assume-all.ps1`). Chạy / dừng job vẫn nên bấm trên app để có MFA và nhật ký.
- **Mẫu link chưa bấm thử:** state machine, Lambda, EC2, S3, Athena workgroup, Glue trigger / crawler / workflow (kết quả tool có `console_note`). Các mẫu Glue job, DynamoDB, CloudWatch log thì app đã dùng từ trước.

Câu mẫu: "Cho tôi link Step Functions và Glue job của src.corebank_trans", "Lệnh CLI xem 5 lần chạy gần nhất của slv.corebank_trans", "Bucket S3 lakehouse tên gì, link Console?".

Câu mẫu để demo: "Hôm nay hệ thống có ổn không? Job nào lỗi, vì sao?", "Luồng streaming thẻ có đang trễ không? Lag bao nhiêu?", "Checkpoint của src.corebank_trans đang ở mốc nào?", "Bảng silver nào đang quá hạn độ tươi, ảnh hưởng tới đâu?".
