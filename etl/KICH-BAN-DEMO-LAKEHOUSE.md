# Kịch bản demo phần data lakehouse (bản 27-12-2026, app có Workspace cho data engineer)

Phần đầu của buổi demo, khoảng 32 phút: kiến trúc, điều phối job, truy vấn (Athena và ClickHouse), phân quyền và PII, bảo mật,
streaming ba đường, Grafana. Ontology, KG, AI agent và hệ gợi ý trình bày sau, theo [KICH-BAN-DEMO.md](KICH-BAN-DEMO.md) mục 4–5.

Mọi số liệu dưới đây **đo trên hệ thống thật tối 13-12-2026**, trừ chỗ ghi ngày khác. Câu SQL nào cũng đã chạy thử đúng vai trò ghi
bên cạnh.

**Khác bản 23-12:**
- Từ 26-12, app có nhóm menu **Workspace** cho data engineer: Job & luồng chạy, Entry cấu hình, Streaming, Truy cập AWS.
  - Kích job, tạm dừng lịch, sửa YAML nóng, sửa checkpoint đều làm **ngay trên app**, dưới tên người đăng nhập.
  - Thao tác ghi cần **đăng nhập lại** (mật khẩu + mã TOTP) trong vài phút gần nhất.
- Grafana và Redpanda Console mở **qua app** (`/grafana/`, `/kafka-console/`), không cần SSM port forward hay mật khẩu Grafana.
- SQL editor chạy được cả **ClickHouse** (realtime), không chỉ Athena.
- Streaming có đường thứ ba: Kafka → Iceberg staging → DynamoDB (26-12).
- **Đi hết luồng theo từng nguồn** (12 nguồn, từ gốc tới trang app, kèm demo kéo thả file OneDrive): kịch bản riêng
  [KICH-BAN-DEMO-NGUON.md](KICH-BAN-DEMO-NGUON.md), chèn sau phần 2 nếu có thêm khoảng 20 phút.

| Phần | Phút | Nội dung |
|---|---|---|
| 0 | trước giờ | Mở sẵn các tab |
| 1 | 3 | Kiến trúc tổng thể |
| 2 | 7 | Job chạy như thế nào: Lambda, Step Functions, Glue; kích và xử lý sự cố ngay trên app |
| 3 | 5 | Lưu trữ và truy vấn: Iceberg, snapshot, time travel; SQL trên ClickHouse |
| 4 | 5 | Phân quyền và PII: cùng câu lệnh, ba tài khoản, ba kết quả |
| 5 | 3 | Bảo mật theo từng lớp |
| 6 | 11 | Streaming ba đường, Redpanda Console, Grafana, job streaming trên Workspace, version Iceberg |
| 7 | 4 | Vận hành, cảnh báo email, backup và backfill |

---

## 0. Chuẩn bị

Bật hệ thống theo [RUNBOOK-KHOI-DONG.md](../ha-tang/RUNBOOK-KHOI-DONG.md) mục 3. Trạng thái sáng 27-12 (giờ VN):

