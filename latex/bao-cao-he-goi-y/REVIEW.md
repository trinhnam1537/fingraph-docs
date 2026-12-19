# Review báo cáo IT4613: việc cần sửa theo chương

Người review: góc nhìn senior AI engineer (lý thuyết, toán, tham số, mô hình, văn phong).
Đối chiếu với: `bao-cao/recsys/v2/reports/{santander,corebank}/*.md`, `etl/RECSYS-V2.md`,
mã `banking_lakehouse_etl/recsys/v2/model.py`.

Mức: **[P0]** sai hoặc nói quá bằng chứng, hội đồng sẽ bắt; **[P1]** thiếu, mơ hồ, lệch thuật ngữ;
**[P2]** văn phong, trình bày. Trạng thái: ⬜ chưa sửa · ✅ đã sửa (người review đánh dấu sau khi đọc lại).

Cập nhật lần cuối: 15/12/2026, sau commit `7450190` (đã viết ch.1, 2, 3).

---

## Việc xuyên suốt (sửa một lần, áp cho mọi chương)

| | Mức | Việc | Chỗ |
|---|---|---|---|
| ✅ | P0 | **Bỏ chữ "đa nhiệm".** Một LightGBM nhị phân trên bảng dài với `product` là biến phân loại là mô hình *gộp* (pooled / global model), không phải học đa nhiệm. Gọi: "mô hình nhị phân dùng chung cho mọi sản phẩm (dạng dài)". Tên `multitask` trong log mã nguồn không cần theo. | c1 bảng RQ, bảng 1.2; c3 §3.2 tiêu đề đoạn; c4 §4.2.2; tóm tắt; phân công |
| ✅ | P0 | **RQ1 đo giá của *cách đặt bài toán*, không phải giá của *hiệu chỉnh*.** Số liệu: v2 xếp theo xác suất đã hiệu chỉnh MAP@3 0,8577 > xếp theo điểm thô 0,8547. Hiệu chỉnh không làm mất độ chính xác; khoảng 0,0064 là chênh giữa mô hình dạng dài và softmax. | c1 dòng 58, 123; c5 §5.1; c6; tóm tắt |
| ✅ | P0 | **Thiếu đối chứng hai tầng (hurdle).** c3 dòng 61 đã chứng minh q_i = p_i / Σ_j p_j, nên P(có mua) × softmax cũng cho xác suất biên dùng được cho chiến dịch. Hội đồng sẽ hỏi. Hoặc chạy thêm (một LightGBM nhị phân P(có mua) nhân với `kaggle_multiclass`), hoặc ghi rõ vào hạn chế và hướng phát triển. | c3 §3.2; c5 §5.1; c6 |
| ✅ | P0 | **Không nói "dưới 0,001 ở cả 22 sản phẩm" như bằng chứng hiệu chỉnh tốt.** Tỉ lệ nền 0,0005%–1,3% nên ECE nhỏ là đương nhiên: trước isotonic đã có 19/22 sản phẩm < 0,001; `deco`, `deme` có 0 lượt mua. Sau isotonic ECE *tăng* ở `nomina`, `ctma`, `ctop`, `reca` (0,00017 → 0,00062); `ctju` Brier sau (0,00005) tệ hơn dự đoán hằng số (0,00004). | c1 dòng 124; c5 §5.1; tóm tắt |
| ✅ | P0 | **Phân biệt "lý do không nêu thuộc tính nhạy cảm" với "mô hình không dùng".** Santander dùng `age` (gain 0,020); luật thẻ junior theo tuổi; `explain_eval.md`: 30,8% tỉ trọng SHAP ở gợi ý hạng 1 là đặc trưng nhạy cảm hoặc bối cảnh. c2 dòng 270–272 đã viết đúng; c1 dòng 33–34 phải sửa theo. | c1 §1.1; c5 §5.3 |
| ✅ | P1 | **Thống nhất tháng** (c4 đã khớp bảng 2.5). `offline.md` ghi "tháng 2016-04-01" (tháng đặc trưng), c4 ghi "tháng nhãn 2016-05". Định nghĩa một lần ở c2 (đã có bảng 2.5) rồi mọi chú thích ghi "tháng đặc trưng 04/2016, nhãn 05/2016". | c4 bảng 4.1 |
| ✅ | P1 | **Một nguồn số cho core banking.** MAP@3 không KG: 0,8985 (`kge.md`, 3 seed) và 0,8943 (`compare.md`, `offline.md`, champion raw). Chọn một, ghi chú nguồn. Champion core banking xếp theo điểm **thô**, Santander theo điểm **đã hiệu chỉnh**: nói rõ. | c1 dòng 128; c4; c5 §5.3 |
| ✅ | P1 | **Mọi số từ nhiều seed ghi kèm ± độ lệch chuẩn** (KG: 0,8807 ± 0,0192). Mọi chênh lệch giữa hai mô hình ghi kèm CI. | c1, c5 |
| ✅ | P2 | Dùng nhất quán "điểm phần trăm" cho chênh lệch tỉ lệ (c1 dòng 129: "20 điểm Hit@1"). | c1 |

---

## Chương 1. Giới thiệu (đã viết)

