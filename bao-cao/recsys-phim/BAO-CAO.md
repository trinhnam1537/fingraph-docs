# Báo cáo môn Hệ gợi ý (IT4613): CineGraph, hệ gợi ý phim trên phản hồi ngầm

Sản phẩm:
- app: https://d1bo3eiles6ck1.cloudfront.net
- mã nguồn: repo `trinhnam1537/cinegraph` (mô hình + app), `banking_lakehouse_etl` (luồng dữ liệu), repo hạ tầng (Terraform)

Số liệu trong báo cáo lấy từ bản champion `v20261231-1441-f74c`; tệp gốc nằm trong `so-lieu/`.

## 1. Đặt vấn đề

Đề tài trước (gợi ý sản phẩm ngân hàng) có hai hạn chế: chỉ có 4 sản phẩm đầu ra, và không có tương tác người dùng–sản phẩm theo kiểu nghe nhạc hay xem phim. Đề tài này chuyển sang miền phim, có hàng chục nghìn sản phẩm và hàng chục triệu tương tác.

**Bài toán.** Gợi ý top-N phim cá nhân hoá từ phản hồi ngầm, xét hai tình huống:

1. **Người dùng cũ:** từ lịch sử, dự đoán những phim họ sẽ đánh giá cao trong 6 tháng tới.
2. **Người dùng mới** (khởi động lạnh): người vừa đăng ký chỉ cho biết vài thể loại ưa thích và thích vài phim; hệ thống phải gợi ý được ngay.

**Phản hồi.**
- MovieLens: rating ≥ 4 là dương.
- Trong app, mỗi hành vi được quy về thang rating:

| Hành vi | Điểm quy đổi |
|---|---|
| Thích, bấm "Xem", thêm vào danh sách | 4,5 |
| Mở hồ sơ phim | 3,5 (chưa đủ là dương) |
| Không thích | 1 |
| Tự chấm sao | giữ nguyên điểm |

Đây là phản hồi ngầm điển hình: không có giá trị âm tường minh cho phần lớn cặp (người dùng, phim), nên bài toán là xếp hạng chứ không phải dự đoán điểm.

## 2. Dữ liệu

| Bộ | Quy mô | Dùng cho |
|---|---|---|
| MovieLens-25M (GroupLens) | 25.000.095 rating, 162.541 người dùng, 62.423 phim; 1.093.360 tag; genome 1.128 tag × 13.816 phim | Tương tác, nội dung (genome) |
| TMDB `movies_metadata` (Kaggle) | 45.466 phim | Mô tả, poster, thời lượng, ngôn ngữ, hãng |
| Tương tác app CineGraph | Ghi thật trong Postgres, CDC lên lake | Người dùng mới, vòng học lại, A/B |

Dữ liệu đi qua luồng có sẵn của data platform, cùng luồng với hệ thống FinGraph:
- nguồn → `landing` (S3) → **silver** (Iceberg, kiểm chất lượng: số dòng tối thiểu, tỉ lệ lỗi ép kiểu) → **gold** `movie_interaction`, `movie_catalog`, `movie_user`;
- tiếp theo là **pretrain**, chia tập theo thời gian.

Email, mật khẩu và tên hiển thị không bao giờ lên lake.

**Chia tập theo thời gian, dùng một mốc chung cho mọi người dùng** (không chia ngẫu nhiên, để tránh rò thông tin tương lai):

| Tập | Khoảng | Tương tác | Người dùng | Dương |
|---|---|---:|---:|---:|
| train | đến 20/11/2018 | 23.619.532 | 155.927 | 11.763.990 |
| valid | 21/11/2018 – 20/5/2019 | 752.196 | 7.856 | 377.564 |
| test | 21/5/2019 – 21/11/2019 | 628.367 | 6.904 | 311.257 |

Từ vựng là các phim có ≥ 20 lượt dương trong cửa sổ học. Khi đánh giá có 11.802 phim. Đích của một người dùng là các phim dương trong test mà người đó chưa xem trong cửa sổ học.

## 3. Kiến trúc hệ thống

