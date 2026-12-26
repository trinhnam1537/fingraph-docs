# Runbook: tắt / khởi động lại hệ thống FinGraph cho demo

Tự chạy được từ đầu đến cuối, không cần trợ giúp. Mọi lệnh chạy trong PowerShell, từ thư mục repo hạ tầng:

```powershell
cd D:\hust_materials\Do_an_Trinh_hai_nam\Hai_nam_graduation_project
git switch main; git pull       # script vận hành theo bản trên main (vd. assume-all ở scripts\iam\ từ 13-12)
```

## 0. Trạng thái hiện tại (25-12-2026)

| Thành phần | Trạng thái | Ghi chú |
|---|---|---|
| Streaming thẻ (producer, kafka-sink, ClickHouse ingest) | **TẮT** | Cờ `TAT`, lag 0 (25-12) |
| Máy portal `fingraph-dev-portal` | **Đang chạy** | Link CloudFront 200 |
| Neptune `fingraph-dev-graph` | **TẮT** (stopped 24-12) | AWS tự bật lại sau 7 ngày dừng |
| Lịch gợi ý tuần `fingraph-dev-recsys-weekly` | **ENABLED** (25-12) | Chủ nhật 22:00 giờ VN; mỗi vòng thay gợi ý đang phục vụ. Cần số liệu đứng yên thì `mlops.ps1 schedule off` |
| Lịch batch `corebank_*` | **Tắt** (từ 10-20) | Chạy tay khi cần |
| Máy Kafka `fingraph-dev-kafka` | **Đang chạy** | Dựng lại 25-12 (spot bị thu hồi 23-12). Giữ Redpanda, Postgres core banking, ClickHouse, Grafana. Không tắt máy này |

### Hạn phải nhớ

| Hạn | Việc | Vì sao |
|---|---|---|
| **trước 31-12** | `.\scripts\neptune-session.ps1 stop -Profile fingraph-mcp` | Neptune dừng quá 7 ngày thì AWS tự bật lại (~0,14 USD/giờ) |

## 1. Nạp credential (luôn làm đầu tiên)

```powershell
. .\scripts\iam\assume-all.ps1     # có dấu chấm ở đầu; hỏi mã MFA cho từng role, credential sống tối đa 12 giờ
```

Ghi các profile `fingraph-mcp` (TerraformAdmin), `fg-de-mcp`, `fg-analyst-mcp`, `fg-client2-mcp`. Mỗi role cần **một mã MFA
mới**: chờ mã đổi (~30 giây) rồi mới nhập mã tiếp.

Lệnh nào bị **treo** không in gì, hoặc báo `ExpiredToken`, thì credential đã hết hạn: chạy lại bước này.

## 2. Kiểm trạng thái

```powershell
# Hai máy EC2 (ID máy Kafka ĐỔI mỗi lần spot bị thay: luôn tra theo tag, không chép ID cũ trong tài liệu)
aws ec2 describe-instances --profile fingraph-mcp --filters "Name=tag:Name,Values=fingraph-dev-*" `
  --query "Reservations[].Instances[].[InstanceId,Tags[?Key=='Name']|[0].Value,State.Name]" --output table

.\scripts\portal.ps1 status -Profile fingraph-mcp
.\scripts\neptune-session.ps1 status -Profile fingraph-mcp
.\scripts\mlops.ps1 schedule -Profile fingraph-mcp     # chỉ xem, không đổi
```

Biến `$K` (ID máy Kafka) dùng ở các mục sau:

```powershell
$K = aws ec2 describe-instances --profile fingraph-mcp --filters "Name=tag:Name,Values=fingraph-dev-kafka" "Name=instance-state-name,Values=running" --query "Reservations[0].Instances[0].InstanceId" --output text
$K    # phải ra i-0..., không phải None
```

Hàm gửi lệnh lên máy Kafka. PowerShell 5.1 làm vỡ JSON khi truyền thẳng cho `aws.exe`, nên hàm này ghi ra file tạm:

```powershell
function Invoke-Kafka([string[]]$Cmds) {
    $f = "$env:TEMP\fg-ssm.json"
    @{ commands = $Cmds } | ConvertTo-Json -Compress | Out-File -Encoding ascii $f
    $id = aws ssm send-command --profile fingraph-mcp --instance-ids $K --document-name AWS-RunShellScript `
          --parameters "file://$f" --timeout-seconds 600 --query Command.CommandId --output text
    do { Start-Sleep 5; $s = aws ssm get-command-invocation --profile fingraph-mcp --command-id $id --instance-id $K --query Status --output text }
    while ($s -in 'Pending','InProgress','Delayed')
    aws ssm get-command-invocation --profile fingraph-mcp --command-id $id --instance-id $K `
        --query "[Status,StandardOutputContent,StandardErrorContent]" --output text
}