| | Mức | Dòng | Việc |
|---|---|---|---|
| ✅ | P0 | đóng góp (ii) | **Sai số mới sau `ad65f9f`:** "27% và 43% số khách trong nhóm này mua". Theo `offline.md` §7: thẻ tín dụng 487/1.778 = 27,4% (đúng); nhận lương qua tài khoản (`nomina`) 665/1.757 = **37,8%**, không phải 43% (0,43 là PR-AUC). Sửa thành "27% và 38%". |
| ✅ | P2 | 26–31 | `kweon2017santander` là repo tái hiện lời giải, nguồn yếu cho nhận định "cách phát biểu phổ biến". Nên trích thêm bài thảo luận lời giải hạng nhất trên diễn đàn Kaggle, hoặc viết "một cách phát biểu thường gặp". Kiểm lại: lời giải hạng hai (Van de Wiele) có đúng là mô hình nhị phân theo từng sản phẩm không. |
| ✅ | P0 | 123–126 | Viết lại đóng góp (ii) theo hai mục P0 xuyên suốt về RQ1 và ECE. Gợi ý: "Cách phát biểu cho xác suất biên tốn 0,0064 MAP@3 [0,0026; 0,0104] so với softmax kiểu Kaggle; xác suất sau isotonic dùng được để chọn khách cho chiến dịch: nhóm 1% điểm cao nhất có tỉ lệ mua thẻ tín dụng gấp 58 lần chọn ngẫu nhiên." |
| ✅ | P0 | 129–130 | "hỗ trợ khách mới" **chưa có thí nghiệm**: TransE chỉ được chấm trên khách đã có node (transductive). Bỏ cụm này, hoặc thêm thí nghiệm khách chưa có cạnh giữ sản phẩm trong lát. |
| ✅ | P0 | 135–136 | "khoảng tin cậy chứa đúng hệ số thật, nhờ vậy phương pháp đo được kiểm chứng": chỉ một lần chạy; hạng 1 ước lượng 1,84 so với thật 2,50 (thấp 26%); hạng 2 CI [1,21; 10,57]; hạng 3 không ước lượng được. Đổi thành "nhất quán với hệ số thật trong một lần chạy", hoặc chạy lặp nhiều seed và báo độ phủ của CI (mong đợi khoảng 95%). |
| ✅ | P1 | 105, bảng 1.2 | TransE không phải "gợi ý dựa trên tri thức" theo nghĩa Burke/Ricci (dựa trên ràng buộc). Tách hai dòng: "Dựa trên tri thức: luật đủ điều kiện (SHACL)" và "Dựa trên KG embedding: TransE". Khớp với c3 §3.1, nơi chính chương 3 đã định nghĩa đúng. |
| ✅ | P1 | 131 | "các mô hình lọc cộng tác thuần đều suy biến": LightGCN *không* suy biến (15,5% hạng 1 khác độ phổ biến) nhưng *kém hơn* (MAP@3 −0,046). Sửa: "suy biến về độ phổ biến hoặc kém hơn nó". |
| ✅ | P1 | 125–126 | Lift 58–60 lần: nói rõ là hai sản phẩm nhiều lượt mua nhất; trần của lift@1% là 100 khi tỉ lệ nền < 1%; có thể kèm precision@1% (thẻ tín dụng 27,4%). |
| ✅ | P1 | 26–29 | "Các lời giải đứng đầu… softmax chỉ trên dòng có mua" cần trích dẫn (bài chia sẻ của đội đứng đầu hoặc kernel Kaggle). Lặp lại ở c3 dòng 54. |
| ✅ | P1 | 15–16 | "khoảng 930 nghìn khách ở tháng cuối" nhưng tập kiểm thử 184.885: thêm vế "kiểm thử trên mẫu 20% khách" hoặc trỏ tới bảng 2.5. |
| ✅ | P2 | 29, 36, 46, 49 | "Câu hỏi đặt ra là" ×2, "câu hỏi xuyên suốt" ×2: đổi một chỗ mỗi cặp. |
| ✅ | P2 | 48 | "Mục tiêu không phải… Mục tiêu là…" (mẫu đối lập): gộp thành một câu khẳng định. |
| ✅ | P2 | 92 | Câu "Mỗi mô hình có một vai trò riêng trong thí nghiệm." thừa (bảng đã có cột Vai trò). |
| ✅ | P2 | 11 | "Hệ gợi ý là công cụ tự nhiên cho bài toán này": bỏ "tự nhiên". |

## Chương 2. Dữ liệu và yêu cầu (đã viết)

| | Mức | Dòng | Việc |
|---|---|---|---|
| ✅ | P0 | 49–50 | **Sai số liệu:** "cao nhất ở 05/2015 (5,30%) và 01/2016 (3,95%)". 06/2015 (4,14%), 03/2015 (4,07%), 02/2015 (4,03%) đều cao hơn 01/2016. Sửa: "cao nhất ở 05/2015; sau mốc 07/2015, cao nhất ở 01/2016". |
| ✅ | P0 | 112–114 | **Mâu thuẫn với `online_loop.md`:** "Bộ mô phỏng không sinh lượt mua vay hay thẻ trong giai đoạn lịch sử, nên nhãn chỉ có tới 12/2022", trong khi vòng phản hồi (§5.4) có 702 lượt mua do simulator sinh. Viết lại: lượt mua ở tháng live chỉ sinh ra như *phản ứng với lời chào* trong vòng phản hồi, nên không dùng làm nhãn cho đánh giá offline. |
| ✅ | P0 | 203–204, 315 | **Đơn vị "dòng" lẫn lộn và mô tả lấy mẫu chưa đủ.** Mã thực tế (`model.py`) lấy mẫu **hai tầng**: (1) mức (khách, tháng): giữ mọi dòng có mua và 5% dòng không mua với trọng số 20 (trọng số nghịch đảo xác suất, không chệch); (2) mức ô (khách, tháng, sản phẩm) trong bảng dài: giữ mọi ô dương và **25%** ô âm (`NEG_RATE = 0.25`), không trọng số, bù bằng công thức odds. "96% dòng không mua" là ở mức (khách, tháng); ở mức ô, tỉ lệ âm là khoảng 99,8%. Ghi cả hai tầng ở đây hoặc ở c4. |
| ✅ | P1 | 219 | "bốn nhóm người dùng" nhưng bảng 2.4 có **năm** dòng (RM, marketing, khách, hệ thống khác, người vận hành). |
| ✅ | P1 | 197–199 | "lượt bỏ gần bằng lượt thêm → nhiều lượt thêm là mở lại" là suy luận gián tiếp. Thêm số trực tiếp: tỉ lệ lượt thêm mà khách từng giữ sản phẩm đó (có trong dữ liệu đặc trưng `own_since`, gain 0,415). |
| ✅ | P1 | 107–108, bảng 2.2 | Nhãn core banking có cửa sổ **3 tháng**, Santander **1 tháng**: nói rõ hệ quả (tỉ lệ dương và Hit@1 hai miền không so trực tiếp được). |
| ✅ | P1 | 209–210 | Ghi nguồn cho 3,85 / 1,01 / 0,266 (`corebank/offline.md`, chỉ trên 1.369 dòng có mua). `compare.md` ghi 3,73 sản phẩm đủ điều kiện, tính trên mọi dòng: đừng để hai số này lẫn. |
| ✅ | P1 | 312–317 | Tập kiểm định và kiểm thử chọn theo băm mã khách: nói rõ những khách này có bị loại khỏi tập huấn luyện ở các tháng trước không. Bước nhảy 07/2015 nằm *trong* tập huấn luyện: một câu về ảnh hưởng. |
| ✅ | P2 | 38 | "Dữ liệu sạch hơn nhiều so với dữ liệu ngân hàng thường gặp": nhận định không có căn cứ. Bỏ vế so sánh. |
| ✅ | P2 | 116 | "Điểm riêng quan trọng nhất…": viết thẳng "Miền core banking có KG." |

