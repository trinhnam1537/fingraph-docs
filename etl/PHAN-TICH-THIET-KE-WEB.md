# Phân tích và thiết kế hệ thống: ứng dụng web FinGraph

| | |
|---|---|
| Phiên bản | 2.0, ngày 26/12/2026 |
| Đối chiếu code | Repo ETL `main` sau PR #64–#72 (ứng dụng `apps/web`, luồng `streaming/`); repo hạ tầng `main` sau PR #57–#60 |
| Người đọc | Hội đồng đồ án, thành viên nhóm, người tiếp nhận vận hành |
| Ảnh minh hoạ | Chụp từ ứng dụng chạy trên dữ liệu dev ngày 26/12/2026 (`etl/hinh/web/`) |
| Tài liệu liên quan | `WORKSPACE-APP.md` (hướng dẫn dùng), `ARCHITECTURE-ROLES.md` (vai trò AWS), `MLOPS.md`, `KIEM-THU-APP.md`, `STREAMING-ICEBERG.md`, `ha-tang/SETUP-LOG.md` |

## Mục lục

1. [Giới thiệu](#1-giới-thiệu)
2. [Bài toán và yêu cầu](#2-bài-toán-và-yêu-cầu)
3. [Tác nhân](#3-tác-nhân)
4. [Mô hình use case](#4-mô-hình-use-case)
5. [Đặc tả use case](#5-đặc-tả-use-case)
6. [Kịch bản minh hoạ](#6-kịch-bản-minh-hoạ)
7. [Kiến trúc hệ thống](#7-kiến-trúc-hệ-thống)
8. [Thiết kế bảo mật](#8-thiết-kế-bảo-mật)
9. [Thiết kế chi tiết từng màn hình](#9-thiết-kế-chi-tiết-từng-màn-hình)
10. [Thiết kế luồng xử lý](#10-thiết-kế-luồng-xử-lý)
11. [Thiết kế dữ liệu](#11-thiết-kế-dữ-liệu)
12. [Thiết kế API](#12-thiết-kế-api)
13. [Yêu cầu phi chức năng](#13-yêu-cầu-phi-chức-năng)
14. [Kiểm thử và truy vết](#14-kiểm-thử-và-truy-vết)
15. [Giới hạn và hướng phát triển](#15-giới-hạn-và-hướng-phát-triển)

---

## 1. Giới thiệu

### 1.1 Mục đích

Tài liệu phân tích và thiết kế ứng dụng web của hệ thống FinGraph. Nó trả lời:
- những ai dùng ứng dụng, và dùng để làm gì (use case);
- mỗi màn hình có tính năng gì, dữ liệu lấy từ đâu;
- quyền được kiểm ở đâu;
- các luồng xử lý quan trọng chạy ra sao.

### 1.2 Phạm vi

Ứng dụng web là cửa vào duy nhất của nền tảng lakehouse FinGraph cho người dùng. Phạm vi tài liệu gồm:

- ứng dụng `apps/web` (máy chủ FastAPI + giao diện React), chạy trên máy portal EC2 sau CloudFront;
- các thành phần ứng dụng gọi tới, chỉ ở mức giao diện:
  - Athena / Lake Formation, DynamoDB;
  - Glue, Step Functions, Lambda trigger, SSM;
  - Bedrock, Reco API;
  - máy Kafka (Redpanda, ClickHouse, Grafana);
- luồng streaming Kafka → Iceberg staging → DynamoDB (12-26), vì ứng dụng giám sát và bật tắt nó.

Ngoài phạm vi (có tài liệu riêng): logic các job ETL, mô hình gợi ý, ontology, hạ tầng Terraform chi tiết.

### 1.3 Thuật ngữ

| Thuật ngữ | Nghĩa trong tài liệu |
|---|---|
| Lakehouse | Kho dữ liệu trên S3, định dạng bảng Iceberg, truy vấn bằng Athena, phân quyền bằng Lake Formation |
| Tầng (layer) | Nguồn (src) → landing → silver (slv) → gold / pre-train / ontology. Mỗi tầng một nhóm job |
| Entry | File YAML khai báo một job nguồn hoặc silver (`sourcing_etl/sources/**`, `silver_etl/entries/**`). CI đồng bộ vào bảng DynamoDB `job_config` |
| Transform | Job Spark tầng gold / pre-train / ontology / ops, khai trong code (không có entry) |
| Manifest | File liệt kê một lô dữ liệu thô đã vào landing; silver xử lý theo manifest |
| RUN# / ORCH# / TRIG# / CKPT# | Các loại bản ghi trong bảng `job_log`: lần chạy, điều phối, manifest đã vào silver, mốc tiến độ |
| Persona | Role AWS theo vai trò người dùng: analyst (nhân viên), data-engineer (nhóm nền tảng), customer |
| Session policy | Chính sách IAM gắn vào phiên assume-role. Quyền thực tế là giao của quyền role và chính sách này |
| Step-up | Yêu cầu đã đăng nhập lại (mật khẩu + TOTP) trong 15 phút gần nhất trước một thao tác ghi |
| Hotfix entry | Bản YAML sửa tay trên ứng dụng, ghi thẳng vào DynamoDB. Nó lệch với bản trên nhánh `main` cho tới lần deploy sau |
| Backfill | Phát lại các manifest landing chưa vào silver trong một khoảng ngày |
| Staging | Bảng Iceberg `stg_stream.card_events`: chỉ append, giữ 7 ngày, nhận giao dịch thẻ từ Kafka |
| Champion | Phiên bản mô hình gợi ý đang phục vụ. Ứng viên phải được duyệt mới thay champion |

### 1.4 Quy ước

- Mã use case `UC-xx`, quy tắc nghiệp vụ `BR-xx`, yêu cầu chức năng `FR-xx`, yêu cầu phi chức năng `NFR-xx`.
- Sơ đồ vẽ bằng Mermaid (GitHub hiển thị trực tiếp).
- Đường dẫn code tính từ gốc repo ETL, trừ khi ghi "repo hạ tầng".

---

## 2. Bài toán và yêu cầu

### 2.1 Bối cảnh

Ngân hàng giả lập đã có nền tảng lakehouse trên AWS. Dữ liệu gồm Berka, core banking mô phỏng, giao dịch thẻ,
chuyển khoản liên ngân hàng IBM AML, danh sách cấm vận OpenSanctions và nhiều nguồn khác. Trên đó chạy hàng chục
job ETL, một đồ thị tri thức và một hệ gợi ý sản phẩm.

Còn thiếu một nơi để:
1. nhân viên nghiệp vụ dùng kết quả mà không phải biết SQL hay AWS;
2. nhóm nền tảng vận hành (xem job, chạy lại, sửa cấu hình, theo dõi chi phí) mà không phải mở AWS Console với
   quyền quản trị;
3. khách hàng (demo kênh số) xem ưu đãi của mình.

### 2.2 Mục tiêu

| Mục tiêu | Đo bằng |
|---|---|
| Một ứng dụng cho cả ba nhóm người dùng, mỗi nhóm chỉ thấy phần của mình | Bảng quyền theo route (mục 8.2), test quyền tự động |
| Không lộ dữ liệu cá nhân cho người không có quyền | Lake Formation che cột theo vai trò; khách chỉ thấy dòng của mình |
| Thao tác vận hành an toàn, có người chịu trách nhiệm | Step-up, hộp xác nhận, nhật ký audit, tên người trong CloudTrail |
| Phản hồi nhanh dù dữ liệu nằm trên Athena | Trang rủi ro dưới 3 giây lần đầu, dưới 300 ms lần sau |
| Chi phí toàn hệ thống dưới 80 USD/tháng | Trang Chi phí, dự báo tháng |

### 2.3 Yêu cầu chức năng tổng quát

| Mã | Yêu cầu | Use case |
|---|---|---|
| FR-01 | Đăng nhập một lần bằng Cognito (mật khẩu + TOTP), phân nhóm customer / staff / data-platform | mọi UC |
| FR-02 | Khách xem tài khoản và ưu đãi của chính mình, phản hồi ưu đãi | UC-01, UC-02 |
| FR-03 | Nhân viên tìm khách, xem hồ sơ 360 và gợi ý sản phẩm kèm lý do, ghi phản hồi | UC-03, UC-04 |
| FR-04 | Marketing lập danh sách khách cho chiến dịch theo giá trị kỳ vọng, xuất CSV | UC-05 |
| FR-05 | Hỏi trợ lý AI bằng tiếng Việt, có trích dẫn nguồn | UC-06 |
| FR-06 | Tuân thủ xem tổng quan, điều tra cảnh báo rửa tiền, rà trùng tên cấm vận, xem hiệu quả luật gian lận thẻ | UC-07 đến UC-10 |
| FR-07 | Duyệt danh mục dữ liệu và truy vấn SQL trong quyền của mình | UC-11, UC-17 |
| FR-08 | Nhóm nền tảng giám sát job, độ tươi dữ liệu, streaming, chi phí, hiệu năng, nhật ký | UC-12, UC-19, UC-23 |
| FR-09 | Nhóm nền tảng chạy / dừng / tạm dừng job, sửa entry, backfill, bật tắt streaming | UC-13 đến UC-15, UC-18 |
| FR-10 | Nhóm nền tảng ghi dữ liệu bằng SQL trong giới hạn an toàn | UC-16 |
| FR-11 | Duyệt mô hình gợi ý mới hoặc quay về bản cũ | UC-20 |
| FR-12 | Xem báo cáo mô hình, chi phí, benchmark, backfill tại một chỗ | UC-21 |
| FR-13 | Mở Grafana, Redpanda Console, AWS Console chỉ xem từ ứng dụng | UC-22 |

### 2.4 Quy tắc nghiệp vụ

| Mã | Quy tắc |
|---|---|
| BR-01 | Một người thuộc nhiều nhóm thì lấy nhóm cao nhất: data-platform > staff > customer |
| BR-02 | Mọi thao tác làm thay đổi hệ thống cần nhóm data-platform **và** step-up còn hạn (15 phút) |
| BR-03 | Khách hàng không bao giờ thấy xác suất, mã mô hình, lý do nội bộ hay câu mở lời của RM |
| BR-04 | Sản phẩm khách đã ẩn hoặc đã đăng ký trong thời gian chờ thì không chào lại |
| BR-05 | Khách thuộc nhóm đối chứng (A/B) không nhận gợi ý mô hình, kể cả qua trợ lý AI |
| BR-06 | SQL chế độ Ghi bị giới hạn: (a) cấm `DROP DATABASE`, GRANT / REVOKE; (b) cấm `DROP TABLE` ngoài database `sandbox`; (c) mỗi lần một câu; (d) `DELETE` / `UPDATE` không có WHERE phải gõ lại tên bảng |
| BR-07 | Hotfix entry chỉ ghi được khi `config_sha` đang xem còn là bản trong DynamoDB (không ghi đè người khác) |
| BR-08 | Nhánh `main` là nguồn sự thật của cấu hình: lần deploy sau ghi đè mọi hotfix và in cảnh báo vào log CI |
| BR-09 | Backfill chỉ phát lại manifest chưa vào silver, cũ trước mới sau, tối đa 31 ngày; dừng ngay khi một bước lỗi |
| BR-10 | Mô hình chỉ thay champion khi có người duyệt; tên người duyệt được ghi vào hồ sơ vòng chạy |
| BR-11 | Chỉ người khởi chạy một truy vấn SQL mới xem, huỷ, tải được kết quả của nó |
| BR-12 | Ngân sách 80 USD/tháng; trang Chi phí cảnh báo khi dự báo vượt |

---

## 3. Tác nhân

| Tác nhân | Nhóm Cognito | Mô tả | Vai trò AWS khi ứng dụng chạy thay |
|---|---|---|---|
| Khách hàng | `customer` | Xem tài khoản và ưu đãi của chính mình | Persona customer: Lake Formation lọc dòng theo `client_id` |
| Nhân viên | `staff` | RM, marketing, tuân thủ. Dùng trang nghiệp vụ, trang Dữ liệu chế độ đọc | Persona analyst: cột cá nhân (PII) bị che |
| Nhóm nền tảng | `data-platform` | Kế thừa mọi quyền nhân viên, thêm Workspace, Giám sát, Báo cáo, SQL ghi, duyệt mô hình | Role data-engineer, cắt theo việc bằng session policy |
| Hệ thống (tác nhân phụ) | không có | Lịch EventBridge, Lambda trigger, Step Functions, watchdog, CI deploy, máy Kafka | Role riêng của từng dịch vụ |

Nhóm nền tảng kế thừa nhân viên: làm được mọi việc nhân viên làm. Khách hàng là nhánh riêng, không kế thừa và không được kế thừa.

---

## 4. Mô hình use case

### 4.1 Sơ đồ tổng quát

```mermaid
flowchart LR
  KH([Khách hàng])
  NV([Nhân viên])
  DP([Nhóm nền tảng])
  HT([Hệ thống])

  subgraph S1["Kênh số"]
    UC01[UC-01 Xem tài khoản]
    UC02[UC-02 Xem, phản hồi ưu đãi]
  end
  subgraph S2["Nghiệp vụ"]
    UC03[UC-03 Tìm khách, hồ sơ 360]
    UC04[UC-04 Gợi ý + phản hồi]
    UC05[UC-05 Chiến dịch]
    UC06[UC-06 Trợ lý AI]
    UC07[UC-07 Tổng quan tuân thủ]
    UC08[UC-08 Điều tra cảnh báo AML]
    UC09[UC-09 Trùng tên cấm vận]
    UC10[UC-10 Gian lận thẻ]
    UC11[UC-11 Danh mục + SQL đọc]
    UC17[UC-17 Chi tiết bảng, dòng dữ liệu]
  end
  subgraph S3["Nền tảng dữ liệu"]
    UC12[UC-12 Giám sát]
    UC13[UC-13 Thao tác job]
    UC14[UC-14 Hotfix entry]
    UC15[UC-15 Bật tắt streaming]
    UC16[UC-16 SQL ghi]
    UC18[UC-18 Backfill]
    UC19[UC-19 Chi phí]
    UC20[UC-20 Duyệt mô hình]
    UC21[UC-21 Báo cáo]
    UC22[UC-22 Grafana, Console]
    UC23[UC-23 Nhật ký truy cập]
  end

  KH --- UC01 & UC02
  NV --- UC03 & UC04 & UC05 & UC06 & UC07 & UC08 & UC09 & UC10 & UC11 & UC17
  DP --- UC12 & UC13 & UC14 & UC15 & UC16 & UC18 & UC19 & UC20 & UC21 & UC22 & UC23
  HT --- UC13 & UC14 & UC15
```

Nhóm nền tảng còn kế thừa mọi use case của nhân viên (không vẽ lại cho gọn sơ đồ).

Hệ thống là tác nhân phụ của ba use case:
- lịch kích job (UC-13);
- CI ghi đè hotfix khi deploy (UC-14);
- máy Kafka chạy luồng streaming theo cờ bật (UC-15).

### 4.2 Quan hệ include / extend

```mermaid
flowchart TB
  L[Đăng nhập Cognito]
  S[Step-up: đăng nhập lại trong 15 phút]
  A[Ghi audit]
  UC13[UC-13 Thao tác job] -->|include| S
  UC14[UC-14 Hotfix entry] -->|include| S
  UC15[UC-15 Streaming] -->|include| S
  UC16[UC-16 SQL ghi] -->|include| S
  UC18[UC-18 Chạy backfill] -->|include| S
  UC20[UC-20 Duyệt mô hình] -->|include| S
  S -->|include| L
  UC13 & UC14 & UC15 & UC16 & UC18 & UC20 -->|include| A
  UC11[UC-11 SQL đọc] -.->|extend: chế độ Ghi| UC16
  UC17[UC-17 Chi tiết bảng] -.->|extend: Truy vấn tại snapshot| UC11
  UC12[UC-12 Giám sát] -.->|extend: Chạy lại từ sự cố| UC13
```

### 4.3 Danh mục use case

| Mã | Tên | Tác nhân chính | Màn hình | Ghi dữ liệu? | Step-up |
|---|---|---|---|---|---|
| UC-01 | Xem tài khoản | Khách | `/` (chế độ khách) | không | không |
| UC-02 | Xem, phản hồi ưu đãi | Khách | `/uu-dai` | phản hồi | không |
| UC-03 | Tìm khách, hồ sơ 360 | Nhân viên | `/khach/:cid/ho-so` | không | không |
| UC-04 | Gợi ý + phản hồi | Nhân viên | `/khach/:cid/goi-y` | phản hồi | không |
| UC-05 | Chiến dịch | Nhân viên | `/chien-dich` | không | không |
| UC-06 | Trợ lý AI | Nhân viên | `/tro-ly` | không | không |
| UC-07 | Tổng quan tuân thủ | Nhân viên | `/tuan-thu` | không | không |
| UC-08 | Điều tra cảnh báo rửa tiền | Nhân viên | `/canh-bao`, `/canh-bao/:id` | không | không |
| UC-09 | Rà trùng tên cấm vận | Nhân viên | `/aml` | không | không |
| UC-10 | Xem gian lận thẻ | Nhân viên | `/gian-lan` | không | không |
| UC-11 | Danh mục + SQL đọc | Nhân viên | `/du-lieu` | không | không |
| UC-12 | Giám sát | Nhóm nền tảng | `/giam-sat/:tab` | không | không |
| UC-13 | Chạy, dừng, tạm dừng job | Nhóm nền tảng, Hệ thống | `/jobs/:id` | có | có |
| UC-14 | Hotfix entry, đồng bộ lại | Nhóm nền tảng, Hệ thống | `/jobs/:id` | có | có |
| UC-15 | Bật tắt streaming | Nhóm nền tảng | `/streaming` | có | có |
| UC-16 | SQL ghi có chặn | Nhóm nền tảng | `/du-lieu` | có | có |
| UC-17 | Chi tiết bảng, dòng dữ liệu | Nhân viên (một phần), Nhóm nền tảng | `/du-lieu/bang/:db/:table` | không | không |
| UC-18 | Backfill silver | Nhóm nền tảng | `/jobs/slv.*` | có | khi chạy |
| UC-19 | Chi phí, đo CPU streaming | Nhóm nền tảng | `/giam-sat/chi-phi` | đo CPU | khi đo |
| UC-20 | Duyệt, quay về mô hình | Nhóm nền tảng (Approver) | `/mo-hinh` | có | có |
| UC-21 | Xem báo cáo | Nhóm nền tảng | `/bao-cao` | không | không |
| UC-22 | Grafana, Redpanda Console, AWS Console | Nhóm nền tảng | `/streaming`, `/aws` | link Console | khi tạo link |
| UC-23 | Nhật ký truy cập | Nhóm nền tảng | `/giam-sat/nhat-ky` | không | không |

---

## 5. Đặc tả use case

Mỗi đặc tả gồm: tác nhân, tiền điều kiện, luồng chính, luồng phụ và ngoại lệ, hậu điều kiện, quy tắc áp dụng.
Các use case chỉ đọc đơn giản được gom ngắn ở 5.3.

### 5.1 Nhóm nghiệp vụ

#### UC-04. Xem gợi ý cho khách và ghi phản hồi

| | |
|---|---|
| Tác nhân | Nhân viên (RM) |
| Tiền điều kiện | Đã đăng nhập nhóm staff trở lên; khách có trong bảng gợi ý của tháng gần nhất |
| Kích hoạt | RM mở hồ sơ khách, tab "Nên chào gì" |
| Quy tắc | BR-04, BR-05 |

**Luồng chính**

1. RM gõ tên, số tài khoản hoặc mã khách vào ô tìm. Hệ thống trả danh sách khớp; mã khớp đúng đứng đầu.
2. RM chọn khách. Hệ thống đọc:
   - top sản phẩm và xác suất đã hiệu chỉnh;
   - lý do (`track_a_gold.reco_topk`, `reco_score`, `reco_reason`);
   - các phản hồi trước và thời gian chờ chào lại.
3. Hệ thống hiển thị từng sản phẩm nên chào: khả năng nhận, các lý do bằng lời, câu mở lời gợi ý.
   Bên phải là khối "Vì sao không chào sản phẩm khác" (khách đã có sản phẩm, hoặc khả năng dưới ngưỡng chào).
4. RM chọn một phản hồi: "Khách đồng ý", "Khách không quan tâm" hoặc "Đã giới thiệu". Trình duyệt gửi kèm
   `event_id` tự sinh.
5. Hệ thống ghi phản hồi theo lời chào mà **máy chủ** đang giữ (không tin số liệu trình duyệt gửi), rồi ghi audit.

**Luồng phụ và ngoại lệ**

- 2a. Khách thuộc nhóm đối chứng: không hiển thị gợi ý mô hình, ghi chú lý do.
- 2b. Athena lỗi: khối gợi ý báo lỗi, các khối khác vẫn hiển thị.
- 4a. Gửi lại cùng `event_id` (bấm hai lần, mạng chập chờn): không đếm hai lần.

**Hậu điều kiện**: phản hồi vào luồng sự kiện. Vòng huấn luyện tuần sau dùng nó, và trang Vòng đời mô hình đếm
nó theo nhóm A/B.

#### UC-05. Lập danh sách chiến dịch

| | |
|---|---|
| Tác nhân | Nhân viên marketing |
| Tiền điều kiện | Có điểm gợi ý tháng gần nhất |

**Luồng chính**

1. Chọn sản phẩm, số khách muốn liên hệ, chi phí một lần liên hệ.
2. Hệ thống xếp khách theo giá trị kỳ vọng (xác suất nhận × giá trị sản phẩm − chi phí). Khách đã có sản phẩm
   hoặc đang trong thời gian chờ bị loại.
3. Hệ thống hiển thị danh sách, số khách dự kiến nhận và lợi nhuận ước tính.
4. Bấm "Tải CSV": tải danh sách, ghi audit `campaign_csv`.

**Ngoại lệ**: sản phẩm không có trong danh mục thì trả 404.

#### UC-06. Hỏi trợ lý AI

| | |
|---|---|
| Tác nhân | Nhân viên |
| Tiền điều kiện | Còn hạn mức câu hỏi trong ngày (mặc định 30 câu/người/ngày, đếm trong DynamoDB) |
| Quy tắc | BR-05 |

**Luồng chính**

1. Nhân viên gõ câu hỏi tiếng Việt, ví dụ "khách 123 nên chào sản phẩm gì, vì sao".
2. Máy chủ chạy agent (`agent/loop.py`) trên Bedrock. Agent gọi các công cụ đọc dữ liệu: Athena dưới persona của
   người hỏi, hồ sơ 360 trên ontology, gợi ý.
3. Tiến trình (đang tra công cụ nào) và câu trả lời phát dần về trình duyệt bằng SSE.
4. Câu trả lời kèm trích dẫn nguồn (bảng, khách, sản phẩm).

**Ngoại lệ**
- Hết hạn mức: trả 429 kèm giờ được hỏi lại.
- Câu hỏi về khách nhóm đối chứng: trả lời không kèm gợi ý.

#### UC-08. Điều tra một cảnh báo rửa tiền

| | |
|---|---|
| Tác nhân | Nhân viên tuân thủ |
| Tiền điều kiện | Job `gold.aml_detect` đã chạy, có bảng `track_a_gold.aml_alert` |

**Luồng chính**

1. Mở `/canh-bao`: danh sách cảnh báo theo kiểu hình (chuyển đến từ nhiều nơi, chuyển đi nhiều nơi, vòng...),
   mức độ, khoảng thời gian. Lọc được theo kiểu hình và mức độ.
2. Chọn một cảnh báo. Hệ thống chạy song song hai truy vấn: giao dịch trong hồ sơ (`aml_alert_txn`) và chủ tài
   khoản (`silver_aml.account`).
3. Hệ thống hiển thị:
   - mức, số giao dịch, khoảng thời gian;
   - đối chiếu nhãn (chỉ dữ liệu mô phỏng có nhãn);
   - đồ thị dòng tiền, khi hồ sơ đủ nhỏ để vẽ;
   - bảng giao dịch, tối đa 500 dòng.

**Ngoại lệ**

- Athena chậm: trả bản cache cũ (tối đa 1 ngày) rồi làm mới ở nền. Lần đầu chưa có cache thì báo "đang tải".
- Hồ sơ quá nhiều tài khoản: không vẽ đồ thị, chỉ hiện bảng.
- Không đọc được chủ tài khoản (không có quyền hoặc chưa có danh mục): ghi rõ lý do, không báo lỗi cả trang.

#### UC-07, UC-09, UC-10

| UC | Luồng chính | Nguồn |
|---|---|---|
| UC-07 Tổng quan tuân thủ | KPI cảnh báo AML, hiệu quả luật gian lận, hàng đợi rà trùng tên (5 truy vấn song song) | các bảng của UC-08, UC-09, UC-10 |
| UC-09 Trùng tên cấm vận | Danh sách cặp (khách, thực thể cấm vận) nghi trùng theo điểm; lọc theo ngưỡng | `track_a_onto.same_as_review`, `entity`, `triple` |
| UC-10 Gian lận thẻ | Precision / recall từng luật theo ngày, đối chiếu nhãn chargeback trễ | `card_rule_eval_daily`, `card_rule_eval_summary` |

### 5.2 Nhóm nền tảng dữ liệu

#### UC-11 và UC-16. Truy vấn SQL đọc và ghi

| | |
|---|---|
| Tác nhân | Nhân viên (chỉ đọc), nhóm nền tảng (đọc và ghi) |
| Tiền điều kiện | Đã đăng nhập; chế độ Ghi cần nhóm data-platform và step-up |
| Quy tắc | BR-06, BR-11 |

**Luồng chính (đọc)**

1. Người dùng gõ câu trong một tab editor (tab lưu ở trình duyệt). Chạy được cả câu hoặc chỉ đoạn bôi đen;
   phím tắt Ctrl+Enter.
2. Hệ thống kiểm câu là SELECT / WITH (nhóm nền tảng được thêm EXPLAIN / DESCRIBE / SHOW), tự thêm `LIMIT 1000` khi thiếu.
3. Hệ thống khởi chạy Athena và **trả mã truy vấn ngay**, không chờ kết quả.
4. Giao diện hỏi trạng thái theo nhịp giãn dần tới khi xong. Kết quả trả theo trang, đúng kiểu (số, ngày), kèm:
   - MB đã quét và thời gian chạy;
   - chi phí ước tính (5 USD/TB, tối thiểu 10 MB).
5. Người dùng có thể sắp xếp theo cột, lưu câu, tải CSV (tối đa 100.000 dòng, có BOM để Excel đọc tiếng Việt).

**Luồng chính (ghi)**

1. Người dùng chuyển nút Đọc / Ghi sang Ghi.
2. Hệ thống phân loại câu (`sqlguard.py`): loại câu (tạo bảng, chèn, xoá dòng...), bảng đích, có bị chặn không.
3. Hộp xác nhận ghi rõ loại câu và bảng đích. Câu xoá cả bảng yêu cầu gõ lại tên bảng.
4. Người dùng bấm Chạy. Máy chủ:
   - kiểm step-up;
   - kiểm chặn lại một lần nữa ở máy chủ;
   - ghi audit `sql_write`;
   - chạy bằng phiên riêng của người đó, nên CloudTrail ghi tên người.

**Ngoại lệ**

| Tình huống | Hệ thống trả | Thông báo |
|---|---|---|
| `DROP DATABASE`, GRANT / REVOKE, nhiều câu | 400 | Lý do chặn cụ thể |
| `DROP TABLE` ngoài `sandbox` | 400 | "Chỉ xoá bảng trong database sandbox. Bảng pipeline: xoá qua Terraform / job, có review." |
| `DELETE` không WHERE, chưa gõ tên bảng | 400 | "Xoá dòng không có WHERE (ảnh hưởng cả bảng): gõ lại tên bảng ... để xác nhận." |
| Nhân viên gửi `mode=write` | 403 | Chỉ nhóm nền tảng |
| Quá hạn step-up | 403 `stepup` | Mời đăng nhập lại, quay về đúng trang |
| Người khác hỏi mã truy vấn của mình | 404 | Không thấy truy vấn |
| Rời trang khi đang chạy | không có | Giao diện gọi huỷ (`StopQueryExecution`) |

Bộ phân loại bỏ qua chuỗi và comment, nên chữ "drop" trong một chuỗi không bị nhận nhầm.

Đã kiểm trên lake thật ngày 26/12:
- chạy được: CTAS, INSERT, DELETE có WHERE, DROP trong `sandbox`;
- bị chặn đúng thông báo trên: DELETE không WHERE, DROP bảng silver.

#### UC-13. Chạy, dừng, tạm dừng một job

| | |
|---|---|
| Tác nhân | Nhóm nền tảng; Hệ thống (lịch EventBridge) |
| Tiền điều kiện | Entry đang bật; step-up còn hạn |
| Quy tắc | BR-02 |

**Luồng chính (chạy ngay)**

1. Trên trang job, bấm "Chạy ngay", xác nhận.
2. Hệ thống kích job:
   - job nguồn / silver: gọi Lambda trigger giống lịch chạy (khoá chống chạy trùng, ghi ORCH#, kích luồng sau khi xong);
   - transform: gọi Glue `StartJobRun` với `--TRANSFORM`.
3. Trang hiện lần chạy mới, tự làm mới 10 giây/lần khi có lần đang chạy. Xem log Glue ngay trên trang.

**Luồng phụ**

- "Chạy thử": đọc nguồn và kiểm dữ liệu, không ghi lake.
- "Kiểm cấu hình": trigger dựng lại tham số Glue, không chạy.
- "Tạm dừng lịch": ghi các cột `paused*` (session policy chỉ cho đúng các cột này). Lịch bị gỡ, lần kích từ luồng
  trước bị bỏ. Tạm dừng được giữ qua các lần deploy. "Tiếp tục" làm ngược lại.
- "Dừng" một lần đang chạy: huỷ execution Step Functions, dừng Glue, nhả khoá.

**Hậu điều kiện**: audit `ws_run` / `ws_pause` / `ws_stop`...; trang Giám sát đọc lại ngay.

#### UC-14. Hotfix entry YAML và đồng bộ lại từ main

| | |
|---|---|
| Tác nhân | Nhóm nền tảng; Hệ thống (CI deploy) |
| Tiền điều kiện | Entry nguồn hoặc silver (transform không có entry); lưu cần step-up |
| Quy tắc | BR-07, BR-08 |

**Luồng chính**

1. Trang job: xem YAML đang chạy (cột `config` trong DynamoDB) và nhãn "Đúng main" hoặc "Hotfix, lệch main".
2. Bấm Sửa, sửa YAML, bấm Kiểm tra. Hệ thống chạy đúng bộ kiểm của CI (`sourcing.config` / `silver.config`),
   trả lỗi dễ đọc và diff so với bản đang chạy.
3. Bấm Lưu hotfix. Hệ thống gọi `UpdateItem` có điều kiện `config_sha = sha đang xem`, ghi `config_origin = hotfix`,
   `hotfix_by`, `hotfix_at`, `hotfix_base_sha`.
4. Trang hiện nhãn "Hotfix, lệch main" kèm diff, nút "Đồng bộ lại từ main" và nút "Mở pull request trên GitHub"
   để đưa thay đổi vào code.

**Luồng phụ và ngoại lệ**

- 2a. YAML sai lược đồ: 422 kèm lỗi theo trường.
- 3a. Người khác đã sửa trước (sha khác): 409, phải tải lại.
- 3b. Bản sửa trùng bản main: lưu thành `origin = main`, không gắn nhãn hotfix.
- "Đồng bộ lại từ main": ghi lại bản YAML đóng gói trong image (image dựng từ `main`).
- Hệ thống (CI deploy lần sau): `deploy/config_sync.py` ghi đè hotfix, in CẢNH BÁO vào log CI, xoá dấu hotfix.

```mermaid
stateDiagram-v2
  [*] --> Main: CI deploy (config_sync)
  Main --> Hotfix: Lưu hotfix (khác bản main)
  Main --> Main: Lưu bản trùng main
  Hotfix --> Hotfix: Lưu hotfix tiếp (sha khớp)
  Hotfix --> Main: Đồng bộ lại từ main
  Hotfix --> Main: CI deploy ghi đè, in CẢNH BÁO
```

#### UC-15. Bật tắt streaming

| | |
|---|---|
| Tác nhân | Nhóm nền tảng |
| Tiền điều kiện | Máy Kafka đang chạy; step-up còn hạn |

**Luồng chính**

1. Trang Workspace › Streaming, bấm Bật hoặc Tắt, xác nhận.
2. Hệ thống gửi lệnh SSM cố định `streaming.sh start|stop` tới máy Kafka.
3. Trang hỏi kết quả lệnh mỗi 3 giây và hiện output: trạng thái từng unit, lag từng consumer group.

`start` bật đồng thời:
- producer giao dịch thẻ;
- consumer vào landing (kafka-sink);
- ClickHouse đọc Kafka;
- luồng staging Kafka → Iceberg → DynamoDB.

`stop` dừng tất cả. Offset giữ trong Redpanda (với luồng staging: trong snapshot Iceberg), nên bật lại thì đọc tiếp.
Trạng thái bật ghi trên ổ EBS rời của máy Kafka, nên máy spot bị thay vẫn giữ đúng trạng thái.

#### UC-17. Xem chi tiết bảng và dòng dữ liệu

**Luồng chính**

1. Từ cây danh mục bấm một bảng, mở `/du-lieu/bang/:db/:table`.
2. Ô tóm tắt: định dạng, số dòng, số file, dung lượng (snapshot Iceberg mới nhất), job ghi bảng này.
3. Các tab:
   - **Cột:** kiểu, ghi chú, cột bị che với vai trò nào;
   - **Xem trước:** 50 dòng;
   - **Lịch sử:** snapshot Iceberg, nút "Truy vấn tại đây" mở SQL `FOR VERSION AS OF`;
   - **Quyền:** grant Lake Formation;
   - **Dòng dữ liệu;**
   - **Chi tiết.**

Dòng dữ liệu được dựng từ ba nguồn:
- entry trong `job_config`: dataset nguồn ghi ra, dataset silver đọc, bảng silver ghi;
- khai báo đọc / ghi của transform trong `apps/web/lineage.py` (riêng `onto.build_graph` lấy bảng đọc từ `mappings.json` của ontology);
- danh sách bảng mà từng trang ứng dụng đọc.

Test kiểm mọi bảng khai báo đều có trong Glue.

#### UC-18. Backfill silver từ landing

| | |
|---|---|
| Tác nhân | Nhóm nền tảng |
| Tiền điều kiện | Entry silver; manifest landing còn file thô |
| Quy tắc | BR-09 |

**Luồng chính**

1. Trang job silver, khối "Backfill từ landing": chọn khoảng ngày, bấm "Lập kế hoạch" (chỉ đọc). Kế hoạch dùng
   đúng `scripts/backfill.py` và cho biết:
   - manifest nào chưa vào silver;
   - bao nhiêu bản ghi, bao nhiêu lần Glue;
   - manifest nào mất file thô.
2. Bấm "Chạy backfill", xác nhận (step-up). Trình duyệt gửi kèm số lần chạy đã thấy.
3. Hệ thống chạy ở luồng nền:
   - chụp mốc snapshot Iceberg của bảng đích vào `_ops/backfill/<entry>/<thời điểm>.json`;
   - kích từng manifest qua Lambda trigger, chờ xong mới kích manifest sau;
   - chụp mốc sau và ghi nhật ký.
4. Trang tự làm mới tiến trình: bước, trạng thái, mã lần chạy, đường dẫn nhật ký và mốc rollback.

**Ngoại lệ**
- Kế hoạch đổi so với lúc xem: từ chối, phải lập lại.
- Có manifest mất file thô: không chạy.
- Một bước lỗi: dừng ngay, các bước sau không chạy.
- "Dừng sau bước này" không cắt giữa một lần Glue.
- Mỗi entry chỉ một đợt chạy cùng lúc.

```mermaid
stateDiagram-v2
  [*] --> planned: Lập kế hoạch (chỉ đọc)
  planned --> running: Chạy (step-up, số lần chạy khớp)
  planned --> refused: Kế hoạch đổi / mất file thô
  running --> running: xong một manifest
  running --> succeeded: hết manifest
  running --> failed: một bước lỗi
  running --> cancelled: Dừng sau bước này
  succeeded --> [*]
  failed --> [*]
  cancelled --> [*]
  refused --> [*]
```

#### UC-19. Chi phí theo nhóm nguồn và từng job streaming

1. Tab Giám sát › Chi phí hiển thị: đã chi tháng, dự báo so với ngân sách 80 USD, ngày tăng đột biến, lần chạy lỗi
   vẫn tốn tiền, gợi ý nên làm.
2. Chi phí theo ngày xếp chồng theo thành phần (dữ liệu CUR), tài nguyên tốn nhất (đánh dấu máy đang chạy).
3. Khối "Theo nhóm nguồn": chi phí Glue gộp theo thư mục `sourcing_etl/sources/<nhóm>/`.
   - Job silver tính vào nhóm của nguồn ghi ra dataset nó đọc.
   - Gold / ontology / pre-train và bảo trì Iceberg tách riêng.
4. Khối "Streaming, mỗi job một ô": tiền máy Kafka mỗi ngày chia theo % CPU từng dịch vụ. Nút "Đo CPU" (step-up)
   gửi lệnh SSM cố định đọc `cpu.stat` của các cgroup hai lần cách nhau 30 giây.

#### UC-20. Duyệt mô hình champion, quay về bản cũ

1. Trang Vòng đời mô hình hiển thị:
   - danh sách vòng chạy tuần (đọc `_ops/recsys/runs/`);
   - so sánh ứng viên với champion, drift;
   - phản hồi online theo hai cách xếp hạng (chỉ so khi mỗi nhóm đủ 100 khách).
2. Bấm Duyệt (step-up): khởi chạy Step Functions `recsys-weekly` ở bước duyệt. Tên người bấm đi theo lệnh vào
   `run.json` và email.
3. "Quay về bản cũ": khởi chạy bước rollback với phiên bản đã chọn.

Role riêng của tính năng này chỉ đọc `_ops/recsys` và chỉ `StartExecution` đúng một state machine.

### 5.3 Các use case chỉ đọc khác

| UC | Luồng chính | Ngoại lệ chính |
|---|---|---|
| UC-01 Xem tài khoản | Khách xem danh sách tài khoản, số dư theo tháng, giao dịch, khoản vay của chính mình | Người không thuộc nhóm customer: 403 |
| UC-02 Ưu đãi | Khách xem ưu đãi; ẩn / quan tâm / đăng ký. Ưu đãi đã ẩn hoặc đã đăng ký không chào lại trong thời gian chờ (BR-03, BR-04) | Gửi phản hồi trùng `event_id`: không đếm hai lần |
| UC-03 Hồ sơ 360 | Số dư, tuổi, giới tính, thời gian gắn bó, khu vực, sản phẩm đã dùng, số dư cuối tháng, dòng tiền 24 tháng; nút "Tải quan hệ" đọc đồ thị tri thức | Đồ thị lỗi: chỉ khối đồ thị báo lỗi |
| UC-12 Giám sát | 7 tab: Tổng quan, Lần chạy, Độ tươi, Streaming, Chi phí, Hiệu năng Spark, Nhật ký (mục 9.7) | Một nguồn lỗi: khối đó trống, có ghi chú |
| UC-21 Báo cáo | Danh sách báo cáo theo loại; xem markdown / CSV / JSON tại chỗ | File ngoài danh sách hoặc quá 1 MB: từ chối |
| UC-22 Grafana, Console | Mở Grafana / Redpanda Console qua proxy của ứng dụng; tạo link AWS Console chỉ xem 1 giờ | Máy Kafka tắt: báo máy đang tắt |
| UC-23 Nhật ký | Ai làm gì lúc nào: đăng nhập, SQL, SQL ghi, xuất danh sách, hotfix, backfill, duyệt mô hình | Không đọc được CloudWatch: báo lỗi khối |

---

## 6. Kịch bản minh hoạ

Sáu kịch bản dưới đây đi qua ứng dụng như một người dùng thật. Ảnh chụp từ hệ thống dev ngày 26/12/2026.
Nhân vật là hư cấu; dữ liệu, con số và màn hình là thật.

### Kịch bản 1. RM tư vấn một khách hàng

> Chị Lan (RM, nhóm staff) chuẩn bị gặp khách Bohumila J. (mã khách 1) và muốn biết nên chào sản phẩm gì.

**Bước 1.** Chị gõ "1" vào ô "Tìm khách theo tên, số tài khoản hoặc mã khách" ở trang chủ.

![Trang chủ: ô tìm khách và lối tắt](hinh/web/01-trang-chu.png)

**Bước 2.** Tab "Nên chào gì" cho thấy thẻ classic với khả năng nhận 1,7%.
- Lý do: số dư bình quân 3 tháng 117.723 CZK, cao hơn 75% khách; khách đang dùng thanh toán định kỳ.
- Câu mở lời gợi ý: khách rút tiền mặt thường xuyên, thẻ giúp thanh toán không tiền mặt, miễn phí năm đầu.
- Khối bên phải giải thích vì sao không chào các sản phẩm khác: thẻ vàng (khách đã có), thẻ junior và khoản vay
  (khả năng 0,1%, dưới ngưỡng chào 0,3%).

![Tab Nên chào gì: sản phẩm, lý do, câu mở lời, nút phản hồi](hinh/web/02-khach-goi-y.png)

**Bước 3.** Trước khi gọi, chị mở tab "Hồ sơ 360":
- số dư 118.028 CZK, 28 tuổi, gắn bó 56 tháng, khu vực Pisek;
- đã dùng thẻ vàng và thanh toán hộ gia đình;
- số dư tăng mạnh từ giữa 2023.

![Tab Hồ sơ 360: chỉ số, sản phẩm đã dùng, số dư và dòng tiền](hinh/web/03-khach-360.png)

**Bước 4.** Sau cuộc gọi, khách đồng ý. Chị bấm "Khách đồng ý". Phản hồi được ghi theo lời chào máy chủ đang giữ,
và tuần sau đi vào vòng huấn luyện lại mô hình (kịch bản 6).

Use case: UC-03, UC-04. Quy tắc: BR-04, BR-05.

### Kịch bản 2. Tuân thủ điều tra một cảnh báo rửa tiền

> Anh Minh (tuân thủ) mở ca làm việc, xem tổng quan rồi điều tra cảnh báo mức cao.

**Bước 1.** Trang "Tổng quan tuân thủ": số cảnh báo AML theo mức, hiệu quả các luật gian lận thẻ, hàng đợi rà trùng tên cấm vận.

![Tổng quan tuân thủ](hinh/web/06-tuan-thu.png)

**Bước 2.** Trang "Cảnh báo rửa tiền": lọc mức Cao, kiểu hình "Chuyển đi nhiều nơi".

![Danh sách cảnh báo rửa tiền theo kiểu hình và mức](hinh/web/07-canh-bao.png)

**Bước 3.** Anh mở cảnh báo của tài khoản `070:100428660`.
- Tài khoản này chuyển cho 55.956 tài khoản khác nhau trong 16 ngày, hơn một triệu giao dịch.
- Hồ sơ quá lớn để vẽ đồ thị, nên hệ thống chỉ hiện bảng giao dịch (500 dòng đầu).

![Chi tiết cảnh báo: mức, số giao dịch, bảng giao dịch](hinh/web/08-canh-bao-chi-tiet.png)

**Bước 4.** Anh chuyển sang trang "Trùng tên cấm vận" để kiểm tra chủ tài khoản có trùng danh sách trừng phạt không.

![Trùng tên cấm vận](hinh/web/09-cam-van.png)

Use case: UC-07, UC-08, UC-09.

### Kịch bản 3. Nhóm nền tảng xử lý sự cố silver tồn manifest

> Sáng 26/12, Nam (data-platform) mở Giám sát và thấy một sự cố cần xử lý.

**Bước 1.** Tab Tổng quan báo sự cố "Silver tồn manifest chưa xử lý" cho `cards_authorization`.
- Có manifest landing mà silver chưa xử lý quá ngưỡng `backlog_hours`, từ 20/12.
- Dải "Pipeline theo tầng" cho thấy các tầng khác ổn.

![Giám sát › Tổng quan: sự cố đang mở, pipeline theo tầng, lần chạy mỗi ngày](hinh/web/20-gs-tong-quan.png)

**Bước 2.** Nam bấm vào tên job, mở trang job silver.
- Các lần chạy gần nhất đều thành công. Cột Chất lượng cho thấy số dòng vào/ra và số vấn đề (một lần có 2.739 vấn đề).
- Biểu đồ xu hướng chất lượng xác nhận lần đó là đột biến.
- Lịch là "Không có": silver không tự chạy theo lô kafka-sink, vì chuỗi kích silver đang tắt để tiết kiệm. Đó là
  lý do manifest tồn.

**Bước 3.** Ở khối "Backfill từ landing", Nam chọn 19/12–26/12 rồi bấm "Lập kế hoạch". Hệ thống liệt kê các manifest
chưa vào silver, số bản ghi, số lần Glue sẽ chạy.

Nam bấm "Chạy backfill" và xác nhận. Phiên đã quá 15 phút nên hệ thống mời Nam đăng nhập lại (step-up). Tiến trình
hiện từng bước; mốc snapshot trước và sau được lưu để rollback.

**Bước 4.** Khối "Dòng dữ liệu" ở cuối trang cho Nam thấy những gì bị ảnh hưởng khi silver này chậm: hai transform
gold (`card_baseline`, `card_fraud_eval`) và các bảng gold phía sau.

![Trang job silver: lần chạy, xu hướng chất lượng, backfill, dòng dữ liệu, entry YAML](hinh/web/14-job-silver.png)

Use case: UC-12, UC-13, UC-18, UC-17. Quy tắc: BR-02, BR-09.

### Kịch bản 4. Hotfix cấu hình một entry rồi đưa về code

> Nam cần sửa nhanh entry nguồn tỉ giá `cnb_czk_rates` để thử, chưa kịp qua pull request.

1. Nam mở trang job `src.cnb_czk_rates`. Khối "Cấu hình (entry YAML)" đang ghi "Đúng main".
2. Bấm Sửa, đổi mô tả entry, bấm Kiểm tra. Hệ thống chạy đúng bộ kiểm của CI và hiện diff.
3. Bấm Lưu hotfix, xác nhận (step-up). Hệ thống hiển thị:
   - nhãn "Hotfix, lệch main";
   - dòng cảnh báo "Đang chạy bản hotfix của ... · 10:04 26/12/26. Lần deploy main sau sẽ ghi đè.";
   - "Khác biệt so với main (9 dòng)".
4. Bấm "Chạy ngay": lần chạy dùng cấu hình mới.
5. Nam có hai cách kết thúc:
   - bấm "Đồng bộ lại từ main" để trả về bản cũ;
   - hoặc bấm "Mở pull request trên GitHub" để đưa thay đổi vào code.

   Nếu Nam không làm gì, lần deploy tiếp theo vẫn ghi đè và in cảnh báo vào log CI.

![Entry đang chạy bản hotfix: nhãn lệch main, cảnh báo, diff, nút đồng bộ lại và mở PR](hinh/web/18-entry-hotfix.png)

Use case: UC-14, UC-13. Quy tắc: BR-07, BR-08.

### Kịch bản 5. Bật luồng streaming và theo dõi tới DynamoDB

> Trước buổi demo realtime, Nam bật luồng thẻ.

**Bước 1.** Workspace › Streaming: máy Kafka đang chạy (spot). Nam bấm Bật, xác nhận (step-up).
- Output lệnh cho thấy các unit `cards-stream`, `kafka-sink`, `stream-iceberg`, `stream-dynamo` chuyển sang active.
- ClickHouse bắt đầu đọc Kafka.

![Workspace › Streaming: máy Kafka, nút bật tắt, link Grafana và Console](hinh/web/16-streaming-ws.png)

**Bước 2.** Giám sát › Streaming hiển thị:
- thông lượng mỗi giờ;
- bảng "Luồng staging: Kafka → Iceberg → DynamoDB" có hai job: lần ghi cuối, số bản ghi 24 giờ, độ trễ từ staging
  tới DynamoDB (đo thật: 11–20 giây).

![Giám sát › Streaming: lô vào lake, luồng staging, job của luồng](hinh/web/23-gs-streaming.png)

**Bước 3.** Ở trang Dữ liệu, `SELECT count(*) FROM stg_stream.card_events` đếm đúng số giao dịch. Offset từng
partition liền mạch (không mất, không trùng), kể cả sau khi tiến trình ghi bị giết giữa chừng (mục 10.5).

Use case: UC-15, UC-12, UC-11.

### Kịch bản 6. Duyệt mô hình gợi ý tuần này

1. Vòng huấn luyện hằng tuần chạy xong và gửi email báo có ứng viên.
2. Nam mở trang Vòng đời mô hình:
   - so sánh ứng viên với champion trên tập kiểm định;
   - drift dữ liệu;
   - phản hồi online (từ các nút phản hồi ở kịch bản 1).

![Vòng đời mô hình: vòng chạy, so sánh, drift, phản hồi online](hinh/web/27-mo-hinh.png)

3. Nam bấm Duyệt (step-up). Step Functions đưa ứng viên lên champion, tên Nam được ghi vào `run.json`.
4. Báo cáo chi tiết của vòng chạy mở được ở trang Báo cáo.

![Trung tâm báo cáo](hinh/web/29-bao-cao.png)

Use case: UC-20, UC-21. Quy tắc: BR-10.

---

## 7. Kiến trúc hệ thống

### 7.1 Sơ đồ ngữ cảnh

```mermaid
flowchart LR
  U1([Khách hàng]) & U2([Nhân viên]) & U3([Nhóm nền tảng]) -->|HTTPS| APP[Ứng dụng web FinGraph]
  APP -->|OIDC| COG[Cognito]
  APP -->|SQL| LAKE[(Lakehouse: S3 + Iceberg<br/>Athena, Lake Formation)]
  APP -->|đọc / ghi có giới hạn| DDB[(DynamoDB<br/>job_config, job_log)]
  APP -->|kích job| ORCH[Glue, Step Functions,<br/>Lambda trigger]
  APP -->|lệnh cố định| SSM[SSM] --> KAFKA[Máy Kafka:<br/>Redpanda, ClickHouse,<br/>Grafana, luồng staging]
  APP -->|hỏi đáp| BR[Bedrock]
  APP -->|gợi ý| RECO[Reco API]
  APP -->|audit| CW[CloudWatch Logs]
  CI[CI repo ETL] -->|deploy image, đồng bộ entry| APP & DDB
```

### 7.2 Sơ đồ thành phần

```mermaid
flowchart TB
  subgraph UI["Giao diện React (apps/web/ui)"]
    R1[Trang nghiệp vụ] --- R2[Trang Dữ liệu] --- R3[Workspace] --- R4[Giám sát] --- R5[Báo cáo, Mô hình]
    RQ[React Query: cache, tự làm mới] --- OP[useOperate: xác nhận + step-up]
  end
  subgraph API["Máy chủ FastAPI (apps/web/main.py)"]
    DEP[Dependency quyền:<br/>Me, User, Platform,<br/>Operator, Customer, Approver]
    CACHE[TTL cache:<br/>trả bản cũ, làm mới nền]
    AUD[audit]
  end
  subgraph SVC["Dịch vụ"]
    S1[service.py, risk.py,<br/>santander.py: nghiệp vụ]
    S2[assistant.py: agent Bedrock]
    S3[mlops.py: vòng đời mô hình]
    S4[platform.py, monitor.py:<br/>danh mục, giám sát, chi phí]
    S5[workspace.py: phiên theo việc,<br/>job, streaming, entry]
    S6[sqlguard.py, entries.py,<br/>lineage.py, backfill.py, reports.py]
    S7[proxy.py: Grafana, Console]
  end
  subgraph AUTH["Đăng nhập"]
    LG[login.py: OIDC + PKCE, step-up]
    PA[apps/portal/auth.py: nhóm, cookie, audit]
  end
  UI -->|fetch + header x-fingraph| API
  API --> AUTH
  API --> SVC
  SVC --> SESS[Sessions: assume role +<br/>session policy theo việc]
```

| Lớp | File | Vai trò |
|---|---|---|
| Điểm vào HTTP | `apps/web/main.py` | Định nghĩa route, kiểm quyền, cache, audit |
| Đăng nhập | `apps/web/login.py`, `apps/portal/auth.py` | OIDC Cognito, cookie phiên, nhóm, step-up |
| Nghiệp vụ | `service.py`, `risk.py`, `santander.py`, `assistant.py`, `mlops.py` | Truy vấn Athena dưới role persona, gợi ý, rủi ro, trợ lý, vòng đời mô hình |
| Nền tảng | `platform.py`, `workspace.py`, `monitor.py` | Danh mục, phiên AWS theo việc, job, streaming, giám sát, chi phí |
| Tính năng 12-26 | `sqlguard.py`, `entries.py`, `lineage.py`, `backfill.py`, `reports.py` | Chặn SQL ghi nguy hiểm, hotfix entry, dòng dữ liệu, backfill, báo cáo |
| Proxy | `proxy.py` | Grafana (auth proxy), Redpanda Console |
| Giao diện | `apps/web/ui/src` | React 19 + React Query, mỗi trang tải lười (lazy) |
| Luồng staging | `streaming/iceberg_sink.py`, `streaming/dynamo_upsert.py` | Chạy trên máy Kafka, không nằm trong ứng dụng |

### 7.3 Sơ đồ triển khai

```mermaid
flowchart LR
  subgraph Internet
    B[Trình duyệt]
  end
  subgraph AWS["AWS ap-southeast-1"]
    CF[CloudFront<br/>cắt request ở 60 giây]
    subgraph VPC
      subgraph PUB["Subnet công khai"]
        P[EC2 portal<br/>Docker: uvicorn + React build<br/>instance role, SSM]
        K[EC2 Kafka spot t3.medium<br/>Docker: Redpanda, ClickHouse, Grafana,<br/>Postgres, Console<br/>systemd: cards-stream, kafka-sink,<br/>stream-iceberg, stream-dynamo]
        EBS[(EBS rời /data:<br/>Redpanda, mật khẩu, cờ streaming)]
      end
    end
    S3[(S3 lakehouse)]
    GL[Glue Catalog + Lake Formation]
    ATH[Athena]
    DDB[(DynamoDB)]
    COG[Cognito]
    BED[Bedrock]
  end
  B --> CF --> P
  P -->|cổng 3000 / 8080, chỉ từ portal| K
  K --- EBS
  P --> ATH --> GL
  ATH --> S3
  K -->|pyiceberg| GL
  K --> S3
  K --> DDB
  P --> DDB
  P --> COG
  P --> BED
```

### 7.4 Nguyên tắc thiết kế

1. **Không giữ khoá AWS dài hạn.** Mọi lời gọi đi bằng instance role của máy portal, assume sang role persona, kèm
   session policy chỉ đủ cho việc đang làm.
2. **Quyền dữ liệu ở tầng lake.** Lake Formation che cột và lọc dòng; ứng dụng không tự lọc cột cá nhân.
3. **Ghi là việc có người chịu trách nhiệm.** Step-up, hộp xác nhận, audit, tên người trong CloudTrail (SourceIdentity).
4. **Một nguồn hỏng không làm hỏng trang.** Hàm `_safe` trả khối rỗng và ghi log.
5. **Main là nguồn sự thật của cấu hình.** Thao tác tay (hotfix, tạm dừng) luôn hiện nhãn cho tới khi về lại main.
6. **Không request nào chờ quá 60 giây.** Việc dài (SQL, backfill, lệnh SSM) trả mã ngay, giao diện hỏi trạng thái sau.

---

## 8. Thiết kế bảo mật

### 8.1 Đăng nhập

```mermaid
sequenceDiagram
  autonumber
  participant B as Trình duyệt
  participant A as Ứng dụng
  participant C as Cognito
  B->>A: GET /auth/login?next=/jobs
  A->>B: 302 tới Cognito (PKCE code_challenge, state)
  B->>C: Mật khẩu + TOTP
  C->>B: 302 /oauth2callback?code
  B->>A: /oauth2callback
  A->>C: Đổi code lấy token (code_verifier)
  A->>A: Đọc nhóm từ id_token, ghi phiên vào cookie __Host-fingraph<br/>(ký, HttpOnly, Secure, SameSite=Lax, 12 giờ), signed_in_at = bây giờ
  A->>B: 302 tới next (chỉ đường dẫn nội bộ)
  loop mỗi 5 phút
    A->>C: Người dùng còn hoạt động, nhóm còn đúng?
  end
```

### 8.2 Phân quyền theo route

| Dependency | Ai qua được | Dùng cho |
|---|---|---|
| `Me` | Mọi người đã đăng nhập | `/api/me` |
| `User` | staff, data-platform | Trang nghiệp vụ, trang Dữ liệu, trợ lý |
| `Customer` | customer | `/api/my/*` |
| `Platform` | data-platform | Giám sát, Workspace (đọc), Báo cáo, dòng dữ liệu, phân loại SQL |
| `Operator` | data-platform + step-up 15 phút | Mọi thao tác ghi |
| `Approver` | data-platform được phép duyệt | Duyệt mô hình, quay về bản cũ |

### 8.3 Step-up cho thao tác ghi

```mermaid
sequenceDiagram
  autonumber
  participant U as Người dùng
  participant G as Giao diện (useOperate)
  participant A as Máy chủ
  U->>G: Bấm "Chạy ngay"
  G->>U: Hộp xác nhận (ghi rõ việc và đối tượng)
  U->>G: Xác nhận
  G->>A: POST /api/ws/jobs/{id}/run (x-fingraph)
  alt signed_in_at còn trong 15 phút
    A->>A: audit ws_run; assume role DE + operator_policy, SourceIdentity = tên người
    A-->>G: 202 + kết quả
  else quá hạn
    A-->>G: 403 stepup
    G->>U: Mời đăng nhập lại
    U->>A: /auth/login?next=/jobs/{id} (mật khẩu + TOTP)
    A-->>U: Về đúng trang, bấm lại
  end
```

### 8.4 Phiên AWS theo việc

Máy chủ assume role data-engineer (hoặc analyst cho nhân viên) kèm session policy. Quyền thực tế là giao của quyền
role và session policy, nên ứng dụng chỉ làm được đúng việc đang làm dù role rộng hơn.

| Khoá phiên | Session policy cho phép | Thời hạn | SourceIdentity | Dùng cho |
|---|---|---|---|---|
| `ws-read` | Glue, Step Functions đọc; DynamoDB đọc bảng job; CloudWatch Logs Glue; SSM đọc kết quả lệnh | 50 phút | không | Workspace, Giám sát |
| `ws-op:<user>` | Thêm Lambda trigger, Glue start/stop, `UpdateItem` chỉ cột tạm dừng (`dynamodb:Attributes`), SSM `SendCommand` | 15 phút | tên người | Thao tác job, streaming, đo CPU |
| `ws-cfg:<user>` | `UpdateItem` bảng `*-job-config`, chỉ cột cấu hình + dấu hotfix | 15 phút | tên người | Hotfix entry |
| `ws-sql:<user>` | Athena workgroup DE, Glue tạo / sửa / xoá bảng, S3 lake ghi / xoá, `lakeformation:GetDataAccess` | 15 phút | tên người | SQL ghi |
| `ws-bf-read` / `ws-bf:<user>` | Đọc manifest + TRIG#; khi chạy thêm Lambda trigger, `glue:GetTable`, ghi `_ops/backfill/` | 50 / 15 phút | tên người khi chạy | Backfill |
| `ws-reports` | Đọc 4 prefix `_ops/...` | 50 phút | không | Báo cáo |
| console | Chỉ xem | 1 giờ | tên người | Link AWS Console |
| persona đọc | `READONLY_POLICY` + `lakeformation:ListPermissions` | 50 phút | không | Trang Dữ liệu chế độ đọc |

Role data-engineer là **read-only admin** của Lake Formation. Nó xem được mọi grant, để trang chi tiết bảng hiện
"cột bị che với vai trò nào", nhưng không cấp hay thu được quyền.

### 8.5 Mối đe doạ và biện pháp

| Mối đe doạ | Biện pháp |
|---|---|
| Đánh cắp phiên qua XSS | Cookie `__Host-` HttpOnly Secure; CSP `default-src 'self'`, không script ngoài; markdown báo cáo không nạp ảnh, không mở link ngoài |
| CSRF (trang khác lừa trình duyệt gửi request) | Mọi API cần header `x-fingraph`, header trình duyệt không tự gửi; SameSite=Lax |
| Clickjacking | `frame-ancestors 'none'` |
| Người dùng vượt quyền dữ liệu | Lake Formation ở tầng lake; persona theo nhóm; khách chỉ có dòng của mình |
| Lạm dụng thao tác ghi khi máy bị bỏ quên | Step-up 15 phút, hộp xác nhận, audit |
| Câu SQL phá huỷ | `sqlguard.py` chặn ở máy chủ (không chỉ giao diện), cộng session policy và Lake Formation |
| Ghi đè cấu hình của người khác | `UpdateItem` có điều kiện theo `config_sha` |
| Lệnh tuỳ ý trên máy Kafka | Chỉ gửi lệnh cố định (`streaming.sh start|stop|status`, lệnh đo CPU), không nhận tham số |
| Lộ Grafana / Console ra Internet | Security group chỉ nhận cổng 3000 / 8080 từ máy portal; Grafana auth proxy chỉ tin header từ dải VPC |
| Chuyển hướng độc hại sau đăng nhập | `next` chỉ nhận đường dẫn nội bộ bắt đầu bằng `/`, tối đa 300 ký tự |

---

## 9. Thiết kế chi tiết từng màn hình

Mọi truy vấn Athena của trang nghiệp vụ chạy bằng role analyst (nhân viên) hoặc role data-engineer giới hạn đọc
(nhóm nền tảng). Cache trong bộ nhớ 15 phút trừ khi ghi khác.

### 9.1 Khung chung

- Thanh bên trái nhóm theo khu vực: Workspace, Nền tảng dữ liệu, Khách hàng, Marketing, Rủi ro, Kênh số (demo).
  Nhân viên không thấy Workspace và Nền tảng dữ liệu (trừ trang Dữ liệu).
- Góc dưới: tên người dùng, nhóm, trạng thái đăng nhập, ghi chú "Dữ liệu cá nhân được che ở tầng dữ liệu".
- Ô tìm khách luôn ở đầu các trang khách hàng và rủi ro.
- Mọi biểu đồ có liên kết "Xem bảng số", để đọc được khi không phân biệt màu, khi in, khi chiếu.

### 9.2 Khách hàng

| Màn hình | Tính năng | API | Nguồn dữ liệu |
|---|---|---|---|
| Trang chủ `/` | Ô tìm khách, bốn lối tắt (chiến dịch, trợ lý, cấm vận, duyệt mô hình), tình trạng Reco API | `GET /api/home`, `GET /api/customers` | Reco API health (cache 5 phút) |
| Tư vấn khách `/khach/:cid/goi-y` | UC-04 (ảnh ở kịch bản 1) | `GET /api/customers/{cid}`, `/reco`, `POST /feedback` | `track_a_gold.reco_*` |
| Hồ sơ 360 `/khach/:cid/ho-so` | UC-03 (ảnh ở kịch bản 1) | `GET /api/customers/{cid}`, `/graph` | `corebank_customer_card`, `corebank_client_month`, ontology |
| Trợ lý AI `/tro-ly` | UC-06 | `POST /api/assistant` (SSE) | Bedrock, công cụ agent |

![Trợ lý AI](hinh/web/05-tro-ly.png)

### 9.3 Marketing

| Màn hình | Tính năng | API | Nguồn dữ liệu |
|---|---|---|---|
| Chiến dịch `/chien-dich` | UC-05 | `GET /api/campaign/{product}`, `.../csv` | `reco_score`, `corebank_customer_card` |
| Gợi ý trên Santander `/santander` | Kết quả đánh giá offline champion trên dữ liệu Santander thật | `GET /api/santander` | báo cáo offline trong image, `track_a_pretrain.uc2_next_product_santander*` |
| Ưu đãi cho bạn `/uu-dai/:cid` | Nhân viên xem trước màn hình kênh số của một khách demo | `GET /api/demo/offers/{cid}`, `POST .../event` | như UC-02 |

![Chiến dịch: chọn sản phẩm, số khách, danh sách theo giá trị kỳ vọng](hinh/web/04-chien-dich.png)

![Gợi ý trên Santander](hinh/web/28-santander.png)

### 9.4 Rủi ro

Các ô rủi ro dùng cache 1 giờ, trả bản cũ tới 1 ngày rồi làm mới ở nền. Chúng được nạp sẵn khi ứng dụng khởi động,
và các truy vấn độc lập chạy song song.

| Màn hình | API | Nguồn dữ liệu |
|---|---|---|
| Tổng quan tuân thủ `/tuan-thu` | `GET /api/compliance` | `aml_alert`, `aml_rule_eval_summary`, `card_rule_eval_summary`, `same_as_review` |
| Cảnh báo rửa tiền `/canh-bao`, `/canh-bao/:id` | `GET /api/aml/alerts`, `/{alert_id}` | `aml_alert`, `aml_alert_txn`, `aml_rule_eval_typology`, `silver_aml.account` |
| Trùng tên cấm vận `/aml` | `GET /api/aml/sanctions` | `track_a_onto.same_as_review`, `entity`, `triple` |
| Gian lận thẻ `/gian-lan` | `GET /api/fraud` | `card_rule_eval_daily`, `card_rule_eval_summary` |

![Gian lận thẻ: precision / recall từng luật](hinh/web/10-gian-lan.png)

### 9.5 Dữ liệu

| Thành phần | Tính năng | API |
|---|---|---|
| Cây danh mục | Database → bảng → cột theo quyền vai trò; bấm cột để chèn vào editor; bấm bảng mở trang chi tiết | `GET /api/data/catalog` |
| SQL editor | UC-11, UC-16: nhiều tab, lịch sử 50 câu, câu đã lưu, chạy đoạn bôi đen, Huỷ, nút Đọc / Ghi | `POST /api/data/query`, `GET .../{qid}`, `POST .../cancel`, `GET .../csv`, `POST .../classify` |
| Chi tiết bảng | UC-17 | `GET /api/data/table/{db}/{table}`, `GET /api/data/lineage` |

![Trang Dữ liệu: danh mục, editor, nút Đọc / Ghi](hinh/web/11-du-lieu-sql.png)

![Chi tiết bảng silver_cards.card_authorization](hinh/web/12-chi-tiet-bang.png)

### 9.6 Workspace

| Màn hình | Tính năng | API | Nguồn dữ liệu |
|---|---|---|---|
| Job & luồng chạy `/jobs` | Mọi job nguồn / silver / transform: lịch, lần chạy cuối, đang chạy, 5 lần gần nhất, lọc | `GET /api/ws/jobs` (cache 30 giây) | `*-job-config`, `*-job-log`, Glue `GetJobRuns` |
| Trang job `/jobs/:id` | Lần chạy + cột Chất lượng, log Glue, thao tác (UC-13), xu hướng chất lượng, backfill (UC-18), dòng dữ liệu, entry YAML (UC-14) | `GET /api/ws/jobs/{id}`, các `POST` | thêm CloudWatch Logs `/aws-glue/*` |
| Entry cấu hình `/entries` | Mọi entry theo miền, nối nguồn → silver theo dataset, entry mồ côi, entry tắt | `GET /api/ws/entries` | `*-job-config` |
| Streaming `/streaming` | Máy Kafka, nút Bật / Tắt (UC-15), Grafana, Redpanda Console | `GET /api/ws/streaming`, `POST .../{action}` | EC2, SSM |
| Truy cập AWS `/aws` | Role đang dùng, các session policy, còn bao lâu được thao tác; link AWS Console (UC-22) | `GET /api/ws/access`, `POST /api/ws/console` | STS |

![Job & luồng chạy](hinh/web/13-jobs.png)

![Entry cấu hình: nguồn nối silver theo dataset](hinh/web/15-entries.png)

![Truy cập AWS: role, session policy, thời gian còn thao tác](hinh/web/17-truy-cap-aws.png)

### 9.7 Giám sát `/giam-sat/:tab`

Mỗi tab trả lời một câu hỏi vận hành.

| Tab | Câu hỏi | Nội dung | Nguồn |
|---|---|---|---|
| Tổng quan | Hệ thống có ổn không, cái gì cần xử lý ngay? | Sự cố đang mở (watchdog), dải trạng thái từng tầng, KPI, chi phí tháng | `job_log`, `ops-alert-state`, `ops.cost_daily` |
| Lần chạy | Job nào lỗi, vì sao, chạy lại thế nào? | Nhóm lỗi lặp lại, lần chạy phẳng, link trang job | `job_log` |
| Độ tươi | Bảng nào quá ngưỡng tươi, kẹt backlog? | Bảng Iceberg kèm cờ (file nhỏ, delete file, nhiều snapshot, rỗng, giảm dòng) và job bảo trì gợi ý | `ops.table_health` |
| Streaming | Luồng thẻ có chạy đều không? | Lô vào lake, máy Kafka, luồng staging, sự cố | `job_log`, EC2 |
| Chi phí | Tiền đi đâu, cái gì nên tắt? | UC-19 | `ops.cost_daily` (CUR 2.0), `ops.job_run`, SSM |
| Hiệu năng Spark | Job nào chậm dần, cấp máy thừa hay thiếu? | p50 7 ngày so với 30 ngày, CPU / heap, khuyến nghị số worker | `ops.spark_usage`, `ops.job_run` |
| Nhật ký truy cập | Ai đã làm gì? | UC-23 | CloudWatch Logs dòng `[audit]` |

![Giám sát › Lần chạy](hinh/web/21-gs-lan-chay.png)

![Giám sát › Độ tươi dữ liệu](hinh/web/22-gs-do-tuoi.png)

![Giám sát › Chi phí: theo thành phần, theo nhóm nguồn, mỗi job streaming một ô](hinh/web/24-gs-chi-phi.png)

![Giám sát › Hiệu năng Spark](hinh/web/25-gs-spark.png)

![Giám sát › Nhật ký truy cập](hinh/web/26-gs-nhat-ky.png)

### 9.8 Báo cáo `/bao-cao`

| Loại | Nguồn | Ví dụ |
|---|---|---|
| Mô hình gợi ý | Image: `recsys/**/reports/**` | offline, fairness, drift, kge, explain_eval, compare |
| Vòng gợi ý hằng tuần | S3 `_ops/recsys/runs/` | retrain.md, drift.md, run.json |
| Benchmark Glue | S3 `_ops/benchmark/` | benchmark_*.md, per_job_*.csv |
| Chi phí (Cost Explorer) | S3 `_ops/cost/ce/` | ce_*.md, *_daily_service.csv |
| Backfill | S3 `_ops/backfill/` | nhật ký và mốc rollback từng đợt |

Xem tại chỗ: markdown (bảng GFM), CSV (200 dòng đầu), JSON. Ứng dụng chỉ đọc file có trong danh sách, tối đa 1 MB.

### 9.9 Grafana và Redpanda Console qua ứng dụng

- `/grafana/...` và `/kafka-console/...` chỉ mở cho nhóm nền tảng. Ứng dụng tìm máy Kafka theo tag, nên spot đổi IP vẫn đúng.
- Grafana dùng auth proxy: ứng dụng gắn tên người đã đăng nhập vào header, người dùng không cần mật khẩu Grafana riêng.
- Dashboard "Gian lận thẻ — realtime" có hàng **Độ trễ luồng**:
  - trễ Kafka → ClickHouse p50 / p95;
  - trễ phát hiện đầu cuối p95 theo luật;
  - consumer lag theo group (refreshable MV đọc metric Redpanda mỗi phút);
  - lag hiện tại và tuổi lần đo cuối.

---

## 10. Thiết kế luồng xử lý

### 10.1 Truy vấn SQL bất đồng bộ

```mermaid
sequenceDiagram
  autonumber
  participant G as Giao diện
  participant A as Máy chủ
  participant Q as Queries (bộ nhớ)
  participant AT as Athena
  G->>A: POST /api/data/query {sql, mode}
  A->>A: Kiểm câu (đọc) hoặc sqlguard (ghi) + step-up
  A->>AT: StartQueryExecution (persona / ws-sql:user)
  A->>Q: lưu qid → người khởi chạy (1 giờ)
  A-->>G: 202 {qid}
  loop giãn dần 0,15 → 1 giây
    G->>A: GET /api/data/query/{qid}
    A->>Q: đúng người khởi chạy?
    A->>AT: GetQueryExecution
    A-->>G: RUNNING / SUCCEEDED + trang kết quả, MB quét, chi phí
  end
  opt Rời trang
    G->>A: POST /api/data/query/{qid}/cancel
    A->>AT: StopQueryExecution
  end
```

### 10.2 Phân loại câu SQL ghi

```mermaid
flowchart TD
  S[Câu SQL] --> C{Bỏ chuỗi, comment.<br/>Nhiều câu?}
  C -->|có| X1[400: mỗi lần một câu]
  C -->|không| K{Loại câu}
  K -->|DROP DATABASE, GRANT, REVOKE| X2[400: bị chặn]
  K -->|DROP TABLE| D{database = sandbox?}
  D -->|không| X3[400: chỉ xoá bảng trong sandbox]
  D -->|có| OK
  K -->|DELETE / UPDATE| W{Có WHERE?}
  W -->|không| T{Đã gõ lại tên bảng?}
  T -->|chưa| X4[400: gõ lại tên bảng]
  T -->|rồi| OK
  W -->|có| OK
  K -->|CREATE, CTAS, INSERT, MERGE, ALTER, OPTIMIZE, VACUUM| OK
  OK{Step-up còn hạn?} -->|không| X5[403 stepup]
  OK -->|có| R[audit sql_write → Athena bằng phiên ws-sql:user]
```

### 10.3 Hotfix entry

```mermaid
sequenceDiagram
  autonumber
  participant U as Nhóm nền tảng
  participant A as Máy chủ
  participant D as DynamoDB job_config
  participant CI as CI deploy
  U->>A: GET /api/ws/jobs/{id}/config
  A->>D: GetItem → YAML, config_sha, origin
  A-->>U: YAML đang chạy, bản main (trong image), diff
  U->>A: POST .../config/check {yaml}
  A-->>U: lỗi theo trường, hoặc diff
  U->>A: POST .../config {yaml, base_sha} (step-up)
  A->>D: UpdateItem, ConditionExpression config_sha = base_sha
  alt sha khớp
    D-->>A: OK
    A-->>U: origin = hotfix (hoặc main nếu trùng bản main)
  else người khác vừa sửa
    D-->>A: ConditionalCheckFailed
    A-->>U: 409
  end
  Note over CI,D: Lần deploy sau: config_sync ghi bản main,<br/>in CẢNH BÁO nếu item đang hotfix
```

### 10.4 Backfill

```mermaid
sequenceDiagram
  autonumber
  participant U as Nhóm nền tảng
  participant A as Máy chủ (Runs, luồng nền)
  participant S3 as S3 landing / _ops/backfill
  participant L as Lambda trigger
  participant G as Glue silver
  U->>A: POST .../backfill/plan {from, to}
  A->>S3: liệt kê manifest, đối chiếu TRIG#
  A-->>U: todo, bản ghi, số lần Glue, thiếu file thô
  U->>A: POST .../backfill {from, to, expect_runs} (step-up)
  A->>A: lập lại kế hoạch, so với expect_runs
  A->>S3: mốc snapshot TRƯỚC
  loop mỗi manifest, cũ trước mới sau
    A->>L: invoke {job_id, manifest}
    L->>G: StartJobRun
    A->>A: chờ RUN# kết thúc
  end
  A->>S3: mốc snapshot SAU + nhật ký
  U->>A: GET /api/ws/backfill/{bid} (tự làm mới)
```

### 10.5 Luồng streaming Kafka → Iceberg → DynamoDB

```mermaid
flowchart LR
  P[Producer giao dịch thẻ<br/>fingraph-cards-stream] --> T[(Redpanda<br/>card.authorizations<br/>3 partition)]
  T -->|group fingraph-rt-clickhouse| CH[ClickHouse<br/>luật gian lận realtime,<br/>Grafana]
  T -->|group fingraph-src-cards<br/>5 phút một lô| KS[kafka-sink] --> LD[(landing → silver<br/>card_authorization)]
  T -->|group fingraph-src-stream-iceberg| SI[stream-iceberg<br/>lô 60 giây / 5.000 bản ghi]
  SI -->|append + offset trong snapshot| STG[(Iceberg<br/>stg_stream.card_events<br/>giữ 7 ngày)]
  STG -->|đọc tăng dần theo ingested_at,<br/>1 phút một lần| SD[stream-dynamo]
  SD -->|BatchWriteItem Put| TX[(DynamoDB<br/>stream-txn-state)]
  SD -->|UpdateItem SET có điều kiện| PR[(DynamoDB<br/>stream-card-profile)]
```

**Exactly-once phía lake.** Thứ tự trong mỗi lô:

```mermaid
sequenceDiagram
  autonumber
  participant K as Redpanda
  participant S as stream-iceberg
  participant I as Iceberg (Glue Catalog + S3)
  S->>I: đọc snapshot mới nhất có fingraph.kafka.offsets
  S->>K: assign partition, seek tới offset trong snapshot
  loop mỗi lô
    K-->>S: bản ghi (bỏ bản có offset nhỏ hơn offset đã ghi)
    S->>I: append 1 snapshot, thuộc tính offsets = offset kế tiếp từng partition
    S->>K: commit offset (lỗi thì bỏ qua: lake đã có lô)
  end
  Note over S: Chết giữa hai bước: khởi động lại đọc offset từ snapshot,<br/>không phải từ Kafka → không trùng, không mất
```

Đã kiểm trên máy thật ngày 26/12: giết tiến trình bằng SIGKILL giữa chừng và để systemd khởi động lại. Sau đó, ở mỗi
partition, số dòng = số offset khác nhau = max − min + 1 (15.403 / 15.155 / 15.374), tức không mất, không trùng.

**Upsert idempotent vào DynamoDB.**

| Bảng | Cách ghi | Vì sao idempotent |
|---|---|---|
| `stream-txn-state` (PK `trans_num`) | `BatchWriteItem` Put, gộp bản mới nhất theo (ingested_at, offset) trong lô | Put ghi đè cả item bằng cùng nội dung |
| `stream-card-profile` (PK `card_token`) | `UpdateItem` SET (không ADD). Cửa sổ 1 giờ / 24 giờ tính lại từ staging cho thẻ có giao dịch mới. Điều kiện `attribute_not_exists(as_of) OR as_of <= :as_of` | Chạy lại cho cùng kết quả; lần chạy cũ đến muộn không ghi đè lần mới |

Vì sao không dùng Glue Streaming: Glue Streaming chạy tối thiểu 2 DPU liên tục (khoảng 630 USD/tháng, trong khi
ngân sách là 80 USD), và Glue ngoài VPC không tới được IP riêng của broker. Vì vậy hai tiến trình chạy bằng pyiceberg
trên máy Kafka sẵn có.

### 10.6 Vòng đời một lần chạy job

```mermaid
stateDiagram-v2
  [*] --> RUNNING: Lambda trigger / StartJobRun
  RUNNING --> SUCCESS: có dữ liệu mới
  RUNNING --> NO_DATA: chạy đúng, không có dữ liệu mới
  RUNNING --> FAILED: lỗi
  RUNNING --> STOPPED: Dừng (UC-13)
  SUCCESS --> [*]
  NO_DATA --> [*]
  FAILED --> [*]: watchdog mở sự cố, gửi email
  STOPPED --> [*]
```

---

## 11. Thiết kế dữ liệu

### 11.1 Kho dữ liệu ứng dụng dùng

| Kho | Đối tượng | Ứng dụng làm gì |
|---|---|---|
| Athena + Iceberg (Glue Catalog, Lake Formation) | `silver_*` (một database mỗi miền), `track_a_gold`, `track_a_pretrain`, `track_a_onto`, `ops`, `sandbox`, `stg_stream` | Đọc cho mọi trang; ghi chỉ qua SQL chế độ Ghi |
| DynamoDB `*-src-job-config`, `*-slv-job-config` | Một item mỗi entry | Đọc; ghi cột tạm dừng (UC-13), cột cấu hình + dấu hotfix (UC-14) |
| DynamoDB `*-src-job-log`, `*-slv-job-log` | RUN#, ORCH#, TRIG#, CKPT# | Chỉ đọc |
| DynamoDB `ops-alert-state` | Sự cố watchdog đang mở | Chỉ đọc |
| DynamoDB `stream-txn-state`, `stream-card-profile` | Trạng thái giao dịch, hồ sơ thẻ | Không trực tiếp (máy Kafka ghi) |
| S3 lakehouse | `landing/_manifests/`, `_ops/recsys/`, `_ops/benchmark/`, `_ops/cost/`, `_ops/backfill/` | Đọc; ghi `_ops/backfill/` |
| ClickHouse (máy Kafka) | `rt.card_events`, `rt.card_alerts`, `rt.consumer_lag` | Grafana đọc qua proxy |
| CloudWatch Logs | Dòng `[audit]`, log Glue | Ghi audit; đọc nhật ký và log lần chạy |

### 11.2 Mô hình dữ liệu vận hành

```mermaid
erDiagram
  JOB_CONFIG ||--o{ JOB_LOG_RUN : "có các lần chạy"
  JOB_CONFIG ||--o{ JOB_LOG_ORCH : "điều phối"
  JOB_CONFIG ||--o| JOB_LOG_CKPT : "mốc hiện hành"
  JOB_CONFIG ||--o{ TRIG : "manifest đã vào silver"
  MANIFEST ||--o| TRIG : "được xử lý bởi"
  JOB_CONFIG {
    string job_name PK
    string config "JSON của YAML"
    string config_sha
    string config_path
    string config_origin "main hoặc hotfix"
    string hotfix_by
    string hotfix_at
    string hotfix_base_sha
    bool enabled
    string schedule_expression
    bool paused
    string target_table "suy ra"
    string source_dataset "suy ra"
  }
  JOB_LOG_RUN {
    string job_name PK
    string run_key "RUN#iso#run_id"
    string status "RUNNING SUCCESS NO_DATA FAILED"
    string started_at
    number records_written
    map metrics "chất lượng"
    map watermarks
    number expires_at "TTL"
  }
  JOB_LOG_ORCH {
    string job_name PK
    string run_key "ORCH#run_id"
    string run_status
    string manifest
  }
  JOB_LOG_CKPT {
    string job_name PK
    string run_key "CKPT#LATEST"
    map partitions "offset hoặc watermark"
  }
  TRIG {
    string job_name PK
    string run_key "TRIG#hash"
    string status
  }
  MANIFEST {
    string key "landing/_manifests/..."
    number records
    string files
  }
```

Quan hệ nguồn → silver đi qua dataset: entry nguồn ghi ra `target.dataset`, entry silver đọc `source_dataset`.
Trang Entry cấu hình nối hai đầu theo khoá này.

### 11.3 Dữ liệu luồng staging

**Bảng `stg_stream.card_events`**: Iceberg v2, nén zstd, phân vùng `day(ingested_at)`, giữ 7 ngày, không có cột cá nhân.

| Cột | Kiểu | Ghi chú |
|---|---|---|
| `trans_num` | string, bắt buộc | Mã giao dịch |
| `card_token` | string | md5(số thẻ), nối `silver_corebank.card` |
| `cc_num_masked` | string | Số thẻ đã che |
| `merchant`, `category` | string | Đơn vị chấp nhận thẻ, nhóm ngành |
| `amount` | decimal(18,2) | Số tiền CZK |
| `trans_ts`, `unix_time` | timestamp, long | Thời điểm giao dịch |
| `city`, `state`, `lat`, `lon`, `merch_lat`, `merch_lon` | string, double | Vị trí (không có tên, địa chỉ, nghề, ngày sinh) |
| `kafka_partition`, `kafka_offset` | int, long, bắt buộc | Vị trí trong Kafka, dùng kiểm không mất, không trùng |
| `kafka_ts` | timestamptz | Lúc Redpanda nhận |
| `ingested_at` | timestamptz, bắt buộc | Lúc lô được ghi (cả lô một giá trị) |

```mermaid
erDiagram
  CARD_EVENTS ||--|| TXN_STATE : "bản mới nhất theo trans_num"
  CARD_EVENTS }o--|| CARD_PROFILE : "gộp theo card_token"
  CARD_EVENTS {
    string trans_num
    string card_token
    decimal amount
    timestamp trans_ts
    int kafka_partition
    long kafka_offset
    timestamptz ingested_at
  }
  TXN_STATE {
    string trans_num PK
    string card_token
    decimal amount
    string merchant
    string trans_ts
    string status "AUTHORIZED"
    number expires_at "TTL 30 ngày"
  }
  CARD_PROFILE {
    string card_token PK
    string last_ts
    string last_trans_num
    decimal last_amount
    number cnt_1h
    number cnt_24h
    decimal amt_24h
    decimal max_amt_24h
    number merchants_24h
    number online_24h
    string as_of "mốc ingested_at của lần tính"
    number expires_at "TTL 30 ngày"
  }
```

Mốc tiến độ của `stream-dynamo` nằm ở `job_log`, item `stm.card_profile_dynamo` / `CKPT#LATEST` (thuộc tính `watermark`).

### 11.4 Trạng thái trong bộ nhớ máy chủ

Máy chủ chạy một tiến trình uvicorn, nên trạng thái ngắn hạn giữ trong bộ nhớ:

| Đối tượng | Giữ | Mất khi khởi động lại thì sao |
|---|---|---|
| Cache truy vấn (`TTL`) | 30 giây đến 1 ngày tuỳ khối | Lần mở đầu chậm hơn; `warm()` nạp lại các ô rủi ro |
| Truy vấn SQL đang chạy (`Queries`) | 1 giờ, theo người khởi chạy | Không xem tiếp được kết quả; chạy lại |
| Đợt backfill (`Runs`) | 50 đợt gần nhất | Đợt đang chạy dừng; nhật ký và mốc rollback đã ở S3 |
| Lần đo CPU streaming | Lần gần nhất | Bấm Đo lại |
| Hạn mức trợ lý AI | DynamoDB (`TableQuota`) | Không mất |

Phiên đăng nhập nằm trong cookie đã ký, nên không mất khi khởi động lại.

---

## 12. Thiết kế API

Mọi API (trừ `/healthz`) cần header `x-fingraph`.

Mã lỗi chung:
- 401: chưa đăng nhập;
- 403: không đủ quyền, hoặc cần step-up (`detail = "stepup"`);
- 404: không thấy;
- 409: xung đột (hotfix);
- 422: dữ liệu gửi sai;
- 429: hết hạn mức trợ lý.

| Nhóm | Phương thức, đường dẫn | Quyền | Mục đích |
|---|---|---|---|
| Chung | `GET /api/me` | Me | Người dùng, nhóm, hạn mức, danh mục sản phẩm |
| | `GET /api/home` | User | Trang chủ |
| Khách hàng | `GET /api/customers?q=` | User | Tìm khách |
| | `GET /api/customers/{cid}` | User | Hồ sơ 360 |
| | `GET /api/customers/{cid}/reco` | User | Gợi ý |
| | `GET /api/customers/{cid}/graph` | User | Quan hệ trên đồ thị tri thức |
| | `POST /api/customers/{cid}/feedback` | User | Phản hồi gợi ý |
| | `GET /api/demo/clients`, `GET /api/demo/offers/{cid}`, `POST .../event` | User | Xem trước kênh số của khách demo |
| | `POST /api/assistant` | User | Trợ lý AI (SSE) |
| Marketing | `GET /api/campaign/{product}`, `.../csv` | User | Chiến dịch |
| | `GET /api/santander` | User | Gợi ý trên Santander |
| | `GET /api/mlops`, `/online`, `/reports`, `/runs/{run_id}` | User | Vòng đời mô hình |
| | `POST /api/mlops/runs/{run_id}/approve` | Approver | Duyệt champion |
| | `POST /api/mlops/versions/{version}/rollback` | Approver | Quay về bản cũ |
| Rủi ro | `GET /api/compliance` | User | Tổng quan tuân thủ |
| | `GET /api/aml/alerts`, `/{alert_id}` | User | Cảnh báo rửa tiền |
| | `GET /api/aml/sanctions` | User | Trùng tên cấm vận |
| | `GET /api/fraud` | User | Gian lận thẻ |
| Dữ liệu | `GET /api/data/catalog` | User | Danh mục |
| | `GET /api/data/table/{db}/{table}` | User | Chi tiết bảng |
| | `GET /api/data/lineage?node=` | Platform | Dòng dữ liệu |
| | `POST /api/data/query/classify` | Platform | Phân loại câu ghi |
| | `POST /api/data/query` | User (chế độ ghi: Operator) | Khởi chạy truy vấn |
| | `GET /api/data/query/{qid}`, `POST .../cancel`, `GET .../csv` | User | Trạng thái, huỷ, tải |
| Báo cáo | `GET /api/reports`, `GET /api/reports/item?id=` | Platform | Danh sách, nội dung |
| Giám sát | `GET /api/monitor/overview`, `/runs`, `/freshness`, `/streaming`, `/cost`, `/spark`, `/audit` | Platform | 7 tab |
| | `POST /api/monitor/cost/stream-usage` | Operator | Đo CPU streaming |
| | `GET /api/monitor/cost/stream-usage/{command_id}` | Platform | Kết quả đo |
| Workspace | `GET /api/ws/jobs`, `/{job_id}`, `/{job_id}/runs/{run_id}/logs` | Platform | Job, log |
| | `POST /api/ws/jobs/{job_id}/run`, `/validate`, `/pause`, `/resume`, `/runs/{run_id}/stop` | Operator | Thao tác job |
| | `GET /api/ws/jobs/{job_id}/config`, `POST .../config/check` | Platform | Xem, kiểm entry |
| | `POST /api/ws/jobs/{job_id}/config`, `.../config/resync` | Operator | Hotfix, đồng bộ lại |
| | `POST /api/ws/jobs/{job_id}/backfill/plan` | Platform | Kế hoạch backfill |
| | `POST /api/ws/jobs/{job_id}/backfill`, `POST /api/ws/backfill/{bid}/cancel` | Operator | Chạy, dừng backfill |
| | `GET /api/ws/backfill/{bid}` | Platform | Tiến trình |
| | `GET /api/ws/entries` | Platform | Entry |
| | `GET /api/ws/streaming`, `GET .../commands/{command_id}` | Platform | Máy Kafka, kết quả lệnh |
| | `POST /api/ws/streaming/{status, start, stop}` | Operator | Bật tắt streaming |
| | `GET /api/ws/access` | Platform | Phiên AWS |
| | `POST /api/ws/console` | Operator | Link AWS Console |
| Khách | `GET /api/my/account`, `GET /api/my/offers`, `POST /api/my/offers/event` | Customer | Kênh số |
| Đăng nhập | `/auth/login`, `/oauth2callback`, `/auth/logout` | không | OIDC Cognito |
| Proxy | `/grafana/...`, `/kafka-console/...` | Platform | Grafana, Redpanda Console |

---

## 13. Yêu cầu phi chức năng

| Mã | Nhóm | Yêu cầu | Cách đáp ứng | Kiểm chứng |
|---|---|---|---|---|
| NFR-01 | Hiệu năng | Trang rủi ro dưới 3 giây lần đầu, dưới 300 ms lần sau | Truy vấn song song, cache trả bản cũ rồi làm mới nền, nạp sẵn, hỏi trạng thái Athena giãn dần 0,15 → 1 giây | Đo 26/12: các ô rủi ro đã cache trả trong 10–30 ms |
| NFR-02 | Hiệu năng | Không request nào quá 60 giây | SQL bất đồng bộ; backfill, streaming, đo CPU chạy nền và hỏi kết quả | `tests/web/test_sql_async.py` |
| NFR-03 | Bảo mật | Không khoá AWS dài hạn trong ứng dụng | Instance role + assume role + session policy | Rà code, trang Truy cập AWS |
| NFR-04 | Bảo mật | Dữ liệu cá nhân không lộ cho nhân viên | Lake Formation che cột (role analyst); staging không lưu PII | Trang chi tiết bảng, tab Quyền |
| NFR-05 | Bảo mật | Thao tác ghi có người chịu trách nhiệm | Step-up, xác nhận, audit, SourceIdentity | `tests/web/test_web_api.py` (mọi POST ghi cần Operator) |
| NFR-06 | Toàn vẹn | Hai người sửa cùng lúc không ghi đè nhau | `UpdateItem` có điều kiện (409) | `tests/web/test_entries.py` |
| NFR-07 | Toàn vẹn | Backfill rollback được | Mốc snapshot trước / sau trong `_ops/backfill/` | `tests/web/test_lineage_quality_backfill.py` |
| NFR-08 | Toàn vẹn | Luồng staging không mất, không trùng | Offset trong snapshot Iceberg; upsert idempotent | `tests/streaming/`, kiểm SIGKILL trên máy thật |
| NFR-09 | Sẵn sàng | Một nguồn hỏng không làm hỏng trang | `_safe` trả khối rỗng + log | Test từng khối |
| NFR-10 | Chi phí | Dưới 80 USD/tháng | Trang Chi phí: dự báo, máy đang chạy, nhóm nguồn, CPU nhàn rỗi; streaming chạy trên máy sẵn có | Dự báo tháng 12: 77,97 USD |
| NFR-11 | Quan sát | Biết ai làm gì, job nào lỗi, dữ liệu có tươi không | Nhật ký, Giám sát 7 tab, watchdog + email, Grafana độ trễ | Ảnh mục 9.7 |
| NFR-12 | Kiểm thử | Mỗi PR chạy test | CI: pytest Python 3.9 + 3.12, tsc + build React, dựng thử image | GitHub Actions |
| NFR-13 | Khả năng dùng | Tiếng Việt, đọc được trên máy chiếu | Giao diện, lỗi, gợi ý bằng tiếng Việt; biểu đồ một trục, có bảng số | Ảnh mục 6, 9 |

---

## 14. Kiểm thử và truy vết

| UC | Test tự động (repo ETL) | Kiểm trên hệ thống thật |
|---|---|---|
| UC-03, UC-04, UC-05 | `tests/web/test_web_api.py`, `test_modes.py`, `test_user_state.py` | Kịch bản 1 |
| UC-06 | `tests/agent/test_agent.py`, `test_eval.py` | Hỏi đáp trên dev |
| UC-07 đến UC-10 | `tests/web/test_web_risk.py`, `test_web_cache.py` | Kịch bản 2 |
| UC-11, UC-16 | `tests/web/test_sql_async.py`, `test_sql_write.py` | Ghi / chặn trong `sandbox` ngày 26/12 |
| UC-12, UC-19 | `tests/web/test_monitor.py`, `test_group_cost.py`, `test_stage.py` | Đo CPU máy Kafka, chi phí nhóm nguồn |
| UC-13 | `tests/web/test_workspace.py`, `test_web_workspace_api.py` | Chạy, tạm dừng job trên dev |
| UC-14 | `tests/web/test_entries.py`, `tests/deploy/` | Hotfix `src.cnb_czk_rates` rồi đồng bộ lại (kịch bản 4) |
| UC-15, luồng staging | `tests/streaming/test_streaming.py` | Bật luồng, đối chiếu Athena / DynamoDB, SIGKILL |
| UC-17, UC-18 | `tests/web/test_lineage_quality_backfill.py` | Kế hoạch backfill `cards_authorization` |
| UC-20 | `tests/web/test_web_api.py` (mlops) | Vòng gợi ý hằng tuần |
| UC-21 | `tests/web/test_reports.py` | 41 báo cáo trên dev |
| Quyền mọi route | `tests/web/test_web_api.py` (route-auth: mọi POST ghi cần Operator, staff bị 403) | |

---

## 15. Giới hạn và hướng phát triển

- **Một tiến trình uvicorn:** truy vấn và backfill đang chạy mất khi khởi động lại. Muốn chạy nhiều tiến trình thì
  phải chuyển trạng thái sang DynamoDB.
- **Dòng dữ liệu khai tay cho transform:**
  - thêm transform phải khai trong `apps/web/lineage.py` (test báo nếu bảng không có trong Glue);
  - chưa có lineage mức cột;
  - chưa vẽ luồng staging `stg_stream`.
- **Câu đã lưu của SQL editor nằm ở trình duyệt:** chưa dùng chung giữa các máy.
- **`SHOW CREATE TABLE` không chạy trên bảng Iceberg** (giới hạn của Athena): ứng dụng giải thích thay vì báo lỗi khó hiểu.
- **Đo CPU streaming là ảnh chụp 30 giây,** không phải chuỗi liên tục.
- **Luồng staging:**
  - `stream-txn-state` mới có trạng thái `AUTHORIZED`; chargeback trễ chưa được nối vào;
  - lần đọc đầu của `stream-dynamo` sau thời gian dài tắt có thể mất vài phút (lần đầu ngày 26/12: 45.713 giao dịch, 114 giây).
- **Ảnh minh hoạ chụp ở chế độ local** (không đăng nhập), nên góc dưới ghi "máy cá nhân". Trên máy chủ, chỗ đó ghi tên và nhóm thật.
- **Các mục P2 của review 12-26** để sau demo (xem `etl/KE-HOACH-SAU-REVIEW.md`).