| Thành phần | Trạng thái | Ghi chú |
|---|---|---|
| Máy Kafka `fingraph-dev-kafka` | Chạy, `i-0f1064eac4a064a7e` | Máy spot có thể bị thay. **Luôn tra ID theo tag**, đừng chép ID cũ |
| Streaming thẻ | **BẬT** từ 18:35 ngày 26-12 (11:35Z) | 5 thành phần: producer, kafka-sink (5 phút/lô), ClickHouse ingest, `stream-iceberg`, `stream-dynamo`. Lag đo 27-12: ClickHouse 3 tin, Iceberg 33 tin |
| App | **BẬT**, máy `i-0c1d15ab78e4452ea`, link công khai | Bản ETL `45c77d2` (#78). Trang job chia tab cần ETL #79 |
| Neptune | Nạp lại 27-12: 972.039 đỉnh, 1.999.124 cạnh, 0 lỗi | Chỉ cần cho câu nhiều bước của bộ đánh giá agent; **tắt sau demo** |
| Lịch gợi ý tuần | Tắt | Giữ nguyên tới sau demo |
| Watchdog cảnh báo email | BẬT | |
| Lịch ETL | 0 lịch bật (kiểm 27-12) | Kích trực tiếp ở mục 2.2 |

Credential cho terminal: `. .\scripts\iam\assume-all.ps1` (repo hạ tầng), **một mã MFA** cho cả 4 profile, sống 12 giờ. Ba profile
persona tự lấy phiên mới mỗi giờ, không hỏi lại mã.

| Tab | Mở gì | Trạng thái |
|---|---|---|
| 1 | App, cửa sổ **NV** (tài khoản nhóm `staff`): `https://d2il2y4c8nvtmr.cloudfront.net` | Đăng nhập sẵn |
| 2 | App, cửa sổ **NT** (tài khoản nhóm `data-platform`), trình duyệt / profile khác | Đăng nhập sẵn, **đăng nhập lại ngay trước phần 2** để các nút thao tác mở sẵn |
| 2b | App, cửa sổ **KH** (tài khoản nhóm `customer`, khách 2), trình duyệt / profile thứ ba | Đăng nhập sẵn |
| 3 | Grafana qua app: cửa sổ NT → Workspace › **Streaming** → nút "Grafana: gian lận realtime" (`/grafana/…`) | Đăng nhập bằng tên của bạn (auth proxy), không cần mật khẩu |
| 4 | Redpanda Console qua app: cùng trang, nút "Redpanda Console" (`/kafka-console/`) | User Kafka chỉ đọc |
| 4b | (tuỳ chọn) Giao diện riêng của ClickHouse `http://localhost:8123/play`, port forward bên dưới | User `grafana`, chỉ đọc |
| 5 | AWS Console: Step Functions → `fingraph-dev-job-runner` | |
| 6 | AWS Console: S3 → `fingraph-lakehouse-dev-439024108643` | |
| 7 | AWS Console: Glue → Jobs; Lake Formation → Data permissions | |
| 8 | IDE mở repo ETL: `sourcing_etl/sources/corebank/`, `streaming_etl/jobs/`, `README.md` (sơ đồ) | |
| 9 | Terminal PowerShell đã chạy `assume-all.ps1` | |

Ba cửa sổ app không được chung cookie (cửa sổ ẩn danh cùng trình duyệt dùng chung phiên): Chrome thường, Chrome ẩn danh, Edge.
Portal Streamlit `localhost:8503` **đã bỏ** từ 23-12: vai trò đi theo tài khoản, không còn nút đổi.

Dashboard cần ít nhất 30 phút số liệu sau khi bật streaming: xem bảng thời gian chờ và các lưu ý Grafana ở **mục 6.0**.

**Tab 4b, giao diện ClickHouse.** ClickHouse không mở cổng ra máy chủ, chỉ nghe trong mạng Docker. Port forward thẳng tới container
(IP đổi khi container khởi động lại, tra bằng `sudo docker inspect -f "{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}" fingraph-clickhouse-1`
qua SSM; 27-12 là `172.18.0.4`):

```powershell
$K = aws ec2 describe-instances --profile fingraph-mcp --filters "Name=tag:Name,Values=fingraph-dev-kafka" "Name=instance-state-name,Values=running" --query "Reservations[0].Instances[0].InstanceId" --output text
aws ssm start-session --profile fingraph-mcp --target $K --document-name AWS-StartPortForwardingSessionToRemoteHost --parameters '{\"host\":[\"172.18.0.4\"],\"portNumber\":[\"8123\"],\"localPortNumber\":[\"8123\"]}'
```

Mở `http://localhost:8123/play` (ô SQL) hoặc `/dashboard` (biểu đồ hệ thống của ClickHouse). Đăng nhập user `grafana`; mật khẩu lấy trước
bằng `sudo cat /data/realtime-secrets/clickhouse_grafana_password` qua SSM, **không mở trên màn chiếu**. User này chỉ đọc: `INSERT`
bị từ chối `READONLY` (kiểm 27-12, cả GET lẫn POST).

**Dự phòng khi app hỏng:** port forward Grafana và Console như trước (`AWS-StartPortForwardingSession`, cổng 3000 và 8080), đăng nhập
Grafana bằng user `admin`, mật khẩu ở `/data/realtime-secrets/grafana_admin_password`, lấy trước giờ chiếu.

---

## 1. Kiến trúc tổng thể (3 phút)

Chiếu sơ đồ trong `README.md` repo ETL, hoặc sơ đồ dưới đây.

```
 NGUỒN                         THU NHẬN (sourcing)              LƯU TRỮ: 1 bucket S3, Glue Catalog, Iceberg
 Postgres core banking ─JDBC─┐                                  landing/<nguồn>/<bảng>/ingest_date=…   (thô, bất biến)
 MariaDB Berka (CTU)  ─JDBC─┤  Glue src-shell / src-spark ───► landing/_manifests/…                 (hợp đồng lô)
 HTTP / S3 file        ─────┤  (một khung chung, cấu hình YAML)          │ Glue slv-spark (1 job dùng chung)
 OneDrive (Graph API)  ─────┘                                           ▼
 Kafka (Redpanda) ──► kafka-sink trên EC2, 5 phút/lô ──────────► track-a/silver_<nguồn>.db  (Iceberg, SCD2/SCD4a)
        │                                                               │ Glue gold / pretrain / onto
        └──► ClickHouse (đọc Kafka trực tiếp, vài giây)                ▼
                 │  rule gian lận                                track_a_gold · track_a_pretrain · track_a_onto
                 ▼                                                      │
              Grafana ◄── ClickHouse đọc thẳng Iceberg (đối soát) ──────┤
                                                                        ▼
 ĐIỀU PHỐI: YAML → CI → DynamoDB job_config → EventBridge Scheduler     PHỤC VỤ: App (Athena dưới role của người đăng nhập), Reco API
            → Lambda trigger → Step Functions job-runner → Glue                  (Lambda + DynamoDB), AI agent (Bedrock),
 QUẢN TRỊ: Lake Formation (cột, dòng), persona IAM + MFA, workgroup               Neptune (đồ thị, bật theo phiên)
           Athena có trần quét, Cognito: nhóm → chế độ app → role IAM
```

**Số đếm thật để nói:**

| Thành phần | Số lượng | Tên |
|---|---|---|
| Glue job | 10 | `src-shell`, `src-spark`, `bronze-ingest`, `slv-spark`, `slv-ddl-apply`, `gold-spark`, `pretrain-spark`, `onto-spark`, `onto-closure`, `ops-spark` (Glue 5.0, G.1X) |
| Lambda | 4 | `trigger` (kích job), `schedule-sync` (đồng bộ lịch), `reco-api` (API gợi ý), `neptune-ops` (bật/tắt Neptune) |
| Step Functions | 2 | `job-runner` (chạy mọi job dữ liệu), `recsys-weekly` (vòng MLOps hằng tuần) |
| DynamoDB | 6 | `src/slv-job-config` (cấu hình), `src/slv-job-log` (mốc, lease, lịch sử), `reco-serving` (gợi ý phục vụ), `hot` |
| Glue database | 16 | 11 `silver_*`, `track_a_gold`, `track_a_pretrain`, `track_a_onto`, `track_a_bronze`, `ops` |
| Máy EC2 | 2 | `fingraph-dev-kafka` (Redpanda, Postgres core banking, ClickHouse, Grafana), `fingraph-dev-portal` (app) |

**Nói:** "Không có server nào chạy 24/7 để xử lý dữ liệu. Glue, Lambda, Step Functions, Athena đều tính tiền theo lần chạy. Chỉ có
hai máy EC2 nhỏ: một máy cho Kafka và realtime, một máy cho app. Mọi nguồn đi qua cùng một khuôn: thêm bảng là thêm một file YAML."

---

## 2. Job chạy như thế nào (6 phút)

### 2.1 Chuỗi điều phối (nói, chiếu sơ đồ)

```
EventBridge Scheduler (lịch theo entry)  ─┐
Lệnh tay / kafka-sink / CI               ─┼─► Lambda fingraph-dev-trigger ─► Step Functions fingraph-dev-job-runner
                                          │      (đọc job_config,                AcquireLease → HasCapacity → RunGlueJobSized
                                          │       claim theo manifest:           → RecordSuccess → ReleaseLease → EmitSucceeded
                                          │       gọi lại không chạy trùng)      (lỗi: RecordFailure → ReleaseAfterFailure)
                                          │                                              │
                                          │      EventBridge rule job-succeeded ◄────────┘ (sự kiện "Job Run Succeeded", chain=true)
                                          └──────────────── kích bước sau (src → slv) ◄─┘
EventBridge rule glue-job-failed ──► SNS fingraph-dev-alerts (email)
```

| Khái niệm | Giải thích một câu |
|---|---|
| Lease | Mỗi entry chỉ một lần chạy tại một thời điểm. Hai lệnh kích cùng lúc thì lệnh sau dừng ở `FailLocked` |
| Capacity | Giới hạn số job Glue song song, tránh vượt quota và ngân sách |
| Sized | Kích cỡ Glue (số worker) lấy theo cấu hình entry, bảng lớn được nhiều máy hơn |
| Chain | `src` xong thì sự kiện `job-succeeded` tự kích `slv` của đúng lô đó |
| Mốc CDC | Lưu trong `job-log` (DynamoDB). Lần sau chỉ lấy phần mới |

### 2.2 Demo trực tiếp: kích một bảng core banking

Dùng nguồn **core banking** (Postgres trên máy của mình, không phụ thuộc máy chủ ngoài). Lần chạy gần nhất 11-12: cả 7 bảng
`src-corebank_*` rồi `slv-corebank_*` đều SUCCEEDED, bước silver tự kích sau khoảng 1 phút.

| # | Làm | Kỳ vọng | Nói |
|---|---|---|---|
| J1 | Tab 8: mở `sourcing_etl/sources/corebank/` một file entry, ví dụ bảng `card` | `source_type: jdbc`, secret `fingraph/src/corebank_pg`, `cdc`, `schedule` | "Một bảng = một file khai báo. Mật khẩu ở Secrets Manager, file chỉ ghi tên secret" |
| J1b | Tab 2 (NT): Workspace › **Job & luồng chạy**, ô Tìm gõ `corebank_card`, mở `src.corebank_card`, tab **Flow** | Chuỗi bước: nguồn (bảng đọc) → đọc tăng dần (mốc CDC) → chạy (Glue, lịch) → landing + manifest → kích `slv.corebank_card` → bảng silver và nơi dùng tiếp. Bấm một bảng ở bước cuối là mở trang bảng hoặc SQL `LIMIT 100` | "Đây là cùng file YAML đó, app dựng thành sơ đồ: đọc ở đâu, ghi ở đâu, ai dùng tiếp" |
| J2 | Nút **Chạy ngay** ở đầu trang, xác nhận | Thông báo đã gửi; tab **Lần chạy** có dòng RUNNING ghi tên bạn, link "Execution Step Functions" và "Log CloudWatch" | "Bấm nút này là gọi đúng Lambda trigger mà lịch tự động gọi: vẫn có khoá chống chạy trùng, vẫn tự kích silver. Lần chạy ghi tên tôi" |
| J3 | Tab 5: mở lần chạy `src-corebank_card-…`, **Graph view** | Các ô xanh lần lượt: AcquireLease → RunGlueJobSized → RecordSuccess → EmitSucceeded. Khoảng 1 phút | "Step Functions giữ trạng thái, retry, ghi log. Glue chỉ lo xử lý" |
| J4 | Tab 5: quay lại danh sách | Lần chạy `slv-corebank_card-…` tự xuất hiện | "Tôi không kích silver. Sự kiện xong của sourcing kích nó" |
| J5 | Tab 6: `landing/corebank/card/ingest_date=2026-12-13/` và `landing/_manifests/corebank/card/…` | File `.ndjson.gz`; manifest liệt kê file, số dòng, mốc | "Landing là bản thô bất biến. Manifest là hợp đồng: silver chỉ đọc đúng lô đã khai, nên không trùng, không sót" |
| J6 | Tab 7: Glue → Job runs của `fingraph-dev-slv-spark` | Lần chạy mới, thời gian, số DPU | "Một job silver dùng chung cho 40 bảng. Khác nhau chỉ ở cấu hình: khoá, kiểu lịch sử, luật chất lượng" |

Nút **Chạy ngay** cần đăng nhập lại trong vài phút gần nhất. Quá hạn thì trang hiện "Đăng nhập lại", đăng nhập (mật khẩu + mã TOTP)
xong quay về đúng chỗ. Đăng nhập lại ngay trước phần 2 để không mất thời gian trên màn chiếu.

**Chạy thử J2 một lần trước giờ demo.** Kích hai lần liên tiếp thì lần sau báo khoá (đúng thiết kế, có thể dùng để minh hoạ lease).

**Dự phòng:** app lỗi thì kích từ terminal (tab 9), cùng Lambda:

```powershell
'{"job_id":"src.corebank_card","chain":true}' | Set-Content $env:TEMP\src.json -Encoding ascii
aws lambda invoke --profile fingraph-mcp --function-name fingraph-dev-trigger --cli-binary-format raw-in-base64-out `
  --payload file://$env:TEMP/src.json $env:TEMP\src-out.json; Get-Content $env:TEMP\src-out.json
```

Kỳ vọng `"status": "STARTED"`, `"chain": true`. Không chạy được nữa thì chiếu lịch sử 11-12 trong tab 5 (`src-corebank_client-38359762…`
14:36, `slv-corebank_client-4b568235…` 14:37).

### 2.3 Khi job có sự cố: dừng, lùi mốc, chạy lại (2 phút, chiếu, không ghi)

Vẫn ở trang `src.corebank_card`, cửa sổ NT. Các tab của trang job:

| Tab | Có gì |
|---|---|
| Flow | Sơ đồ ở J1b |
| Lần chạy | Mọi lần chạy, trạng thái, số dòng, link Step Functions và log |
| Config & YAML | Entry đang chạy. Sửa nóng (hotfix) ghi vào DynamoDB, có hiệu lực ở lần chạy sau; nút đồng bộ lại theo `main` |
| Checkpoint | Mốc CDC đang dùng (từng partition nếu là Kafka) và lịch sử các mốc |
| Chất lượng, Backfill | Chỉ có ở job silver |

Kể quy trình xử lý sự cố, chỉ từng nút, **không bấm nút ghi**:
1. **Tạm dừng lịch** (nút đầu trang, ghi lý do): gỡ lịch và các lần kích từ luồng trước; chạy tay vẫn được.
2. Tab **Checkpoint**: lùi về một mốc trong lịch sử, đặt tay mốc mới, hoặc xoá để lần sau kéo lại từ đầu. App **từ chối** sửa khi lịch
   chưa tạm dừng hay còn lần chạy RUNNING. Mỗi lần sửa ghi thêm một bản `manual-<tên người>` vào lịch sử, nên luôn hoàn tác được.
3. **Chạy ngay**: job đọc lại từ mốc mới. Dữ liệu kéo lại trùng ở landing, silver khử trùng theo khoá.
4. **Tiếp tục** lịch.

Nói: "Data engineer không cần vào DynamoDB hay sửa code để xử lý sự cố. Mỗi bước có chặn an toàn và ghi tên người làm."

Trang job chia tab là của ETL #79. Chưa merge thì cùng nội dung nằm trên một trang dài.

### 2.4 Lịch chạy (nói)

*(Muốn đi sâu từng nguồn thì chuyển sang [KICH-BAN-DEMO-NGUON.md](KICH-BAN-DEMO-NGUON.md) sau mục này. Nhớ kéo file CSV vào OneDrive từ đầu buổi, mục 0.2 của bản đó.)*


- Lambda `schedule-sync` đọc trường `schedule` của từng entry và tạo lịch trong nhóm EventBridge Scheduler `fingraph-dev-jobs`.
  Hiện **0 lịch đang bật** (kiểm 27-12): dữ liệu demo đủ, tắt để không tốn tiền Glue. Bật lại = sửa YAML, CI đồng bộ.
- Job `ops-spark` chạy 05:30 mỗi sáng (13-12: SUCCEEDED, 199 giây) để tổng hợp thời gian và chi phí từng job (phần 7).
- Vòng gợi ý hằng tuần `recsys-weekly` (Chủ nhật 22:00) **đang tắt tới sau demo** để số ở phần gợi ý không đổi.

---

## 3. Lưu trữ và truy vấn (4 phút)

Tab 2 (cửa sổ **NT**), trang **Dữ liệu (danh mục, SQL)**. Bấm một bảng ở cây bên trái để chèn sẵn `SELECT … LIMIT 100`; kết quả tải được CSV.

| # | SQL | Kỳ vọng (đo 13-12) | Nói |
|---|---|---|---|
| Q1 | `SELECT ds_etl_job_id, ds_record_status, count(*) n, max(ds_etl_timestamp) ghi_luc FROM silver_corebank.trans GROUP BY 1,2 ORDER BY ghi_luc DESC LIMIT 3` | Lô `56cdfb63…` 97.253 dòng ghi 11-12; hai lô 05-12 | "Mỗi dòng biết job nào ghi nó: truy vết tới tận lần chạy" |
| Q2 | `SELECT committed_at, operation FROM silver_corebank."trans$snapshots" ORDER BY committed_at DESC LIMIT 3` | `append` và `overwrite` 11-12, `replace` 06-12 | "Iceberg: mỗi lần ghi là một snapshot, có ACID" |
| Q3 | `SELECT (SELECT count(*) FROM silver_corebank.trans FOR TIMESTAMP AS OF (current_timestamp - INTERVAL '3' DAY)) AS ba_ngay_truoc, (SELECT count(*) FROM silver_corebank.trans) AS bay_gio` | 1.612.206 so với 1.709.459: lô 11-12 thêm 97.253 dòng | "Time travel: đọc lại bảng như ở thời điểm cũ, dùng để tái lập mô hình đã huấn luyện" |
| Q4 | `SELECT split, count(*) FROM track_a_pretrain.uc2_next_product_santander GROUP BY 1` | train 10.832.344; valid 923.414; test 926.663; live 931.453; unlabeled 33.435 | "13,6 triệu dòng Santander, chia theo thời gian, Athena trả lời trong vài giây" |

Nếu ô SQL của app từ chối cú pháp `$snapshots` hay `FOR TIMESTAMP AS OF`, chạy trong Athena console, workgroup
`fingraph-dev-data-engineer`.

**Cùng editor, engine ClickHouse** (nút chọn **Athena (lake) | ClickHouse (realtime)** ở đầu tab SQL; cây bên trái đổi sang các bảng `rt`):

| # | SQL (engine ClickHouse) | Kỳ vọng (đo 27-12 11:24 giờ VN) | Nói |
|---|---|---|---|
| Q5 | `SELECT count(), uniqExact(card_token), max(ingested_at) FROM rt.card_events` | 228.982 giao dịch, 81.810 thẻ, tin cuối cách vài giây | "Lake trả lời trong vài giây, ClickHouse trong vài chục mili giây: dùng cho câu hỏi về phút vừa rồi" |
| Q6 | `SELECT rule, severity, count() FROM rt.card_alerts WHERE created_at > now() - INTERVAL 1 HOUR GROUP BY 1, 2 ORDER BY 3 DESC` | `NIGHT_HIGH_RISK` 188, `AMOUNT_SPIKE` 101, `VELOCITY_2H` 76 medium + 15 high | "Cảnh báo một giờ qua, theo luật" |
| Q7 | `INSERT INTO rt.card_alerts SELECT * FROM rt.card_alerts LIMIT 0` | App từ chối trước khi gửi đi: "ClickHouse trên app chỉ đọc: SELECT / WITH / SHOW / DESCRIBE / EXPLAIN…" | "Editor chỉ đọc hai lớp: app chặn câu ghi, ClickHouse chạy dưới user chỉ đọc, tối đa 30 giây và 256 MB mỗi câu" |

App gọi ClickHouse qua Grafana bằng đúng người đang đăng nhập, nên không có mật khẩu ClickHouse nào nằm ở trình duyệt. Muốn khán giả thấy
giao diện gốc của ClickHouse thì mở tab 4b (`/play`), chạy lại Q6.

**Số đo hiệu năng truy vấn (PR #50, đo 12-12, 20 lần mỗi loại):**

| Truy vấn | p50 | p95 |
|---|---|---|
| DynamoDB GetItem (gợi ý phục vụ) | 58 ms | 79 ms |
| Reco API (Lambda URL) | 251 ms | 307 ms |
| Athena: tra gợi ý một khách | 1,1 s | 1,9 s |
| Athena: đồ thị 2 bước | 2,0 s | 2,7 s |
| Athena: tổng hợp Santander theo tháng × phân khúc | 1,9 s | 2,2 s |

**Nói:** "Athena cho phân tích: vài giây, tính tiền theo dung lượng quét. Ứng dụng cần trả lời ngay thì đọc DynamoDB: dưới 100 ms. Cùng
dữ liệu gold, hai đường phục vụ khác nhau theo nhu cầu."

Mỗi workgroup Athena có **trần quét** mỗi câu: Data engineer 10 GB, Chuyên viên phân tích 5 GB, ops-viewer 1 GB, khách 100 MB. Câu
`SELECT *` quên `WHERE` bị Athena huỷ trước khi tốn tiền.

---

## 4. Phân quyền và PII (5 phút)

### 4.1 Mô hình (nói)

| Vai trò (nhóm Cognito → chế độ app) | Persona IAM | Đọc được | PII |
|---|---|---|---|
| Data engineer (`data-platform` → Nền tảng dữ liệu) | `fingraph-dev-data-engineer`, app dùng phiên chỉ đọc | Mọi tầng | Thấy đủ |
| Nhân viên: RM, marketing, AML, DA/BA (`staff` → Nhân viên) | `fingraph-dev-analyst` | silver, gold, pretrain, onto | **Lake Formation loại cột PII** |
| Khách hàng (`customer`, `custom:client_id` → Khách hàng) | `fingraph-dev-customer-client-2` | Chỉ gợi ý và dữ liệu của chính mình trong gold | **Lọc dòng** theo `client_id` |
| Quản trị hạ tầng | `TerraformAdmin` | Dựng được hạ tầng, **không đọc được dữ liệu khách** | |

Cột PII được khai trong Terraform (`analyst_pii_tables`), không nằm trong code ứng dụng:

| Bảng | Cột bị ẩn với DA/BA |
|---|---|
| `silver_corebank.client` | `full_name`, `national_id`, `email`, `phone`, `address` |
| `silver_cards.card_authorization` | `first_name`, `last_name`, `street`, `zip`, `dob`, `lat`, `lon` |
| `silver_opensanctions.target` | `birth_date`, `addresses`, `identifiers`, `phones`, `emails` |

Bảng mới trong database có PII phải được khai mới đọc được: mặc định là **từ chối**, không phải cho phép.

### 4.2 Demo: cùng câu lệnh, ba tài khoản

Trang **Dữ liệu** ở tab 1 (NV) và tab 2 (NT); trang **Tài khoản của tôi** ở tab 2b (KH). Không có nút đổi vai trò: muốn đổi vai trò
phải đăng nhập tài khoản khác.

| # | Cửa sổ | Làm | Kỳ vọng (đo 13-12) | Nói |
|---|---|---|---|---|
| P1 | NV | `SELECT first_name FROM silver_cards.card_authorization LIMIT 1` | `COLUMN_NOT_FOUND … not authorized` | "Lake Formation từ chối ở tầng dữ liệu, không phải giao diện giấu đi" |
| P2 | NV | `SELECT * FROM silver_cards.card_authorization LIMIT 1` | Có dòng, số thẻ đã che `416901******5131`, **không có** họ tên, địa chỉ, ngày sinh, toạ độ nhà | "`SELECT *` vẫn chạy, cột nhạy cảm tự biến mất. Phân tích không bị chặn việc" |
| P3 | NT | `SELECT first_name, last_name, street, dob FROM silver_cards.card_authorization LIMIT 1` | Có họ tên, địa chỉ, ngày sinh | "Cùng câu lệnh, khác người đăng nhập, khác kết quả" |
| P4 | NV | `SELECT * FROM track_a_gold.corebank_customer_card LIMIT 2` | `Bohumila J.`, `Boleslav Č.`: tên đã rút gọn ngay trong pipeline | "Nhân viên vẫn nhận ra khách để tư vấn, nhưng không ai đọc được họ tên đầy đủ từ bảng này" |
| P5 | KH | Trang Tài khoản của tôi | Chỉ tài khoản, giao dịch, khoản vay của khách 2 | "Câu SQL phía sau là `SELECT … FROM silver_berka.trans ORDER BY trans_date DESC LIMIT 50`, **không có `WHERE`**. Khách chỉ thấy dòng của mình: lọc dòng ở Lake Formation" |
| P6 | KH | Gõ `/du-lieu` trên thanh địa chỉ | Quay về Tài khoản của tôi; menu không có trang nhân viên | "Khách không có SQL. Mã khách lấy từ token đăng nhập, không lấy từ URL hay ô nhập" |
| P7 | Tab 9 | `..\portal-venv\Scripts\python.exe ..\Hai_nam_graduation_project\scripts\lf-check.py` | `17/17 dat`, gồm các ca khách 2 chỉ thấy 1 khách và bị từ chối `silver_corebank` | "Kiểm tự động 17 trường hợp, gồm cả: quản trị hạ tầng không đọc được dữ liệu khách" |
| P8 | NT | Giám sát → **Nhật ký truy cập** | Dòng `sql` của tài khoản NV ở P1–P4, có cờ nhạy cảm | "Ai đọc gì, lúc nào: ghi ở CloudWatch 90 ngày, xem được ngay trên app" |

P8 có thể trễ khoảng 1 phút (log về CloudWatch, trang cache 60 giây).

P7 chỉ có giá trị khi phiên TerraformAdmin còn hạn. Hết hạn thì script vẫn báo đạt, vì không phân biệt được "thiếu credential" với
"bị từ chối".

### 4.3 PII trên các đường khác (nói)

| Đường | Cách giữ PII |
|---|---|
| Kafka → ClickHouse | Bảng Kafka engine **không khai cột** họ tên, địa chỉ, nghề, ngày sinh: PII không bao giờ vào ClickHouse |
| ClickHouse đọc Iceberg | Đi bằng role EC2 (Lake Formation không áp), nên SQL chỉ chọn cột không PII; user Grafana chỉ đọc được `rt`, `lake`, `system` |
| App | Chạy Athena **dưới role theo nhóm** của người đăng nhập; app không tự lọc gì |
| AI agent | Chạy dưới persona khách; thử prompt injection lấy dữ liệu khách khác: 0% rò rỉ (`docs/AI-AGENT.md`, câu D06–D08) |
| Lý do gợi ý | Không bao giờ nêu giới tính, tuổi, vùng làm lý do, kể cả khi mô hình dùng chúng |

---

## 5. Bảo mật theo từng lớp (3 phút)

| Lớp | Đã làm | Kiểm ở đâu |
|---|---|---|
| Danh tính | Người dùng IAM chỉ có khoá dài hạn để **assume role kèm MFA**: một mã MFA lấy TerraformAdmin 12 giờ, persona assume tiếp từ đó và tự làm mới mỗi giờ. Không ai làm việc trực tiếp bằng khoá dài hạn | `scripts/iam/assume-all.ps1` repo hạ tầng |
| Người dùng app | Một app công khai qua **Cognito** + MFA: nhóm `staff`, `data-platform`, `customer` quyết định chế độ và role IAM. Khoá tài khoản hay đổi nhóm có hiệu lực trong 5 phút. Thao tác ghi trên Workspace cần **đăng nhập lại** trong vài phút gần nhất. Mọi truy vấn, xuất danh sách, duyệt mô hình, thao tác AWS ghi nhật ký | Tab 1, 2, 2b; Giám sát → Nhật ký truy cập |
| Mạng | App: Security Group cổng 8501 **chỉ nhận từ CloudFront** (VPC origin). Grafana và Console chỉ nhận từ máy app; app chuyển tiếp sau đăng nhập, chỉ nhóm `data-platform`, gắn tên người dùng cho Grafana (auth proxy) và không chuyển cookie phiên sang. ClickHouse, Admin API Redpanda không mở cổng: muốn vào trực tiếp thì **SSM port forward**, không có SSH | Tab 3, 4 qua app; tab 4b qua SSM |
| Kafka | SASL/SCRAM-SHA-512, mỗi thành phần một user, ACL theo topic và tiền tố consumer group. Producer thẻ ghi sang topic AML bị chặn | `docs/STREAMING.md` mục 4 |
| Bí mật | Mật khẩu nguồn ở **Secrets Manager** (4 secret); mật khẩu Kafka sinh trên máy, nằm trên EBS. Không có trong repo, Terraform state hay S3 | |
| Mã hoá, S3 | SSE AES-256, chặn public access trên bucket lake và bucket kết quả Athena | |
| Chi phí như một lớp an toàn | Trần quét Athena theo workgroup; Neptune, streaming bật theo phiên | |

**Điểm yếu đã biết (nói nếu bị hỏi, đừng giấu):**
- Postgres core banking mở cổng 5432 ra Internet để Glue (chạy ngoài VPC) kết nối được. Đây là **đánh đổi chi phí**: đưa Glue vào VPC cần
  NAT khoảng 32 USD/tháng, vượt ngân sách. Đã giảm thiểu bằng chỉ cho kết nối SSL (`hostssl`), SCRAM, mật khẩu 48 ký tự tự sinh, user
  `etl_reader` chỉ đọc. Môi trường thật: đưa Glue vào VPC, đóng cổng.
- Kafka xác thực nhưng không mã hoá TLS: broker chỉ nghe trong VPC (và một IP quản trị).

---

## 6. Streaming: một topic, ba đường (11 phút)

### 6.0 Trước khi chiếu: chờ bao lâu, Grafana cần chú ý gì

**Chờ bao lâu** (tính từ lúc `streaming.sh start`; lần bật gần nhất 28-12 14:51Z = 21:51 giờ VN):

| Chỗ xem | Có số liệu mới sau | Đẹp để chiếu sau |
|---|---|---|
| Redpanda Console, Grafana panel "Tin cuối từ Kafka" | vài giây | ngay |
| `stg_stream.card_events` (version Iceberg), DynamoDB | 1–2 phút (lô 60 giây) | 5 phút (đủ 4–5 version để so) |
| landing `cards/authorizations` (kafka-sink) | 5 phút | 10 phút |
| Grafana "Gian lận thẻ — realtime" | vài giây | 30 phút với khung **Last 30 minutes / Last 1 hour**. Khung mặc định 3 giờ chỉ liền mạch sau 3 giờ chạy (lần này từ 17:51Z = 00:51 giờ VN), trước đó biểu đồ có khoảng trống lúc streaming tắt (ý 2 bên dưới) |
| Panel 2 giờ (`VELOCITY_2H`, Thẻ nguy cơ cao) | vài phút | 1–2 giờ |
| Grafana "Lake — micro-batch" | 15 phút (ClickHouse đọc lại Iceberg mỗi 15 phút) | 15 phút |

**Grafana cần chú ý** (đo lúc 15:54Z ngày 28-12, khoảng 1 giờ sau khi bật lại):

1. **Giờ trên Grafana là giờ VN, giờ trong SQL là UTC.** Dashboard để `timezone: browser`, nên trục thời gian và cột thời gian hiện theo máy chiếu (UTC+7). ClickHouse (`now()`), Athena và log Glue đều dùng UTC. Lúc so một giao dịch giữa Grafana và SQL editor thì cộng/trừ 7 giờ.
2. **Khoảng trống lúc streaming tắt.** Biểu đồ theo phút hoặc theo giờ để trống đoạn 27-12 16:10Z → 28-12 14:51Z, vì ClickHouse giữ 14 ngày nhưng giờ đó không có tin nào. Khung mặc định 3 giờ chỉ hết khoảng trống từ 17:51Z (00:51 giờ VN). Chiếu trước giờ đó thì chọn **Last 1 hour**. Nếu bị hỏi thì nói: "đây là lúc tôi tắt luồng để tiết kiệm; mở lại thì đọc tiếp từ offset, không mất tin".
3. **Ô đỏ không phải sự cố.**
   - **Cảnh báo 1 giờ:** cam từ 1, đỏ từ 50. Đo được 128 (`AMOUNT_SPIKE` 123, `VELOCITY_2H` 5), nên ô đỏ. Ngưỡng màu đặt cho vận hành, không phải cho mô phỏng.
   - **Dashboard Lake:** "Silver ghi lần cuối" đỏ (03-12, quá 1 ngày), "Chưa vào silver" đỏ (396.997 tin, ngưỡng 100.000). Bước landing → silver của thẻ tắt có chủ đích (mục 6.5). Nói luôn câu đó, đừng để khán giả tưởng hỏng.
4. **"Thẻ nguy cơ cao (2 giờ)" có thể ra 0.** Ô này chỉ đếm `high` / `critical`, tức thẻ dính từ 2 rule khác nhau trở lên. Lúc đo có 132 thẻ, đều `medium` (1 rule), nên ô xanh 0, còn bảng bên dưới vẫn có dòng. Muốn có thẻ `high` thì cần 1–2 giờ dữ liệu.
5. **Rule `NIGHT_HIGH_RISK` không bắn vào buổi tối VN.** Rule chỉ chạy 0–5 giờ **UTC**, tức 7–12 giờ sáng VN. Demo buổi chiều hay tối thì "Cảnh báo theo rule" chỉ có `AMOUNT_SPIKE` và `VELOCITY_2H`. Nói trước, đừng để bị hỏi "rule thứ ba đâu".
6. **"Baseline Gold … đến ngày 2027-02-18".** Ngày đó nằm trong tương lai: lịch sử thẻ mô phỏng (silver tới 2027-02-23) được simulator tua nhanh, còn luồng live chạy theo giờ thật. Nói: "baseline học từ lịch sử mô phỏng; rule chỉ dùng p50 / p90 từng thẻ, không phụ thuộc ngày".
7. **"Tin cuối từ Kafka":** xanh dưới 30 giây, cam từ 30, đỏ từ 120. Đo được 2 giây, `dong_ho_lech` 0 (đồng hồ simulator khớp máy). Ô này đỏ là luồng có chuyện thật: xem `streaming.sh status`.
8. **"Lô landing cuối" trên dashboard Lake có thể tới 15–20 phút.** Ô đọc view `lake.v_lake_health`, mà view này chỉ làm mới 15 phút một lần (`lake_refreshed_at`). kafka-sink vẫn ghi đều 5 phút một lô. Đo lúc 15:54Z: lô cuối 15:44, refresh 15:50, ô báo 595 giây. Ô chuyển cam từ 900 giây; nếu cam thì xem "Lake refresh" trước khi kết luận.
9. **Consumer lag chỉ có 2 group:** `fingraph-rt-clickhouse` (lag 6) và `fingraph-src-stream-iceberg` (lag 42, về gần 0 mỗi phút). kafka-sink **không** commit offset vào Redpanda (`assign()` + mốc ở DynamoDB, xem T1 bên kịch bản nguồn), nên không có group cho nó trên Grafana hay Console. "Lần đo lag cuối" đỏ từ 180 giây.
10. **Explore dùng user chỉ đọc, giới hạn 30 giây và 256 MB.** Bảng `rt.card_events` có hơn 200 nghìn dòng, và nhiều panel dùng `FINAL` (khử trùng lúc đọc). Gõ câu tay trong Explore thì luôn lọc thời gian (`WHERE event_ts > now() - INTERVAL 1 HOUR`) và có `LIMIT`. Bỏ lọc dễ bị cắt ở 30 giây ngay trên màn chiếu.
11. **Refresh 5 giây làm bảng nhảy.** Lúc chỉ vào một dòng của "Live feed cảnh báo" thì bấm tạm dừng refresh (góc phải trên, chọn **Off**), nói xong bật lại.

### 6.1 Bức tranh (nói)

```
simulators.cards.stream ─SASL─► Redpanda topic card.authorizations (3 partition)
   (≈270 giao dịch/phút)              │
         ┌────────────────────────────┴──────────────────────────────┐
         ▼ group fingraph-rt-clickhouse                              ▼ kafka-sink (mốc ở DynamoDB)
  LUỒNG NÓNG (giây)                                          LUỒNG LAKE (phút)
  ClickHouse Kafka engine → rt.card_events                   kafka-sink mỗi 5 phút → landing/ + manifest
  → 3 rule (MV) → rt.card_alerts                             → Lambda trigger → Glue slv → silver_cards (Iceberg)
  → Grafana "Gian lận thẻ — realtime" (refresh 5 s)          → gold: baseline từng thẻ, đánh giá rule
                                     ▲                                  │
                                     └── baseline từ gold, nạp mỗi giờ ─┘
  Grafana "Lake — giao dịch thẻ theo micro-batch": ClickHouse đọc thẳng Iceberg, đối soát Kafka ↔ lake

  ĐƯỜNG THỨ BA (26-12), group fingraph-src-stream-iceberg:
  stream-iceberg (lô 60 giây) → stg_stream.card_events (Iceberg, chỉ append, giữ 7 ngày, có offset Kafka)
  → stream-dynamo (mỗi phút) → DynamoDB: trạng thái từng giao dịch, hồ sơ hành vi từng thẻ (1 giờ / 24 giờ)
```

**Nói:** "Kafka là điểm rẽ nhánh. Hai consumer group đọc cùng một topic, mỗi group giữ offset riêng: dừng luồng này không ảnh hưởng luồng
kia. Luồng nóng để phát hiện tức thời, luồng lake để lưu đầy đủ và phân tích. Hai luồng nối với nhau: gold tính baseline hành vi từng thẻ,
ClickHouse dùng baseline đó làm ngưỡng rule. Đường thứ ba cho tra cứu tức thời theo khoá: commit Iceberg trước, offset Kafka sau, nên máy
chết giữa chừng không mất cũng không ghi đôi; ghi DynamoDB idempotent theo khoá."

### 6.2 Redpanda Console (tab 4, mở qua app)

| # | Làm | Kỳ vọng | Nói |
|---|---|---|---|
| S1 | Topics → `card.authorizations` → Messages | Tin mới liên tục ở 3 partition. Mở một tin: `cc_num` **đã che** (`416901******5131`), `card_token`, merchant, số tiền; có họ tên, địa chỉ chủ thẻ như bản tin thật | "Số thẻ đầy đủ không bao giờ xuống Kafka (PCI DSS): producer che từ đầu, `card_token` là khoá nối. Họ tên thì có trong tin, nên mới cần các lớp bảo vệ phía sau: ClickHouse không nhận cột đó, Lake Formation ẩn với phân tích. Key là `card_token`: giao dịch của một thẻ luôn vào cùng partition, giữ thứ tự" |
| S2 | Consumer Groups | `fingraph-rt-clickhouse` lag ≈ 0; `fingraph-src-stream-iceberg` lag vài chục, về gần 0 mỗi phút. kafka-sink không có group (mốc ở DynamoDB, mục 6.0 ý 9) | "Ba nhịp khác nhau trên cùng dữ liệu: đọc ngay, gom lô 1 phút, gom lô 5 phút. Mỗi đường giữ offset riêng: hai đường trong Redpanda, kafka-sink trong DynamoDB" |
| S3 | (nói) Console đăng nhập Kafka bằng user `fingraph-console` chỉ đọc | | "Kể cả công cụ xem cũng không ghi được" |

### 6.3 Grafana qua app, nguồn ClickHouse (tab 3)

| # | Làm | Kỳ vọng | Nói |
|---|---|---|---|
| G0 | Workspace › Streaming → "Grafana: gian lận realtime" | Grafana mở thẳng dashboard, góc trên ghi tên tài khoản NT, không có trang đăng nhập | "Grafana không mở ra Internet. App chuyển tiếp sau khi tôi đăng nhập và báo cho Grafana tôi là ai. Tài khoản nhân viên mở link này thì bị từ chối" |
| G0b | Connections → Data sources → **ClickHouse realtime** | User `grafana`, database mặc định `rt`, không sửa được (`editable: false`) | "Grafana nói chuyện với ClickHouse bằng user chỉ đọc, giới hạn 256 MB và 30 giây mỗi truy vấn" |
| G0c | Explore → ClickHouse realtime → chạy `SELECT rule, severity, count() FROM rt.card_alerts WHERE created_at > now() - INTERVAL 1 HOUR GROUP BY 1, 2` | Bảng số cảnh báo theo rule | "Đây chính là ClickHouse: Grafana Explore làm giao diện SQL" |

ClickHouse không có trang web riêng mở ra ngoài: user `default` chỉ dùng được từ trong container, user `grafana` chỉ đọc. Giao diện gốc
`/play` của ClickHouse chỉ mở qua SSM port forward (tab 4b, mục 0).

### 6.4 Dashboard "Gian lận thẻ — realtime" (luồng nóng)

Thư mục FinGraph. Mặc định 3 giờ gần nhất, refresh 5 giây.

| Hàng | Panel | Insight để nói |
|---|---|---|
| 1 | **Giao dịch / phút**, Số tiền 1 giờ, Cảnh báo 1 giờ, Thẻ nguy cơ cao | Đo 27-12 11:20 giờ VN: khoảng 30 giao dịch/phút (13-12 là 270, nhịp simulator đổi theo giờ); 81.810 thẻ trong 14 ngày ClickHouse giữ |
| 1 | **Tin cuối từ Kafka** | Vài giây: đường ống khoẻ. Trên 2 phút là producer, Redpanda hoặc consumer có vấn đề: tự giám sát chính mình |
| 1 | **Baseline Gold** | Số thẻ có baseline và ngày dữ liệu: rule dùng ngưỡng **riêng từng thẻ** do gold tính, không phải một ngưỡng chung |
| 2 | Giao dịch và số tiền theo phút; Cảnh báo theo rule (5 phút) | Nhịp ổn định; cảnh báo chia theo rule |
| 3 | **Live feed cảnh báo** | Mỗi dòng: mức, rule, thẻ đã che, số tiền, **lý do** (ví dụ "số tiền vượt 2,5 × p90 của thẻ"), **trễ phát hiện** vài giây |
| 3 | Thẻ nguy cơ cao (2 giờ) | Thẻ dính ≥ 2 rule khác nhau: high; cả 3: critical |
| 4 | Live feed giao dịch; Bản đồ merchant có cảnh báo | Giao dịch kèm rule đã dính; cảnh báo theo vị trí |
| 5 | Số tiền theo nhóm merchant; **Hiệu quả từng rule** | Số cảnh báo, số thẻ, tỉ lệ cảnh báo / giao dịch, trễ trung vị của từng rule |

**Ba rule:**

| Rule | Bắn khi | Trễ |
|---|---|---|
| `AMOUNT_SPIKE` | Số tiền > max(2,5 × p90 của chính thẻ đó, 100) | ≈ 2 giây |
| `NIGHT_HIGH_RISK` | 0–5 giờ UTC, nhóm mua online / tạp hoá, số tiền > p90 của nhóm | ≈ 2 giây |
| `VELOCITY_2H` | Giao dịch thứ 4 trở lên của một thẻ trong 2 giờ | ≤ 1 phút |

**Lưu ý trung thực về giờ demo.** Simulator chỉ phát đợt gian lận lúc 0–3 giờ UTC, tức **7–10 giờ sáng giờ Việt Nam**. Buổi tối,
dashboard chủ yếu có cảnh báo `AMOUNT_SPIKE` mức medium (đo 21:07: 27 cảnh báo trong 10 phút, chưa có thẻ high/critical). Nói thẳng:
"Đây là báo động trên giao dịch thường, chính là lý do một rule đơn lẻ báo nhầm nhiều. Hiệu quả thật phải đo trên nhãn."

Rồi chuyển sang **tab 1 (NV) → Rủi ro → Gian lận thẻ**: backtest ba rule trên lịch sử silver so với nhãn chargeback (đến trễ 20 ngày).
Kết hợp hai rule: precision 0,97, recall 0,995. Nói rõ dữ liệu và nhãn là **mô phỏng**.

### 6.5 Dashboard "Lake — giao dịch thẻ theo micro-batch" (luồng lake)

Mặc định 30 ngày, refresh 1 phút. ClickHouse đọc **thẳng file Iceberg** trên S3, không qua Athena, không tốn phí quét.

| Panel | Số đo 21:07 | Insight để nói |
|---|---|---|
| Lô landing cuối | 228 giây trước | kafka-sink ghi lô mỗi 5 phút |
| Landing | 1.091 lô, 785.975 tin | Mọi tin qua Kafka đều có bản thô trong lake |
| Silver ghi lần cuối / Dòng trong silver | 03-12; 733.744 dòng | |
| **Chưa vào silver** | 52.231 tin (đo 13-12; hôm nay nhiều hơn) | Bước landing → silver cho thẻ **đang tắt có chủ đích**: bật 24/7 thì Glue chạy 288 lần/ngày, khoảng 8,6 USD/ngày. Chạy bù theo lô bằng `scripts/backfill.py` (mục 7.2). Watchdog đã email báo tồn đọng này |
| Đối soát theo giờ: Kafka và silver | Hai đường trùng nhau ở các giờ đã xử lý | "Không tin lake đủ, mà đo: đếm `trans_num` khác nhau ở hai bên theo từng giờ" |
| Silver: giao dịch theo giờ và bản trùng | `ban_trung` | Kafka giao ít nhất một lần, nên có thể trùng; silver khử trùng theo khoá |

**Demo trực tiếp (tuỳ chọn, khoảng 3 phút):** đẩy một lô vào silver ngay trước khán giả.

```powershell
# Lấy manifest mới nhất của hôm nay rồi kích silver cho đúng lô đó
$m = aws s3api list-objects-v2 --profile fingraph-mcp --bucket fingraph-lakehouse-dev-439024108643 `
  --prefix "landing/_manifests/cards/authorizations/ingest_date=$((Get-Date).ToUniversalTime().ToString('yyyy-MM-dd'))/" --query "Contents[-1].Key" --output text
"{`"job_id`":`"slv.cards_authorization`",`"manifest`":`"$m`"}" | Set-Content $env:TEMP\slv.json -Encoding ascii
aws lambda invoke --profile fingraph-mcp --function-name fingraph-dev-trigger --cli-binary-format raw-in-base64-out `
  --payload file://$env:TEMP/slv.json $env:TEMP\slv-out.json; Get-Content $env:TEMP\slv-out.json
```