## Chương 3. Lý thuyết (đã viết)

| | Mức | Dòng | Việc |
|---|---|---|---|
| ✅ | P0 | 68–75 | **Công thức (3.3) đúng nhưng mô tả sai tham số.** r trong công thức là **0,25** (lấy mẫu ô âm ở bảng dài), không phải tỉ lệ ứng với "96% dòng không mua". Tầng (khách, tháng) 5% đã được bù bằng trọng số 20, không qua công thức. Viết lại theo hai tầng (xem c2 P0). Thêm điều kiện để (3.3) đúng: xác suất giữ một ô chỉ phụ thuộc nhãn của chính ô đó (tầng 2 thỏa; tầng 1 không thỏa vì phụ thuộc việc khách có mua sản phẩm *khác*, nên mới phải dùng trọng số). |
| ✅ | P0 | 51 | "xác suất **biên**" sai thuật ngữ: (3.1) là xác suất có điều kiện theo x, h, i. Ý muốn nói là "không điều kiện theo sự kiện khách có mua", đối lập với q ở (3.2). Đổi chữ, hoặc định nghĩa rõ ngay tại chỗ. |
| ✅ | P1 | 61 | Làm mạnh lập luận: khi nhân bản mỗi lượt mua thành một mẫu, q_i = E[y_i \| có mua] / E[Σy \| có mua] = p_i / Σ_j p_j **đúng chính xác**, không cần giả định "mua nhiều nhất một sản phẩm". Kết luận đi kèm: chênh lệch RQ1 là sai số *ước lượng* (dung lượng, mẫu), không phải khác biệt mục tiêu. Dẫn sang hurdle ở mục xuyên suốt. |
| ✅ | P1 | 36–37 | 𝓔_{u,t} được định nghĩa là "sản phẩm chưa giữ", nhưng tên là "đủ điều kiện" và c1/c2 dùng "đủ điều kiện" theo nghĩa luật ontology. Định nghĩa: 𝓔 = {i chưa giữ} ∩ {i thỏa luật}. Ghi rõ Santander không có luật (chỉ "chưa giữ"). |
| ✅ | P1 | 57–58 | **Đã kiểm mã:** `multiclass_fit` học softmax trên **cả 22 lớp** (c4 dòng 100 cũng ghi vậy), không phải trên 𝓔. Sửa (3.2): mẫu số chạy trên mọi j; sản phẩm đã giữ bị che khi xếp hạng (chuẩn hóa lại trên 𝓔 nếu cần). |
| ✅ | P1 | 83 | LightGBM dùng xấp xỉ bậc hai (gradient và hessian), không chỉ "khớp gradient âm". Thêm một vế. Hai đóng góp chính của bài báo LightGBM là GOSS và EFB: nhắc một câu (đề tài không bật GOSS). |
| ✅ | P1 | 90–91 | Bảng tham số chưa đủ. Mã có: `num_leaves` 63, `learning_rate` 0,05, `min_data_in_leaf` 200, `feature_fraction` 0,8, `bagging_fraction` 0,8, `bagging_freq` 1, `lambda_l2` 1,0, tối đa 3000 vòng, dừng sớm 100 vòng theo AP trên valid, `seed` 7. Đưa thành bảng ở c4 §4.2, kèm dòng "tham số chọn bằng tay hay tìm kiếm". |
| ✅ | P1 | 93–96 | SHAP tính trên **log-odds thô trước hiệu chỉnh** (docstring `model.py`), trong khi xác suất hiển thị là sau isotonic. Ghi rõ để lý do và xác suất không bị hiểu là cùng một thang. |
| ✅ | P1 | 109–111 | Isotonic riêng cho mỗi sản phẩm trên valid 10% khách: các sản phẩm có rất ít mẫu dương ở valid (`ctju`, `pres`, `hip`…) dễ quá khớp (đúng là thấy `reca` xấu đi). Thêm câu về số dương tối thiểu, hoặc gộp và lùi về Platt/hằng số. |
| ✅ | P1 | 120–128 | Khi tỉ lệ nền khoảng 10⁻⁵ thì ECE có thang khoảng tỉ lệ nền. Thêm *Brier skill score* = 1 − Brier / Brier(hằng số) và tỉ số p̄ / ȳ (calibration-in-the-large). Để c5 dùng được các chỉ số này. |
| ✅ | P1 | 145–152 | TransE: ghi chuẩn L1 hay L2, ràng buộc chuẩn hóa ‖e‖ = 1 của bài gốc, giá trị γ, số mẫu âm, số epoch, chiều 32 (đang chỉ có ở `kge.md`). Ghi nút đầu là khách hay tài khoản (`kge.md` có 5.403 tài khoản). |
| ✅ | P1 | 200–203 | Bootstrap "trên các dòng": Santander một tháng nên dòng = khách, đúng. Core banking có nhiều tháng mỗi khách, nên phải lấy mẫu **theo khách** (cluster bootstrap), nếu không CI sẽ hẹp giả. Ghi rõ (`online_loop.md` đã làm theo khách). |
| ✅ | P1 | bảng 3.1 | Thêm các độ đo c5 sẽ dùng mà bảng chưa có: Gini hiển thị, độ cá nhân hóa, tỉ số MAP@3 nhóm xấu nhất / tốt nhất (công bằng), precision@q. Lift@q: mẫu số là tỉ lệ mua **trong khách đủ điều kiện**. |
| ✅ | P1 | 226 | "nhạy hơn A/B nhiều lần" cần số và trích dẫn (Chapelle 2012 báo cáo khoảng 10–100 lần). |
| ✅ | P1 | 240–242 | IPS không chệch **với điều kiện** π₀(a\|x) > 0 ở mọi a mà π chọn (support). Thêm vào. |
| ✅ | P2 | 21 | "học được điều gì đó vượt qua độ phổ biến": viết chính xác hơn, ví dụ "để thứ hạng khác độ phổ biến". |
| ✅ | P2 | 214–218 | Công thức (3.x) cỡ mẫu là dạng phương sai không gộp: ghi tên. Kiểm lại: p₁ = 1,08%, tăng 10% → n ≈ 151 nghìn, khớp `online_sim.md`. |