```
MovieLens / TMDB ──► landing ──► silver_movies.* ──► gold.movies ──► pretrain.movies (chia theo thời gian)
App (Postgres cinema) ──CDC──┘                                           │
                                                                         ▼
       Fargate: train 3 cửa sổ (A/B/C) ─► đánh giá ─► cổng champion ─► registry S3 ─► con trỏ SSM
                                                                         │
          App CineGraph (FastAPI + React) nạp artifact, gợi ý online; ghi impression/click/like… ◄──┘
```

- **App:** đăng ký / đăng nhập, onboarding (thể loại, thập niên, thích ≥ 3 phim), trang chủ nhiều hàng gợi ý, hồ sơ phim kèm phim tương tự, tìm kiếm, thư viện. Không phát phim; nút "Xem" chỉ ghi sự kiện.
- **Ghi sự kiện:** mỗi lần hiện gợi ý, server ghi impression kèm `rec_id`, vị trí và phiên bản model, nên click và like nối được về đúng lần gợi ý.
- **MLOps:** Step Functions chạy một vòng: nạp sự kiện app → silver → gold → pretrain → train trên Fargate (16 vCPU, 64 GB) → so với champion → email. Bản đầu tiên tự lên; các bản sau đạt cổng thì chờ người duyệt (approve), và có thể rollback. App nạp bản mới trong ≤ 5 phút mà không phải dừng.

## 4. Mô hình

| Bài giảng | Mô hình | Ý tưởng | Vai trò trong app |
|---|---|---|---|
| L1, L8 | Popularity | Đếm lượt dương trong 365 ngày gần nhất | Mốc so sánh; hàng "Thịnh hành" |
| L2 | ItemKNN | Cosine giữa các cột của ma trận tương tác, có shrink; giữ k láng giềng | Hàng "Vì bạn đã thích X"; lý do gợi ý |
| L3 | ALS | Phân rã ma trận cho phản hồi ngầm (Hu–Koren–Volinsky); vector người dùng mới giải đúng bằng bình phương tối thiểu (fold-in) | Ứng viên |
| L3 | BPR | Tối ưu xếp hạng cặp | Mốc so sánh |
| L3 | EASE | Tự mã hoá tuyến tính có nghiệm đóng: B = I − P·diag(1/diag P), với P = (XᵀX + λI)⁻¹ | Ứng viên mạnh nhất trong các mô hình đơn |
| L4 | Content-based | Hồ sơ người dùng = trung bình (giảm dần theo thời gian) các vector genome 1.128 chiều + thể loại của phim đã thích | Phim tương tự |
| L5 | Knowledge-based | Ràng buộc thể loại / thập niên từ onboarding, xếp theo điểm Bayes và độ phổ biến | Khởi động lạnh; nhánh control của A/B |
| L6 | Chuỗi Markov item→item | Xác suất chuyển 1..k bước giữa các phim liên tiếp, trọng số giảm dần theo độ mới | Gợi ý theo phiên |
| L7 | **Hybrid 2 tầng** | Tầng 1: hợp ứng viên từ 6 mô hình (ALS, EASE, ItemKNN 100 mỗi mô hình; chuỗi, content 60; popularity 40). Tầng 2: **LightGBM LambdaRank** trên đặc trưng điểm chuẩn hoá và hạng của từng mô hình, số mô hình đề cử, độ phổ biến, điểm Bayes, năm, độ lệch năm, độ dài lịch sử… | **Champion** |

Theo yêu cầu môn học, không dùng deep learning. Hướng mở rộng (SASRec, học tương phản L10) nêu ở mục 8.

## 5. Thiết lập thực nghiệm

**Giao thức 3 cửa sổ**, để không mô hình nào thấy nhãn mà nó được chấm:

| Cửa sổ | Học trên | Dùng để |
|---|---|---|
| A | train | Dò siêu tham số và sinh dữ liệu cho ranker trên valid, gồm người dùng cũ và người dùng mới của valid. Ranker LightGBM học ở đây (early stopping trên 10% nhóm) |
| B | train + valid | Đánh giá trên test, với ranker của A cố định |
| C | toàn bộ dữ liệu | Sinh artifact phục vụ app; không dùng để báo số |

**Hai nhóm đánh giá:**
- **người dùng cũ:** 3.523 người có ≥ 5 dương trong lịch sử và có đích trong test;
- **người dùng mới:** 2.896 người gia nhập trong test. Onboarding lấy 5 phim dương đầu tiên của họ, đích là phần còn lại. Cách này mô phỏng đúng luồng onboarding của app.