Invoke-Kafka @("sudo /opt/fingraph/bin/streaming.sh status")
```

## 3. Khởi động lại cho demo

Thứ tự và thời điểm, tính ngược từ giờ demo:

| Khi nào | Việc | Lệnh |
|---|---|---|
| −60 phút | Credential | Mục 1 |
| −45 phút | Bật streaming (dashboard cần ≥ 30 phút số liệu) | Mục 3.1 |
| −40 phút | Bật máy app | Mục 3.2 |
| −30 phút | Bật Neptune, **chỉ khi** demo phần đồ thị AML | Mục 3.3 |
| −10 phút | Mở Grafana, Redpanda Console, lấy mật khẩu | Mục 3.4 |
| −5 phút | Bấm thử từng tab | Mục 4 |

**Không** bật lại lịch gợi ý tuần và **không** chạy `mlops.ps1 run / approve / rollback` trước demo: số gợi ý sẽ đổi.

### 3.1 Streaming thẻ

```powershell
Invoke-Kafka @("sudo /opt/fingraph/bin/streaming.sh start", "sleep 60", "sudo /opt/fingraph/bin/streaming.sh status")
```

Đạt khi: `co: BAT`, `fingraph-cards-stream.service enabled / active`, `fingraph-kafka-sink.timer enabled / active`,
`ClickHouse ingest MV: 1`, lag `fingraph-rt-clickhouse` nhỏ (vài chục trở xuống).

Lỗi thì xem log:

```powershell
Invoke-Kafka @("journalctl -u fingraph-cards-stream -n 20 --no-pager", "journalctl -u fingraph-kafka-sink -n 20 --no-pager")
```

### 3.2 Portal

```powershell
.\scripts\portal.ps1 start -Profile fingraph-mcp    # chờ máy lên + SSM Online, container cần thêm ~1 phút
.\scripts\portal.ps1 ui -Profile fingraph-mcp       # link công khai đang phục vụ giao diện nào (web = app React)
```

- Link công khai: `https://d2il2y4c8nvtmr.cloudfront.net`, đăng nhập Cognito + MFA. **Một app duy nhất**, chế độ theo nhóm của tài khoản:
  `staff` (Nhân viên), `data-platform` (Nền tảng dữ liệu, có trang Giám sát), `customer` (Khách hàng, gắn `custom:client_id`).
- Xem tài khoản: `.\scripts\portal-user.ps1 list`. Tạo tài khoản khách cho demo:
  `.\scripts\portal-user.ps1 add -Email <email> -Group customer -ClientId 2` (mật khẩu tạm gửi về email đó).
- Portal Streamlit trên máy (`localhost:8503`) và giao diện nội bộ `portal.ps1 open` **đã bỏ** từ 23-12.

### 3.3 Neptune (tuỳ chọn)

```powershell
.\scripts\neptune-session.ps1 start -Profile fingraph-mcp    # ~5–10 phút
.\scripts\neptune-session.ps1 status -Profile fingraph-mcp   # đạt khi: available
```

### 3.4 Grafana và Redpanda Console

Mỗi lệnh chạy trong **một cửa sổ PowerShell riêng** và giữ cửa sổ đó mở. Mỗi cửa sổ mới phải gán lại `$K` (mục 2).

```powershell
# Cửa sổ C: Grafana -> http://localhost:3000/grafana/ (từ 12-24; trước đó http://localhost:3000), user admin
# Từ 12-25 (đã phát hành): không cần cửa sổ này, mở https://d2il2y4c8nvtmr.cloudfront.net/grafana/ hoặc Workspace > Streaming
aws ssm start-session --profile fingraph-mcp --target $K --document-name AWS-StartPortForwardingSession --parameters "portNumber=3000,localPortNumber=3000"

# Cửa sổ D: Redpanda Console -> http://localhost:8080
aws ssm start-session --profile fingraph-mcp --target $K --document-name AWS-StartPortForwardingSession --parameters "portNumber=8080,localPortNumber=8080"
```