### Ch.3: mục mở mới sau `ad65f9f`

| | Mức | Dòng | Việc |
|---|---|---|---|
| ✅ | P2 | đoạn ECE | "ECE đã nhỏ hơn 0,005 với gần như mọi mô hình": viết chặt hơn là ECE ≤ p̄ + ȳ, nên bị chặn bởi khoảng hai lần tỉ lệ nền khi p̄ ≈ ȳ. |
| ✅ | P2 | đoạn TransE | Mã khởi tạo mỗi lát từ embedding của lát trước (`init=`, warm start): ghi một vế, vì điều này ảnh hưởng tới độ ổn định giữa các seed. |

## Chương 4. Thiết kế, triển khai, đánh giá (đã viết, review bản nháp chưa commit lúc 15/12 22:xx)

| | Mức | Dòng | Việc |
|---|---|---|---|
| ✅ | P0 | 99–103, 126–128 | **RQ1 bị nhiễu do khác bộ đặc trưng và khác mức tinh chỉnh.** Theo mã (`santander.py` `MC_COLS`), `kaggle_multiclass` thấy 4 đại lượng lịch sử (lag1, cnt, since, adds) của **cả 22 sản phẩm** trong mỗi mẫu. v2 thấy cờ đang giữ của mọi sản phẩm cộng lịch sử chi tiết (lag1–3, cnt, since, adds, drops) của **riêng sản phẩm đang xét**. Tham số cũng khác (31 lá / lr 0,07 / `feature_fraction` 0,6 so với 63 lá / lr 0,05 / 0,8), cả hai đặt bằng tay. Vì vậy 0,0064 là chênh của *cả gói* (cách phát biểu + đặc trưng + tham số), không riêng cách phát biểu. Ghi rõ trong §4.2 và §5.1, hoặc chạy thêm v2 với đặc trưng lịch sử chéo sản phẩm. |
| ✅ | P0 | 143–144 vs 129–130 | **Thứ hạng được phục vụ khác thứ hạng được đánh giá.** Tầng phục vụ xếp theo *p đã hiệu chỉnh × giá trị sản phẩm* (rồi qua luật, ngưỡng 0,3%, cool-down), còn MAP@3/Hit@1 chấm thứ hạng theo p (core banking: điểm **thô**). Phải nói rõ: độ đo offline đo *mô hình*, không đo danh sách khách thật sự thấy; hoặc báo thêm MAP@3 của danh sách sau tầng phục vụ. |
| ✅ | P0 | 106 | Tiêu đề "LightGBM đa nhiệm dạng dài": bỏ "đa nhiệm" (xem mục xuyên suốt). |
| ✅ | P0 | 388 | "giá của xác suất hiệu chỉnh": sửa thành giá của cách phát biểu cho xác suất biên. Dòng 218 đã viết đúng hướng này. |
| ✅ | P1 | 126 | Chỉ nêu tầng lấy mẫu 25% ô âm. Santander còn tầng (khách, tháng) 5% với trọng số 20 (c2 dòng 315): nhắc một vế cho khớp, kèm tham số còn thiếu (`feature_fraction` 0,8, `bagging` 0,8, `lambda_l2` 1, tối đa 3000 vòng, seed 7). |
| ✅ | P1 | 239 | v2 core banking 0,804 / 0,894 là champion xếp theo điểm **thô**; xếp theo điểm đã hiệu chỉnh trên test là 0,820 / 0,905 (`corebank/offline.md`). Thêm chú thích, và đây là chỗ minh họa tốt cho quy tắc 4 ở dòng 178. Đồng thời đối chiếu với c1 dòng 128 (0,899 lấy từ `kge.md`). |
| ✅ | P1 | 139–140 | Luật thẻ junior "25–60 tuổi" là luật **theo tuổi**: nói rõ ở đây rằng luật được áp nhưng không được nêu làm lý do (`RECSYS-V2.md` dòng 578), để khớp c2 dòng 270–272. Kiểm lại con số 25–60 cho "junior" (tên gợi ý khách trẻ); nếu đúng như dữ liệu Berka thì thêm một chú thích. |
| ✅ | P1 | 261–262 | "Đồ thị có ích khi mang thêm ngữ cảnh về khách": ablation chưa tách được đóng góp từng thành phần (biến thể "bỏ vị trí, tài khoản" có ±0,108). Thêm vế "dù chưa tách được phần đóng góp của từng loại cạnh". |
| ✅ | P1 | 264–265 | TransE là dự đoán liên kết, không phải "tìm sản phẩm tương tự". Câu kết nên nói: các phương pháp chỉ dựa trên *quan hệ khách–sản phẩm* (CF, LightGCN, phần lớn KG) thiếu tín hiệu hành vi. |
| ✅ | P1 | 356–357 | Loại các cặp đã được chào khỏi nhãn khi huấn luyện lại làm lệch phân bố (các cặp có điểm cao bị loại có hệ thống). Nêu hạn chế này và cách sửa: dùng nhóm holdout làm nhãn không bị can thiệp, hoặc gán trọng số theo xác suất được chào. |
| ✅ | P1 | bảng 4.4 | p95 từ 8 lần đo Athena (và 30 lần cho API) không ổn định. Ghi "p95 (ước lượng thô)" hoặc chỉ báo min / trung vị / max. |
| ✅ | P1 | 365–366 | Số hàm test (57 / 7 / 27): kiểm lại bằng `pytest --collect-only` ngay trước khi nộp. |
| ✅ | P2 | 376 | "Kiểm thủ công" → "Kiểm thử thủ công". |
| ✅ | P2 | 157–158 | Trộn `\parencite` với `~\cite` ở các chương khác: thống nhất một kiểu. |
| ✅ | P1 | 187, 210 | Tháng: chú thích "tháng nhãn 2016-05" khớp bảng 2.5 (đặc trưng 04/2016). Ổn. |
| ✅ | P1 | 252–258 | Giải thích ALS suy biến (reg chọn trên valid, ±0,10 khi reg nhỏ) đã có. Tốt. |