**Độ đo:**
- Recall@20, NDCG@10, MAP@10, HitRate@10, Recall@50;
- ngoài độ chính xác: coverage@10 (tỉ lệ phim từng được gợi ý), novelty@10 (−log₂ độ phổ biến), ILD@10 (độ khác nhau trong một danh sách, đo theo cosine genome).

Mọi chỉ số chính đều kèm **CI 95% bootstrap theo người dùng**. Hiệu hybrid − mô hình đơn tốt nhất dùng **bootstrap cặp** trên cùng tập người dùng.

**Dò siêu tham số** (`so-lieu/tune-20261231.md`):
- dò trên valid (cửa sổ A), không chạm vào test;
- mỗi mô hình thử 6 tổ hợp ngẫu nhiên trên lưới cộng với tham số mặc định;
- chấm NDCG@10 trên 3.730 người dùng valid.

| Mô hình | Mặc định | Tốt nhất | Tham số chọn |
|---|---:|---:|---|
| ItemKNN | 0,0763 | 0,0777 | k = 400, shrink = 0 |
| ALS | 0,0912 | 0,0954 | 128 chiều, reg = 1, α = 2, 30 vòng |
| EASE | 0,1132 | 0,1132 | λ = 500 (mặc định) |
| Content | 0,0973 | 0,0982 | trọng số thể loại 0,3, không giảm theo thời gian |
| Chuỗi | 0,0545 | 0,0554 | 5 bước, decay 0,9, 10 phim cuối |

**1% người dùng MovieLens** (chọn theo băm user_key) được giữ riêng: không tham gia lần học nào, chỉ làm khẩu vị cho người dùng giả khi đánh giá online (mục 7).

## 6. Kết quả offline

### 6.1. Người dùng cũ (3.523 người dùng)

| Mô hình | Bài | NDCG@10 [CI 95%] | Recall@20 | MAP@10 | Hit@10 | Recall@50 | Coverage@10 | Novelty@10 | ILD@10 |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|
| BPR | L3 | 0,0406 [0,037; 0,044] | 0,059 | 0,019 | 0,209 | 0,101 | 0,611 | 9,02 | 0,305 |
| Chuỗi | L6 | 0,0540 [0,049; 0,059] | 0,082 | 0,027 | 0,238 | 0,135 | 0,525 | 9,61 | 0,293 |
| Knowledge | L5 | 0,0589 [0,055; 0,063] | 0,098 | 0,028 | 0,273 | 0,174 | 0,028 | 3,44 | 0,208 |
| Popularity | L1 | 0,0681 [0,064; 0,073] | 0,094 | 0,035 | 0,283 | 0,162 | 0,022 | 3,10 | 0,228 |
| ItemKNN | L2 | 0,0742 [0,069; 0,080] | 0,092 | 0,039 | 0,294 | 0,142 | 0,056 | 2,88 | 0,245 |
| ALS | L3 | 0,0929 [0,088; 0,098] | 0,115 | 0,050 | 0,352 | 0,179 | 0,127 | 4,34 | 0,285 |
| Content | L4 | 0,1102 [0,104; 0,116] | 0,141 | 0,061 | 0,400 | 0,201 | 0,148 | 7,45 | 0,141 |
| EASE | L3 | 0,1136 [0,108; 0,121] | 0,144 | 0,063 | 0,408 | 0,220 | 0,163 | 3,96 | 0,277 |
| **Hybrid** | L7 | **0,1695 [0,162; 0,177]** | **0,229** | **0,099** | **0,542** | **0,334** | 0,103 | 6,89 | 0,163 |

Hybrid − EASE: NDCG@10 **+0,0558, CI 95% [+0,0482; +0,0633]**. So với popularity, hybrid tăng **+149%**.

### 6.2. Người dùng mới (2.896 người dùng, onboarding = 5 phim)

