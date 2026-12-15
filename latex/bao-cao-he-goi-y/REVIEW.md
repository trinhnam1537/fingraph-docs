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
| ⬜ | P0 | **Bỏ chữ "đa nhiệm".** Một LightGBM nhị phân trên bảng dài với `product` là biến phân loại là mô hình *gộp* (pooled / global model), không phải học đa nhiệm. Gọi: "mô hình nhị phân dùng chung cho mọi sản phẩm (dạng dài)". Tên `multitask` trong log mã nguồn không cần theo. | c1 bảng RQ, bảng 1.2; c3 §3.2 tiêu đề đoạn; c4 §4.2.2; tóm tắt; phân công |
| ⬜ | P0 | **RQ1 đo giá của *cách đặt bài toán*, không phải giá của *hiệu chỉnh*.** Số liệu: v2 xếp theo xác suất đã hiệu chỉnh MAP@3 0,8577 > xếp theo điểm thô 0,8547. Hiệu chỉnh không làm mất độ chính xác; khoảng 0,0064 là chênh giữa mô hình dạng dài và softmax. | c1 dòng 58, 123; c5 §5.1; c6; tóm tắt |
| ⬜ | P0 | **Thiếu đối chứng hai tầng (hurdle).** c3 dòng 61 đã chứng minh q_i = p_i / Σ_j p_j, nên P(có mua) × softmax cũng cho xác suất biên dùng được cho chiến dịch. Hội đồng sẽ hỏi. Hoặc chạy thêm (một LightGBM nhị phân P(có mua) nhân với `kaggle_multiclass`), hoặc ghi rõ vào hạn chế và hướng phát triển. | c3 §3.2; c5 §5.1; c6 |
| ⬜ | P0 | **Không nói "dưới 0,001 ở cả 22 sản phẩm" như bằng chứng hiệu chỉnh tốt.** Tỉ lệ nền 0,0005%–1,3% nên ECE nhỏ là đương nhiên: trước isotonic đã có 19/22 sản phẩm < 0,001; `deco`, `deme` có 0 lượt mua. Sau isotonic ECE *tăng* ở `nomina`, `ctma`, `ctop`, `reca` (0,00017 → 0,00062); `ctju` Brier sau (0,00005) tệ hơn dự đoán hằng số (0,00004). | c1 dòng 124; c5 §5.1; tóm tắt |
| ⬜ | P0 | **Phân biệt "lý do không nêu thuộc tính nhạy cảm" với "mô hình không dùng".** Santander dùng `age` (gain 0,020); luật thẻ junior theo tuổi; `explain_eval.md`: 30,8% tỉ trọng SHAP ở gợi ý hạng 1 là đặc trưng nhạy cảm hoặc bối cảnh. c2 dòng 270–272 đã viết đúng; c1 dòng 33–34 phải sửa theo. | c1 §1.1; c5 §5.3 |
| ✅ | P1 | **Thống nhất tháng** (c4 đã khớp bảng 2.5). `offline.md` ghi "tháng 2016-04-01" (tháng đặc trưng), c4 ghi "tháng nhãn 2016-05". Định nghĩa một lần ở c2 (đã có bảng 2.5) rồi mọi chú thích ghi "tháng đặc trưng 04/2016, nhãn 05/2016". | c4 bảng 4.1 |
| ⬜ | P1 | **Một nguồn số cho core banking.** MAP@3 không KG: 0,8985 (`kge.md`, 3 seed) và 0,8943 (`compare.md`, `offline.md`, champion raw). Chọn một, ghi chú nguồn. Champion core banking xếp theo điểm **thô**, Santander theo điểm **đã hiệu chỉnh**: nói rõ. | c1 dòng 128; c4; c5 §5.3 |
| ⬜ | P1 | **Mọi số từ nhiều seed ghi kèm ± độ lệch chuẩn** (KG: 0,8807 ± 0,0192). Mọi chênh lệch giữa hai mô hình ghi kèm CI. | c1, c5 |
| ⬜ | P2 | Dùng nhất quán "điểm phần trăm" cho chênh lệch tỉ lệ (c1 dòng 129: "20 điểm Hit@1"). | c1 |

