# Phân tích và thiết kế hệ thống: ứng dụng web FinGraph

Bản ngày 26/12/2026, đối chiếu với code ở repo ETL, nhánh `main` commit `dcf0427` (sau các PR #64 đến #70).
Tài liệu mô tả ứng dụng web nằm ở `apps/web` (FastAPI + React), chạy trên máy portal EC2 sau CloudFront.

Tài liệu liên quan: `WORKSPACE-APP.md` (hướng dẫn dùng Workspace), `ARCHITECTURE-ROLES.md` (vai trò AWS),
`MLOPS.md` (vòng đời mô hình), `KIEM-THU-APP.md` (kiểm thử), `ha-tang/SETUP-LOG.md` (lịch sử triển khai).

## Mục lục

1. Mục đích và phạm vi
2. Tác nhân
3. Kiến trúc tổng thể
4. Xác thực, phân quyền và phiên AWS
5. Sơ đồ use case
6. Danh mục use case
7. Đặc tả các use case chính
8. Chi tiết từng trang và tính năng
9. Thiết kế dữ liệu
10. Yêu cầu phi chức năng
11. Giới hạn hiện tại và hướng phát triển

---

## 1. Mục đích và phạm vi

Ứng dụng web là cửa vào duy nhất của hệ thống lakehouse FinGraph cho ba nhóm người dùng:

- **Nhân viên ngân hàng** (RM, marketing, tuân thủ) dùng kết quả: gợi ý sản phẩm cho từng khách, chiến dịch,
  cảnh báo rửa tiền, trùng tên cấm vận, gian lận thẻ, trợ lý AI.
- **Nhóm nền tảng dữ liệu** (data-platform) vận hành hệ thống: job ETL, cấu hình entry, streaming, giám sát,
  chi phí, truy vấn và sửa dữ liệu trong lake, duyệt mô hình.
- **Khách hàng** (chế độ demo kênh số) xem tài khoản của mình và ưu đãi được chào.

Ngoài phạm vi tài liệu này: các job ETL (sourcing, silver, transform), hạ tầng Terraform, mô hình gợi ý.
Tài liệu chỉ mô tả chúng ở mức app gọi tới.

## 2. Tác nhân

| Tác nhân | Nhóm Cognito | Mô tả | Đường vào |
|---|---|---|---|
| Khách hàng | `customer` | Xem tài khoản và ưu đãi của chính mình. Không thấy xác suất, mã mô hình, lý do nội bộ | Kênh số (demo) |
| Nhân viên | `staff` | Dùng các trang nghiệp vụ và trang Dữ liệu ở chế độ đọc. AWS chạy bằng role analyst: cột cá nhân (PII) bị Lake Formation che | Khách hàng, Marketing, Rủi ro, Dữ liệu |
| Nhóm nền tảng | `data-platform` | Mọi quyền của nhân viên, thêm Workspace, Giám sát, Báo cáo, SQL ghi, duyệt mô hình. AWS chạy bằng role data-engineer, cắt theo việc | Toàn bộ |
| Nhóm nền tảng khi thao tác | `data-platform` + step-up | Như trên, đã đăng nhập lại (mật khẩu + TOTP) trong 15 phút gần nhất. Bắt buộc cho mọi thao tác ghi | Nút có hộp xác nhận |
| Hệ thống (tác nhân phụ) | không có | Lịch EventBridge, Lambda trigger, Step Functions, watchdog, CI deploy. Không đăng nhập app nhưng app đọc và kích chúng | không có |

Một người có nhiều nhóm thì lấy nhóm cao nhất: `data-platform` > `staff` > `customer`.

## 3. Kiến trúc tổng thể

```mermaid
flowchart LR
  U[Trình duyệt] -->|HTTPS| CF[CloudFront<br/>cắt request ở 60 giây]
  CF --> EC2[Máy portal EC2<br/>container: uvicorn FastAPI<br/>+ React build]
  EC2 -->|OIDC + PKCE| COG[Cognito<br/>User Pool]
  EC2 -->|assume role + session policy| STS[STS]
  STS --> AN[Role analyst<br/>nhân viên]
  STS --> DE[Role data-engineer<br/>nhóm nền tảng]
  AN & DE --> ATH[Athena<br/>Iceberg trên S3<br/>Lake Formation]
  DE --> DDB[DynamoDB<br/>job_config, job_log]
  DE --> GLUE[Glue / Step Functions<br/>Lambda trigger]
  DE --> SSM[SSM]
  SSM --> KAFKA[Máy Kafka EC2<br/>Redpanda, ClickHouse,<br/>Grafana, Postgres]
  EC2 -->|proxy /grafana, /kafka-console| KAFKA
  EC2 --> BR[Bedrock<br/>trợ lý AI]
  EC2 --> RECO[Reco API<br/>Lambda + DynamoDB]
  EC2 --> CW[CloudWatch Logs<br/>dòng audit]
```

**Thành phần trong app:**

| Lớp | File | Vai trò |
|---|---|---|
| Điểm vào HTTP | `apps/web/main.py` | Định nghĩa route, kiểm quyền (dependency `User` / `Platform` / `Operator` / `Customer` / `Approver`), cache, audit |
| Đăng nhập | `apps/web/login.py`, `apps/portal/auth.py` | OIDC Cognito, cookie phiên, nhóm, step-up |
| Nghiệp vụ | `apps/web/service.py`, `risk.py`, `santander.py`, `assistant.py`, `mlops.py` | Truy vấn Athena dưới role persona, gợi ý, rủi ro, trợ lý, vòng đời mô hình |
| Nền tảng | `apps/web/platform.py`, `workspace.py`, `monitor.py` | Danh mục dữ liệu, phiên AWS theo việc, job, streaming, giám sát, chi phí |
| Tính năng nền tảng 12-26 | `sqlguard.py`, `entries.py`, `lineage.py`, `backfill.py`, `reports.py` | Chặn SQL ghi nguy hiểm, hotfix entry YAML, dòng dữ liệu, backfill, trung tâm báo cáo |
| Proxy | `apps/web/proxy.py` | Grafana (auth proxy, gắn tên người dùng), Redpanda Console |
| Giao diện | `apps/web/ui/src` | React 19 + React Query; mỗi trang tải lười (lazy) |

**Nguyên tắc thiết kế:**

1. App không giữ khoá AWS dài hạn. Mọi lời gọi đi bằng instance role của máy portal, assume sang role persona,
   kèm session policy chỉ đủ cho việc đang làm.
2. Quyền dữ liệu do Lake Formation quyết (cột PII che ở tầng lake). App không tự lọc cột.
3. Thao tác ghi luôn cần step-up, ghi audit, và gắn tên người làm vào CloudTrail (SourceIdentity).
4. Một nguồn hỏng chỉ làm trống khối của nó (`_safe`), không làm hỏng cả trang.
5. Main là nguồn sự thật cho cấu hình. Thao tác tay trên app (hotfix, tạm dừng) đều hiện cờ cho tới khi được đưa về main.

## 4. Xác thực, phân quyền và phiên AWS

### 4.1 Luồng đăng nhập

```mermaid
sequenceDiagram
  participant B as Trình duyệt
  participant A as App (FastAPI)
  participant C as Cognito
  B->>A: GET /auth/login?next=/jobs
  A->>B: 302 tới Cognito (PKCE code_challenge, state)
  B->>C: Đăng nhập: mật khẩu + TOTP
  C->>B: 302 /oauth2callback?code=...
  B->>A: /oauth2callback
  A->>C: Đổi code lấy token (code_verifier)
  A->>A: Đọc nhóm từ id_token, ghi phiên vào cookie __Host-fingraph<br/>(ký, HttpOnly, Secure, SameSite=Lax, 12 giờ)<br/>signed_in_at = bây giờ
  A->>B: 302 tới next
  Note over A: Mỗi 5 phút kiểm lại người dùng trên Cognito<br/>(bị khoá / đổi nhóm thì phiên hết hiệu lực)
```

- **Chống CSRF:** mọi request API phải có header `x-fingraph`, header mà trình duyệt không tự gửi khi bị trang khác lừa.
- **CSP:** `default-src 'self'`, cấm nhúng iframe (`frame-ancestors 'none'`), không tải script ngoài.
- **Step-up:** thao tác ghi kiểm `signed_in_at` còn trong 15 phút (`FINGRAPH_STEPUP_MINUTES`). Quá hạn thì trả 403
  `stepup`, giao diện mời đăng nhập lại rồi quay về đúng trang.

### 4.2 Bảng quyền theo route

| Dependency | Ai qua được | Dùng cho |
|---|---|---|
| `Me` | Mọi người đã đăng nhập | `/api/me` |
| `User` | staff, data-platform | Trang nghiệp vụ, trang Dữ liệu |
| `Customer` | customer | `/api/my/*` |
| `Platform` | data-platform | Giám sát, Workspace (đọc), Báo cáo, dòng dữ liệu |
| `Operator` | data-platform + step-up 15 phút | Mọi thao tác ghi: chạy / dừng job, tạm dừng lịch, hotfix entry, backfill, streaming, SQL ghi, đo CPU, link Console |
| `Approver` | data-platform (người được duyệt) | Duyệt mô hình champion, quay về bản cũ |

### 4.3 Phiên AWS theo việc

Máy chủ assume role `DE_ROLE_ARN` (hoặc role analyst cho nhân viên) kèm **session policy**. Quyền thực tế là
giao của quyền role và session policy, nên app chỉ làm được đúng việc đang làm dù role rộng hơn.

| Khoá phiên | Session policy | Thời hạn | SourceIdentity | Dùng cho |
|---|---|---|---|---|
| `ws-read` | `read_policy`: Glue / Step Functions đọc, DynamoDB đọc bảng job, CloudWatch Logs Glue, SSM đọc kết quả lệnh | 50 phút | không có | Workspace, Giám sát |
| `ws-op:<user>` | `operator_policy`: thêm Lambda trigger, Glue start/stop, DynamoDB `UpdateItem` chỉ các cột tạm dừng (`dynamodb:Attributes`), SSM `SendCommand` | 15 phút | tên người dùng | Thao tác job, streaming, đo CPU |
| `ws-cfg:<user>` | `config_policy`: `UpdateItem` bảng `*-job-config`, chỉ các cột cấu hình + dấu hotfix | 15 phút | tên người dùng | Hotfix entry |
| `ws-sql:<user>` | `sql_write_policy`: Athena workgroup data-engineer, Glue tạo / sửa / xoá bảng, S3 lake ghi / xoá, `lakeformation:GetDataAccess` | 15 phút | tên người dùng | SQL chế độ Ghi |
| `ws-bf-read` / `ws-bf:<user>` | Đọc manifest landing + TRIG#; khi chạy: thêm Lambda trigger, `glue:GetTable`, ghi `_ops/backfill/` | 50 / 15 phút | tên người dùng khi chạy | Backfill |
| `ws-reports` | Đọc 4 prefix `_ops/...` của báo cáo | 50 phút | không có | Báo cáo |
| console | Chỉ xem, 1 giờ | 1 giờ | tên người dùng | Link AWS Console |
| persona đọc | `READONLY_POLICY` + `lakeformation:ListPermissions` | 50 phút | không có | Trang Dữ liệu chế độ Đọc |

Role data-engineer là **read-only admin** của Lake Formation (12-26). Nó xem được mọi grant để trang chi tiết bảng
hiện "cột bị che với vai trò nào", nhưng không cấp hay thu được quyền.

**Phiên người dùng và phiên AWS độc lập nhau:** app không dùng credential MFA 12 giờ của người quản trị. Hết phiên
của ai thì chỉ người đó phải đăng nhập lại; app vẫn chạy bằng instance role.

## 5. Sơ đồ use case

```mermaid
flowchart LR
  KH([Khách hàng])
  NV([Nhân viên])
  DP([Nhóm nền tảng])
  HT([Hệ thống:<br/>lịch, trigger, CI])

  subgraph Khach["Kênh số"]
    UC01[UC-01 Xem tài khoản]
    UC02[UC-02 Xem / phản hồi ưu đãi]
  end
  subgraph NghiepVu["Nghiệp vụ"]
    UC03[UC-03 Tìm khách, xem hồ sơ 360]
    UC04[UC-04 Xem gợi ý + phản hồi]
    UC05[UC-05 Lập chiến dịch, xuất CSV]
    UC06[UC-06 Hỏi trợ lý AI]
    UC07[UC-07 Xem tổng quan tuân thủ]
    UC08[UC-08 Điều tra cảnh báo rửa tiền]
    UC09[UC-09 Rà trùng tên cấm vận]
    UC10[UC-10 Xem gian lận thẻ]
    UC11[UC-11 Duyệt danh mục, truy vấn SQL đọc]
  end
  subgraph NenTang["Nền tảng dữ liệu"]
    UC12[UC-12 Giám sát hệ thống]
    UC13[UC-13 Chạy / dừng / tạm dừng job]
    UC14[UC-14 Hotfix entry YAML, đồng bộ lại từ main]
    UC15[UC-15 Bật / tắt streaming]
    UC16[UC-16 SQL ghi có chặn]
    UC17[UC-17 Xem chi tiết bảng + dòng dữ liệu]
    UC18[UC-18 Backfill silver]
    UC19[UC-19 Xem chi phí, đo CPU streaming]
    UC20[UC-20 Duyệt / quay về mô hình]
    UC21[UC-21 Xem báo cáo]
    UC22[UC-22 Mở Grafana / Console / AWS Console]
    UC23[UC-23 Xem nhật ký truy cập]
  end

  KH --- UC01 & UC02
  NV --- UC03 & UC04 & UC05 & UC06 & UC07 & UC08 & UC09 & UC10 & UC11
  DP --- UC11 & UC12 & UC13 & UC14 & UC15 & UC16 & UC17 & UC18 & UC19 & UC20 & UC21 & UC22 & UC23
  DP -.kế thừa.-> NV
  HT --- UC13
  HT --- UC14
```

Ghi chú:
- Nhóm nền tảng kế thừa mọi use case của nhân viên.
- Hệ thống là tác nhân phụ của UC-13 (lịch kích job) và UC-14 (CI ghi đè hotfix khi deploy).
- Các use case có hộp xác nhận + step-up: UC-13, UC-14, UC-15, UC-16 (chế độ Ghi), UC-18 (Chạy), UC-19 (Đo CPU), UC-20, UC-22 (Console).

## 6. Danh mục use case

| Mã | Tên | Tác nhân | Trang | API chính | Ghi? |
|---|---|---|---|---|---|
| UC-01 | Xem tài khoản | Khách | `/` (chế độ khách) | `GET /api/my/account` | không |
| UC-02 | Xem / phản hồi ưu đãi | Khách | `/uu-dai` | `GET /api/my/offers`, `POST /api/my/offers/event` | phản hồi |
| UC-03 | Tìm khách, hồ sơ 360 | Nhân viên | `/khach/:cid` | `GET /api/customers`, `/api/customers/{cid}`, `/graph` | không |
| UC-04 | Gợi ý + phản hồi | Nhân viên | `/khach/:cid/goi-y` | `GET /api/customers/{cid}/reco`, `POST .../feedback` | phản hồi |
| UC-05 | Chiến dịch | Nhân viên | `/chien-dich` | `GET /api/campaign/{product}`, `.../csv` | không |
| UC-06 | Trợ lý AI | Nhân viên | `/tro-ly` | `POST /api/assistant` (SSE) | không |
| UC-07 | Tổng quan tuân thủ | Nhân viên | `/tuan-thu` | `GET /api/compliance` | không |
| UC-08 | Cảnh báo rửa tiền | Nhân viên | `/canh-bao`, `/canh-bao/:id` | `GET /api/aml/alerts`, `/{alert_id}` | không |
| UC-09 | Trùng tên cấm vận | Nhân viên | `/aml` | `GET /api/aml/sanctions` | không |
| UC-10 | Gian lận thẻ | Nhân viên | `/gian-lan` | `GET /api/fraud` | không |
| UC-11 | Danh mục + SQL đọc | Nhân viên | `/du-lieu` | `GET /api/data/catalog`, `POST /api/data/query`, `GET .../{qid}` | không |
| UC-12 | Giám sát | Nền tảng | `/giam-sat/:tab` | `GET /api/monitor/*` | không |
| UC-13 | Thao tác job | Nền tảng, Hệ thống | `/jobs/:id` | `POST /api/ws/jobs/{id}/run`, `/stop`, `/pause`, `/resume`, `/validate` | có |
| UC-14 | Hotfix entry | Nền tảng, Hệ thống | `/jobs/:id` | `GET/POST /api/ws/jobs/{id}/config`, `/check`, `/resync` | có |
| UC-15 | Streaming | Nền tảng | `/streaming` | `POST /api/ws/streaming/{action}` | có |
| UC-16 | SQL ghi | Nền tảng | `/du-lieu` | `POST /api/data/query/classify`, `POST /api/data/query` (mode=write) | có |
| UC-17 | Chi tiết bảng + dòng dữ liệu | Nhân viên (một phần), Nền tảng | `/du-lieu/bang/:db/:table` | `GET /api/data/table/{db}/{table}`, `GET /api/data/lineage` | không |
| UC-18 | Backfill | Nền tảng | `/jobs/slv.*` | `POST .../backfill/plan`, `POST .../backfill`, `GET /api/ws/backfill/{bid}` | có |
| UC-19 | Chi phí | Nền tảng | `/giam-sat/chi-phi` | `GET /api/monitor/cost`, `POST .../stream-usage` | đo CPU |
| UC-20 | Vòng đời mô hình | Nền tảng (Approver) | `/mo-hinh` | `POST /api/mlops/runs/{id}/approve`, `/versions/{v}/rollback` | có |
| UC-21 | Báo cáo | Nền tảng | `/bao-cao` | `GET /api/reports`, `/item` | không |
| UC-22 | Grafana / Console | Nền tảng | `/streaming`, `/aws` | proxy `/grafana`, `/kafka-console`, `POST /api/ws/console` | link Console |
| UC-23 | Nhật ký truy cập | Nền tảng | `/giam-sat/nhat-ky` | `GET /api/monitor/audit` | không |

## 7. Đặc tả các use case chính

Mỗi đặc tả ghi: tiền điều kiện, luồng chính, luồng phụ / ngoại lệ, hậu điều kiện, quyền AWS.

### UC-04. Xem gợi ý cho khách và ghi phản hồi

- **Tác nhân:** nhân viên (RM).
- **Tiền điều kiện:** đã đăng nhập nhóm staff trở lên. Khách có trong bảng gợi ý tuần gần nhất.
- **Luồng chính:**
  1. RM tìm khách (theo mã, số tài khoản hoặc tên). App trả danh sách; mã khớp đúng đứng đầu.
  2. RM mở tab Gợi ý. App đọc top-K sản phẩm, điểm, lý do (`track_a_gold.reco_topk`, `reco_score`, `reco_reason`),
     các phản hồi trước và thời gian chờ chào lại.
  3. RM chọn phản hồi (quan tâm / từ chối / đã đăng ký...). Trình duyệt gửi `event_id` tự tạo.
  4. App ghi phản hồi theo lời chào **máy chủ đang giữ**, không tin số liệu trình duyệt gửi.
- **Luồng phụ:**
  - Khách thuộc nhóm đối chứng (A/B): không hiện gợi ý mô hình.
  - Gửi lại cùng `event_id`: không đếm hai lần.
- **Hậu điều kiện:** phản hồi vào luồng sự kiện cho vòng huấn luyện tuần sau; trang Vòng đời mô hình đếm theo nhóm.
- **Quyền AWS:** role analyst (Athena đọc gold); ghi phản hồi qua Reco API.

### UC-08. Điều tra một cảnh báo rửa tiền

- **Tác nhân:** nhân viên tuân thủ.
- **Tiền điều kiện:** job `gold.aml_detect` đã chạy, có `track_a_gold.aml_alert`.
- **Luồng chính:**
  1. Mở `/canh-bao`: danh sách cảnh báo theo kiểu hình (fan-in, fan-out, vòng...) và mức độ, có lọc.
  2. Chọn một cảnh báo: app chạy song song truy vấn giao dịch liên quan (`aml_alert_txn`) và chủ tài khoản (`silver_aml.account`).
  3. Giao diện hiện dòng tiền và các tài khoản dính vào.
- **Ngoại lệ:** Athena chậm thì trả bản cache cũ (tối đa 1 ngày) rồi làm mới ở nền; lần đầu khi chưa có cache thì báo "đang tải".
- **Quyền AWS:** role analyst; các cột PII của chủ tài khoản bị Lake Formation che.

### UC-11 và UC-16. Truy vấn SQL (đọc và ghi)

- **Tác nhân:** nhân viên (chỉ đọc), nhóm nền tảng (đọc và ghi).
- **Tiền điều kiện:** đã đăng nhập. Chế độ Ghi: nhóm data-platform và còn step-up.
- **Luồng chính (đọc):**
  1. Người dùng gõ câu trong một tab editor (lưu ở trình duyệt). Có thể chạy cả câu hoặc chỉ đoạn bôi đen.
  2. `POST /api/data/query` kiểm câu là SELECT / WITH (hoặc EXPLAIN / DESCRIBE / SHOW cho nhóm nền tảng), khởi chạy
     Athena và **trả mã truy vấn ngay**. Không chờ kết quả, nên CloudFront không cắt ở 60 giây.
  3. Giao diện hỏi `GET /api/data/query/{qid}` theo nhịp tăng dần tới khi xong. Kết quả trả theo trang, đúng kiểu
     (số, ngày), kèm MB đã quét, thời gian, chi phí ước tính (5 USD/TB, tối thiểu 10 MB).
  4. Tải CSV: app đọc lần lượt từng trang 1.000 dòng của Athena, tối đa 100.000 dòng, có BOM để Excel đọc tiếng Việt.
- **Luồng chính (ghi):**
  1. Người dùng chuyển nút Đọc / Ghi sang Ghi, gõ câu.
  2. App phân loại (`POST /api/data/query/classify`, `sqlguard.py`): loại câu, bảng đích, có bị chặn không.
     Hộp xác nhận ghi rõ loại câu và bảng đích.
  3. Bấm Chạy: app kiểm step-up, kiểm lại chặn ở máy chủ, ghi audit `sql_write`, chạy Athena trên workgroup
     data-engineer bằng phiên riêng của người đó (CloudTrail ghi tên người).
- **Luồng phụ / ngoại lệ:**
  - Bị chặn (trả 400): `DROP DATABASE`, `DROP TABLE` ngoài database `sandbox`, GRANT / REVOKE, nhiều câu trong một lần.
    Bộ phân loại bỏ qua chuỗi và comment, nên chữ "drop" trong chuỗi không bị nhận nhầm.
  - `DELETE` / `UPDATE` không có WHERE: phải gõ lại đúng tên bảng mới chạy.
  - Quá step-up: 403, mời đăng nhập lại.
  - Rời trang: giao diện huỷ truy vấn (`StopQueryExecution`).
  - Chỉ người khởi chạy mới đọc / huỷ / tải được truy vấn của mình (giữ trong bộ nhớ 1 giờ).
- **Quyền AWS:** đọc bằng persona; ghi bằng `ws-sql:<user>`. Lake Formation vẫn là lớp chặn cuối cùng.

### UC-13. Chạy, dừng, tạm dừng một job

- **Tác nhân:** nhóm nền tảng; hệ thống (lịch EventBridge kích theo lịch).
- **Tiền điều kiện:** entry đang bật (`enabled`). Thao tác cần step-up.
- **Luồng chính (chạy ngay):**
  1. Trang job, bấm "Chạy ngay", xác nhận.
  2. Entry src / slv: app gọi Lambda trigger như lịch chạy (khoá chống chạy trùng, ghi ORCH#, kích luồng sau khi xong).
     Transform: app gọi Glue `StartJobRun` với `--TRANSFORM`.
  3. Trang hiện lần chạy mới, tự làm mới 10 giây/lần khi có lần đang chạy; xem log Glue ngay trên trang.
- **Luồng phụ:**
  - "Chạy thử": đọc nguồn và kiểm dữ liệu, không ghi lake.
  - "Kiểm cấu hình": trigger dựng lại tham số Glue, không chạy.
  - "Tạm dừng lịch": ghi các cột `paused*` (session policy chỉ cho đúng các cột này); lịch bị gỡ, lần kích từ luồng trước bị bỏ.
    Tạm dừng được giữ qua các lần deploy.
  - "Dừng": Step Functions huỷ execution, Glue dừng, khoá được nhả.
- **Hậu điều kiện:** audit `ws_run` / `ws_pause`...; trang Giám sát đọc lại ngay.

### UC-14. Hotfix entry YAML và đồng bộ lại từ main

- **Tác nhân:** nhóm nền tảng; hệ thống (CI deploy).
- **Tiền điều kiện:** entry src hoặc slv (transform không có entry). Lưu cần step-up.
- **Luồng chính:**
  1. Trang job: xem YAML đang chạy (cột `config` trong DynamoDB), so với bản trên main (YAML đóng gói trong image).
  2. Bấm Sửa, sửa YAML, bấm Kiểm tra: app chạy đúng bộ kiểm của CI (`sourcing.config` / `silver.config`), trả lỗi dễ đọc
     và diff so với bản đang chạy.
  3. Bấm Lưu hotfix: `UpdateItem` có điều kiện `config_sha = sha đang xem`, ghi `config_origin = hotfix`, `hotfix_by`,
     `hotfix_at`, `hotfix_base_sha`.
  4. Trang hiện cờ "Hotfix, lệch main" kèm diff, và link mở trang sửa file trên GitHub để đưa vào code.
- **Luồng phụ:**
  - Người khác đã sửa trước (sha khác): 409, phải tải lại.
  - YAML sai: 422 kèm lỗi.
  - Sửa trùng bản main: lưu thành `origin = main`, không gắn cờ.
  - "Đồng bộ lại từ main": ghi lại bản YAML của image.
  - CI deploy lần sau: `deploy/config_sync.py` ghi đè hotfix, in CẢNH BÁO vào log CI, xoá dấu hotfix (main là nguồn sự thật).
- **Quyền AWS:** `ws-cfg:<user>`, `dynamodb:Attributes` giới hạn đúng các cột cấu hình + dấu hotfix.

### UC-17. Xem chi tiết bảng và dòng dữ liệu

- **Tác nhân:** nhân viên (cột, xem trước), nhóm nền tảng (đủ các tab).
- **Luồng chính:**
  1. Từ cây danh mục bấm một bảng, mở `/du-lieu/bang/:db/:table`.
  2. Ô tóm tắt: định dạng, số dòng, số file, dung lượng (snapshot Iceberg mới nhất), job ghi bảng này.
  3. Các tab:
     - **Cột:** kiểu, ghi chú, cột bị che với vai trò nào (tô vàng).
     - **Xem trước:** 50 dòng, chạy bất đồng bộ.
     - **Lịch sử:** snapshot Iceberg, nút "Truy vấn tại đây" mở SQL với `FOR VERSION AS OF`.
     - **Quyền:** grant Lake Formation.
     - **Dòng dữ liệu:** nguồn → landing → silver → transform → gold / pre-train / ontology → trang app.
     - **Chi tiết.**
- **Dòng dữ liệu được dựng từ:**
  - entry trong `job_config` (dataset nguồn ghi ra, dataset silver đọc, bảng silver ghi);
  - khai báo đọc / ghi của transform trong `apps/web/lineage.py`; riêng `onto.build_graph` lấy bảng đọc từ `mappings.json` của ontology;
  - danh sách bảng mà từng trang app đọc.

  Có test kiểm mọi bảng khai báo đều có trong Glue.

### UC-18. Backfill silver từ landing

- **Tác nhân:** nhóm nền tảng.
- **Tiền điều kiện:** entry silver; manifest landing còn file thô (landing chưa hết hạn).
- **Luồng chính:**
  1. Trang job silver, khối Backfill: chọn khoảng ngày (tối đa 31), bấm "Lập kế hoạch" (chỉ đọc).
     Kế hoạch dùng đúng `scripts/backfill.py`: manifest nào chưa vào silver (TRIG# khác SUCCESS / NO_DATA), bao nhiêu bản ghi,
     bao nhiêu lần Glue, có manifest mất file thô không.
  2. Bấm "Chạy backfill", xác nhận (step-up). App gửi kèm số lần chạy đã xem.
  3. App chạy ở luồng nền:
     - chụp mốc snapshot Iceberg của bảng đích vào `_ops/backfill/<entry>/<thời điểm>.json`;
     - kích từng manifest theo thứ tự cũ trước mới sau qua Lambda trigger, chờ xong mới kích manifest sau;
     - chụp mốc sau và ghi nhật ký.
  4. Trang tự làm mới tiến trình: bước, trạng thái, mã lần chạy, đường dẫn nhật ký + snapshot để rollback.
- **Ngoại lệ:**
  - Kế hoạch đổi so với lúc xem (dữ liệu mới đến): từ chối, phải lập lại kế hoạch.
  - Có manifest mất file thô: không chạy (phải kéo lại từ nguồn).
  - Một bước lỗi: dừng ngay; các bước sau không chạy vì thứ tự quan trọng.
  - "Dừng sau bước này": không cắt giữa một lần Glue.
  - Mỗi entry chỉ một đợt chạy cùng lúc.
- **Ngoài phạm vi app:** `--rebuild` (hoàn tác silver từ một ngày) và `--by-day` chỉ chạy từ máy (CLI), vì ghi đè silver
  và cần người xem từng bước.

### UC-19. Xem chi phí theo nhóm nguồn và từng job streaming

- **Tác nhân:** nhóm nền tảng.
- **Luồng chính:**
  1. Tab Giám sát › Chi phí: đã chi tháng, dự báo so với ngân sách 80 USD, ngày tăng đột biến, lần chạy lỗi vẫn tốn tiền, gợi ý nên làm.
  2. Chi phí theo ngày xếp chồng theo thành phần (CUR), tài nguyên tốn nhất (đánh dấu máy đang chạy).
  3. Khối "Theo nhóm nguồn": chi phí Glue gộp theo thư mục `sourcing_etl/sources/<nhóm>/`. Job silver được tính vào nhóm của
     nguồn ghi ra dataset nó đọc; gold / ontology / pre-train và bảo trì Iceberg tách riêng.
  4. Khối "Streaming, mỗi job một ô": tiền máy Kafka mỗi ngày chia theo % CPU của từng dịch vụ / container.
     Nút "Đo CPU" (step-up) gửi một lệnh SSM cố định đọc `cpu.stat` của các cgroup hai lần cách nhau 30 giây.
- **Ghi chú:** phần hệ điều hành và CPU nhàn rỗi vẫn tính tiền nên hiện riêng, để tổng các ô khớp tiền máy.

### UC-20. Duyệt mô hình champion, quay về bản cũ

- **Tác nhân:** nhóm nền tảng (Approver).
- **Tiền điều kiện:** vòng huấn luyện tuần đã chạy, có ứng viên và báo cáo so sánh.
- **Luồng chính:**
  1. Trang Vòng đời mô hình: danh sách vòng chạy (đọc `_ops/recsys/runs/` trên S3), so sánh ứng viên với champion, độ lệch (drift).
  2. Bấm Duyệt: app khởi chạy Step Functions `recsys-weekly` ở bước duyệt, tên người bấm đi theo lệnh vào `run.json` và email.
- **Luồng phụ:** "Quay về bản cũ" khởi chạy bước rollback với phiên bản đã chọn.
- **Quyền AWS:** role riêng chỉ đọc `_ops/recsys` và chỉ `StartExecution` đúng một state machine.

### UC-15. Bật / tắt streaming

- **Tác nhân:** nhóm nền tảng.
- **Tiền điều kiện:** máy Kafka đang chạy; step-up.
- **Luồng chính:** bấm Bật / Tắt, app gửi SSM `streaming.sh start|stop`. Trang hỏi kết quả lệnh mỗi 3 giây và hiện output.
  - `start`: tạo lại MV đọc Kafka của ClickHouse, bật producer thẻ và consumer vào lake.
  - `stop`: dừng cả ba. Offset giữ trong Redpanda nên bật lại đọc tiếp.
- **Hậu điều kiện:** trạng thái ghi trên EBS của máy Kafka, nên spot bị thay máy vẫn giữ đúng.

## 8. Chi tiết từng trang và tính năng

Cột "Nguồn dữ liệu" ghi bảng / dịch vụ app đọc. Mọi truy vấn Athena của trang nghiệp vụ chạy bằng role analyst
(nhân viên) hoặc role data-engineer giới hạn đọc (nhóm nền tảng); cache trong bộ nhớ 15 phút trừ khi ghi khác.

### 8.1 Kênh số (khách)

| Trang | Tính năng | API | Nguồn dữ liệu |
|---|---|---|---|
| Tài khoản của tôi `/` | Danh sách tài khoản, số dư theo tháng, giao dịch, khoản vay của chính khách | `GET /api/my/account` | `silver_berka.account`, `trans`, `loan` (persona khách) |
| Ưu đãi cho bạn `/uu-dai` | Ưu đãi được chào; ẩn / quan tâm / đăng ký. Không hiện xác suất, mã mô hình, câu mở lời của RM. Sản phẩm đã ẩn hay đã đăng ký trong thời gian chờ thì không chào lại | `GET /api/my/offers`, `POST /api/my/offers/event` | Bảng gợi ý gold + sự kiện phản hồi |

### 8.2 Khách hàng (nhân viên)

| Trang | Tính năng | API | Nguồn dữ liệu |
|---|---|---|---|
| Trang chủ `/` | Tình trạng Reco API, lối tắt | `GET /api/home` | Reco API `health` (cache 5 phút) |
| Tư vấn khách `/khach/:cid/:tab` | Tìm khách; tab Gợi ý (top-K, điểm, lý do, phản hồi, thời gian chờ), Hồ sơ 360 (đồ thị tri thức), giao dịch | `GET /api/customers`, `/{cid}`, `/reco`, `/graph`, `POST /feedback` | `track_a_gold.reco_*`, `corebank_customer_card`, `corebank_client_month`; hồ sơ 360 qua công cụ `customer_360` của agent trên ontology |
| Trợ lý AI `/tro-ly` | Hỏi đáp bằng tiếng Việt về khách / sản phẩm / rủi ro, có trích dẫn nguồn; tiến trình phát bằng SSE; ẩn khách nhóm đối chứng | `POST /api/assistant` | Agent (`agent/loop.py`) trên Bedrock, công cụ đọc Athena |

### 8.3 Marketing

| Trang | Tính năng | API | Nguồn dữ liệu |
|---|---|---|---|
| Chiến dịch `/chien-dich` | Chọn sản phẩm, số khách, chi phí liên hệ, ra danh sách khách nên chào theo giá trị kỳ vọng; xuất CSV (audit) | `GET /api/campaign/{product}`, `.../csv` | `reco_score`, `corebank_customer_card` |
| Vòng đời mô hình `/mo-hinh` | Vòng chạy tuần, so sánh champion / ứng viên, drift, phản hồi online theo hai cách xếp hạng (chỉ so khi mỗi nhóm đủ 100 khách); Duyệt / Quay về (UC-20) | `GET /api/mlops*`, `POST .../approve`, `.../rollback` | S3 `_ops/recsys/runs/`, Step Functions |
| Gợi ý trên Santander `/santander` | Kết quả đánh giá offline champion Santander + số liệu dữ liệu thật | `GET /api/santander` | `recsys/v2/reports/santander/offline.json` (image), `track_a_pretrain.uc2_next_product_santander*` |

### 8.4 Rủi ro

Các ô rủi ro dùng cache 1 giờ, trả bản cũ tới 1 ngày rồi làm mới ở nền; nạp sẵn khi app khởi động; các truy vấn
độc lập chạy song song (PR #64).

| Trang | Tính năng | API | Nguồn dữ liệu |
|---|---|---|---|
| Tổng quan tuân thủ `/tuan-thu` | KPI cảnh báo AML, hiệu quả rule gian lận, hàng đợi rà trùng tên | `GET /api/compliance` (5 truy vấn song song) | `aml_alert`, `aml_rule_eval_summary`, `card_rule_eval_summary`, `track_a_onto.same_as_review` |
| Cảnh báo rửa tiền `/canh-bao` | Danh sách theo kiểu hình, mức độ; chi tiết từng cảnh báo (UC-08) | `GET /api/aml/alerts`, `/{alert_id}` | `aml_alert`, `aml_alert_txn`, `aml_rule_eval_typology`, `silver_aml.account` |
| Trùng tên cấm vận `/aml` | Cặp khách nghi trùng với danh sách trừng phạt theo ngưỡng điểm | `GET /api/aml/sanctions` | `track_a_onto.same_as_review`, `entity`, `triple` |
| Gian lận thẻ `/gian-lan` | Precision / recall từng rule theo ngày, backtest với nhãn chargeback | `GET /api/fraud` | `card_rule_eval_daily`, `card_rule_eval_summary` |

### 8.5 Dữ liệu (danh mục, SQL)

| Thành phần | Tính năng | API |
|---|---|---|
| Cây danh mục | Database → bảng → cột (theo quyền của vai trò); bấm cột để chèn vào editor; bấm bảng mở trang chi tiết | `GET /api/data/catalog` |
| SQL editor | Nhiều tab (localStorage); lịch sử 50 câu, câu đã lưu; chạy đoạn bôi đen; Ctrl+Enter; Huỷ; kết quả đúng kiểu, sắp xếp theo cột; MB quét, chi phí, thời gian; CSV tới 100.000 dòng; nút Đọc / Ghi cho nhóm nền tảng (UC-11, UC-16) | `POST /api/data/query`, `GET .../{qid}`, `POST .../cancel`, `GET .../csv`, `POST .../classify` |
| Trang chi tiết bảng | UC-17 | `GET /api/data/table/{db}/{table}`, `GET /api/data/lineage?node=` |

### 8.6 Workspace (nhóm nền tảng)

| Trang | Tính năng | API | Nguồn dữ liệu |
|---|---|---|---|
| Job & luồng chạy `/jobs` | Mọi job src / slv / transform: lịch, lần chạy cuối, đang chạy, 5 lần gần nhất, lọc | `GET /api/ws/jobs` (cache 30 giây) | DynamoDB `*-job-config`, `*-job-log` (RUN#, ORCH#), Glue `GetJobRuns` |
| Trang job `/jobs/:id` | Lần chạy (cột Chất lượng: vào/ra, trùng khoá, lỗi ép kiểu, null vi phạm), log Glue, thao tác (UC-13), xu hướng chất lượng (silver), backfill (UC-18), dòng dữ liệu, entry YAML + hotfix (UC-14) | `GET /api/ws/jobs/{id}`, `/runs/{rid}/logs`, các `POST` thao tác | như trên + CloudWatch Logs `/aws-glue/*` |
| Entry cấu hình `/entries` | Mọi entry theo miền, nối nguồn → silver theo dataset, entry mồ côi, entry tắt | `GET /api/ws/entries` | `*-job-config` |
| Streaming `/streaming` | Máy Kafka (spot, trạng thái), lô gần nhất vào lake, job streaming, sự cố; Bật / Tắt (UC-15); mở Grafana, Redpanda Console | `GET /api/ws/streaming`, `POST /api/ws/streaming/{action}` | EC2, SSM, `job_log`, proxy |
| Truy cập AWS `/aws` | Role đang dùng, các session policy, còn bao lâu được thao tác; link AWS Console chỉ xem 1 giờ (UC-22) | `GET /api/ws/access`, `POST /api/ws/console` | STS federation |

### 8.7 Giám sát `/giam-sat/:tab` (nhóm nền tảng)

Mỗi tab trả lời một câu hỏi vận hành.

| Tab | Câu hỏi | Nội dung | Nguồn dữ liệu |
|---|---|---|---|
| Tổng quan | Hệ thống có ổn không, cái gì cần xử lý ngay? | Sự cố đang mở (watchdog), dải trạng thái từng tầng, KPI ngày, chi phí tháng | `job_log`, `ops-alert-state`, CloudWatch alarms, `ops.cost_daily` |
| Lần chạy | Job nào lỗi, vì sao, chạy lại thế nào? | Nhóm lỗi lặp lại, lần chạy phẳng, link tới trang job | `job_log` |
| Độ tươi dữ liệu | Bảng nào quá ngưỡng tươi, kẹt backlog, tăng trưởng bất thường? | Bảng Iceberg + cờ (file nhỏ, delete file, nhiều snapshot, rỗng, giảm dòng) + job bảo trì gợi ý | `ops.table_health` |
| Streaming | Luồng thẻ có chạy đều không? | Lô vào lake, máy Kafka, sự cố | `job_log`, EC2 |
| Chi phí | Tiền đi đâu, cái gì nên tắt? | UC-19 | `ops.cost_daily` (CUR 2.0), `ops.job_run`, SSM |
| Hiệu năng Spark | Job nào chậm dần, cấp máy thừa hay thiếu? | p50 7 ngày so với 30 ngày, CPU / heap, khuyến nghị worker | `ops.spark_usage`, `ops.job_run` |
| Nhật ký truy cập | Ai đã làm gì? | Đăng nhập, SQL, SQL ghi, xuất danh sách, hotfix, backfill, duyệt mô hình | CloudWatch Logs dòng `[audit]` (giữ 90 ngày) |

### 8.8 Báo cáo `/bao-cao` (nhóm nền tảng)

| Loại | Nguồn | Ví dụ |
|---|---|---|
| Mô hình gợi ý | Image: `recsys/**/reports/**` | offline, fairness, drift, kge, explain_eval, compare |
| Vòng gợi ý hằng tuần | S3 `_ops/recsys/runs/` | retrain.md, drift.md, run.json của từng vòng |
| Benchmark Glue | S3 `_ops/benchmark/` | benchmark_*.md, per_job_*.csv |
| Chi phí (Cost Explorer) | S3 `_ops/cost/ce/` | ce_*.md, *_daily_service.csv |
| Backfill | S3 `_ops/backfill/` | nhật ký + mốc rollback từng đợt |

Xem tại chỗ: markdown (bảng GFM), CSV (200 dòng đầu), JSON. App chỉ đọc file có trong danh sách, tối đa 1 MB.

### 8.9 Grafana và Redpanda Console qua app

- `/grafana/...` và `/kafka-console/...` chỉ cho nhóm nền tảng.
- App tìm máy Kafka theo tag, nên spot đổi IP vẫn đúng.
- Security group của máy Kafka chỉ nhận cổng 3000 / 8080 từ máy portal; hai dịch vụ không mở ra Internet.
- Grafana dùng auth proxy: app gắn tên người đã đăng nhập vào header, người dùng không cần mật khẩu Grafana riêng.

Dashboard "Gian lận thẻ — realtime", hàng **Độ trễ luồng** (12-26):
- trễ Kafka → ClickHouse p50 / p95;
- trễ phát hiện đầu cuối p95 theo rule;
- consumer lag theo group (refreshable MV đọc metric Redpanda mỗi phút);
- lag hiện tại;
- tuổi lần đo lag cuối.

## 9. Thiết kế dữ liệu

### 9.1 Kho dữ liệu app đọc / ghi

| Kho | Đối tượng | App làm gì |
|---|---|---|
| Athena + Iceberg (Glue Catalog, Lake Formation) | `silver_*` (một database mỗi miền), `track_a_gold`, `track_a_pretrain`, `track_a_onto`, `ops`, `sandbox` | Đọc cho mọi trang; ghi chỉ qua SQL chế độ Ghi |
| DynamoDB `fingraph-dev-src-job-config`, `-slv-job-config` | Một item mỗi entry: `config` (JSON của YAML), `config_sha`, `config_path`, cột suy ra (`target_table`, `source_dataset`, lịch...), `paused*`, `config_origin`, `hotfix_*` | Đọc; ghi cột tạm dừng (UC-13) và cột cấu hình + dấu hotfix (UC-14) |
| DynamoDB `*-job-log` | `RUN#<ts>#<id>` (Glue ghi: trạng thái, thời gian, metrics chất lượng), `ORCH#<id>` (trigger ghi), `TRIG#<hash>` (manifest đã vào silver), `CKPT#` (mốc offset) | Chỉ đọc |
| DynamoDB `ops-alert-state` | Sự cố watchdog đang mở | Chỉ đọc |
| S3 lakehouse | `landing/_manifests/`, `_ops/recsys/`, `_ops/benchmark/`, `_ops/cost/`, `_ops/backfill/` | Đọc; ghi `_ops/backfill/` |
| ClickHouse (máy Kafka) | `rt.card_events`, `rt.card_alerts`, `rt.consumer_lag` | Không trực tiếp; Grafana đọc qua proxy |
| CloudWatch Logs | Dòng `[audit]` của app, log Glue | Ghi audit; đọc cho trang Nhật ký và log lần chạy |

### 9.2 Bộ nhớ trong tiến trình

Máy chủ chạy một tiến trình uvicorn nên các trạng thái ngắn hạn giữ trong bộ nhớ:

| Đối tượng | Giữ | Mất khi khởi động lại thì sao |
|---|---|---|
| Cache truy vấn (`TTL`) | 30 giây đến 1 ngày tuỳ khối | Lần mở đầu chậm hơn; `warm()` nạp lại các ô rủi ro |
| Truy vấn SQL đang chạy (`Queries`) | 1 giờ, theo người khởi chạy | Không xem tiếp được kết quả; chạy lại |
| Đợt backfill (`Runs`) | 50 đợt gần nhất | Đợt đang chạy dừng; nhật ký + mốc rollback đã ở S3 |
| Lần đo CPU streaming | Lần gần nhất | Bấm Đo lại |

Phiên đăng nhập nằm trong cookie đã ký nên không mất khi khởi động lại.

## 10. Yêu cầu phi chức năng

| Nhóm | Yêu cầu | Cách đáp ứng |
|---|---|---|
| Hiệu năng | Trang rủi ro dưới 3 giây lần đầu, dưới 300 ms các lần sau | Truy vấn song song, cache trả bản cũ rồi làm mới nền, nạp sẵn khi khởi động, hỏi trạng thái Athena giãn dần 0,15 → 1 giây |
| Hiệu năng | Không request nào quá 60 giây (CloudFront cắt) | SQL bất đồng bộ (mã truy vấn + hỏi trạng thái); backfill, streaming, đo CPU chạy nền và hỏi kết quả |
| Bảo mật | Không khoá AWS dài hạn trong app | Instance role + assume role + session policy theo việc |
| Bảo mật | Dữ liệu cá nhân không lộ cho nhân viên | Lake Formation che cột ở tầng lake (role analyst); khách chỉ thấy dữ liệu của mình |
| Bảo mật | Thao tác ghi có người chịu trách nhiệm | Step-up 15 phút, hộp xác nhận, audit, SourceIdentity trong CloudTrail |
| Bảo mật | Hạn chế thao tác nguy hiểm | `sqlguard.py`, `dynamodb:Attributes`, lệnh SSM cố định từ danh sách, backfill chỉ chế độ pending |
| Bảo mật | CSRF, XSS, clickjacking | Header `x-fingraph`, CSP chặt, cookie `__Host-` HttpOnly Secure SameSite=Lax; markdown không mở link ngoài, không nạp ảnh |
| Toàn vẹn | Hai người sửa cùng lúc không ghi đè nhau | `UpdateItem` có điều kiện theo `config_sha` (409) |
| Toàn vẹn | Backfill rollback được | Mốc snapshot Iceberg trước / sau trong `_ops/backfill/` |
| Sẵn sàng | Một nguồn hỏng không làm hỏng trang | `_safe` trả khối rỗng + log |
| Chi phí | Toàn hệ thống dưới 80 USD/tháng | Trang Chi phí: dự báo, tài nguyên đang chạy, chi phí theo nhóm nguồn, tiền máy chạy không |
| Quan sát | Biết ai làm gì, job nào lỗi, dữ liệu có tươi không | Nhật ký truy cập, Giám sát 7 tab, watchdog + email |
| Kiểm thử | Mỗi PR chạy test | CI: pytest 3.9 + 3.12 (khoảng 190 test cho `tests/web`), tsc + build React, dựng thử image |
| Khả năng dùng | Tiếng Việt, đọc được trên máy chiếu | Toàn bộ giao diện, lỗi và gợi ý bằng tiếng Việt; biểu đồ một trục, có bảng số |

## 11. Giới hạn hiện tại và hướng phát triển

- **Luồng Kafka → Iceberg staging → DynamoDB (plan Phần 3) chưa làm.**
  - Hai unit systemd mới nằm trong user_data của máy Kafka, nên áp dụng sẽ thay máy (`user_data_replace_on_change`).
    Cần chọn thời điểm.
  - Các ô chi phí `stream-iceberg`, `stream-dynamo` đã khai sẵn, hiện 0.
- **Một tiến trình uvicorn:** trạng thái ngắn hạn (truy vấn, backfill) mất khi khởi động lại. Chạy nhiều tiến trình
  thì phải chuyển sang DynamoDB.
- **Dòng dữ liệu khai tay cho transform:**
  - thêm transform mới phải thêm vào `apps/web/lineage.py` (test sẽ báo nếu bảng không có trong Glue);
  - chưa có lineage mức cột.
- **Câu đã lưu của SQL editor nằm ở trình duyệt:** chưa dùng chung giữa các máy. Hướng sau: bảng DynamoDB theo người dùng.
- **`SHOW CREATE TABLE` không chạy trên bảng Iceberg** (giới hạn của Athena). App giải thích thay vì lỗi khó hiểu.
- **Đo CPU streaming là ảnh chụp 30 giây,** không phải chuỗi liên tục. kafka-sink chạy theo lô 5 phút nên một lần đo có thể lỡ lô.
- **Các mục P2 của review 12-26** để sau demo (xem `etl/KE-HOACH-SAU-REVIEW.md`).