Còn thiếu trong c4 (sau `cacd7fc`): thống nhất `\parencite`/`~\cite` (dòng 189–191); bảng tham số TransE (chiều 32, γ, chuẩn, epoch, số mẫu âm) và LightGCN (số tầng, chiều, epoch); ảnh chụp màn hình (todo dòng 350).

## Lượt review 2: đọc lại toàn bộ c1–c4 (sau `ad65f9f`)

Những lỗi lượt 1 chưa thấy, hoặc do bản sửa sinh ra. Số dòng theo bản hiện tại.

| | Mức | Chỗ | Việc |
|---|---|---|---|
| ✅ | P0 | c1 dòng 113–114 | **Mâu thuẫn với c4 `tab:tham-so`:** "Mọi mô hình dùng chung một bảng đặc trưng" sai. `kaggle_multiclass` dùng bộ đặc trưng riêng (`MC_COLS`), còn các mô hình CF chỉ dùng ma trận đang giữ. Sửa: "Mọi mô hình đọc từ cùng một bảng (khách, tháng) và đi qua cùng một bộ đánh giá". |
| ✅ | P0 | c1 dòng 135–136 | **Gán sai nguồn lý do gợi ý cho KG.** 99,6% độ phủ lý do chủ yếu đến từ SHAP của LightGBM: theo `explain_eval.md`, loại lý do `behaviour` có 8.738 trên tổng 13.874. Phần lấy từ KG / ontology là `holding` 2.847 + `rule_pass` 1.879 + `peer_region` 410, khoảng 37%; phía "vì sao không" có `rule_block` 4.453. Sửa: "KG đóng góp luật đủ điều kiện, bằng chứng cho khoảng một phần ba lý do và phần lớn câu 'vì sao không'; lý do hành vi đến từ SHAP". Đóng góp (iii) cần viết lại theo đó, nếu không thì RQ2 trả lời sai. |
| ✅ | P0 | c2 dòng 354 (kết chương) | **Mâu thuẫn nội bộ:** "Ở cả hai miền… phần lớn lượt mua là mở lại sản phẩm cũ", nhưng c2 dòng 103 viết core banking "mỗi sản phẩm khách chỉ mua một lần", tức không có mở lại. Sửa kết chương: mở lại là đặc điểm của Santander; core banking khó ở chỗ danh mục chỉ 4 sản phẩm và 75% khách chưa giữ sản phẩm nào. |
| ✅ | P1 | c2 dòng 346–348 | **Cửa sổ nhãn 3 tháng chồng lên ranh giới chia tập.** Dòng huấn luyện tháng 06/2021 có nhãn nhìn tới 09/2021, tức vào giữa tập kiểm định; tương tự kiểm định 12/2021 nhìn tới 03/2022, tức vào tập kiểm thử. Không phải rò rỉ đặc trưng, nhưng cùng một lượt mua làm nhãn cho cả hai tập. Cách chuẩn là để một khoảng trống (embargo) 3 tháng giữa các tập; nếu không chạy lại thì nêu thành hạn chế. Ngoài ra các dòng liên tiếp của cùng khách có nhãn chồng nhau, thêm một lý do phải bootstrap theo khách (c3 đã nói). |
| ✅ | P1 | c1 dòng 133 | (Đã thêm "trung bình 3 seed" nhưng vẫn khẳng định "giảm".) "MAP@3 **giảm** từ 0,899 ± 0,001 xuống 0,881 ± 0,019": chênh 0,018 chỉ khoảng 1 độ lệch chuẩn của biến thể có KG, với 3 seed. Viết "không cải thiện, trung bình thấp hơn 0,018" thay vì khẳng định giảm. |
| ✅ | P1 | c1 dòng 116 | "Mọi chênh lệch quan trọng đều kèm khoảng tin cậy bootstrap": ablation KG dùng ± theo seed, A/B dùng kiểm định z. Viết "kèm khoảng tin cậy hoặc độ lệch chuẩn qua nhiều seed". |
| ✅ | P1 | c1 dòng 83, 159 | "giao diện portal cho RM": theo c4, RM dùng **app web React + FastAPI**; portal Streamlit là cho kỹ thuật viên. Sửa cho khớp. |
| ✅ | P1 | c3 dòng 135–140 | Isotonic tạo **điểm bằng nhau trong cùng một sản phẩm**, nên khi chọn top 1% khách cho chiến dịch, những khách cùng bậc thang bị cắt tùy ý. Ghi cách phá hòa (theo điểm thô), vì lift@1% ở c5 phụ thuộc vào nó. Kiểm mã `evaluate.py` / `serve.py` rồi ghi đúng. |
| ✅ | P2 | c2 dòng 262–263 | "Tập kiểm thử chỉ được chấm một lần cho mỗi phiên bản mô hình": đã có nhiều phiên bản (`v2-20261205-1600`, `v2-20261210-2201`…) cùng chấm trên một tập kiểm thử, nên vẫn có rủi ro chọn phiên bản theo kiểm thử. Nêu một câu trong hạn chế. |
| ✅ | P2 | c3 dòng 121–122 | "Mô hình cây thường không đạt tính chất này": GBDT với log loss thường khá sát hiệu chỉnh; lệch ở đây chủ yếu do lấy mẫu và dừng sớm theo AP. Viết "có thể lệch, nhất là khi…". |

Văn phong c1–c4 ở lượt 2: ổn, không có dấu hiệu AI mạnh. Câu dài ở c2 dòng 319–329 (đoạn Chia tập) gom bốn ý; có thể tách đoạn "lấy mẫu hai tầng" ra riêng cho dễ đọc.

