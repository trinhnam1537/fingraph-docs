# Phát hiện rửa tiền theo kiểu hình đồ thị (`gold.aml_detect`)

Bản 17-12-2026. Code: repo ETL, `transforms/gold/aml_detect.py`, test `tests/transforms/test_aml_detect.py`. App: trang
*Tổng quan tuân thủ*, *Cảnh báo rửa tiền*, *Hồ sơ cảnh báo* (`apps/web/risk.py`, `apps/web/ui/src/pages/aml.tsx`).

## 1. Vì sao có job này

Phiếu giao nhiệm vụ cam kết *phát hiện rủi ro* và *đánh giá chất lượng phát hiện*. Trước job này, dữ liệu IBM AML đã có trên silver và
trên đồ thị tri thức, nhưng hệ thống chỉ **đếm nhãn có sẵn** của bộ dữ liệu, chưa tự phát hiện gì. Job này:

1. chạy 4 luật theo kiểu hình đồ thị trên giao dịch liên ngân hàng (`silver_aml.transfer`);
2. so cảnh báo với nhãn IBM: precision, recall theo từng giao dịch, và tỉ lệ **vụ** được phát hiện theo từng kiểu hình;
3. ghi cảnh báo và giao dịch của từng cảnh báo để người nghiệp vụ điều tra trên app.

Nhãn (`silver_aml.label`, `silver_aml.laundering_attempt`) **chỉ dùng để đánh giá**, không đi vào luật.

## 2. Bốn luật

Mỗi luật xét cửa sổ trượt `WINDOW_DAYS` ngày kết thúc ở ngày cảnh báo, chỉ dùng dữ liệu tới ngày đó (không nhìn tương lai).

| Luật | Điều kiện | Mức cao khi | Khớp kiểu hình IBM |
|---|---|---|---|
| `FAN_OUT` | Một tài khoản chuyển cho ≥ `FAN_MIN` tài khoản khác nhau | ≥ 2 × `FAN_MIN` | FAN-OUT |
| `FAN_IN` | Một tài khoản nhận từ ≥ `FAN_MIN` tài khoản khác nhau | ≥ 2 × `FAN_MIN` | FAN-IN |
| `CYCLE` | Tiền quay về sau 2 bước (u → v → u) hoặc 3 bước (u → m → v → u) | luôn cao | CYCLE |
| `SCATTER_GATHER` | u chuyển qua ≥ `SG_MIN` trung gian khác nhau rồi cùng dồn về v | ≥ 2 × `SG_MIN` | SCATTER-GATHER (một phần BIPARTITE) |

Luật tổng hợp khi đánh giá: `ANY_RULE` (bất kỳ luật nào), `MULTI_RULE_2` (giao dịch dính từ 2 luật trở lên).

**Gộp cảnh báo.** Các ngày cảnh báo liên tiếp của cùng một khoá (tài khoản, hoặc cặp tài khoản với CYCLE, SCATTER_GATHER) gộp thành
**một** cảnh báo (`alert_from` → `alert_date`). Nếu không gộp, một đợt hoạt động 3 ngày sẽ sinh ra 3 cảnh báo gần như trùng nhau.

**Tài khoản hub.** Tài khoản có > `HUB_MAX` đối tác (vào + ra) trong một ngày bị loại khỏi phần tìm đường 2 bước (CYCLE,
SCATTER_GATHER). Không loại thì phép nối hai bước nổ trên 32 triệu giao dịch. FAN_OUT, FAN_IN vẫn xét hub.

**Độ phân giải thời gian là ngày.** Thứ tự các giao dịch trong cùng một ngày không được xét.

| Tham số (`--KHOA`) | Mặc định | Ý nghĩa |
|---|---|---|
| `WINDOW_DAYS` | 3 | Độ dài cửa sổ trượt |
| `FAN_MIN` | 5 | Số đối tác tối thiểu cho FAN_OUT / FAN_IN |
| `SG_MIN` | 3 | Số trung gian tối thiểu cho SCATTER_GATHER |
| `HUB_MAX` | 50 | Ngưỡng hub |
| `EVAL_FROM`, `EVAL_TO` | ngày đầu + (W − 1), ngày cuối | Kỳ đánh giá (bỏ cửa sổ đầu chưa đủ W ngày) |

## 3. Bảng ra (`track_a_gold`, ghi đè mỗi lần chạy)

| Bảng | Một dòng là | Dùng ở |
|---|---|---|
| `aml_alert` | một cảnh báo: luật, mức, tài khoản (+ đối tác), khoảng ngày, số giao dịch, số nhãn rửa tiền, kiểu hình IBM gặp trong cảnh báo | Danh sách cảnh báo |
| `aml_alert_txn` | một giao dịch của một cảnh báo (phân vùng theo `rule`) | Hồ sơ điều tra |
| `aml_rule_eval_summary` | luật × mức: n, tp, fp, fn, precision, recall, f1, tỉ lệ cảnh báo, số cảnh báo, tham số | Tổng quan tuân thủ |
| `aml_rule_eval_typology` | luật × kiểu hình IBM: số vụ, số vụ phát hiện, recall | Tổng quan tuân thủ |

Một vụ được tính là **phát hiện** khi có ít nhất một giao dịch của vụ nằm trong cảnh báo của luật đó.

Quyền: persona analyst có SELECT wildcard trên `track_a_gold` và `silver_aml`, nên app đọc được ngay, không phải sửa Lake Formation.
Role `transforms` (job `gold-spark`) đọc mọi database của pipeline và ghi `track_a_gold`.

## 4. Chạy

Chạy tay, như `gold.card_fraud_eval`, không có lịch. Cần credential còn hạn (`. .\scripts\iam\assume-all.ps1` ở repo hạ tầng).

