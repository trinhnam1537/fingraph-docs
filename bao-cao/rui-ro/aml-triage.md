# Lọc cảnh báo rửa tiền bằng ngữ cảnh đồ thị tri thức (2026-12-29)

196.493 cảnh báo của 4 luật (`gold.aml_alert`, 2023-01-01 – 2023-01-16), 7.346 cảnh báo có ít nhất một giao dịch rửa tiền (precision cấp cảnh báo 3,7%). Học trên cảnh báo trước 2023-01-10, kiểm từ ngày đó: học 89.236 (2.874 dương), kiểm 107.257 (4.472 dương). 100,0% tài khoản bị cảnh báo khớp được node trên đồ thị. Sinh bởi `python -m risk.aml_triage`.

| Nhóm | Nguồn | Nội dung |
|---|---|---|
| R0 | gold | Luật, mức, score, số giao dịch / cạnh, độ dài, số luật cùng bắn, số cảnh báo trước đó |
| O1 | track_a_onto | Đối tác cùng pháp nhân (`isHeldBy`) |
| O2 | track_a_onto | Hồ sơ pháp nhân (`n_accounts`, `entity_type`), cỡ ngân hàng (`atBank`) |
| O3 | track_a_onto | Đối tác đã có `transfersTo` trước cửa sổ cảnh báo |
| O4 | track_a_onto | Tài khoản / chủ / đối tác dính vụ (`involvedIn`) đã kết thúc trước cửa sổ |

## 1. Xếp hạng trên tập kiểm (LightGBM, trung bình 3 seed)

| Cách xếp | PR-AUC | P@1.000 | P@5.000 | P@10.000 | Vụ bắt được @1.000 | @5.000 | Cảnh báo cần xem để giữ 90% số vụ |
|---|---:|---:|---:|---:|---:|---:|---:|
| Luật hiện tại (mức, score) | 0,0752 | 11,8% | 8,2% | 8,2% | 0,2% | 5,2% | 62.443 (58,2%) |
| R0 | 0,1914 | 60,4% | 16,9% | 9,6% | 35,8% | 48,8% | 72.864 (67,9%) |
| R0+O1 | 0,1977 | 61,2% | 17,3% | 10,1% | 38,3% | 49,2% | 71.215 (66,4%) |
| R0+O2 | 0,2537 | 72,6% | 21,8% | 14,1% | 47,2% | 60,2% | 53.571 (49,9%) |
| R0+O3 | 0,2513 | 64,0% | 22,2% | 14,5% | 38,9% | 59,5% | 38.950 (36,3%) |
| R0+O4 | 0,2549 | 80,9% | 20,5% | 11,2% | 44,9% | 53,2% | 66.085 (61,6%) |
| R0+O* | 0,3741 | 93,7% | 32,5% | 19,9% | 52,4% | 75,2% | 19.176 (17,9%) |
| R0+O1+O3+O4 | 0,3199 | 87,1% | 25,5% | 16,0% | 48,6% | 63,5% | 35.465 (33,1%) |
| O* (chỉ đồ thị) | 0,3451 | 88,5% | 29,6% | 18,9% | 47,7% | 66,1% | 48.875 (45,6%) |

Tỉ lệ nền trên tập kiểm: 4,2%; 1.776 vụ IBM có giao dịch nằm trong cảnh báo của tập kiểm. Chênh PR-AUC (R0+O\* − R0), CI 95% bootstrap theo tài khoản: [0,1712; 0,1936]. Kiểm rò rỉ (học trên nhãn xáo, R0+O\*): PR-AUC 0,0350 (kỳ vọng xấp xỉ tỉ lệ nền).

## 2. Luật thuần ontology: bỏ cảnh báo mà mọi đối tác cùng chủ

Bỏ 102 cảnh báo (0,1% tập kiểm), trong đó 4 cảnh báo dương. Precision 4,2% → 4,2%; mất 0 / 1.776 vụ (vụ chỉ nằm trong các cảnh báo bị bỏ).

## 3. Đặc trưng quan trọng (R0+O\*, tỉ trọng gain trên tập học)

| Đặc trưng | Nhóm | Tỉ trọng |
|---|---|---:|
| `o2_party_n_acc` | O2 | 13,9% |
| `o2_cp_party_n_acc_mean` | O2 | 13,2% |
| `o2_bank_n` | O2 | 11,8% |
| `n_txn` | R0 | 10,8% |
| `rule_fan_out` | R0 | 8,1% |
| `o3_known_rel_share` | O3 | 7,3% |
| `n_edges` | R0 | 7,1% |
| `o4_cp_known_case_share` | O4 | 5,3% |
| `score` | R0 | 5,0% |
| `sev_high` | R0 | 3,8% |
| `dur_days` | R0 | 2,9% |
| `rule_fan_in` | R0 | 2,4% |
| `n_rules_account` | R0 | 2,1% |
| `o4_acct_known_case` | O4 | 2,1% |
| `n_prior_alerts` | R0 | 0,9% |

## Giới hạn

- O2 (số tài khoản của pháp nhân, cỡ ngân hàng) là thuộc tính tĩnh, mạnh nhất nhưng dễ phản ánh cách bộ sinh dữ liệu IBM tạo pháp nhân rửa tiền, chưa chắc khái quát sang ngân hàng thật. Dòng R0+O1+O3+O4 là kết quả chỉ dựa trên đặc trưng quan hệ.
- IBM AML là dữ liệu tổng hợp, chỉ 16 ngày: lịch sử trước cửa sổ (O3, O4) ngắn, nhất là các ngày đầu.
- O4 giả định vụ đã kết thúc thì đã được xác nhận. Ở ngân hàng thật, kết luận điều tra đến muộn hơn.
- Nhãn cảnh báo dương khi có ÍT NHẤT một giao dịch rửa tiền; cảnh báo lớn (FAN_OUT nhiều giao dịch) dễ dương hơn.
- Thông tin của O1–O4 cũng có ở silver_aml: đóng góp đo được là của các đặc trưng quan hệ (chủ sở hữu, lịch sử quan hệ, vụ đã biết) mà đồ thị cho truy vấn chung.