---

## Chương 1. Giới thiệu (đã viết)

| | Mức | Dòng | Việc |
|---|---|---|---|
| ⬜ | P0 | 123–126 | Viết lại đóng góp (ii) theo hai mục P0 xuyên suốt về RQ1 và ECE. Gợi ý: "Cách phát biểu cho xác suất biên tốn 0,0064 MAP@3 [0,0026; 0,0104] so với softmax kiểu Kaggle; xác suất sau isotonic dùng được để chọn khách cho chiến dịch: nhóm 1% điểm cao nhất có tỉ lệ mua thẻ tín dụng gấp 58 lần chọn ngẫu nhiên." |
| ⬜ | P0 | 129–130 | "hỗ trợ khách mới" **chưa có thí nghiệm**: TransE chỉ được chấm trên khách đã có node (transductive). Bỏ cụm này, hoặc thêm thí nghiệm khách chưa có cạnh giữ sản phẩm trong lát. |
| ⬜ | P0 | 135–136 | "khoảng tin cậy chứa đúng hệ số thật, nhờ vậy phương pháp đo được kiểm chứng": chỉ một lần chạy; hạng 1 ước lượng 1,84 so với thật 2,50 (thấp 26%); hạng 2 CI [1,21; 10,57]; hạng 3 không ước lượng được. Đổi thành "nhất quán với hệ số thật trong một lần chạy", hoặc chạy lặp nhiều seed và báo độ phủ của CI (mong đợi khoảng 95%). |
| ⬜ | P1 | 105, bảng 1.2 | TransE không phải "gợi ý dựa trên tri thức" theo nghĩa Burke/Ricci (dựa trên ràng buộc). Tách hai dòng: "Dựa trên tri thức: luật đủ điều kiện (SHACL)" và "Dựa trên KG embedding: TransE". Khớp với c3 §3.1, nơi chính chương 3 đã định nghĩa đúng. |
| ⬜ | P1 | 131 | "các mô hình lọc cộng tác thuần đều suy biến": LightGCN *không* suy biến (15,5% hạng 1 khác độ phổ biến) nhưng *kém hơn* (MAP@3 −0,046). Sửa: "suy biến về độ phổ biến hoặc kém hơn nó". |
| ⬜ | P1 | 125–126 | Lift 58–60 lần: nói rõ là hai sản phẩm nhiều lượt mua nhất; trần của lift@1% là 100 khi tỉ lệ nền < 1%; có thể kèm precision@1% (thẻ tín dụng 27,4%). |
| ⬜ | P1 | 26–29 | "Các lời giải đứng đầu… softmax chỉ trên dòng có mua" cần trích dẫn (bài chia sẻ của đội đứng đầu hoặc kernel Kaggle). Lặp lại ở c3 dòng 54. |
| ⬜ | P1 | 15–16 | "khoảng 930 nghìn khách ở tháng cuối" nhưng tập kiểm thử 184.885: thêm vế "kiểm thử trên mẫu 20% khách" hoặc trỏ tới bảng 2.5. |
| ⬜ | P2 | 29, 36, 46, 49 | "Câu hỏi đặt ra là" ×2, "câu hỏi xuyên suốt" ×2: đổi một chỗ mỗi cặp. |
| ⬜ | P2 | 48 | "Mục tiêu không phải… Mục tiêu là…" (mẫu đối lập): gộp thành một câu khẳng định. |
| ⬜ | P2 | 92 | Câu "Mỗi mô hình có một vai trò riêng trong thí nghiệm." thừa (bảng đã có cột Vai trò). |
| ⬜ | P2 | 11 | "Hệ gợi ý là công cụ tự nhiên cho bài toán này": bỏ "tự nhiên". |

## Chương 2. Dữ liệu và yêu cầu (đã viết)