| Mô hình | Bài | NDCG@10 [CI 95%] | Recall@20 | MAP@10 | Hit@10 | Recall@50 | Coverage@10 |
|---|---|---:|---:|---:|---:|---:|---:|
| Knowledge | L5 | 0,2914 [0,282; 0,300] | 0,268 | 0,178 | 0,812 | 0,270 | 0,015 |
| Chuỗi | L6 | 0,2942 [0,284; 0,304] | 0,258 | 0,186 | 0,770 | 0,267 | 0,268 |
| Content | L4 | 0,3140 [0,305; 0,323] | 0,260 | 0,191 | 0,839 | 0,250 | 0,148 |
| Popularity | L1 | 0,3401 [0,330; 0,350] | 0,300 | 0,225 | 0,818 | 0,323 | 0,001 |
| ALS (fold-in) | L3 | 0,3424 [0,333; 0,352] | 0,273 | 0,212 | 0,874 | 0,259 | 0,071 |
| EASE | L3 | 0,3814 [0,372; 0,391] | 0,329 | 0,248 | 0,897 | 0,335 | 0,107 |
| ItemKNN | L2 | 0,3846 [0,374; 0,395] | 0,334 | 0,259 | 0,868 | 0,346 | 0,073 |
| **Hybrid** | L7 | **0,4396 [0,429; 0,450]** | **0,380** | **0,304** | **0,918** | **0,393** | 0,078 |

Hybrid − ItemKNN: NDCG@10 **+0,0550, CI 95% [+0,0492; +0,0603]**. So với popularity, hybrid tăng **+29%**.

### 6.3. Ranker

Ranker dừng sớm ở vòng 111, NDCG@10 trên phần giữ lại của valid = 0,337. Các đặc trưng có gain lớn nhất:

| Đặc trưng | Gain |
|---|---:|
| ease_z | 0,171 |
| content_z | 0,150 |
| year | 0,124 |
| n_lists (số mô hình cùng đề cử) | 0,108 |
| pop_recent | 0,064 |

Như vậy ranker dựa nhiều nhất vào hai mô hình đơn mạnh nhất. Năm phát hành và độ phổ biến gần đây cũng có vai trò lớn: người dùng trong 6 tháng test thường xem phim mới.

## 7. Đánh giá online (A/B)

**Thiết kế.**
- Mỗi người dùng được gán ngẫu nhiên 50/50 lúc đăng ký.
- Treatment: hàng "Dành cho bạn" dùng hybrid. Control: hàng đó dùng knowledge-based (không cá nhân hoá theo lịch sử).
- Mọi hàng khác giống nhau ở cả hai nhóm, kể cả hàng ItemKNN "Vì bạn đã thích X". Vì vậy chỉ số A/B **chỉ đo trên hàng `home.for_you`**:
  - CTR = số click / số impression;
  - like-rate = số like trong 30 phút sau click / số impression.
  - **Impression được ghi lúc server phục vụ hàng (24 phim)**, không phải lúc phim thật sự hiện trên màn hình. Vì vậy CTR tuyệt đối thấp hơn thực tế; hiệu giữa hai nhóm vẫn so được vì cả hai nhóm tính cùng một cách.
  - Trên giao diện, 5 phim đầu của hàng `home.for_you` còn được hiện ở banner trang chủ, dùng chung `rec_id`. Click được đếm DISTINCT theo (rec_id, phim) nên không bị đếm hai lần. Simulator không mô phỏng banner, nên CTR của người dùng thật sẽ cao hơn số mô phỏng.
- Cả hai đều tính trung bình theo người dùng, kèm CI bootstrap.

**Người dùng giả** (`cinerec.simulate`):
- đăng ký qua API thật;
- mỗi người mượn khẩu vị của một người dùng MovieLens thuộc **nhóm 1% giữ riêng**, chỉ lấy phần lịch sử trong train;
- onboarding bằng các phim quen thuộc, sau đó lướt trang chủ nhiều phiên. Phim thuộc khẩu vị ẩn được click với xác suất giảm dần theo vị trí, sau đó like 80%; phim lạ được click 2%.

Nhóm giữ riêng chưa từng tham gia học, nên kết quả đo khả năng khái quát chứ không phải mô hình nhớ lại. Gold loại sự kiện của người dùng giả, nên chúng không quay lại dữ liệu học.

**Kết quả** (31/12/2026, model `v20261231-1441-f74c`; `so-lieu/abtest-20261231.md`):
- 222 người dùng có impression ở hàng này: treatment 114, control 108;
- 31.800 impression, 609 click.

