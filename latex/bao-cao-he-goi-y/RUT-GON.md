# Plan rút gọn báo cáo IT4613: 74 → 50–58 trang

**Kết quả (19/12):** đã làm A1–A4, B1–B24 (trừ B4: giữ bảng 1.2 ở c1, c4 trỏ về) và một phần C (OPE bỏ bảng, interleaving/bandit gộp một đoạn, C3 giữ nguyên bảng 4.2). **74 → 54 trang**: c1 4 tr., c2 7, c3 8, c4 9, c5 11, c6 3, TLTK 2. Build sạch (0 tham chiếu chưa định nghĩa, 0 overfull). Mục C còn lại (bỏ thuật ngữ, rút bảng 4.2, rút "Chia tập") chỉ cần nếu muốn dưới 50.

Hiện trạng (build 17/12, bản `02b8c6e`): 74 trang, gồm khoảng 12 trang phần đầu (bìa → thuật ngữ), 59 trang thân bài và 3 trang tài liệu tham khảo.

| Chương | Trang | Mục tiêu ~55 tr. | Mục tiêu ~50 tr. |
|---|---|---|---|
| Phần đầu | ~12 | 10 | 9 |
| c1 Giới thiệu | 6 (1–6) | 3,5 | 3 |
| c2 Dữ liệu, yêu cầu | 10 (7–16) | 7 | 6 |
| c3 Lý thuyết | 11 (17–27) | 7 | 6 |
| c4 Thiết kế, đánh giá | 13 (28–40) | 9,5 | 8,5 |
| c5 Đóng góp | 15 (41–55) | 11,5 | 10 |
| c6 Kết luận | 4 (56–59) | 2,5 | 2 |
| Tài liệu tham khảo | 3 | 3 | 3 |
| **Tổng** | **74** | **~54** | **~48** |

Nguyên tắc:
- Không đổi định dạng của mẫu (cỡ chữ 13pt, giãn dòng 1,5, lề) để "lách" số trang.
- Không bỏ hạn chế, khoảng tin cậy, kết quả âm hoặc các câu đã sửa theo REVIEW.md. Chỉ bỏ phần lặp và phần giáo trình.
- Sau mỗi chương, build lại và đối chiếu số liệu với REVIEW.md (lượt 4).

## A. Việc xuyên suốt: mỗi kết quả chỉ nêu đầy đủ một lần (tiết kiệm ~4 trang)

Hiện nay các kết quả chính lặp ở 6 chỗ: tóm tắt, c1 §1.3 (đóng góp), c4 §4.4, c5, c5 §5.5 (bảng 5.9) và c6 §6.1. Ví dụ, con số 0,0064 MAP@3 xuất hiện 9 lần.

| # | Việc | Tiết kiệm |
|---|---|---|
| A1 | c1 §1.3, phần "Đóng góp gồm bốn phần": bỏ mọi con số, mỗi đóng góp còn 1–2 dòng kèm `\cref` tới mục ở c5. | ~1 tr. |
| A2 | c5 §5.5: bỏ bảng 5.9 "Tóm tắt các đóng góp" (trùng c6 §6.1), kết chương còn 1 đoạn. | ~1,2 tr. |
| A3 | c6 §6.1: ba đoạn RQ1–RQ3, mỗi đoạn còn 3–4 dòng trả lời thẳng, chỉ giữ con số chốt. Giữ nguyên đoạn Hạn chế. | ~1 tr. |
| A4 | c5: các tiểu mục "Vấn đề" đang nhắc lại c1. Mỗi mục còn 2–3 dòng; đoạn "Giá về độ chính xác" ở §5.1.3 chỉ trỏ về bảng 4.3, không nhắc lại số. | ~0,8 tr. |

## B. Theo chương

### Phần đầu (~2 trang)
- B1. Bỏ "Danh mục hình vẽ": cả bài chỉ có 3 hình. Giữ danh mục bảng (32 bảng). Trước khi bỏ, kiểm mẫu của lớp có bắt buộc danh mục này không.
- B2. Bảng thuật ngữ: bỏ các mục chỉ dùng 1–2 lần và đã giải thích tại chỗ (NBO, Ablation, Top-K, Isotonic, GBDT).

### c1 (6 → 3,5 trang)
- B3. Gộp §1.1 Đặt vấn đề với §1.2 Mục tiêu, bỏ phần bối cảnh chung về hệ gợi ý.
- B4. Bảng 1.2 (mô hình theo cách tiếp cận) trùng với c4 §4.2.1 và bảng 4.4. Chuyển bảng này sang c4, thay cho phần liệt kê đối chứng ở đó; c1 chỉ còn một câu.
- B5. §1.4 Bố cục còn 4–5 dòng, mỗi chương một câu.

### c2 (10 → 7 trang)
- B6. Hình 2.2 (lượt thêm của 24 sản phẩm) và bảng 2.3 (8 sản phẩm nhiều lượt nhất) nói cùng một ý. Giữ hình, bỏ bảng; hoặc ngược lại.
- B7. §2.4 Yêu cầu (64 dòng nguồn): gộp chức năng và phi chức năng vào bảng 2.4. Phần "yêu cầu đối với quy trình đánh giá" chuyển sang c4 §4.3 (giao thức đánh giá), vì hiện hai chỗ nói cùng nội dung.
- B8. Bảng 2.5 (lỗi dữ liệu và cách xử lý) còn 4–5 dòng chính. Các lỗi nhỏ gom vào một câu.
- B9. Bảng 2.2 (so sánh hai miền) và văn bản §2.2 đang lặp nhau: giữ bảng, rút văn bản.