| | Mức | Dòng | Việc |
|---|---|---|---|
| ⬜ | P0 | 49–50 | **Sai số liệu:** "cao nhất ở 05/2015 (5,30%) và 01/2016 (3,95%)". 06/2015 (4,14%), 03/2015 (4,07%), 02/2015 (4,03%) đều cao hơn 01/2016. Sửa: "cao nhất ở 05/2015; sau mốc 07/2015, cao nhất ở 01/2016". |
| ⬜ | P0 | 112–114 | **Mâu thuẫn với `online_loop.md`:** "Bộ mô phỏng không sinh lượt mua vay hay thẻ trong giai đoạn lịch sử, nên nhãn chỉ có tới 12/2022", trong khi vòng phản hồi (§5.4) có 702 lượt mua do simulator sinh. Viết lại: lượt mua ở tháng live chỉ sinh ra như *phản ứng với lời chào* trong vòng phản hồi, nên không dùng làm nhãn cho đánh giá offline. |
| ⬜ | P0 | 203–204, 315 | **Đơn vị "dòng" lẫn lộn và mô tả lấy mẫu chưa đủ.** Mã thực tế (`model.py`) lấy mẫu **hai tầng**: (1) mức (khách, tháng): giữ mọi dòng có mua và 5% dòng không mua với trọng số 20 (trọng số nghịch đảo xác suất, không chệch); (2) mức ô (khách, tháng, sản phẩm) trong bảng dài: giữ mọi ô dương và **25%** ô âm (`NEG_RATE = 0.25`), không trọng số, bù bằng công thức odds. "96% dòng không mua" là ở mức (khách, tháng); ở mức ô, tỉ lệ âm là khoảng 99,8%. Ghi cả hai tầng ở đây hoặc ở c4. |
| ⬜ | P1 | 219 | "bốn nhóm người dùng" nhưng bảng 2.4 có **năm** dòng (RM, marketing, khách, hệ thống khác, người vận hành). |
| ⬜ | P1 | 197–199 | "lượt bỏ gần bằng lượt thêm → nhiều lượt thêm là mở lại" là suy luận gián tiếp. Thêm số trực tiếp: tỉ lệ lượt thêm mà khách từng giữ sản phẩm đó (có trong dữ liệu đặc trưng `own_since`, gain 0,415). |
| ⬜ | P1 | 107–108, bảng 2.2 | Nhãn core banking có cửa sổ **3 tháng**, Santander **1 tháng**: nói rõ hệ quả (tỉ lệ dương và Hit@1 hai miền không so trực tiếp được). |
| ⬜ | P1 | 209–210 | Ghi nguồn cho 3,85 / 1,01 / 0,266 (`corebank/offline.md`, chỉ trên 1.369 dòng có mua). `compare.md` ghi 3,73 sản phẩm đủ điều kiện, tính trên mọi dòng: đừng để hai số này lẫn. |
| ⬜ | P1 | 312–317 | Tập kiểm định và kiểm thử chọn theo băm mã khách: nói rõ những khách này có bị loại khỏi tập huấn luyện ở các tháng trước không. Bước nhảy 07/2015 nằm *trong* tập huấn luyện: một câu về ảnh hưởng. |
| ⬜ | P2 | 38 | "Dữ liệu sạch hơn nhiều so với dữ liệu ngân hàng thường gặp": nhận định không có căn cứ. Bỏ vế so sánh. |
| ⬜ | P2 | 116 | "Điểm riêng quan trọng nhất…": viết thẳng "Miền core banking có KG." |

## Chương 3. Lý thuyết (đã viết)