Đạt khi cửa sổ in `Waiting for connections...`. Đường hầm tự đóng sau khoảng 20 phút không dùng: đóng thì chạy lại lệnh.

Mật khẩu `admin` của Grafana nằm trên máy, sống qua các lần thay máy spot. Lấy trước, **không** lấy trên màn chiếu:

```powershell
Invoke-Kafka @("sudo cat /data/realtime-secrets/grafana_admin_password")
```

## 4. Kiểm trước giờ demo

| Tab | Mở | Đạt khi |
|---|---|---|
| A | `https://d2il2y4c8nvtmr.cloudfront.net`, tài khoản `staff` | Trang chủ có số liệu, không có menu Giám sát |
| B | Cùng link, trình duyệt khác, tài khoản `data-platform` | Có menu Giám sát, tab Nhật ký truy cập có dòng |
| B2 | Cùng link, trình duyệt thứ ba, tài khoản `customer` | Chỉ 2 trang, thanh bên ghi "KH 2" |
| C | `http://localhost:3000/grafana/` (hoặc `<link app>/grafana/`) → dashboard "Gian lận thẻ — realtime" | Số giao dịch/phút > 0, có cảnh báo |
| D | `http://localhost:8080` → Consumer Groups | `fingraph-rt-clickhouse` lag ≈ 0 |
| E, F | AWS Console: Step Functions `fingraph-dev-job-runner`, S3 `fingraph-lakehouse-dev-439024108643` | Mở được |

Kiểm phân quyền Lake Formation: `..\portal-venv\Scripts\python.exe scripts\lf-check.py` → 17/17.

## 5. Tắt sau demo

```powershell
Invoke-Kafka @("sudo /opt/fingraph/bin/streaming.sh stop", "sudo /opt/fingraph/bin/streaming.sh status")   # đạt: co: TAT, ingest MV: 0
.\scripts\portal.ps1 stop -Profile fingraph-mcp
.\scripts\neptune-session.ps1 stop -Profile fingraph-mcp      # nếu đã bật
```

Đóng các cửa sổ port forward (C, D). Ghi ngày tắt vào bảng mục 0 và tính lại hai hạn.

## 6. Gặp lỗi

| Triệu chứng | Nguyên nhân hay gặp | Xử lý |
|---|---|---|
| Lệnh `aws` treo, không in gì | Profile có MFA (`fingraph`, `fg-de`) đang chờ nhập mã; hoặc credential hết hạn | Dùng profile `*-mcp`; chạy lại mục 1 |
| `start-session` báo `TargetNotConnected` / `InvalidInstanceId` | Dùng ID máy cũ (máy spot đã bị thay) | Gán lại `$K` theo tag (mục 2) |
| `localhost:3000` không kết nối được | Đường hầm chưa mở, hoặc đã đóng cửa sổ, hoặc tự đóng vì không dùng | Chạy lại lệnh mục 3.4 |
| Grafana báo sai mật khẩu | Lấy mật khẩu cũ | Lấy lại bằng lệnh ở mục 3.4 |
| Dashboard trống | Streaming bật chưa đủ lâu, hoặc chưa bật | Mục 3.1, chờ thêm |
| Link CloudFront báo 502/504 | Máy portal tắt, hoặc container chưa lên | `portal.ps1 status`, chờ ~1 phút; xem `portal.ps1 logs` |
| `portal.ps1` báo credential hết hạn | Profile mặc định `fg-de-mcp` hết hạn | Thêm `-Profile fingraph-mcp`, hoặc chạy lại mục 1 |
| `send-command` báo lỗi `Unknown options` | Truyền JSON thẳng trong PowerShell 5.1 | Dùng hàm `Invoke-Kafka` (mục 2) |

Tham khảo thêm: [KICH-BAN-DEMO.md](../etl/KICH-BAN-DEMO.md), [KICH-BAN-DEMO-LAKEHOUSE.md](../etl/KICH-BAN-DEMO-LAKEHOUSE.md),
[SETUP-LOG.md](SETUP-LOG.md).
