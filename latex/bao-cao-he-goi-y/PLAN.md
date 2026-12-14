# Kế hoạch viết: báo cáo cuối kỳ IT4613 Hệ gợi ý

Đề tài: *Gợi ý sản phẩm tài chính cho khách hàng ngân hàng: đánh đổi giữa độ chính xác xếp hạng, xác suất hiệu chỉnh và tri thức đồ thị*.
Bố cục và trình bày theo báo cáo Nhóm 06 (`172917_Nhom06.pdf`). Một người làm (Trịnh Hải Nam).

**Hạn:** nháp đủ 6 chương trước **18/12/2026**, chốt và nộp **20/12/2026**.

Đường dẫn nguồn dưới đây tính từ gốc repo `fingraph-docs`. Trạng thái: ⬜ chưa viết · 🟨 nháp · ✅ xong.

## Thứ tự viết

1. **Chương 2, chương 4**: đã có số liệu sẵn, chỉ cần chuyển thành văn và bảng.
2. **Chương 5**: phần đóng góp, mỗi mục chia Vấn đề / Giải pháp / Kết quả.
3. **Chương 3**: viết lý thuyết vừa đủ cho những gì chương 4–5 dùng.
4. **Chương 1, chương 6, tóm tắt, lời cảm ơn**: viết sau cùng.
5. Vẽ hình, rà danh mục từ viết tắt, đặt `\nhapfalse` rồi xuất bản nộp.

## Chi tiết theo mục