| | Mức | Dòng | Việc |
|---|---|---|---|
| ⬜ | P0 | 68–75 | **Công thức (3.3) đúng nhưng mô tả sai tham số.** r trong công thức là **0,25** (lấy mẫu ô âm ở bảng dài), không phải tỉ lệ ứng với "96% dòng không mua". Tầng (khách, tháng) 5% đã được bù bằng trọng số 20, không qua công thức. Viết lại theo hai tầng (xem c2 P0). Thêm điều kiện để (3.3) đúng: xác suất giữ một ô chỉ phụ thuộc nhãn của chính ô đó (tầng 2 thỏa; tầng 1 không thỏa vì phụ thuộc việc khách có mua sản phẩm *khác*, nên mới phải dùng trọng số). |
| ⬜ | P0 | 51 | "xác suất **biên**" sai thuật ngữ: (3.1) là xác suất có điều kiện theo x, h, i. Ý muốn nói là "không điều kiện theo sự kiện khách có mua", đối lập với q ở (3.2). Đổi chữ, hoặc định nghĩa rõ ngay tại chỗ. |
| ⬜ | P1 | 61 | Làm mạnh lập luận: khi nhân bản mỗi lượt mua thành một mẫu, q_i = E[y_i \| có mua] / E[Σy \| có mua] = p_i / Σ_j p_j **đúng chính xác**, không cần giả định "mua nhiều nhất một sản phẩm". Kết luận đi kèm: chênh lệch RQ1 là sai số *ước lượng* (dung lượng, mẫu), không phải khác biệt mục tiêu. Dẫn sang hurdle ở mục xuyên suốt. |
| ⬜ | P1 | 36–37 | 𝓔_{u,t} được định nghĩa là "sản phẩm chưa giữ", nhưng tên là "đủ điều kiện" và c1/c2 dùng "đủ điều kiện" theo nghĩa luật ontology. Định nghĩa: 𝓔 = {i chưa giữ} ∩ {i thỏa luật}. Ghi rõ Santander không có luật (chỉ "chưa giữ"). |
| ⬜ | P1 | 57–58 | **Đã kiểm mã:** `multiclass_fit` học softmax trên **cả 22 lớp** (c4 dòng 100 cũng ghi vậy), không phải trên 𝓔. Sửa (3.2): mẫu số chạy trên mọi j; sản phẩm đã giữ bị che khi xếp hạng (chuẩn hóa lại trên 𝓔 nếu cần). |
| ⬜ | P1 | 83 | LightGBM dùng xấp xỉ bậc hai (gradient và hessian), không chỉ "khớp gradient âm". Thêm một vế. Hai đóng góp chính của bài báo LightGBM là GOSS và EFB: nhắc một câu (đề tài không bật GOSS). |
| ⬜ | P1 | 90–91 | Bảng tham số chưa đủ. Mã có: `num_leaves` 63, `learning_rate` 0,05, `min_data_in_leaf` 200, `feature_fraction` 0,8, `bagging_fraction` 0,8, `bagging_freq` 1, `lambda_l2` 1,0, tối đa 3000 vòng, dừng sớm 100 vòng theo AP trên valid, `seed` 7. Đưa thành bảng ở c4 §4.2, kèm dòng "tham số chọn bằng tay hay tìm kiếm". |
| ⬜ | P1 | 93–96 | SHAP tính trên **log-odds thô trước hiệu chỉnh** (docstring `model.py`), trong khi xác suất hiển thị là sau isotonic. Ghi rõ để lý do và xác suất không bị hiểu là cùng một thang. |
| ⬜ | P1 | 109–111 | Isotonic riêng cho mỗi sản phẩm trên valid 10% khách: các sản phẩm có rất ít mẫu dương ở valid (`ctju`, `pres`, `hip`…) dễ quá khớp (đúng là thấy `reca` xấu đi). Thêm câu về số dương tối thiểu, hoặc gộp và lùi về Platt/hằng số. |
| ⬜ | P1 | 120–128 | Khi tỉ lệ nền khoảng 10⁻⁵ thì ECE có thang khoảng tỉ lệ nền. Thêm *Brier skill score* = 1 − Brier / Brier(hằng số) và tỉ số p̄ / ȳ (calibration-in-the-large). Để c5 dùng được các chỉ số này. |
| ⬜ | P1 | 145–152 | TransE: ghi chuẩn L1 hay L2, ràng buộc chuẩn hóa ‖e‖ = 1 của bài gốc, giá trị γ, số mẫu âm, số epoch, chiều 32 (đang chỉ có ở `kge.md`). Ghi nút đầu là khách hay tài khoản (`kge.md` có 5.403 tài khoản). |
| ⬜ | P1 | 200–203 | Bootstrap "trên các dòng": Santander một tháng nên dòng = khách, đúng. Core banking có nhiều tháng mỗi khách, nên phải lấy mẫu **theo khách** (cluster bootstrap), nếu không CI sẽ hẹp giả. Ghi rõ (`online_loop.md` đã làm theo khách). |
| ⬜ | P1 | bảng 3.1 | Thêm các độ đo c5 sẽ dùng mà bảng chưa có: Gini hiển thị, độ cá nhân hóa, tỉ số MAP@3 nhóm xấu nhất / tốt nhất (công bằng), precision@q. Lift@q: mẫu số là tỉ lệ mua **trong khách đủ điều kiện**. |
| ⬜ | P1 | 226 | "nhạy hơn A/B nhiều lần" cần số và trích dẫn (Chapelle 2012 báo cáo khoảng 10–100 lần). |
| ⬜ | P1 | 240–242 | IPS không chệch **với điều kiện** π₀(a\|x) > 0 ở mọi a mà π chọn (support). Thêm vào. |
| ⬜ | P2 | 21 | "học được điều gì đó vượt qua độ phổ biến": viết chính xác hơn, ví dụ "để thứ hạng khác độ phổ biến". |
| ⬜ | P2 | 214–218 | Công thức (3.x) cỡ mẫu là dạng phương sai không gộp: ghi tên. Kiểm lại: p₁ = 1,08%, tăng 10% → n ≈ 151 nghìn, khớp `online_sim.md`. |

