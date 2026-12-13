# Cấp quyền cho Terraform truy cập AWS

Có **hai** danh tính khác nhau, đừng nhầm lẫn:

| Ai chạy Terraform | Dùng gì | Tạo ở đâu |
|---|---|---|
| Máy cá nhân | IAM user → assume role `TerraformAdmin` | Tài liệu này |
| GitHub Actions | IAM role + OIDC, **không có access key** | `terraform/bootstrap/` tạo tự động |

Role không tự đứng một mình — luôn phải có danh tính gốc để assume nó.
Nên thứ tự bắt buộc là: tạo IAM user trước, rồi user assume role.

---

## Vì sao không dùng thẳng access key của user?

Access key là **bí mật vĩnh viễn** nằm trên ổ đĩa. Lộ một lần là kẻ khác
dùng được mãi cho tới khi bạn phát hiện và xoay vòng thủ công. Với sinh viên
hay commit nhầm file hoặc dùng máy chung, rủi ro này là thật.

Mô hình dưới đây tách làm hai lớp:

- **Access key trên ổ đĩa gần như vô dụng** — user chỉ có đúng một quyền:
  `sts:AssumeRole`.
- **Quyền thật nằm trong role**, và muốn assume phải có **MFA**. Credential
  lấy được sống 1 giờ rồi hết hạn.

Đây là mô hình đáng viết vào chương bảo mật của luận văn, cùng với OIDC
của GitHub Actions ở mục tương ứng.

---

## Bước 1 — Tạo IAM user (làm trên Console)

Bước này **phải** làm trên web, vì chưa có credential nào để dùng CLI.

1. Đăng nhập AWS Console bằng tài khoản root.
2. IAM → Users → **Create user**
   - User name: `namth`
   - **Không** tick "Provide user access to the AWS Management Console"
     (user này chỉ dùng cho CLI; bạn vẫn đăng nhập web bằng root hoặc tạo
     user console riêng)
3. Set permissions → Attach policies directly → **`AdministratorAccess`**
   *(tạm thời — bước 5 sẽ gỡ bỏ)*
4. Create user → mở user vừa tạo → tab **Security credentials**
5. **Multi-factor authentication (MFA)** → Assign MFA device
   - Device name: `thinkpad`
   - Chọn **Authenticator app**, quét QR bằng Google Authenticator / Authy
   - Nhập hai mã liên tiếp để xác nhận
   - **Ghi lại MFA ARN**: `arn:aws:iam::439024108643:mfa/thinkpad`
6. Vẫn ở tab đó → **Create access key** → chọn "Command Line Interface (CLI)"
   → tick ô xác nhận → Create
   - **Copy ngay `Access key ID` và `Secret access key`** — secret chỉ hiện
     đúng một lần, đóng đi là mất, phải tạo key mới

> Root account: bật MFA cho nó rồi cất đi. Không dùng root cho bất cứ việc
> gì ngoài thanh toán và đóng tài khoản.

---

## Bước 2 — Cấu hình profile gốc trên máy

```powershell
aws configure --profile fingraph-base
```

Nhập lần lượt:

```
AWS Access Key ID     : <access key vừa tạo>
AWS Secret Access Key : <secret vừa tạo>
Default region name   : ap-southeast-1
Default output format : json
```

Kiểm tra:

```powershell
aws sts get-caller-identity --profile fingraph-base
```

Phải ra ARN dạng `arn:aws:iam::439024108643:user/namth`.
**Ghi lại 12 chữ số account id** — bước sau cần.

---

## Bước 3 — Tạo role `TerraformAdmin`

Hai file `docs/iam/*.json` đã điền sẵn account id `439024108643` và user
`namth`. Chạy ở thư mục gốc repo:

```powershell
aws iam create-role `
  --role-name TerraformAdmin `
  --assume-role-policy-document file://docs/iam/terraform-admin-trust.json `
  --max-session-duration 43200 `
  --description "Role Terraform dung de dung ha tang FinGraph" `
  --profile fingraph-base

aws iam attach-role-policy `
  --role-name TerraformAdmin `
  --policy-arn arn:aws:iam::aws:policy/AdministratorAccess `
  --profile fingraph-base
```

**Vì sao `AdministratorAccess`?** Vì `bootstrap/` phải tạo IAM role và OIDC
provider — `PowerUserAccess` không làm được. Role này được MFA bảo vệ và chỉ
bạn assume được, nên rủi ro chấp nhận được. Việc thu hẹp quyền là bài tập
dành cho **role của GitHub Actions**, không phải role này.

---