```powershell
aws glue start-job-run --profile fg-de-mcp --job-name fingraph-dev-gold-spark `
  --arguments '{\"--TRANSFORM\":\"gold.aml_detect\"}' `
  --number-of-workers 4 --worker-type G.2X
# Theo dõi: Glue → Job runs; log in ra precision / recall từng luật ở cuối
```

### Lần chạy thật đầu tiên (23-12-2026)

Run `jr_dafafb89…`, 4 × G.2X, **383 giây**, SUCCEEDED. Tham số mặc định: `WINDOW_DAYS = 3`, `FAN_MIN = 5`, `SG_MIN = 3`, `HUB_MAX = 50`.
Đánh giá trên 23.931.663 giao dịch, 03-01 → 16-01-2023, 28.703 giao dịch rửa tiền. Đọc bằng persona analyst: được.

**Số cảnh báo** (`aml_alert`):

| Luật | high | medium |
|---|---|---|
| CYCLE | 15.343 | |
| FAN_IN | 16.968 | 49.153 |
| FAN_OUT | 7.699 | 107.058 |
| SCATTER_GATHER | 1 | 271 |

**Theo vụ** (`aml_rule_eval_typology`, luật bất kỳ): bắt được 63–89% số vụ tuỳ kiểu hình. Cao nhất SCATTER-GATHER 89%, GATHER-SCATTER 89%,
FAN-IN 83%, FAN-OUT 81%; thấp nhất RANDOM 63%, CYCLE 68%.

**Theo giao dịch** (`aml_rule_eval_summary`):

| Luật | precision | recall | Ghi chú |
|---|---|---|---|
| SCATTER_GATHER (high) | 0,86 | 0,0004 | Rất chính xác nhưng hiếm |
| SCATTER_GATHER (any) | 0,47 | 0,02 | |
| CYCLE | 0,094 | 0,082 | Gấp khoảng 80 lần tỉ lệ nền (0,12%) |
| FAN_IN | 0,009 | 0,25 | |
| FAN_OUT | 0,001 | 0,32 | Đánh dấu 30% giao dịch: quá rộng |
| Luật bất kỳ | 0,002 | 0,58 | |
| Từ 2 luật trở lên | 0,018 | 0,071 | |

**Đọc kết quả, nói thẳng khi demo:**
- Luật kiểu hình **bắt được phần lớn các vụ**: điều tra viên thường tìm thấy ít nhất một giao dịch của vụ trong danh sách.
- Ở mức giao dịch thì **báo nhầm rất nhiều**, nhất là FAN_OUT và FAN_IN: tài khoản hub hợp lệ (doanh nghiệp trả lương, thu tiền) cũng
  có hình rải ra / gom vào. Danh sách dùng để **xếp thứ tự điều tra**, không phải để chặn giao dịch.
- Việc tiếp: nâng `FAN_MIN`, giảm `HUB_MAX`, hoặc chỉ giữ FAN_* khi trùng luật khác. Ghi tham số cùng con số mỗi lần đổi.
- Khi demo, lọc **mức cao** và mở một cảnh báo **CYCLE** hoặc **SCATTER_GATHER**: chính xác hơn hẳn.

Nếu job chậm hoặc hết bộ nhớ ở lần sau:

1. giảm `HUB_MAX` (ví dụ 20): ít đường hai bước hơn;
2. giảm `WINDOW_DAYS` xuống 2;
3. tăng worker (`--number-of-workers 8`).

Đổi tham số thì kết quả đổi: ghi lại tham số cùng con số khi đưa vào báo cáo (bảng summary đã lưu kèm tham số).

## 5. Màn hình trên app

| Trang | Đường dẫn | Nội dung |
|---|---|---|
| Tổng quan tuân thủ | `/tuan-thu` | Số vụ đã biết, luật bắt được bao nhiêu, cấm vận chờ duyệt; bảng chất lượng 4 luật; tỉ lệ vụ phát hiện theo kiểu hình; gian lận thẻ |
| Cảnh báo rửa tiền | `/canh-bao` | 200 cảnh báo mới nhất, lọc theo kiểu hình và mức |
| Hồ sơ cảnh báo | `/canh-bao/<id>` | Sơ đồ dòng tiền giữa các tài khoản, chủ sở hữu (pháp nhân), toàn bộ giao dịch, đối chiếu nhãn |

Mỗi lần mở hồ sơ ghi audit `aml_alert_view` (ai, cảnh báo nào). Bảng chưa dựng thì app báo "chưa có cảnh báo" thay vì lỗi.

## 6. Giới hạn (nói thẳng khi bảo vệ)

- **Luật, không phải mô hình học máy.** Luật dễ giải thích và kiểm toán, nhưng recall thấp ở kiểu hình không có luật riêng
  (STACK, BIPARTITE, RANDOM). Bảng theo kiểu hình cho thấy rõ điều này. Hướng tiếp theo: học có giám sát trên đặc trưng đồ thị
  (bậc, số vòng, số đường hai bước) hoặc GNN, đánh giá trên cùng bảng.
- **Dữ liệu tổng hợp.** IBM AML là dữ liệu mô phỏng, có nhãn đầy đủ. Ngân hàng thật không có nhãn cho mọi giao dịch; kết luận do người
  điều tra đưa ra.
- **Chưa lưu kết luận điều tra.** Người dùng xem được hồ sơ nhưng chưa ghi "nghi vấn thật / báo nhầm". Muốn làm thì cần bảng lưu
  (DynamoDB hoặc Iceberg) và quyền ghi, là việc của hạ tầng.
- Precision tính theo giao dịch: một cảnh báo FAN_OUT trên tài khoản doanh nghiệp trả lương sẽ kéo nhiều giao dịch bình thường vào
  phần báo nhầm.