## Lượt review 3: chương 5 và 6 (commit `3613e22`)

Đối chiếu từng con số với `santander/offline.md`, `online_sim.md`, `corebank/offline.md`, `fairness.md`, `online_loop*.md` và `serve.py`. Phần lớn đúng; c5 trung thực về kết quả âm và giới hạn. Còn các chỗ sau.

| | Mức | Chỗ | Việc |
|---|---|---|---|
| ✅ | P0 | c5 dòng 107–108; bảng 5.9 (dòng 485–486); c6 dòng 17–18 | **"Số mua kỳ vọng ở top 1% lệch dưới / không quá 20%, theo chiều thận trọng" sai với chính bảng 5.1.** `ctma`: kỳ vọng 66, thật 88, tức thiếu **25%**. Ba sản phẩm dự đoán *thừa* (không thận trọng): `cco` 342 so với 302 (+13%), `cno` 269 so với 254 (+6%), `recibo` 904 so với 879 (+3%). Sửa: "lệch tới 25% (`ctma`); 5/8 sản phẩm dự đoán thiếu, 3 dự đoán thừa", hoặc giới hạn câu "dưới 20%" vào 7 sản phẩm có từ 400 lượt mua. |
| ✅ | P1 | c5 dòng 166–169 | **Câu "Tầng phục vụ đã phá hòa bằng điểm thô" đúng một nửa.** `model.rank_scores` (dòng 165–170) có phá hòa: trả về `p_cal + 1e-9 * raw`. Nhưng `serve.py` dòng 122 lại nhân thêm một lần: `EV = P*value + 1e-9 * rank_scores`, nên phần điểm thô chỉ còn cỡ 1e-18 × raw. Với EV khoảng 0,01–0,1, số này nhỏ hơn độ phân giải float64 (khoảng 1e-17), tức bị mất; thực tế chỉ còn phá hòa bằng `p_cal`. Ngoài ra đây là xếp hạng sản phẩm *trong một khách*, không phải chọn khách cho chiến dịch. Sửa câu trong báo cáo cho đúng phạm vi; nếu muốn đúng như lời văn thì cần sửa mã (việc của repo ETL, không thuộc báo cáo). |
| ✅ | P1 | c5 dòng 82–84 | "Trước isotonic, mô hình đánh giá cao xác suất ở **7/8** sản phẩm": theo bảng là **6/8** (`ecue` 0,83 và `ctma` 0,99 đã dưới 1). "Sau isotonic, sáu sản phẩm *chuyển sang* đánh giá thấp": chỉ 4 sản phẩm chuyển (`recibo`, `nom_pens`, `nomina`, `tjcr`); `ecue`, `ctma` vốn đã thấp. |
| ✅ | P1 | c5 dòng 97–99 | "**Hai nhận xét đầu** cùng chỉ về…": nội dung khớp nhận xét 1 và 3, không phải 1 và 2. "Đây là trôi theo thời gian, **không phải lỗi của phương pháp**" là khẳng định chưa kiểm: tỉ lệ khách có mua chung chỉ tăng 2,90% → 3,01% (+4%), trong khi `nomina` thiếu 14% ở mức tổng. Hoặc so tỉ lệ mua từng sản phẩm giữa tháng kiểm định và kiểm thử rồi dẫn số, hoặc viết "giả thuyết khả dĩ là trôi…". Lưu ý `nomina` / `nom_pens` có tính mùa vụ theo kỳ trả lương. |
| ✅ | P1 | c5 dòng 427 (tiêu đề đoạn), 467–468 | "phương pháp đo **đúng** ở hạng có đủ lượt mua" / "các công cụ cho kết quả **đúng**": holdout chỉ có 15 và 4 lượt mua, một lần chạy, ước lượng hạng 1 thấp hơn thật 26%, và có lỗi 10 ngày đầu (dòng 453) kéo ước lượng xuống. Viết "nhất quán với hệ số thật ở hạng 1–2 (một lần chạy, holdout nhỏ)"; c6 dòng 33–34 đã viết đúng mức này. |
| ✅ | P1 | c6 dòng 26 | "các mô hình lọc cộng tác suy biến về độ phổ biến": thiếu "hoặc kém hơn nó" (LightGCN), lệch với c1 và c4. |
| ✅ | P2 | c6 hạn chế 3 | Chỉ nêu thiếu đối chứng hai tầng. Thêm vế: hai mô hình còn khác bộ đặc trưng và tham số (`tab:tham-so`), nên ngay cả khi có hurdle vẫn cần thí nghiệm cùng đặc trưng để tách gói (c5 dòng 46 đã nói "chưa tách được"). |
| ✅ | P2 | c5 bảng 5.1 | BSS tính từ Brier làm tròn 5 chữ số (vd `ctma` 0,00056 / 0,00059), nên sai số làm tròn của BSS cỡ ±0,01; chênh +0,017 của `ctma` nằm gần mức đó. Tính lại BSS từ Brier chưa làm tròn, hoặc ghi chú. |
| ✅ | P2 | c5 dòng 21, 27, 123 | Ký hiệu $p_{u,i,t}$ ngược thứ tự chỉ số với c3 ($p_{u,t,i}$, phương trình 3.1). Thống nhất. |
| ✅ | P2 | c5 bảng 5.9 dòng 493; c6 dòng 23 | "20 điểm Hit@1", "25 điểm": thêm "phần trăm" cho khớp các chương khác. |

Văn phong c5–c6 (humanizer, CN-05): khoảng 5–8/100, đọc như người viết. Mẫu "Vấn đề / Giải pháp / Kết quả" lặp bốn lần là quy ước của báo cáo mẫu Nhóm 06, không tính là dấu hiệu AI. Có lặp nhịp "đoạn in đậm mở đầu + một câu kết luận" ở §5.4 (năm đoạn liền), chấp nhận được trong thể loại.

## Lượt review 4: toàn bộ báo cáo (17/12, bản `02b8c6e`)

Không có commit nội dung mới sau `02b8c6e`. Lượt này rà những phần chưa soát kỹ: trang bìa, thuật ngữ, phân công, tài liệu tham khảo, build sạch và độ khớp số liệu giữa các chương.