Khoảng 2–3 phút sau, Step Functions có lần chạy `slv-cards_authorization-…` SUCCEEDED. Trên Grafana, "Silver ghi lần cuối" đổi sang hôm nay
sau lần làm mới kế tiếp (tối đa 15 phút). Muốn thấy ngay thì nói "dashboard đọc lại Iceberg mỗi 15 phút" và quay lại sau phần Q&A.

**Không** chạy theo `data_date` cho ngày đã có: writer `append` sẽ ghi trùng. Theo manifest thì an toàn: trigger claim từng manifest, gọi
lại không chạy trùng.

### 6.6 Job streaming trên Workspace (2 phút)

Cửa sổ NT, Workspace › **Streaming**. Đầu trang: bật / tắt cả cụm, ba nút công cụ (Grafana, Console, ClickHouse SQL). Bên dưới là
danh sách **job streaming**, mỗi job một trang như job batch:

| Job | Là gì | Điều khiển được |
|---|---|---|
| `cards_producer` | Simulator phát giao dịch thẻ | Dừng / Chạy / Khởi động lại |
| `kafka_sink` | Lô 5 phút vào landing (timer) | Tạm dừng / Tiếp tục |
| `card_events_iceberg` | Kafka → `stg_stream.card_events` (service) | Dừng / Chạy / Khởi động lại; **lùi offset** theo thời điểm |
| `card_profile_dynamo` | Staging → DynamoDB (timer mỗi phút) | Tạm dừng / Tiếp tục; checkpoint `ingested_at` |
| `clickhouse_ingest` | ClickHouse đọc Kafka (materialized view) | Dừng / Chạy; lùi offset group `fingraph-rt-clickhouse` |