## Chương 4. Thiết kế, triển khai, đánh giá (đã viết, review bản nháp chưa commit lúc 15/12 22:xx)

| | Mức | Dòng | Việc |
|---|---|---|---|
| ⬜ | P0 | 99–103, 126–128 | **RQ1 bị nhiễu do khác bộ đặc trưng và khác mức tinh chỉnh.** Theo mã (`santander.py` `MC_COLS`), `kaggle_multiclass` thấy 4 đại lượng lịch sử (lag1, cnt, since, adds) của **cả 22 sản phẩm** trong mỗi mẫu. v2 thấy cờ đang giữ của mọi sản phẩm cộng lịch sử chi tiết (lag1–3, cnt, since, adds, drops) của **riêng sản phẩm đang xét**. Tham số cũng khác (31 lá / lr 0,07 / `feature_fraction` 0,6 so với 63 lá / lr 0,05 / 0,8), cả hai đặt bằng tay. Vì vậy 0,0064 là chênh của *cả gói* (cách phát biểu + đặc trưng + tham số), không riêng cách phát biểu. Ghi rõ trong §4.2 và §5.1, hoặc chạy thêm v2 với đặc trưng lịch sử chéo sản phẩm. |
| ⬜ | P0 | 143–144 vs 129–130 | **Thứ hạng được phục vụ khác thứ hạng được đánh giá.** Tầng phục vụ xếp theo *p đã hiệu chỉnh × giá trị sản phẩm* (rồi qua luật, ngưỡng 0,3%, cool-down), còn MAP@3/Hit@1 chấm thứ hạng theo p (core banking: điểm **thô**). Phải nói rõ: độ đo offline đo *mô hình*, không đo danh sách khách thật sự thấy; hoặc báo thêm MAP@3 của danh sách sau tầng phục vụ. |
| ⬜ | P0 | 106 | Tiêu đề "LightGBM đa nhiệm dạng dài": bỏ "đa nhiệm" (xem mục xuyên suốt). |
| ⬜ | P0 | 388 | "giá của xác suất hiệu chỉnh": sửa thành giá của cách phát biểu cho xác suất biên. Dòng 218 đã viết đúng hướng này. |
| ⬜ | P1 | 126 | Chỉ nêu tầng lấy mẫu 25% ô âm. Santander còn tầng (khách, tháng) 5% với trọng số 20 (c2 dòng 315): nhắc một vế cho khớp, kèm tham số còn thiếu (`feature_fraction` 0,8, `bagging` 0,8, `lambda_l2` 1, tối đa 3000 vòng, seed 7). |
| ⬜ | P1 | 239 | v2 core banking 0,804 / 0,894 là champion xếp theo điểm **thô**; xếp theo điểm đã hiệu chỉnh trên test là 0,820 / 0,905 (`corebank/offline.md`). Thêm chú thích, và đây là chỗ minh họa tốt cho quy tắc 4 ở dòng 178. Đồng thời đối chiếu với c1 dòng 128 (0,899 lấy từ `kge.md`). |
| ⬜ | P1 | 139–140 | Luật thẻ junior "25–60 tuổi" là luật **theo tuổi**: nói rõ ở đây rằng luật được áp nhưng không được nêu làm lý do (`RECSYS-V2.md` dòng 578), để khớp c2 dòng 270–272. Kiểm lại con số 25–60 cho "junior" (tên gợi ý khách trẻ); nếu đúng như dữ liệu Berka thì thêm một chú thích. |
| ⬜ | P1 | 261–262 | "Đồ thị có ích khi mang thêm ngữ cảnh về khách": ablation chưa tách được đóng góp từng thành phần (biến thể "bỏ vị trí, tài khoản" có ±0,108). Thêm vế "dù chưa tách được phần đóng góp của từng loại cạnh". |
| ⬜ | P1 | 264–265 | TransE là dự đoán liên kết, không phải "tìm sản phẩm tương tự". Câu kết nên nói: các phương pháp chỉ dựa trên *quan hệ khách–sản phẩm* (CF, LightGCN, phần lớn KG) thiếu tín hiệu hành vi. |
| ⬜ | P1 | 356–357 | Loại các cặp đã được chào khỏi nhãn khi huấn luyện lại làm lệch phân bố (các cặp có điểm cao bị loại có hệ thống). Nêu hạn chế này và cách sửa: dùng nhóm holdout làm nhãn không bị can thiệp, hoặc gán trọng số theo xác suất được chào. |
| ⬜ | P1 | bảng 4.4 | p95 từ 8 lần đo Athena (và 30 lần cho API) không ổn định. Ghi "p95 (ước lượng thô)" hoặc chỉ báo min / trung vị / max. |
| ⬜ | P1 | 365–366 | Số hàm test (57 / 7 / 27): kiểm lại bằng `pytest --collect-only` ngay trước khi nộp. |
| ⬜ | P2 | 376 | "Kiểm thủ công" → "Kiểm thử thủ công". |
| ⬜ | P2 | 157–158 | Trộn `\parencite` với `~\cite` ở các chương khác: thống nhất một kiểu. |
| ✅ | P1 | 187, 210 | Tháng: chú thích "tháng nhãn 2016-05" khớp bảng 2.5 (đặc trưng 04/2016). Ổn. |
| ✅ | P1 | 252–258 | Giải thích ALS suy biến (reg chọn trên valid, ±0,10 khi reg nhỏ) đã có. Tốt. |

