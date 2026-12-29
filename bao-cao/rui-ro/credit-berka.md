# Rủi ro tín dụng Berka: đặc trưng phẳng so với đặc trưng từ đồ thị tri thức (2026-12-29)

Bài toán: tại ngày giải ngân, dự đoán khoản vay có vấn đề (Berka status B: kết thúc chưa trả xong; D: đang chạy và nợ quá hạn). 682 khoản vay, 76 có vấn đề. Sinh bởi `python -m risk.credit_berka`.

| Nhóm | Nguồn | Nội dung |
|---|---|---|
| F0 | silver_berka | Điều khoản vay, tuổi tài khoản, số dư / dòng tiền / phạt lãi 90-180-365 ngày trước giải ngân, thuộc tính quận |
| G1 | track_a_onto | Sản phẩm đã giữ trước giải ngân, gộp lên lớp cha (subclass closure) |
| G2 | track_a_onto | Đồng sở hữu: người được ủy quyền, số khách trên tài khoản, số tài khoản của chủ |
| G3 | track_a_onto | Mạng đối tác `transfersTo` và liên đới với khoản vay đã đáo hạn trước mốc |
| G4 | track_a_onto | Tỉ lệ nợ xấu đã biết của quận / vùng (`locatedIn`, `partOf`) |

Tỉ lệ khoản vay có ít nhất một đặc trưng khác 0 trong nhóm: G1 100%, G2 100%, G3 82%, G4 90%. Cột rỗng hoặc hằng bị bỏ: `g2_owner_n_accounts`, `g3_known_bad_neighbors`, `g3_known_bad_share`.

## 1. Kiểm định chéo (10 lần × 5 fold, cùng fold cho mọi biến thể)

**lgbm**

| Biến thể | ROC-AUC | PR-AUC | Brier | Δ AUC so với F0 | p (AUC) | Δ PR-AUC | p (PR-AUC) |
|---|---:|---:|---:|---:|---:|---:|---:|
| F0 | 0,8907 ± 0,0475 | 0,6840 ± 0,0950 | 0,0608 ± 0,0113 | – | – | – | – |
| F0+G1 | 0,8933 ± 0,0473 | 0,6927 ± 0,0972 | 0,0602 ± 0,0115 | 0,0026 | 0,527 | 0,0087 | 0,323 |
| F0+G2 | 0,9060 ± 0,0400 | 0,7163 ± 0,0869 | 0,0568 ± 0,0109 | 0,0153 | 0,021 | 0,0322 | 0,009 |
| F0+G3 | 0,9056 ± 0,0405 | 0,7014 ± 0,0971 | 0,0590 ± 0,0122 | 0,0149 | 0,043 | 0,0173 | 0,284 |
| F0+G4 | 0,9026 ± 0,0400 | 0,7133 ± 0,0825 | 0,0570 ± 0,0100 | 0,0119 | 0,088 | 0,0293 | 0,088 |
| F0+G* | 0,9238 ± 0,0331 | 0,7407 ± 0,0859 | 0,0543 ± 0,0111 | 0,0331 | 0,002 | 0,0567 | 0,003 |
| G* (chỉ đồ thị) | 0,7744 ± 0,0499 | 0,3266 ± 0,0774 | 0,0920 ± 0,0078 | -0,1163 | 0,002 | -0,3574 | < 0,001 |

**logreg**

| Biến thể | ROC-AUC | PR-AUC | Brier | Δ AUC so với F0 | p (AUC) | Δ PR-AUC | p (PR-AUC) |
|---|---:|---:|---:|---:|---:|---:|---:|
| F0 | 0,8495 ± 0,0516 | 0,6295 ± 0,1033 | 0,1270 ± 0,0180 | – | – | – | – |
| F0+G1 | 0,8615 ± 0,0492 | 0,6309 ± 0,1044 | 0,1241 ± 0,0176 | 0,0120 | 0,089 | 0,0014 | 0,917 |
| F0+G2 | 0,8840 ± 0,0408 | 0,6640 ± 0,1020 | 0,1169 ± 0,0180 | 0,0345 | < 0,001 | 0,0345 | 0,003 |
| F0+G3 | 0,8806 ± 0,0452 | 0,6505 ± 0,1125 | 0,1166 ± 0,0172 | 0,0311 | 0,002 | 0,0210 | 0,341 |
| F0+G4 | 0,8710 ± 0,0452 | 0,6503 ± 0,1060 | 0,1180 ± 0,0159 | 0,0215 | 0,006 | 0,0208 | 0,201 |
| F0+G* | 0,9197 ± 0,0325 | 0,7091 ± 0,1075 | 0,0964 ± 0,0169 | 0,0702 | < 0,001 | 0,0796 | 0,004 |
| G* (chỉ đồ thị) | 0,8170 ± 0,0428 | 0,3647 ± 0,0871 | 0,1832 ± 0,0197 | -0,0325 | 0,311 | -0,2648 | < 0,001 |

