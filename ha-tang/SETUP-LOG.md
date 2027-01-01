# Nhật ký dựng hạ tầng — trạng thái, việc cần làm, cách chạy lại

Tài liệu **sống**. Mỗi lần chạy xong một bước thì cập nhật bảng trạng thái ở
mục 2 và thêm dòng vào nhật ký sự cố ở mục 6 nếu có lỗi.

Mở tài liệu này ra là biết ngay: đang ở đâu, làm gì tiếp, và vì sao.

| | |
|---|---|
| Tài khoản AWS | `439024108643` (chưa có alias) |
| Region | `ap-southeast-1` (Singapore) |
| IAM user | `namth` · MFA `thinkpad` |
| Role Terraform dùng | `TerraformAdmin` (AdministratorAccess) |
| Repo GitHub | `trinhnam1537/lakehouse_ontology_project` |
| IP public hiện tại | `118.70.42.56` — **IP động; đã đổi 1 lần hôm 09-26** |
| Cập nhật lần cuối | 2026-12-20 (17:30Z một app 3 chế độ PR #52/#54, dừng streaming/Neptune/portal); 2026-12-20 (07:40Z tắt streaming, Neptune, portal sau demo; bật lịch 8 bảng core banking 19:00 VN); 2026-12-20 (cảnh báo email + backup PR #50 apply có chọn lọc, dựng lại máy Kafka, sửa venv sink, bật demo); 2026-12-13 (tắt lịch gợi ý tuần, deploy lại app trước demo); 2026-12-12 (tắt lịch gợi ý tuần tới sau demo, khôi phục mục app nhân viên mới); 12-10 (portal nhân viên bản `8ae7f37`); 12-07 (Reco API hardening + fallback, bảo trì Iceberg chạy thật 4 tầng và lịch hằng tuần, LF khách reco_fallback, gỡ tfstate bootstrap khỏi git) |

---

## 1. Bức tranh tổng — đang làm gì và vì sao

> Rà lại 2026-11-19. Hạ tầng nền (tầng 1-3) và các bước dở của tuần 3 (B, F, G, H, I, J) **đã xong hết**; mục 3.A-3.J
> chỉ còn giá trị tra cứu / chạy lại. Công việc hiện tại nằm ở tầng ứng dụng (repo ETL): đánh giá agent, hệ gợi ý v2.

```
Tầng 1 · Danh tính             ✅ IAM user + role + MFA; một lần MFA cho mọi profile (docs/iam/assume-all.ps1)
Tầng 2 · Nền tảng state        ✅ bucket state + OIDC GitHub; state bootstrap đã commit
Tầng 3 · Hạ tầng dev           ✅ VPC, S3 lakehouse, Glue, Athena, DynamoDB, Budgets, máy nguồn EC2 spot
Tầng 4 · Dữ liệu               ✅ sourcing -> silver (10 database, 36 bảng Iceberg) -> gold / pre-train / onto
Tầng 5 · Governance            ✅ Lake Formation lockdown, 3 persona (DE, analyst che PII, khách client-2 lọc dòng)
Tầng 6 · Streaming             ⏸ Redpanda SASL -> ClickHouse -> Grafana chạy được; TẮT từ 11-18 (tiết kiệm)
Tầng 7 · Đồ thị                ✅ Neptune theo phiên (bật khi cần, TẮT sau khi dùng)
Tầng 8 · Ứng dụng (repo ETL)   ← đang ở đây: agent + đánh giá, hệ gợi ý v2, portal
```

---

## 2. Bảng trạng thái

### Đã xong

| # | Việc | Ngày | Kết quả kiểm chứng |
|---|---|---|---|
| 1 | Cài Terraform CLI | 09-13 | `terraform version` → v1.16.2 |
| 2 | Cài AWS CLI | sẵn có | v2.27.35 |
| 3 | IAM user `namth` + MFA `thinkpad` | 09-22 | `list-mfa-devices` có 1 device |
| 4 | Profile `fingraph-base` | 09-22 | `get-caller-identity` → `user/namth` |
| 5 | Role `TerraformAdmin` + trust policy MFA | 09-22 | assume thành công |
| 6 | Gắn `AdministratorAccess` vào role | 09-23 | `list-attached-role-policies` có 1 policy |
| 7 | Inline policy `AssumeTerraformAdmin` cho user | 09-22 | `list-user-policies` có |
| 8 | Gỡ `AdministratorAccess` khỏi user | 09-22 | không còn trong danh sách |
| 9 | Profile `fingraph` (assume + MFA) | 09-22 | `--profile fingraph` ra `assumed-role/...` |
| 10 | `terraform fmt` toàn repo | 09-13 | `fmt -check` không báo file nào |
| 11 | `terraform validate` dev/prd/bootstrap | 09-13 | Success; cả 3 thư mục đã có `.terraform` |
| **A** | **Bootstrap apply** — bucket state + OIDC + role CI | **09-24** | state có đủ 8 resource, serial 13 |
| **C** | Điền `backend.tf` cho dev + prd | **09-24** | `fmt -check` parse sạch sau khi sửa dấu ngoặc kép |
| **D** | Điền `admin_cidrs = ["118.70.84.75/32"]` | **09-24** | có trong `terraform.tfvars` dòng 16 |
| **E** | **`dev` apply — hạ tầng thật đã chạy** | **09-26** | `terraform output` ra đủ 14 giá trị |
| **E2** | Sinh `.env` | **09-26** | `.env` có `KAFKA_BOOTSTRAP=10.0.0.8:19092`; `git check-ignore` xác nhận bị chặn |
| 12 | Cài Session Manager plugin | **09-26** | `session-manager-plugin --version` → 1.2.835.0 |
| **B** | Commit state bootstrap | trước 11-19 | `git ls-files terraform/bootstrap` có `terraform.tfstate` |
| **F** | Xác nhận email SNS | trước 11-19 | `sns list-subscriptions`: subscription email có ARN thật (không còn `PendingConfirmation`) |
| **G** | Kafka topic + broker | 10-31 / 11-18 | Redpanda SASL chạy, topic `card.authorizations`; streaming tắt 11-18 |
| **H** | GitHub: OIDC + environment `dev`, `prd` | trước 11-19 | `gh run list`: Terraform Plan chạy thành công trên PR và `main` (11-19) |
| **I** | Dọn quyền thừa của `namth` | trước 11-19 | `list-attached-user-policies` chỉ còn `IAMUserChangePassword`; inline chỉ `AssumeTerraformAdmin` |
| **J** | Commit + push | liên tục | mọi thay đổi đi qua PR (mới nhất #17, 11-19) |

### Hạ tầng dev đang chạy

| | |
|---|---|
| VPC | `vpc-0a0c79ed11a1f0393` |
| Private subnet | `subnet-0d4696b0a9764fdb2`, `subnet-0fef8ff8ab364158e` |
| EC2 Kafka | `i-08344a15b87b2a95a` · riêng `10.0.0.8:19092` · công cộng `47.130.2.120` |
| Lakehouse | `fingraph-lakehouse-dev-439024108643` |
| Glue databases | `track_a_bronze/silver/gold/onto`, `ops` |
| Athena workgroup | `fingraph-dev` |
| DynamoDB | `fingraph-dev-hot` |
| SNS | `fingraph-dev-alerts` |

> IP công cộng và IP riêng **đổi mỗi lần EC2 được tạo lại** (spot bị thu hồi).
> Sau mỗi lần đó chạy `.\scripts\gen-env.ps1` để cập nhật `.env`.

### Cần làm — theo đúng thứ tự (cập nhật 11-19)

| # | Việc | Vì sao | Ghi chú |
|---|---|---|---|
| 1 | **Tắt Neptune sau mỗi phiên** (`scripts/neptune-session.ps1 stop`) | ~0,14 USD/giờ, quên là ~100 USD/tháng | 11-22 15:3x: **TẮT** (`stopped`), đồ thị mới đã nạp (`LOAD_COMPLETED`). Dừng quá 7 ngày AWS tự bật lại: chạy lại `stop` trước 11-29. Bật lại cho demo: `start -Profile fingraph-mcp` (khoảng 25 phút, không cần `load` vì dữ liệu giữ trong cụm) |
| 2 | Apply `streaming_autostart = false` khi tiện | Để spot bị thay không tự bật lại luồng | Apply dựng lại EC2 (EBS giữ) |
| 3 | Streaming **TẮT lại 11-22 15:27** (`streaming.sh stop`; lô cuối SUCCESS 15:22, 469 bản ghi; lần chạy bị dừng chưa đọc tin, offset giữ). Bật lại trước demo, **trong vòng 7 ngày** (retention topic): trước 11-29 | So cảnh báo ClickHouse với backtest | Phải bật trong 7 ngày (retention topic) |
| 4 | ~~Apply LF lọc dòng `track_a_gold.reco_topk_berka` cho persona khách~~ **XONG 11-22** | Khách xem gợi ý của chính mình (portal, agent) | Filter `cust_client_2_reco_topk_berka` (`client_id = '2'`); persona khách đọc đúng 1 dòng |

---

## 3. Chi tiết từng bước

> **Trước mọi lệnh `terraform`** phải nạp credential. Credential sống 1 giờ.
>
> ```powershell
> cd D:\hust_materials\Do_an_Trinh_hai_nam\Hai_nam_graduation_project
> . .\scripts\iam\assume.ps1
> ```
>
> Dấu chấm đầu dòng là bắt buộc. Kiểm tra còn hạn:
> `aws sts get-caller-identity` → ra `assumed-role/TerraformAdmin/...`

---

### 3.A — Bootstrap apply

**Để làm gì.** Tạo ba thứ nền móng:

| Resource | Dùng để |
|---|---|
| S3 bucket `fingraph-tfstate-439024108643` | Chứa state của dev và prd. State là bản ghi "Terraform đang quản lý những gì" — để trên S3 thì máy nào cũng dùng được và CI chạy được |
| OIDC provider `token.actions.githubusercontent.com` | Cho AWS tin tưởng token của GitHub Actions |
| IAM role `fingraph-github-actions` | Danh tính CI dùng — **không có access key nào** |

Đây là thư mục Terraform duy nhất dùng **local state**, vì chính nó đang tạo
ra cái bucket để chứa state. Con gà quả trứng.

**Lệnh.**

```powershell
cd D:\hust_materials\Do_an_Trinh_hai_nam\Hai_nam_graduation_project
. .\scripts\iam\assume.ps1
cd terraform\bootstrap
terraform apply   # bien doc tu terraform.tfvars (github_repo + 2 ID) — khong truyen -var
```

**Đọc plan trước khi gõ `yes`.** Dòng cuối phải là:

```
Plan: 8 to add, 0 to change, 0 to destroy.
```

Tám resource: bucket + 3 cấu hình của nó (versioning, mã hoá, chặn public
access), OIDC provider, IAM role, 2 policy gắn vào role. Thấy số khác 8 hoặc
có `to destroy` thì dừng lại.

Gõ đủ chữ `yes` rồi Enter. `y` không được chấp nhận.

**Kiểm chứng.**

```powershell
terraform output
```

Phải ra:

```
github_actions_role_arn = "arn:aws:iam::439024108643:role/fingraph-github-actions"
tfstate_bucket          = "fingraph-tfstate-439024108643"
```

**Chép lại hai giá trị này** — bước C và H cần.

**Nếu lỗi.** `AccessDenied` → kiểm tra role còn quyền không:
`aws iam list-attached-role-policies --role-name TerraformAdmin --profile fingraph`.
`ExpiredToken` → chạy lại `. .\scripts\iam\assume.ps1` rồi apply tiếp; apply
idempotent nên tạo nốt phần thiếu, không tạo trùng.

---

### 3.B — Commit state bootstrap

**Để làm gì.** File `terraform/bootstrap/terraform.tfstate` là **ngoại lệ duy
nhất** trong repo được commit. Lý do: nó chỉ chứa tên bucket và ARN role,
không có bí mật; và nếu mất nó thì Terraform không còn biết bucket state là
của mình, bạn sẽ phải import thủ công.

`.gitignore` đang chặn `*.tfstate`, nên phải dùng `-f`.

```powershell
cd D:\hust_materials\Do_an_Trinh_hai_nam\Hai_nam_graduation_project
git add -f terraform/bootstrap/terraform.tfstate
git add terraform/bootstrap/.terraform.lock.hcl
git commit -m "bootstrap: tao S3 state bucket va GitHub OIDC role"
```

---

### 3.C — Điền `backend.tf`

**Để làm gì.** Hiện `backend.tf` của dev và prd đang là
`fingraph-tfstate-REPLACE_ACCOUNT_ID` — một placeholder. Phải thay bằng tên
bucket thật thì `terraform init` mới tìm thấy nơi lưu state.

Sửa **cả hai file**:

- `terraform/envs/dev/backend.tf` dòng 14
- `terraform/envs/prd/backend.tf` dòng 14

```hcl
bucket = "fingraph-tfstate-439024108643"
```

Hai file khác nhau ở dòng `key` (`envs/dev/...` và `envs/prd/...`) — **giữ
nguyên**. Chính dòng đó làm state hai môi trường tách biệt, nên
`terraform destroy` ở dev không bao giờ chạm tới prd.

---

### 3.D — Điền `admin_cidrs`

**Để làm gì.** Đây là danh sách IP được phép truy cập broker Kafka và
Redpanda Console. Để rỗng thì security group không mở cổng nào cho máy bạn,
và bạn không xem được topic lúc debug.

**Tuyệt đối không điền `0.0.0.0/0`** — đó là phơi broker ra toàn Internet.

Lấy IP hiện tại:

```powershell
(Invoke-RestMethod -Uri "https://ifconfig.me/ip").Trim()
```

> Đừng dùng `curl ifconfig.me` trong PowerShell 5.1 — `curl` ở đó là alias
> của `Invoke-WebRequest`, trả về object chứ không phải chuỗi.

Sửa `terraform/envs/dev/terraform.tfvars` dòng 16:

```hcl
admin_cidrs = ["118.70.84.75/32"]
```

**IP nhà là IP động.** Vài ngày nữa Console không vào được thì chạy lại lệnh
trên, cập nhật tfvars, `terraform apply`. Đây là phiền toái có chủ ý, đổi lấy
việc không mở broker ra Internet.

---

### 3.E — Dev apply

**Để làm gì.** Dựng hạ tầng thật của tuần 3. Mười lăm phút này tạo ra:

| Nhóm | Gồm | Ghi chú |
|---|---|---|
| Mạng | VPC, 2 public + 2 private subnet, S3 Gateway Endpoint, security group | Endpoint S3 miễn phí; **không** tạo NAT Gateway |
| Lưu trữ | S3 `fingraph-lakehouse-dev-439024108643` + lifecycle + bố cục prefix | |
| Catalog | 5 Glue database (`track_a_bronze/silver/gold/onto`, `ops`) | Lake Formation đang tắt |
| Xử lý | IAM role Glue + 2 Glue job + upload 3 script PySpark lên S3 | Streaming đang tắt |
| Phục vụ | Athena workgroup (trần 10 GB/truy vấn), DynamoDB on-demand | |
| Kafka | EC2 t3.medium **spot** + EBS 50 GB + docker compose | |
| Ops | SNS topic, AWS Budgets 80 USD, cảnh báo Glue job lỗi | |

> **Từ bước này bắt đầu tốn tiền.** EC2 spot + EBS khoảng **12–15 USD/tháng**
> nếu để chạy liên tục. Mọi thứ còn lại gần như bằng không khi không dùng.
> Ba công tắc đắt tiền (`enable_streaming`, `enable_nat_gateway`,
> `kafka_use_spot=false`) đều đang ở trạng thái rẻ nhất — đừng bật.

**Lệnh.**

```powershell
cd D:\hust_materials\Do_an_Trinh_hai_nam\Hai_nam_graduation_project
. .\scripts\iam\assume.ps1
cd terraform\envs\dev
terraform init -reconfigure
```

Cờ `-reconfigure` là bắt buộc. Lần init trước dùng `-backend=false` nên
Terraform chưa có backend nào; giờ đổi sang S3, cờ này bảo nó lấy cấu hình
mới trong `backend.tf` và bỏ qua cấu hình đã cache, thay vì hỏi có migrate
state cũ hay không.

> **`terraform init` HỎI bạn nhập giá trị?** Ví dụ hiện dòng
> `key` / `Enter a value:` — nghĩa là `backend.tf` **lỗi cú pháp**, Terraform
> không đọc được giá trị nên phải hỏi. **Đừng gõ gì vào đó.** Bấm Ctrl+C,
> mở `backend.tf` kiểm tra dấu ngoặc kép, rồi init lại. Xem sự cố 09-24 ở
> mục 6.

```powershell
terraform plan
```

**Đọc kỹ plan.** Dòng cuối phải có `0 to destroy`. Xem qua danh sách resource
xem có gì bất ngờ không — đây là thói quen cần rèn từ đầu, vì đến tuần 8 khi
sửa bảng Iceberg, chính dòng `to destroy` sẽ cảnh báo bạn sắp mất dữ liệu.

```powershell
terraform apply
```

Khoảng 4–6 phút. EC2 và VPC endpoint là phần lâu nhất.

**Kiểm chứng.**

```powershell
terraform output
```

Chép lại `kafka_bootstrap_servers` và `private_subnet_ids` — tuần 12 dựng
Luồng B (Databricks) sẽ cần.

**Nếu lỗi.**

| Lỗi | Nguyên nhân | Xử lý |
|---|---|---|
| `EBS volume ... different AZ` | `availability_zone` trong tfvars khác AZ của subnet | Kiểm tra `availability_zone = "ap-southeast-1a"` |
| `BucketAlreadyExists` | Tên bucket trùng toàn cầu | Đổi `project_name` trong tfvars |
| `InvalidSpotInstanceRequest` | Hết capacity spot ở AZ đó | Đổi `availability_zone`, hoặc đặt `kafka_use_spot = false` |
| Treo ở `aws_instance.kafka` rồi timeout | user_data lỗi | Vào máy bằng SSM, xem `/var/log/cloud-init-output.log` |

---

### 3.E2 — Sinh `.env`

**Để làm gì.** Producer Python, FastAPI và docker compose đều cần biết
bootstrap servers của Kafka, tên bucket, tên bảng DynamoDB… Những giá trị này
chỉ tồn tại sau khi apply, và **đổi mỗi lần EC2 được tạo lại**.

Chép tay từ terminal sang `.env` là nguồn lỗi kinh điển: sai một ký tự thì
producer báo `connection refused` và bạn mất cả buổi tìm. Nên sinh tự động từ
`terraform output`.

```powershell
cd D:\hust_materials\Do_an_Trinh_hai_nam\Hai_nam_graduation_project
.\scripts\gen-env.ps1              # dev -> .env
.\scripts\gen-env.ps1 -Env prd     # prd -> .env.prd
```

**Chạy lại script này sau mỗi `terraform apply`** — nhất là khi EC2 Kafka bị
thu hồi spot và dựng lại, vì IP riêng sẽ khác.

Script **giữ nguyên** các giá trị bí mật bạn đã tự điền (`BINANCE_API_KEY`,
`DBX_TOKEN`, `DATA_BACKEND`…) và chỉ ghi đè phần lấy từ Terraform.

**Kiểm chứng.**

```powershell
Get-Content .env | Select-String "KAFKA_BOOTSTRAP|LAKEHOUSE_BUCKET"
git check-ignore .env      # phai in ra ".env" = dang bi chan
```

| File | Commit? | Vai trò |
|---|---|---|
| `.env.example` | ✅ có | Bản mẫu, giá trị giả, để người khác biết cần những biến gì |
| `.env` | ❌ không | Giá trị thật, `.gitignore` đã chặn |
| `.env.prd` | ❌ không | Cũng bị chặn bởi `.env.*` |

> **Bí mật thật nên nằm ở Secrets Manager**, không phải `.env`. IAM role của
> EC2 đã được cấp `secretsmanager:GetSecretValue` cho prefix `fingraph/*`.
> Ba dòng `BINANCE_*` / `FINNHUB_*` trong `.env` chỉ dành cho lúc chạy thử
> producer trên máy cá nhân.

---

### 3.F — Xác nhận email cảnh báo

**Để làm gì.** Terraform tạo được SNS subscription nhưng **không xác nhận
thay bạn được** — AWS bắt buộc người nhận tự bấm link. Chưa bấm thì
subscription ở trạng thái `PendingConfirmation` và **mọi cảnh báo vượt ngân
sách sẽ không tới**.

Đây là cách bạn biết mình lỡ để Glue Streaming chạy qua đêm. Đừng bỏ qua.

1. Mở hộp thư `trinhnama31609@gmail.com` (kiểm tra cả thư mục Spam)
2. Tìm mail từ AWS Notifications, tiêu đề `AWS Notification - Subscription Confirmation`
3. Bấm **Confirm subscription**

**Kiểm chứng.**

```powershell
aws sns list-subscriptions-by-topic `
  --topic-arn (terraform output -raw alerts_topic_arn) `
  --profile fingraph
```

`SubscriptionArn` phải là một ARN thật, không phải chuỗi `PendingConfirmation`.

---

### 3.G — Kiểm tra Kafka

**Để làm gì.** Xác nhận EC2 không chỉ "đã tạo" mà thực sự đang chạy Redpanda,
và tạo topic để tuần sau producer có chỗ ghi vào.

**Vào máy — không cần SSH key, không mở port 22:**

```powershell
aws ssm start-session --target (terraform output -raw kafka_instance_id) --profile fingraph
```

Trong phiên SSM:

```bash
sudo docker compose -f /opt/fingraph/docker-compose.yml ps
sudo docker exec -it fingraph-redpanda-1 rpk cluster health
```

`Healthy: true` là đạt. Tạo ba topic theo bảng 1.1 của tài liệu thiết kế:

```bash
sudo docker exec -it fingraph-redpanda-1 rpk topic create fingraph.trades -p 12
sudo docker exec -it fingraph-redpanda-1 rpk topic create fingraph.quotes -p 6
sudo docker exec -it fingraph-redpanda-1 rpk topic create fingraph.dlq -p 1
sudo docker exec -it fingraph-redpanda-1 rpk topic list
```

Số phân vùng quyết định trần song song của consumer — **chốt một lần, đừng
đổi giữa chừng**, vì đổi là phải tạo lại topic và mất dữ liệu đang có.

**Console — dùng SSM port forwarding, đừng mở cổng:**

```powershell
.\scripts\console.ps1          # Console -> http://localhost:8080
.\scripts\console.ps1 -Kafka   # broker  -> localhost:19092 (cho rpk tu may)
.\scripts\console.ps1 -Admin   # admin   -> http://localhost:9644
```

Cửa sổ này phải để mở trong lúc dùng; Ctrl+C để dừng.

Cách này **không phụ thuộc IP nhà** và không phơi cổng nào ra Internet — kênh
đi qua AWS API, xác thực bằng IAM + MFA, và mọi phiên đều vào CloudTrail.

Vẫn có thể vào thẳng `http://<kafka_public_ip>:8080` nếu IP máy bạn đang nằm
trong `admin_cidrs`. Nhưng IP nhà là IP động: hôm 09-26 nó đã đổi từ
`118.70.84.75` sang `118.70.42.56` và Console lập tức không vào được. Mỗi lần
như vậy phải lấy IP mới, sửa `terraform.tfvars`, rồi `terraform apply`:

```powershell
(Invoke-RestMethod -Uri "https://ifconfig.me/ip").Trim()
```

**Nếu SSM không kết nối được.** Đợi 2–3 phút sau khi EC2 khởi động — agent
SSM cần thời gian đăng ký. Quá 5 phút mà vẫn không được thì user_data đã lỗi.

---

### 3.H — Cấu hình GitHub

**Để làm gì.** Bật CI/CD: mọi thay đổi hạ tầng từ giờ đi qua PR → plan tự
động dán vào PR → review → merge → apply. Đây cũng là nội dung một mục trong
luận văn.

**1. Repo variable.** Settings → Secrets and variables → **Actions** → tab
**Variables** → New repository variable:

```
Name  : AWS_ROLE_ARN
Value : arn:aws:iam::439024108643:role/fingraph-github-actions
```

> Đặt ở **Variables**, không phải Secrets. ARN không phải bí mật, và để ở
> Variables thì log CI đọc được — tiện debug.

**2. Environment cho prd.** Settings → **Environments** → New environment →
tên `prd` → **Configure environment** → tích **Required reviewers** → chọn
chính bạn → **Save protection rules**.

> **VƯỚNG MẮC (kiểm tra 09-26):** repo `trinhnam1537/lakehouse_ontology_project`
> đang **private**, mà **Required reviewers là tính năng trả phí với repo
> private**. Trên gói Free bạn tạo được Environment nhưng phần protection
> rules bị khoá.
>
> Ba hướng:
>
> | Hướng | Chi phí | Ghi chú |
> |---|---|---|
> | **GitHub Student Developer Pack** | miễn phí | education.github.com/pack — tặng Pro cho sinh viên. Cần email trường hoặc thẻ SV. Duyệt vài ngày. **Khuyên dùng** |
> | Chuyển repo sang **public** | miễn phí ngay | Protection rules miễn phí với repo public. Lưu ý `bootstrap/terraform.tfstate` lộ AWS account ID — không phải bí mật nhưng là thông tin do thám |
> | Bỏ qua | — | Workflow prd đã dùng `workflow_dispatch` nên **không bao giờ tự chạy**; đó đã là một cổng thủ công |
>
> Với đồ án một người, required reviewers nghĩa là bạn tự duyệt chính mình —
> giá trị thực tế thấp, giá trị chính là để trình bày quy trình trong luận văn.
> Nếu chưa có Pro, cứ tạo environment `prd` (không có protection rule) rồi
> ghi rõ giới hạn này trong chương CI/CD.

**3. Kiểm chứng.** Tạo một nhánh, sửa một comment trong file `.tf`, mở PR.
Workflow `Terraform Plan` phải chạy và dán kết quả plan vào PR.

---

### 3.I — Dọn quyền thừa

**Để làm gì.** User `namth` vẫn còn hai policy:

```
AdministratorAccess-AWSElasticBeanstalk
AdministratorAccess-Amplify
```

Hai policy này rộng hơn tên gọi — chúng cho phép cả thao tác IAM trên role.
Bằng chứng cụ thể: ngày 09-23, lệnh `attach-role-policy` chạy được bằng
profile `fingraph-base`, dù `AssumeTerraformAdmin` không hề cấp quyền đó.

Còn chúng thì mục tiêu của cả mô hình — "access key trên ổ đĩa gần như vô
dụng nếu bị lộ" — **chưa đạt được**.

```powershell
aws iam detach-user-policy --user-name namth `
  --policy-arn arn:aws:iam::aws:policy/AdministratorAccess-AWSElasticBeanstalk `
  --profile fingraph

aws iam detach-user-policy --user-name namth `
  --policy-arn arn:aws:iam::aws:policy/AdministratorAccess-Amplify `
  --profile fingraph
```

> Dùng profile `fingraph` (qua role), vì `fingraph-base` sắp mất quyền IAM.

**Kiểm chứng — đây là phép thử quan trọng nhất của mô hình:**

```powershell
aws iam list-attached-user-policies --user-name namth --profile fingraph
# chi con IAMUserChangePassword

aws s3 ls --profile fingraph-base
# PHAI bao AccessDenied
```

Lệnh thứ hai báo `AccessDenied` nghĩa là: kẻ nào lấy được access key trên ổ
đĩa của bạn cũng không làm được gì nếu không có mã MFA. Đó là kết quả cần
đạt, và là thứ đáng chụp màn hình cho chương bảo mật.

**Làm sau cùng**, vì trước đó vài lệnh trong tài liệu này vẫn dùng
`fingraph-base`.

---

### 3.J — Commit và push

**Để làm gì.** Lịch sử git là bằng chứng quá trình làm việc, và tuần 15 khi
viết luận văn bạn sẽ cần nó để dựng lại timeline.

```powershell
cd D:\hust_materials\Do_an_Trinh_hai_nam\Hai_nam_graduation_project
git add .
git commit -m "tuan 3: ha tang dev (VPC, S3, Glue Catalog, Kafka, ops)"
git push -u origin main
```

**Kiểm tra trước khi push** là không có bí mật nào lọt ra:

```powershell
git diff --cached --stat
git log --all --full-history -- "**/credentials" "**/*.pem" "**/*.tfstate"
```

`.gitignore` đã chặn `*.tfstate` (trừ bootstrap đã `add -f` có chủ ý),
`.venv/`, `data/`, `*.pem`.

---

## 4. Sau khi xong — tuần 4 trở đi

### Xác minh nguồn dữ liệu (việc của tuần 1, làm bù 09-26)

```powershell
python producers\check_sources.py
```

Kết quả từ IP Việt Nam `118.70.42.56`, **7/7 nguồn dùng được**:

| Nguồn | Độ trễ | Kết quả |
|---|---|---|
| Binance REST · ping, trades | 170–340 ms | HTTP 200 |
| Binance public data (`data-api.binance.vision`) | 390 ms | HTTP 200 |
| **Binance WebSocket** `wss://stream.binance.com:9443` | 680 ms | Kết nối được, có bản tin thật |
| GLEIF | 840 ms | HTTP 200 |
| SEC EDGAR | 580 ms | HTTP 200 |
| FRED | 420 ms | HTTP 200 |

**Đã chạy lại trên EC2 Singapore (09-26): 7/7 nguồn cũng đều dùng được.**
Binance **không** chặn `ap-southeast-1` — kế hoạch producer giữ nguyên, không
phải đổi sang Finnhub.

Cách chạy trên EC2 (base64 để khỏi phải escape dấu nháy và xuống dòng):

```powershell
$b64 = [Convert]::ToBase64String([System.IO.File]::ReadAllBytes("producers\check_sources.py"))
$payload = @{ commands = @("echo $b64 | base64 -d > /tmp/chk.py", "python3 /tmp/chk.py") } |
           ConvertTo-Json -Compress -Depth 4
$f = "$env:TEMP\ssm-chk.json"
[System.IO.File]::WriteAllText($f, $payload, (New-Object System.Text.UTF8Encoding($false)))
aws ssm send-command --instance-ids i-08344a15b87b2a95a `
  --document-name AWS-RunShellScript --parameters "file://$f" --profile fingraph
```

### So sánh độ trễ hai vị trí — số liệu dùng được cho luận văn

| Nguồn | Từ VN `118.70.42.56` | Từ EC2 SG `47.130.2.120` |
|---|---|---|
| Binance ping | 338 ms | **102 ms** |
| Binance trades | 171 ms | **99 ms** |
| SEC EDGAR | 580 ms | **245 ms** |
| FRED | 424 ms | **36 ms** |
| GLEIF | 837 ms | 1085 ms |
| Binance WebSocket | 678 ms | 976 ms |

Binance nhanh hơn 2–3 lần từ Singapore. Đây là luận cứ cho quyết định đặt
producer cạnh sàn thay vì chạy trên máy cá nhân.

### Ràng buộc: EC2 chạy Python 3.9.25

Bản Python hệ thống của Amazon Linux 2023. Producer phải tương thích 3.9:
không dùng `match`, không dùng `int | None` ở runtime nếu thiếu
`from __future__ import annotations`.

Hai chi tiết đã xác nhận được, dùng luôn khi viết producer:

- **SEC EDGAR bắt buộc header `User-Agent`** mô tả danh tính (dạng
  `Tên ứng dụng email@example.com`). Thiếu là 403. `requests` của Python
  không tự gắn, phải set thủ công.
- Lược đồ bản tin Binance:
  `{"e":"trade","E":...,"s":"BTCUSDT","t":<id>,"p":"<gia>","q":"<sl>","T":<ms>,"m":bool}`
  → ánh xạ `s`→symbol, `t`→trade_id, `p`→price, `q`→qty, `T`→exchange_ts_ms.

---

| Tuần | Việc | Liên quan repo này |
|---|---|---|
| 4 | Lát cắt mỏng: Kafka → S3 → Iceberg bronze → 1 bảng gold → 1 biểu đồ | Tạo bảng Iceberg bằng Athena (DDL mục 2.3 tài liệu thiết kế) |
| 5–6 | Batch layer: Glue jobs, dbt-athena, silver + gold | Thêm `modules/orchestration/` (Step Functions + EventBridge) |
| 7 | Speed layer: so sánh A1 và A2 | Bật `enable_streaming` + `enable_nat_gateway` **có thời hạn** |
| 8–9 | Ontology: FIBO, GLEIF, job closure | Bật `enable_lake_formation` |
| 10 | API + tầng quan sát | Thêm `modules/api/` (ECS Fargate) và `modules/observability/` |
| 11 | Giao diện React | Thêm `modules/frontend/` (S3 + CloudFront) |

---

### Bổ sung 66 entry sourcing, 10 nguồn API (09-27)

Trước đó tầng sourcing có 5 entry. Nay có **71**: 10 nguồn API, mỗi nguồn một
thư mục con, mỗi bảng của nguồn đó một file.

| Thư mục | Entry | Cần khoá | Ghi chú |
|---|---|---|---|
| `sec/` | 7 | không | `frames_*` trả mảng phẳng — dùng được ngay ở bronze |
| `gleif/` | 7 | không | bảng tham chiếu cho tầng ontology |
| `ssi/` | 7 | không | **danh mục cổ phiếu VN kèm ISIN** — thay `pg_instruments` |
| `binance/` `okx/` | 14 | không | hai sàn, để đối chứng giá |
| `coingecko/` | 7 | không | giá tổng hợp + vốn hoá |
| `treasury/` | 7 | không | nợ công, tỷ giá, đấu thầu trái phiếu |
| `fdic/` | 6 | không | ~27.800 ngân hàng Mỹ + lịch sử sáp nhập |
| `comtrade/` | 6 | không | XNK Việt Nam 2021–2023 |
| `alphavantage/` | 7 | **có** | `enabled: false` cho tới khi tạo secret |

Tất cả để `cdc5` và `schedule.enabled: false` — job được tạo nhưng **không tự
chạy**. Glue job không tốn tiền khi không chạy; bật từng cái sau khi đã xem dữ liệu.

**Hai thay đổi code bắt buộc đi kèm** (thư mục con trước đây không được quét):

- `terraform/modules/sourcing/main.tf` — `fileset(dir, "*.yml")` thành
  `fileset(dir, "**/*.yml")`, và khoá đổi từ `trimsuffix(f, ".yml")` sang
  `trimsuffix(basename(f), ".yml")` vì tên job Glue không chứa được dấu `/`.
  Thêm `terraform_data.unique_entry_names` chặn hai file trùng tên.
- `sourcing/config.py` — `load_all` dùng `os.walk`, và kiểm thêm hai bất biến:
  tên file duy nhất toàn cây, và khoá `name` trùng tên file.

#### Cách chạy lại

```powershell
# 1. Nap credential
. .\docs\iamssume.ps1

# 2. Kiem cu phap moi entry — khong can AWS
python -c "from sourcing.config import load_all; print(len(load_all('sourcing_etl/sources')), 'entry OK')"
# -> 71 entry OK

# 3. Goi that mot entry qua reader — khong can AWS, khong ghi gi
python -c @'
from sourcing.config import load_config
from sourcing.readers.api import ApiReader
cfg = load_config("sourcing_etl/sources/ssi/ssi_group_vn30.yml")
for b in ApiReader(cfg).read(None):
    print(len(b.records), "ban ghi |", list(b.records[0])[:6]); break
'@

# 4. Apply
cd terraform\envs\dev
terraform plan      # ~63 aws_glue_job moi + ~68 dong job_config
terraform apply
```

Bật một job: sửa `schedule.enabled: true` trong file YAML của nó rồi apply.
Bật Alpha Vantage: tạo secret trước.

```powershell
aws secretsmanager create-secret --name fingraph/alphavantage `
  --secret-string '{\"apikey\":\"<KHOA>\"}' --profile fingraph
# roi doi enabled: true trong 7 file sourcing_etl/sources/alphavantage/*.yml
```

#### Kết quả kiểm chứng (09-27)

Gọi thật từng entry qua chính `ApiReader`, lấy một trang:

| Nhóm | Kết quả |
|---|---|
| `ssi_exchange_hose` / `hnx` / `upcom` | 408 / 299 / 818 bản ghi, có `isin` |
| `sec_frames_assets` / `netincome` / `revenues` | 6289 / 6381 / 2206 bản ghi |
| `treasury_*` (7 bảng) | 1000 bản ghi/trang, đều có `record_date` |
| `fdic_*` (6 bảng) | 1000 bản ghi/trang |
| `binance_ticker_24hr` / `okx_tickers_spot` | 3716 / 1415 bản ghi |
| `comtrade_vn_*` | 98–450 bản ghi tuỳ năm |
| `gleif_*` | 200 bản ghi/trang |

59/68 entry API đạt; 7 entry Alpha Vantage bỏ qua vì chưa có khoá.

**Alpha Vantage — miễn phí không giới hạn cho dự án giáo dục.** Bản thường chỉ
25 lần gọi mỗi ngày, không đủ cho 7 entry. Trang `alphavantage.co/support` ghi
rõ *"unlimited API requests for verified open-source or educational projects"*.
Đồ án tốt nghiệp thuộc diện này — xin trước khi bật lịch.

### Bộ test framework sourcing (09-27)

**Làm gì.** Thêm `tests/sourcing/` — 179 test cho toàn bộ `sourcing/` (config,
state, writer, 4 reader, runner, dispatcher, main) và kiểm tra cả 71 entry YAML
thật. AWS giả lập bằng `moto`, không chạm tài khoản thật, chạy ~35 giây.
Workflow `.github/workflows/sourcing-tests.yml` chạy trên PR, Python **3.9**
(Glue Python Shell) và **3.12** (Lambda dispatcher).

**Bug test tìm ra và đã sửa:**

| File | Bug | Hậu quả nếu không sửa |
|---|---|---|
| `lambda_dispatcher.py` | Regex cron khớp mọi `cron(M H ...)` → coi tất cả là hằng ngày | 12 job hằng tuần + 6 job hằng tháng gọi API **mỗi ngày**; 7 job `MON-FRI` chạy cả cuối tuần. Viết lại: `parse_cron` hiểu ngày-trong-tháng và thứ |
| `readers/api.py` | `records_path` không có trong response → `KeyError` | API trả `{"error": ...}` làm job chết thay vì ghi 0 bản ghi |
| `readers/api.py`, `jdbc.py` | Mốc `int` so sánh như chuỗi: `"9" > "10"` | Mốc **đi lùi**, job kéo lại dữ liệu cũ mãi, không báo lỗi. Sửa bằng `Reader.max_watermark` |
| `readers/api.py` | Lần CDC1 đầu (chưa có mốc) gửi nguyên văn `from={since}` | API trả 400 hoặc lọc sai |
| `state.py` | Khoá lịch sử `CKPT#<iso tới giây>#run_id` | Các ảnh chụp PARTIAL trong cùng giây ghi đè nhau, mất lịch sử tiến độ (mốc hiện hành vẫn đúng) |
| `__init__.py` | Export `CheckpointStore`, `JobLog` — không tồn tại | `from sourcing import JobLog` chết |

### Rà soát giá trị nguồn: 71 → 59 entry (09-27)

**Cách rà:** gọi thật trang đầu của mọi API, đo số bản ghi, số field lá, độ lồng và envelope.
Script ở scratchpad, không commit. Tiêu chí: entry có mang **định danh hoặc quan hệ** cho
ontology, hoặc **dữ kiện** cho bảng insight hay không.

**Bỏ 12 entry** (`git rm`, lịch sử còn trong git):

| Entry | Lý do |
|---|---|
| `binance_ticker_price`, `binance_book_ticker`, `binance_avg_price` | Tập con của `binance_ticker_24hr` |
| `binance_agg_trades` | REST lấy 1000 lệnh mỗi giờ nên mất dữ liệu giữa hai lần gọi. `kafka_trades` làm đúng việc này |
| `binance_depth` | Chụp sổ lệnh của một cặp mỗi giờ, không đủ cho phân tích vi cấu trúc |
| `sec_company_tickers` | Tập con của `sec_company_tickers_exchange` |
| `gleif_fields` | Metadata của chính API |
| `okx_mark_price`, `okx_funding_rate` | Gần trùng ticker / chỉ lấy một hợp đồng |
| `treasury_gold_reserve`, `_interest_expense`, `_operating_cash_balance` | Kế toán ngân sách Mỹ, không gắn được vào thực thể nào |

**Thêm quan hệ sở hữu:** `gleif_lei` thêm `include=direct-parent,ultimate-parent`.
Kết quả gọi thật: 374 pháp nhân VN → 132 bản ghi công ty mẹ + 499 `reporting-exceptions`,
tất cả nằm trong khối `included` của raw.

**ISIN ↔ LEI, chưa thêm:** `include=isins` trả 400 và không lọc được hàng loạt. Tra từng ISIN
qua `filter[isin]` thì VNM, FPT, HPG, SSI, VIC đều **rỗng**, tức là GLEIF chưa có mapping cho mã VN.
File mapping toàn cầu (`mapping.gleif.org/api/v2/isin-lei`, zip hằng ngày) chỉ có ích cho nhánh
SEC/Mỹ. Nối SSI ↔ GLEIF phải dùng tên pháp nhân hoặc mã số doanh nghiệp (`registeredAs`) ở silver.

**Comtrade, chưa sửa:** định gộp thành `vn_partners_<năm>` (`TOTAL`, `flowCode: X,M`, 196 dòng)
và `vn_hs2_<năm>` (`AG2`, `partnerCode: 0`, 194 dòng), đã gọi thử được cả hai. Lệnh ghi đè file bị
hệ thống quyền chặn nên giữ nguyên 6 entry cũ.

**Chạy lại:**

```powershell
python -c "from sourcing.config import load_all; print(len(load_all('sourcing_etl/sources')))"   # 59
python scripts/gen_postman.py        # 56 request
```

Cần `terraform apply`. Plan sẽ **xoá 12 Glue job + 12 dòng job_config**. Dữ liệu raw đã
ghi trên S3 không bị xoá.

### Raw API giữ nguyên response — `api.raw_mode` (09-27)

**Nguyên tắc:** tầng raw không quyết định schema. JDBC `SELECT *`, Kafka giữ
nguyên `value`, API giữ **nguyên văn response**. Chọn cột, ép kiểu, bóc mảng là
việc của silver.

**Vì sao sửa:** trước đây `ApiReader` bóc theo `records_path` và **vứt envelope**.
Có envelope chứa dữ liệu không có ở chỗ nào khác:

| Nguồn | Mất gì khi bóc `records_path` |
|---|---|
| `sec_frames_*` | `tag`, `uom`, `ccp`, tức là 2206 dòng là chỉ tiêu gì, đơn vị gì, kỳ nào |
| `gleif_*` | `meta.goldenCopy.publishDate`, phiên bản dữ liệu |
| `treasury_*` | `meta.labels`, `meta.dataTypes`, từ điển cột kèm kiểu dữ liệu |
| `fdic_*` | `meta.total` để đối chiếu đủ số bản ghi |
| `av_*` (tài chính) | `quarterlyReports`, vì `records_path: annualReports` chỉ giữ báo cáo năm |

**Làm gì:** thêm `api.raw_mode` với mặc định `response`, mỗi HTTP response ghi thành một dòng:
`{_src_*, _request: {method,url,query,page}, _records_path, _response: <nguyên văn>}`.
`records_path` chỉ còn dùng để dừng phân trang và tính mốc CDC1. `_request` **không chứa secret**
(`_query_extra` bị loại, có test). Muốn quay lại cách cũ thì đặt `raw_mode: records`.

**Hệ quả:** `records_read` trong `job_log` giờ đếm **số response**, không còn đếm số bản ghi
nghiệp vụ. Số bản ghi nghiệp vụ nằm ở `Batch.meta["records"]`.

**Kiểm tra:** `pytest tests/sourcing` → 186 passed, thêm 7 test `test_response_*`.

### Framework raw → silver (09-28), CHƯA apply

**Làm gì:** package `silver/`, cấu hình `silver_etl/` và module `terraform/modules/silver`.
Cùng triết lý với sourcing: thêm một bảng silver là thêm một file YAML. Chi tiết entry xem
`silver_etl/README.md`.

| Thành phần | File |
|---|---|
| Entry, kiểm tra lúc nạp | `silver/config.py` |
| Ép kiểu (`try_cast`, định dạng ngày, epoch, boolean, kiểu phức) | `silver/types.py` |
| Đọc raw, bóc bản ghi, cột envelope | `silver/extract.py` |
| Cột `ds_*`, khử trùng lặp, quality | `silver/transform.py` |
| Writer `scd2`, `scd4a`, `simple` (append / overwrite_partition / overwrite_table) | `silver/writers/` |
| DDL: sinh, `ensure_table`, `apply_ddl` | `silver/ddl.py`, `silver_etl/ddl/` |
| Lambda router (S3 manifest → SQS FIFO) | `silver/lambda_router.py` |
| Hạ tầng: 2 bảng DynamoDB, Glue job mỗi entry + `slv-ddl-apply`, EventBridge rule, 2 SQS (+DLQ), Lambda, Pipes, Step Functions | `terraform/modules/silver/` |

**Sourcing đổi theo:** runner ghi `landing/_manifests/<dataset>/<ngày>/<run_id>.json` SAU CÙNG.
Đây là trigger duy nhất của silver: một lần chạy sinh một event, thay vì một event mỗi file.
Bucket bật `eventbridge = true` (`modules/lakehouse`).

**Kiểm tra:**
- `pytest tests` cho **241 passed**, gồm 14 test writer chạy trên **Spark 3.5.4 + Iceberg 1.7.1 thật**
  (cùng phiên bản Glue 5.0), catalog Hadoop cục bộ đặt tên `glue_catalog`.
- Chạy đầu-cuối với dữ liệu thật: GLEIF cho 374 pháp nhân (SCD2) và 124 công ty mẹ; FDIC cho 27.834
  ngân hàng (SCD4a), 0 lỗi ép kiểu. Có 110 cạnh sở hữu, **110/110** khớp được nút công ty mẹ.
- `terraform validate` OK. **Chưa plan/apply.**

**Bug test bắt được, đã sửa trước khi lên AWS:**

| Bug | Hậu quả nếu lọt |
|---|---|
| Tách DDL theo `;` cắt đôi COMMENT chứa `;` | Không tạo được bảng SCD2 nào |
| SCD2 tính số liệu SAU `MERGE` (Spark lazy) nên đọc lại bảng đã đổi | Job_log báo `inserted=0` dù đã chèn |
| Mỗi bản ghi sau explode vẫn mang cả dòng raw (FDIC 3 MB × 27.834) | OutOfMemory với FDIC |
| Sắp xếp `set` theo số dấu chấm, hoà thì thứ tự ngẫu nhiên theo hash | Schema `from_json` khác nhau giữa các lần chạy |
| Spark lấy múi giờ máy (UTC+7) | `ds_partition_date` lệch khi chạy tay trên máy. Đã ghim `spark.sql.session.timeZone=UTC` ở cả `--conf` lẫn code |

**Chạy lại:**

```powershell
pip install pyspark==3.5.4        # chi cho test Spark; can Java + winutils (HADOOP_HOME)
pytest tests/silver
python -m silver.ddl generate --out silver_etl/ddl --only <entry>
cd terraform\envs\dev; terraform plan   # module.silver + aws_s3_bucket_notification
```

### Orchestrator: một Lambda kích mọi luồng theo `job_id` (09-28), CHƯA apply

**Làm gì:** package `orchestrator/` và module `terraform/modules/orchestrator`. Chỉ cần
invoke Lambda `fingraph-dev-trigger` với `{"job_id": "src.<ten>"}` là có một lần chạy
sourcing hoặc silver. Muốn biết kết quả thì thêm `"wait_seconds": 600`. Chi tiết và event
mẫu xem [orchestrator/README.md](../orchestrator/README.md).

| Thành phần | Thay cho |
|---|---|
| Lambda `trigger`: chuẩn hoá event, đọc config một lần, override, `ORCH#` có điều kiện | Lambda dispatcher + cron parser tự viết |
| SFN `job-runner` dùng chung: Glue `.sync` → `ORCH#` → `PutEvents` khi `chain` | SFN riêng của sourcing và silver, cùng 2 SQS + Pipes của mỗi luồng |
| Rule `Job Run Succeeded` → Lambda: sourcing xong thì silver đọc dataset đó tự chạy | Rule S3 `Object Created` của silver (giữ lại, trùng thì `TRIG#` chặn) |
| Mỗi job một EventBridge Schedule (`use_orchestrator_schedules`, mặc định `false`) | Lịch 5 phút + dispatcher |

**Sourcing đổi theo:**
- `main.py` nhận `--CONFIG_SNAPSHOT` (config đã qua override, nén zlib + base64) và `--DRY_RUN true|false`.
- `runner` gọi `JobLogStore.record_orch_result()` để ghi `run_status` + `manifest` vào `ORCH#<run_id>`,
  chỉ khi item đã tồn tại. Chạy tay thì không để lại item mồ côi.
- Module sourcing có thêm `dispatcher_enabled`. `envs/dev` nối nó với `local.use_orchestrator_schedules`,
  để bật lịch mới thì dispatcher cũ tự tắt.

**Kiểm tra:** `pytest` → **304 passed**, gồm 49 test `tests/orchestrator` và 14 test
`tests/sourcing/test_orchestrator_hooks.py`. Đã dựng zip Lambda giống `archive_file` và import
`handler` từ zip: OK, không kéo pyspark. `terraform validate` (dev) OK. **Chưa plan/apply.**

**Chưa làm:** gỡ chuỗi cũ (dispatcher, SQS, Pipes, SFN runner của sourcing và của silver). Làm sau
khi chạy thật ổn. Module chưa nối vào `envs/prd` vì prd chưa có module silver.

**Chạy lại:**

```powershell
pytest tests/orchestrator tests/sourcing
cd terraform\envs\dev; terraform plan        # module.orchestrator: 15 resource moi (lich = 0 khi con tat)
# sau apply:
aws lambda invoke --function-name fingraph-dev-trigger --cli-binary-format raw-in-base64-out `
  --cli-read-timeout 900 --payload file://orchestrator/events/01_src_validate.json out.json
```

### Tầng ontology giai đoạn 1: job `onto-spark` (11-04), ĐÃ apply dev (một phần)

Repo ETL `docs/ONTOLOGY-BUILD.md`. Job mới theo khuôn gold/pre-train (`modules/transforms`, `local.jobs`):
`fingraph-dev-onto-spark`, `--LAYER onto`, mặc định `--TRANSFORM onto.load_schema` (TBox → `track_a_onto.class`,
`property`, `subclass`, `concept`).

| Thay đổi | File | Trạng thái |
|---|---|---|
| `local.jobs.onto` + biến `onto_workers` (mặc định 2) | `modules/transforms/main.tf`, `variables.tf` | **ĐÃ apply** |
| Role transforms ghi `track_a_onto` (`write_databases`) | `envs/dev/main.tf` | **ĐÃ apply** (`xfm_write_db`, `xfm_write_tables`) |
| Analyst SELECT `track_a_onto` (`analyst_read_databases`) | `envs/dev/main.tf` | **CHƯA apply**: chờ chủ hệ thống duyệt cấp quyền |

**Đã chạy (11-04):** apply có `-target` (3 add, 0 change, 0 destroy), không đụng resource khác. Deploy ETL release
`32ed89f3`, `aws glue start-job-run --job-name fingraph-dev-onto-spark` → SUCCEEDED 110 s, 4 bảng trong `track_a_onto`.

**Còn chờ:**
```powershell
cd terraform\envs\dev
terraform plan -out D:\tmp\dev-onto-analyst.tfplan `
  -target='module.governance.aws_lakeformation_permissions.analyst_read_db[\"track_a_onto\"]' `
  -target='module.governance.aws_lakeformation_permissions.analyst_read_tables[\"track_a_onto\"]'   # 2 add
terraform apply D:\tmp\dev-onto-analyst.tfplan
```

> **Máy nguồn EC2 Kafka/Postgres đã bị xoá (11-04, nhiều khả năng spot bị thu hồi).** `terraform plan` toàn bộ báo
> `module.kafka.aws_instance.kafka[0] has been deleted` và sẽ dựng lại (EC2 + volume attachment, sửa alarm và 2 Glue
> job sourcing vì IP broker đổi). Chưa dựng lại: cần chủ hệ thống quyết. Trong lúc đó sourcing `corebank_*` hằng ngày,
> producer thẻ và consumer edge **không chạy**. Dữ liệu Postgres/Redpanda nằm trên EBS rời (`aws_ebs_volume.data`
> không bị xoá).

### Tầng ontology giai đoạn 2: `onto.build_graph` trên dev (11-05/06), KHÔNG đổi Terraform

Repo ETL nhánh `feat/ontology-kg` thêm ba thứ:
- mapping O5;
- job `onto.build_graph` (→ `track_a_onto.entity`, `triple`);
- job `onto.export_neptune` (CSV cho Neptune, **chưa chạy**).

Cả hai job dùng lại `fingraph-dev-onto-spark` sẵn có, chỉ đổi `--TRANSFORM`, nên **không có thay đổi Terraform**.
Trên dev chỉ đổi con trỏ release ETL.

| Release | Lần chạy | Kết quả |
|---|---|---|
| `f64d5f1` | `jr_9087…` | FAILED: Glue Spark không có PyYAML → mapping biên dịch thành `mappings.json` |
| `b7aacc7` | `jr_ec56…` | FAILED **có chủ đích**: bất biến O7 chặn trước khi ghi. Hai lỗi: cạnh mồ côi do thứ tự cột khoá; đối soát lệch do `mapping_id` trùng. Không bảng nào bị ghi |
| `79b1af4` | không chạy | Deploy dừng giữa chừng vì credential hết hạn (CLI chờ MFA) |
| **`498af33`** | `jr_1dff…` | **SUCCEEDED** 267 s: `entity` 265.456 dòng, `triple` 788.338 dòng, 20/20 đối soát khớp. **Con trỏ SSM `/fingraph/dev/etl/release` = `498af33`** (06-11) |

**Chạy lại (sau khi đăng nhập MFA):**
```powershell
cd banking_lakehouse_etl
aws configure export-credentials --profile fingraph --format powershell | Invoke-Expression
$env:AWS_DEFAULT_REGION = "ap-southeast-1"
.\.venv\Scripts\python.exe -m deploy.build --out $env:TEMP\etl.zip
.\.venv\Scripts\python.exe -m deploy.deploy --env dev --sha <sha HEAD nhánh feat/ontology-kg>
'{"--TRANSFORM":"onto.build_graph"}' | Set-Content $env:TEMP\onto-args.json -Encoding ascii
aws glue start-job-run --job-name fingraph-dev-onto-spark --arguments file://$env:TEMP/onto-args.json
```

> Con trỏ release dev lại trỏ vào code **chưa merge** (nhánh `feat/ontology-kg` của cả hai repo). Phải merge trước
> lần CI deploy kế tiếp từ `main`, nếu không job `onto-spark` sẽ mất transform `onto.build_graph`.

### Amazon Neptune: cụm theo phiên + Lambda `neptune-ops` (11-07), CHỜ APPLY

Thiết kế ở repo ETL `docs/NEPTUNE.md`. Neptune là **bản chiếu** của `track_a_onto` (Iceberg vẫn là nguồn sự thật),
nạp lại toàn bộ sau mỗi lần dựng đồ thị.

| Thay đổi | File | Vì sao |
|---|---|---|
| Module `neptune`: cụm `fingraph-dev-graph` (engine 1.4.8.1, `db.t4g.medium`) trong **private subnet**, IAM auth, mã hoá, audit log | `modules/neptune/main.tf` | Neptune không có endpoint công khai; IAM SigV4 thay mật khẩu |
| SG `neptune` chỉ nhận 8182 từ SG `neptune-client` | `modules/neptune/main.tf` | Không mở theo CIDR |
| Role `neptune-loader` (trust `rds.amazonaws.com`) chỉ đọc `_ops/neptune/*` | `modules/neptune/main.tf` | Bulk loader đọc S3 qua S3 gateway endpoint có sẵn |
| Lambda `fingraph-dev-neptune-ops` trong VPC: `load`, `load_status`, `summary`, `query` (chỉ đọc), `reset` | `modules/neptune/lambda/neptune_ops.py` | Máy cá nhân và Glue ở ngoài VPC, không gọi được 8182 |
| Role transforms được ghi `_ops/neptune/*` | `modules/transforms/main.tf` | Job `onto.export_neptune` ghi CSV |
| `neptune_enabled = true`, `neptune_instance_class` | `envs/dev/terraform.tfvars`, `variables.tf` | `false` = xoá cụm |
| Script phiên `start / load / summary / stop / status` | `scripts/neptune-session.ps1` | Chỉ trả tiền giờ chạy (~0,14 USD/giờ); dừng chỉ còn tiền lưu trữ |

**Plan (11-07):** `14 to add, 1 to change, 0 to destroy`. Đã chạy với `-target`, không đụng máy EC2 Kafka đã bị xoá.
**Apply bị chặn** cho Claude (quy tắc "Protected-Scope IaC Apply"), chủ hệ thống tự chạy:

```powershell
cd terraform\envs\dev
aws configure export-credentials --profile fingraph --format powershell | Invoke-Expression
terraform plan -out D:\tmp\dev-neptune.tfplan -target='module.neptune' -target='module.transforms.aws_iam_role_policy.glue'
terraform apply D:\tmp\dev-neptune.tfplan       # 10–15 phút (tạo cụm)
cd ..\..\..
.\scripts\neptune-session.ps1 load              # export -> reset -> bulk load -> đối soát
.\scripts\neptune-session.ps1 stop              # xong phiên thì TẮT
```

**Đã apply (11-07, chủ hệ thống):** cụm `available`, engine 1.4.8.1 `healthy`, IAM auth chạy. Export
`onto.export_neptune` SUCCEEDED (40 file, 176 MB CSV).

**Lỗi khi nạp lần đầu và cách sửa:**
1. Loader báo "Unable to connect to s3 endpoint". `aws_security_group` do Terraform quản lý **không có egress mặc
   định**, nên cụm không gọi được S3. Sửa: thêm rule egress 443 tới prefix list S3 (`neptune_to_s3`).
   Plan `-target='module.neptune'` ra 1 add, 1 change (code Lambda), **chờ apply**:
   ```powershell
   terraform plan -out D:	mp\dev-neptune-s3.tfplan -target='module.neptune'
   terraform apply D:	mp\dev-neptune-s3.tfplan
   .\scripts
eptune-session.ps1 load -SkipExport
   ```
2. Sau `reset`, engine khởi động lại khoảng 1 phút trong khi trạng thái cụm vẫn `available`. Script giờ chờ engine báo `healthy`.
3. Lần gọi loader mất khoảng 61 s, vượt mức chờ mặc định 60 s của AWS CLI. Script đặt `--cli-read-timeout 300`.

**Nạp thành công (11-07, sau khi apply egress S3):** load `013f4cf5…`: `LOAD_COMPLETED`, 49/49 file, **0 lỗi**,
7.287.301 bản ghi trong 1.122 s. Đối soát với `track_a_onto` (graph run `jr_1dff…`):

| | Neptune | Iceberg | Ghi chú |
|---|---|---|---|
| Đỉnh | **265.456** | `entity` 265.456 | Khớp; theo nhãn: `Customer` 197.395, `Account` 26.024, `ProductHolding` 41.804, `District` 154, `Bank` 26 |
| Cạnh | **699.829** | `triple` 788.338 − 88.509 cạnh literal | Khớp; `occupation`/`holdingStatus`/`amount` là thuộc tính đỉnh (NEPTUNE.md mục 4) |
| Nhãn `CreditProduct` | 8 node sản phẩm | cây `subclass` | Truy vấn theo lớp cha không cần suy luận |

Truy vấn thử (CQ1 hồ sơ khách, CQ2 khách giữ sản phẩm tín dụng, chuỗi chuyển tiền 2 bước) đều đúng.
Khoảng 4–5 s mỗi lệnh, phần lớn là thời gian AWS CLI và Lambda.

**Bài học khi nạp trên `db.t4g.medium` (4 GB):**
1. `parallelism: HIGH` và file 28 MB (Spark chia lệch theo phân vùng `predicate_iri`) dẫn tới `OUT_OF_MEMORY_ERROR`.
   Sửa: export chia đều khoảng 20 nghìn dòng mỗi file, nạp với `LOW`. Lambda đổi mặc định sang `LOW` ở lần apply sau.
2. Loader `mode AUTO` nhớ file đã nạp theo đường dẫn nguồn, nên mỗi phiên export vào thư mục mới `_ops/neptune/s<giờ>/`.
3. Truy vấn gộp lớn (`UNWIND labels(n) … count(*)`, `type(r), count(*)` trên toàn đồ thị) báo
   `MemoryLimitExceededException`. Đếm từng nhãn hoặc từng loại cạnh thì chạy được. Muốn gộp lớn cần `db.r6g.large`+.
4. Script PowerShell bị treo ở một lần gọi `aws lambda invoke` (trong khi loader vẫn chạy và hoàn tất). Gọi lại có
   `--cli-connect-timeout` và `timeout` thì ổn. Nếu treo, xem trạng thái trực tiếp: `{"action":"load_status","load_id":…}`.

**Nạp vùng điều tra AML (07-11):** đồ thị đã có IBM AML (3,15 triệu node, 8 triệu cạnh trên Iceberg).
Neptune chỉ nhận **vùng điều tra** (`-Scope aml_investigation`, repo ETL `docs/NEPTUNE.md` mục 3.1). Export chạy
với 10 worker trong 143 s. Load `6b53e563…`: `LOAD_COMPLETED`, 116/116 file, 0 lỗi, 14,3 triệu bản ghi, 2.338 s.
Đối soát với bản export **khớp tuyệt đối**: 719.324 đỉnh, 1.580.836 cạnh. AML trong vùng gồm 342.784 tài khoản,
331.765 pháp nhân, 52.554 ngân hàng, 2.756 vụ (8 kiểu hình, khoảng 320–370 vụ mỗi loại).

Truy vấn thử, khoảng 1,5–1,8 s mỗi lệnh (gồm cả CLI và Lambda):
- đếm vụ theo kiểu hình;
- chủ sở hữu chung của một tài khoản rửa tiền (CQ10);
- vòng tiền quay về tài khoản trong vụ CYCLE (`(a)-[:transfersTo*2..12]->(a)`).

openCypher của Neptune **không hỗ trợ** `all(...)` trong điều kiện đường đi.

Script PowerShell lại treo ở bước theo dõi tiến độ (loader vẫn chạy xong), nên kiểm trực tiếp bằng `load_status`.

**Chi phí và an toàn:**
- Budget tổng 80 USD/tháng (module `ops`) là lưới an toàn.
- Cụm dừng quá 7 ngày sẽ được AWS tự bật lại, nên phải chạy `stop` lại.
- Không nạp PII hay `natural_key`, vì Neptune chỉ phân quyền mức cụm.

### Lockdown Lake Formation (11-18), ĐÃ chạy dev, kiểm 9/9

`scripts/lf-lockdown.ps1` (TerraformAdmin): xoá `CreateTableDefaultPermissions` của mọi database và thu hồi
`IAM_ALLOWED_PRINCIPALS` trên database và từng bảng. Lần chạy đầu bỏ qua `track_a_bronze`, `track_a_gold`,
`track_a_onto` với thông báo "khong co database nay" (lỗi tạm thời khi gọi `get-database`); chạy lại lần hai thì đủ.
Hai dòng `LOI` ở `silver_opensanctions.entity_change`/`target` là do các bảng này không có grant để thu hồi, vô hại.
Còn lại duy nhất một grant `IAM_ALLOWED_PRINCIPALS` ở mức **catalog**. Grant này chỉ ảnh hưởng database tạo mới,
không chạm dữ liệu hiện có.

**Kiểm bằng Athena thật** (`python scripts/lf-check.py`, chỉ đọc, không in giá trị dữ liệu):

| Persona | Câu hỏi | Kết quả |
|---|---|---|
| analyst | `client_id, district_id` của `silver_corebank.client` | đọc được |
| analyst | `full_name` của `silver_corebank.client` | `COLUMN_NOT_FOUND ... not authorized` |
| analyst | `SELECT *` `silver_corebank.client` | chạy, **không có** cột PII trong kết quả |
| analyst | `first_name` của `silver_cards.card_authorization` | bị từ chối |
| analyst | `track_a_gold`, `track_a_onto` | đọc được |
| data engineer | PII `silver_corebank.client`, `silver_cards.chargeback` | đọc được |
| TerraformAdmin | `silver_berka.account` | `Insufficient permissions` (hết cửa sau IAM) |

Không thử `DROP` trên bảng thật; grant LF của analyst trên `track_a_gold` không có `DROP`.
Persona khách hàng chưa kiểm bằng Athena (chưa có profile không-MFA cho `customer-client-2`).

**Hệ quả vận hành:** truy vấn dữ liệu bằng `TerraformAdmin`/`fingraph-mcp` không còn chạy; dùng `fg-de-mcp` /
`fg-analyst-mcp` (`scripts/assume-all.ps1`). Bảng mới trong `silver_corebank`, `silver_cards`, `silver_opensanctions`
phải khai vào `analyst_pii_tables` thì analyst mới đọc được. Nhánh này thêm `silver_cards.chargeback = []` (chờ apply).

### CineGraph, bước 1: DB `cinema` trên Postgres máy nguồn (12-31, 18:55–19:05 giờ VN), ĐÃ apply có chọn lọc + chạy

CineGraph là app xem phim có hệ gợi ý cho **môn Hệ gợi ý**, **tách riêng app FinGraph**: repo `trinhnam1537/cinegraph`,
container, link và DB riêng. Nó chỉ dùng chung hạ tầng dữ liệu (sourcing → silver → gold, máy nguồn, máy portal).
Tài liệu: `etl/CINEGRAPH.md`. Nhánh hạ tầng: `feat/cinegraph`.

| Thay đổi | Ở đâu |
|---|---|
| 2 vỏ secret: `fingraph/src/cine_pg` (etl_reader, chỉ đọc, cho Glue) và `fingraph/app/cine_pg` (cine_app, ghi, cho backend) | `envs/dev/secrets.tf` |
| Role máy nguồn đọc/ghi đúng 2 secret đó (biến `extra_db_secret_arns`) | `modules/kafka/main.tf` |
| `cinema-init.sh`: role `cine_app` chủ DB `cinema` + schema `app`; `etl_reader` được CONNECT + SELECT mặc định; ghi 2 secret (host public cho Glue, `host_private` cho máy portal) | `modules/kafka/scripts/` |

Script **không** nằm trong user_data, vì đổi user_data là phải dựng lại máy nguồn. Nó chạy qua SSM. Mật khẩu sinh trên máy và chỉ ghi vào Secrets Manager, không in ra log.

```bash
cd terraform/envs/dev
terraform plan -out=cine1.tfplan -target=aws_secretsmanager_secret.cine_reader \
  -target=aws_secretsmanager_secret.cine_app -target=module.kafka.aws_iam_role_policy.kafka_s3
terraform apply cine1.tfplan            # 2 tao moi, 1 sua tai cho (policy), 0 xoa

# Chay (va chay LAI moi lan spot thay may nguon, vi IP doi):
ID=$(aws ec2 describe-instances --filters Name=tag:Name,Values=fingraph-dev-kafka Name=instance-state-name,Values=running \
     --query "Reservations[0].Instances[0].InstanceId" --output text)
B64=$(base64 -w0 terraform/modules/kafka/scripts/cinema-init.sh)
aws ssm send-command --instance-ids $ID --document-name AWS-RunShellScript --parameters \
  "commands=[\"echo $B64 | base64 -d > /opt/fingraph/cinema-init.sh\",\"bash /opt/fingraph/cinema-init.sh\"]"
# ket qua 12-31: "cinema-init: DB cinema san sang, secret da cap nhat (host=13.212.236.209, private=10.0.0.74)"
```

**Sửa theo review (12-31, 19:50):** câu `REVOKE CONNECT ON DATABASE corebank FROM cine_app` không có tác dụng, vì CONNECT đến từ
PUBLIC. Script giờ cấp CONNECT corebank đích danh cho `etl_reader` trước, rồi `REVOKE CONNECT ... FROM PUBLIC` trên `corebank` và `postgres`.
Postgres chỉ có 3 role: `corebank` (superuser, simulator dùng), `etl_reader`, `cine_app`. Kiểm sau khi chạy lại:
`etl_reader` đọc được corebank (`core.account` 6.202 dòng) và cinema; `cine_app` vào corebank thì bị
`permission denied for database "corebank"`; `cine_app` vào cinema bình thường.
Lưu ý khi chạy lệnh qua SSM: `docker compose exec -T` đọc stdin, nên nếu pipe cả script vào `bash` thì nó nuốt mất các lệnh sau. Ghi script ra file rồi chạy, hoặc thêm `</dev/null`.

Không đổi SG máy Kafka: cổng 5432 vốn đã mở cho Glue (SSL + scram bắt buộc). Máy portal cần thêm chiều ra 5432 (bước 2).
Ghi chú: Windows thiếu CA gốc của `files.grouplens.org` (curl báo `SEC_E_UNTRUSTED_ROOT`). Tải ML-25M trên máy cá nhân thì dùng Python + certifi. Glue trên Linux không bị.

### CineGraph, bước 2: module `cinegraph` (ECR, Fargate train, Step Functions, link riêng) (12-31, 20:05–20:15 giờ VN), ĐÃ apply có chọn lọc

Nhánh `feat/cinegraph` của repo hạ tầng (PR #72). App CineGraph tách hẳn khỏi app FinGraph, chỉ **chạy chung máy portal** với container, cổng, unit và link riêng.

| Tạo | Ghi chú |
|---|---|
| ECR `fingraph-dev-cine-app` (arm64), `fingraph-dev-cine-train` (amd64) | Giữ 10 image |
| SSM `/fingraph/dev/cine/release` (CI đặt SHA), `/fingraph/dev/cine/model` (pipeline đặt thư mục artifacts của champion) | `ignore_changes = [value]` |
| ECS cluster `fingraph-dev-cine` + task `fingraph-dev-cine-train` 16 vCPU / 64 GB, đĩa 60 GB | Bước nhỏ (ingest/approve) chạy override 1 vCPU / 4 GB |
| Step Functions `fingraph-dev-cine-mlops` | `{"action":"weekly"}` = Ingest → Train → email; `train`, `approve`, `rollback` |
| Lịch `fingraph-dev-cine-weekly` | **TẮT** (`cine_weekly_enabled = false`) |
| Role `fingraph-dev-cine-ci` (OIDC, chỉ `repo:trinhnam1537/cinegraph:ref:refs/heads/main`) | Chỉ đẩy 2 ECR + đặt con trỏ release |
| Policy `cinegraph-app` trên role máy portal | Kéo ECR app, đọc secret `fingraph/app/cine_pg`, đọc 2 con trỏ, đọc S3 `serving/cinegraph/registry/*` |
| VPC origin (máy portal, cổng **8700**) + SG ingress 8700 từ `CloudFront-VPCOrigins-Service-SG` + distribution riêng | Link: **https://d1bo3eiles6ck1.cloudfront.net**; không Cognito (app tự đăng ký) |
| SG máy portal: thêm egress 5432 tới SG máy Kafka | Sửa tại chỗ, không dựng lại máy |

```bash
cd terraform/envs/dev
AWS_PROFILE=fingraph-mcp terraform plan -target=module.cinegraph -target=module.portal.aws_security_group.portal -out=cine.plan
AWS_PROFILE=fingraph-mcp terraform apply cine.plan     # 28 added, 3 changed, 0 destroyed
```

Ba thay đổi tại chỗ: SG portal (thêm 5432) và 2 Glue job sourcing. Hai job này đổi `--KAFKA_BOOTSTRAP` từ `10.0.0.70` thành `10.0.0.74`: máy Kafka là spot, đã đổi IP riêng, nên đây là sửa lệch đúng chứ không phải thay đổi mới.

`cinema-init.sh` có thêm trường `jwt_secret` trong secret app. Khoá này giữ nguyên qua các lần chạy lại; nếu sinh mới thì mọi người dùng bị đăng xuất. Đã chạy lại qua SSM như ở bước 1 và kiểm secret có đủ khoá (chỉ in tên khoá, không in giá trị).

Token `gh` của máy không đặt được biến repo (HTTP 403), nên ARN role CI mặc định được ghi trong workflow (`vars.AWS_ROLE_ARN || ...`). ARN không phải bí mật.

**Cài app lên máy portal** (repo cinegraph `deploy/portal-install.sh`, chạy qua SSM; KHÔNG sửa user_data/`portal-deploy.sh` của FinGraph, vì sửa là phải dựng lại máy):

```bash
B64=$(base64 -w0 deploy/portal-install.sh)
aws ssm send-command --instance-ids i-0c1d15ab78e4452ea --document-name AWS-RunShellScript \
  --parameters "commands=[\"echo $B64 | base64 -d > /tmp/cine-install.sh\",\"bash /tmp/cine-install.sh </dev/null\"]"
```

Script tạo swap 2 GB `/swapfile-cine`, `/opt/cinegraph/{cine.env,deploy.sh}` và unit `cinegraph-deploy.{service,timer}` (2 phút). Container `cinegraph` chạy ở cổng 8700, giới hạn `--memory 900m`. Gỡ bỏ: `systemctl disable --now cinegraph-deploy.timer; docker rm -f cinegraph`.

**Kết quả (12-31, 21:15 giờ VN):**
- CI trên main đẩy image `13c82a8` lên 2 ECR và đặt con trỏ release.
- Đã cài qua SSM: in ra `Mem 1840MB, Swap 2047MB`. Container `cinegraph` chạy; container FinGraph `portal` vẫn healthy.
- `curl https://d1bo3eiles6ck1.cloudfront.net/api/health` → `ok`, kết nối được Postgres. Lúc này chưa có model vì con trỏ model = `none` cho tới khi có champion.

**Sửa OIDC CI (12-31, 21:05):** lần đầu CI báo `Not authorized to perform sts:AssumeRoleWithWebIdentity`. Tài khoản GitHub này phát `sub` dạng có ID (`repo:trinhnam1537@185936563/cinegraph@1519453681:ref:refs/heads/main`), giống role deploy của ETL. Đã thêm dạng này vào trust (`github_owner_id`, `github_repo_id` trong `modules/cinegraph/variables.tf`):

```bash
terraform plan -target=module.cinegraph.aws_iam_role.ci -out=$TEMP/ci.tfplan && terraform apply $TEMP/ci.tfplan   # 1 changed
gh run rerun <run-id> --failed
```

**Sự cố 12-31:** file plan `terraform/envs/dev/cine.plan` (có tfstate, gồm giá trị SecureString) bị commit lên nhánh `feat/cinegraph`. Nguyên nhân: lệnh `rm` nằm sau một lệnh lỗi trong chuỗi `&&`.
- Đã gỡ file bằng amend + force-push có lease (972b96c → dd4c712), và thêm `*.plan` vào `.gitignore`.
- Commit cũ vẫn truy cập được bằng SHA trên GitHub (repo private). Đã đổi ngày 01-01 (xem mục "Đổi client Cognito của portal").
- Từ giờ file plan chỉ ghi vào `$TEMP`.

Ghi chú Git Bash: AWS CLI nhận `/fingraph/...` thành đường dẫn Windows (`ParameterNotFound`), nên chạy với `MSYS_NO_PATHCONV=1`. Kết quả SSM có ký tự Unicode thì đặt thêm `PYTHONUTF8=1`.

### CineGraph, bước 3: dữ liệu lên gold, vòng MLOps 1, simulator + A/B (12-31, 20:15–22:40 giờ VN), ĐÃ chạy

1. **Dữ liệu.**
   - Sourcing TMDB được kích lại sau ETL PR #100: `{"job_id":"src.tmdb_movies","chain":true}` → silver `tmdb_movie`.
   - Glue `gold.movies` chạy 201 s, `pretrain.movies` 191 s, xuất ra `serving/cinegraph/{gold,pretrain}`. Số dòng của train/valid/test khớp với lần đếm trên máy.
2. **Tune vòng 1** (task ECS chạy riêng, khoảng 17,5 phút):

```bash
MSYS_NO_PATHCONV=1 aws ecs run-task --cluster fingraph-dev-cine --task-definition fingraph-dev-cine-train --launch-type FARGATE \
  --network-configuration 'awsvpcConfiguration={subnets=[subnet-0c40a23cd677abda0,subnet-05c3b3372e0eb4228],securityGroups=[sg-0d77fcf8b4215bbc8],assignPublicIp=ENABLED}' \
  --overrides '{"containerOverrides":[{"name":"train","command":["tune","--run-id","tune-20261231","--budget","6","--models","itemknn,als,ease,content,sequential"]}]}'
```

   Kết quả ghi vào `_ops/cine/hp/best.json`; lần train sau tự dùng.

3. **Vòng MLOps 1:** `aws stepfunctions start-execution --state-machine-arn …:fingraph-dev-cine-mlops --name train-20261231-v1 --input '{"action":"train"}'`.
   - Kết quả SUCCEEDED; `v20261231-1441-f74c` tự lên champion (vì chưa có champion).
   - Con trỏ `/fingraph/dev/cine/model` đổi sang bản này; app nạp trong khoảng 5 phút (`/api/health` báo `movies 12107`).
4. **Simulator** (chạy từ máy cá nhân, gọi qua link thật):

```bash
AWS_PROFILE=fingraph-mcp python -m cinerec.simulate --url https://d1bo3eiles6ck1.cloudfront.net \
  --lake s3://fingraph-lakehouse-dev-439024108643/serving/cinegraph --users 160 --sessions 6 --workers 6 --seed 202
AWS_PROFILE=fingraph-mcp python -m cinerec.abtest --out reports/abtest.md
```

   - Có 222 người dùng giả: một đợt 62 người lấy persona từ mẫu 10%, một đợt 160 người lấy từ bản xuất đầy đủ.
   - Kết quả: CTR `home.for_you` treatment 0,0236 so với control 0,0146, CI hiệu [+0,0049; +0,0132].
   - Người dùng giả có `is_simulated = true`; gold loại họ (ETL PR #101).
5. **Kiểm máy portal sau khi nạp model:** container `cinegraph` dùng 433 MB/900 MB, `portal` dùng 225 MB, swap gần như chưa dùng. Container FinGraph vẫn healthy.
6. **CI plan hạ tầng** lỗi `ListOpenIDConnectProviders` 403, vì role plan read-only. Đã thay data source bằng ARN cố định; plan báo `No changes`. PR #72 đã merge; apply vẫn chạy tay.

### Máy Kafka/Postgres bị thu hồi spot lần 3, dựng lại (12-31, 23:00–23:20Z), ĐÃ chạy

| Việc | Kết quả |
|---|---|
| Phát hiện | App CineGraph `/api/health` lỗi 500; log `connection to server at "10.0.0.74" … No route to host` |
| Nguyên nhân | Spot request `closed / instance-terminated-no-capacity`, CloudTrail có `BidEvictedEvent`. Máy `i-0df1da70cc3e827f9` bị terminate; Postgres dừng khoảng 16:02Z |
| Dừng vòng MLOps CineGraph đang chạy | `weekly-20270101-v2` (bước Ingest sẽ lỗi vì không có Postgres) |
| Dựng lại theo runbook 12-25 | Worktree từ main `ed838cd` với `core.autocrlf=false`. Lệnh plan có chọn lọc giống runbook 12-25 → `2 added, 5 changed, 0 destroyed`. Máy mới `i-0fe853aa36463b80e` (10.0.0.41, công khai 52.221.225.170); gắn lại `vol-0614bbf05b095af9e` |
| Dữ liệu | Còn nguyên: DB `cinema` có 222 người dùng. Secret corebank được user_data tự cập nhật IP mới |
| Streaming | Cờ `/data/streaming/ENABLED` còn trên EBS, nên máy mới tự bật producer thẻ và sink Iceberg. Đã `streaming.sh stop` (`/opt/fingraph/bin/`): hết cờ, 4 service inactive |
| CineGraph | Chạy lại `cinema-init.sh` qua SSM để ghi host mới vào 2 secret, rồi `docker restart cinegraph` trên máy portal. Health `ok`, 235.304 sự kiện, 3.417 feedback |

Lưu ý cho demo thứ Hai: máy nguồn vẫn là spot, có thể bị thu hồi lần nữa. Biến `use_spot` ("tắt khi demo bảo vệ") là lựa chọn để tránh chuyện này; chủ hệ thống quyết định.

### Đổi client Cognito của portal sau sự cố lộ file plan (01-01), ĐÃ apply có chọn lọc

**Lý do:** file plan bị commit nhầm (commit 972b96c) chứa `client_secret` của app client Cognito `fingraph-dev-portal`. Nó cũng chứa `cookie_secret` tính từ secret đó. Commit ấy vẫn mở được bằng SHA.

**Cách làm:** thay app client. Client secret không đổi tại chỗ được, nên phải tạo client mới.
- Branding trang đăng nhập đi theo `client_id`, nên cũng tạo lại.
- Tham số `/fingraph/dev/portal/auth` được ghi lại với client mới.
- User pool giữ nguyên, nên tài khoản và TOTP không đổi. Chỉ các phiên đang đăng nhập bị đăng xuất.

```bash
cd terraform/envs/dev          # AWS_PROFILE=fingraph-mcp
terraform plan -out="$TEMP/rotate-auth.plan" \
  -replace='module.portal.aws_cognito_user_pool_client.portal[0]' \
  -target='module.portal.aws_ssm_parameter.auth' -target='module.portal.aws_cognito_managed_login_branding.portal'
terraform apply "$TEMP/rotate-auth.plan"; rm -f "$TEMP/rotate-auth.plan"     # 2 added, 1 changed, 2 destroyed
# may portal: portal-deploy thay hash secrets.toml doi thi tu khoi dong lai container (hoac chay tay qua SSM):
sudo systemctl start portal-deploy.service
```

**Kiểm tra:**
- `/opt/portal/secrets.toml` trên máy portal có `client_id` mới; container `portal` healthy.
- `https://d2il2y4c8nvtmr.cloudfront.net/auth/login` trả 302 với client mới, rồi tới trang đăng nhập Cognito (200).
- Client cũ đã bị xoá, nên secret cũ hết giá trị.

### Tạm dừng hệ thống demo (12-13, 16:46Z), ĐÃ chạy; runbook khởi động lại

Theo yêu cầu tạm dừng streaming và các việc demo. Không đổi Terraform.

| Việc | Lệnh | Kết quả |
|---|---|---|
| Tắt streaming thẻ | `streaming.sh stop` qua SSM trên `i-02b000b3ba4fd8013` (fingraph-mcp) | Cờ `TAT`, producer + kafka-sink `disabled / inactive`, ingest MV 0, lag `fingraph-rt-clickhouse` 0 |
| Tắt máy portal | `.\scripts\portal.ps1 stop -Profile fingraph-mcp` | `i-0b9643d4fb6b0fcaf` stopped; link CloudFront không phục vụ cho tới khi bật lại |
| Neptune, lịch gợi ý tuần | không đụng | Neptune `stopped` sẵn; `fingraph-dev-recsys-weekly` `DISABLED` |
| Máy Kafka | không tắt | Giữ Postgres core banking (nguồn ETL hằng ngày), Grafana, ClickHouse |

Không vào được Grafana tối 12-13 vì lệnh port forward ở mục 11-09 dùng ID máy cũ; máy spot đã bị thay từ 12-10.
Đã sửa lệnh đó để tra ID theo tag. Mật khẩu `admin` không đổi, kiểm đăng nhập `/api/user` → 200.

**Hạn:** chạy lại `neptune-session.ps1 stop` trước 18-12; bật streaming trước 20-12 (retention topic 7 ngày).
**Khởi động lại:** [RUNBOOK-KHOI-DONG.md](RUNBOOK-KHOI-DONG.md).

### Một app duy nhất, 3 chế độ; tạm dừng streaming và phần tốn tiền (12-20, 16:15–17:30Z)

| Việc | Lệnh / nơi | Kết quả |
|---|---|---|
| Tắt luồng thẻ | SSM `i-0360865a1f204d29f`: `sudo /opt/fingraph/bin/streaming.sh stop` | TẮT. Máy Kafka vẫn bật (Postgres core banking cho lịch 19:00) |
| Dừng Neptune, máy portal | `aws neptune stop-db-cluster ...`, `aws ec2 stop-instances --instance-ids i-0b9643d4fb6b0fcaf` | stopping / stopped |
| Bỏ Streamlit, gộp về app React | PR ETL #54 `feat/one-app-3-modes` | 3 chế độ theo nhóm Cognito; trang Dữ liệu (catalog + SQL), Giám sát (bảng xếp hạng job, streaming, chi phí, bảng) |
| Hạ tầng cho 3 chế độ | PR hạ tầng #52 `feat/app-3-modes` (đặt trên PR #47) | Nhóm `customer`, `custom:client_id`, portal assume DE (chỉ đọc) + role khách, ops_viewer đọc DynamoDB job, `ai_daily_limit = 15` |

**Chưa apply, chưa merge.** Thứ tự: merge #52 (apply tự động: thay máy portal + VPC origin, plan local `5 add / 26 change / 3 destroy`, không dựng lại user pool, lịch gợi ý tuần giữ DISABLED) → merge #54 (CI build image) → `.\scripts\portal-user.ps1 add -Email <email> -Group customer -ClientId 2`.

Chạy thử trên máy: `$env:FINGRAPH_LOCAL_MODE = "platform"` (hoặc `staff`, `customer`), `python -m uvicorn apps.web.main:app --port 8600`.

### Tạm dừng sau demo, bật lịch sourcing core banking 19:00 VN (12-20, 07:30–07:40Z), ĐÃ chạy

| Việc | Lệnh | Kết quả |
|---|---|---|
| Tắt luồng thẻ | SSM trên `i-0360865a1f204d29f`: `sudo /opt/fingraph/bin/streaming.sh stop` | Cờ TẮT, `cards-stream` và `kafka-sink.timer` inactive, MV ClickHouse 0, lag 0 |
| Dừng Neptune (~0,12 USD/giờ) | `aws neptune stop-db-cluster --db-cluster-identifier fingraph-dev-graph` | stopping. AWS tự bật lại sau 7 ngày |
| Dừng máy portal | `aws ec2 stop-instances --instance-ids i-0b9643d4fb6b0fcaf` | stopping. Link CloudFront trả lỗi cho tới khi bật lại |
| **Giữ** máy Kafka chạy | | Postgres `corebank` (container `fingraph-corebank-db`, 13.212.6.240:5432) nằm trên máy này: sourcing cần nó |
| Bật lịch 8 bảng `corebank_*` lúc 19:00 VN | `aws dynamodb update-item --table-name fingraph-dev-src-job-config --key '{"job_name":{"S":"corebank_<bang>"}}' --update-expression "SET schedule_enabled=:t, schedule_expression=:e"` với `:t=true`, `:e=cron(0 12 * * ? *)` | Stream → `schedule-sync` tạo 8 lịch `src-corebank_*` trong group `fingraph-dev-jobs`, ENABLED, UTC. Silver tự chạy theo |

Lưu ý:
- Sửa thẳng bảng cấu hình, **chưa** sửa YAML (`sourcing_etl/sources/corebank/*.yml` vẫn `enabled: false`, cron 18:00 UTC). Lần phát hành cấu hình ETL kế tiếp sẽ đưa về tắt. Muốn giữ thì sửa YAML: `enabled: true`, `expression: "cron(0 12 * * ? *)"`.
- Tắt lại: cùng lệnh với `:t=false`, schedule-sync xoá lịch.
- 19:00 VN (12:00Z) lịch chạy đúng: 8 `src-corebank_*` và 8 `slv-corebank_*` SUCCEEDED.
- 15:05Z bật lại demo (portal image `21401a6`, `FINGRAPH_AI_DAILY_LIMIT=15`, streaming BẬT, Neptune starting) bằng đúng các lệnh dưới.
- Bật lại demo: `aws ec2 start-instances --instance-ids i-0b9643d4fb6b0fcaf`, `aws neptune start-db-cluster --db-cluster-identifier fingraph-dev-graph`, `sudo /opt/fingraph/bin/streaming.sh start`.

### Cảnh báo email + backup (PR #50), dựng lại máy Kafka, chuẩn bị demo (12-20, 05:20–05:40Z), ĐÃ chạy

Ba việc làm cùng lúc: PR hạ tầng #50 (watchdog dữ liệu, cảnh báo Step Functions, on_failure của trigger, versioning S3,
landing Glacier IR, PITR, snapshot EBS), PR ETL #53 (`scripts/backfill.py`, khối `alert:`), và chuẩn bị demo.
Chi tiết: [CANH-BAO.md](CANH-BAO.md), [BACKUP-BACKFILL.md](BACKUP-BACKFILL.md).

**Apply có chọn lọc (`-target`), không apply toàn bộ.** Plan đầy đủ của `dev` trên main có thêm các thay đổi lệch,
**không được apply trước demo**:

| Thay đổi lệch | Vì sao không apply |
|---|---|
| `recsys_train.aws_scheduler_schedule.weekly` DISABLED → ENABLED | tfvars để `recsys_weekly_enabled = true`, còn lịch tắt bằng tay ngày 12-13. **Đổi tfvars thành `false` trước lần apply đầy đủ kế tiếp**, nếu không lịch bật lại |
| `portal.aws_ssm_parameter.auth`, `portal.aws_cloudfront_function.oidc` | Có thể làm hỏng đăng nhập Cognito ngay trước demo |
| `recsys_api.aws_lambda_function.api` (`source_code_hash`) | Có thể ghi đè code Reco API đang chạy |
| `neptune[0].aws_lambda_function.ops`, IAM persona / task / glue | Không liên quan, để lần apply sau demo |

Lệnh (từ worktree `wt-infra-alerting`, nhánh `fix/dlm-description` = main + 3 bản sửa, `envs/dev`, profile `fingraph-mcp`):

```powershell
terraform plan -out alert.tfplan `
  -target module.ops -target module.orchestrator.aws_iam_role_policy.trigger_on_failure `
  -target module.orchestrator.aws_lambda_function_event_invoke_config.trigger `
  -target module.lakehouse.aws_s3_bucket_versioning.lakehouse -target module.lakehouse.aws_s3_bucket_lifecycle_configuration.lakehouse `
  -target module.silver.aws_dynamodb_table.job_log -target module.sourcing.aws_dynamodb_table.job_log `
  -target module.kafka.aws_dlm_lifecycle_policy.data -target module.kafka.aws_instance.kafka `
  -target module.kafka.aws_volume_attachment.data -target module.kafka.aws_s3_object.realtime `
  -target module.sourcing.aws_glue_job.spark
terraform apply alert.tfplan
```

Kết quả lần 1: 29 resource xong, lỗi ở `aws_lambda_function.watchdog`: `ReservedConcurrentExecutions ... below its minimum value of [10]`.
- Nguyên nhân: tài khoản chỉ có hạn mức 10 lần chạy đồng thời cho Lambda.
- Sửa: bỏ `reserved_concurrent_executions` (PR #51).
- Lần 2: `5 added, 0 changed, 1 destroyed`. Lambda bị đánh dấu tainted nên được thay.

| Việc | Kết quả |
|---|---|
| Máy Kafka | **Spot cũ `i-02b000b3ba4fd8013` đã bị thu hồi và terminate** (runbook 12-13 ghi "vẫn chạy"). Apply dựng máy mới `i-053f8863f223f9aeb` (10.0.0.68), gắn lại ổ `vol-0614bbf05b095af9e`: topic, offset, Postgres còn nguyên. Glue `src-*` nhận IP broker mới |
| Watchdog | `aws lambda invoke --function-name fingraph-dev-data-watchdog`: 73 job, 1 phát hiện (backlog `slv.cards_authorization`); SNS ghi nhận đã gửi email |
| Backup | Versioning `Enabled`; lifecycle `archive-landing`, `expire-noncurrent`, `clean-delete-markers`; PITR `src-job-log`, `slv-job-log`; DLM `policy-0d438dcf6ebf5b09f` (18:00 UTC, giữ 7) |
| Streaming | `streaming.sh start` lúc 05:30Z. Sink lượt đầu **FAILED** `No module named 'boto3'` (xem dưới), sửa xong thì `SUCCESS doc=144`, đọc tiếp đúng offset từ 12-13 |
| Portal | `portal.ps1 start` → running, UI `web`, link CloudFront 200 |
| Neptune | Đang `available`: AWS tự bật lại sau 7 ngày dừng. Để chạy cho demo, **tắt sau demo** |
| Lịch gợi ý tuần | Vẫn `DISABLED` (không nằm trong target) |

**Sự cố venv trên máy mới.**
- Nguyên nhân: `fingraph-cards-stream` và `fingraph-kafka-sink` cùng gọi `etl_venv` khi máy vừa lên. Một bên tạo dở `/opt/fingraph/edge-venv` (thiếu pip), bên kia thấy `bin/python` đã có nên bỏ qua, và venv thiếu gói mãi.
- Sửa tay qua SSM: dừng cả hai service, `rm -rf /opt/fingraph/edge-venv`, tạo lại venv và cài đủ gói, rồi bật lại.
- Sửa gốc trong PR #51: `etl_venv` thêm `flock` và file `.ready`. **Chưa apply**, vì đổi `user_data` sẽ dựng lại máy Kafka; apply sau demo.

**Sau demo:**
1. Merge PR #51.
2. Đặt `recsys_weekly_enabled` theo ý muốn rồi apply đầy đủ (kiểm kỹ diff portal/Reco API).
3. Tắt Neptune, streaming và portal.

### Tạm dừng Neptune + streaming để giảm chi phí (12-24)

Kiểm trạng thái lúc 12-24 (profile `fingraph-mcp`):

| Thành phần | Thấy gì | Làm gì |
|---|---|---|
| Neptune `fingraph-dev-graph` | `available`: AWS đã tự bật lại sau 7 ngày dừng (lần dừng 13-12), tính tiền ~0,14 USD/giờ | `stop-db-cluster`, chờ đến `stopped` (~6 phút). Cụm và instance `fingraph-dev-graph-1` đều `stopped` |
| Máy Kafka `fingraph-dev-kafka` | **Không còn máy.** CloudTrail có `BidEvictedEvent` lúc 2026-12-23 12:51 (+07): AWS thu hồi spot one-time, máy bị terminate | Không làm gì. Ổ dữ liệu `vol-0614bbf05b095af9e` (50 GB) còn nguyên, trạng thái `available` |
| Streaming (producer, kafka-sink, ClickHouse ingest) | Tắt theo máy Kafka. Không có Glue job nào RUNNING, không có EventBridge Schedule nào ENABLED | Không cần lệnh `streaming.sh stop` |
| Portal `fingraph-dev-portal` | `running` (dựng lại bởi `gha-apply` 12-22) | Giữ nguyên, người dùng chỉ yêu cầu dừng Neptune và streaming |

```powershell
aws neptune stop-db-cluster --profile fingraph-mcp --region ap-southeast-1 --db-cluster-identifier fingraph-dev-graph
aws neptune describe-db-clusters --profile fingraph-mcp --db-cluster-identifier fingraph-dev-graph --query "DBClusters[0].Status" --output text   # đạt: stopped
# Tìm lý do máy Kafka biến mất
aws cloudtrail lookup-events --profile fingraph-mcp --lookup-attributes AttributeKey=EventName,AttributeValue=BidEvictedEvent --start-time 2026-12-19T00:00:00Z
```

**Hệ quả khi máy Kafka mất:** Postgres core banking (nguồn ETL hằng ngày), ClickHouse và Grafana cũng tắt theo, nên job
nguồn đọc Postgres sẽ lỗi cho tới khi dựng lại máy. Dựng lại = `terraform apply` có chọn lọc `module.kafka` (máy mới gắn
lại ổ cũ, như lần 12-20). **Hạn:** Neptune sẽ tự bật lại khoảng **31-12**, phải chạy lại lệnh stop trước ngày đó.

### Bật lại app + máy Kafka + lịch gợi ý tuần, giữ tắt streaming và Neptune (12-25), ĐÃ chạy

Quyết định của chủ hệ thống: dựng lại máy Kafka theo bản trên `main`; lịch batch `corebank_*` giữ tắt (chạy tay khi cần);
bật lại lịch gợi ý tuần; streaming và Neptune giữ tắt.

| Việc | Lệnh | Kết quả |
|---|---|---|
| App | `portal.ps1 status` + mở link CloudFront | `i-0c1d15ab78e4452ea` running, link 200 (máy chạy sẵn từ 12-22) |
| Máy Kafka | Apply có chọn lọc từ worktree `wt-infra-kafka` (main `2cd8f97`, `core.autocrlf=false`), lệnh dưới | `2 added, 5 changed, 0 destroyed`. Máy mới `i-0dabcf0ce8d621fac` (10.0.0.83), gắn lại `vol-0614bbf05b095af9e`. Glue `src-spark` / `src-shell` nhận broker mới; quyền SSM của role data-engineer và task gợi ý trỏ máy mới; alarm `kafka-status-check` theo máy mới |
| Streaming | Cờ `/data/streaming/ENABLED` còn từ 12-22 nên máy tự `streaming.sh start` khi khởi động. Chờ `cloud-init status --wait` rồi `streaming.sh stop` | Cờ `TAT`, producer + sink `disabled / inactive`, ingest MV 0, lag 0. 5 container chạy: redpanda, corebank-db, clickhouse, grafana, console |
| Lịch gợi ý tuần | `.\scripts\mlops.ps1 schedule on -Profile fingraph-mcp` | `ENABLED`, `cron(0 22 ? * SUN *)` Asia/Ho_Chi_Minh. PR hạ tầng #56 đặt `recsys_weekly_enabled = true` cho khớp (chưa merge) |
| Neptune | không đụng | `stopped` |

```powershell
# Worktree từ main, xuống dòng LF như CI (checkout CRLF trên Windows làm 8 file aws_s3_object.realtime bị coi là đổi)
git worktree add ..\wt-infra-kafka origin/main --detach
cd ..\wt-infra-kafka; git config core.autocrlf false; git rm -q -r --cached terraform/modules/kafka; git reset -q --hard HEAD
cd terraform\envs\dev; $env:AWS_PROFILE='fingraph-mcp'; terraform init
terraform plan -out kafka.tfplan -target="module.kafka.aws_instance.kafka[0]" -target="module.kafka.aws_volume_attachment.data[0]" `
  -target="module.ops.aws_cloudwatch_metric_alarm.kafka_status[0]" -target='module.sourcing.aws_glue_job.profile[\"src-shell\"]' `
  -target="module.sourcing.aws_glue_job.spark[0]" -target='module.governance.aws_iam_role_policy.persona[\"data_engineer\"]' `
  -target="module.recsys_train.aws_iam_role_policy.task"      # đạt: 2 to add, 5 to change, 0 to destroy
terraform apply kafka.tfplan
```

**Plan đầy đủ của dev (chỉ xem, không apply) còn lệch:** `portal.aws_ssm_parameter.auth`, `portal.aws_cloudfront_function.oidc`,
`recsys_api.aws_lambda_function.api`, `neptune[0].aws_lambda_function.ops`, `ops.aws_lambda_function.watchdog`
(`source_code_hash`). Giống bảng 12-20: không apply chung khi chưa kiểm từng cái.
**Máy Kafka mất lần 2 trong tuần (12-22 thay máy bởi CI, 12-23 bị thu hồi spot):** lần sau mất máy, cờ streaming trên EBS
quyết định máy mới có tự bật streaming hay không; tắt streaming bằng `streaming.sh stop` để xoá cờ.

### Phát hành Workspace + Grafana / Console qua app (12-25, 15:40–16:03Z), ĐÃ chạy

Người dùng cho phép tự merge và chạy action không cần duyệt (12-25).

| Bước | Lệnh / việc | Kết quả |
|---|---|---|
| Sửa CI PR ETL #61 | `apps/web/requirements.txt`: `httpx2>=2` → `httpx>=0.27,<1` (ghi nhầm package; module `httpx` chỉ có sẵn trên máy dev) | pytest 3.12 + chạy thử Portal image xanh; venv sạch 84 test web qua |
| PR ETL #62 (sửa tab Giám sát xếp dọc) | người dùng merge 15:30Z | Deploy dev xanh |
| Apply hạ tầng PR #55 | Worktree `wt-infra-kafka` checkout `origin/feat/platform-ops` với `core.autocrlf=false`, plan có chọn lọc (lệnh dưới) | `4 added, 11 changed, 2 destroyed`. Máy Kafka mới `i-000c142633bfd247c`; streaming `TAT`; 5 container chạy; `PROXY_ALLOW_CIDR=10.0.0.0/16`; Grafana `/grafana/api/health` 200 |
| Merge hạ tầng #55, #56 | `gh pr merge --merge` | Chỉ chạy Terraform Plan (Apply là `workflow_dispatch`) |
| Merge ETL #61 | `gh pr merge 61 --merge` | Run `51810428319` xanh cả 7 job, release `f3c567c` |
| Container portal **không tự thay** | Sau deploy, container vẫn image `9ce261d`, `/api/ws/jobs` 404. Ép thay như 12-13 qua SSM: `rm -f /opt/portal/current; systemctl start portal-deploy.service` | Image `f3c567c`; trên máy `/api/ws/jobs` 401, `/grafana/api/health` 401 (đòi đăng nhập: đúng) |

```powershell
terraform plan -out p55.tfplan -target='module.governance.aws_iam_role.persona' -target='module.portal.aws_iam_role_policy.portal' `
  -target='module.portal.aws_security_group.portal' -target='module.portal.aws_vpc_security_group_ingress_rule.kafka_from_portal' `
  -target='module.kafka.aws_instance.kafka[0]' -target='module.kafka.aws_volume_attachment.data[0]' `
  -target='module.ops.aws_cloudwatch_metric_alarm.kafka_status[0]' -target='module.sourcing.aws_glue_job.profile[\"src-shell\"]' `
  -target='module.sourcing.aws_glue_job.spark[0]' -target='module.governance.aws_iam_role_policy.persona[\"data_engineer\"]' `
  -target='module.recsys_train.aws_iam_role_policy.task'
terraform apply p55.tfplan
```

**Còn phải kiểm bằng tay (cần đăng nhập + MFA):** W1–W10 trong [WORKSPACE-APP.md](../etl/WORKSPACE-APP.md).
**Chưa rõ:** vì sao `portal-deploy` không tự thay container sau deploy (lần 2, sau 12-13). Xem job "Deploy dev" có gọi
`portal-deploy.service` qua SSM hay chỉ đổi con trỏ release.

### Phát hành Giám sát v2 (12-25, khoảng 16:40–17:05Z), ĐÃ chạy

Chỉ đổi app, không đổi hạ tầng. Trang `/giam-sat` có 7 tab (xem [WORKSPACE-APP.md](../etl/WORKSPACE-APP.md) mục 7), thay tab "Bảng xếp hạng job".

| Bước | Lệnh / việc | Kết quả |
|---|---|---|
| PR ETL #63 `feat/monitor-v2` | `gh pr merge 63 --merge` sau khi CI xanh (pytest 3.9 / 3.12, Web UI, Portal image chạy thử) | Run `51815176188` xanh cả 7 job, release `01ee797` |
| Container portal | Lần này **tự thay** (không cần ép như lần trước): `docker ps` qua SSM thấy image `fingraph-dev-portal:01ee797…`, healthy | Qua CloudFront: `/api/monitor/overview` 401 (đòi đăng nhập, đúng), `/api/monitor/jobs` 404 (endpoint cũ đã bỏ), `/giam-sat/lan-chay` 200 |
| `config_sync` | Bước deploy ghi thêm cột `config_path` vào `*-job-config` | Có `config_path` trên item (vd. `sourcing_etl/sources/lending/lending_credit_card_balance.yml`); menu ⋯ "YAML trên GitHub" có link |

Cách chạy lại (nếu container không tự thay):

```powershell
aws ssm send-command --profile fingraph-mcp --region ap-southeast-1 --instance-ids <máy portal> --document-name AWS-RunShellScript `
  --parameters 'commands=["rm -f /opt/portal/current","systemctl start portal-deploy.service"]'
```

**Quyền:** session policy đọc của Workspace (`read_policy`) được đọc thêm bảng `fingraph-dev-ops-alert-state` (sự cố watchdog). Role DE đã có quyền đọc DynamoDB `fingraph-dev-*`, nên không cần Terraform.
**Còn phải kiểm bằng tay (cần đăng nhập + MFA):** M1–M6 trong WORKSPACE-APP.md mục 7.

### Grafana độ trễ luồng + consumer lag; chi phí theo nhóm nguồn (12-26), ĐÃ apply / merge

**Độ trễ luồng (infra PR #59, gồm #48 đã đóng).** Chỉ đổi SQL và dashboard đẩy qua S3, không đổi user_data (máy Kafka có
`user_data_replace_on_change = true`: đổi user_data là thay máy).

- `rt.card_events.kafka_ts` = `_timestamp_ms` của Kafka engine (CreateTime producer). `event_ts` là đồng hồ mô phỏng nên
  không đo được trễ. MV ingest mới có cột này được tạo lúc `streaming.sh start` lần tới (streaming đang tắt; `stop` xoá MV).
- `60_lag.sql`: bảng `rt.consumer_lag` (TTL 14 ngày) + refreshable MV `rt.mv_consumer_lag` mỗi phút đọc
  `http://redpanda:9644/public_metrics` bằng `url()`: lag = `redpanda_kafka_max_offset − redpanda_kafka_consumer_group_committed_offset`.
  Chỉ group commit offset vào Redpanda mới có số (`fingraph-rt-clickhouse`); kafka-sink giữ mốc trong DynamoDB.
- Dashboard `card-fraud-realtime`, hàng **Độ trễ luồng**: trễ Kafka → ClickHouse p50/p95, trễ phát hiện đầu cuối p95 theo
  rule, consumer lag theo group, lag hiện tại (vàng ≥ 1.000, đỏ ≥ 10.000), tuổi lần đo cuối (đỏ > 3 phút).

```bash
cd terraform/envs/dev   # repo infra, profile fingraph-mcp
terraform apply -target='module.kafka.aws_s3_object.realtime'     # 1 thêm (60_lag.sql), 3 sửa
# trên máy (SSM):
sudo systemctl start fingraph-realtime-sync
docker compose exec -T clickhouse clickhouse-client -q "SELECT view, status, last_success_time FROM system.view_refreshes"
docker compose exec -T clickhouse clickhouse-client -q "SELECT * FROM rt.consumer_lag ORDER BY ts DESC LIMIT 3"
```

Kiểm 12-26 03:56Z: `mv_consumer_lag` Scheduled, lần đầu ghi 3 partition `card.authorizations`, lag 0 (khớp `rpk group describe`).

**Chi phí theo nhóm nguồn (ETL PR #68).** Tab Giám sát › Chi phí: bảng + biểu đồ theo nhóm (thư mục
`sourcing_etl/sources/<nhóm>/`, silver theo nguồn của dataset nó đọc). Khối Streaming mỗi job một ô: tiền máy Kafka/ngày
(CUR) chia theo % CPU; nút **Đo CPU** (step-up) gửi lệnh SSM cố định đọc `cpu.stat` của các cgroup trong 30 giây. Đo 12-26
(streaming tắt): ClickHouse 3 %, Redpanda 0,5 %, nhàn rỗi 95 %, tức khoảng 0,56 trên 0,59 USD/ngày là tiền máy chạy không.

**MCP.** Xem mục 8 (12-26: chuyển sang AWS MCP Server).

### Trợ lý AI trong app dùng model rẻ hơn (12-29), ĐÃ merge + deploy

ETL PR #89 (CI và Deploy dev xanh). Từ 12-29 trợ lý dữ liệu (`/tro-ly`) gọi Sonnet 4.6, trợ lý sử dụng (`/huong-dan`)
gọi Haiku 4.5. Trước đó cả hai đều gọi Opus 4.6 qua Bedrock (`bedrock-runtime`, IAM role của EC2).

| Trợ lý | Model ID | Giá niêm yết Anthropic, USD / 1 triệu token vào / ra |
|---|---|---|
| Dữ liệu | `global.anthropic.claude-sonnet-4-6` | 3 / 15 (Opus 4.6 là 5 / 25) |
| Sử dụng | `global.anthropic.claude-haiku-4-5-20251001-v1:0` | 1 / 5 |

Giá Bedrock tính riêng, xem trang giá Bedrock. Đánh giá agent (`agent/eval`) vẫn chạy Opus 4.6 để số liệu đồ án lặp lại được.

**Đổi model không cần sửa code:** đặt biến môi trường `FINGRAPH_AI_MODEL` / `FINGRAPH_HELP_MODEL` cho container app, rồi deploy lại.
Haiku 4.5 không nhận adaptive thinking / effort; `agent.loop.model_params` tự bỏ hai tham số này.

**Kiểm quyền gọi model** (profile `fingraph-mcp`, mỗi model một câu ngắn):
```bash
python - <<'PY'
import anthropic
c = anthropic.AnthropicBedrock(aws_profile="fingraph-mcp", aws_region="ap-southeast-1")
for m in ["global.anthropic.claude-sonnet-4-6", "global.anthropic.claude-haiku-4-5-20251001-v1:0"]:
    print(m, c.messages.create(model=m, max_tokens=20, messages=[{"role": "user", "content": "ping"}]).content[0].text)
PY
```
Kết quả 12-29: Sonnet 4.6, Haiku 4.5 và Opus 4.6 gọi được. Sonnet 5.5 và Haiku 5.5 trả 403 "not available for this account";
muốn dùng phải xin quyền model trong Bedrock console.

### Role data engineer đọc được lịch EventBridge Scheduler và rule EventBridge (12-29), ĐÃ apply

Infra PR #70 (modules/governance/iam.tf, statement `LichChayLietKe` và `LichChayDoc`) cùng ETL PR #94 (tool `aws_resources` của
trợ lý thêm loại `schedule` và `event_rule`). Lý do: trợ lý không tra được lịch sourcing. Lịch sourcing là **EventBridge
Scheduler**, không phải rule: group `fingraph-dev-jobs`, mỗi entry bật lịch có một schedule `src-<job>` (do Lambda
`schedule-sync` tạo), gọi Lambda `fingraph-dev-trigger`. Rule EventBridge của dự án: `job-succeeded` (chuỗi job),
`glue-job-failed`, `sfn-failed`, `data-watchdog` (rate 15 phút). Quyền mới chỉ để đọc (List/Get/Describe trên tài nguyên
`fingraph-dev-*`, bus default, lịch `default/fingraph-dev-*`); không tạo, sửa hay xoá được lịch.

**Apply:** apply có chọn lọc, **phải có `-refresh=false`** vì máy Kafka đã bị thu hồi (mục dưới). Nếu refresh, plan
kéo theo dựng lại máy Kafka; còn đặt `-var kafka_enabled=false` thì plan xoá 14 file cấu hình ClickHouse/Grafana trên S3.
```bash
cd terraform/envs/dev   # repo hạ tầng, main >= fe51d1a, profile TerraformAdmin (assume-all.ps1)
AWS_PROFILE=fingraph-mcp terraform plan -refresh=false -target='module.governance.aws_iam_role_policy.persona["data_engineer"]' -out=de.plan
# kiểm: "0 to add, 1 to change, 0 to destroy" và chỉ có dòng thêm (+)
AWS_PROFILE=fingraph-mcp terraform apply de.plan
```
**Kiểm** (profile data engineer):
```bash
aws scheduler list-schedules --profile fg-de-mcp --region ap-southeast-1
aws events list-rules --name-prefix fingraph-dev --profile fg-de-mcp --region ap-southeast-1
aws events list-targets-by-rule --rule fingraph-dev-job-succeeded --profile fg-de-mcp --region ap-southeast-1
```
Kết quả 12-29: đọc được cả ba. Group `fingraph-dev-jobs` trống vì **không entry sourcing nào bật lịch** (cả 110 entry có
`schedule_enabled = false` trong YAML); lịch duy nhất là `default/fingraph-dev-recsys-weekly` (ENABLED, `cron(0 22 ? * SUN *)`
giờ Việt Nam). Sourcing hiện chỉ chạy khi bấm tay hoặc theo chuỗi job.

### Máy Kafka bị AWS thu hồi Spot (12-29, 10:44 giờ VN), luồng streaming đã dừng

CloudTrail có `BidEvictedEvent` lúc 2026-12-29T10:44+07:00; máy `i-0f1064eac4a064a7e` (t3.medium spot) đã bị xoá. Từ lúc đó
Redpanda, ClickHouse, Grafana trên máy và các job streaming không chạy (đúng ý: demo streaming đã xong, cần tắt luồng).
Ổ dữ liệu `vol-0614bbf05b095af9e` (50 GB) vẫn còn, đang `available` (tháo rời), DLM vẫn snapshot hằng ngày.
Neptune `fingraph-dev-graph` vẫn `available` (db.t4g.medium), không tắt.

**Lưu ý:** state Terraform vẫn ghi máy cũ. Lần apply đầy đủ kế tiếp (refresh) sẽ **dựng máy Kafka mới** và gắn lại ổ dữ liệu,
vì `kafka_enabled = true`. Muốn giữ luồng tắt lâu dài thì đặt `kafka_enabled = false` trước lần apply đầy đủ đó (khi ấy
14 file cấu hình ClickHouse/Grafana trên S3 bị xoá, bật lại thì Terraform tải lên lại). Muốn bật lại streaming: apply đầy
đủ (refresh) để dựng máy, rồi `sudo /opt/fingraph/bin/streaming.sh start` qua SSM.

### Dựng lại máy Kafka sau lần thu hồi spot 12-29, bật lại streaming, chạy 8 job corebank (12-29, 18:5xZ), ĐÃ apply

Làm từ worktree `d:\hust_materials\worktrees\wt-infra-kafka` ở `origin/main` (fe51d1a), **`core.autocrlf=false`**: plan không
còn ghi lại 8 file `aws_s3_object.realtime` thành CRLF như lần 12-03.

```powershell
$env:AWS_PROFILE = "fingraph-mcp"
terraform -chdir=terraform/envs/dev plan -target='module.kafka.aws_instance.kafka[0]' -target='module.kafka.aws_volume_attachment.data[0]' -out=kafka.plan
terraform -chdir=terraform/envs/dev apply kafka.plan     # 2 tao, 0 doi, 0 xoa
# sau khi cloud-init xong (khoang 5 phut):
aws ssm send-command --instance-ids <id> --document-name AWS-RunShellScript `
  --parameters 'commands=["/opt/fingraph/bin/streaming.sh start","/opt/fingraph/bin/streaming.sh status"]'
```

| Kết quả | |
|---|---|
| Instance mới | `i-0df1da70cc3e827f9` (t3.medium spot, one-time), gắn lại `vol-0614bbf05b095af9e` ở `/dev/sdf`. cloud-init xong 19:00:33Z |
| Container | redpanda, clickhouse, corebank-db (healthy), grafana, console: Up. Topic và consumer group còn nguyên trên ổ dữ liệu |
| Streaming | `streaming.sh start` 19:01:38Z: `cards-stream`, `stream-iceberg`, `stream-dynamo.timer`, `kafka-sink.timer` active; ingest ClickHouse bật. `stream-iceberg` tiếp từ offset `{0: 404763, 1: 410995, 2: 392584}` |
| Corebank | `corebank_district` (chạy chờ kết quả) SUCCEEDED 19:04Z: Postgres nguồn trên máy mới kết nối được. 7 entry còn lại kích qua Lambda trigger: **8/8 SUCCESS** (account 6.041, card 45, client 132, disp 65, district 77, loan 215, standing_order 6.471, trans 25.298 bản ghi), 8 job silver `slv-corebank_*` tự chạy sau: SUCCEEDED |
| kafka-sink | `cards_authorizations` lô đầu sau khi dựng máy (19:06:54Z): SUCCESS, 819 tin |

**Chi phí:** máy Kafka chạy khoảng 0,6 USD/ngày. Tắt luồng (giữ máy): `streaming.sh stop`. Tắt hẳn: `kafka_enabled = false`.

### Chạy toàn bộ sourcing một lần bằng lịch EventBridge (12-29, 18:26 UTC = 01:26 giờ VN 12-30), lấy minh chứng slide

Kiểm trước (12-29, 18:15Z): 49 entry trong repo, 38 entry `enabled: true`, chưa entry nào bật lịch. Bỏ ra 9 entry chắc
chắn hỏng: 8 entry JDBC `corebank_*` (Postgres nguồn chạy trên máy Kafka, máy đã bị thu hồi spot) và
`cards_authorizations` (profile `edge`, cũng chạy trên máy Kafka). Còn 30 entry. Glue `src-shell` cho 50 lần chạy song
song, `src-spark` cho 10 (6 entry Spark), nên chạy cùng lúc không vướng giới hạn.

Cách làm: **hotfix trực tiếp bảng `fingraph-dev-src-job-config`** (role data engineer), không sửa YAML. Mỗi entry:
`schedule_enabled = true`, `schedule_expression = at(2026-12-29T18:26:00)` (lịch chạy **một lần**, UTC),
`config_origin = hotfix`, `hotfix_by`, `hotfix_at`, bỏ `paused`. DynamoDB Stream gọi Lambda `schedule-sync`
(`SCHEDULES_ENABLED=true`), Lambda tạo 30 lịch `src-<job>` trong group `fingraph-dev-jobs`, đích Lambda `fingraph-dev-trigger`.

```powershell
# Chạy lại (đổi giờ trong at(...), danh sách entry như trên). Script ở scratchpad, nội dung chính:
#   table.update_item(Key={"job_name": n}, UpdateExpression="SET schedule_enabled=:t, schedule_expression=:e,
#     config_origin=:h, hotfix_by=:b, hotfix_at=:a REMOVE paused", ...)
aws scheduler list-schedules --group-name fingraph-dev-jobs --profile fg-de-mcp          # 30 lịch ENABLED
aws scheduler get-schedule --group-name fingraph-dev-jobs --name src-santander_train --profile fg-de-mcp
```

Kết quả tạo lịch: 30/30 lịch `ENABLED`, `at(2026-12-29T18:26:00)`, múi giờ UTC.

Kết quả chạy (RUN# trong `src-job-log`, xong lúc 18:40Z): **12 SUCCESS, 9 NO_DATA, 9 FAILED**; 10 job silver đi sau SUCCEEDED.
- NO_DATA (đúng, không có file mới so với mốc): 4 entry aml, `cards_chargebacks`, `paysim_eod`, `paysim_labels`,
  `onedrive_uploads`, `lending_default_labels` (`_inbox/lending/labels/` trống).
- FAILED: 9 entry berka. `relational.fel.cvut.cz:3306` (MariaDB công khai của CTU) không kết nối được, cả từ Glue
  (`Errno 99` / `Communications link failure`) lẫn từ máy cá nhân (cổng 3306 và HTTPS đều không phản hồi, DNS vẫn ra
  147.32.80.128). Lỗi phía nguồn ngoài; `silver_berka` giữ nguyên dữ liệu cũ. Chạy lại khi CTU sống lại.
- `opensanctions_delta` lần đầu FAILED đúng thiết kế: `MAT LIEN TUC`, mốc `20261101194958-ois` cũ hơn bản delta cũ nhất
  nguồn còn giữ (`20261204194704-its`). Vì `opensanctions_entities` (CDC5) vừa nạp đủ lúc 18:26Z, đã xoá
  `CKPT#LATEST` (lịch sử `CKPT#<iso>` vẫn còn) và chạy lại: SUCCESS.

```powershell
aws dynamodb delete-item --table-name fingraph-dev-src-job-log --profile fg-de-mcp `
  --key '{\"job_name\":{\"S\":\"opensanctions_delta\"},\"run_key\":{\"S\":\"CKPT#LATEST\"}}'
aws lambda invoke --function-name fingraph-dev-trigger --profile fg-de-mcp --cli-binary-format raw-in-base64-out `
  --payload '{\"job_id\":\"src.opensanctions_delta\"}' out.json
```

Mỗi job hỏng gửi 2 mail (rule `glue-job-failed` và `sfn-failed`), nên 10 lần FAILED thành khoảng 20 mail.

**Hoàn tác:** lịch `at()` chỉ chạy một lần, xong thì nằm yên. Lần deploy ETL kế tiếp, `config-sync` thấy
`config_origin = hotfix` nên in cảnh báo, ghi lại `schedule_enabled`/`schedule_expression` theo YAML (đang tắt), và
`schedule-sync` xoá 30 lịch. Muốn dọn ngay: đặt `schedule_enabled = false` cho 30 entry, hoặc tạm dừng lịch trên app.

### Bật lại luồng streaming thẻ, kiểm Neptune (12-28, 14:51Z), ĐÃ chạy

- `sudo /opt/fingraph/bin/streaming.sh start` qua SSM trên `i-0f1064eac4a064a7e`. Kết quả:
  - cờ `BAT tu 2026-12-28T14:51:26Z`;
  - 4 unit `enabled / active`;
  - ClickHouse ingest MV 1;
  - lag 0.
- Neptune `fingraph-dev-graph` không bị dừng từ 12-27 (vẫn `available`):
  - engine `healthy`, khởi động 12-27 03:35Z;
  - `MATCH (n) RETURN count(n)` qua `fingraph-dev-neptune-ops` ra 972.039 đỉnh;
  - `neptune-session.ps1 summary` báo "Statistics are disabled". Đây là cấu hình sẵn của cụm, không phải lỗi; đếm bằng action `query`.

**Tắt khi xong:** `streaming.sh stop` và `neptune-session.ps1 stop -Profile fingraph-mcp`.

### Tắt tạm luồng streaming thẻ (12-27, 16:10Z), ĐÃ chạy

Tắt theo yêu cầu, hôm sau chạy tiếp. Lệnh chạy qua SSM trên máy Kafka `i-0f1064eac4a064a7e` (`fingraph-dev-kafka`, profile fingraph-mcp):

```
sudo /opt/fingraph/bin/streaming.sh stop
```

Kết quả:
- cờ `TAT`;
- `fingraph-cards-stream.service`, `fingraph-kafka-sink.timer`, `fingraph-stream-iceberg.service`, `fingraph-stream-dynamo.timer` đều `disabled / inactive`;
- ClickHouse ingest MV về 0;
- lag `fingraph-rt-clickhouse` 0, `fingraph-src-stream-iceberg` 0.

`fingraph-kafka-sink.service` và `fingraph-stream-dynamo.service` hiện `failed`. Lý do: lệnh stop cắt hai lần chạy vừa khởi động lúc 16:09:57 (TERM 16:10:02). Hai lần chạy đó chưa ghi gì:
- mốc kafka-sink vẫn là SUCCESS 16:04:29 (`{'0': '373921', '1': '380233', '2': '361953'}`);
- lần sau đọc tiếp từ mốc này.

Máy Kafka (Redpanda, ClickHouse, Grafana, Postgres) vẫn chạy.

**Bật lại:** `sudo /opt/fingraph/bin/streaming.sh start` qua SSM trên cùng máy. Bật trong vòng 7 ngày (retention topic), tức trước 01-03-2027. Kiểm bằng `streaming.sh status`.

### Job Glue bảo trì Iceberg cho bảng streaming `stg_stream` (12-27), ĐÃ merge + apply + chạy thử

**Vì sao.** Bảng `stg_stream.card_events` do `fingraph-stream-iceberg` commit mỗi phút: khoảng 1.440 file 23 KB và chừng ấy snapshot mỗi ngày. Athena và job DynamoDB đọc chậm dần, metadata phình to. Lệnh tay `scripts/iceberg_maintenance.py` cần máy có credential DE, nên giao việc này cho một job Glue chạy theo lịch.

**Đã dựng** (repo hạ tầng #67, #68, #69; repo ETL #82):
- **Job `fingraph-dev-stream-iceberg-maint`:**
  - G.1X × 2, timeout 60 phút, chạy một lần mỗi lúc;
  - dùng lại `silver/main.py --MODE maintain` với `--DATABASES stg_stream`;
  - giữ snapshot 1 ngày (ít nhất 60 snapshot); xoá file mồ côi cũ hơn 2 ngày; gộp về khoảng 64 MB, chỉ gộp khi có từ 5 file trở lên.
- **Lịch:** trigger `cron(0 19 * * ? *)`, tức 02:00 giờ VN; tắt hoặc bật bằng biến `stream_maintenance_enabled` trong `terraform.tfvars`.
- **`--CONCURRENT_WRITES true`** (ETL #82, `transforms/ops/iceberg_maintenance.py`). Luồng sink vẫn ghi trong lúc gộp, nên số dòng trước và sau khác nhau là bình thường. Chế độ này không so tổng số dòng nữa. Thay vào đó, với mỗi snapshot `replace` do job tạo ra, nó so số dòng với snapshot cha (`VERSION AS OF`); lệch là báo lỗi bước.
- **Lake Formation:** role silver có ALL trên database và bảng `stg_stream` (`governance/lakeformation.tf`: `stream_maint_db`, `stream_maint_tables`).
- **Connection pool S3FileIO = 4000** (`spark.sql.catalog.glue_catalog.http-client.apache.max-connections`).
  - Hai lần chạy đầu, với mặc định rồi 500, `rewrite_data_files` lỗi hết khoảng 1.260 file: `ConnectionPoolTimeoutException: Timeout waiting for connection from pool`.
  - Nguyên nhân: Iceberg mở mọi file của một task cùng lúc (`BaseReader.loadAllTasks`), mỗi file giữ một kết nối.
  - Bước expire / orphan vẫn chạy được, và job vẫn báo SUCCEEDED. Phải đọc dòng `[maint]` trong log output mới thấy `failed_data_files_count`.

**Apply có chọn lọc:**
```bash
cd terraform/envs/dev
eval "$(aws configure export-credentials --profile fingraph-mcp --format env)"; export AWS_REGION=ap-southeast-1
terraform plan -out=/tmp/maint.plan \
  -target='module.silver.aws_glue_job.stream_maintenance[0]' -target='module.silver.aws_glue_trigger.stream_maintenance[0]' \
  -target='module.governance.aws_lakeformation_permissions.stream_maint_db[0]' \
  -target='module.governance.aws_lakeformation_permissions.stream_maint_tables[0]'
terraform apply /tmp/maint.plan
```

**Chạy tay và kiểm kết quả:**
```bash
export AWS_REGION=ap-southeast-1
R=$(aws glue start-job-run --profile fg-de-mcp --job-name fingraph-dev-stream-iceberg-maint --query JobRunId --output text)
# chờ SUCCEEDED (khoảng 6–8 phút), rồi đọc dòng tổng kết
MSYS_NO_PATHCONV=1 aws logs filter-log-events --profile fg-de-mcp --log-group-name /aws-glue/jobs/output \
  --log-stream-name-prefix $R --filter-pattern '?rewrite_data_files ?TONG' --query "events[].message" --output text
```

**Kết quả lần chạy `jr_a240c677…` (389 giây):**
- data file 1.275 → **5**; dung lượng 29,2 → **11,3 MB**;
- `rewritten_data_files_count` 1.276, `failed_data_files_count` 0, `failed_steps` 0;
- số dòng 201.065 → 201.419 (sink ghi thêm trong lúc chạy).

**Chi phí:** khoảng 2 DPU × 7 phút mỗi ngày ≈ 0,1 USD/ngày.

**Tắt:** đặt `stream_maintenance_enabled = false`, rồi apply lại các target trên. Terraform gỡ job, trigger và quyền LF.

### Xác thực lại (step-up) chỉ nhập mã MFA (12-27), ĐÃ merge + apply + deploy

**Vì sao.** Thao tác nhạy cảm trên app (dừng job, sửa checkpoint, mở Console) cần xác thực lại sau 60 phút. Trước đây popup mở lại toàn bộ màn đăng nhập Cognito. Bạn muốn popup chỉ hỏi mã MFA của tài khoản đang dùng.

**Cách làm:**
- **Repo hạ tầng #66** (`modules/portal/public.tf`): app client Cognito thêm scope `aws.cognito.signin.user.admin`, ở cả `allowed_oauth_scopes` lẫn `client_kwargs` trong TOML auth ở SSM. Có scope này thì access token của người dùng gọi được `VerifySoftwareToken`.
- **Repo ETL #81** (`apps/web/login.py`):
  - token được giữ trong RAM của server (một worker uvicorn); cookie chỉ chứa id ngẫu nhiên;
  - `POST /api/auth/stepup` nhận mã 6 số và gọi `VerifySoftwareToken`;
  - sai 5 lần trong 5 phút thì trả 429; một mã đã dùng bị chặn trong 120 giây;
  - mỗi lần xác thực lại được ghi audit `stepup`;
  - nếu không kiểm được (server khởi động lại nên mất token, token hết hạn, hoặc tài khoản chưa có TOTP), popup chuyển sang đăng nhập Cognito đầy đủ như cũ.
- **Cũng trong ETL #81:**
  - trang Giám sát hiện job streaming, mỗi lần chạy có link Step Functions / Glue;
  - trang Chi phí có ô chi phí cho từng job streaming (ước tính theo thời gian chạy, nút "Đo lại ngay");
  - Athena trả lời rõ khi truy vấn cột metadata Iceberg (`committed_at`... phải đọc từ bảng `"card_events$snapshots"`).

**Apply có chọn lọc:**
```bash
terraform plan -out=/tmp/stepup.plan -target='module.portal.aws_cognito_user_pool_client.portal[0]' -target='module.portal.aws_ssm_parameter.auth[0]'
terraform apply /tmp/stepup.plan
```

Plan có thể kéo theo Lambda `recsys_api`, do hash zip lệch khi build trên Windows. Trước khi apply, kiểm sha256 của `reco_api.py` đang chạy có bằng bản local không (12-27: bằng nhau, Lambda vẫn Active).

**Deploy app:** merge ETL thì CI đẩy image lên ECR, rồi timer portal-deploy trên EC2 (2 phút một lần) kéo image mới. Kiểm: `/fingraph/dev/etl/release` = commit merge, container chạy đúng tag đó.

**Quay lại như cũ:** revert ETL #81 là đủ, vì scope thừa không gây hại. Muốn gỡ cả scope thì revert hạ tầng #66 rồi apply 2 target trên. Người dùng phải đăng nhập lại để nhận token mới.

### Data engineer đủ quyền: Step Functions, Glue, Athena, S3, admin Lake Formation (12-27), ĐÃ merge + apply

**Vì sao.** Console mở từ app báo thiếu quyền ở 3 chỗ:
- Step Functions: `states:DescribeStateMachineForExecution` (role chỉ có 6 action);
- S3: không thấy danh sách bucket;
- Lake Formation: `ListLFTags`.

Bạn yêu cầu cho data engineer đủ quyền trên các dịch vụ phục vụ dữ liệu, kể cả Lake Formation.

**Quyền gồm 2 lớp.** Quyền thật = IAM role (repo hạ tầng) ∩ session policy của app; sau đó Lake Formation lọc thêm theo bảng / cột.

**1. IAM role `fingraph-dev-data-engineer`** (repo hạ tầng #64, #65; `modules/governance/iam.tf`):
- `states:*` trên state machine / execution / express / mapRun `fingraph-dev-*`;
- `glue:*`. Tạo hoặc sửa định nghĩa job vẫn cần `iam:PassRole` (không cấp), nên job vẫn do Terraform / CI quản lý;
- `athena:*` trên workgroup của DE và workgroup engine;
- S3:
  - `Get*` / `List*` trên bucket lakehouse và bucket kết quả Athena;
  - ghi được bucket kết quả;
  - các quyền cấp account mà trang S3 của Console gọi;
  - **Deny `s3:*` trên bucket `fingraph-tfstate-*`** (state chứa mật khẩu; managed policy LF cho `ListBucket` trên `*`, nên phải chặn tường minh);
- Lake Formation:
  - DE chuyển từ `read_only_admins` sang **`admins`** (`envs/dev/main.tf`);
  - gắn managed policy `AWSLakeFormationDataAdmin` (`lakeformation:*` + quyền đọc IAM / Glue cho Console);
  - policy này **Deny `PutDataLakeSettings`**, nên DE không tự đổi được danh sách admin.

**2. Session policy Console của app** (repo ETL PR #80, `apps/web/workspace.py` `console_policy`): `Allow *`, tức Console có đúng quyền của role, không cắt thêm. Các phiên khác của app (xem, thao tác, checkpoint...) vẫn hẹp như cũ.

**Apply có chọn lọc, làm 2 bước.** Module governance phụ thuộc module catalog. Nếu plan chung một lần, mọi data source của governance bị hoãn và plan hiện cả 4 role persona bị "update".

```bash
cd terraform/envs/dev
eval "$(aws configure export-credentials --profile fingraph-mcp --format env)"; export AWS_REGION=ap-southeast-1
terraform plan -out=/tmp/lf.plan -target='module.catalog.aws_lakeformation_data_lake_settings.this[0]' && terraform apply /tmp/lf.plan
terraform plan -out=/tmp/iam.plan -target='module.governance.aws_iam_role_policy.persona["data_engineer"]' \
  -target=module.governance.aws_iam_role_policy_attachment.de_lf_admin && terraform apply /tmp/iam.plan
```

Lưu ý: ngay sau khi merge, workflow "Terraform Plan" trên main giữ state lock khoảng 1–2 phút (lỗi `PreconditionFailed 412`). Chờ nó chạy xong rồi apply lại.

**Kiểm (profile `fg-de-mcp`):**
- `describe-state-machine-for-execution` trả `fingraph-dev-job-runner`;
- `s3api list-buckets` trả 3 bucket;
- `s3 ls` bucket kết quả Athena OK;
- `get-public-access-block` OK;
- `lakeformation list-lf-tags` / `list-permissions` OK;
- `glue get-jobs` trả 10 job;
- `s3 ls` bucket tfstate bị `AccessDenied`;
- `simulate-principal-policy`: `PutDataLakeSettings` = explicitDeny, `GrantPermissions` = allowed;
- `get-data-lake-settings`: admins = data-engineer, TerraformAdmin, github-actions; read-only = rỗng.

**Quay lại như cũ:** revert #64 và #65, rồi apply lại 2 bước trên. Nhớ gỡ `de_lf_admin` trước, vì nếu không, role vẫn giữ managed policy.

### Một mã MFA cho cả 4 profile, nạp lại Neptune, mở giao diện ClickHouse (12-27), ĐÃ merge + apply

**1. `assume-all.ps1` chỉ hỏi một mã MFA** (repo hạ tầng #62, #63; thay cách "mỗi role một mã" từ 12-12).
- Mã MFA dùng một lần để assume thẳng TerraformAdmin 12 giờ (`fingraph-mcp` + biến môi trường cho Terraform).
- `fg-de-mcp`, `fg-analyst-mcp`, `fg-client2-mcp` thành profile `role_arn` + `source_profile = fingraph-mcp` trong `~/.aws/config`,
  không còn credential tĩnh. CLI / boto3 / MCP tự assume lại mỗi giờ (role chaining tối đa 1 giờ) cho tới khi TerraformAdmin hết hạn.
- Lần chạy đầu, 3 persona bị `AccessDenied`: AWS **không** mang cờ MFA qua role chaining, nên `aws:MultiFactorAuthPresent = true` trong
  trust của persona chặn. Sửa ở #63: trust persona thêm statement `AdminChain` cho riêng role TerraformAdmin (biến
  `admin_chain_role_arns` của `modules/governance`). Không mở thêm quyền: TerraformAdmin có AdministratorAccess, sửa được chính trust
  này, và chỉ lấy được khi có MFA.
- Apply có chọn lọc: `-target=module.governance.aws_iam_role.persona`, 0 thêm / 4 đổi (analyst, customer_client_2, data_engineer,
  ops_viewer) / 0 xoá. Sau apply cả 3 persona assume được (`assumed-role/fingraph-dev-data-engineer/namth-fg-de-mcp`, ...).
- `-PerRole`: cách cũ, mỗi role một mã, persona giữ credential tĩnh 12 giờ.

```powershell
. .\scripts\iam\assume-all.ps1                 # mot ma MFA
. .\scripts\iam\assume-all.ps1 -PerRole        # cach cu, moi role mot ma
# chay lai thay doi trust (envs/dev, bien AWS_* cua TerraformAdmin):
terraform plan -target='module.governance.aws_iam_role.persona' -out trust.plan; terraform apply trust.plan
```

**2. Nạp lại Neptune** (`neptune-session.ps1 -Action start` rồi `-Action load -Profile fingraph-mcp`, scope `aml_investigation`).

| Bước | Kết quả |
|---|---|
| Khởi động cụm | `stopped` → `available` khoảng 25 phút |
| Export Glue `onto.export_neptune` | `jr_95daef22…`, thư mục `_ops/neptune/s20261227T1030/` |
| Load `53d4e3c3-833b-4cdf-8ca1-8b88c25d2453` | **`LOAD_COMPLETED`, 18.879.161 bản ghi, 149 file, 3.174 giây, 0 lỗi** (parse / kiểu / insert / trùng) |
| Đếm trên Neptune | **972.039 đỉnh, 1.999.124 cạnh** (12-06: 794.568 / 1.596.654) |

- Bước `summary` cuối script báo 400 "Statistics are disabled": DFE statistics đang tắt, không ảnh hưởng dữ liệu.
- Chưa đối soát Neptune với Iceberg lần này.
- Credential 12 giờ nên không còn đứt giữa lần nạp như 12-06.
- **Tắt sau demo:** `.\scripts\neptune-session.ps1 -Action stop -Profile fingraph-mcp`.

**3. Streaming:** kiểm 27-12 vẫn bật từ 26-12 11:35Z, đủ 5 thành phần. Lag: `fingraph-rt-clickhouse` 3, `fingraph-src-stream-iceberg` 33.
Nhịp producer lúc 11:20 giờ VN khoảng 30 giao dịch/phút.

**4. Giao diện gốc của ClickHouse** (`/play`, `/dashboard`). Container không publish cổng ra máy chủ, nên forward thẳng tới IP container
trong mạng Docker (27-12: `172.18.0.4`, đổi khi container khởi động lại):

```powershell
# IP: sudo docker inspect -f "{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}" fingraph-clickhouse-1  (qua SSM)
aws ssm start-session --profile fingraph-mcp --target $K --document-name AWS-StartPortForwardingSessionToRemoteHost --parameters '{\"host\":[\"172.18.0.4\"],\"portNumber\":[\"8123\"],\"localPortNumber\":[\"8123\"]}'
# mo http://localhost:8123/play, user grafana, mat khau: sudo cat /data/realtime-secrets/clickhouse_grafana_password
```

Kiểm: `SELECT count() FROM rt.card_events` = 228.982; `INSERT` bị từ chối `READONLY` qua cả GET và POST.

### Luồng streaming Kafka → Iceberg staging → DynamoDB (12-26), ĐÃ merge + apply, máy Kafka ĐÃ thay

| Việc | Repo / PR | Trạng thái |
|---|---|---|
| `streaming/iceberg_sink.py`, `streaming/dynamo_upsert.py`, panel "Luồng staging" ở Giám sát › Streaming | ETL #71 | merge, Deploy dev xanh |
| Sửa "Invalid Date" trang chi tiết cảnh báo; chỉ đếm giao dịch mới ở `stream-dynamo`; "phút trước" không âm | ETL #72 | xem PR |
| Database `stg_stream`, 2 bảng DynamoDB, IAM `stream-stage`, grant LF, unit systemd, `streaming.sh` | infra #60 | merge `c9dd236`, ĐÃ apply có chọn lọc |
| Giám sát nhanh hơn: nguồn của một tab chạy song song, cả tab trong cache (bản cũ + làm mới nền), nạp sẵn lúc khởi động và 2 phút/lần khi có người xem; lần mở đầu Chi phí 13,5 → 3,7 giây, Streaming 9,6 → 5,9 giây, Spark 3,6 → 1,6 giây, lần sau dưới 30 ms | ETL #73 | merge `bcb2dc2`, Deploy dev xanh, máy app chạy image mới 08:24Z |
| Trước demo: Workspace ẩn 3 transform `*.iceberg_maintenance` chưa có Glue job; Giám sát hiện giờ số liệu; Độ tươi hiện hết khi chưa có ngưỡng theo dõi; Tải CSV ra đủ dòng (LIMIT tự thêm = 100.000) | ETL #74 | merge `597fa5c`, Deploy dev xanh, máy app chạy image mới 09:28Z |
| Role data-engineer thêm quyền Spark UI của Glue console (`glue:RequestLogParsing`, `GetStages`...). Cùng lần apply sửa lệch `ops_instance_ids` sang máy Kafka mới `i-0f1064eac4a064a7e` (trước đó nút Bật/Tắt/Tình trạng streaming gửi SSM bị từ chối). Chạy lại: `terraform -chdir=terraform/envs/dev apply -target='module.governance.aws_iam_role_policy.persona["data_engineer"]'` | infra #61 | apply 12-26, plan chỉ thêm; `simulate-principal-policy` → allowed |
| Link AWS Console từ app đọc được script job (`_ops/etl/`, `_ops/glue-scripts/`) và log Spark (`_ops/spark-logs/`); dữ liệu lake vẫn chặn (đã kiểm bằng `simulate-custom-policy`). Workspace và Giám sát › Streaming có bảng tình trạng lấy từ máy Kafka: job nào bật, container, ClickHouse `rt`, consumer lag | ETL #75 | CI xanh |

Thiết kế: [../etl/STREAMING-ICEBERG.md](../etl/STREAMING-ICEBERG.md).

**Apply ba bước** (repo infra, `terraform/envs/dev`, profile `fingraph-mcp`):

```bash
# 1. database, grant glue role, bảng DynamoDB, IAM (6 thêm)
terraform apply \
  -target='module.catalog.aws_glue_catalog_database.this["stg_stream"]' \
  -target='module.catalog.aws_lakeformation_permissions.glue_role_db["stg_stream"]' \
  -target='module.catalog.aws_lakeformation_permissions.glue_role_tables["stg_stream"]' \
  -target='module.kafka.aws_dynamodb_table.stream' \
  -target='module.kafka.aws_iam_role_policy.stream_stage'
# 2. grant LF cho role máy Kafka và DE (5 thêm). ARN role máy Kafka dựng tay trong envs/dev/main.tf
#    để target governance không kéo cả module kafka
terraform apply \
  -target='module.governance.aws_lakeformation_permissions.stream_db' \
  -target='module.governance.aws_lakeformation_permissions.stream_tables' \
  -target='module.governance.aws_lakeformation_permissions.stream_location' \
  -target='module.governance.aws_lakeformation_permissions.de_db["stg_stream"]' \
  -target='module.governance.aws_lakeformation_permissions.de_tables["stg_stream"]'
# 3. thay máy (user_data đổi + user_data_replace_on_change = true): 2 thêm, 2 huỷ. Ổ /data giữ nguyên
terraform apply \
  -target='module.kafka.aws_instance.kafka[0]' \
  -target='module.kafka.aws_volume_attachment.data[0]'
```

**Máy Kafka bị thay:** `i-000c142633bfd247c` → `i-0f1064eac4a064a7e` (10.0.0.134). App tìm máy theo tag nên không cần
sửa gì. Sau cloud-init: mọi unit đã cài, đang tắt; còn trống 2.414 / 3.835 MB RAM.

**Bật / tắt** (hoặc nút ở Workspace › Streaming, cần step-up):

```bash
aws ssm send-command --instance-ids <id máy Kafka> --document-name AWS-RunShellScript \
  --parameters 'commands=["/opt/fingraph/bin/streaming.sh start"]'   # stop | status
```

**Kiểm 12-26** (bật lúc 05:28Z):
- `stream-iceberg` đọc từ đầu topic và theo kịp (lag 3). Lần đầu `stream-dynamo`: 45.713 giao dịch, 33.828 thẻ,
  114 giây; các lần sau khoảng 5 giây, trễ staging → DynamoDB 11–139 giây. Sink dùng khoảng 480 MB RAM.
- Athena: 45.771 dòng = 45.771 `trans_num` khác nhau; mỗi partition số dòng = max − min + 1.
- SIGKILL `stream-iceberg` lúc 05:37:25Z: systemd khởi động lại, đọc tiếp từ offset trong snapshot
  `{0: 293809, 1: 299649, 2: 281564}`. Sau đó mỗi partition n = số offset khác nhau = khoảng offset
  (15.403 / 15.155 / 15.374): không mất, không trùng.

**Đã tắt lại** sau khi kiểm và chụp ảnh (12-26 khoảng 06:10Z, `streaming.sh stop`), giữ đúng trạng thái tắt như trước. Offset
của `stream-iceberg` nằm trong snapshot Iceberg, nên bật lại thì đọc tiếp, không mất.

**Bật lại 12-26 11:35:47Z** theo yêu cầu, để đo số liệu và chi phí các job streaming. Lệnh: `sudo /opt/fingraph/bin/streaming.sh start` qua SSM trên máy Kafka
`i-0f1064eac4a064a7e`, hoặc nút Bật ở Workspace › Streaming. Kiểm sau 2 phút: 4 unit active, ClickHouse ingest bật, 172 bản ghi trong 5 phút,
p95 độ trễ producer → ClickHouse 2,6 giây, lag `fingraph-rt-clickhouse` 8, `fingraph-src-stream-iceberg` 135, RAM trống khoảng 1,5 GB.
Tắt khi không demo: `streaming.sh stop` (hoặc nút Tắt). Máy Kafka vẫn tính tiền khi luồng tắt; muốn tiết kiệm hơn thì tắt cả máy.

### Workspace cho data engineer: SQL ClickHouse, checkpoint, job streaming (12-26), ĐÃ merge + deploy

ETL #76 (3cfc603), #77 (c607166), #78 (45c77d2). Không đổi hạ tầng: dùng role DE và phiên theo việc có sẵn
(`checkpoint_policy` ghi Get/Query/Put/Delete trên `fingraph-dev-src-job-log`; role DE vốn có quyền này).

- **Dữ liệu › SQL, engine ClickHouse (#76).** App gọi `POST /grafana/api/ds/query` (datasource `clickhouse-rt`) với user Grafana
  là người đang đăng nhập. ClickHouse chặn ghi bằng profile `readonly_rt` (readonly=2, 30 giây, 256 MB); app chặn thêm hàm bảng,
  `FORMAT` / `INTO OUTFILE`, nhiều câu, và tự thêm `LIMIT 10001`.
- **Checkpoint (#77).** Tab Checkpoint ở trang job `src.*` và `stm.card_profile_dynamo`: lùi về bản lịch sử, đặt tay, xoá,
  tra offset Kafka theo thời điểm (`rpk topic consume -o @<ms>` qua SSM). Chỉ sửa được khi lịch tạm dừng / unit trên máy Kafka đã tắt.
  Mỗi lần sửa ghi thêm bản `CKPT#<iso>#manual-<user>` để hoàn tác.
- **Job streaming (#78).** Workspace › Streaming › bảng "Job streaming", trang `/streaming/<job>`: bật / tắt từng unit, cấu hình
  `streaming_etl/jobs/*.yml` + hotfix (`stm.<job>` / `CONFIG#HOTFIX`, chỉ dùng khi `base_sha` trùng main), kéo lại dữ liệu
  (`CKPT#SEEK` cho Iceberg; `rpk group seek` cho ClickHouse).

**Sau deploy 12-26 (12:4xZ):** portal chạy image `45c77d2`. Khởi động lại `fingraph-stream-iceberg` để nạp code mới
(timer `stream-dynamo` tự nạp ở lần chạy sau):

```bash
aws ssm send-command --instance-ids i-0f1064eac4a064a7e --document-name AWS-RunShellScript \
  --parameters 'commands=["systemctl restart fingraph-stream-iceberg.service"]'
# hoặc nút Khởi động lại ở trang /streaming/card_events_iceberg
```

Kiểm: log `cau hinh main 720a12255c (streaming_etl/jobs/card_events_iceberg.yml)` (máy Kafka không có PyYAML, đọc bằng
`streaming/config.py` `mini_yaml`, ra cùng sha với app); đọc tiếp từ offset `{0: 298993, 1: 304820, 2: 286696}`;
lần `stream-dynamo` kế tiếp SUCCESS (882 dòng, 437 giao dịch, 878 thẻ).

Lưu ý quyền: role máy Kafka không có `dynamodb:DeleteItem` trên job_log, nên sau khi áp `CKPT#SEEK` job chỉ ghi `applied_at`
(item tự hết hạn sau 1 ngày theo `expires_at`).

### Tăng tốc API rủi ro, SQL bất đồng bộ, hotfix entry, database `sandbox` (12-26), ĐÃ merge + apply

| Việc | Repo / PR | Trạng thái |
|---|---|---|
| Ô rủi ro: truy vấn song song, cache trả bản cũ rồi làm mới nền (1 giờ / 1 ngày), nạp sẵn khi khởi động | ETL #64 | merge (gộp qua #65) |
| SQL bất đồng bộ (hết 504 khi quá 60 giây), nút Huỷ, EXPLAIN / DESCRIBE / SHOW, giá trị đúng kiểu, MB quét + USD, CSV tới 100 nghìn dòng, cột Chất lượng cho lần chạy silver | ETL #65 | merge, CI main xanh |
| Sửa entry YAML trên app (hotfix vào DynamoDB, step-up), Đồng bộ lại từ main; `config_sync` ghi đè hotfix và in CẢNH BÁO | ETL #66 | merge `baa47e8` |
| SQL ghi có chặn cho data-platform, trang chi tiết bảng, editor nhiều tab | ETL #67 | merge `89176dd`, Deploy dev xanh |
| Dòng dữ liệu đầu cuối, xu hướng chất lượng silver, backfill trên app (chế độ pending, step-up) | ETL #69 | merge, Deploy dev xanh |
| Trung tâm báo cáo `/bao-cao` (báo cáo mô hình trong image + `_ops/recsys`, `_ops/benchmark`, `_ops/cost/ce`, `_ops/backfill`) | ETL #70 | merge `dcf0427`, Deploy dev xanh |
| Glue database `sandbox` (`track-a/sandbox/`) + grant LF cho glue role và DE; role data engineer là **read-only admin** Lake Formation | infra #57 | merge, ĐÃ apply có chọn lọc |

**Vì sao DE là read-only admin.** Người không phải admin LF gọi `ListPermissions` chỉ thấy grant của chính mình,
nên trang chi tiết bảng không biết cột nào bị che với analyst. Read-only admin xem được mọi grant nhưng không cấp
hay thu được. ARN dựng từ tên role (`arn:aws:iam::<account>:role/fingraph-dev-data-engineer`), không lấy output của
module governance, vì governance `depends_on` catalog nên lấy output sẽ thành vòng phụ thuộc.

**Không đặt lifecycle xoá file cho `sandbox`.** Xoá file dưới một bảng Iceberg mà metadata còn trỏ tới làm hỏng bảng.
Dọn bằng `DROP TABLE` (app chỉ cho DROP TABLE trong `sandbox`).

**Apply hai bước.** Plan chung một lần kéo theo 4 role persona với `assume_role_policy -> (known after apply)`:
data source trust policy của governance bị hoãn vì module catalog còn thay đổi. Nội dung không đổi (code vẫn MFA +
PortalEc2), nhưng tách hai bước thì bước 2 không còn đụng persona.

```bash
cd terraform/envs/dev   # repo infra, profile fingraph-mcp
terraform apply \
  -target='module.catalog.aws_glue_catalog_database.this["sandbox"]' \
  -target='module.catalog.aws_lakeformation_permissions.glue_role_db["sandbox"]' \
  -target='module.catalog.aws_lakeformation_permissions.glue_role_tables["sandbox"]' \
  -target='module.catalog.aws_lakeformation_data_lake_settings.this[0]'      # 3 thêm, 1 sửa
terraform apply \
  -target='module.governance.aws_lakeformation_permissions.de_db["sandbox"]' \
  -target='module.governance.aws_lakeformation_permissions.de_tables["sandbox"]'  # 2 thêm, không persona
aws lakeformation get-data-lake-settings --query 'DataLakeSettings.ReadOnlyAdmins'   # -> role data engineer
```

Kiểm: trang `/du-lieu/bang/silver_cards/card_authorization` hiện 7 cột (dob, first_name, last_name, lat, lon, street,
zip) bị che với "Nhân viên (analyst)". Đã chạy thử ghi thật 12-26: CTAS / INSERT / DELETE có WHERE / DROP trong `sandbox` chạy được; DELETE không WHERE
và DROP bảng silver bị chặn (400).

### Workspace nền tảng trong app + Grafana / Redpanda Console qua app (12-24), ĐÃ apply + merge 12-25 (mục trên)

Mục đích: nhóm data-platform vận hành mọi thứ trong app FinGraph, không phải dùng CLI + MFA hay port forward SSM nữa: job, entry, streaming, Grafana, Redpanda Console, AWS Console.
Thiết kế và cách dùng: [../etl/WORKSPACE-APP.md](../etl/WORKSPACE-APP.md).

- Repo hạ tầng, nhánh `feat/platform-ops` (commit `c20bd60`):
  - Compose máy Kafka: Grafana chạy ở `/grafana/` với auth proxy (`PROXY_ALLOW_CIDR` = dải VPC) và mở cổng 3000 trên máy.
  - Security group: portal được đi ra 3000 và 8080 tới máy Kafka; máy Kafka chỉ nhận hai cổng đó từ portal.
  - `sts:SetSourceIdentity`: thêm vào trust của persona và vào quyền của role portal.
- Repo ETL, nhánh `feat/platform-ops`: code app, proxy, cột `paused` trong orchestrator.

**`user_data` máy Kafka đổi, nên apply sẽ dựng lại máy.** Ổ EBS dữ liệu giữ nguyên, máy mất khoảng 5 phút, mã máy đổi (runbook tìm máy theo tag). Nếu đang demo thì chưa apply.

Chạy lại, theo thứ tự (plan đầy đủ của dev còn thay đổi lệch như lần 12-20, nên apply có chọn lọc):

```powershell
cd terraform\envs\dev        # repo ha tang, sau khi merge feat/platform-ops (hoac checkout nhanh)
$env:AWS_PROFILE = "fingraph"  # TerraformAdmin, MFA
terraform plan -out ws.plan `
  -target="module.governance.aws_iam_role.persona" `
  -target="module.portal.aws_iam_role_policy.portal" `
  -target="module.portal.aws_security_group.portal" `
  -target="module.portal.aws_vpc_security_group_ingress_rule.kafka_from_portal" `
  -target="module.kafka.aws_instance.kafka[0]"
# Doc plan: may portal KHONG duoc replace (user_data portal khong doi); may Kafka replace; 2 rule SG moi
terraform apply ws.plan
```

Sau đó:
1. Merge PR ETL `feat/platform-ops`. CI deploy Lambda trigger / schedule-sync và image app.
2. Kiểm W1–W10 ở WORKSPACE-APP mục 5.
3. Từ đây Grafana qua SSM port forward ở `http://localhost:3000/grafana/` (không còn ở `/`).

Hoàn tác: `git revert` hai commit trên rồi apply lại đúng các `-target` trên. Lần này máy Kafka cũng bị dựng lại.

### Bật hệ thống cho demo, deploy AML (12-23, 04:40–05:20 giờ VN), ĐÃ chạy

Theo yêu cầu "xử lý MR conflict rồi bật mọi thứ lên để demo". Không đổi Terraform.

| Việc | Lệnh | Kết quả |
|---|---|---|
| Merge ETL #52 (phát hiện rửa tiền theo kiểu hình đồ thị, trang Cảnh báo / hồ sơ / Tổng quan tuân thủ) | `gh pr merge 52 --merge` | Main `12595e3`, CI + Deploy dev xanh; máy app tự kéo image `12595e3` (`/opt/portal/current`), healthz 200 |
| ETL #50 conflict | Merge main vào `feat/perf-compliance`, bỏ `apps/portal/app.py`, `compliance_page.py`, test Streamlit (trang Tuân thủ đã có bản React ở #52) | Chỉ còn `scripts/perf_bench.py`, chưa merge |
| Streaming thẻ | `streaming.sh start` qua SSM trên máy Kafka **mới** `i-0360865a1f204d29f` (spot bị thay sau 20-12) | `co: BAT` từ 21:44Z 12-22, producer + sink active, ingest MV 1, lag 1 |
| Neptune | `aws neptune start-db-cluster --db-cluster-identifier fingraph-dev-graph` | `available` sau khoảng 25 phút. **Tắt sau demo** |
| Bảng cảnh báo rửa tiền | `aws glue start-job-run --profile fg-de-mcp --job-name fingraph-dev-gold-spark --arguments '{"--TRANSFORM":"gold.aml_detect"}' --number-of-workers 4 --worker-type G.2X` | Lần chạy thật đầu tiên: SUCCEEDED, 383 giây; `aml_alert` khoảng 196 nghìn dòng; analyst đọc được. Số đo: `etl/AML-DETECT.md` mục 4 |
| Kiểm phân quyền | `..\portal-venv\Scripts\python.exe scripts\lf-check.py` | 17/17 |
| Lịch gợi ý tuần | không đụng | `DISABLED` |
| Tài khoản khách cho demo | `.\scripts\portal-user.ps1 add -Email <email người dùng chọn> -Group customer -ClientId 2` (bản script trên **main**; nhánh cũ chưa có nhóm `customer`) | Nhóm `customer`, `custom:client_id = 2`, `FORCE_CHANGE_PASSWORD`: lần đầu đăng nhập đổi mật khẩu và gắn MFA. Giờ đủ 3 tài khoản cho 3 chế độ |
| Máy Kafka bị thu hồi lúc **12:51 giờ VN** | CloudTrail `BidEvictedEvent`, không ai terminate | Spot `i-0360865a1f204d29f` mất, **chưa dựng lại**: streaming thẻ, Postgres core banking, ClickHouse, Grafana tạm không có. Ổ dữ liệu `vol-0614bbf05b095af9e` còn (`available`). Dựng lại: `terraform apply -target module.kafka.aws_instance.kafka -target module.kafka.aws_volume_attachment.data` (envs/dev, `fingraph-mcp`) như mục 12-20 |
| Kiểm demo hệ gợi ý (20:30 giờ VN) | Athena (analyst) `reco_topk`; Reco API ký SigV4 `/v1/recommendations/{14624,2}` | Champion `v2-20261205-1600`, tháng 2023-11: khách 14624 → `loan` 0,133; khách 2 → `card_gold` 0,039, khớp kịch bản. App healthz 200, Neptune `available` |
| Trang tạm **Gợi ý trên Santander** (ETL #60, merge 21:0x) | CI deploy `e5f0fd0`; ép máy app: SSM `systemctl start portal-deploy.service` trên `i-0c1d15ab78e4452ea` | `/santander` 200, `/api/santander` 401 khi chưa đăng nhập. Đọc báo cáo offline trong image + Athena `uc2_next_product_santander_stats`. **Gỡ sau demo:** revert PR #60 rồi deploy |

Khi gửi lệnh SSM có kết quả chứa ký tự Unicode (`→`) thì `aws.exe` báo `'charmap' codec can't encode`: đặt `$env:PYTHONUTF8='1'` trước.

**Chạy lại:** [RUNBOOK-KHOI-DONG.md](RUNBOOK-KHOI-DONG.md) mục 1–3 (đã cập nhật cho app 3 chế độ, docs PR #7). Tắt: mục 5.

### Đo độ trễ streaming bằng thời điểm Kafka (12-12), CHỜ apply sau demo

`event_ts` trong ClickHouse là đồng hồ simulator (có thể chạy nhanh hơn giờ thật), nên không đo được độ trễ. Thêm cột
`rt.card_events.kafka_ts` (`_timestamp_ms` của Kafka engine = CreateTime producer); `ALTER ... ADD COLUMN IF NOT EXISTS` cho
bảng đang có, dòng cũ NULL. Script `scripts/stream-latency.ps1` (SSM, chỉ đọc) ra p50/p95/p99 của Kafka → ClickHouse và
phát hiện đầu cuối theo từng rule.

| Bước | Trạng thái |
|---|---|
| SQL `10_tables.sql`, `90_ingest.sql` | nhánh `feat/stream-latency` |
| Terraform Apply dev (đẩy SQL lên S3) + `realtime-sync.sh sync` trên máy Kafka | chờ, **sau demo** |
| Bật streaming, chờ 30 phút, `.\scripts\stream-latency.ps1 -Minutes 30` | chờ |

### Phiên AWS 12 giờ thay vì 1 giờ (12-12), TerraformAdmin đã nâng; persona chờ apply lại trên `8157387`

Phiên hết hạn sau 1 giờ vì `TerraformAdmin` tạo với `--max-session-duration 3600` và `assume-all.ps1` không xin
`--duration-seconds` (persona nhận mặc định 1 giờ dù role cho 4 giờ). **Không bật IAM Identity Center (SSO):** phải biến
tài khoản thành tài khoản quản lý AWS Organizations, và từ phiên SSO assume persona là role chaining, AWS chặn cứng 1 giờ;
quyền Lake Formation lại gắn vào ARN các role persona.

| Thay đổi | Ở đâu | Trạng thái |
|---|---|---|
| `TerraformAdmin` MaxSessionDuration 3600 → 43200 | Lệnh IAM tay (role không do Terraform quản lý) | chờ chạy |
| Persona `max_session_hours` 4 → 12 | `modules/governance/variables.tf` | chờ merge + Terraform Apply dev |
| `assume-all.ps1` xin `-RoleHours 12` cho mọi role, role chưa nâng thì lùi về 1 giờ | `docs/iam/assume-all.ps1` | trên nhánh `chore/session-12h` |
| `duration_seconds = 43200` cho profile `fingraph`, `fg-de`, `fg-analyst` | `~/.aws/config` (máy) | chờ, làm sau hai dòng đầu |

Trust policy giữ nguyên `MultiFactorAuthAge < 3600`: vẫn phải chạy `assume-all.ps1` trong 1 giờ đầu sau khi nhập MFA,
nhưng credential nhận được sống 12 giờ. Đánh đổi: credential admin nằm trên máy 12 giờ thay vì 1 giờ.

```powershell
. .\scripts\iam\assume-all.ps1 -NewMfa                                    # nhập MFA, TerraformAdmin còn hạn 1 giờ
aws iam update-role --role-name TerraformAdmin --max-session-duration 43200
aws iam get-role --role-name TerraformAdmin --query Role.MaxSessionDuration   # -> 43200
# Merge PR, chạy workflow Terraform Apply (dev, APPLY), rồi:
. .\scripts\iam\assume-all.ps1 -NewMfa                                    # mọi profile hết hạn sau 12 giờ
# Quay lại 1 giờ: update-role --max-session-duration 3600, max_session_hours = 4, chạy assume-all với -RoleHours 1
```

**Sửa lần 2 (12-12, nhánh `fix/assume-direct-mfa`):** chạy `assume-all.ps1 -RoleHours 4` báo `exceeds the 1 hour session
limit for roles assumed by role chaining`. Credential từ `get-session-token` (profile `fingraph-mfa`) đem đi assume role bị
AWS tính là role chaining, nên dù role cho 12 giờ vẫn chỉ được 1 giờ. Script giờ assume **thẳng** từ `fingraph-base`
(khoá dài hạn) kèm `--serial-number/--token-code`; AWS không cho dùng lại một mã MFA nên **mỗi role cần một mã mới**
(4 mã, khoảng 2 phút, mỗi ngày một lần). `-Only fg-de-mcp,fingraph-mcp` để chỉ nạp vài profile. Profile `fingraph-mfa`
không còn dùng. Lần Terraform Apply `48935438403` chạy trên `d6bf4e9` (trước khi merge PR #45) nên persona vẫn 14400 giây.

```powershell
. .\scripts\iam\assume-all.ps1                          # hỏi 4 mã MFA, mỗi role 12 giờ
. .\scripts\iam\assume-all.ps1 -Only fg-de-mcp          # chỉ một profile
```

### Tắt lịch gợi ý hằng tuần tới sau demo; hoàn thiện app nhân viên (12-12), lịch ĐÃ tắt 12-13

| Việc | Trạng thái | Ghi chú |
|---|---|---|
| `recsys_weekly_enabled = false` (`envs/dev/terraform.tfvars`) | Chờ apply | Giữ số liệu và gợi ý đứng yên cho báo cáo / demo (khoảng 12-20) |
| Tắt lịch ngay, không apply: `scripts/mlops.ps1 schedule off` | **Đã chạy 12-13 khoảng 13:55**, State = `DISABLED` (TerraformAdmin) | Apply `dev` lúc này sẽ deploy luôn PR #43 và dựng lại máy portal, nên tắt lịch trực tiếp. Lần apply sau có `false` nên khớp |
| Thay đổi app (ETL `84d2302`..`2cb40b1`) | **Đã lên `main` do push nhầm** (xem nhật ký sự cố 12-12), CI đạt, release `2cb40b1` | Trang demo "Ưu đãi cho bạn", báo cáo đánh giá / độ lệch trong app web, trợ lý Streamlit ẩn khách đối chứng, `pip-audit` / `npm audit` trong CI. Không đổi hạ tầng, IAM hay biến môi trường bắt buộc; `FINGRAPH_DEMO_CLIENTS` tuỳ chọn |

| Tài khoản đăng nhập portal (12-13 21:07) | Xong | Pool `fingraph-dev-portal-staff` dựng lại 12-10 nên trống. Tạo 2 tài khoản bằng `scripts/portal-user.ps1 add`: 1 `staff`, 1 `data-platform` (email cá nhân, không ghi vào repo; xem bằng `portal-user.ps1 list`) |
| Deploy lại app trước demo (12-13 13:56) | Xong | Cùng release `2cb40b1`, link `web`. Container chỉ thay khi SHA / đăng nhập / giao diện đổi, nên ép thay bằng SSM Run Command: `rm -f /opt/portal/current; systemctl start portal-deploy.service`. Sau đó healthz 200 trên máy; từ ngoài `/`, `/uu-dai` trả 200, `/api/*` trả 401, có CSP / HSTS / `no-store` |

```powershell
. .\scripts\iam\assume-all.ps1
.\scripts\mlops.ps1 schedule off -Profile fingraph-mcp    # tắt; in ra State = DISABLED
.\scripts\mlops.ps1 schedule -Profile fingraph-mcp        # chỉ xem
# Bật lại sau demo: recsys_weekly_enabled = true + Terraform Apply dev (hoặc schedule on rồi sửa tfvars cho khớp)
```

### App nhân viên mới (React + FastAPI) cùng máy portal (12-11), ĐÃ apply 12-12, link ĐÃ chuyển sang `web`

**Kết quả 12-12:**
- Terraform Apply lúc 12:27 và 12:33 dựng lại máy portal, ID mới `i-0b9643d4fb6b0fcaf`.
- Con trỏ `/fingraph/dev/portal/ui` lúc tạo là `streamlit`. Đổi sang `web` lúc khoảng 13:20 (phiên bản 2 của tham số, persona DE).
- Container `2cb40b1` khởi động lại lúc 13:19 (giờ UTC 06:19): Uvicorn ở 8501 (link), Streamlit ở 8502 (nội bộ).
- Kiểm link từ ngoài:
  - `/` và `/uu-dai` trả 200 HTML;
  - `/healthz` trả 200;
  - `/api/me` và `/api/demo/clients` trả 401 khi chưa đăng nhập;
  - có CSP `frame-ancestors 'none'`, HSTS, `cache-control: no-store`.
- Còn lại: kiểm thủ công sau khi đăng nhập theo `docs/KIEM-THU-APP.md` (repo ETL).

> Mục này bị mất khi merge `main` vào nhánh `feat/portal-web` (`f7c766f`), khôi phục 12-12. Code (`modules/portal/web.tf`) không bị ảnh hưởng.

Repo ETL PR #46 (`apps/web`). Cùng image, cùng máy, cùng link, cùng đăng nhập Cognito. Link vẫn là Streamlit cho tới khi đổi con trỏ.

| Thành phần | Nội dung |
|---|---|
| Con trỏ giao diện | SSM `/fingraph/dev/portal/ui` = `streamlit` (mặc định) hoặc `web`. Máy đọc mỗi 2 phút, không cần apply; Terraform bỏ qua giá trị này |
| Cổng nội bộ | `127.0.0.1:8502` trên máy portal chạy giao diện không ở trên link, không đăng nhập, chỉ vào bằng SSM. Security group không mở cổng này |
| Role `fingraph-dev-portal-model-approver` | Chỉ role máy portal assume được. `states:StartExecution`, `ListExecutions` trên vòng `recsys-weekly`; đọc `_ops/recsys/runs`, `registry`. Không ghi S3 |
| Persona DE | Thêm đọc / ghi đúng một tham số SSM của con trỏ giao diện |

**Apply sẽ dựng lại máy portal** (đổi `user_data`; máy không giữ trạng thái) và tạo VPC origin mới. Link gián đoạn vài phút.

Thứ tự phát hành:

1. Merge PR ETL #46, chờ CI `main` đẩy image.
2. Merge PR hạ tầng, rồi Actions > Terraform Apply > `dev`, `APPLY`, ô `replace` để trống.
3. Thử app mới khi link còn là Streamlit: `.\scripts\portal.ps1 open` (không đăng nhập nên chỉ xem, không duyệt được mô hình).
4. Chuyển link, đăng nhập thật bằng Cognito, thử từng trang. Hỏng thì quay lại ngay bằng lệnh thứ hai.

```powershell
. .\scripts\iam\assume-all.ps1
.\scripts\portal.ps1 ui web          # chuyển link sang app mới (~2 phút)
.\scripts\portal.ps1 ui streamlit    # quay lại
.\scripts\portal.ps1 ui              # xem link đang phục vụ giao diện nào
.\scripts\portal.ps1 open            # sau khi chuyển: Streamlit nội bộ (SQL, danh mục dữ liệu, vận hành)
```

### Vòng gợi ý hằng tuần trên Fargate, `modules/recsys_train` (12-11), ĐÃ chạy

| Việc | Trạng thái | Kết quả |
|---|---|---|
| Mô hình Santander lên S3 | ✅ | `_ops/recsys/registry/santander/v2-20261210-2201`, sha256 khớp bản trên máy |
| Chạy thử trên máy: `pipeline check`, `pipeline train --no-glue` | ✅ | Run `dryrun-20261211`: dữ liệu đạt; ứng viên `v2-20261211-1257` không đạt cổng, giữ champion. 544 giây, trong đó 435 giây tải dữ liệu về máy |
| `terraform plan` dev | ✅ | Thêm mới toàn bộ là `recsys_train` |
| Quyền đẩy image `fingraph-dev-recsys` cho CI ETL (`bootstrap/etl_deployer.tf`) | ✅ | Apply bootstrap bằng TerraformAdmin: 0 thêm, 1 sửa, 0 xoá |
| Apply `envs/dev`, CI đẩy image | ✅ | Run `48731484348` tạo module, `48732621012` hoàn tất. CI mặc định repo `fingraph-dev-recsys`, không cần đặt VARIABLE |
| Chạy tay một vòng | ✅ | `weekly-20261211-143503`, 16,5 phút: tháng 2023-11, 3.572 khách có gợi ý; ứng viên `v2-20261211-0750` không đạt cổng, giữ `v2-20261205-1600`; email tới |
| Thêm `torch` vào image (ETL PR #45), chấm lại | ✅ | `rollback-20261211-191116`: dự phòng `kg` 1.834, `popularity` 169. Reco API trả đúng tháng và phiên bản |
| Bật lịch Chủ nhật 22:00 (`recsys_weekly_enabled = true`) | ✅ | Có hiệu lực sau lần apply `dev` của PR này |

Thứ tự phát hành:

1. Apply `terraform/bootstrap`, rồi `envs/dev` (workflow Terraform Apply).
2. Merge `main` repo ETL để CI đẩy image.
3. `.\scripts\mlops.ps1 run`, theo dõi bằng `.\scripts\mlops.ps1 status`.
4. Đạt thì đặt `recsys_weekly_enabled = true` trong `envs/dev/terraform.tfvars` và apply.

- **Tắt lịch:** đặt `recsys_weekly_enabled = false` rồi chạy Terraform Apply `dev`.
- **Chấm và publish lại mà không tua simulator:** `.\scripts\mlops.ps1 rollback <champion hiện tại>`.
- **Giới hạn:** vòng tuần không dựng lại đồ thị `onto`. Khách mới từ lần dựng trước chưa có trong đồ thị nên nhận gợi ý dự phòng theo độ phổ biến (12-11: 169 khách, id từ 15361).
- **Quota:** train SageMaker `ml.m5.*` của tài khoản bằng 0; Fargate 30 vCPU. Vì vậy chọn Fargate.
- **Mỗi vòng tua simulator một tháng nghiệp vụ và publish lại gợi ý.** Không chạy khi đang cần số liệu đứng yên (demo).
- **Sự cố đã chặn:** plan lúc máy portal tắt đòi dựng lại máy (`associate_public_ip_address = false -> true`). Đã thêm vào `ignore_changes`.
- **Plan trên Windows:** checkout CRLF làm plan báo sửa các file của máy Kafka. Plan bằng CI, hoặc checkout với `core.eol=lf`.

### Link portal hỏng sau apply 12-11 (run `48726228734`), ĐÃ khắc phục (run `48732621012`)

- **Diễn biến:** apply từ `main` lúc máy portal đang tắt nên Terraform xoá `i-0f4c8274493eb7656` và dựng `i-0e5e2742b9a21c3a3`. Sau đó
  apply dừng ở lỗi 409 `CannotUpdateEntityWhileInUse`: CloudFront không cho sửa VPC origin đang được dùng. Link vẫn trỏ vào máy đã xoá.
- **Sửa mã:** máy tắt không còn bị dựng lại (`ignore_changes`); khi máy đổi thì tạo origin mới trước, xoá origin cũ sau (`public.tf`).
- **Khắc phục một lần:** Actions > Terraform Apply > `dev`, `APPLY`, ô `replace` = `module.portal.aws_cloudfront_vpc_origin.portal[0]`.
  Máy portal phải đang chạy. Bỏ trống ô này thì mọi lần apply dev đều lỗi 409. Không cần `terraform taint` (nếu đã taint thì để trống ô `replace`).
- **Kết quả:** run `48731484348` lỗi 409 lần nữa vì để trống ô `replace` (module `recsys_train` vẫn tạo đủ). Run `48732621012` có điền ô này thì
  thành công: 1 thêm, 1 sửa, 1 xoá; link trả 200. Từ nay apply bình thường, không cần điền `replace`.

### Tắt tạm Neptune và máy portal (12-11), KHÔNG đổi Terraform

| Tài nguyên | Trạng thái | Ghi chú |
|---|---|---|
| Neptune `fingraph-dev-graph` | Đã gọi `stop` 13:0x | Cụm tự chạy lại từ 12-10 06:56 (không có lệnh `StartDBCluster` nào của người dùng sau 11-22), nhiều khả năng do AWS bật lại sau 7 ngày. **Chạy lại `stop` trước 12-18** |
| Máy portal `i-0e5e2742b9a21c3a3` | `stopped` (tắt lại sau khi apply xong, 14:1x) | Link CloudFront chỉ sống khi máy bật |
| Máy Kafka `i-02b000b3ba4fd8013` | **Để chạy** | Spot one-time không `stop` được, chỉ tắt bằng `kafka_enabled = false` + apply (xoá máy, giữ ổ dữ liệu). Simulator corebank và `recsys.v2.pipeline --advance` cần máy này |

```powershell
.\scripts\neptune-session.ps1 stop -Profile fingraph-mcp     # start để bật lại
.\scripts\portal.ps1 stop                                    # start để bật lại
```

### Santander lên lake: raw, silver, pre-train (12-10), ĐÃ apply dev

| Bước | Trạng thái | Kết quả |
|---|---|---|
| CSV Kaggle vào `landing/_inbox/santander/train/` | ✅ | 2.292.759.599 byte |
| `src.santander_train` (`src-spark`) | ✅ | run `8583a869b8b24d0b`, 155 giây |
| `slv.santander_customer_month` (5 × G.1X) | ✅ | run `ce3a5532a3814b47`, 401 giây, 13.647.309 dòng, 0 trùng khoá, 0 lỗi ép kiểu |
| `pipeline_databases` += `silver_santander` (`envs/dev/terraform.tfvars`) | ✅ | Apply qua GitHub Actions (run `48581800827`): 8 thêm, 1 sửa, 0 xoá. Trước đó Athena báo `Required Describe on silver_santander` |
| Pre-train `pretrain.uc2_next_product_santander` (2 × G.1X) | ✅ | `jr_60ad93f0…`, 271 giây. Số dòng và tổng nhãn / lịch sử / khoá lấy mẫu theo từng tập **khớp tuyệt đối** bản chạy trên máy |

Chạy lại (role data engineer):

```powershell
aws lambda invoke --function-name fingraph-dev-trigger --cli-binary-format raw-in-base64-out `
  --payload '{\"job_id\":\"src.santander_train\",\"chain\":true}' out.json          # silver chạy nối tiếp
aws glue start-job-run --job-name fingraph-dev-pretrain-spark `
  --arguments '{\"--TRANSFORM\":\"pretrain.uc2_next_product_santander\"}'            # sau khi apply
```

### Portal nhân viên bản `8ae7f37` (12-10), ĐÃ deploy

PR ETL #38. Không đổi hạ tầng, IAM hay biến môi trường: merge vào `main` → CI build image → máy portal tự kéo.

| Kiểm tra | Kết quả |
|---|---|
| CI `main` (pytest 3.9 + 3.12, deploy, image) | Đạt. 3.12 nay cài `apps/portal/requirements.txt` nên chạy cả `AppTest` |
| Con trỏ `/fingraph/dev/etl/release`, image ECR | Đều là `8ae7f37b…` |
| Mở 10 trang trên EC2 qua SSM | Không lỗi; trang lâu nhất 5,7 s, trợ lý AI 17 s |
| Khách đối chứng (39) | Không hiện lời chào. Trước đó portal hiện lời chào cho 398 / 3.571 khách thuộc nhóm này |
| Ghi sự kiện từ máy chủ | 2 sự kiện `impression` của khách 2 (phép thử) đã ở `landing/_inbox/reco/events/dt=2026-12-10/` |

- **Lùi lại:** đặt `/fingraph/dev/etl/release` về `78d9b0d68a904cdf45ed0723277ca776ed0067cc`; máy đổi image trong khoảng 2 phút.
- **`portal.ps1 open`** nay tự đổi cổng khi 8501 đang bận (xem nhật ký sự cố 12-10).

### Portal chạy như production trên EC2 riêng (12-07), ĐÃ apply

**Quyết định (người dùng):** máy on-demand bật theo phiên; deploy bằng Docker + ECR qua CI. Lý do tách khỏi máy Kafka:
review 12-06 E2. Máy Kafka phải giữ credential mọi persona, và ai mở được SSM là chọn được persona bất kỳ.

| Thành phần | Cách làm |
|---|---|
| Image | `apps/portal/docker/Dockerfile` (repo ETL): Python 3.11 slim, arm64, user không root, healthcheck `/_stcore/health`; tag = git SHA |
| Build | Job CI `portal-image` (repo ETL): buildx arm64, kiểm import trong image, push ECR `fingraph-dev-portal` (lifecycle giữ 10, scan on push) |
| Máy | `modules/portal`: t4g.small on-demand AL2023 arm64, IMDSv2 hop 2, EBS mã hoá; SG **không có ingress**, egress 443 |
| Deploy | systemd timer 2 phút: đọc con trỏ `/fingraph/dev/etl/release`; SHA đổi thì kéo image và thay container; chưa có image thì giữ bản cũ. Rollback = đặt con trỏ về SHA cũ |
| Danh tính | Role máy chỉ assume được `fingraph-dev-analyst`. Trust của analyst thêm statement `PortalEc2` cho **đúng** role máy, không MFA; người dùng vẫn bắt buộc MFA. Container `FINGRAPH_PERSONAS=analyst`; Bedrock bằng role máy |
| Truy cập | Container nghe `127.0.0.1:8501`; analyst / DE chỉ được `AWS-StartPortForwardingSession` trên đúng máy (không mở shell), đọc log portal; DE bật / tắt máy |
| Vận hành | Log container → CloudWatch `/fingraph/dev/portal`; báo động `StatusCheckFailed` → SNS; `scripts/portal.ps1 start / open / stop / status / logs` |

**Đã chạy:**
- **Apply dev:** lần của người dùng chỉ vào một phần (ECR, role). Trợ lý apply nốt
  `-target=module.portal -target=module.governance` từ worktree LF: **6 thêm, 2 sửa** (trust analyst; Lambda Reco API chỉ đổi
  `source_code_hash` vì lần apply trước chạy từ bản checkout CRLF).
- **Máy `i-068d99a65a81a4538`:** cloud-init done, SSM Online, Docker và timer `active`; chờ image đầu tiên.
- **Bootstrap:** etl-deployer thêm `EcrDangNhap` / `EcrDayImagePortal` (1 sửa).

**Sự cố: mất `terraform/bootstrap/terraform.tfstate` (12-07, đã khôi phục).**
- **Nguyên nhân:**
  - Bước C2 gỡ file khỏi git bằng `git rm --cached`, bản trên máy vẫn còn lúc đó.
  - Khi commit gỡ file vào `main`, `git pull` **xoá file khỏi thư mục làm việc**. Đây là hành vi chuẩn của git với file bị xoá khỏi index.
- **Khôi phục:** `git show 8926c7a^:terraform/bootstrap/terraform.tfstate > terraform.tfstate`.
  - Bản này có serial 40, mới hơn `terraform.tfstate.backup` (38), cùng lineage, 25 tài nguyên.
  - `plan` chỉ báo đúng thay đổi đang chờ (quyền ECR). Bản sao: `terraform.tfstate.restored-1207`.
- **Việc cần làm:** đưa state bootstrap lên S3 backend (bucket state đã có), để không còn phụ thuộc file trên máy.

**Chạy lại:**

```powershell
.\scripts\portal.ps1 start          # persona DE (fg-de-mcp)
.\scripts\portal.ps1 open           # http://localhost:8501 ; Ctrl+C de dong
.\scripts\portal.ps1 logs | status
.\scripts\portal.ps1 stop           # het phien: chi con EBS ~1,6 USD/thang
```

### Đợt review 2 và 3 (12-07 chiều): Reco API dot 2, bảo trì Iceberg có kiểm số dòng

Sau PR ETL #33, #34 và PR hạ tầng #31.

| Bước | Ai / lệnh | Kết quả |
|---|---|---|
| `apply -target=module.recsys_api` | người dùng | Lambda 09:02 UTC: `rec_uid` / `fallback_uid` phải thuộc đúng khách (đọc DynamoDB 1 lần / khách / lô), `event_id = sha256(role:client_id:key)`, ẩn `holdout` với role khách |
| Kiểm trạng thái | TerraformAdmin | 4 trigger `*-iceberg-maintenance` **ACTIVATED** (CN 19:00 UTC); LF filter `cust_client_2_reco_fallback` có |
| Smoke test 5 endpoint (`api_client`) | analyst + khách 2 | **12/12 đạt**: health, catalog, recommendations (RM có holdout, khách không), fallback nguồn `kg`, why-not RM có ngưỡng; khách xem khách khác 403; `rec_uid` của khách khác 400; `fallback_uid` hợp lệ 202 |
| `scripts/iceberg_maintenance.py` (lần 2, sau CI #34) | fg-de-mcp | 4 tầng SUCCEEDED, 65 bảng, **số dòng khớp tuyệt đối** (silver 84.177.483, onto 11.867.842…), 0 bước lỗi; Athena trước / sau không đổi (đã gom ở lần 1) |

### App: lưu trạng thái người dùng cho production (12-21), ĐÃ apply hạ tầng 12-22

Hai PR: ETL #56 `chore/prod-hardening` và hạ tầng #53 `chore/portal-app-state`.

Trước đây trạng thái người dùng của app nằm ở đây:

| Thông tin | Lưu ở đâu | Vấn đề |
|---|---|---|
| Danh tính, mật khẩu, MFA, nhóm, `custom:client_id` | Cognito user pool `fingraph-dev-portal-staff` | Ổn |
| Phiên đăng nhập | Cookie ký `__Host-fingraph` (claims trong cookie, 12 giờ) | Khoá tài khoản hay đổi nhóm phải chờ hết phiên |
| Bí mật OIDC, khoá cookie | SSM SecureString `/fingraph/dev/portal/auth`, gắn vào `/app/.streamlit/secrets.toml` | Ổn. Tên đường dẫn còn mang chữ streamlit, chỉ là tên |
| Hạn mức trợ lý AI | Bộ nhớ container | Deploy lại hay thay máy thì đếm lại từ 0 |
| Phản hồi gợi ý chưa gửi được | `localStorage` trình duyệt `fingraph-pending:<user>` | Ổn (gửi lại khi có mạng) |
| Sự kiện phản hồi | Reco API → S3 `recsys/v2/events` | Ổn |
| Nhật ký `[audit]` | stdout → CloudWatch `/fingraph/dev/portal`, giữ 90 ngày | Ổn |

Thay đổi:
- Bảng `fingraph-dev-portal-app-state` (on-demand, TTL `expires_at`). Hạn mức AI được đếm nguyên tử bằng `UpdateItem` có điều kiện, mỗi người mỗi ngày một dòng, tự xoá sau 3 ngày.
- Mỗi 5 phút app hỏi lại Cognito (`AdminGetUser`, `AdminListGroupsForUser`). Tài khoản bị khoá ra 401 ngay, đổi nhóm có hiệu lực ngay.
- Thêm header `nosniff`, `Referrer-Policy`, `Permissions-Policy`, HSTS.
- Bỏ tham số Streamlit còn sót trong `portal-deploy.sh`: cổng 8502, `FINGRAPH_UI`, `FINGRAPH_INTERNAL_PORT`, `FINGRAPH_PERSONAS`, `STREAMLIT_BROWSER_SERVER_ADDRESS`.

Chạy lại:
1. Khôi phục state (mục 6, dòng 12-21).
2. Merge #53. CI apply sẽ tạo bảng, sửa quyền, thay máy portal vì user_data đổi.
3. Merge #56. CI build image, đổi con trỏ release.
4. Kiểm: `aws dynamodb scan --table-name fingraph-dev-portal-app-state --profile fingraph-mcp` có dòng `quota#...` sau khi hỏi trợ lý. Khoá thử một tài khoản bằng `aws cognito-idp admin-disable-user`: sau tối đa 5 phút, trang ra "Tài khoản đã bị khoá".

Mục còn lại (chưa làm):
- Role đọc riêng `platform_reader` thay cho việc assume DE kèm session policy.
- `SourceIdentity` = email khi assume, để CloudTrail ghi đúng người.
- Lake Formation F2 (KE-HOACH-SAU-REVIEW).
- WAF trên CloudFront.
- Cognito advanced security.

### Reco API hardening, gợi ý dự phòng, bảo trì Iceberg (12-07)

Sau PR ETL #30, #31 và PR hạ tầng #29.

| Bước | Ai / lệnh | Kết quả |
|---|---|---|
| `apply -target=module.recsys_api -target=module.transforms -target=module.silver` | người dùng (lệnh apply của trợ lý bị chặn) | Lambda cập nhật (idempotency, lý do khái quát cho khách, khởi tạo ở pha INIT, trường `fallback`); 4 Glue trigger `*-iceberg-maintenance` ở trạng thái `CREATED` (tắt) |
| `refresh --source --gold` | fg-de-mcp | Tháng 2023-10: `reco_fallback` 1.844 khách (nguồn KG); DynamoDB 5.862 khách |
| Kiểm API | analyst / khách 2 | Khách không có lời chào nhận `fallback`; khách thấy "Bạn đáp ứng điều kiện…" thay vì ngưỡng; accept thiếu `rec_uid` → 400 |
| `scripts/iceberg_maintenance.py --dry-run` rồi chạy thật | fg-de-mcp | Bảng dưới; 0 bước lỗi; Athena đọc bình thường sau bảo trì |
| `apply -target` LF khách `reco_fallback` (data cells filter + quyền) | người dùng | Plan: 2 thêm, 0 sửa, 0 xoá |
| `onto.build_graph` + `onto.derive` (4 × G.2X) | fg-de-mcp | `jr_5b792d99…` 644 s, `jr_769569d3…` 80 s; `rec_uid` gold = KG 6.597/6.597, `reason_uid` 14.979/14.979; nghiệm thu 11/11 (3.399.192 node, 8.457.721 cạnh) |
| Bật lịch: `iceberg_maintenance_enabled = true` | người dùng apply (`-target=module.transforms -target=module.silver`) | 4 trigger `ACTIVATED`, chạy CN 19:00 UTC |

**Bảo trì Iceberg chạy thật** (`docs/iceberg-maintenance.md` repo ETL):

| Tầng | File dữ liệu | Delete file | Snapshot | Thời gian |
|---|---|---|---|---|
| silver (34 bảng) | 882 → 671 | 44 → 0 | 205 → 163 | 407 s |
| gold (15) | 59 → 28 | 31 → 0 | 111 → 110 | 180 s |
| onto (10) | 474 → 469 | 0 → 0 | 55 → 27 | 176 s |
| pretrain (6) | job SUCCEEDED (log tổng kết bị cắt) | | | 126 s |

`silver_cards.card_authorization` chỉ giảm 461 → 322 file. Bảng chia partition theo ngày và mỗi ngày rất ít dữ liệu, nên
compaction không gộp qua ranh giới partition. Giới hạn nằm ở độ hạt partition, không ở job.

**Repo:** `terraform/bootstrap/terraform.tfstate` đã gỡ khỏi git (`git rm --cached`), bản trên máy vẫn giữ, `.gitignore`
chặn. File vẫn nằm trong lịch sử git (chỉ chứa IAM, không có secret); xoá khỏi lịch sử cần viết lại lịch sử và force
push, chưa làm.

**Chạy lại:**

```powershell
cd ..anking_lakehouse_etl
.\.venv\Scripts\python.exe scripts\iceberg_maintenance.py --dry-run      # chi do
.\.venv\Scripts\python.exe scripts\iceberg_maintenance.py                # chay that + bao cao
.\.venv\Scripts\python.exe scripts\iceberg_maintenance.py --collect silver=jr_...,gold=jr_...   # doc lai log
```

### Reco API + sự kiện lên lake + vòng hằng tháng (12-06), ĐÃ apply

Sau PR ETL #28 và PR hạ tầng #26 (module `recsys_api`, quyền SSM cho DE).

| Bước | Ai / lệnh | Kết quả |
|---|---|---|
| Pha 1 `apply -target=module.recsys_api -target=module.governance.aws_iam_role_policy.persona` | người dùng | DynamoDB `fingraph-dev-reco-serving`, Lambda `fingraph-dev-reco-api` + Function URL `AWS_IAM`, quyền gọi cho 3 persona; DE được `ssm:SendCommand` (`AWS-RunShellScript`) trên máy nguồn + `ec2:DescribeInstances` |
| `refresh --serving-only` | fg-de-mcp | 4.898 khách vào DynamoDB |
| Kiểm API (`recsys/v2/api_client.py`) | 3 persona | Phía server 7–15 ms khi đã chạy sẵn, khởi động lạnh 3,2 s; client từ máy cá nhân 200–660 ms. Role khách 2: xem khách 3 / ghi sự kiện cho khách 3 bị 403 |
| `POST /v1/events` (6 sự kiện thử) → sourcing `reco_events` → silver | fg-analyst-mcp / fg-de-mcp | `silver_corebank.reco_event` có 6 dòng, đủ `rec_uid` |
| Pha 2 `apply -target='module.governance.aws_lakeformation_permissions.analyst_read_pii["silver_corebank.reco_event"]'` | trợ lý, worktree `wt-infra-offers` checkout LF (`core.autocrlf=false`) | 1 add, 0 change, 0 destroy; analyst đọc được bảng |
| `recsys.v2.cycle` (7 lần chào 2023-02 → 2023-09) | fg-de-mcp | simulator tới 2023-10-01; 3.178 lượt mua trong cửa sổ |
| `recsys.v2.retrain` (pretrain `COREBANK_OUT_TABLE=uc2_next_product_corebank_live`, 174 s) | fg-de-mcp | challenger không thắng có ý nghĩa → giữ champion |
| `onto.build_graph` + `onto.derive` (4 × G.2X, release main) | fg-de-mcp | `jr_a4f0dd3b…` 664 s, `jr_83f4064b…` 101 s; `rec_uid` gold = KG 6.359/6.359, `reason_uid` 14.574/14.574; nghiệm thu 11/11 (3.398.549 node, 8.455.583 cạnh) |

**Lưu ý vận hành:**
- **Worktree đang để `core.autocrlf=true` thì checkout lại dạng LF trước khi plan.**
  Lệnh: `git -c core.autocrlf=false rm -rq --cached . && git -c core.autocrlf=false reset -q --hard`.
  File CRLF làm `user_data` máy Kafka đổi, mà máy đặt `replace_on_change`.
- **Credential persona sống 1 giờ.** Vòng dài thì chạy lại `assume-all.ps1` (không cần `-NewMfa`) giữa các vòng; mỗi lệnh
  AWS tạo session mới nên tiến trình đang chạy tự dùng credential mới.
- **Mỗi bảng silver có 2 lần chạy** (chain + sự kiện S3 của manifest). Lần sau bị `JobLocked`, đúng thiết kế, không phải lỗi.

**Chạy lại:**

```powershell
. .\docs\iamssume-all.ps1
cd ..anking_lakehouse_etl
$env:FINGRAPH_RECO_API_URL = (terraform -chdir=..\Hai_nam_graduation_project	erraform\envs\dev output -json reco_api | ConvertFrom-Json).url
.\.venv\Scripts\python.exe -m recsys.v2.api_client recommend 874
.\.venv\Scripts\python.exe -m recsys.v2.cycle --cycles 3          # moi vong: cham + chao + simulator toi ngay 1 thang sau
.\.venv\Scripts\python.exe -m recsys.v2.retrain                  # them --promote-if-better de cho thang hang
.\.venv\Scripts\python.exe -m recsys.v2.online_loop --all --first-only --window 1
```

### Vòng phản hồi gợi ý + dựng lại đồ thị (12-05 / 12-06)

Sau PR ETL #25 (thesis P0/P1) và PR hạ tầng #24 (`RecoOffersRead`).

| Bước | Lệnh / run | Kết quả |
|---|---|---|
| `terraform apply -target` (người dùng chạy) | module kafka | role `fingraph-dev-kafka-ec2`, policy `lakehouse-access` có `RecoOffersRead` (GetObject `track-a/gold/_exports/reco_offers/*`) |
| CI deploy | release `b9f0aec` | con trỏ `/fingraph/dev/etl/release` đổi do CI, không sửa tay |
| `refresh --source --gold` | 7 job sourcing + `gold.corebank_uc2` (152 s) | chấm tháng 2023-02: 4.501 gợi ý, 25.361 dòng lý do; 4.056 lời chào + 445 holdout lên S3 |
| Timer simulator 17:00 UTC | máy `i-0dd1e088df3490520` | chạy code mới, 2023-02-10, nhưng `purchase: khong doc duoc danh sach chao ('S3_BUCKET')` |
| Tua 50 ngày (SSM, chạy tay) | xem dưới | tới 2023-04-01, 10–20 lượt mua/ngày |
| `refresh --source --gold --no-publish` | `gold.corebank_uc2` 120 s | lượt mua lên gold; không ghi đè lời chào |
| `onto.build_graph` + `onto.derive` (4 × G.2X, ghim `b9f0aec`) | `jr_d1932fbd…` 590 s, `jr_5888a60f…` 100 s | `rec_uid` gold = KG 4.501/4.501, `reason_uid` 11.118/11.118; nghiệm thu 11/11 đạt |
| Đánh giá agent (Bedrock Opus 4.6, tuần tự) | 2 × 3 lượt × 6 câu | ontology 18/18, đối chứng 6/18; khoảng 3–4 USD gồm các lượt hỏng |
| Registry lên S3 | `push_registry()` | 4 file -> `s3://fingraph-lakehouse-dev-439024108643/_ops/recsys/registry/corebank/` |

**Lỗi `S3_BUCKET`.** `corebank-sim.sh` chỉ `source /opt/fingraph/.env`, không export biến, nên tiến trình Python không
thấy `S3_BUCKET`. **Không sửa script trong Terraform:** `aws_instance` của máy Kafka đặt
`user_data_replace_on_change = true`, nên sửa `user_data` là dựng lại máy và mất DB corebank trên đó. PR ETL #26 sửa
`purchase.py` để tự đọc `/opt/fingraph/.env`. Trước khi merge, tua tay bằng `set -a`:

```bash
aws ssm send-command --instance-ids i-0dd1e088df3490520 --document-name AWS-RunShellScript --timeout-seconds 3600   --parameters '{"commands":["set -a; source /opt/fingraph/.env; set +a; SIM_DAYS=50 /opt/fingraph/bin/corebank-sim.sh"],"executionTimeout":["3600"]}'
```

Script không có khoá: không tua trùng giờ timer 17:00 UTC.

**Bedrock:** `AnthropicBedrock` lấy credential theo chuỗi mặc định. Thiếu `AWS_PROFILE=fingraph-mcp` thì mọi câu lỗi
`Could not resolve AWS credentials` (không tốn tiền). Chạy lại: `docs/RECSYS-V2.md` mục 13.5 ở repo ETL.

**Trạng thái sau phiên:** máy Kafka vẫn chạy (streaming tắt), Neptune `stopped`, chưa nạp lại đồ thị 12-06.

### Dựng lại đồ thị có gợi ý + lý do corebank (12-05), KHÔNG đổi Terraform

Sau PR ETL #23 (next-best-offer có giải thích). Mapping `corebank.yml` đọc `track_a_gold.reco_topk` / `reco_reason`.
Uid của node trên đồ thị trùng `rec_uid` / `reason_uid` mà hệ gợi ý ghi ở gold.

| Bước | Run | Kết quả |
|---|---|---|
| `onto.build_graph` (4 × G.2X, ghim release `ecc304d`) | `jr_03b3893d…` | SUCCEEDED, 581 s. Credential hết hạn giữa chừng; job vẫn chạy, kiểm lại sau MFA |
| `onto.derive` (4 × G.2X, release `main`) | `jr_03eec9a7…` | SUCCEEDED, 115 s |
| Đối chiếu gold ↔ KG (Athena) | | `rec_uid` 4.168/4.168, `reason_uid` 14.186/14.186; `hasReason` 14.186, `supportedBy` 2.847 |
| `scripts/onto_acceptance.py` (repo ETL) | persona DE | Mọi mục ĐẠT: 3.240.075 node, 8.072.474 cạnh, 7.352 `fin:Recommendation` (Berka 3.184 + corebank 4.168) |

**Neptune chưa nạp lại** (cụm đang `stopped`). Bản chiếu trên Neptune vẫn là đồ thị 11-22. Khi cần demo câu nhiều bước,
chạy `neptune-session.ps1 start` rồi `load -Profile fingraph-mcp`.

**Chạy lại:**

```powershell
. .\docs\iamssume-all.ps1 -NewMfa
'{"--TRANSFORM":"onto.build_graph"}' | Set-Content $env:TEMP\onto-args.json -Encoding ascii
aws glue start-job-run --profile fingraph-mcp --job-name fingraph-dev-onto-spark --worker-type G.2X --number-of-workers 4 `
  --timeout 90 --arguments file://$env:TEMP/onto-args.json
# rồi onto.derive như trên, và: cd ..anking_lakehouse_etl; .\.venv\Scripts\python.exe scripts\onto_acceptance.py --profile fg-de-mcp
```

### Gợi ý corebank có lý do: LF lọc dòng `reco_topk`, `reco_reason` cho khách (12-05), ĐÃ apply

**Để làm gì.** Hệ gợi ý chấm khách corebank ở tháng live. Repo ETL nhánh `feat/nbo-explain`, docs/ARCHITECTURE-ROLES.md.
Kết quả ghi vào hai bảng Iceberg mới, persona analyst publish:
- `track_a_gold.reco_topk`: gợi ý, có cột `domain`;
- `track_a_gold.reco_reason`: lý do có cấu trúc + "vì sao không".

Khách phải đọc được dòng của chính mình ở cả hai bảng. `reco_score` (điểm mọi khách, dùng cho trang chiến dịch) KHÔNG
cấp cho khách.

**Thay đổi:** `terraform.tfvars`: `customer_gold_tables = ["reco_topk_berka", "reco_topk", "reco_reason"]`.

**Plan / apply** (worktree checkout với `core.autocrlf=false`, để không đẩy file realtime bản CRLF lên S3):

```powershell
git -c core.autocrlf=false worktree add ../wt-infra-lf origin/main
terraform -chdir=terraform/envs/dev apply `
  -target='module.governance.aws_lakeformation_data_cells_filter.customer_gold' `
  -target='module.governance.aws_lakeformation_permissions.customer_gold_db' `
  -target='module.governance.aws_lakeformation_permissions.customer_gold_rows'
# Plan: 4 to add, 0 to change, 0 to destroy
```

**Kết quả:** filter `cust_client_2_reco_topk` và `cust_client_2_reco_reason` được tạo. `scripts/lf-check.py` (thêm 3 kiểm)
**17/17 ĐẠT**:
- khách 2 đọc `reco_topk`: 1 khách, 1 dòng;
- khách 2 đọc `reco_reason`: 1 khách, 4 dòng (1 lý do hiện, 3 "vì sao không");
- khách 2 đọc `reco_score`: "Table does not exist".

**Chạy Glue cùng phiên (không đổi con trỏ release dùng chung).** Release nhánh `4c249f6` được upload lên
`_ops/etl/releases/<sha>/` và ghim cho từng lần chạy bằng `--ETL_RELEASE`:

| Job | Kết quả |
|---|---|
| `gold.corebank_uc2` | 118 s; 190.149 dòng khách × tháng, 5.390 sự kiện mua |
| `pretrain.uc2_next_product_corebank` | 84 s; 797.737 dòng, nhãn cắt ở 2022-12 |

### Mở lại streaming cho demo (12-03): máy Kafka spot đã bị thu hồi, dựng lại bằng `apply -target`

**Hiện trạng lúc kiểm (12-03):**
- **Không còn instance Kafka nào**: spot bị thu hồi. Chỉ còn EBS `vol-0614bbf05b095af9e` (`fingraph-dev-kafka-data`, 50 GB) ở trạng thái `available`.
- **Neptune `available`**: dừng quá 7 ngày nên AWS tự bật lại (dừng 11-22, tự bật khoảng 11-29), tính tiền khoảng 4 ngày.
  **Đã `stop-db-cluster` lại.**

**Dựng lại máy** (code Terraform trùng `main`; plan `-target=module.kafka`: 2 tạo, 8 đổi, 0 xoá):

```powershell
$env:AWS_PROFILE = "fingraph-mcp"
terraform -chdir=terraform/envs/dev apply -target='module.kafka.aws_instance.kafka[0]' -target='module.kafka.aws_volume_attachment.data[0]'
```

| Kết quả | |
|---|---|
| Instance mới | `i-0b2d097050060b922` (t3.medium spot), gắn lại EBS dữ liệu cũ: Redpanda, ClickHouse (5.311 sự kiện, 240 cảnh báo còn trong TTL 14 ngày), Grafana giữ nguyên |
| **Lưu ý: 8 file `aws_s3_object.realtime` vẫn bị cập nhật** | `-target` lên instance kéo theo các phụ thuộc. Máy Windows checkout với CRLF (`core.autocrlf=true`), nên S3 giờ giữ bản CRLF của 8 file SQL/XML/JSON (nội dung y hệt). `fingraph-realtime-sync` không chạy ở lần boot này, nên ClickHouse không nạp lại schema. Lần deploy CI kế tiếp từ `main` sẽ đưa về bản LF. Tránh lặp lại: chạy Terraform từ worktree có `core.autocrlf=false`, hoặc từ CI |
| Streaming | `streaming.sh start` 06:4xZ: khoảng 17 sự kiện/phút, độ trễ 1 giây, 0 lỗi Kafka |
| kafka-sink lần đầu | Offset đã lưu (261875 / 267913 / 249505) **không còn trong topic** (quá retention 7 ngày): `offset reset … to BEGINNING`, `NO_DATA`. Mất khoảng 5 phút tin thẻ giả lập chưa vào lake trước lúc tắt 11-22 |

**Tắt lại sau buổi chuẩn bị demo (12-03 08:2x):** `streaming.sh stop` (lô cuối SUCCESS 183 bản ghi, offset giữ);
Neptune vẫn `stopped`. Máy Kafka **vẫn chạy** (khoảng 22 USD/tháng). Muốn tắt hẳn thì `kafka_enabled = false` (chỉ giữ
EBS, khoảng 5 USD/tháng; bật lại bằng apply). Neptune sẽ tự bật lại sau 7 ngày (khoảng 12-10): chạy `stop` trước ngày đó.

**Bài học:** tắt streaming quá 7 ngày thì mất phần tin chưa vào lake, và Neptune tự bật lại sau 7 ngày. Nếu tắt dài
ngày: `kafka_enabled = false` (chỉ giữ EBS), và đặt lịch nhắc `neptune-session.ps1 stop` mỗi 6 ngày (hoặc xoá cụm,
giữ snapshot).

### Dựng lại đồ thị có gợi ý (`fin:Recommendation`) + bật toàn bộ cho demo (11-22), KHÔNG đổi Terraform

**Để làm gì.** PR ETL #19 thêm node `fin:Recommendation` (từ `track_a_gold.reco_topk_berka`) vào `berka.yml`. Muốn
đồ thị có node này phải dựng lại `track_a_onto`, rồi nạp lại Neptune. Cùng phiên, bật streaming và Neptune và chạy
kiểm phân quyền cho kịch bản demo (repo ETL `docs/KICH-BAN-DEMO.md`).

**Kết quả:**

| Bước | Run / lệnh | Kết quả |
|---|---|---|
| Deploy dev (CI, merge #19) | SSM `/fingraph/dev/etl/release` | `069586616691…` |
| `onto.build_graph` lần 1 (cấu hình mặc định 2 × G.1X) | `jr_f7c670c7…` | **FAILED** sau 1.430 s: `No space left on device` ở `localCheckpoint`. Silver đã lớn lên từ lần dựng 11-07 (thẻ từ streaming, AML). Bảng cũ giữ nguyên (job hỏng trước bước ghi) |
| `onto.build_graph` lần 2 (**4 × G.2X**, timeout 90, chỉ ghi đè cho lần chạy này) | `jr_68395cab…` | SUCCEEDED, 592 s: 3.221.721 node, 8.010.397 cạnh; **3.184 node `fin:Recommendation`** = số dòng `reco_topk_berka`; `recommends` → ClassicCard 1.703, Loan 833, GoldCard 443, JuniorCard 205; không có `UNRESOLVED` |
| `onto.derive` (4 × G.2X) | `jr_0618e69a…` | SUCCEEDED, 92 s |
| Nghiệm thu `scripts/onto_acceptance.py` (repo ETL) | persona DE | Mọi mục ĐẠT, kể cả O10 (Recommendation có trong đồ thị); báo cáo `docs/onto-acceptance.md` |
| Neptune | `neptune-session.ps1 start/load -Profile fingraph-mcp` | Cụm `available` (khởi động khoảng 25 phút). Export `jr_c660497f…` (423 MB, 120 file, scope `aml_investigation`). Load `53212fdd-2f41-48af-acca-70b213eaa45e`: **`LOAD_COMPLETED`, 15.069.495 bản ghi, 0 lỗi** (parse / kiểu / insert). Credential hết hạn giữa chừng nhưng loader vẫn chạy; kiểm lại sau `assume-all.ps1` (15:20). **Đối soát Neptune với Iceberg: lệch 0** (340.708 đỉnh ngoài AML; Neptune 794.568 đỉnh / 1.596.654 cạnh). Agent hỏi vụ AML HI-Medium-01062 qua `neighborhood`: grounded |
| Streaming | `streaming.sh start` qua SSM trên `i-0c503953ac7a4cf33` (máy spot đã bị thay) | cờ BẬT 06:51Z; khoảng 43 sự kiện/phút, `kafka_errors_1h` = 0; `rt.card_events` 23.198, `card_alerts` 204 |
| Phân quyền `scripts/lf-check.py` | thêm 5 kiểm persona khách | **14/14 ĐẠT** |
| Silver lô streaming (chạy tay; chuỗi silver tắt) | Lambda `fingraph-dev-trigger` `{"job_id":"slv.cards_authorization","manifest":"…/5073e7c43a784db3.json"}` | SFN SUCCEEDED; 444 dòng vào `silver_cards.card_authorization`; `lake.v_lake_health`: `chua_vao_silver` 44.534 (các lô từ 11-01 chưa vào silver) |
| Portal + AI agent | AppTest các trang gợi ý; `agent.loop --agent-profile`; `agent.customer` | RM, chiến dịch (833 khách, ROI 7,3x), giám sát, "Ưu đãi cho bạn" của khách đều chạy; agent A22 / 360 / describe / AML grounded; agent khách từ chối prompt injection. Lỗi tìm ra: trang khách ghi sự kiện với `client_id = "me"` (sửa ở PR ETL `fix/customer-event-client-id`) |

**Hai điều rút ra:**

1. **Cấu hình Glue mặc định của `onto-spark` (2 × G.1X) không còn đủ đĩa cho `build_graph`.** Trước mắt ghi đè khi
   chạy (`--worker-type G.2X --number-of-workers 4`). Nên sửa hẳn trong `modules/transforms` (`local.jobs`, khoá
   `onto`) bằng một PR riêng, kèm plan.
2. **`neptune-session.ps1` mặc định dùng `-Profile fingraph`** (profile đòi gõ MFA), nên treo khi chạy không tương
   tác. Luôn truyền `-Profile fingraph-mcp` sau `assume-all.ps1`.

**Chạy lại:**

```powershell
. .\docs\iamssume-all.ps1 -NewMfa
'{"--TRANSFORM":"onto.build_graph"}' | Set-Content $env:TEMP\onto-args.json -Encoding ascii
aws glue start-job-run --profile fingraph-mcp --job-name fingraph-dev-onto-spark --worker-type G.2X `
  --number-of-workers 4 --timeout 90 --arguments file://$env:TEMP/onto-args.json
'{"--TRANSFORM":"onto.derive"}' | Set-Content $env:TEMP\onto-derive.json -Encoding ascii
aws glue start-job-run --profile fingraph-mcp --job-name fingraph-dev-onto-spark --worker-type G.2X `
  --number-of-workers 4 --arguments file://$env:TEMP/onto-derive.json
cd ..anking_lakehouse_etl; .\.venv\Scripts\python.exe scripts\onto_acceptance.py --profile fg-de-mcp
cd ..\Hai_nam_graduation_project
.\scripts
eptune-session.ps1 start -Profile fingraph-mcp; .\scripts
eptune-session.ps1 load -Profile fingraph-mcp
python scripts\lf-check.py
```

**Kiểm lần nạp đang dở** (sau khi `assume-all.ps1`; persona không cần MFA trong 12 giờ, TerraformAdmin cần `-NewMfa`):

```powershell
'{"action":"load_status","load_id":"53212fdd-2f41-48af-acca-70b213eaa45e"}' | Set-Content $env:TEMP
p.json -Encoding ascii
aws lambda invoke --profile fingraph-mcp --function-name fingraph-dev-neptune-ops --cli-binary-format raw-in-base64-out `
  --payload file://$env:TEMP/np.json $env:TEMP
p-out.json; Get-Content $env:TEMP
p-out.json   # overallStatus.status = LOAD_COMPLETED
cd ..anking_lakehouse_etl; .\.venv\Scripts\python.exe scripts\onto_acceptance.py --profile fg-de-mcp --neptune fingraph-dev-neptune-ops
```

**Bài học:** phiên assume-role (mọi profile `*-mcp`) chỉ sống **1 giờ**. Lần nạp Neptune khoảng 1 giờ dài hơn phần
còn lại của một phiên, nên chạy `assume-all.ps1` ngay trước `load`.

**Tắt sau demo:** `neptune-session.ps1 stop -Profile fingraph-mcp` và `streaming.sh stop`. Xem kịch bản demo mục 8.

### Khách xem gợi ý sản phẩm của chính mình: LF lọc dòng bảng gold `reco_topk_berka` (11-19), ĐÃ apply 11-22

**Để làm gì.** Hệ gợi ý v2 (repo ETL, `recsys/v2`, docs/RECSYS-V2.md) ghi bảng Iceberg `track_a_gold.reco_topk_berka`
(gợi ý đang phục vụ, một dòng mỗi (khách, hạng), cột `client_id` kiểu CHUỖI) và `reco_score_berka` (điểm mọi sản phẩm,
cho trang chiến dịch). Bảng do persona **analyst** tạo (`python -m recsys.v2.run publish --domain berka`), không cần
quyền mới: analyst đã có IAM `S3GhiGold` + LF `CREATE_TABLE` trên `track_a_gold`. Persona khách (`customer-client-2`)
chưa đọc được gold, nên trang "Ưu đãi cho bạn" của portal và tool `my_recommendations` của agent khách chưa chạy.

**Thay đổi Terraform** (nhánh `feat/reco-customer-access`):
- `modules/governance`: biến `customer_gold_tables`; mỗi (khách, bảng) một data cells filter
  `client_id = '<client_id>'` trên `track_a_gold.<bảng>`, grant `SELECT` qua filter, `DESCRIBE` database gold.
- `envs/dev/terraform.tfvars`: `customer_gold_tables = ["reco_topk_berka"]`.

**Điều kiện:** bảng phải TỒN TẠI trước khi apply (đã publish 11-19). Publish các lần sau dùng `DELETE` + `INSERT`
(không `DROP`): drop bảng làm Lake Formation xoá filter và grant.

**Apply** (chỉ 3 nhóm resource mới, tránh kéo theo `streaming_autostart` đang chờ, vốn dựng lại EC2):

```powershell
. .\docs\iamssume-all.ps1 -NewMfa
terraform -chdir=terraform/envs/dev apply `
  -target='module.governance.aws_lakeformation_data_cells_filter.customer_gold' `
  -target='module.governance.aws_lakeformation_permissions.customer_gold_db' `
  -target='module.governance.aws_lakeformation_permissions.customer_gold_rows'
```

**Kiểm sau apply** (persona khách chỉ thấy dòng của mình, không thấy khách khác):

```powershell
aws athena start-query-execution --profile fg-client2-mcp --work-group fingraph-dev-customer-client-2 `
  --query-string "SELECT client_id, count(*) FROM track_a_gold.reco_topk_berka GROUP BY 1"
# kỳ vọng: đúng một dòng client_id = '2'
```

**Kết quả kiểm 11-22 (đã apply):**

```powershell
aws lakeformation list-data-cells-filter --profile fingraph --table '{"CatalogId":"439024108643","DatabaseName":"track_a_gold","Name":"reco_topk_berka"}'
# -> cust_client_2_reco_topk_berka, RowFilter client_id = '2'
# Persona khách (fg-client2-mcp, workgroup fingraph-dev-customer-client-2):
#   SELECT client_id, count(*) FROM track_a_gold.reco_topk_berka GROUP BY 1   -> đúng 1 dòng: client_id = '2'
```

### Tắt streaming thẻ (11-18 tối), ĐÃ tắt trên máy, CHỜ apply `streaming_autostart = false`

Theo yêu cầu tiết kiệm chi phí: `sudo /opt/fingraph/bin/streaming.sh stop` qua SSM trên `i-0e549b17ff77b02dd`.
Kết quả: cờ `TAT`, `fingraph-cards-stream` và `fingraph-kafka-sink.timer` đều `disabled / inactive`, ClickHouse ingest
MV = 0, lag `fingraph-rt-clickhouse` = 0. Offset giữ trong Redpanda (ClickHouse) và DynamoDB (kafka-sink); bật lại bằng
`streaming.sh start` thì đọc tiếp, nhưng **phải bật lại trong vòng 7 ngày** (retention topic), nếu không kafka-sink mất
phần tin đã bị xoá (sự cố 284 tin ngày 11-18).

`terraform.tfvars`: `streaming_autostart = false`. Nếu để `true`, máy spot bị thay sẽ tự bật lại luồng. Apply sẽ
**dựng lại EC2** vì user_data đổi; EBS giữ nguyên.

Tiết kiệm thật: tắt streaming chỉ giảm tải CPU/RAM, vì máy và đĩa vẫn chạy (~22 USD/tháng). Muốn giảm tiếp:
`kafka_enabled = false` (chỉ giữ EBS ~5 USD/tháng), và **tắt Neptune** khi không dùng (`fingraph-dev-graph` đang
`available`, ~0,14 USD/giờ ≈ 100 USD/tháng nếu để quên).

### Che cột PII cho DA/BA + lọc dòng khách đủ 6 bảng Berka (11-18), CHỜ merge + apply

**Kiểm hiện trạng phân quyền trên dev (11-18):**

| Hạng mục | Kết quả |
|---|---|
| Persona | 4 role (`data-engineer`, `analyst`, `customer-client-2`, cùng role dịch vụ), 4 workgroup Athena riêng |
| Vị trí LF | `landing/`, `track-a/` đã đăng ký |
| Grant analyst | SELECT mọi database silver, `track_a_onto`; ghi `track_a_gold` |
| Lọc dòng khách | Chỉ 2 filter (`account`, `client`) dù `silver_berka` đã đủ bảng |
| PII | DA/BA thấy hết cột PII: `silver_corebank.client` (`full_name`, `national_id`, `email`, `phone`, `address`), `silver_cards.card_authorization` (họ tên, địa chỉ, ngày sinh, toạ độ nhà), `silver_opensanctions.target` |
| **Lockdown** | **CHƯA xong**: 30 bảng còn grant `IAM_ALLOWED_PRINCIPALS` (toàn bộ `silver_berka`, `silver_corebank`, `track_a_gold` 4 bảng, `track_a_onto` 10 bảng), 7 database (`ops`, `silver_berka`, `silver_corebank`, `track_a_bronze/silver/gold/onto`) còn `CreateTableDefaultPermissions` cho IAM. Trên các bảng đó LF chưa chặn gì: filter khách và che cột bị vô hiệu |

**Thay đổi (nhánh `feat/governance-hardening`):**

| Thay đổi | File |
|---|---|
| Biến `analyst_pii_tables` (database → bảng → cột ẩn). Database trong biến này bỏ grant wildcard, thay bằng grant từng bảng `table_with_columns` + `excluded_column_names`. Bảng mới thêm vào database đó **không** tự đọc được (an toàn theo mặc định) | `modules/governance/lakeformation.tf`, `variables.tf`, `envs/dev/*` |
| Khai PII của `silver_corebank`, `silver_cards`, `silver_opensanctions` | `envs/dev/terraform.tfvars` |
| `customer_filtered_tables` đủ 6 bảng (thêm `trans`, `loan`, `standing_order`, `disp`) | `envs/dev/terraform.tfvars` |

**Plan (11-18, local):** `20 to add, 9 to change, 3 to destroy`. Thay đổi thật đều ở `module.governance`: 4 filter + 4 grant khách,
12 grant `analyst_read_pii`, xoá 3 grant wildcard `analyst_read_tables[silver_cards|silver_corebank|silver_opensanctions]`.
9 "change" ở `module.kafka` (`aws_s3_object.realtime`) và `neptune-ops` chỉ do worktree Windows checkout CRLF; plan trên CI (Linux) không có.

**Thứ tự để có hiệu lực thật:**
1. Merge PR → *Terraform Apply* `dev`.
2. **Lockdown**: `.\scripts\lf-lockdown.ps1 -WhatIf` rồi `.\scripts\lf-lockdown.ps1`. Trước khi chạy: mọi truy vấn
   Athena bằng `TerraformAdmin`/`fingraph-mcp` (vd. agent đang thử nghiệm) phải chuyển sang role persona, vì sau lockdown
   `TerraformAdmin` không còn đọc dữ liệu qua `IAM_ALLOWED_PRINCIPALS`.
3. Kiểm bằng profile `fg-analyst`: `SELECT full_name FROM silver_corebank.client LIMIT 1` phải lỗi
   `COLUMN_NOT_FOUND`/không đủ quyền; `SELECT client_id, district_id FROM silver_corebank.client LIMIT 1` chạy được.
   Profile `fg-client2`: `SELECT DISTINCT account_id FROM silver_berka.trans` ra đúng 1 dòng `2`.

### Bật streaming thẻ + sự cố apply `main` ghi đè SASL (11-18), ĐÃ apply dev, luồng ĐANG CHẠY

**Sự cố.** 11-18 13:47 UTC, workflow *Terraform Apply* chạy trên `main` (sau khi merge PR #9), trong khi
`feat/kafka-sasl` **chưa merge**. Apply dựng lại máy nguồn bằng user_data cũ: EC2 mới `i-05617bc7d31606ef3`
(`10.0.0.15`), **không còn** `streaming.sh`, `kafka-init.sh`, `/opt/fingraph/bin/rpk`, database ClickHouse `lake`,
dashboard lake, IAM `RealtimeLakeRead`/`KafkaSinkChainSilver`. EBS dữ liệu `vol-0614bbf05b095af9e` còn nguyên
(user SASL, mật khẩu `/data/kafka-secrets`, dữ liệu Redpanda/ClickHouse/Postgres). Con trỏ release ETL vẫn là
`2c56cda` (có SASL) vì CI repo ETL chưa deploy lại.

**Bài học:** nhánh đã apply lên dev phải merge vào `main` **trước** lần apply kế tiếp từ `main`, nếu không apply sẽ
gỡ những gì nhánh đó đã dựng. Trước khi bấm *Terraform Apply*, đọc plan: có `aws_instance.kafka must be replaced`
mà không chủ đích đổi máy thì dừng lại.

**Sửa (nhánh `feat/streaming-on`, cả hai repo, mỗi repo một worktree):**

| Thay đổi | File |
|---|---|
| Merge `origin/feat/kafka-sasl` vào nhánh từ `main` (không xung đột) | cả hai repo |
| `streaming_autostart = true`: máy tự bật producer thẻ, kafka-sink, ClickHouse ingest khi boot (và sau khi spot bị thay) | `envs/dev/terraform.tfvars` |

`kafka_sink_silver_chain` vẫn tắt (chi phí Glue, STREAMING.md 5.5).

**Plan (11-18, chạy local, `-lock=false`, chỉ đọc):** `4 to add, 12 to change, 2 to destroy`. Hai destroy là
`aws_instance.kafka` + `aws_volume_attachment.data` (máy dựng lại vì user_data đổi), **không** đụng `aws_ebs_volume.data`.
`neptune-ops` chỉ lệch `source_code_hash` (zip build trên Windows khác CI), code không đổi.

**Đã chạy (11-18):** merge PR #13 (ETL) + #10 (hạ tầng), *Terraform Apply* dev: `4 added, 4 changed, 2 destroyed`.
EC2 mới **`i-0e549b17ff77b02dd`**, broker **`10.0.0.35:19092`**. Cờ streaming bật 14:10:42 UTC. Kiểm 14:18 UTC:
`streaming.sh status` đủ 3 thành phần, `fingraph-rt-clickhouse lag 0`; kafka-sink `SUCCESS doc=1416 ghi=1416 file=1`
(manifest `landing/_manifests/cards/authorizations/ingest_date=2026-11-18/`); `rt.card_events` 2.785 dòng,
`rt.card_alerts` 12 `AMOUNT_SPIKE`; RAM khả dụng 2,3 GB.

**CI repo ETL fail sau merge** (không deploy): `ubuntu-latest` = Ubuntu 26.04 không có Python 3.9. Sửa ở PR #14
(ghim `ubuntu-22.04`). Release vẫn `2c56cda` (có SASL) nên luồng không bị ảnh hưởng.

**Thứ tự chạy:**
1. Merge PR `feat/streaming-on` repo ETL trước (CI deploy release mới vẫn có SASL), rồi PR repo hạ tầng.
2. Actions → *Terraform Apply* → `main`, `dev`, đọc plan khớp con số trên rồi gõ `APPLY`.
3. Kiểm trên máy (SSM), khoảng 5 phút sau khi máy lên:
   ```bash
   sudo /opt/fingraph/bin/streaming.sh status          # 3 thành phần chạy, lag fingraph-rt-clickhouse ~0
   journalctl -u fingraph-cards-stream -n 20            # không có lỗi SASL/ACL
   journalctl -u fingraph-kafka-sink -n 30              # "manifest s3://..."
   ```
4. Tắt khi xong đợt đo: `sudo /opt/fingraph/bin/streaming.sh stop` (đặt lại `streaming_autostart = false` nếu không
   muốn tự bật sau khi máy bị thay).

### Nguồn lake cho Grafana: ClickHouse đọc landing + Iceberg silver; landing → silver cho kafka-sink (11-14), ĐÃ apply dev

**Chi tiết:** [`docs/STREAMING.md`](STREAMING.md) mục 5.4, 5.5. Grafana có thêm dashboard "Lake — giao dịch thẻ theo
micro-batch" (uid `fingraph-lake-cards`) cạnh dashboard realtime. Dashboard realtime vẫn chỉ đọc Kafka (`rt.*`).

| Thành phần | File | Ghi chú |
|---|---|---|
| Database `lake` (3 refreshable MV, 2 view) | `modules/kafka/realtime/clickhouse/sql/50_lake.sql.tftpl` | `s3()` manifest landing (5 phút), `icebergS3()` silver thẻ (15 phút), đối soát với `rt.card_events` |
| Dashboard 14 panel | `realtime/grafana/dashboards/lake-cards.json` | Sinh bằng script (scratchpad `gen_lake_dashboard.py`), sửa trên UI không lưu |
| IAM `RealtimeLakeRead` | `modules/kafka/main.tf` | GetObject 2 prefix: manifest landing thẻ, `track-a/silver_cards.db/card_authorization/` |
| User ClickHouse `grafana` thêm database `lake` | `scripts/realtime-sync.sh` | |
| `kafka_sink_silver_chain` + IAM `KafkaSinkChainSilver` | `scripts/kafka-sink.sh`, `modules/kafka`, `envs/dev` | Mỗi manifest mới → Lambda `fingraph-dev-trigger` (async) → `slv.cards_authorization`. dev = `{}` (tắt) |

**Đã chạy (11-14):**
1. Test local ClickHouse 25.3 đọc S3 dev thật: `icebergS3` đọc được bảng Iceberg do Glue ghi (`00004-*.metadata.json`);
   lọc `ingest_date` (`use_hive_partitioning`) cắt GET từ 1.045 xuống 202; áp SQL 2 lần: lần 1 backfill 1.053 GET,
   lần 2 chỉ 8 GET. 14/14 truy vấn panel chạy.
2. Phát hiện: silver thẻ chỉ có 234.305 dòng từ 2 lần chạy tay (10-31, 11-01) trong khi landing có 752.623 tin:
   kafka-sink chạy ngoài Step Functions nên không ai kích silver. Đã làm `kafka_sink_silver_chain` nhưng **để tắt**
   (chi phí Glue: bảng ở STREAMING.md 5.5).
3. `terraform apply` dev: 4 add, 4 change, 2 destroy. EC2 dựng lại thành **`i-049df8bc3360e2124`**, broker
   **`10.0.0.99:19092`** (user_data đổi: `.env` + `kafka-sink.sh`).
4. Kiểm trên máy (10:58 UTC): `50_lake.sql` áp được, `90_ingest.sql` bỏ qua (streaming tắt); 3 refreshable MV `lake.*`
   Scheduled, không exception; `lake.v_lake_health`: landing 1.045 lô / 752.623 tin, silver 234.305 dòng, **518.318 tin chưa
   vào silver**; user `grafana` đọc được `lake`; Grafana API: 2 dashboard, **14/14 panel lake trả dữ liệu**; producer/kafka-sink
   `disabled`, `KAFKA_SINK_SILVER_CHAIN` rỗng. RAM khả dụng 2,3 GB.

```bash
# Chay lai tren may (SSM)
sudo systemctl start fingraph-realtime-sync          # keo SQL/dashboard moi tu S3, ap SQL (ca 50_lake)
cd /opt/fingraph && docker compose exec clickhouse clickhouse-client -q "SELECT * FROM lake.v_lake_health FORMAT Vertical"
```

### Streaming: Redpanda SASL/SCRAM + ACL, topic, công tắc bật/tắt (11-14), ĐÃ apply dev, luồng CHƯA chạy

**Hướng dẫn đầy đủ:** [`docs/STREAMING.md`](STREAMING.md) (nguồn, topic, user/quyền, job, bật/tắt, tài nguyên, chi phí).
Theo yêu cầu: **chuẩn bị đủ hệ thống, chưa chạy luồng**.

| Thành phần | File | Ghi chú |
|---|---|---|
| `kafka-init.sh pre/post` (mỗi lần boot, trong `fingraph.service`) | `modules/kafka/scripts/kafka-init.sh` | 6 user SCRAM-SHA-512, superuser `fingraph-admin`, `enable_sasl=true`, 2 topic (3 partition, 7 ngày, 4 GiB/partition), 22 ACL. Idempotent |
| Wrapper `/opt/fingraph/bin/rpk` | `user_data.sh.tftpl` | rpk đăng nhập sẵn superuser. `docker exec … rpk` trần không còn dùng được cho Kafka API |
| `streaming.sh start/stop/status` + cờ `/data/streaming/ENABLED` | `modules/kafka/scripts/streaming.sh` | Bật/tắt producer thẻ, kafka-sink, ClickHouse ingest. Unit **không** còn tự `enable --now` trong user_data |
| Biến `streaming_autostart` | `modules/kafka`, `envs/dev` | dev = `false` |
| Admin API 9644 chỉ nghe `127.0.0.1`; Console đăng nhập user chỉ đọc (`env_file`) | `docker-compose.yml` | |
| ClickHouse `config.d/kafka-auth.xml` | `realtime-sync.sh` | Sinh trên máy, `--exclude` khỏi `s3 sync --delete`. `90_ingest.sql` bỏ qua khi luồng tắt |
| Producer / kafka-sink export `KAFKA_SASL_*` | `cards-stream.sh`, `kafka-sink.sh` | Tạo topic chuyển hết sang `kafka-init.sh` |
| Repo ETL `feat/kafka-sasl` (`2c56cda`, xếp trên `feat/card-baseline-realtime`) | `sourcing/readers/kafka.py`, `simulators/common.py`, 2 entry Kafka | `sasl_username/password: "${KAFKA_SASL_*}"`, mật khẩu không vào DynamoDB |

**Đã chạy (11-14):**
1. Phát hiện máy nguồn **không còn**: spot bị thu hồi 11-09 15:48 (+07) (sự cố 11-14). EBS dữ liệu `available`, nguyên vẹn.
2. Test local (Redpanda v24.2.7 có sẵn topic + tin cũ, chưa SASL → chạy init 2 lần; client Python ETL; ClickHouse 25.3
   Kafka engine với `kafka-auth.xml`): đúng hết, kể cả các trường hợp phải bị chặn (xem STREAMING.md 4.2).
3. Repo ETL: `pytest tests/sourcing tests/deploy` 306 passed; deploy release **`2c56cda`** (SSM, config-sync sửa 2 entry).
4. `terraform apply` dev: 2 add, 3 change (EC2 mới **`i-0119eb8f83af6b68a`**, broker **`10.0.0.158:19092`**, gắn lại EBS,
   alarm, tham số Glue `KAFKA_BOOTSTRAP`). user_data gzip 12,8 KB (giới hạn 16 KB).
5. Kiểm trên máy (10:40 UTC): cloud-init `done`, 5 container chạy, `enable_sasl=true`, kết nối không đăng nhập bị từ chối,
   6 user, 22 ACL, 2 topic đúng cấu hình (`card.authorizations` còn 255.754 tin cũ, `aml.interbank.transfers` rỗng),
   Console kết nối bằng user chỉ đọc, producer/kafka-sink `disabled/inactive`, ClickHouse không có MV ingest. RAM khả dụng 2,0 GB.

```bash
# Chay lai / bat luong (tren may, qua SSM: aws ssm start-session --profile fingraph --target i-0119eb8f83af6b68a)
sudo /opt/fingraph/bin/kafka-init.sh pre && sudo /opt/fingraph/bin/kafka-init.sh post   # dat lai user/topic/ACL
sudo /opt/fingraph/bin/streaming.sh status
sudo /opt/fingraph/bin/streaming.sh start      # CHUA chay - doi lenh
```

```powershell
# Deploy ETL + apply (may local)
cd ..anking_lakehouse_etl; .\.venv\Scripts\python.exe -m deploy.deploy --env dev --sha 2c56cda
cd ..\Hai_nam_graduation_project	erraform\envs\dev; terraform plan -out tf.plan; terraform apply tf.plan
```

### Realtime gian lận thẻ: Redpanda → ClickHouse → Grafana (11-09), ĐÃ apply dev

**Thiết kế đầy đủ:** [`docs/REALTIME-FRAUD.md`](REALTIME-FRAUD.md). Tóm tắt: ClickHouse đọc `card.authorizations` bằng
consumer group **riêng** `fingraph-rt-clickhouse` (consumer vào lake `fingraph-src-cards` giữ nguyên). Có 3 rule
(`AMOUNT_SPIKE`, `NIGHT_HIGH_RISK`, `VELOCITY_2H`) cộng view rủi ro tổng hợp. Baseline từng thẻ lấy từ Gold.
Grafana có dashboard 14 panel, refresh 5 giây. Tất cả chạy **cùng máy nguồn** t3.medium, không thêm dịch vụ trả phí.

| Thành phần | File | Ghi chú |
|---|---|---|
| ClickHouse `25.3.14.14` + Grafana `11.3.0` (profile compose `realtime`) | `modules/kafka/docker-compose.yml` | Giới hạn 1,2 GB / 300 MB. Grafana chỉ nghe `127.0.0.1:3000`, ClickHouse không publish cổng |
| Cấu hình, SQL, dashboard → `s3://…/_ops/realtime/` | `modules/kafka/realtime.tf`, `modules/kafka/realtime/**` | Sửa rule/dashboard **không** dựng lại máy: apply rồi `systemctl start fingraph-realtime-sync` |
| `realtime-sync.sh` (pre/post trong `fingraph.service` + unit `fingraph-realtime-sync`) | `modules/kafka/scripts/` | Mật khẩu trên EBS rời `/data/realtime-secrets/` (sống qua lần thay máy spot) |
| IAM EC2 | `modules/kafka/main.tf` | + đọc `_ops/realtime/*`, `serving/realtime/*` |
| Glue gold: ghi `serving/` + `--SERVING_EXPORT` | `modules/transforms` | Cho `gold.card_baseline` (repo ETL) |
| Biến | `envs/dev/terraform.tfvars` | `realtime_enabled = true` |

**Đã chạy (11-09):**
1. Repo ETL: nhánh `feat/card-baseline-realtime` (worktree `../etl-card-baseline`, tách từ `main` f328472 rồi cherry-pick
   `transforms/gold/card_baseline.py`), deploy release `40dc27ca251df0c7`. Sau đó sửa producer thẻ (`fb774a7`, xem sự cố
   11-09) và deploy release **`fb774a7d93e4dd04`** (đang chạy). **Nhánh này chưa push / chưa PR.**
2. `terraform apply` dev: 13 add, 9 change, 2 destroy. **EC2 dựng lại** thành `i-051fab78a076b893b` (user_data đổi).
   Cùng lần này apply luôn Lambda `neptune-ops` (mục ngay dưới) và tham số Glue theo IP broker mới.
   ClickHouse không khởi động được (sự cố 11-09), sửa rồi apply lại: EC2 **`i-0139c6a1ea35c55d0`**, broker `10.0.0.44:19092`.
3. Glue `fingraph-dev-gold-spark --TRANSFORM gold.card_baseline`: SUCCEEDED, 98 s, 914 thẻ (chỉ thẻ core banking;
   `as_of` 2027-02-18 do dữ liệu cũ mang ngày tương lai). Thẻ Faker mới chưa có baseline nên rule số tiền dùng p99 của nhóm.
4. Kiểm trên máy (11-09 20:13 UTC): 5 container chạy, `event_clock_ahead_sec = 0`, ~107 giao dịch/phút, lag 0,
   14/14 panel trả dữ liệu qua API Grafana, RAM còn trống ~1,4 GB.
5. **TẠM DỪNG luồng stream (11-09, theo yêu cầu):** `systemctl disable --now fingraph-cards-stream.service
   fingraph-kafka-sink.timer` trên máy. Không có giao dịch mới vào Kafka, lake và ClickHouse. Redpanda, ClickHouse,
   Grafana, Postgres **vẫn chạy**. Không đổi Terraform, nhưng EC2 bị dựng lại (spot, apply đổi user_data) thì hai unit
   này **tự bật lại**. *(Từ 11-14 không còn đúng: bật/tắt bằng `streaming.sh`, trạng thái giữ qua lần thay máy, xem mục 11-14.)* Glue Streaming (`enable_streaming`) vốn đã tắt. High-watermark lúc dừng: p0 253.135, p1 259.115, p2 240.654.

   ```bash
   # Bật lại (trên máy, qua SSM)
   sudo systemctl enable --now fingraph-cards-stream.service fingraph-kafka-sink.timer
   ```

Trước khi bật, toàn bộ SQL đã chạy thử trên ClickHouse 25.3 + Redpanda local (tin đúng định dạng producer, cả tin hỏng),
và 14 panel đã chạy qua Grafana 11.3 + plugin `grafana-clickhouse-datasource` 4.23.4.

```powershell
# Grafana: port forwarding qua SSM -> http://localhost:3000 (admin)
# Máy là spot, ID đổi mỗi lần thay máy (12-13: i-02b000b3ba4fd8013) -> tra theo tag, đừng chép cứng ID
$kafka = aws ec2 describe-instances --profile fingraph --filters "Name=tag:Name,Values=fingraph-dev-kafka" "Name=instance-state-name,Values=running" --query "Reservations[0].Instances[0].InstanceId" --output text
aws ssm start-session --profile fingraph --target $kafka `
  --document-name AWS-StartPortForwardingSession --parameters "portNumber=3000,localPortNumber=3000"
# Mật khẩu admin (trên máy): sudo cat /data/realtime-secrets/grafana_admin_password

# Sửa rule/dashboard: sửa file trong modules/kafka/realtime/ -> terraform apply -> trên máy:
sudo systemctl start fingraph-realtime-sync; sudo journalctl -u fingraph-realtime-sync -n 30

# Tính lại baseline (chưa có lịch, chạy tay)
aws glue start-job-run --profile fingraph --job-name fingraph-dev-gold-spark --arguments '{\"--TRANSFORM\":\"gold.card_baseline\"}'
```

### Lambda `neptune-ops`: `summary` đếm theo từng nhãn, action `stats` (11-08), ĐÃ apply dev (11-09, cùng lần bật realtime)

`summary` cũ gộp trên toàn đồ thị (`UNWIND labels(n) … count(*)`) và báo `MemoryLimitExceededException` trên
`db.t4g.medium` (bài học 3 ở mục nạp Neptune phía trên). Bản mới:
- lấy danh sách nhãn đỉnh / loại cạnh và tổng số từ **graph summary** của Neptune
  (`GET /propertygraph/statistics/summary`, thống kê DFE tính sẵn, không quét; quyền `neptune-db:GetGraphSummary`
  đã có trong policy);
- đếm **từng** nhãn và loại cạnh bằng một truy vấn nhỏ;
- dừng trước khi Lambda hết 120 s, trả phần đã đếm kèm `incomplete`;
- action mới `stats`: trả nguyên graph summary.

Thống kê DFE có thể **trễ** so với lần nạp mới nhất (Neptune tính lại khi dữ liệu đổi trên khoảng 10%). Số dùng
để đối soát là số đếm từng nhãn, không phải `numNodes` của thống kê.

Cùng lần apply này có mặc định `parallelism: LOW` cho action `load` (đã sửa trong repo trước đó, chưa apply).

| Thay đổi | File |
|---|---|
| `summary` theo từng nhãn, `stats` | `modules/neptune/lambda/neptune_ops.py` |

**Apply** (chỉ đổi code Lambda, 0 add / 1 change):
```powershell
cd terraform\envs\dev
aws configure export-credentials --profile fingraph --format powershell | Invoke-Expression
terraform plan -out D:	mp\dev-neptune-ops.tfplan -target='module.neptune[0].aws_lambda_function.ops'
terraform apply D:	mp\dev-neptune-ops.tfplan
cd ..\..\..
.\scripts
eptune-session.ps1 summary          # cần cụm đang bật
```

### 7 database silver mới vào Lake Formation (11-02), ĐÃ apply dev

Repo ETL (nhánh `feat/aml-paysim-silver`, deploy tay) thêm 16 bảng silver cho IBM AML, PaySim, Bank Marketing,
MBD, thẻ Kafka, FX, OpenSanctions. Job `slv-spark` tự tạo database khi chạy lần đầu (role silver có
`CREATE_DATABASE` ở catalog), nên **chạy silver trước, apply sau** (biến yêu cầu database đã tồn tại).

| Thay đổi | File |
|---|---|
| `pipeline_databases` += `silver_aml`, `silver_paysim`, `silver_bank_marketing`, `silver_mbd`, `silver_cards`, `silver_fx`, `silver_opensanctions` | `envs/dev/terraform.tfvars` |

**Đã chạy (11-02):** `terraform plan` → 56 add, 0 change, 0 destroy (mỗi database 8 grant: analyst đọc db/bảng, DE
db/bảng, pipeline silver db/bảng, transforms đọc db/bảng). `terraform apply` xong.

> **PII:** DA/BA được SELECT mọi bảng của các database này, gồm `silver_cards.card_authorization` (họ tên, địa chỉ,
> ngày sinh chủ thẻ) và `silver_opensanctions.*` (phones, emails). Giống `silver_corebank` hiện tại. Muốn che cột thì
> thêm data cells filter cho các bảng đó ở `modules/governance`.

```powershell
# Kiem database + bang
aws glue get-databases --query "DatabaseList[?starts_with(Name,'silver_')].Name" --profile fingraph
aws glue get-tables --database-name silver_aml --query "TableList[].Name" --profile fingraph
```

### Cỡ máy Spark theo entry (S/M/L/XL) cho `src-spark`, IBM AML HI-Medium (11-01), ĐÃ apply dev (11-02)

**Đã chạy (11-02):** `terraform plan` dev: 0 add, 1 change (`module.orchestrator.aws_sfn_state_machine.runner`),
0 destroy, rồi apply plan đó. Kiểm trên AWS: definition có `HasCapacity` + `RunGlueJobSized`. Repo ETL do CI deploy
từ `main` (PR #7), con trỏ release = `6e6a091d`. `validate` của `src.aml_transfers_history` trả notes
`co may: 5 x G.1X`. Credential cho Terraform lấy từ cache CLI:
`eval "$(aws configure export-credentials --profile fingraph --format env)"; unset AWS_PROFILE` (Git Bash).

**Thiết kế:** vẫn **một** Glue job `fingraph-dev-src-spark`. Entry khai `runtime.size` (repo ETL
`sourcing/config.py` `SPARK_SIZES`: S = 2×G.1X, M = 5×G.1X, L = 10×G.2X, XL = 20×G.2X). Lambda trigger gửi
`worker_type` + `number_of_workers` trong input của Step Functions, state `RunGlueJobSized` truyền
`WorkerType`/`NumberOfWorkers` cho **riêng lần chạy đó** (StartJobRun cho phép đè). Entry không khai cỡ thì
đi state `RunGlueJob` cũ, dùng cỡ mặc định của job (`var.spark_workers` = 4 × G.1X).

Vì sao không tạo nhiều Glue job theo cỡ: mỗi job thêm một bộ tham số, IAM, log group và một tên mà Lambda phải
biết. Đè theo lần chạy cho cùng kết quả, thêm cỡ chỉ là sửa một dict ở repo ETL.

| Thay đổi | File | Ghi chú |
|---|---|---|
| Choice `HasCapacity` sau `AcquireLease` + Task `RunGlueJobSized` | `modules/orchestrator/state_machine.tf` | Tách state riêng vì JSONPath `$.worker_type` lỗi khi input thiếu trường (entry Python Shell). IAM không đổi: `glue:StartJobRun` đã đủ |
| (repo ETL) `runtime.size`, khối `spark:`, `jdbc.parallel` (`rows_per_partition`, `predicates`), s3file cdc1 trên Spark | `sourcing/`, `orchestrator/` | Tài liệu: repo ETL `docs/sourcing/spark-sourcing.md` |

**Thứ tự triển khai** (đúng thứ tự, nếu ngược lại thì Lambda gửi trường mà state machine cũ bỏ qua: chạy được nhưng
dùng cỡ mặc định, không lỗi):

```powershell
. .\scripts\iam\assume.ps1
cd terraform\envs\dev
terraform plan -out D:\tmp\dev-capacity.tfplan    # mong đợi: 1 change (aws_sfn_state_machine.runner)
terraform apply D:\tmp\dev-capacity.tfplan
# Repo ETL: commit + deploy (CI hoặc deploy.deploy), rồi thử cỡ máy bằng validate:
aws lambda invoke --function-name fingraph-dev-trigger --cli-binary-format raw-in-base64-out `
  --payload '{\"job_id\": \"src.aml_transfers_history\", \"action\": \"validate\"}' out.json
# out.json -> notes có "co may: 5 x G.1X"
```

**Kiểm sau khi chạy thật:** `aws glue get-job-run --job-name fingraph-dev-src-spark --run-id <id> --query
"JobRun.[WorkerType,NumberOfWorkers]"` phải ra đúng cỡ của entry.

### Kafka build dần, giai đoạn 1: giao dịch thẻ `card.authorizations` (10-31), ĐÃ apply dev

**Thiết kế:** producer và consumer chạy **trên máy nguồn EC2** (đã có Redpanda + Postgres), không thêm dịch vụ trả phí.

| Thành phần | Ở đâu | Ghi chú |
|---|---|---|
| Producer `fingraph-cards-stream.service` | `modules/kafka/scripts/cards-stream.sh` | `simulators.cards.stream generate --live --rate 2`, chủ thẻ = khách core banking. Tạo topic `card.authorizations` (3 partition, giữ 7 ngày). `Restart=always`, `RuntimeMaxSec=1d` (mỗi ngày nhận bản code mới) |
| Consumer `fingraph-kafka-sink.timer` (5 phút sau lần trước xong) | `modules/kafka/scripts/kafka-sink.sh` | `sourcing.main` cho các entry `kafka_sink_jobs`, profile **`edge`** ở repo ETL. Mốc = offset trong job_log, ghi `landing/cards/authorizations/` + manifest |
| Helper `etl-code.sh` | | Tải đúng bản code theo con trỏ SSM release, tạo `/opt/fingraph/edge-venv` (`confluent-kafka==2.5.3`) |
| IAM EC2 | `modules/kafka/main.tf` | + ghi `landing/cards/`, `landing/_manifests/cards/`, `landing/_inbox/cards/`; đọc `src-job-config`; ghi `src-job-log` |
| Biến | `envs/dev/terraform.tfvars` | `cards_stream_enabled = true`, `cards_stream_rate = 2`, `kafka_sink_jobs = ["cards_authorizations"]` |

**Vì sao không Glue:** broker chỉ có IP riêng. Glue Python Shell nằm ngoài VPC. Đưa Glue vào VPC cần NAT
(~32 USD/tháng) hoặc VPC endpoint (~7 USD/tháng mỗi endpoint interface).

**Đã chạy (10-31):** repo ETL deploy release `8bb9f5c221a3b01a` (profile `edge`, bật `cards_authorizations`), rồi
`terraform apply`: 5 add, 4 change, 2 destroy (**EC2 + volume attachment dựng lại** vì user_data đổi; `aws_ebs_volume.data`
không bị xoá). EC2 mới `i-0408356333e0729ec`, broker `10.0.0.46:19092`.

```powershell
aws ssm start-session --target i-0408356333e0729ec --profile fingraph
sudo journalctl -u fingraph-cards-stream -f
sudo systemctl start fingraph-kafka-sink; sudo journalctl -u fingraph-kafka-sink -n 50
```

### Tầng gold + pre-train (UC2), sourcing Spark `src-spark` (10-25), ĐÃ apply + deploy dev

**Thiết kế.** Gold và pre-train là **PySpark tự viết** (repo ETL `transforms/`), không dùng YAML. Mỗi tầng một
Glue job riêng:

| Resource | File | Ghi chú |
|---|---|---|
| `fingraph-dev-gold-spark`, `fingraph-dev-pretrain-spark` + role `fingraph-dev-xfm-glue` | `modules/transforms` (mới) | Glue 5.0, G.1X × 2, Iceberg. Bootstrap → `transforms.main`, `--TRANSFORM` chọn logic, `--LAYER` khoá tầng |
| Database `track_a_pretrain` (`track-a/pretrain/`) | `envs/dev/main.tf` `glue_databases` | DE ALL (tự động), DA/BA SELECT |
| Grant LF `transform_roles` | `modules/governance` | xfm: SELECT `silver_*` + `track_a_gold`, ALL `track_a_gold` + `track_a_pretrain`, DATA_LOCATION `track-a` |
| `fingraph-dev-src-spark` | `modules/sourcing/spark.tf` (mới) | Sourcing nguồn > 1 triệu dòng: `sourcing.spark_main`, JDBC song song theo `jdbc.parallel`. G.1X × 4 |
| `pyarrow==17.0.0` trong `src-shell` | `modules/sourcing/variables.tf` | Parquet của MBD. **Không dùng 14.x**: pip kéo NumPy 2, pyarrow 14 chết `_ARRAY_API not found` |

**Sửa lỗi Lake Formation đi kèm:**
- Grant `DESCRIBE` đọc về `ALL`, grant `CREATE_DATABASE` trên catalog đọc về thêm `ALTER`, `CREATE_CATALOG`.
  Vì thế plan nào cũng đòi **replace** 10 grant (revoke rồi grant lại, giữa hai bước có lúc mất quyền). Đã thêm
  `lifecycle { ignore_changes = [permissions, permissions_with_grant_option] }` cho mọi grant ở
  `modules/governance`. **Muốn đổi quyền của một grant:** `terraform apply -replace='<địa chỉ>'`.
- Analyst có hai grant chồng nhau trên `track_a_gold` (đọc và ghi), LF trả về quyền gộp. Đã bỏ database ghi khỏi
  tập đọc (`setsubtract`). Hai grant cũ được gỡ khỏi **state** (không revoke trên AWS) để khỏi mất SELECT:
  `terraform state rm 'module.governance.aws_lakeformation_permissions.analyst_read_db["track_a_gold"]'` (và `analyst_read_tables`).

**Đã chạy (10-25):**
```powershell
cd terraform\envs\dev
terraform plan -out D:\tmp\dev3.tfplan    # 24 add, 9 change, 0 destroy
terraform apply D:\tmp\dev3.tfplan
# Repo ETL — deploy bang ma bam noi dung etl.zip (code chua commit), KHONG phai SHA commit:
python -m deploy.build --out $env:TEMP\etl.zip
python -m deploy.deploy --env dev --sha ee43759f2527cd03
```

> **Con trỏ `/fingraph/dev/etl/release` = `ee43759f2527cd03`** là code **chưa commit** ở repo ETL. Lần CI repo ETL
> deploy từ `main` tiếp theo sẽ đưa con trỏ về code cũ, khi đó các entry `src-spark`, `httpfile` zip/tar, `onedrive`
> và job gold/pre-train sẽ hỏng. Phải commit + merge code trước lần CI deploy kế tiếp.

> **boto3 không dùng cache credential của AWS CLI.** Lệnh Python (`deploy.deploy`) với `AWS_PROFILE=fingraph` sẽ
> đứng chờ nhập MFA. Xuất credential của CLI ra biến môi trường trước:
> `aws configure export-credentials --profile fingraph --format powershell | Invoke-Expression`

### Nguồn OneDrive cá nhân: hạ tầng cho reader `onedrive` (10-25), ĐÃ apply dev (chưa đăng nhập OneDrive)

Repo ETL thêm reader `onedrive`: file người dùng upload lên OneDrive, Glue kéo về hằng ngày. Tài liệu đầy đủ ở
repo ETL `docs/sourcing/onedrive.md` (đăng ký app Azure, đăng nhập, chi phí). Hạ tầng cần ba thay đổi:

| Thay đổi | File | Vì sao |
|---|---|---|
| Vỏ secret `fingraph/src/oauth/onedrive`, **không** có version | `envs/dev/secrets.tf` | Giá trị là refresh token OAuth do người dùng sinh (`scripts/onedrive_login.py`, repo ETL). Không đưa vào Terraform để token không bao giờ nằm trong state |
| `secretsmanager:PutSecretValue` chỉ trên `fingraph/src/oauth/*` | `modules/sourcing/iam.tf` | Mỗi lần đổi token, Microsoft trả refresh token mới. Reader phải ghi lại, không thì sau ~90 ngày phải đăng nhập lại. Khoá API và mật khẩu DB vẫn chỉ đọc |
| Profile `src-shell` cài thêm `openpyxl==3.1.5` | `modules/sourcing/variables.tf` | `file_format: xlsx` |

**Không lưu mật khẩu tài khoản Microsoft** ở bất kỳ đâu: Graph không cho đăng nhập bằng mật khẩu với tài khoản cá
nhân. Chi phí ước tính khoảng 0,45 USD/tháng, trong đó 0,40 là phí secret, Glue Python Shell khoảng 0,04.

```powershell
. .\scripts\iam\assume.ps1
cd terraform\envs\dev; terraform plan; terraform apply
# Plan mong doi: + aws_secretsmanager_secret.onedrive; sua inline policy `sourcing` cua role fingraph-dev-sourcing (them XoayVongTokenOAuth);
#   sua default_arguments cua Glue job src-shell (--additional-python-modules them openpyxl). Khong xoa gi.
# Sau do o repo ETL: .venv\Scripts\python.exe scripts\onedrive_login.py --client-id <id> --folder "Tài liệu"
```

### Governance: Lake Formation + 3 persona DE / DA-BA / khách hàng (10-25), CHƯA apply

**Thiết kế.** Hai lớp quyền, phải đủ cả hai:

| Lớp | Ở đâu | Quyết định |
|---|---|---|
| Group IAM | `bootstrap/personas.tf` | **Ai** được assume role persona (bắt buộc MFA) |
| Role + IAM policy | `modules/governance/iam.tf` | Gọi được **API nào** (Athena, Glue, S3, chạy job) |
| Lake Formation | `modules/governance/lakeformation.tf` | Chạm được **bảng / cột / dòng nào** |

Lake Formation **không nhận IAM group làm principal**, nên group chỉ cấp `sts:AssumeRole`, quyền dữ liệu
gắn vào role. Khách hàng không qua group: mỗi khách một role, trust ghi thẳng ARN của khách.

| Persona | Role | Athena workgroup (trần quét) | Lake Formation |
|---|---|---|---|
| Data engineer | `fingraph-dev-data-engineer` | `fingraph-dev-data-engineer` (10 GB) + `fingraph-dev` | `ALL` mọi database/bảng + `CREATE_DATABASE` + vị trí `track-a`, `landing`. IAM: toàn quyền object S3 trên bucket, Glue catalog, chạy Glue job / Lambda trigger / Step Functions, DynamoDB `fingraph-dev-*` |
| DA + BA (chung) | `fingraph-dev-analyst` | `fingraph-dev-analyst` (5 GB) | `SELECT` trên `track_a_silver`, `track_a_gold`, `silver_*`. Trong `track_a_gold`: `CREATE_TABLE` + `SELECT/INSERT/DELETE/ALTER` (**không `DROP`**: bảng analyst tự tạo thì là chủ, bảng của pipeline thì không xoá được). Không có quyền IAM đọc S3 dữ liệu, chỉ đọc qua Athena với credential LF cấp |
| Khách hàng | `fingraph-dev-customer-<tên>` | riêng từng khách (100 MB) | Data cells filter: `account_id IN (...)` trên `account/trans/loan/standing_order`, `client_id = X` trên `client/disp`; đọc toàn bộ `district`. **`card` chưa lọc được** (khoá là `disp_id`), nên khách chưa thấy bảng này |
| Glue silver | `fingraph-dev-slv-glue` | | `CREATE_DATABASE` + `ALL` trên `silver_*`. Trước đây role này dựa vào `IAM_ALLOWED_PRINCIPALS`; thiếu grant này thì job silver chết với `AccessDeniedException` |

Workgroup tách theo persona vì ba lý do: trần quét khác nhau, khách A không xem được câu SQL của khách B
(`ListQueryExecutions` theo workgroup), và chi phí Athena tách được theo persona.

**Đã sửa code:** `modules/governance/` (mới), `modules/catalog` (bỏ ví dụ `analyst_gold`),
`modules/silver/outputs.tf` (+`glue_role_arn`), `envs/dev` (gọi module, `enable_lake_formation = true`,
`lake_formation_admin_arns`, `pipeline_databases`, `customers`), `bootstrap/personas.tf` (mới),
`bootstrap/developers.tf` (tách 3 statement MFA thành `user_baseline` để các group dùng chung; nội dung policy
giữ nguyên), `scripts/lf-lockdown.ps1` (mới). `terraform validate` dev + bootstrap: Success.

**Cách chạy:**

```powershell
. .\scripts\iam\assume.ps1

# 1. Group persona — bootstrap KHONG qua CI. Plan mong doi: them 2 group, 2 policy, 2 attachment,
#    2 membership namth; SUA policy fingraph-developers (chi dao thu tu statement). Khong co gi bi xoa.
cd terraform\bootstrap; terraform plan; terraform apply; cd ..\..

# 2. Ha tang dev. Silver_berka + silver_corebank PHAI ton tai (grant LF tren database chua co -> apply loi).
#    Plan mong doi: data_lake_settings, 2 aws_lakeformation_resource, 4 role + 4 workgroup persona,
#    ~60 aws_lakeformation_permissions, 6 data cells filter. Khong xoa gi ngoai analyst_gold (chua tung tao).
cd terraform\envs\dev; terraform plan; terraform apply; cd ..\..\..

# 3. BAT BUOC: go IAM_ALLOWED_PRINCIPALS cho database/bang co san. Khong lam buoc nay thi LF chua chan gi.
.\scripts\lf-lockdown.ps1 -WhatIf
.\scripts\lf-lockdown.ps1

# 4. Chay lai mot luong silver Berka de chac role slv-glue van ghi duoc
```

**Kiểm chứng (ảnh chụp cho bảng 6.1).** Thêm vào `C:\Users\THINKPAD\.aws\config`, chép `mfa_serial` và
`source_profile` của profile `fingraph`:

```ini
[profile fg-de]
role_arn = arn:aws:iam::439024108643:role/fingraph-dev-data-engineer
source_profile = fingraph-base
mfa_serial = <nhu profile fingraph>

[profile fg-analyst]
role_arn = arn:aws:iam::439024108643:role/fingraph-dev-analyst
source_profile = fingraph-base
mfa_serial = <nhu profile fingraph>

[profile fg-client2]
role_arn = arn:aws:iam::439024108643:role/fingraph-dev-customer-client-2
source_profile = fingraph-base
mfa_serial = <nhu profile fingraph>
```

| Persona | Câu SQL (workgroup của persona) | Kết quả mong đợi |
|---|---|---|
| analyst | `SELECT count(*) FROM silver_berka.trans` | ra số |
| analyst | `SELECT * FROM track_a_bronze.<bảng> LIMIT 1` | `Insufficient Lake Formation permission(s)` |
| analyst | `CREATE TABLE track_a_gold.thu WITH (table_type='ICEBERG', location='s3://fingraph-lakehouse-dev-439024108643/track-a/gold/thu/', is_external=false) AS SELECT account_id, count(*) n FROM silver_berka.trans GROUP BY 1` rồi `INSERT INTO track_a_gold.thu VALUES (0, 0)` | thành công |
| analyst | `aws s3 ls s3://fingraph-lakehouse-dev-439024108643/track-a/ --profile fg-analyst` | `AccessDenied`: không có đường đọc S3 vòng qua LF |
| client2 | `SELECT DISTINCT account_id FROM silver_berka.trans` | đúng 1 dòng: `2` |
| client2 | `SELECT * FROM silver_berka.client` | 1 dòng, `client_id = 2` |
| de | `DROP TABLE track_a_gold.thu` | thành công (analyst làm thì bị từ chối nếu bảng không do analyst tạo) |

> **CTAS của analyst phải ghi rõ `location`** dưới `track-a/gold/`. Workgroup đang
> `enforce_workgroup_configuration`, nên CTAS không có `location` sẽ ghi dữ liệu vào
> bucket kết quả Athena (`fingraph-athena-results-dev-.../fingraph-dev-analyst/tables/...`), và bucket đó
> bị lifecycle **xoá sau 7 ngày**.

#### Bucket riêng cho kết quả Athena (10-25)

**Triệu chứng:** query trên Athena console báo `No output location provided`. Console mặc định dùng
workgroup **`primary`**. Workgroup này có sẵn từ khi tạo account, chưa từng có output location. Các workgroup
do Terraform tạo đều có output location.

**Đã làm:**
- `modules/analytics/results_bucket.tf`: bucket `fingraph-athena-results-<env>-<account>` gồm chặn public,
  SSE-S3, `BucketOwnerEnforced`, chỉ nhận HTTPS, lifecycle xoá **toàn bộ** sau 7 ngày.
- Mỗi workgroup ghi vào một prefix trùng tên workgroup: `primary/`, `fingraph-dev/`,
  `fingraph-dev-data-engineer/`, `fingraph-dev-analyst/`, `fingraph-dev-customer-client-2/`.
  Mỗi role persona chỉ đọc/ghi được prefix của mình, riêng DE được thêm `fingraph-dev/`.
- Workgroup `primary` do **dev** quản lý (`manage_primary_workgroup = true`, khối `import` ở cuối
  `envs/dev/main.tf`). Cả account chỉ có một `primary`, nên prd để `false`.
- Group `developers` (bootstrap): thêm statement `AthenaKetQuaDev` cho bucket mới.
- Output `athena_output_location` giờ trỏ sang bucket mới. Chạy lại `.\scripts\gen-env.ps1` để cập nhật `.env`.

**Tách khỏi lakehouse vì sao:** `track-a/` đã đăng ký với Lake Formation. Để kết quả tạm nằm chung thì quyền
"ghi kết quả" dễ bị cấp rộng thành "ghi track-a". Prefix cũ `track-a/_athena_results/` để lifecycle tự dọn.

```powershell
. .\docs\iamssume.ps1
cd terraformootstrap; terraform plan; terraform apply; cd ..\envs\dev
# Plan mong doi: 1 import (primary), tao bucket + 5 resource cau hinh, sua output_location cua
# 4-5 workgroup, sua IAM policy persona. Khong xoa gi.
terraform plan; terraform apply
```

> **`terraform destroy` dev sẽ lỗi** ở `aws_athena_workgroup.primary`, vì AWS cấm xoá `primary`.
> Trước khi destroy: `terraform state rm 'module.analytics.aws_athena_workgroup.primary[0]'`.

**Thêm người:** sửa `data_engineer_users` / `analyst_users` trong `bootstrap/terraform.tfvars`, rồi apply bootstrap.
**Thêm khách hàng:** thêm một khoá vào `customers` trong `envs/dev/terraform.tfvars`, rồi apply dev.
**Thêm database silver mới:** thêm vào `pipeline_databases`, apply dev, rồi chạy lại `lf-lockdown.ps1`.

### Tạm tắt toàn bộ lịch chạy job (10-20), ĐÃ làm trên dev

**Hiện trạng trước khi tắt:** 8 lịch `src-corebank_*` (group `fingraph-dev-jobs`, `cron(0 18 * * ? *)`)
đang `ENABLED`. Lịch của 8 entry Berka vốn đã tắt.

**Đã làm:**
1. Trên AWS: chuyển 8 lịch sang `DISABLED` bằng `aws scheduler update-schedule`. Có hiệu lực ngay,
   giữ nguyên cấu hình lịch.
2. Repo ETL, PR #4 (`chore/disable-schedules`): `schedule.enabled: false` cho 8 entry `corebank_*`.
   Sau khi merge, CI config-sync ghi `job_config`, Lambda `schedule-sync` **xoá** 8 lịch. Đây là bước
   chính thức. Nếu chỉ làm bước 1, lần đổi cấu hình hoặc `resync` sau sẽ tạo lại lịch `ENABLED`.

**Không đụng** `schedules_enabled` ở `envs/dev/main.tf`: tắt nó thì Lambda chỉ bỏ qua, lịch đã có
trên EventBridge vẫn chạy.

**Bật lại:** đổi lại `schedule.enabled: true` trong 8 file YAML, merge. Lambda tạo lại lịch `ENABLED`.
Nếu PR #4 chưa merge mà muốn bật ngay: `update-schedule ... --state ENABLED` cho từng lịch.

```powershell
aws scheduler list-schedules --group-name fingraph-dev-jobs --profile fingraph `
  --query "Schedules[].[Name,State]" --output table    # sau PR #4: rong
```

### Core banking chạy trên AWS: Postgres public chỉ SSL trên máy nguồn (10-14), CHƯA apply

**Quyết định (10-14):** đưa nguồn đầu tiên (core banking = Berka + simulator) lên AWS và chạy
thông luồng sourcing → silver. Apply qua GitHub Actions, kèm toàn bộ phần tồn đọng ở các mục bên dưới
(orchestrator, Glue job theo profile, silver, gỡ cơ chế cũ).

**Mạng: chọn Postgres public, chỉ SSL.** Glue `src-shell` chạy NGOÀI VPC nên không có IP cố định,
và chỉ đọc được DB qua IP public.

| Phương án | Chi phí/tháng | Vì sao không chọn |
|---|---|---|
| Glue trong VPC + NAT Gateway | ~32 USD | Đắt so với ngân sách 80 USD |
| Glue trong VPC + VPC endpoint (Secrets Manager, Logs) + wheel trên S3 | ~15 USD | Nhiều việc, chỉ để phục vụ dev |
| **Postgres public, hostssl + scram, mật khẩu 48 hex tự sinh** | **0** (ngoài EC2) | **Chọn.** Rủi ro bị dò mật khẩu: đã giảm thiểu, xem bảng trong `docs/sourcing/README.md` mục 7.1 của repo ETL |

**Thay đổi (nhánh `feature/corebank-aws`):**

| File | Thay đổi |
|---|---|
| `modules/kafka/docker-compose.yml` | Service `corebank-db` (postgres:16.4, profile compose `corebank`): `ssl=on`, `hba_file` riêng, `password_encryption=scram-sha-256`, dữ liệu `/data/postgres/corebank` trên EBS rời |
| `modules/kafka/scripts/corebank-init.sh` | `pre`: đọc mật khẩu từ secret, chưa có thì sinh mới; tạo chứng chỉ tự ký; `pg_hba` chỉ `hostssl`. `post`: tạo role `etl_reader`, đặt mật khẩu, ghi 2 secret kèm **IP public hiện tại** |
| `modules/kafka/scripts/corebank-sim.sh` | Đọc SSM con trỏ release → tải `etl.zip` → `simulators.corebank.seed --if-empty` → `simulate --days 1` |
| `modules/kafka/user_data.sh.tftpl`, `main.tf` | Cài `jq`, `python3-pip`. Init chạy trước và sau `compose up` (cả trong `fingraph.service`). Timer `fingraph-corebank-sim` 17:00 UTC + 5 phút sau boot. User data **gzip** (13 KB → 5,4 KB, giới hạn 16 KB). IAM: Get/Put **đúng 2 secret**, đọc `_ops/etl/releases/*` và tham số release |
| `modules/network` | `postgres_public_cidrs` → rule 5432 vào SG máy nguồn (chỉ cổng này) |
| `modules/sourcing/variables.tf` | Profile `src-shell` thêm `psycopg2-binary==2.9.9` |
| `envs/dev/secrets.tf` | **Vỏ** secret `fingraph/src/corebank_pg`, `fingraph/sim/corebank_owner` (không có version: mật khẩu không vào state) |
| `envs/dev/terraform.tfvars` | `kafka_enabled = true` (máy nguồn ~12 USD/tháng spot), `corebank_enabled = true`, `postgres_public_cidrs = ["0.0.0.0/0"]` |
| `envs/dev/main.tf` | `schedules_enabled = true` (lịch của entry có `schedule.enabled`; hiện chỉ có 8 entry `corebank_*`) |

**Kiểm tra (trên máy, chưa đụng AWS):**
- `terraform fmt -check` sạch. `validate` dev và prd OK (prd: `corebank_enabled` mặc định false).
- Render user data bằng `templatefile` cho cả hai trạng thái bật/tắt corebank: `bash -n` OK.
- Dựng lại **đúng cấu hình Postgres** bằng Docker: kết nối không SSL bị từ chối ("no pg_hba.conf
  entry"), SSL + đúng mật khẩu vào được, sai mật khẩu bị từ chối. Postgres log ghi `SSL enabled (protocol=TLSv1.3)`
  cho kết nối của reader Glue.
- Chạy seed + simulator **từ `etl.zip` đã giải nén** (như máy nguồn làm) vào Postgres đó qua secret:
  tạo schema, nạp, `--if-empty` lần 2 tự bỏ qua; `etl_reader` có SELECT, không có INSERT.
- Repo ETL: pytest **353 passed**.

**Thứ tự chạy (quan trọng):**

```powershell
# 1. Role cho CI repo ETL — bootstrap KHONG qua CI, chay tren may (MFA)
. .\scripts\iam\assume.ps1
cd terraform\bootstrap; terraform plan; terraform apply
terraform output -raw etl_deployer_role_arn
#   -> repo ETL > Settings > Secrets and variables > Actions > Variables: AWS_DEPLOY_ROLE_ARN

# 2. Ha tang dev: merge PR feature/corebank-aws -> Actions > Terraform Apply > dev, go APPLY
#    DOC PLAN TRUOC. Mong doi:
#      tao : aws_instance.kafka[0] (+ attachment EBS), 2 secret corebank, rule SG 5432,
#            Glue job profile src-shell/slv-spark, SSM platform/*, schedule-sync, ...
#      xoa : Glue job theo entry, chuoi dispatcher/router cu (xem muc "Chi giu Berka" ben duoi)
#      KHONG duoc xoa: aws_dynamodb_table.*, aws_ebs_volume.data, bucket -> co thi DUNG LAI
#
# 3. Repo ETL: merge PR -> CI deploy dev (hoac Actions > CI > Run workflow, deploy = true)
#    -> SSM /fingraph/dev/etl/release = <sha>; config-sync ghi 8 entry corebank (+ silver);
#       schedule-sync tao 8 lich src-corebank_* (18:00 UTC)
#
# 4. Seed core banking ngay (khong doi timer 17:00 UTC): ~5-10 phut, nap Berka tu CTU
aws ssm send-command --instance-ids <id> --document-name AWS-RunShellScript `
  --parameters 'commands=["systemctl start fingraph-corebank-sim.service"]' --profile fingraph
aws ssm start-session --target <id> --profile fingraph   # roi: journalctl -u fingraph-corebank-sim -f
aws secretsmanager get-secret-value --secret-id fingraph/src/corebank_pg --profile fingraph `
  --query SecretString --output text      # phai co host = IP public, sslmode = require

# 5. Chay thu luong (repo ETL): validate -> chay that, chain sang silver
aws lambda invoke --function-name fingraph-dev-trigger --cli-binary-format raw-in-base64-out `
  --payload '{\"job_id\":\"src.corebank_district\",\"action\":\"validate\"}' out.json
aws lambda invoke --function-name fingraph-dev-trigger --cli-binary-format raw-in-base64-out `
  --cli-read-timeout 900 --payload '{\"job_id\":\"src.corebank_trans\",\"wait_seconds\":840}' out.json
# Athena: SELECT count(*) FROM silver_corebank.trans   (8 bang trong database silver_corebank)
```

**Chi phí thêm:** EC2 t3.medium spot ~12 USD/tháng (máy vốn đã tắt). Glue: 8 job Python Shell
(0,0625 DPU) cộng 8 job Spark G.1X ×2 mỗi ngày, khoảng 3–5 USD/tháng. Secrets Manager 2 × 0,4 USD.

**Tắt khi không dùng:** `kafka_enabled = false` → apply. Dữ liệu Postgres còn nguyên trên EBS
rời. Lịch 18:00 UTC khi đó sẽ FAILED (không kết nối được), nên tắt kèm `schedule.enabled` của
8 entry ở repo ETL.

### 7 nguồn ngân hàng giả lập + stack nguồn chạy local (10-13), KHÔNG đụng AWS

**Làm gì (repo ETL):** thêm nguồn core banking (Postgres), cho vay Home Credit (Postgres), IBM AML
(Kafka + file), PaySim (file EOD), thẻ kiểu Sparkov (Kafka), OpenSanctions (HTTP), tỷ giá VCB và
CNB. Tổng 37 entry. Kèm simulator cho từng nguồn (`simulators/`) và stack local (`local/`).
Framework: entry JDBC khai nguyên câu SQL (`jdbc.query`), reader `httpfile`, đọc file theo luồng,
writer cuộn file và CDC5 ghi mới trước, xoá cũ sau. Chi tiết ở `docs/sourcing/` của repo ETL.

| Bước | Trạng thái |
|---|---|
| Stack local `docker compose -f local/docker-compose.yml up -d` (Postgres 5433/5434, Redpanda 19092, Console 8088, moto 5050) | ✅ chạy trên máy |
| `python -m local.bootstrap` (bucket, bảng job_log, 3 secret, 2 topic, trên moto) | ✅ |
| Seed và chạy simulator, chạy cả 37 entry bằng `python -m local.run_entry <job>` | ✅ 13-10 |
| Silver chạy local: `pip install pyspark==3.5.4` vào `.venv`, `JAVA_HOME = jdk-21`, winutils có sẵn (`HADOOP_HOME`). Iceberg tải về `~/.ivy2` lần đầu | ✅ 13-10. pytest 353 pass, kể cả test Spark |
| Thông luồng core banking nguồn → silver: `python -m local.run_flow corebank` (bảng Iceberg ở `data/local_warehouse/`) | ✅ 13-10 |
| Profile Glue **`src-vpc`** (Glue Connection vào private subnet; thư viện psycopg2-binary, confluent-kafka, PyMySQL) | ⬜ chưa làm. Entry `corebank_*`, `lending_*` (JDBC), `aml_transfers`, `cards_authorizations` đang `enabled: false` |
| VPC endpoint DynamoDB (Gateway, miễn phí) + Secrets Manager (Interface, ~7–8 USD/tháng) cho Glue trong VPC | ⬜ chưa làm. Cần quyết định chi phí |
| 2 container Postgres trên EC2 Redpanda (`modules/kafka/docker-compose.yml`) | ⬜ chưa làm |
| Secret `fingraph/src/corebank_pg`, `fingraph/src/lending_pg` (mật khẩu thật, tạo tay) | ⬜ chưa làm |

**Chạy lại (repo ETL):**

```powershell
docker compose -f local/docker-compose.yml up -d
.\.venv\Scripts\python.exe -m pip install -r requirements-dev.txt -r simulators\requirements.txt
.\.venv\Scripts\python.exe -m local.bootstrap               # moto mat du lieu khi restart -> chay lai
python -m simulators.corebank.seed --limit-accounts 300 --sanction-hits 3
python -m simulators.corebank.simulate --days 30
python -m local.run_entry corebank_trans
$env:JAVA_HOME = "C:\Program Files\Java\jdk-21"; python -m local.run_flow corebank   # nguon -> silver
docker compose -f local/docker-compose.yml down             # them -v de xoa ca du lieu Postgres/Redpanda
```

### Chỉ giữ Berka, gỡ hẳn cơ chế cũ (10-12), bước 4/4, CHƯA apply

**Quyết định:**
1. Chuyển hẳn sang domain banking: bỏ **mọi nguồn tài chính**.
2. Gỡ cơ chế cũ **ngay**, không đợi chạy thử bước 3. Đổi lại, Berka sẽ chạy lần đầu trên
   job profile, và trên dev không còn đường cũ để lùi về. Chấp nhận được, vì dev không có
   lịch nào bật và chưa có dữ liệu Berka.

**Repo ETL (`4d70a79`):**
- Bỏ 59 entry sourcing, 5 entry silver cùng DDL, `postman/`, `producers/check_sources.py`,
  `jobs/glue/rt_ohlc_1min.py`. Còn 8 entry `berka_*`.
- Bỏ `sourcing/lambda_dispatcher.py`, `silver/lambda_router.py` và hai `glue_entrypoint.py`.
  `parse_manifest_key` chuyển sang `silver/manifest.py`.
- `deploy.py` upload thêm `jobs/glue/*.py` vào `_ops/glue-scripts/`.
- pytest: 306 passed, 1 skipped.

**Repo hạ tầng:**

| Gỡ | Thay bằng |
|---|---|
| `modules/sourcing`: Glue job theo entry, zip `sourcing.zip`, `glue_entrypoint`, chuỗi dispatcher (Scheduler, 4 SQS, Lambda, Pipes, SFN `src-runner`) + 4 role | Glue job `src-shell` + Lambda trigger/SFN `job-runner` (module orchestrator) |
| `modules/silver`: Glue job theo entry, zip `silver.zip`, chuỗi S3 manifest → SQS → router → SQS → Pipes → SFN `slv-runner` + 3 role | `slv-spark` + event `Job Run Succeeded` → Lambda trigger |
| Item `job_config` do Terraform seed | `removed { destroy = false }`: **item còn nguyên**, config-sync của CI repo ETL quản lý tiếp |
| `aws_s3_object` DDL silver, script `glue_jobs` | `removed { destroy = false }`: **object còn nguyên**, CI repo ETL ghi đè |
| Zip Lambda trigger/schedule-sync dựng từ `etl/` | Zip **giữ chỗ** trong module (báo "chưa deploy code ETL"). `ignore_changes` giữ code thật do CI repo ETL ghi |
| `etl.ref`, `scripts/sync-etl.ps1`, `etl-deploy.yml`, bước checkout repo ETL trong plan/apply, `local.etl_dir`, `terraform_data.etl_checkout` | — (repo này không còn đọc repo ETL) |
| Role `etl-deployer`: quyền cập nhật `slv-router` | Thêm quyền ghi `_ops/glue-scripts/*` |

**Kiểm tra:**
- Gỡ junction `etl/` bằng `cmd /c rmdir` (số file của repo ETL trước và sau đều là 10.595).
- Sau đó `terraform validate` bootstrap, dev, prd đều **OK khi không có `etl/`**. `fmt -check` sạch.
- **Chưa plan/apply.**

**Plan dev mong đợi (apply bằng tay qua *Terraform Apply*):**
- **Được xoá:** mọi `module.sourcing.aws_glue_job.source[*]` và `module.silver.aws_glue_job.entry[*]`.
  Cùng với đó là `aws_s3_object.framework/entrypoint` của cả hai module, `terraform_data.unique_entry_names`,
  `terraform_data.etl_checkout`, toàn bộ SQS, Pipes, SFN `*-src-runner`/`*-slv-runner`,
  Lambda `*-src-dispatcher`/`*-slv-router`, các role tương ứng, và rule `*-slv-manifest-created`.
- **Không được xoá:** `aws_dynamodb_table.*` (job_config, job_log chứa checkpoint), item
  `job_config`, `aws_s3_object.scripts`/`ddl`, bucket. Có bất kỳ dòng nào trong số này thì dừng lại, đừng apply.

**Thứ tự chạy:**

```powershell
. .\scripts\iam\assume.ps1
cd terraform\bootstrap; terraform apply; terraform output -raw etl_deployer_role_arn
#   -> repo ETL: Settings > Secrets and variables > Actions > Variables > AWS_DEPLOY_ROLE_ARN
# Actions > Terraform Apply (dev)        — doc plan theo danh sach tren
# Repo ETL: Actions > CI > Run workflow (deploy = true)
# Lambda fingraph-dev-trigger: orchestrator/events/01_src_validate.json, roi 05_src_all_berka.json
```

Sau đó xoá secret `ETL_DEPLOY_KEY` (repo này) và deploy key ở repo ETL, vì không còn dùng.

### Glue job dùng chung theo profile + repo ETL tự deploy (10-12), bước 1–2/4, CHƯA apply

**Vì sao:** mỗi entry sinh một Glue job (58 sourcing + 5 silver). Repo hạ tầng phải đọc
code và YAML của repo ETL để zip code, sinh job, seed config, cấp IAM, tạo lịch. Thêm một
nguồn là một lần `terraform apply`. Số liệu thật: 58 entry đang bật **đều là Python Shell,
chỉ có 3 nhóm thư viện**. Glue job chỉ là cái khuôn, vì tham số của từng lần chạy (đã có
sẵn trong orchestrator) quyết định chạy entry nào.

**Kiến trúc đích (Platform / Tenant):**

| Repo hạ tầng (nền tảng, hiếm khi đổi) | Repo ETL (code + cấu hình, tự deploy) |
|---|---|
| Glue job theo profile: `fingraph-dev-src-shell` (Python Shell + PyMySQL, `max_concurrent_runs` 50), `fingraph-dev-slv-spark` | `deploy/glue_bootstrap.py`: tải `etl.zip` theo `--ETL_RELEASE`, gọi `sourcing.main` / `silver.main` |
| SSM `/fingraph/dev/platform/*` (hợp đồng) + `/fingraph/dev/etl/release` (con trỏ, CI ETL ghi) | `deploy/deploy.py`: upload zip/bootstrap/DDL → update 3 Lambda → con trỏ → config-sync |
| SFN: lease theo entry (khoá `LOCK` trên `job_log`) + `Timeout` theo entry; vẫn nhận input cũ | `orchestrator`: chọn job theo `runtime.profile`, ghim `--ETL_RELEASE`, gửi lease/timeout |
| Lambda `schedule-sync` nghe stream bảng `job_config` (ESM bật theo `use_orchestrator_schedules`) | `orchestrator/schedule_sync.py`: tạo/sửa/xoá lịch, `{"action":"resync"}` |
| Lambda trigger, schedule-sync, silver router: `ignore_changes` code | CI `deploy-dev` dùng OIDC role, không còn dispatch token |
| IAM Glue: `secret:fingraph/src/*` (theo tiền tố) | `config.py`: chặn secret ngoài `fingraph/src/`; 16 entry đổi tiền tố |
| `bootstrap/etl_deployer.tf`: role `fingraph-etl-deployer` | — |

**Bốn bước chuyển đổi.** Đã làm bước 1 và 2 (trong code). Bước 3 và 4 cần apply/chạy thật.

1. Hạ tầng thêm job profile, SSM, schedule-sync, role. Chưa gỡ gì: job theo entry vẫn chạy song song.
2. Repo ETL: bootstrap, build, config-sync, orchestrator theo profile, CI deploy.
3. Chạy thử trên dev: `01_src_validate` phải ra `glue_job = fingraph-dev-src-shell`. Chạy song song
   `berka_order` và `binance_ticker_24hr` trên cùng job. Chạy hai lần cùng một entry thì lần 2 `LOCKED`.
4. Gỡ: job theo entry (apply tay, có destroy), item Terraform seed (`removed { destroy = false }`),
   `etl.ref`, `etl-deploy.yml`, checkout ETL trong CI, deploy key, chuỗi dispatcher cũ.

**Kiểm tra (trên máy):**
- `pytest` repo ETL: **349 passed** (thêm 42 test: bootstrap, build zip tất định và import được
  handler, config-sync tạo/sửa/giữ/tắt và so theo ngữ nghĩa, deploy đầu-cuối với moto,
  profile/release/lease, schedule-sync).
- `terraform validate`: bootstrap, dev, prd đều OK. `fmt -check` sạch.
- State machine: đã duyệt tay mọi `Next`/`Catch`/`Default`, không có trạng thái treo.
- **Chưa plan/apply.** Chưa kiểm chứng trên AWS rằng `Timeout` theo lần chạy và
  `--extra-py-files` truyền cho Spark hoạt động như mô tả.

**Thứ tự apply (quan trọng):**

```powershell
# 1. Role cho repo ETL — chay tren may (bootstrap khong qua CI)
. .\scripts\iam\assume.ps1
cd terraform\bootstrap; terraform apply          # them role fingraph-etl-deployer
terraform output -raw etl_deployer_role_arn     # -> repo ETL: Variables > AWS_DEPLOY_ROLE_ARN

# 2. Ha tang dev: Actions > Terraform Apply (dev). Plan mong doi: CHI them/sua, KHONG xoa
#    (them: 2 Glue job profile, 7 SSM parameter, schedule-sync + role + ESM tat, secret
#     fingraph/src/berka_ctu; sua: stream bang config, handler + IAM Lambda, SFN, IAM Glue)

# 3. Repo ETL: Actions > CI > Run workflow (deploy = true) tren main
#    -> SSM /fingraph/dev/etl/release = <sha>, 3 Lambda co code moi, job_config dong bo
```

`INFRA_DISPATCH_TOKEN` **không cần tạo nữa**. `ETL_DEPLOY_KEY` vẫn cần tới bước 4, vì
Terraform còn đọc repo ETL để giữ các job theo entry.

### Nguồn Berka + deploy ETL tự động lên dev (10-11), CHƯA apply

**Làm gì:**

| | Repo ETL (`92b4bc3`, đã push `main`) | Repo này |
|---|---|---|
| Nguồn | 8 entry `sourcing_etl/sources/berka/` (MariaDB CTU, `driver: mysql`): 7 bảng CDC5, `trans` CDC1 theo `trans_id`. Phân tích: `docs/sources/berka.md` | `envs/dev/secrets.tf`: secret `fingraph/berka_ctu` (tài khoản **guest công khai** của CTU, `recovery_window_in_days = 0`) |
| Reader JDBC | Bọc định danh theo driver (backtick cho MySQL, vì `order` là từ khoá). `SSDictCursor` (cursor mặc định tải cả bảng vào RAM). `Decimal` thành chuỗi | — |
| CI/CD | `tests.yml` đổi thành `ci.yml`: push `main` → test → gửi `repository_dispatch etl-released {sha}` sang đây | `etl-deploy.yml`: checkout ETL đúng `sha` → plan dev → **dừng nếu có delete** → apply → commit `etl.ref` lên `main` |

**Kiểm tra:**
- Reader thật trên server CTU (từ máy, dry): `order` 6.471 dòng trong 3,2 giây, `amount = '2452.0'`.
  `trans` 2 lô = 10.000 dòng trong 4,1 giây, RAM đỉnh 8,4 MB, mốc `15728`.
- `pytest` repo ETL: **307 passed**. `terraform validate` (dev) OK. Hai workflow parse OK.
- **Chưa plan/apply. Chưa thử chạy Glue thật với server CTU từ AWS.**

**Secret GitHub cần tạo (một lần):**

| Secret | Ở repo | Giá trị | Dùng cho |
|---|---|---|---|
| `ETL_DEPLOY_KEY` | **repo này** | Khoá SSH riêng. Khoá công khai gắn ở repo ETL > Deploy keys, **không** cho ghi | `terraform-plan`, `terraform-apply`, `etl-deploy` checkout code ETL |
| `INFRA_DISPATCH_TOKEN` | **repo ETL** | Fine-grained PAT: *Only select repositories* = `lakehouse_ontology_project`, *Repository permissions* > **Contents: Read and write**, hết hạn 90 ngày | `ci.yml` gửi `etl-released` |

```powershell
# Deploy key (xem muc "Tach repo" ben duoi). PAT: github.com > Settings > Developer settings
#   > Fine-grained tokens > Generate. Dan vao repo ETL > Settings > Secrets > Actions.
# Thu dispatch bang tay, khong can doi repo ETL push:
#   repo nay > Actions > ETL Deploy (dev) > Run workflow > sha = 92b4bc3
```

**Plan mong đợi lần deploy đầu (dev):** thêm 8 `aws_glue_job.source["berka_*"]`, 8 item
`job_config`, 2 resource secret, cùng các resource đã ghi ở mục "Tách repo". Policy
`sourcing` có lại statement `DocBiMat`, nhưng **chỉ** cho `fingraph/berka_ctu-??????`.
**Lưu ý:** nếu lần apply tắt Kafka (10-02) chưa xong thì plan vẫn còn destroy
`aws_instance.kafka[0]`, và `etl-deploy` sẽ **dừng**. Khi đó chạy *Terraform Apply* bằng tay
một lần cho xong phần Kafka, rồi deploy tự động sẽ chạy bình thường.

**Chạy lần đầu sau apply:**

```json
{"job_ids": ["src.berka_district", "src.berka_account", "src.berka_client", "src.berka_disp",
             "src.berka_card", "src.berka_loan", "src.berka_order", "src.berka_trans"],
 "chain": false, "wait_seconds": 840}
```

### Tách repo: hạ tầng ở đây, code ETL sang `banking_lakehouse_etl-` (10-10), CHƯA commit

**Vì sao:** code ETL đổi hằng ngày, hạ tầng đổi hiếm. Gộp chung một repo thì mỗi lần sửa
YAML là một lần plan cả hạ tầng, và không có chỗ nào ghi "môi trường dev đang chạy code
phiên bản nào". Sau khi tách, repo này ghi phiên bản đó trong một file duy nhất: `etl.ref`.

| | Repo này `lakehouse_ontology_project` | Repo ETL `banking_lakehouse_etl-` (private) |
|---|---|---|
| Giữ / nhận | `terraform/`, `docs/` (SETUP-LOG, IAM), workflow plan/apply, `Makefile`, `gen-env.ps1`, `console.ps1` | `sourcing/`, `sourcing_etl/`, `silver/`, `silver_etl/`, `orchestrator/`, `jobs/glue/`, `producers/`, `tests/`, `postman/`, `run-source.ps1`, `gen_postman.py`, `docs/SOURCING-ARCHITECTURE.md`, `docs/SILVER-ARCHITECTURE.md` |
| Mới | `etl.ref`, `scripts/sync-etl.ps1`, `.gitignore` bỏ `/etl` | `.github/workflows/tests.yml`, `.gitignore`, `README.md` (có bảng "hợp đồng" các đường dẫn Terraform đọc) |

Chép bằng `git archive HEAD` (commit `80b3b16`): 148 file, **giống từng byte** (khác duy nhất
là ký tự xuống dòng, blob hash trùng). Ở repo này `git rm` 150 file, gồm cả
`hs_err_pid27404.log` là JVM crash dump bị commit nhầm. **Không giữ lịch sử git** của các
file đã chuyển: muốn xem lịch sử thì xem repo này trước commit tách.

**Terraform đổi theo:**
- `envs/dev`, `envs/prd`: thêm `local.etl_dir` (mặc định `<repo>/etl`, ghi đè bằng `var.etl_dir`).
  Mọi đường dẫn code ETL (dev 13, prd 4) đi qua biến này.
- `terraform_data.etl_checkout` có precondition yêu cầu `etl/sourcing/__init__.py` tồn tại.
  **Lý do:** thư mục ETL thiếu thì `fileset()` trả tập rỗng mà không báo lỗi (đã thử bằng
  `terraform console`), và plan sẽ đề xuất **xoá mọi Glue job**.
- **Phân quyền secret (module sourcing):** bỏ wildcard `secret:fingraph/*`. Glue chỉ được
  `GetSecretValue` trên đúng các secret mà entry **đang bật** khai trong `api.secret_name` /
  `jdbc.secret_name`, ARN dạng `secret:<tên>-??????`. Tên phải bắt đầu bằng `fingraph/`
  (`terraform_data.secret_scope`). Hiện **không entry đang bật nào dùng secret** (7 entry
  Alpha Vantage và `pg_instruments` đều tắt), nên sau apply Glue không đọc được secret nào.
  Khi bật Berka, secret `fingraph/core_banking` tự được cấp quyền. **Không dùng** secret
  master `rds!db-…` do RDS tự sinh: nó nằm ngoài tiền tố nên plan bị chặn. Tạo user Postgres
  chỉ-đọc riêng cùng secret riêng.

**CI đổi theo:** `terraform-plan.yml` và `terraform-apply.yml` đọc `etl.ref`, checkout repo ETL
vào `etl/` bằng deploy key, rồi ghi SHA vào Summary. Plan chạy khi đổi `terraform/**` hoặc `etl.ref`.
`sourcing-tests.yml` chuyển sang repo ETL thành `tests.yml`, không lọc theo đường dẫn.

**Kiểm tra (trên máy, chưa có AWS):**
- Từ repo ETL: `pytest` cho **304 passed** (5 phút 6 giây, có test Spark thật).
- Repo này với `etl/` là junction sang repo ETL: `terraform fmt -check` và `validate` OK cho dev và prd.
- `terraform console` qua junction: 59 entry, 13 file framework, 5 entry silver, 3 script Glue.
  Biểu thức `secret_names`: gộp trùng và sắp xếp đúng, danh sách rỗng thì không sinh statement,
  `rds!db-x` bị precondition chặn.
- **Chưa chạy được `terraform plan`** (máy không có credential), **chưa commit/push** cả hai repo.

**Làm một lần để CI chạy được:**

```powershell
# 1. Repo ETL: commit + push code
cd ..\banking_lakehouse_etl
git add -A; git commit -m "Tach code ETL tu lakehouse_ontology_project@80b3b16"; git push origin main
git rev-parse HEAD                      # -> dan SHA nay vao etl.ref cua repo ha tang

# 2. Deploy key CHI DOC cho CI repo ha tang
ssh-keygen -t ed25519 -C "lakehouse-infra-ci read-only" -f $env:TEMP\etl_deploy_key -N '""'
#    etl_deploy_key.pub -> repo ETL: Settings > Deploy keys > Add (KHONG tick "Allow write access")
#    etl_deploy_key     -> repo nay: Settings > Secrets and variables > Actions > New secret ETL_DEPLOY_KEY
Remove-Item $env:TEMP\etl_deploy_key, $env:TEMP\etl_deploy_key.pub   # xoa ban tren may sau khi dan

# 3. Repo nay: etl.ref = SHA o buoc 1, commit, mo PR -> doc plan
.\scripts\sync-etl.ps1                  # etl/ = dung etl.ref, plan tren may khop CI
```

**Plan mong đợi ở lần đầu (dev):** khoảng 2 add (`terraform_data.etl_checkout`,
`module.sourcing.terraform_data.secret_scope`). Update tại chỗ gồm
`module.sourcing.aws_iam_role_policy.sourcing` (bỏ statement `DocBiMat`) và các
`aws_s3_object` (script, zip, DDL) chỉ vì **thuộc tính `source` đổi đường dẫn** sang `…/etl/…`
(etag không đổi, nội dung không đổi). **Không được có destroy nào.** Thấy destroy Glue job
hay item `job_config` nghĩa là checkout ETL sai: dừng lại, đừng apply.

**Sửa code ETL từ nay:** sửa ở repo ETL → PR → test xanh → merge → PR ở repo này đổi
`etl.ref` → đọc plan → merge → Apply. Rollback là đặt `etl.ref` về SHA cũ rồi apply.

### Tắt máy Kafka để giảm chi phí (10-02), CHƯA apply

**Vì sao:** sau khoảng 6,5 ngày hoá đơn là ~5 USD. Ước tính theo cấu hình (chưa đối chiếu
Cost Explorer) thì khoảng 95% đến từ máy Kafka nằm chờ 24/7: EC2 spot ~0,4 USD/ngày, IPv4
công cộng 0,12 USD/ngày, EBS 70 GB. Glue thì chưa tới 0,05 USD. Phần streaming chưa làm tới.

**Làm gì:** thêm công tắc `kafka_enabled` (đặt `false` trong `envs/dev/terraform.tfvars`).

| Khi `kafka_enabled = false` | |
|---|---|
| Bị xoá | `aws_instance.kafka`, kéo theo IPv4 công cộng. `aws_volume_attachment.data` |
| **Vẫn giữ** | Ổ EBS dữ liệu 50 GB (`prevent_destroy`, **vẫn tính ~4,8 USD/tháng**), IAM role, instance profile, security group |
| Đổi theo | Không truyền `--KAFKA_BOOTSTRAP` cho Glue job sourcing. Bỏ alarm Kafka của module `ops`. Entry `kafka_trades` chuyển sang `enabled: false` nên Glue job của nó bị xoá |
| Chặn | `enable_streaming = true` khi Kafka tắt sẽ bị validation của biến báo lỗi |
| Output | `kafka_bootstrap_servers`, `kafka_instance_id`, `kafka_public_ip`, `kafka_ssm_session` = null |

Có thêm khối `moved` từ `aws_instance.kafka` sang `aws_instance.kafka[0]`, để lần apply có
Kafka bật không xoá rồi tạo lại máy.

**Plan mong đợi (dev):** destroy `module.kafka.aws_instance.kafka[0]`,
`module.kafka.aws_volume_attachment.data[0]`, `module.ops.aws_cloudwatch_metric_alarm.kafka_status[0]`,
`module.sourcing.aws_glue_job.source["kafka_trades"]`. Update tại chỗ: 50 Glue job sourcing (bỏ
`--KAFKA_BOOTSTRAP`) và item `kafka_trades` trong `job_config`. **Không được có** dòng destroy
`aws_ebs_volume.data`.

**Kiểm tra:** `terraform validate` OK cho dev và prd. `pytest tests/sourcing tests/orchestrator`
cho 252 passed.

**Bật lại:**

```powershell
# terraform/envs/dev/terraform.tfvars: kafka_enabled = true
# sourcing_etl/sources/kafka_trades.yml: enabled: true
# PR -> merge -> Actions > Terraform Apply (dev)
.\scripts\gen-env.ps1      # IP rieng cua may moi khac may cu
```

**Lần apply đầu (10-02) lỗi ở bước tháo ổ** (xem mục 6). Gỡ attachment cũ khỏi state
(chỉ sửa state, không gọi API EC2), rồi chạy lại Apply trên CI:

```powershell
. .\scripts\iam\assume.ps1
cd terraform\envs\dev
terraform init -input=false
terraform state rm 'module.kafka.aws_volume_attachment.data[0]'
# -> Actions > Terraform Apply (dev): destroy aws_instance.kafka[0] (+ alarm, Glue kafka_trades
#    neu lan truoc chua kip xoa). KHONG duoc co destroy aws_ebs_volume.data
aws ec2 describe-volumes --volume-ids vol-0614bbf05b095af9e --query "Volumes[0].State"   # sau apply: "available"
```

**Muốn bỏ luôn ~4,8 USD/tháng của ổ EBS:** xoá `prevent_destroy` trong `modules/kafka/main.tf`
rồi giảm `data_volume_gb` hoặc gỡ ổ. Làm vậy là **mất dữ liệu Redpanda**, nên chỉ làm khi chắc
chắn không còn gì cần giữ.

### Chạy thử một luồng sourcing end-to-end (09-27)

**Làm gì.** Thêm `scripts/run-source.ps1` để chạy một job sourcing từ nguồn tới
S3 raw và `job_log`, mặc định là `binance_ticker_price` (không cần khoá, khoảng 3.700 bản ghi).
Glue job **không cần tạo tay**, vì module `terraform/modules/sourcing` đã sinh
`fingraph-<env>-src-<ten>` cho mọi entry `enabled: true`.

| Chế độ | Làm gì | Cần AWS |
|---|---|---|
| `-Mode dry` | Gọi reader trực tiếp, đếm bản ghi, in mẫu | không |
| `-Mode local` | `python -m sourcing.main` trên máy, ghi S3 + DynamoDB thật | có |
| `-Mode glue` (mặc định) | `glue start-job-run`, chờ xong, liệt kê file S3 mới, in bản ghi `RUN#` | có |

**Cách chạy lại:**

```powershell
.\scripts\run-source.ps1 -Mode dry                  # kiem YAML, khong can credential
. .\scripts\iam\assume.ps1                             # nhap MFA
.\scripts\run-source.ps1                            # binance_ticker_price tren Glue
.\scripts\run-source.ps1 -Job binance_depth -Mode local
```

**Lưu ý.** Không dùng `sourcing.main --dry-run` để kiểm tra offline: runner
vẫn ghi bản ghi `RUN#` vào DynamoDB kể cả khi dry-run. Lần chạy đầu (09-27) FAILED với `ModuleNotFoundError`, xem mục 6. Kết quả sau khi sửa, **09-28, lần đầu chạy thành công trên Glue**: `fdic_institutions`, `JobRunId jr_c3356e26...`, mất khoảng 2 phút, SUCCEEDED. Ghi được 28 file NDJSON.gz vào `landing/fdic/institutions/ingest_date=2026-09-28/`, mỗi file khoảng 290 KB, tổng khoảng 8 MB, chứa 27.834 ngân hàng × 95 cột. `job_log` ghi `status=SUCCESS`, `files=28`, `records=28` (đếm theo response). Đã tải một file về kiểm tra: envelope `meta.total=27834` còn nguyên, `_request` không chứa secret. `ssi_*` thì FAILED vì WAF chặn IP AWS, xem mục 6.

---

## 5. Cách chạy lại các bước đã xong

### Nạp credential (làm trước mọi lệnh terraform)

```powershell
cd D:\hust_materials\Do_an_Trinh_hai_nam\Hai_nam_graduation_project
. .\scripts\iam\assume.ps1
```

### Tạo lại role `TerraformAdmin`

```powershell
aws iam create-role --role-name TerraformAdmin `
  --assume-role-policy-document file://docs/iam/terraform-admin-trust.json `
  --max-session-duration 3600 --profile fingraph-base

aws iam attach-role-policy --role-name TerraformAdmin `
  --policy-arn arn:aws:iam::aws:policy/AdministratorAccess --profile fingraph-base
```

### Profile `fingraph` trong `C:\Users\THINKPAD\.aws\config`

```ini
[profile fingraph]
role_arn         = arn:aws:iam::439024108643:role/TerraformAdmin
source_profile   = fingraph-base
mfa_serial       = arn:aws:iam::439024108643:mfa/thinkpad
region           = ap-southeast-1
duration_seconds = 3600
```

### Kiểm tra code trước khi commit

```powershell
terraform fmt -recursive
cd terraform\envs\dev ; terraform validate
```

Test sourcing (lần đầu cài thư viện test vào venv):

```powershell
.\.venv\Scripts\python.exe -m pip install -r requirements-dev.txt
.\.venv\Scripts\python.exe -m pytest -q                       # toan bo
.\.venv\Scripts\python.exe -m pytest tests/sourcing/test_config.py -q   # chi kiem entry YAML
```

Thêm entry YAML mới thì chạy ít nhất `test_config.py` — nó nạp mọi entry thật
và chặn: sai schema, trùng tên file, `name` lệch tên file, khoá bí mật nằm
trong YAML, lịch mà dispatcher không hiểu.

### Đăng nhập AWS Console

Tài khoản **không có alias**, nên link là:

```
https://439024108643.signin.aws.amazon.com/console
```

Ô đầu tiên hỏi **Account ID hoặc alias** — KHÔNG phải username.

| Trường | Giá trị |
|---|---|
| Account ID | `439024108643` |
| IAM user name | `namth` |
| Password | mật khẩu khởi tạo lúc tạo user (22/09) |
| MFA | mã từ app `thinkpad` |

Đặt lại mật khẩu nếu mất:

```powershell
aws iam update-login-profile --user-name namth `
  --password 'MatKhauMoi123!' --no-password-reset-required --profile fingraph
```

### Switch role trong Console

Đăng nhập xong, `namth` **gần như không thấy gì** — S3 báo
`You don't have permissions to list buckets`, IAM và EC2 cũng vậy.

**Đây không phải lỗi.** Đó là kết quả có chủ ý của bước gỡ
`AdministratorAccess`: user chỉ còn `IAMUserChangePassword` và
`AssumeTerraformAdmin`. Quyền thật nằm trong role.

Góc trên phải → tên bạn → **Switch role**:

| Trường | Giá trị |
|---|---|
| Account | `439024108643` |
| Role | `TerraformAdmin` |
| Display name | `FinGraph Admin` |

Hoặc dùng link trực tiếp:

```
https://signin.aws.amazon.com/switchrole?account=439024108643&roleName=TerraformAdmin&displayName=FinGraph%20Admin
```

> **Switch role bị từ chối sau một thời gian ngồi lâu?** Trust policy yêu cầu
> `MultiFactorAuthAge < 3600`. Đăng nhập quá 1 tiếng là điều kiện này hết
> hiệu lực — đăng xuất, đăng nhập lại có nhập MFA.

---

## 5b. Nguyên tắc phân quyền cho các giai đoạn sau

Nguyên tắc xuyên suốt: **không gắn quyền vào danh tính lâu dài, gắn vào role
và bắt assume**. Danh tính lâu dài (user, access key) chỉ giữ đúng một quyền:
`sts:AssumeRole`.

Dự án có bốn nhóm chủ thể, mỗi nhóm cấp quyền một kiểu:

| Chủ thể | Danh tính | Cách cấp quyền | Trạng thái |
|---|---|---|---|
| Bạn — thao tác hằng ngày | `namth` → assume role | Role + MFA, session 1 giờ | ✅ `TerraformAdmin` |
| CI/CD | OIDC, **không có access key** | Role, trust ghim đúng repo `trinhnam1537/lakehouse_ontology_project` | ⬜ bootstrap tạo |
| Dịch vụ AWS (Glue, EC2, ECS) | Service role | Inline policy least-privilege, giới hạn theo ARN cụ thể | ✅ đã viết trong module |
| Người đọc dữ liệu | Role riêng | Lake Formation: quyền theo bảng / cột / dòng | ⬜ tuần 9 |

### Group `fingraph-developers` (09-28)

**Vì sao:** `namth` không thấy Glue job nào trên Console. Đây là đúng thiết kế, vì user chỉ có
quyền assume `TerraformAdmin`. Nhưng dùng quyền admin chỉ để xem log là thừa quyền.

**Thiết kế:** `TerraformAdmin` giữ nguyên, chỉ dùng khi `terraform apply`. Thêm **một group**
gắn thẳng policy `fingraph-developers` (`terraform/bootstrap/developers.tf`):

| Nhóm quyền | Phạm vi |
|---|---|
| Xem | Glue job/run/catalog, Step Functions, Lambda, Scheduler, SQS, CloudWatch Logs của dự án, DynamoDB `fingraph-*`, S3 lakehouse mọi env, Athena |
| Chạy / ghi | **Chỉ env trong `developer_write_envs` (mặc định `dev`)**: `glue:StartJobRun`, `states:StartExecution`, ghi `landing/` và `_athena_results/`, ghi `job_log` (cho `-Mode local`) |
| Secret | Chỉ `fingraph/alphavantage`. **Không** có `fingraph/rds/*` |
| Không có | Sửa IAM, tạo hay xoá tài nguyên, ghi vào prd |
| MFA | Statement `DenyKhongMFA` chặn **mọi thứ** khi phiên không có MFA, trừ việc tự bật MFA, `GetSessionToken` và `AssumeRole` |

**Thêm người:** thêm tên vào `developer_users` trong `terraform/bootstrap/terraform.tfvars`, rồi apply.

**Chạy lại:**

```powershell
. .\docs\iamssume.ps1
cd terraformootstrap; terraform plan    # 09-28: 4 to add, 0 change, 0 destroy
terraform apply
```

**Dùng CLI bằng quyền group** (không qua role): phải lấy session token có MFA, vì access key
dài hạn bị `DenyKhongMFA` chặn:

```powershell
aws sts get-session-token --serial-number arn:aws:iam::439024108643:mfa/<user> --token-code <6 so> --profile <profile-user>
```

Console không cần làm gì thêm: đăng nhập có MFA là thấy Glue ngay, không phải Switch role.
Nhớ chọn region **Singapore (ap-southeast-1)**.

### Nên tách thêm một role chỉ-đọc

Hiện chỉ có **một** role và nó là admin. Nghĩa là mỗi lần chỉ muốn *xem* một
bucket, bạn phải mang theo quyền xoá được cả tài khoản. Chuẩn hơn:

- `TerraformAdmin` — chỉ dùng khi chạy `terraform apply`
- `FinGraphReadOnly` — duyệt Console, xem log CloudWatch, đọc dữ liệu

**Đánh đổi cần biết:** bạn *có thể* gắn thẳng `ReadOnlyAccess` vào `namth`
cho khỏi phải switch role. Nhưng khi đó access key trên ổ đĩa lại đọc được
toàn bộ tài khoản — tên bucket, tên resource, cấu hình mạng. Không ghi được
gì, nhưng đủ để do thám. Giữ `namth` trống rỗng và assume cả role read-only
là lựa chọn nhất quán hơn.

Tạo role read-only:

```powershell
# 1. Trust policy: giong TerraformAdmin, cung bat buoc MFA
aws iam create-role --role-name FinGraphReadOnly `
  --assume-role-policy-document file://docs/iam/terraform-admin-trust.json `
  --max-session-duration 3600 --profile fingraph

# 2. Quyen chi doc
aws iam attach-role-policy --role-name FinGraphReadOnly `
  --policy-arn arn:aws:iam::aws:policy/ReadOnlyAccess --profile fingraph
```

Rồi thêm role này vào inline policy của user — sửa
`docs/iam/user-assume-policy.json`, đổi `Resource` của statement
`AssumeRoleTerraform` thành danh sách:

```json
"Resource": [
  "arn:aws:iam::439024108643:role/TerraformAdmin",
  "arn:aws:iam::439024108643:role/FinGraphReadOnly"
]
```

và áp lại:

```powershell
aws iam put-user-policy --user-name namth `
  --policy-name AssumeTerraformAdmin `
  --policy-document file://docs/iam/user-assume-policy.json --profile fingraph
```

### Thu hẹp quyền CI — việc của tuần 12–13

Role `fingraph-github-actions` hiện gắn `PowerUserAccess` + một inline policy
IAM. Đây là chỗ đáng làm bài tập least-privilege, không phải role cá nhân:

1. Chạy CI vài tuần để thu thập action thực sự dùng
2. Vào CloudTrail, lọc theo `userIdentity.sessionContext.sessionIssuer.userName = fingraph-github-actions`
3. Liệt kê action thật sự xuất hiện, viết thành policy tường minh
4. Thay `PowerUserAccess` bằng policy đó, chạy lại CI xem có gãy không

Diff trước/sau của bước này là một minh chứng tốt cho chương bảo mật.

---

## 6. Nhật ký sự cố

| Ngày | Triệu chứng | Nguyên nhân gốc | Khắc phục |
|---|---|---|---|
| 12-22 | Sau deploy `08dd9e1`, bấm Đăng nhập ra `{"detail":"Chưa lấy được dữ liệu..."}`; log: `MismatchingIssuerError` ở `/auth/login` | Image build lại kéo authlib 1.10.0 (requirements chỉ ghi `<2`). Bản này bắt issuer của metadata khớp tham số `issuer`, không có thì đòi URL metadata dựng từ issuer; URL của ta là bản sao `/.well-known/portal-oidc.json` trên CloudFront nên luôn lệch | ETL #59: `login.issuer()` truyền issuer Cognito (từ `FINGRAPH_USER_POOL_ID`), ghim `authlib<1.10`. Deploy `1195ab2`; kiểm: `curl -s -o /dev/null -w '%{http_code}' https://d2il2y4c8nvtmr.cloudfront.net/auth/login` ra 302 sang Cognito. Bài học: thư viện đăng nhập phải ghim cận trên chặt |
| 12-21 | Apply local (`-target=module.governance -target=module.portal`, profile `fingraph-mcp`) dừng ở `waiting for CloudFront VPC Origin ... create`, rồi `ExpiredToken` → `Failed to persist state to backend`, `Error releasing the state lock` | Session TerraformAdmin chỉ sống 1 giờ; tạo VPC origin CloudFront mất ~15 phút cộng việc thay máy portal, nên token hết hạn giữa chừng. Terraform ghi state vào `envs/dev/errored.tfstate` (máy cá nhân), state trên S3 là bản **trước** apply | Đã sao lưu `errored.tfstate` vào thư mục tạm. Khôi phục: `. .\scripts\iam\assume-all.ps1 -NewMfa`; trong `terraform/envs/dev`: `terraform state push errored.tfstate`; nếu bị khoá `terraform force-unlock <ID>` (khoá S3 `use_lockfile`, file `.tflock` cạnh state); `terraform plan -target=module.portal` rồi apply lại để VPC origin + distribution chạy xong. **Không merge PR hạ tầng nào trước khi push state**, vì CI apply trên state cũ sẽ tạo trùng máy portal / VPC origin. Bài học: apply dài (CloudFront) thì assume ngay trước khi chạy. **12-22 đã khôi phục:** khoá là của chính lượt apply lỗi (`37c6adc9…`, máy THINKPAD) → `terraform force-unlock -force 37c6adc9-5bfe-6006-220d-8c3596cf85d7`; `terraform state push errored.tfstate` (cùng lineage, serial 124 > 122 trên S3; sau push S3 = 125). CI Plan main chạy lại xanh, rồi apply bằng CI (`gh workflow run terraform-apply.yml -f environment=dev -f confirm=APPLY`, không giới hạn 1 giờ như TerraformAdmin): 4 add / 16 change / 4 destroy, máy portal mới `i-0c1d15ab78e4452ea`, `/healthz` 200 trên link CloudFront. Trong lúc khoá còn treo, mọi CI Plan/Apply đều dừng ở `Error acquiring the state lock`, nên không có gì được apply lên state cũ |
| 12-12 | 5 commit app của repo ETL lên thẳng `main`, không qua PR; CI deploy đổi con trỏ release sang `caedac1` | Một session Claude khác `checkout main` trong cùng thư mục repo ETL giữa lúc đang làm ở nhánh `feat/app-complete`; `git push` trơn đẩy `main` | Huỷ hai lượt CI; job Portal image bị huỷ trước khi đẩy nên máy giữ `f8ac87b` (script không tìm thấy image thì giữ bản đang chạy). Người dùng duyệt giữ lại: chạy lại CI `2cb40b1`, đạt, release `2cb40b1`. Từ nay làm trong `git worktree` riêng, push bằng `git push origin HEAD:refs/heads/<nhánh>`. **Rủi ro cần nhớ:** con trỏ release trỏ vào SHA chưa có image thì máy portal dựng lại sẽ không có portal |
| 09-13 | `terraform` không chạy trong terminal VS Code dù đã cài | VS Code giữ biến môi trường từ lúc khởi động, terminal mới vẫn kế thừa env cũ | Thoát hẳn VS Code mở lại, hoặc `$env:Path += ";$env:LOCALAPPDATA\Microsoft\WinGet\Packages\Hashicorp.Terraform_Microsoft.Winget.Source_8wekyb3d8bbwe"` |
| 09-22 | `NoSuchEntity: role TerraformAdmin cannot be found` khi `attach-role-policy` | `create-role` trước đó đã fail vì trust policy còn `<ACCOUNT_ID>` chưa thay và trỏ tới `user/hainam-admin` — user thật tên `namth` | Sửa `docs/iam/*.json` theo account và user thật, chạy lại `create-role` |
| 09-22 | `assume role with MFA enabled, but AssumeRoleTokenProvider session option not set` | Provider AWS của Terraform **không hiện được prompt nhập mã MFA**. Đây là giới hạn của provider, không phải lỗi cấu hình | Để AWS CLI assume role rồi truyền credential qua biến môi trường: `. .\scripts\iam\assume.ps1` |
| 09-23 | `AccessDenied: s3:CreateBucket` và `iam:CreateOpenIDConnectProvider` khi bootstrap apply | Role `TerraformAdmin` tạo xong nhưng **không có policy nào** — lệnh `attach-role-policy` chưa từng chạy thành công. Trust policy đúng nên assume được, nhưng role rỗng quyền | `aws iam attach-role-policy ... AdministratorAccess` |
| 09-24 | Không đăng nhập được Console bằng `namth` | (1) Ô đầu trang đăng nhập cần **Account ID**, không phải username — và account **chưa có alias**. (2) `PasswordResetRequired: true` nghĩa là chưa từng đăng nhập thành công, chỉ mật khẩu khởi tạo mới dùng được | Dùng `https://439024108643.signin.aws.amazon.com/console`; đặt lại mật khẩu nếu mất |
| 09-24 | `You don't have permissions to list buckets` khi vào S3 bằng `namth` | **Không phải lỗi** — đúng thiết kế. Đã gỡ `AdministratorAccess` khỏi user ở bước 5; user chỉ còn quyền assume role | **Switch role** sang `TerraformAdmin` (mục 5) |
| 09-24 | `terraform init` hỏi `Enter a value` cho `key`, sau đó 8 lỗi `Invalid multi-line string` / `Unterminated template string` | `backend.tf` dòng 14 **thiếu dấu `"` đóng chuỗi** khi điền tên bucket. Parser coi mọi dòng sau đó là phần tiếp của chuỗi. Vì không đọc được `key`, Terraform hỏi người dùng — và giá trị gõ vào đã bị ghi vào cache `.terraform/terraform.tfstate` | Thêm dấu `"` vào cuối dòng `bucket`; xoá `.terraform/terraform.tfstate` để bỏ cache sai; `terraform init -reconfigure`. Đã sửa cho **cả dev và prd** (cùng lỗi) |
| 09-24 | `Invalid count argument` tại `modules/ops/main.tf` — "count value depends on resource attributes that cannot be determined until apply" | **Bug trong code**, không phải lỗi cấu hình. Alarm dùng `count = var.kafka_instance_id == null ? 0 : 1`, mà `kafka_instance_id` là output của module kafka — chỉ biết được sau apply. Terraform đòi `count` phải tính được lúc plan | Thêm biến bool tĩnh `monitor_kafka` vào module ops, `count = var.monitor_kafka ? 1 : 0`; env truyền `monitor_kafka = true` (hằng) và `kafka_instance_id` chỉ dùng trong thân resource. `validate` → Success |
| 09-27 | Glue job `fingraph-dev-src-*` FAILED sau ~15s: `ModuleNotFoundError: No module named 'sourcing'` | Glue **Python Shell** chỉ *cài* `.whl`/`.egg` trong `--extra-py-files`. `sourcing.zip` được tải về `/tmp/glue-python-libs-*/` (log: "Considering file without prefix as a python extra file") nhưng không nằm trên `sys.path`. Cấu trúc zip vẫn đúng | `glue_entrypoint.py` tự tìm `sourcing.zip` rồi `sys.path.insert` (zipimport). Đồng thời chuyển `import yaml` trong `config.py` vào `load_config`, vì Glue đọc cấu hình từ DynamoDB và runtime không bảo đảm có PyYAML. Deploy: `terraform apply` dev. **Xem log:** `$env:MSYS_NO_PATHCONV=1` nếu dùng Git Bash, rồi `aws logs get-log-events --log-group-name /aws-glue/python-jobs/error --log-stream-name <JobRunId>` |
| 09-27 | `fingraph-dev-src-kafka_trades` tự chạy và FAILED liên tục, dù không ai kích | Không phải chạy tay: **Lambda dispatcher** kích theo `schedule.enabled: true` + `rate(5 minutes)` trong YAML. `gleif_lei` (hằng ngày) và `market_files_s3` (15 phút) cũng đang bật, trong khi README ghi "mọi lịch đang tắt". Cả ba chết vì cùng lỗi `ModuleNotFoundError` ở dòng trên | Đặt `schedule.enabled: false` cho cả ba, rồi `terraform apply` để seed lại `job_config`; dispatcher đọc bảng này nên dừng kích ngay. **Kiểm tra lịch nào đang bật:** `python -c "from sourcing.config import load_all; print([n for n,c in load_all('sourcing_etl/sources').items() if c.schedule.enabled])"` |
| 09-28 | Glue `ssi_exchange_hose`: `HTTP 403`, body là trang HTML `<title>Security Check - SSI</title>`. Chạy trên máy bằng `-Mode dry` thì OK | **WAF chống bot của SSI chặn IP datacenter** (Glue gọi từ IP AWS ap-southeast-1). Header gửi đi giống hệt khi chạy trên máy, chỉ khác IP nguồn. Lỗi `ModuleNotFoundError` đã hết, framework chạy tới bước HTTP | Không vượt WAF. Hai hướng hợp lệ: (1) chạy nhóm `ssi/` bằng `run-source.ps1 -Job <ten> -Mode local` từ máy có IP VN, ghi S3 thật; (2) chuyển sang **SSI FastConnect Data** (API chính thức, cần đăng ký và khoá). Đã ghi chú trong `ssi_exchange_hose.yml`. **Cách nhận biết:** 403 kèm body HTML thay vì JSON nghĩa là bị WAF chặn, không phải lỗi xác thực |
| 10-02 | Apply tắt Kafka (`kafka_enabled = false`) dừng giữa chừng: `deleting EBS Volume Attachment: stopping EC2 Instance: UnsupportedOperation: You can't stop the Spot Instance ... associated with a one-time Spot Instance request`. Silver và orchestrator đã tạo xong, **máy Kafka vẫn chạy** | `aws_volume_attachment.data` có `stop_instance_before_detaching = true`: muốn tách ổ thì Terraform phải stop máy trước, mà spot `one-time` **không stop được**. Thiết lập sai từ đầu, đến lần đầu tháo ổ mới lộ. Sửa config không cứu được lần huỷ này, vì khi huỷ Terraform đọc giá trị trong **state** (vẫn là `true`) | (1) Code: thay bằng `skip_destroy = true`. Huỷ attachment chỉ bỏ khỏi state, ổ được tách khi máy bị terminate (`DeleteOnTermination=false`, nên dữ liệu còn nguyên). (2) Gỡ attachment cũ khỏi state bằng tay rồi apply lại, xem lệnh ở mục "Tắt máy Kafka" |
| 10-25 | Apply dev (bật LF lần đầu): `PutDataLakeSettings ... InvalidInputException: Invalid ARN:ARNs must start with 'arn:': ` (sau dấu `:` là chuỗi rỗng). Các resource khác (EBS attachment...) vẫn tạo xong | **Không phải** do `lake_formation_admin_arns`, hai ARN đó đúng. `modules/catalog` khai khối rỗng `create_database_default_permissions {}` / `create_table_default_permissions {}` để xoá IAMAllowedPrincipals. Provider AWS 6.x gửi mỗi khối rỗng thành một quyền mặc định có principal `""` | Bỏ hẳn hai khối. `PutDataLakeSettings` ghi đè toàn bộ settings, nên không khai = danh sách mặc định rỗng, vẫn đúng mục đích. Chạy lại `terraform plan; terraform apply` ở `envs/dev`. Apply tiếp được từ chỗ dừng, không cần dọn gì |
| 10-25 | Apply dev: (1) `Provider produced inconsistent result after apply ... column_wildcard[0].excluded_column_names: was null, but now cty.SetValEmpty` cho filter `account`, `client`; (2) `CreateDataCellsFilter ... Table not found` cho `trans`, `loan`, `standing_order`, `disp` | (1) Bug provider: `column_wildcard {}` rỗng → AWS trả tập rỗng, Terraform mong null. Filter **đã tạo** nhưng bị đánh dấu tainted. (2) `silver_berka` mới có `account`, `client`: job silver của 4 bảng kia chưa chạy | (1) Khai `excluded_column_names = []`. Apply sau sẽ thay (destroy + create) 2 filter tainted, việc này bình thường. (2) Biến `customer_filtered_tables` trong `envs/dev/terraform.tfvars`, hiện `["account", "client"]`. Chạy silver cho bảng còn lại, thêm tên vào biến, apply lại. **Kiểm bảng nào đã có:** `aws glue get-tables --database-name silver_berka --query "TableList[].Name"` |
| 10-25 | Athena query `silver_berka.account` (mọi user, **kể cả root**): `PERMISSION_DENIED: ... assumed-role/AWSServiceRoleForLakeFormationDataAccess/AWSLF-00-AT-... is not authorized to perform: s3:GetObject on .../track-a/silver_berka.db/account/metadata/...json` | Người bị từ chối **không phải** người query mà là role trung gian của LF. Vị trí đã đăng ký thì Athena đọc S3 bằng credential LF cấp, qua role đăng ký. `modules/catalog` đăng ký bằng `use_service_linked_role = true`, nhưng khi đăng ký qua API thì service-linked role **không được gắn quyền S3** cho đường dẫn. Lỗi do quyền của role trung gian nên không liên quan group nào, root cũng bị | Thay bằng role tự quản `fingraph-dev-lf-data-access` (trust `lakeformation.amazonaws.com`, S3 Get/Put/Delete trên `track-a/*`, `landing/*`). `aws_lakeformation_resource` bị **thay** (deregister + register). Apply xong chạy `terraform plan` lần nữa: nếu grant `DATA_LOCATION_ACCESS` bị mất theo lúc deregister, plan sẽ tạo lại, apply tiếp. **Kiểm:** `aws lakeformation list-resources` → `RoleArn` là role mới |
| 10-31 | Consumer Kafka (`fingraph-kafka-sink`) chạy mãi: job_log `RUNNING`, không có file nào ở `landing/cards/` sau nhiều phút | Reader Kafka (repo ETL `sourcing/readers/kafka.py`) chỉ dừng khi `consume` trả **rỗng** hoặc đủ `max_records_per_run` (500k). Producer đẩy liên tục 2 tin/giây nên không bao giờ rỗng: một "micro-batch" thành ~70 giờ. Trước đó reader chỉ được thử với topic đứng yên | Reader **chụp high-watermark từng partition lúc bắt đầu**, đọc tới đó thì dừng, tin vượt mốc để lần sau (riêng `latest` chưa có mốc giữ hành vi cũ). Deploy release `799279aee8846339`, `systemctl stop` lần chạy treo (RUN# đó còn `RUNNING`, bỏ qua). Lần chạy lại: 1.068 tin / 10 s |
| 11-09 | `terraform plan` báo `Error acquiring the state lock` (S3 `PreconditionFailed` 412), lock `OperationTypePlan` tạo lúc 16:52 UTC | Lần `plan` trước chạy nền đã bị ngắt giữa chừng. Backend S3 dùng lockfile (`use_lockfile`), tiến trình chết thì lock không tự gỡ | Kiểm tra không còn tiến trình `terraform` nào, rồi `terraform force-unlock -force <Lock ID>` |
| 11-09 | Bật realtime: container ClickHouse khởi động lại liên tục; cloud-init `status: error`; producer thẻ, kafka-sink, `fingraph.service` **không được tạo** | (1) Entrypoint image ClickHouse ghi `users.d/default-user.xml`, nhưng `users.d` mount chỉ đọc. (2) Mount `config.d` che `docker_related_config.xml` của image nên mất `listen_host`. (3) `background_pool_size=4` < 10 làm server từ chối khởi động. Test local trước đó chạy với `CLICKHOUSE_SKIP_USER_SETUP=1` và config mặc định nên không bắt được. Grafana `depends_on: service_healthy` làm `compose up` trả lỗi, và `set -e` cắt cụt user_data | `CLICKHOUSE_SKIP_USER_SETUP=1` cộng khoá user `default` về localhost trong `profile.xml`; tự khai `listen_host`; bỏ `background_pool_size`; Grafana `service_started`; bước realtime trong user_data/`fingraph.service` được phép lỗi (`|| echo`, `ExecStart*=-`). Đã test lại local với mount chỉ đọc y như máy, rồi apply lại (EC2 dựng lại lần nữa) |
| 11-09 | Realtime chạy nhưng panel "giao dịch/phút" báo 513 nghìn; `rmv_rule_velocity` lỗi `Too many partitions for single INSERT block`; `card_events` có `event_ts` tới 2027-02-23 | **Producer thẻ chạy nhanh hơn đồng hồ thật**: `--live` chỉ ngủ tối đa `1/rate` giây mỗi giao dịch (repo ETL `simulators/cards/stream.py`, `cmd_generate`), nên một ngày mô phỏng (~1.600 giao dịch) phát hết trong ~13 phút. Lake (`silver_cards`, baseline Gold `as_of` 2027-02-18) cũng mang ngày tương lai. Truy vấn realtime chỉ chặn cận dưới `>= now() - …` | Mọi cửa sổ realtime chặn thêm `<= now()`; `v_pipeline_health.event_clock_ahead_sec` (panel "Tin cuối từ Kafka" hiện `dong_ho_lech`). Đo 11-09: lệch 162.126 s (~45 giờ). Gốc producer: repo ETL `fb774a7` (`--live` ngủ đúng tới thời điểm giao dịch, không phát bù phần đã qua; nhịp đạt bằng cách thêm chủ thẻ Faker, mỗi thẻ giữ 0,5–3 giao dịch/ngày), deploy release `fb774a7d93e4dd04`, restart producer, TRUNCATE `rt.card_events`/`card_alerts`/`kafka_errors`. Topic, lake, Gold cũ **giữ nguyên** (vẫn có ngày tương lai tới 2027-02) |
| 11-14 | Máy nguồn Kafka không còn: không có instance nào (kể cả `terminated`) ở `ap-southeast-1`, EBS `fingraph-dev-kafka-data` ở trạng thái `available`; Terraform state vẫn ghi `aws_instance.kafka[0]` | CloudTrail: `BidEvictedEvent` 11-09 15:48 (+07): AWS thu hồi spot. Spot request one-time nên không tự lên lại; không có cảnh báo nào báo (alarm `kafka_status` theo instance id đã mất) | `terraform apply` dựng máy mới (plan báo `has been deleted` → `will be created`), gắn lại EBS, dữ liệu nguyên vẹn. Về sau: kiểm máy trước khi làm (`aws ec2 describe-instances`); demo quan trọng thì `use_spot = false` |
| 12-10 | Mở portal EC2 ở `localhost:8501` nhưng thấy bản cũ, báo `InvalidClientTokenId` | Một portal chạy thử trên máy (từ 12-03) vẫn giữ cổng 8501 ở IPv6 và `0.0.0.0`; `localhost` phân giải ra IPv6 nên vào bản cũ, dù SSM vẫn mở được trên `127.0.0.1` | `portal.ps1 open` tự chọn cổng trống và in địa chỉ `127.0.0.1` |
| 12-10 | Apply dev (21:29) **xoá và dựng lại cả máy Kafka lẫn máy portal** dù không sửa gì ở hai máy | `ami` lấy từ tham số SSM "AL2023 mới nhất"; AWS ra AMI mới nên Terraform đòi thay máy (`ami # forces replacement`) | `ignore_changes = [ami]` ở cả hai máy. Dữ liệu còn nguyên (EBS riêng; 1.622.034 giao dịch, 5 container chạy lại); simulator chạy thêm 1 ngày nghiệp vụ lúc khởi động. ID mới: Kafka `i-02b000b3ba4fd8013`, portal `i-04ede3e3b577dac88` |
| 12-10 | Mở link portal gặp `ERR_CONNECTION_REFUSED` | Script in link trước khi cổng SSM mở | `portal.ps1 open` chờ portal trả lời rồi mới in link và tự mở trình duyệt |
| 12-11 | Job `fingraph-dev-ops-spark` FAILED ở lần chạy theo lịch đầu tiên; `ops.cost_daily` có 0 dòng, 3 bảng kia ghi được | UDF trong `collect_cost` bắt worker Spark import module `transforms`, mà `glue_bootstrap.py` chỉ thêm `etl.zip` vào `sys.path` của driver | Repo ETL nhánh `fix/ops-cost-udf`: phân loại ở driver rồi join, bỏ UDF. Chạy lại job sau khi merge |

---

## 7. Bảng tra lỗi nhanh

| Thông báo | Nghĩa là | Làm gì |
|---|---|---|
| `ExpiredToken` | Credential quá 1 giờ | `. .\scripts\iam\assume.ps1` |
| `AccessDenied` khi apply | Role thiếu quyền | `aws iam list-attached-role-policies --role-name TerraformAdmin --profile fingraph` |
| `AssumeRoleTokenProvider ... not set` | Đang dùng `AWS_PROFILE` thay vì script | Bỏ `AWS_PROFILE`, chạy `. .\scripts\iam\assume.ps1` |
| `Error acquiring the state lock` | Tiến trình khác đang giữ khoá | Đợi, hoặc `terraform force-unlock <id>` nếu chắc không ai chạy |
| `BucketAlreadyExists` | Tên bucket trùng toàn cầu | Đổi `project_name` trong tfvars |
| `Backend configuration changed` | Đổi backend sau khi đã init | `terraform init -reconfigure` |
| `EBS volume ... different AZ` | EBS và EC2 khác AZ | Sửa `availability_zone` trong tfvars |
| Console Redpanda không vào được | IP nhà đã đổi | Lấy IP mới, cập nhật `admin_cidrs`, `terraform apply` |
| `Cannot find catalog plugin class for glue_catalog` | Khai nhiều key `--conf` riêng lẻ | Glue chỉ nhận **một** key `--conf`; xem `locals.iceberg_conf` |
| `Invalid count argument` / `cannot be determined until apply` | `count` hoặc `for_each` phụ thuộc giá trị chỉ biết sau apply (thường là output của module khác) | Tách thành một biến bool **tĩnh** để điều khiển `count`; giá trị động chỉ dùng trong thân resource |
| `terraform init` hỏi `Enter a value` | `backend.tf` sai cú pháp nên Terraform không đọc được giá trị | **Ctrl+C, đừng gõ gì.** Kiểm tra dấu ngoặc kép trong `backend.tf` |
| Script `.ps1` báo `Unexpected token` ở dòng chỉ có comment | PowerShell 5.1 đọc file `.ps1` **không có BOM** theo bảng mã ANSI. Dấu `—` và chữ có dấu bị dịch sai, sinh ra ký tự nháy kép làm vỡ chuỗi | Lưu file `.ps1` bằng **UTF-8 có BOM** (cả hai script trong repo đã có) |
| Producer báo `connection refused` tới Kafka | `.env` còn IP cũ sau khi EC2 được tạo lại | `.\scripts\gen-env.ps1` |
| `SessionManagerPlugin is not found` | Plugin Session Manager là gói **riêng**, AWS CLI không kèm sẵn | `winget install Amazon.SessionManagerPlugin`, rồi mở lại terminal |
| 09-27 | GitHub Actions: `Could not assume role with OIDC: Not authorized to perform sts:AssumeRoleWithWebIdentity`, thử lại 12 lần rồi bỏ | GitHub đã chuyển `sub` sang **định dạng claim bất biến**, chèn ID số sau tên: `repo:owner@<owner_id>/repo@<repo_id>:...`. Trust policy chỉ khai dạng cũ `repo:owner/repo:*` nên không khớp. Thông báo lỗi không hề nói là do lệch định dạng | Thêm mẫu thứ hai vào trust policy (bootstrap `github_owner_id` + `github_repo_id`), apply lại. **Cách chẩn đoán:** CloudTrail → `AssumeRoleWithWebIdentity` → `userIdentity.principalId` chứa đúng chuỗi `sub` thật |
| Trình duyệt quay mãi rồi timeout ở `http://<public_ip>:8080` | IP nhà đã đổi, security group còn chặn IP cũ | Dùng `.\scripts\console.ps1` (không phụ thuộc IP), hoặc cập nhật `admin_cidrs` rồi apply |
| `aws ... --parameters file://x.json` báo `Expected: '='` kèm ký tự lạ đầu dòng | PS 5.1 `Set-Content -Encoding utf8` ghi **kèm BOM**, AWS CLI không parse được | Ghi bằng `[System.IO.File]::WriteAllText($p,$s,(New-Object System.Text.UTF8Encoding($false)))` |
| Job `sec_frames_*` chạy xong, HTTP 200, nhưng chỉ vài bản ghi | Sai hậu tố kỳ. XBRL chia chỉ tiêu thành **thời điểm** (Assets, Liabilities → kỳ có `I`: `CY2023Q1I`) và **thời kỳ** (Revenues, NetIncomeLoss → kỳ không `I`: `CY2023Q1`). Dùng nhầm loại thì API vẫn trả 200 | Đổi kỳ trong `api.path`. `Revenues/CY2023Q1I` cho 5 bản ghi, `Revenues/CY2023Q1` cho 2206. **Kiểm số bản ghi, đừng chỉ kiểm mã HTTP** |
| CoinGecko trả `429 Too Many Requests` | Bản miễn phí ~30 lần gọi/phút tính theo IP, dùng chung cho cả 7 entry | Đừng để 7 job CoinGecko cùng nhịp lịch — giãn chúng ra, hoặc giữ `rate_limit_per_sec: 0.4` và chạy lần lượt |
| `terraform plan` báo "Co hai entry trung ten file" | Hai file YAML trùng tên ở hai thư mục khác nhau. Khoá job lấy theo `basename` nên chúng đè lên nhau | Đổi tên một trong hai. Quy ước: `<nguồn>_<bảng>.yml` |
| `load_all` báo "khoa 'name' khong trung ten file" | Terraform lấy tên job từ **tên file**, framework lúc chạy lấy từ khoá `name`. Lệch nhau thì job chạy bằng cấu hình của job khác | Sửa khoá `name` cho trùng tên file |
| `Invalid JSON: Expecting property name enclosed in double quotes`, JSON nhận được mất hết dấu nháy | PowerShell **nuốt dấu nháy kép** khi truyền tham số cho chương trình ngoài (`aws.exe`). Backtick-escape không cứu được | Ghi JSON ra file tạm (không BOM) rồi truyền `--parameters "file://$path"` |
| 09-27 | GitHub Actions `Plan dev` fail: `reading IAM Instance Profile (fingraph-dev-kafka) ... not authorized to perform: iam:GetInstanceProfile`. Job bao do o buoc "Fail neu plan loi", loi that nam trong log buoc `terraform plan` | Role `fingraph-github-actions` chi co `PowerUserAccess` (khong gom IAM) + policy `terraform-iam-management` liet ke tay — thieu nhom action `*InstanceProfile*` ma `modules/kafka` can. `prd` qua vi state prd chua co instance profile nao de doc | Them `iam:*InstanceProfile*` (+ `ListInstanceProfilesForRole`, `UntagRole`, `GetPolicyVersion`) vao `terraform/bootstrap/main.tf`. Chay lai: `. .\scripts\iam\assume.ps1; cd terraform\bootstrap; terraform plan; terraform apply`, roi re-run job. **Xem log:** `gh run view --job <id> --log \| Select-String Error` |
| 09-27 | Sau khi apply bootstrap de them quyen InstanceProfile, CI (ca dev va prd) lai chet `Could not assume role with OIDC: Not authorized to perform sts:AssumeRoleWithWebIdentity` | Lan sua OIDC truoc truyen `github_owner_id`/`github_repo_id` bang `-var`, khong luu vao file. Lan apply sau khong truyen → bien ve mac dinh `""` → Terraform **xoa mau sub dang co ID** khoi trust policy. Khong lien quan `gh auth login` | Tao `terraform/bootstrap/terraform.tfvars` chua ca 3 bien, apply lai: `. .\scripts\iam\assume.ps1; cd terraform\bootstrap; terraform plan; terraform apply` (plan phai chi hien **them lai** dong `repo:trinhnam1537@185936563/...`). **Bai hoc:** moi bien ma thieu no se pha ha tang phai nam trong tfvars, khong dung `-var` |

---

## 8. MCP server AWS cho Claude Code (11-15)

> **12-26: đã chuyển sang AWS MCP Server.** `awslabs.aws-api-mcp-server` ngừng phát triển
> ([hướng dẫn chuyển](https://github.com/awslabs/mcp/blob/main/src/aws-api-mcp-server/MIGRATION.md)).
> `.mcp.json` (infra PR #58) giờ có server `aws-mcp`: `uvx mcp-proxy-for-aws@2.0.3` chuyển tiếp tới máy chủ do AWS quản lý
> `https://aws-mcp.us-east-1.api.aws/mcp`, ký SigV4 bằng `--profile fingraph-mcp`, vùng mặc định
> `--metadata AWS_REGION=ap-southeast-1`, `--disable-telemetry`. Credential vẫn lấy như dưới (`assume-all.ps1` ghi profile
> `fingraph-mcp`).
>
> - Không còn `call_aws` / `suggest_aws_commands`. Gọi API bằng `aws___run_script` (Python + boto3 trong sandbox của AWS,
>   không có mạng, kết quả kèm danh sách API đã gọi). Thêm `aws___search_documentation`, `aws___read_documentation`,
>   `aws___retrieve_skill`, `aws___list_regions`, `aws___get_regional_availability`, `aws___get_presigned_url`, `aws___get_tasks`.
> - `REQUIRE_MUTATION_CONSENT` không còn: mỗi lời gọi tool vẫn qua lời nhắc quyền của Claude Code. Muốn chỉ đọc thì thêm
>   `--read-only` (tắt luôn `run_script`) hoặc trỏ `--profile fg-de-mcp`.
> - Mỗi máy: `.claude/settings.local.json` (không commit) đổi `enabledMcpjsonServers` từ `aws-api` sang `aws-mcp`, rồi khởi
>   động lại Claude Code (hoặc `/mcp` → Reconnect).
> - Kiểm (12-26, qua stdio): initialize OK; `run_script` gọi `sts.get_caller_identity()` ra `assumed-role/TerraformAdmin/...`.
> - Phần dưới là cấu hình cũ, giữ để tra.

**Để làm gì.** Cho Claude Code gọi thẳng AWS API (S3, Glue, Athena, EC2, CloudWatch Logs...)
và tra tài liệu AWS, thay vì phải gõ `aws ...` qua terminal. Hai server đều của
`awslabs/mcp`, chạy bằng `uvx` (không cài vào venv dự án).

| Server | Gói | Dùng để |
|---|---|---|
| `aws-api` | `awslabs.aws-api-mcp-server` | Chạy lệnh AWS CLI qua tool `call_aws`, gợi ý lệnh qua `suggest_aws_commands` |
| `aws-docs` | `awslabs.aws-documentation-mcp-server` | Tìm và đọc docs.aws.amazon.com |

Cấu hình nằm ở `.mcp.json` (gốc repo, **được commit**, không chứa bí mật). Server
`aws-api` bật `REQUIRE_MUTATION_CONSENT=true`: lệnh ghi/xoá phải được xác nhận; tắt
telemetry.

**Credential.** boto3 trong MCP server **không** đọc cache của AWS CLI và không hỏi MFA
được (cùng giới hạn như Terraform, mục 3). Vì vậy `docs/iam/assume.ps1` được thêm bước 3:
sau khi assume role, ghi credential tạm vào profile `fingraph-mcp` trong
`~\.aws\credentials`; `.mcp.json` trỏ `AWS_API_MCP_PROFILE_NAME=fingraph-mcp`.

**Cài đặt (một lần).**

```powershell
winget install --id astral-sh.uv -e     # cho uvx; mở lại VS Code để PATH có uvx
```

**Chạy (mỗi phiên, vì credential sống ~1 giờ).**

```powershell
cd D:\hust_materials\Do_an_Trinh_hai_nam\Hai_nam_graduation_project
. .\scripts\iam\assume.ps1      # nhập MFA -> ghi profile fingraph-mcp
```

Rồi trong Claude Code: `/mcp` → chọn `aws-api` → Reconnect (lần đầu mở dự án Claude
Code sẽ hỏi có tin `.mcp.json` không, chọn Yes). Kiểm tra: nhờ Claude gọi
`aws sts get-caller-identity`, kết quả phải là `assumed-role/TerraformAdmin/...`.

**Nếu lỗi.**

| Thông báo | Nghĩa là | Làm gì |
|---|---|---|
| `ExpiredToken` / `InvalidClientTokenId` từ tool `call_aws` | Profile `fingraph-mcp` hết hạn hoặc chưa ghi | `. .\scripts\iam\assume.ps1`, rồi `/mcp` → Reconnect |
| Server `aws-api` báo `failed` ngay khi kết nối | Claude Code không tìm thấy `uvx` (VS Code chưa mở lại sau khi cài `uv`) | Thoát hẳn VS Code, mở lại. Kiểm: `where uvx` |
| Lần kết nối đầu rất lâu | `uvx` đang tải gói về cache (`%LOCALAPPDATA%\uv`) | Chạy tay một lần `uvx awslabs.aws-api-mcp-server@latest` rồi Ctrl+C |

---

## 9. Chi phí: Cost Explorer + CUR 2.0 + tag phân bổ chi phí (11-18)

**Để làm gì.** Bảng chi phí trong luận văn cần số đo thật.

| Nguồn | Có gì | Từ khi nào | Ở đâu |
|---|---|---|---|
| Cost Explorer (`scripts/cost_report.py`) | Theo ngày × dịch vụ, theo tháng × loại sử dụng, gom theo luồng | 13 tháng gần nhất | `_ops/cost/ce/` + thư mục `cost-report/` trên máy |
| CUR 2.0 (`terraform/envs/dev/billing.tf`) | Từng dòng chi phí theo resource (`line_item_resource_id`) và tag, Parquet hằng ngày | Từ 11-18 (AWS giao lại cả tháng đang chạy ở lần đầu, trễ tới 24 giờ) | `_ops/cur/` |
| Tag phân bổ chi phí `Project`, `Environment`, `Owner` | Lọc chi phí theo tag trong Cost Explorer / CUR | Từ 11-18, không hồi tố | |

**Đã apply (11-18), chỉ có target** vì dev đang lệch main ở governance/realtime (việc của nhánh khác):

```powershell
. .\scripts\iam\assume.ps1
cd terraform\envs\dev
terraform plan -target=aws_s3_bucket_policy.lakehouse -target=aws_bcmdataexports_export.cur `
               -target=aws_ce_cost_allocation_tag.this -out=billing.tfplan
terraform apply billing.tfplan       # 5 resource tạo mới, 0 sửa, 0 xoá
```

**Chạy báo cáo Cost Explorer** (mỗi lần ~0,03 USD phí API):

```powershell
.\.venv\Scripts\python.exe scripts\cost_report.py --start 2026-09-01 `
    --s3 s3://fingraph-lakehouse-dev-439024108643/_ops/cost/
# khi tag da co du lieu: them --by-tag Project
```

Số đo 11-18 (09-01..11-17): **43,10 USD**, khoảng 16,6 USD/30 ngày. Máy nguồn EC2 spot t3.medium + EBS + IP public
chiếm 26,18 USD (61%), Glue 6,99 USD, Neptune 0,19 USD. Chi tiết: `_ops/cost/ce/ce_2026-09-01_2026-11-18.md`.

**Bucket policy lakehouse** (`aws_s3_bucket_policy.lakehouse`) là policy DUY NHẤT của bucket: cần thêm statement
thì thêm vào `data.aws_iam_policy_document.lakehouse_bucket`, không tạo policy thứ hai.

**Sự cố khi apply.**

| Thông báo | Nguyên nhân | Khắc phục |
|---|---|---|
| `CreateExport ... S3 bucket permission validation failed` | Policy chỉ cấp `PutObject` trên `_ops/cur/*`; bước kiểm của Data Exports đòi đúng mẫu `bucket/*` | Resource `bucket/*` (vẫn chỉ cho dịch vụ billing, điều kiện `aws:SourceArn` là export của chính tài khoản) |
| `Provider produced inconsistent result after apply` cho `aws_bcmdataexports_export`, plan sau đòi thay | AWS tự thêm `BILLING_VIEW_ARN` vào `table_configurations` | Khai `BILLING_VIEW_ARN = arn:aws:billing::<account>:billingview/primary`, `terraform untaint aws_bcmdataexports_export.cur` (export vẫn HEALTHY, không cần tạo lại) |

### Một lần MFA cho cả ba role: `docs/iam/assume-all.ps1` (11-18)

*(Lỗi thời: từ 12-27 xem mục "Một mã MFA cho cả 4 profile, nạp lại Neptune, mở giao diện ClickHouse (12-27)".)*

`sts get-session-token` kèm mã MFA tạo một phiên 12 giờ ở profile `fingraph-mfa`. Từ phiên đó, script assume ba role
không cần nhập mã nữa: TerraformAdmin vào `fingraph-mcp` và biến môi trường của terminal, data engineer vào `fg-de-mcp`,
analyst vào `fg-analyst-mcp`. Chạy lại mỗi giờ để làm mới.

```powershell
. .\scripts\iam\assume-all.ps1           # lan dau hoi ma MFA; cac lan sau trong 12 gio khong hoi
. .\scripts\iam\assume-all.ps1 -NewMfa   # khi TerraformAdmin bao qua 1 gio
```

Giới hạn: trust policy của TerraformAdmin đòi `aws:MultiFactorAuthAge < 3600`. Vì vậy chỉ assume được TerraformAdmin
trong một giờ đầu sau khi nhập mã. Hai persona không có điều kiện này.

## CineGraph: lấy lại poster từ TMDB API (01-01)

Nhiều `poster_path` trong bản Kaggle `movies_metadata.csv` (2017) đã bị TMDB thay, CDN trả 404.

- Token **API Read Access Token** của tài khoản TMDB riêng do chủ đồ án tạo và tự đưa vào Secrets Manager `fingraph/app/tmdb`. Token không có trong repo hay log, và không đưa lên máy portal. Khoá cứng của project 1 cũ **không dùng lại**.
- Job `cinerec.tmdb_refresh` (repo cinegraph, PR #7) chạy ở máy dev, gọi `/3/movie/{id}` tối đa 35 yêu cầu/giây cho khoảng 12,1k phim trong danh mục. Kết quả ghi vào `s3://fingraph-lakehouse-dev-439024108643/serving/cinegraph/registry/_tmdb/art.parquet`. Role app đã có quyền đọc `registry/*`, không đổi IAM.
- App áp `poster_path` mới vào `app.movies` mỗi lần nạp danh mục (khởi động lại, hoặc khi con trỏ model đổi).
- Footer ghi nguồn theo điều khoản TMDB.

Chạy lại (khoảng 6 phút), rồi deploy lại app hoặc khởi động lại container `cinegraph` để nạp:

```bash
cd d:/hust_materials/cinegraph
MSYS_NO_PATHCONV=1 AWS_PROFILE=fingraph-mcp AWS_REGION=ap-southeast-1 PYTHONUTF8=1 \
  .venv/Scripts/python -m cinerec.tmdb_refresh \
  --catalog "$(aws ssm get-parameter --name /fingraph/dev/cine/model --query Parameter.Value --output text)catalog.parquet"
```

**Sự cố đĩa đầy máy portal (01-01).** Lần deploy 2cb9f15 bị lỗi `no space left on device`. Đĩa 20 GB đã dùng 99%, vì máy giữ 45 image cũ (12,7 GB): mỗi lần deploy để lại một image (CineGraph 741 MB, portal FinGraph 403 MB). Container đang chạy không bị ảnh hưởng, vẫn giữ bản b2daa91.

Đã xử lý:
- Xoá 42 image không dùng. Giữ lại 2 image đang chạy và image portal liền trước để rollback. Các image này vẫn còn ở ECR, pull lại được. Đĩa còn 32%.
- Chạy lại `/opt/cinegraph/deploy.sh`. App lên 2cb9f15 và đã áp 11.571 poster mới.
- Thêm vào cuối `deploy.sh` trên máy (bản gốc lưu ở `deploy.sh.bak-0101`) và `deploy/portal-install.sh` (cinegraph PR #8): xoá image CineGraph cũ sau mỗi lần deploy thành công.
- Còn mở: `portal-deploy.sh` của FinGraph vẫn để lại image cũ. Tạm thời dọn tay bằng lệnh dưới đây.

```bash
# Chạy qua SSM trên i-0c1d15ab78e4452ea: xoá image portal trừ bản đang chạy và bản liền trước
KEEP="$(docker ps --format '{{.Image}}') $(docker images --format '{{.Repository}}:{{.Tag}}' | grep fingraph-dev-portal: | sed -n 2p)"
for i in $(docker images --format '{{.Repository}}:{{.Tag}}' | grep -E 'fingraph-dev-(portal|cine-app):'); do
  case " $KEEP " in *" $i "*) ;; *) docker rmi "$i";; esac; done
df -h /
```

## CineGraph: dò siêu tham số vòng 3 + train có dò ranker (01-01)

- Dò vòng 3 (Fargate `fingraph-dev-cine-train`, task `6ff65ee4…`, ~1 giờ 50 phút): ghi `_ops/cine/hp/tune-20270101-r3/` và cập nhật `_ops/cine/hp/best.json` (lần train sau tự đọc).
- Train `train-20270101-r3` (task `b94ac363…`, 26,7 phút): ứng viên `v20270101-0700-6925`, hybrid NDCG@10 0,1720 / 0,4447 so với champion `v20261231-1441-f74c` 0,1695 / 0,4396 → ĐẠT cổng, **chờ người duyệt** (chưa duyệt).
- Chạy lại (Git Bash, `MSYS_NO_PATHCONV=1`, `AWS_PROFILE=fingraph-mcp`; entrypoint image đã là `python -m cinerec.pipeline`, nên `command` chỉ là tham số):

```bash
NET='awsvpcConfiguration={subnets=[subnet-0c40a23cd677abda0,subnet-05c3b3372e0eb4228],securityGroups=[sg-0d77fcf8b4215bbc8],assignPublicIp=ENABLED}'
# dò: command ["tune","--run-id","<run>","--budget","14"]
# train + dò ranker: ghi overrides ra file vì JSON lồng nhau
#   {"containerOverrides":[{"name":"train","command":["train","--run-id","<run>","--ranker-grid","[{\"num_leaves\":127,\"lambda_l2\":10}, ...]"]}]}
aws ecs run-task --cluster fingraph-dev-cine --task-definition fingraph-dev-cine-train --launch-type FARGATE \
  --network-configuration "$NET" --overrides file://C:/.../ov.json
# duyệt (người duyệt tự chạy): python -m cinerec.pipeline approve --run-id train-20270101-r3 --by <ten>
```