Còn thiếu trong c4: bảng tham số TransE (chiều 32, γ, chuẩn, epoch, số mẫu âm) và LightGCN (số tầng, chiều, epoch); ảnh chụp màn hình (todo dòng 350).

## Chương 5. Đóng góp (chưa viết)

- ⬜ **[P0] §5.1 Hiệu chỉnh:** đừng dựa vào ECE. Báo theo từng sản phẩm có từ 100 lượt mua trở lên ở test (khoảng 8 sản phẩm): Brier skill score trước/sau, p̄/ȳ, và **số kỳ vọng so với số thực ở top-k** (đây mới là thứ chiến dịch dùng). Thông điệp trung thực: ở nhóm điểm cao, mô hình dự đoán *thấp* số người mua: `nomina` top 1% kỳ vọng 550, thực 665 (−17%); `tjcr` 439 so với 487; `ecue` 225 so với 276. Nguyên nhân khả dĩ là trôi giữa tháng hiệu chỉnh (03/2016) và tháng test. Đề xuất hiệu chỉnh lại theo tháng gần nhất.
- ⬜ **[P0] §5.2 Nhắm khách:** không trích lift của sản phẩm có < 50 lượt mua (`ctju` lift 57 với 7 lượt, `dela` 66,7 với 9 lượt). ROI phụ thuộc hoàn toàn giá trị và chi phí giả định: ghi "giả định" ngay trong tiêu đề bảng. OPE (§8 `offline.md`): log là *mô phỏng* với ε = 0,3, một lần chạy; báo phương sai hoặc nhiều seed trước khi nói DR "chệch ít nhất".
- ⬜ **[P0] §5.3 KG:** kết quả âm (KG embedding làm MAP@3 giảm 0,8985 → 0,8807 ± 0,0192) ghi kèm ±; tỉ trọng gain `own_kge` 3,9% nghĩa là mô hình *có dùng* embedding nhưng không có ích, nên nói là quá khớp chứ không phải "không dùng". Đóng góp riêng của taxonomy **chưa tách được** (`kge_ablation.md`): phải giữ đúng câu này. 99,6% gợi ý có lý do là "không tính luật"; ghi rõ.
- ⬜ **[P0] §5.4 Online:** khách ảo trả lời theo **nhãn thật** của tháng sau, nên A/B mô phỏng chỉ phản ánh lại độ chính xác offline cộng mô hình phản hồi giả định (`examine` (1,0; 0,6; 0,4), `a_buy` 0,5, `fatigue` 0,7…). Thông điệp đúng: mô phỏng kiểm chứng *công cụ thống kê* (cỡ mẫu, SRM, nhìn trộm), không kiểm chứng mô hình. Nhìn trộm 21% trên 300 lần chạy: CI khoảng [16%; 26%]. Interleaving 8.000 khách: 7.492 hòa (94%), nên nói về độ nhạy thực tế khi tín hiệu thưa. Bandit: một lần chạy.
- ⬜ **[P1]** Bảng tham số của mô hình phản hồi trong bộ mô phỏng + một phân tích độ nhạy nhỏ (ví dụ đổi `a_buy` 0,3 / 0,5 / 0,7).