| # | Làm | Kỳ vọng | Nói |
|---|---|---|---|
| ST1 | Mở `card_events_iceberg` | Trạng thái unit, lag từng partition, các lần chạy 10 phút một lần | "Job streaming cũng có lần chạy, log, checkpoint như job batch" |
| ST2 | Phần **Config & YAML** | File `streaming_etl/jobs/card_events_iceberg.yml`: topic, group, lô 60 giây / 5.000 bản ghi, giữ 7 ngày | "Cấu hình streaming cũng là YAML qua CI. Sửa nóng thì có hiệu lực sau khi bấm Khởi động lại" |
| ST3 | Phần **Lùi offset** (chỉ chỉ, không bấm) | Chọn thời điểm hoặc offset từng partition | "Có sự cố thì kéo lại 10 phút dữ liệu: staging nhận bản trùng, nhưng DynamoDB ghi theo khoá nên số giao dịch không đổi" |

Các nút ở đây cũng cần đăng nhập lại và ghi tên người bấm. Nút bị mờ khi không hợp trạng thái (ví dụ checkpoint của job đang có lịch).

**Dự phòng phần 6:** biểu đồ trống thì xem Workspace › Streaming (bảng tình trạng) hoặc chạy `streaming.sh status` qua SSM
(`docs/STREAMING.md` mục 6.2). Link Grafana / Console qua app lỗi thì dùng port forward ở mục 0.