| Chỉ số | Treatment (hybrid) | Control (knowledge) | Hiệu | CI 95% | Lift |
|---|---:|---:|---:|---|---:|
| CTR | 0,0236 | 0,0146 | +0,0090 | [+0,0049; +0,0132] | +61% |
| Like-rate | 0,0170 | 0,0101 | +0,0069 | [+0,0033; +0,0108] | +69% |

CI của hiệu không chứa 0 ở cả hai chỉ số. Kết quả online cùng chiều với offline: cá nhân hoá bằng hybrid thắng gợi ý theo ràng buộc.

Đợt đầu chỉ có 62 người dùng (lệch 37/25 do gán ngẫu nhiên). Khi đó hiệu cũng dương (+38% CTR) nhưng CI còn chứa 0. Điều này minh hoạ vì sao cần đủ cỡ mẫu trước khi kết luận A/B.

## 8. Thảo luận và hạn chế

1. **Hybrid tốt nhất ở cả hai tình huống, và mức hơn có ý nghĩa thống kê** (CI của hiệu không chứa 0). Tầng 2 học được cách kết hợp các nguồn tín hiệu bổ trợ nhau: đồng xuất hiện (EASE, ItemKNN), nội dung (genome), thời gian (năm, độ phổ biến gần đây).
2. **Không so trực tiếp con số của hai nhóm.**
   - Ở nhóm người dùng mới, popularity đã rất mạnh (NDCG@10 0,340; Hit@10 0,818): người dùng mới của MovieLens thường chấm một loạt phim phổ biến ngay trong lần đầu, nên 5 phim onboarding và phần đích thuộc cùng một đợt chấm.
   - Vì thế 0,44 của nhóm người dùng mới "dễ" hơn 0,17 của nhóm người dùng cũ. Mức tăng so với popularity (+29% so với +149%) phản ánh đúng hơn độ khó của từng nhóm.
3. **Đánh đổi giữa độ chính xác và độ đa dạng.**
   - Ở nhóm người dùng cũ, hybrid có coverage@10 = 0,103, thấp hơn EASE (0,163) và content (0,148); ILD cũng thấp hơn. Ranker ưu tiên phim "chắc trúng".
   - BPR và mô hình chuỗi có coverage và novelty cao nhất nhưng kém chính xác nhất.
   - Có thể cải thiện bằng xếp hạng lại theo MMR, hoặc thêm ràng buộc đa dạng ở tầng 2.
4. **Giới hạn trên của tầng 2:** tập ứng viên của tầng 1 chỉ phủ 55% phim đích (candidate recall = 0,552). Ranker không thể xếp đúng phim không có trong ứng viên, nên tăng số ứng viên hoặc thêm nguồn ứng viên là hướng cải thiện trực tiếp.
5. **Rò thông tin nhẹ qua genome:** genome-scores của GroupLens tính trên toàn bộ ML-25M, có cả 6 tháng test, nên mô hình content và đặc trưng genome được lợi một phần. Thống kê hiển thị trên app (số đánh giá, điểm trung bình) tính trên toàn bộ dữ liệu, nhưng không đưa vào mô hình.
6. **Người dùng giả** chỉ xấp xỉ hành vi thật: xác suất click do mô hình tự định nghĩa, và khẩu vị lấy từ lịch sử rating. Kết quả A/B mô phỏng dùng để minh hoạ quy trình đo, không thay thế được thử nghiệm với người dùng thật.

**Hướng phát triển:**
- mô hình chuỗi học sâu (SASRec, L6/L9);
- học tương phản (L10) cho biểu diễn phim từ nội dung + tương tác;
- tầng 2 có ràng buộc đa dạng;
- bandit cho hàng "Dành cho bạn" để cân bằng khám phá và khai thác.

## 9. Kết luận

CineGraph hoàn thành một vòng đầy đủ:
- dữ liệu thật (25 triệu rating) đi qua luồng lakehouse có kiểm chất lượng;
- 8 mô hình phủ các bài L1–L7, đánh giá theo giao thức thời gian chặt, có khoảng tin cậy;
- hybrid 2 tầng đạt NDCG@10 0,170 với người dùng cũ và 0,440 với người dùng mới, hơn mô hình đơn tốt nhất khoảng 0,055 ở cả hai nhóm;
- một app thật ghi lại hành vi người dùng, cùng vòng MLOps học lại, có cổng chất lượng và người duyệt.