| | Mức | Chỗ | Việc |
|---|---|---|---|
| ✅ | P2 | `front/tom-tat.tex` dòng 14 | "khoảng 3% khách mua thêm" → "khoảng 3–5%" cho khớp c1 dòng 19 và bảng 2.1. |
| ✅ | P2 | `front/tom-tat.tex` dòng 24–25 | "lệch không quá 20% ở bảy sản phẩm lớn nhất" đúng (kiểm lại từ bảng 5.1: recibo +3%, nom_pens −8%, nomina −17%, tjcr −10%, cco +13%, ecue −18%, cno +6%) nhưng giấu sản phẩm thứ tám. c5 và c6 đều ghi `ctma` lệch 25%. Thêm "(sản phẩm thứ tám, `ctma`, lệch 25%)" để tóm tắt không đẹp hơn thân bài. |
| ⬜ | P2 | `front/bia.tex` | Bìa chưa có logo trường. Thêm nếu mẫu báo cáo của lớp yêu cầu (không bắt buộc). |

Đã kiểm, không có lỗi:
- **Build sạch trong scratchpad** (xelatex → biber → xelatex ×2): 74 trang; 0 tham chiếu chưa định nghĩa, 0 trích dẫn thiếu, 0 overfull. Chỉ còn cảnh báo `biblatex: Language 'nil'` do gói `translations`, vô hại.
- **Tài liệu tham khảo:** 22 mục trong `refs.bib`, mục nào cũng được trích, không trích khóa nào thiếu trong bib.
- **Thuật ngữ:** mọi viết tắt trong bảng đều xuất hiện trong thân bài (NBO chỉ một lần, vẫn giữ được).
- **Số liệu giữa các chương khớp nhau:**
  - 0,0064 [0,0026; 0,0104] và 0,8577/0,8547: c1, c4, c5, c6, tóm tắt;
  - 184.885 và 5.644: c2, c4, c5;
  - 40.310 và 1.369: c2, c4;
  - 151 nghìn khách/nhóm, 21%: c1, c3, c5, c6, tóm tắt;
  - TransE 0,549 so với 0,351: c1, c4, c5;
  - 0,881 ± 0,019 so với 0,899 ± 0,001: c1, c5, c6;
  - "0,899 ± 0,008" ở c5 dòng 253 là thí nghiệm khác (dữ liệu Berka gốc), câu văn đã ghi rõ;
  - dòng "ItemKNN, EASE, ALS, Markov = popularity" ở bảng c4 khớp `compare.md`, các mô hình này suy biến về độ phổ biến.
- **Dấu phân cách hàng nghìn:** `\sisetup` dùng dấu chấm, nên "5.644" viết tay và `\num{5644}` in ra giống nhau.

## Việc còn lại trước khi nộp (không phải lỗi nội dung)

| | Việc | Chỗ |
|---|---|---|
| ✅ | Tóm tắt đã viết (`02b8c6e`), số khớp c5–c6. Hai chỉnh nhỏ còn lại nằm ở lượt review 4. | `front/tom-tat.tex` |
| ⬜ | Lời cảm ơn: comment trong file ghi "viết lại bằng lời của mình", nên phần này để bạn tự viết. | `front/loi-cam-on.tex` |
| ⬜ | 2–3 ảnh chụp màn hình app (Tư vấn khách, Chiến dịch, Kênh số). | c4 dòng 396 |
| ⬜ | Kiểm lại MSSV `20225054` và mã lớp `172917` (đang ghi TODO). | `main.tex` |
| ⬜ | Bỏ comment `\nhapfalse` rồi build lại; kiểm `main.log` không còn tham chiếu hoặc trích dẫn chưa định nghĩa. | `main.tex` dòng 21 |

## Chương 5. Đóng góp (chưa viết)

- ✅ **[P0] §5.1 Hiệu chỉnh:** đừng dựa vào ECE. Báo theo từng sản phẩm có từ 100 lượt mua trở lên ở test (khoảng 8 sản phẩm): Brier skill score trước/sau, p̄/ȳ, và **số kỳ vọng so với số thực ở top-k** (đây mới là thứ chiến dịch dùng). Thông điệp trung thực: ở nhóm điểm cao, mô hình dự đoán *thấp* số người mua: `nomina` top 1% kỳ vọng 550, thực 665 (−17%); `tjcr` 439 so với 487; `ecue` 225 so với 276. Nguyên nhân khả dĩ là trôi giữa tháng hiệu chỉnh (03/2016) và tháng test. Đề xuất hiệu chỉnh lại theo tháng gần nhất.
- ✅ **[P0] §5.2 Nhắm khách:** không trích lift của sản phẩm có < 50 lượt mua (`ctju` lift 57 với 7 lượt, `dela` 66,7 với 9 lượt). ROI phụ thuộc hoàn toàn giá trị và chi phí giả định: ghi "giả định" ngay trong tiêu đề bảng. OPE (§8 `offline.md`): log là *mô phỏng* với ε = 0,3, một lần chạy; báo phương sai hoặc nhiều seed trước khi nói DR "chệch ít nhất".
- ✅ **[P0] §5.3 KG:** kết quả âm (KG embedding làm MAP@3 giảm 0,8985 → 0,8807 ± 0,0192) ghi kèm ±; tỉ trọng gain `own_kge` 3,9% nghĩa là mô hình *có dùng* embedding nhưng không có ích, nên nói là quá khớp chứ không phải "không dùng". Đóng góp riêng của taxonomy **chưa tách được** (`kge_ablation.md`): phải giữ đúng câu này. 99,6% gợi ý có lý do là "không tính luật"; ghi rõ.
- ✅ **[P0] §5.4 Online:** khách ảo trả lời theo **nhãn thật** của tháng sau, nên A/B mô phỏng chỉ phản ánh lại độ chính xác offline cộng mô hình phản hồi giả định (`examine` (1,0; 0,6; 0,4), `a_buy` 0,5, `fatigue` 0,7…). Thông điệp đúng: mô phỏng kiểm chứng *công cụ thống kê* (cỡ mẫu, SRM, nhìn trộm), không kiểm chứng mô hình. Nhìn trộm 21% trên 300 lần chạy: CI khoảng [16%; 26%]. Interleaving 8.000 khách: 7.492 hòa (94%), nên nói về độ nhạy thực tế khi tín hiệu thưa. Bandit: một lần chạy.
- ✅ **[P1]** Bảng tham số của mô hình phản hồi trong bộ mô phỏng + một phân tích độ nhạy nhỏ (ví dụ đổi `a_buy` 0,3 / 0,5 / 0,7).