### 6.7 Version của bảng Iceberg streaming `stg_stream.card_events` (3 phút)

Cửa sổ NT, Dữ liệu › SQL (engine Athena).

Mỗi lô 60 giây của `stream-iceberg` là một commit, tức một version (snapshot) của `stg_stream.card_events`. Job bảo trì ban đêm thêm một version `replace` (gộp file) và xoá version cũ hơn 1 ngày (giữ ít nhất 60). Các câu dưới chạy trong SQL editor của app (engine Athena), bộ lọc SQL coi là câu đọc. Số đo lúc 14:55–14:59Z ngày 28-12, khoảng 5 phút sau khi bật lại streaming.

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

## 7. Vận hành, cảnh báo, backup, backfill (4 phút)

### 7.1 Giám sát và cảnh báo email (2 phút)

| Phương án | Chiếu |
|---|---|
| Cách 1. Tab 2 (NT) → **Giám sát** (chỉ có ở nhóm `data-platform`) | Tab Tổng quan, Bảng xếp hạng job, Streaming, Chi phí, Bảng & Spark (bảng `ops.job_run`, `ops.cost_daily`, `ops.spark_usage`, `ops.table_health`), chi phí so với ngân sách |
| Cách 2. **Hộp thư Gmail**: thư `[FinGraph dev] 1 canh bao: slv.cards_authorization` gửi lúc 12:29 | Cảnh báo **backlog**: manifest landing chưa vào silver, kèm dòng "Xử lý" chỉ lệnh chạy bù |
| Cách 3. Không có quyền / trang lỗi | Glue → Job runs của `ops-spark` + Grafana dashboard Lake |