## Chương 6, tóm tắt, phần đầu

- ⬜ **[P0]** Hạn chế phải có: (1) chỉ một tháng test Santander; (2) 9 sản phẩm có < 10 lượt mua ở test; (3) chưa có đối chứng hurdle; (4) chưa có thí nghiệm khách mới cho KG; (5) online và một phần core banking là mô phỏng; (6) kết quả vòng phản hồi là một lần chạy.
- ⬜ **[P1]** `front/phan-cong.tex` và `front/tom-tat.tex`: đổi "LightGBM đa nhiệm".
- ⬜ **[P2]** `front/thuat-ngu.tex`: thêm ablation, lift (đã có), KG embedding, core banking, SRM, OPE, IPS/SNIPS/DR, PSI, SHAP, isotonic, Brier.

---

## Nhật ký review

- 15/12 22:xx: review ch.1 (`47b0a74`), ch.2 (`da603a2`), ch.3 (`7450190`). Văn phong (humanizer, giọng CN-05): ch.1 khoảng 5/100, ch.2–3 tương tự, đọc như người viết. Lỗi chủ yếu nằm ở lập luận và tham số, không phải ở giọng văn.
- 15/12 22:xx: review c4 (bản nháp đang sửa). Hai P0 mới: RQ1 bị nhiễu do khác bộ đặc trưng / tham số giữa v2 và `kaggle_multiclass`; thứ hạng phục vụ (p × giá trị, sau luật) khác thứ hạng được chấm offline. Văn phong c4 ổn (đánh dấu đậm ở đầu mục liệt kê hợp với thể loại).