p: corrected resampled t-test (Nadeau–Bengio) trên chênh lệch ghép cặp theo fold.

**Kiểm rò rỉ (xáo nhãn, F0+G\*):** lgbm AUC 0,456; logreg AUC 0,431 (kỳ vọng khoảng 0,5).

## 2. Chia theo thời gian (giải ngân trước 1997 để học, từ 1997 để kiểm)

Học 328 khoản (46 có vấn đề), kiểm 354 khoản (30 có vấn đề).

**lgbm**

| Biến thể | ROC-AUC | PR-AUC |
|---|---:|---:|
| F0 | 0,9260 | 0,6376 |
| F0+G1 | 0,9274 | 0,6164 |
| F0+G2 | 0,9324 | 0,6687 |
| F0+G3 | 0,9393 | 0,6420 |
| F0+G4 | 0,9235 | 0,6446 |
| F0+G* | 0,9512 | 0,6693 |
| G* (chỉ đồ thị) | 0,7055 | 0,2062 |

**logreg**

| Biến thể | ROC-AUC | PR-AUC |
|---|---:|---:|
| F0 | 0,9329 | 0,7875 |
| F0+G1 | 0,9400 | 0,7457 |
| F0+G2 | 0,9509 | 0,7987 |
| F0+G3 | 0,9350 | 0,7474 |
| F0+G4 | 0,9458 | 0,8029 |
| F0+G* | 0,9571 | 0,7927 |
| G* (chỉ đồ thị) | 0,7785 | 0,2043 |

## 3. Đặc trưng quan trọng (LightGBM, F0+G\*, tỉ trọng gain)

| Đặc trưng | Nhóm | Tỉ trọng |
|---|---|---:|
| `bal_min_365` | F0 | 13,1% |
| `bal_min_180` | F0 | 12,6% |
| `bal_min_90` | F0 | 7,7% |
| `n_90` | F0 | 5,2% |
| `payment_to_income` | F0 | 4,1% |
| `neg_365` | F0 | 4,0% |
| `bal_avg_90` | F0 | 4,0% |
| `bal_last` | F0 | 3,9% |
| `monthly_payment` | F0 | 3,9% |
| `g3_n_partners` | G3 | 3,5% |
| `g4_region_bad_rate` | G4 | 3,0% |
| `bal_std_365` | F0 | 2,9% |
| `g2_has_disponent` | G2 | 2,9% |
| `g4_district_bad_rate` | G4 | 2,7% |
| `acct_age_days` | F0 | 2,7% |

## Giới hạn

- Mẫu nhỏ (76 ca dương): độ lệch giữa các fold lớn, chỉ nên đọc chênh lệch kèm p.
- Nhãn không cùng tầm nhìn: khoản A/B đã kết thúc, khoản C/D đang chạy tới cuối 1998 (khoản cấp muộn có ít thời gian để quá hạn). Phép chia theo thời gian cho thấy ảnh hưởng của điều này.
- Liên đới (G3, G4) chỉ dùng khoản đã đáo hạn trước mốc nên rất thưa: Berka có ít khoản B và phần lớn đáo hạn sau 1997.
- Thông tin của G1–G4 về nguyên tắc cũng có trong silver: đóng góp đo được là của các đặc trưng QUAN HỆ mà đồ thị cho truy vấn chung (cây lớp, đồng sở hữu, đối tác, phân cấp địa lý), không phải dữ liệu mới. F0 là bộ đặc trưng phẳng thông thường, không cố ý bỏ sót.
- Bảng disp của Berka không có ngày: người được ủy quyền lấy `valid_from` = ngày mở tài khoản, nên G2 có thể chứa người được thêm SAU ngày giải ngân.
- Đối tác ngoài gần như không dùng chung giữa các khách Berka, nên liên đới nợ xấu qua đối tác (G3) gần như rỗng: phần G3 đóng góp chủ yếu là số đối tác / ngân hàng đối tác.