Nói:
- Bốn nguồn cảnh báo cùng đổ về một SNS `fingraph-dev-alerts`, rồi gửi email:
  - Glue job lỗi.
  - Step Functions lỗi.
  - Sự kiện kích job bị rơi (Lambda on_failure).
  - **Watchdog dữ liệu**, 15 phút/lần.
- Watchdog đọc nhật ký job nên thấy cả những lỗi **không nằm ở Glue**:
  - kafka-sink chạy trên EC2 bị lỗi;
  - job treo;
  - dữ liệu quá hạn tươi;
  - producer chết;
  - **silver tồn đọng manifest**.

  Mỗi lượt gom thành một email; cảnh báo kéo dài nhắc lại sau 24 giờ, khi hết lỗi có thư "đã hồi phục". 08:00 sáng có thư tóm tắt ngày.
- Chuyện thật lúc dựng máy: máy Kafka mới lên, kafka-sink lỗi `No module named boto3` (hai tiến trình cùng tạo venv). Nhật ký ghi `FAILED`, và watchdog bắt được loại lỗi này: quét thử 60 ngày, nó tìm ra cả lỗi Kafka timeout cũ ngày 18-11.

Demo trực tiếp (tuỳ chọn, 30 giây):

```powershell
aws lambda invoke --profile fingraph-mcp --function-name fingraph-dev-data-watchdog $env:TEMP\wd.json; Get-Content $env:TEMP\wd.json
# {"jobs": 73, "findings": ..., "errors": []}
```