| Mục | Ý chính | Nguồn | Số liệu / hình cần | TT |
|---|---|---|---|---|
| **Ch.1 Giới thiệu** | | | | |
| 1.1 Đặt vấn đề | NBO ngân hàng: ít sản phẩm, nhiều khách, mua mới hiếm; cần xác suất; cần giải thích | `etl/RECSYS-SANTANDER.md` §1, `etl/RECSYS-V2.md` §1, §12 | 3–5% khách/tháng thêm sản phẩm | ⬜ |
| 1.2 Mục tiêu, phạm vi | 2 miền, offline + online mô phỏng, Reco API + portal | như trên | Bảng 1.1 RQ (đã có khung) | 🟨 |
| 1.3 Định hướng giải pháp | Bảng mô hình và cách tiếp cận; 4 đóng góp | `RECSYS-SANTANDER.md` §4 | Bảng 1.2 mô hình | ⬜ |
| 1.4 Bố cục | | | | ⬜ |
| **Ch.2 Dữ liệu, yêu cầu** | | | | |
| 2.1 Santander | Quy mô, chất lượng, mức nhảy số khách ở 7-2015 | `bao-cao/recsys/v2/reports/santander/data.md` §Theo tháng, §Giá trị thiếu; `RECSYS-SANTANDER.md` §6.1 | Bảng quy mô; **Hình 2.1** số khách và tỉ lệ thêm theo tháng | ⬜ |
| 2.2 Core banking | Berka dời năm + simulator, 4 sản phẩm, có KG; phần nào là mô phỏng | `RECSYS-V2.md` §1, §12.1 | Bảng so sánh 2 miền | ⬜ |
| 2.3 Hành vi mua | 5 sản phẩm chiếm 80% lượt thêm; bỏ `ahor`, `aval`; phần lớn là mở lại | `santander/data.md` §Theo sản phẩm | **Hình 2.2** lượt thêm theo sản phẩm | ⬜ |
| 2.4 Yêu cầu | Chức năng (RM, chiến dịch, API); yêu cầu đánh giá; phi chức năng | `RECSYS-V2.md` §6–7 | Bảng chức năng | ⬜ |
| 2.5 Tiền xử lý, chia tập | Lỗi nguồn ở silver; nhãn "thêm sản phẩm"; chia theo thời gian | `RECSYS-SANTANDER.md` §3.1–3.3 | Bảng train / valid / test (test: 184.885 khách, 5.644 có thêm) | ⬜ |
| **Ch.3 Lý thuyết** | | | | |
| 3.1–3.2 Tiếp cận gợi ý; phân loại theo sản phẩm | CF/CB/KB/hybrid; bảng dài khách × sản phẩm so với softmax | giáo trình; `RECSYS-V2.md` §3.1 | công thức | ⬜ |
| 3.3 LightGBM | GBDT, leaf-wise, đa nhiệm | `RECSYS-V2.md` §3.1 | | ⬜ |
| 3.4 Hiệu chỉnh | Isotonic, ECE | `RECSYS-V2.md` §3.2 | công thức ECE | ⬜ |
| 3.5 KG trong gợi ý | Ontology `fin:`, đặc trưng đồ thị, KG embedding, SHACL | `etl/KG-ONTOLOGY-THEORY.md`, `RECSYS-V2.md` §3.4 | | ⬜ |
| 3.6 Độ đo | Hit@K, MAP@K, nDCG, lift, ECE, công bằng, CI bootstrap | `RECSYS-V2.md` §4 | Bảng định nghĩa độ đo | ⬜ |
| 3.7 Đánh giá online | A/B, A/A, interleaving, bandit, off-policy | `RECSYS-V2.md` §5 | | ⬜ |
| 3.8 Công nghệ | | `RECSYS-V2.md` §2 | Bảng thư viện | ⬜ |
| **Ch.4 Thiết kế, đánh giá** | | | | |
| 4.1 Kiến trúc | Lake → đặc trưng → huấn luyện → Reco API → portal; sự kiện phản hồi | `RECSYS-V2.md` §2, §14.2 | **Hình 4.1** kiến trúc; bảng module | ⬜ |
| 4.2 Cài đặt mô hình | 3 đối chứng + v2; so sánh họ thuật toán trên core banking | `RECSYS-SANTANDER.md` §4; `bao-cao/recsys/v2/reports/corebank/compare.md` | Bảng đặc trưng; bảng so sánh họ thuật toán | ⬜ |
| 4.3 Giao thức đánh giá | Chống rò rỉ, chọn trên valid, test một lần | `RECSYS-V2.md` §4 | | ⬜ |
| 4.4 Kết quả chính | v2 thấp hơn `kaggle_multiclass` một chút; `repeat` đã mạnh | `santander/offline.md` §1, §1a | Bảng 4.1 (đã có số) | 🟨 |
| 4.5 Ứng dụng minh họa | Reco API; portal RM: top sản phẩm + lý do | `RECSYS-V2.md` §7, §12.2; `etl/SAN-PHAM-CUOI.md` | **Ảnh chụp** portal (2–3 ảnh) | ⬜ |
| 4.6 Kiểm thử | AppTest, kiểm thử app | `RECSYS-V2.md` §8.5; `etl/KIEM-THU-APP.md` | | ⬜ |
| **Ch.5 Đóng góp** | | | | |
| 5.1 Hiệu chỉnh và độ chính xác (RQ1) | Thua 0,0064 MAP@3, CI [0,0026; 0,0104], đổi lại ECE < 0,001 | `santander/offline.md` §1, §3 | **Hình 5.1** reliability diagram trước/sau | ⬜ |
| 5.2 Nhắm khách, giá trị (RQ3) | Lift top 1%: thẻ tín dụng 58 lần, lương 60 lần; giá trị chiến dịch là giả định; off-policy | `santander/offline.md` §2, §7, §8 | **Hình 5.2** lift theo phân vị | ⬜ |
| 5.3 Tri thức đồ thị (RQ2) | Đặc trưng KG, KG embedding, lý do gợi ý, SHACL; nêu cả kết quả âm | `corebank/kge.md`, `kge_ablation.md`, `explain_eval.md`, `shacl.md`; `RECSYS-V2.md` §3.4, §13.2 | Bảng ablation | ⬜ |
| 5.4 Online mô phỏng (RQ3) | A/B p = 0,31; A/A và nhìn trộm; interleaving; bandit; vòng phản hồi; công bằng | `santander/online_sim.md`; `corebank/online_loop*.md`, `fairness.md` | Bảng A/B; **Hình 5.3** bandit | ⬜ |
| 5.5 Kết chương | | | Bảng tóm tắt kết quả | ⬜ |
| **Ch.6 Kết luận** | Trả lời RQ1–3; hạn chế; hướng phát triển | `RECSYS-SANTANDER.md` §6.3, §7; `RECSYS-V2.md` §10 | | ⬜ |

## Hình cần vẽ

Script `scripts/ve_hinh.py` (sẽ viết) đọc bảng trong các báo cáo `.md` ở trên, vẽ bằng matplotlib với font Times và xuất PDF vào `figures/`.

| Hình | Nội dung | Dữ liệu |
|---|---|---|
| 2.1 | Số khách và tỉ lệ khách thêm sản phẩm theo tháng, đánh dấu các mốc chia tập | `santander/data.md` §Theo tháng |
| 2.2 | Lượt thêm theo sản phẩm (long tail) | `santander/data.md` §Theo sản phẩm |
| 4.1 | Sơ đồ kiến trúc (TikZ hoặc draw.io xuất PDF) | `RECSYS-V2.md` §2 |
| 4.2–4.3 | Ảnh chụp portal | chụp từ portal |
| 5.1 | Reliability diagram trước/sau isotonic | `santander/offline.md` §3 |
| 5.2 | Lift theo phân vị khách | `santander/offline.md` §2 |
| 5.3 | Phân bổ lưu lượng của bandit theo thời gian | `santander/online_sim.md` §4 |

## Việc cần bạn xác nhận

- MSSV `20225054` (suy ra từ email trường) và mã lớp `172917` trong `main.tex`.
- Tên đề tài.