## Bước 4 — Gắn policy "chỉ được assume role" cho user

```powershell
aws iam put-user-policy `
  --user-name namth `
  --policy-name AssumeTerraformAdmin `
  --policy-document file://docs/iam/user-assume-policy.json `
  --profile fingraph-base
```

---

## Bước 5 — Gỡ `AdministratorAccess` khỏi user

Đây là bước làm cho toàn bộ mô hình có ý nghĩa. Bỏ qua bước này thì access
key trên ổ đĩa vẫn là quyền admin đầy đủ, và mọi thứ ở trên chỉ là trang trí.

```powershell
aws iam detach-user-policy `
  --user-name namth `
  --policy-arn arn:aws:iam::aws:policy/AdministratorAccess `
  --profile fingraph-base
```

Kiểm tra là quyền đã bị thu hẹp thật:

```powershell
aws s3 ls --profile fingraph-base
```

Lệnh này giờ phải **báo AccessDenied**. Nếu vẫn chạy được là bước 5 chưa ăn.

---

## Bước 6 — Tạo profile assume role

Mở `C:\Users\THINKPAD\.aws\config`, thêm vào cuối
(thay `439024108643` bằng số thật):

```ini
[profile fingraph]
role_arn        = arn:aws:iam::439024108643:role/TerraformAdmin
source_profile  = fingraph-base
mfa_serial      = arn:aws:iam::439024108643:mfa/thinkpad
region          = ap-southeast-1
duration_seconds = 3600
```

Kiểm tra — lệnh này sẽ **hỏi mã MFA**:

```powershell
aws sts get-caller-identity --profile fingraph
```

Kết quả phải là ARN dạng `arn:aws:sts::439024108643:assumed-role/TerraformAdmin/...`

---

## Bước 7 — Cho Terraform dùng role

**`$env:AWS_PROFILE = "fingraph"` KHÔNG dùng được ở đây.** Provider AWS của
Terraform không hiện được prompt nhập mã MFA, nên nó dừng với lỗi:

```
Error: assume role with MFA enabled, but AssumeRoleTokenProvider
session option not set.
```

Đây là giới hạn của provider, không phải lỗi cấu hình của bạn. Cách xử lý:
để **AWS CLI** assume role (CLI hỏi mã MFA được), rồi chuyển credential kết
quả sang Terraform qua biến môi trường. Script `docs/iam/assume.ps1` làm
đúng việc đó:

```powershell
cd D:\hust_materials\Do_an_Trinh_hai_nam\Hai_nam_graduation_project
. .\scripts\iam\assume.ps1
```

Dấu chấm đầu dòng là **dot-sourcing** — bắt buộc, để biến môi trường còn lại
sau khi script chạy xong. Thiếu nó thì script set biến trong scope con rồi
biến mất, và Terraform vẫn báo đúng lỗi cũ.

Script sẽ hỏi mã MFA một lần, sau đó credential dùng được khoảng **1 giờ**.
Hết hạn thì chạy lại script. Mở terminal mới cũng phải chạy lại.

Rồi chạy Terraform bình thường:

```powershell
cd terraform\bootstrap
terraform init
terraform apply -var="github_repo=trinhnam1537/lakehouse_ontology_project"
```

> Giá trị `github_repo` đi thẳng vào trust policy của role GitHub Actions.
> Điền sai thì CI không assume được role, và bạn chỉ phát hiện ở tuần sau
> khi workflow chạy. Đổi tên repo sau này thì chạy lại `terraform apply`
> với giá trị mới — không cần tạo lại role.
>
> **Trạng thái từng bước và cách chạy lại: xem [SETUP-LOG.md](SETUP-LOG.md).**

**Không** hardcode `profile = "fingraph"` vào provider block: làm vậy là gắn
code vào máy của bạn, và CI (dùng OIDC, không có profile nào) sẽ hỏng.

### Kiểm tra credential còn hạn không

```powershell
aws sts get-caller-identity
```

Ra ARN `assumed-role/TerraformAdmin/...` là còn dùng được.
Báo `ExpiredToken` thì chạy lại `. .\scripts\iam\assume.ps1`.

---

## Tóm tắt kết quả

```
namth (IAM user)
  ├── access key trên ổ đĩa  → chỉ có quyền sts:AssumeRole
  └── MFA bắt buộc
        └── assume ──> TerraformAdmin (role, AdministratorAccess)
                          └── credential sống 1 giờ
                                └── Terraform tạo hạ tầng

GitHub Actions
  └── OIDC (không key) ──> fingraph-github-actions (role)
                              └── do bootstrap/ tạo
```