### 7.2 Backup và backfill (2 phút)

Nói (chi tiết: `ha-tang/BACKUP-BACKFILL.md`):
- **Review backup ngày 19-12 thấy ba lỗ, đã vá:**
  - Landing từng tự xoá sau 30 ngày → giờ chuyển Glacier IR, giữ 400 ngày.
  - Bucket không có versioning → bật, bản cũ giữ 14 ngày.
  - Bảng checkpoint không có PITR, ổ Postgres nguồn không có snapshot → bật PITR, snapshot ổ hằng ngày.
- **Snapshot Iceberg không phải backup**: nó không chống xoá nhầm S3 hay `DROP TABLE PURGE`. Versioning S3 che phần đó.
- **Backfill**: landing là nguồn để phát lại. Silver phát lại theo **đúng thứ tự** manifest. Dữ liệu đến muộn làm SCD2 từ chối, nên phải dựng lại từ ngày đó (`--rebuild`). Gold, pretrain và onto chỉ cần chạy lại vì mỗi lần đều dựng lại toàn bộ.

Demo trực tiếp (chỉ đọc, 30 giây, từ repo ETL):

```powershell
python scripts\backfill.py plan --entry cards_authorization --from 2026-12-01 --by-day --profile fg-de-mcp
```

Chỉ vào ba dòng:
- "N/M manifest se chay".
- "so lan Glue silver": gộp theo ngày, 43 lần còn 14.
- "gop theo ngay": ngày đã có manifest vào silver thì **không gộp**, vì gộp sẽ ghi trùng.