### c3 (11 → 7 trang)
Chương này đang dài nhất về phần "giáo trình", người chấm đã biết các nội dung này.
- B10. §3.1 Các cách tiếp cận (CF/CB/KB/hybrid) còn nửa trang, chỉ giữ điều liên quan tới bài toán ngân hàng (danh mục nhỏ, tương tác thưa).
- B11. §3.3 GBDT và LightGBM (27 dòng): giữ hàm mục tiêu và một đoạn về leaf-wise, histogram; bỏ phần diễn giải boosting chung.
- B12. §3.6 Độ đo (53 dòng): bảng 3.1 đã định nghĩa đủ, nên bỏ phần văn bản lặp lại định nghĩa. Chỉ giữ ghi chú về trần của lift và lý do không dùng ECE.
- B13. §3.7 Đánh giá online: mỗi phương pháp (A/B, interleaving, bandit, OPE) còn 2–3 dòng kèm công thức chính.
- B14. §3.8 Công nghệ, bảng 3.2: bỏ, hoặc gộp vào hình kiến trúc 4.1. Hiện c4 §4.1 nhắc lại các công nghệ này.

### c4 (13 → 9,5 trang)
- B15. §4.1 Kiến trúc (80 dòng): giữ hình 4.1 và một đoạn mô tả luồng. Bảng 4.1 (module) trùng với hình nên bỏ, hoặc còn 4 dòng.
- B16. Gộp §4.2.4 (các họ thuật toán trên core banking) vào §4.2.1 (đối chứng), dùng bảng 1.2 chuyển sang (B4).
- B17. §4.5.1 Reco API: gộp bảng endpoint 4.5 và bảng độ trễ 4.6 thành một bảng nhỏ, hoặc chỉ ghi độ trễ p50/p95 trong một câu.
- B18. §4.5.2–4.5.3 (app, vòng huấn luyện lại) còn 1 đoạn mỗi mục, kèm 1–2 ảnh chụp màn hình (đang thiếu, xem REVIEW.md). Ảnh thay được nhiều chữ mô tả.
- B19. §4.6 Kiểm thử còn một đoạn (số test, loại test, kết quả).

### c5 (15 → 11,5 trang)
- B20. §5.1 Chất lượng xác suất (63 dòng): sau bảng 5.1 đang có danh sách 5 nhận xét dài. Rút còn 3 nhận xét: (i) BSS gần như không đổi; (ii) số kỳ vọng ở top 1%: 5 sản phẩm thiếu, 3 thừa, `ctma` −25%; (iii) với sản phẩm hiếm, ECE tăng sau isotonic. Giữ nguyên các con số đã kiểm.
- B21. §5.2 OPE (31 dòng và bảng 5.3): log mô phỏng, chỉ một lần chạy, bằng chứng yếu. Rút còn nửa trang, hoặc bỏ bảng 5.3 và nêu kết quả trong 2 câu.
- B22. §5.3 KG: đoạn "KG giải thích" (48 dòng) còn khoảng 25 dòng, giữ bảng 5.5. Đoạn ablation KG (33 dòng) còn khoảng 20 dòng, giữ bảng 5.4 và câu "chưa tách được đóng góp của taxonomy".
- B23. §5.4 Giải pháp (35 dòng): bảng 5.6 tham số mô phỏng đã đủ, nên bỏ phần văn bản kể lại tham số. Đoạn vòng phản hồi (42 dòng) còn khoảng 20 dòng, giữ bảng 5.8 và câu "nhất quán ở hạng 1–2, một lần chạy".

### c6 (4 → 2,5 trang)
- B24. Như A3. §6.2 Hướng phát triển: mỗi hướng một câu, không lặp lại lý do đã viết ở phần Hạn chế.

## C. Nếu muốn xuống dưới 50 trang (cắt thêm ~6 trang)

Các phần dưới đây có nội dung riêng, nhưng là bằng chứng phụ:
- C1. Bỏ hẳn OPE (bảng 5.3 và đoạn §3.7 về IPS/SNIPS/DR), chỉ nhắc trong Hướng phát triển. Khoảng −1,5 tr.
- C2. Interleaving và bandit: mỗi cái còn 1 câu kết quả trong §5.4 kèm định nghĩa 1 dòng ở c3. Khoảng −1 tr.
- C3. Bảng 4.2 (tham số v2 so với softmax) còn các dòng khác nhau giữa hai mô hình. Khoảng −0,5 tr.
- C4. §2.5 "Chia tập" (37 dòng) còn bảng 2.6 và 5 dòng về embargo nhãn 3 tháng. Khoảng −0,7 tr.
- C5. Bỏ bảng thuật ngữ, giải thích viết tắt ở lần dùng đầu tiên. Khoảng −1,5 tr. Chỉ làm nếu mẫu không bắt buộc bảng này.

## Thứ tự làm đề xuất

1. A1–A4 và B24 trước: lời lớn nhất (~5 tr.), rủi ro thấp vì chỉ xoá chỗ lặp.
2. c3 (B10–B14): ~4 tr.
3. c4 (B15–B19), làm cùng lúc chèn ảnh chụp màn hình.
4. c2, c1, phần đầu.
5. Build lại, đếm trang. Nếu vẫn trên 58 trang mới làm mục C.
6. Rà lại REVIEW.md: các câu đã sửa ở lượt 1–4 không được mất (đặc biệt: "do cả gói, không do hiệu chỉnh", `ctma` 25%, "một lần chạy", "chưa tách được taxonomy", hạn chế 1–6).