## Chương 6, tóm tắt, phần đầu

- ✅ **[P0]** Hạn chế phải có: (1) chỉ một tháng test Santander; (2) 9 sản phẩm có < 10 lượt mua ở test; (3) chưa có đối chứng hurdle; (4) chưa có thí nghiệm khách mới cho KG; (5) online và một phần core banking là mô phỏng; (6) kết quả vòng phản hồi là một lần chạy.
- ✅ **[P1]** `front/phan-cong.tex` và `front/tom-tat.tex`: đổi "LightGBM đa nhiệm".
- ✅ **[P2]** `front/thuat-ngu.tex`: thêm ablation, lift (đã có), KG embedding, core banking, SRM, OPE, IPS/SNIPS/DR, PSI, SHAP, isotonic, Brier.

---

## Nhật ký review

- 15/12 22:xx: review ch.1 (`47b0a74`), ch.2 (`da603a2`), ch.3 (`7450190`). Văn phong (humanizer, giọng CN-05): ch.1 khoảng 5/100, ch.2–3 tương tự, đọc như người viết. Lỗi chủ yếu nằm ở lập luận và tham số, không phải ở giọng văn.
- 15/12 22:xx: review c4 (bản nháp đang sửa). Hai P0 mới: RQ1 bị nhiễu do khác bộ đặc trưng / tham số giữa v2 và `kaggle_multiclass`; thứ hạng phục vụ (p × giá trị, sau luật) khác thứ hạng được chấm offline. Văn phong c4 ổn (đánh dấu đậm ở đầu mục liệt kê hợp với thể loại).
- 15/12: kiểm `cacd7fc` (sửa c4 theo REVIEW). 13 mục c4 đạt; bảng tham số v2 so với `kaggle_multiclass` và đoạn "chênh của cả gói" viết đúng. Ch.1–3 vẫn còn các mục ⬜.
- 15/12: kiểm `ad65f9f` (sửa c1–3 theo REVIEW). Gần hết mục c1–3 đạt; tham số TransE / LightGCN / ALS trong báo cáo khớp mã (`kge.py`, `compare.py`). Còn mở: con số 43% sai (P0, mới), hurdle (chờ c6), ECE (chờ c5), một nguồn số MAP@3 core banking (c1 dùng 0,899 của `kge.md`, c4 dùng 0,894 của `compare.md` nhưng chưa ghi chú vì sao khác).
- 15/12: lượt review 2 toàn bộ c1–c4: 3 P0 mới (bảng đặc trưng "dùng chung" sai, gán 99,6% lý do cho KG, kết c2 mâu thuẫn về mở lại), 5 P1, 2 P2.
- 15/12: kiểm bản sửa chưa commit: c1 sửa 43% → 38% (đúng); c4 chú thích bảng core banking giải thích hai mốc 0,894 (một lần huấn luyện) và 0,899 ± 0,001 (3 seed, khớp `kge.md`), nên đóng mục "một nguồn số".
- 15/12: kiểm `3613e22`: mọi mục c1–c4 (kể cả lượt 2) đã sửa đúng. Lượt 3 review c5–c6: 1 P0 (con số "lệch dưới 20%, thận trọng" sai), 5 P1 (gồm câu phá hòa, đúng một nửa so với `model.py` / `serve.py`), 4 P2.
- 15/12: kiểm `81c1d50`: cả 10 mục lượt 3 đã sửa đúng (bảng 5.1 tính lại BSS từ Brier chưa làm tròn; câu "lệch dưới 20%" giới hạn vào 7 sản phẩm ≥ 400 lượt mua kèm `ctma` 25%; câu phá hòa mô tả đúng mã; vòng phản hồi viết "nhất quán, một lần chạy"; hạn chế 3 thêm phần khác đặc trưng / tham số). Nội dung c1–c6 không còn mục mở; chỉ còn danh sách việc trước khi nộp.
- 15/12: kiểm `d4d3c52` (core banking lệch ngược chiều, đúng) và `02b8c6e` (tóm tắt: mọi con số khớp c5–c6; chỉ lệch nhỏ "3%" so với "3–5%").
- 17/12: lượt review 4, toàn bộ báo cáo, không có commit mới. Build sạch 74 trang, không thiếu tham chiếu hay trích dẫn; bib và thuật ngữ đầy đủ; số liệu khớp giữa các chương. Còn 3 mục P2 (hai ở tóm tắt, một ở bìa) và 4 việc trước khi nộp.
- 19/12: rút gọn theo `RUT-GON.md`, 74 → 54 trang. Bỏ: bảng module 4.1, endpoint 4.5, độ trễ 4.6, công nghệ 3.2, lỗi nguồn 2.5, OPE 5.3, tóm tắt đóng góp 5.9, hình 2.2, danh mục hình; nội dung các bảng đó chuyển thành câu (trừ 5.9, trùng c6). Đã kiểm các câu sửa ở lượt 1–4 còn đủ (cả gói, `ctma` 25%, một lần chạy, chưa tách được taxonomy, bootstrap cụm, khoảng trống 3 tháng, phá hòa 1e-9, chặn trên ECE, SHAP trước hiệu chỉnh). Hai P2 tóm tắt ở lượt 4 đã sửa.
- 19/12: thêm mục 4.2 "Đường dữ liệu và vòng đời mô hình (MLOps)", khoảng 5 trang (2 hình, 2 bảng): nguồn → landing → silver → gold → pre-train, registry và model card, vòng tuần Fargate (ingest/check/score/train, ngưỡng 95% khách, 5% thiếu số dư), cổng thay champion với số liệu `retrain.md` 11/12, PSI `drift.md` tháng 2023-10, giới hạn vận hành. Gộp mục 4.5.3 cũ vào đây. Tổng 59 trang, build sạch.