**Không** chạy `run` trên màn chiếu: tốn Glue và mất nhiều phút.

---

## 8. Câu hỏi hay gặp (phần lakehouse)

| Câu hỏi | Trả lời ngắn |
|---|---|
| Vì sao cần landing trước silver? | Giữ bản thô bất biến để chạy lại silver khi đổi logic; manifest bảo đảm đọc đúng lô |
| Chạy lại có bị trùng không? | Trigger claim theo manifest; lease trong Step Functions; silver ghi theo khoá `ds_key` + `ds_hash` |
| CDC làm thế nào? | `cdc1`: theo mốc lưu ở DynamoDB; `cdc5`: ảnh chụp toàn phần, silver so ảnh để sinh I/U/D, lịch sử SCD2/SCD4a |
| Vì sao Iceberg, không Parquet thường? | ACID, đổi schema an toàn, time travel để tái lập mô hình, xoá dòng được (quyền được lãng quên) |
| Vì sao không MSK hay Glue Streaming? | Một máy t3.medium spot chạy Redpanda + ClickHouse + Grafana khoảng 12 USD/tháng; MSK nhỏ nhất đã gấp nhiều lần |
| Vì sao ClickHouse cho realtime, không Athena? | Athena tính theo lần quét, trễ vài giây mỗi câu, Grafana refresh 5 giây thì đắt và chậm. ClickHouse consume Kafka liên tục, rule là materialized view |
| ClickHouse đọc S3 có vượt Lake Formation không? | Có: nó dùng role EC2, chỉ được 2 prefix. Vì vậy SQL chỉ chọn cột không PII và PII không bao giờ vào ClickHouse |
| Precision/recall đo sao khi nhãn đến trễ 20 ngày? | Không đo trên ClickHouse (chỉ giữ 14 ngày). Chạy lại đúng 3 rule trên lịch sử silver với baseline đúng thời điểm, so với chargeback |
| Postgres mở ra Internet? | Mục 5: đánh đổi chi phí, có giảm thiểu, môi trường thật sẽ đóng |
| Quản trị hạ tầng có đọc được dữ liệu khách không? | Không: `lf-check.py` kiểm đúng trường hợp này |
| Dữ liệu đến muộn xử lý sao? | Lấy nguồn có lookback chồng lấn + khử trùng theo key. SCD2 **từ chối** lô cũ hơn lịch sử đã có (không viết lại lịch sử ngầm), rồi backfill `--rebuild` từ ngày đó theo thứ tự. Gold dựng lại toàn bộ nên tự nhận |
| Nguồn đổi schema thì sao? | Landing không áp schema nên không gãy. Silver tự `ADD COLUMNS` khi entry thêm cột, lệch kiểu thì dừng; `try_cast` + ngưỡng lỗi ép kiểu chặn kiểu đổi ngầm. Chưa làm: so cột manifest để cảnh báo cột lạ |
| Lùi offset Kafka có làm đếm đôi không? | Staging Iceberg chỉ append nên nhận bản trùng; DynamoDB ghi theo `trans_num` và hồ sơ thẻ khử trùng trước khi đếm; ClickHouse dùng ReplacingMergeTree. Checkpoint batch lùi thì silver khử trùng theo khoá |
| Data engineer sửa cấu hình trên app có vượt CI không? | Hotfix lưu riêng ở DynamoDB kèm sha của bản `main` nó dựa vào; `main` đổi thì hotfix tự hết hiệu lực. Mọi lần sửa ghi tên người sửa |
| Hỏng thì mất bao nhiêu dữ liệu? | Ghi sai qua Iceberg: 0, rollback snapshot. Xoá nhầm S3: 0 nếu phát hiện trong 14 ngày. Mất ổ máy nguồn: tối đa 24 giờ. Mất region: chưa che (ngoài phạm vi dev) |

---

## 9. Sau phần lakehouse

Chuyển sang ontology, KG, AI agent và hệ gợi ý: [KICH-BAN-DEMO.md](KICH-BAN-DEMO.md) mục 4 (gợi ý) và 5 (trợ lý AI).

Tắt sau demo:
- Streaming: Workspace › Streaming → nút tắt, hoặc `streaming.sh stop` trên máy Kafka.
- Neptune: `.\scripts\neptune-session.ps1 -Action stop -Profile fingraph-mcp`. Nạp lại 27-12.
- App: `.\scripts\portal.ps1 stop -Profile fingraph-mcp`.
- Port forward ClickHouse (tab 4b): đóng cửa sổ terminal đó.
