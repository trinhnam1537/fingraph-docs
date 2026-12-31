# Kịch bản demo CineGraph (môn Hệ gợi ý, khoảng 10 phút)

Link: **https://d1bo3eiles6ck1.cloudfront.net**. Chi tiết kỹ thuật: `etl/CINEGRAPH.md`.

## Chuẩn bị (trước giờ demo 30 phút)

1. Máy portal và máy Postgres nguồn phải đang bật:
   - `aws ec2 describe-instances --instance-ids i-0c1d15ab78e4452ea i-0df1da70cc3e827f9`
   - Máy nguồn là spot: nếu bị thay thì IP đổi, cần chạy lại `cinema-init.sh` (SETUP-LOG, bước 1) để ghi host mới vào secret.
2. `curl https://d1bo3eiles6ck1.cloudfront.net/api/health` phải trả `ok: true`, `model` là mã bản champion, `movies` khoảng 11 nghìn.
3. Mở sẵn các tab:
   - app (cửa sổ ẩn danh);
   - Step Functions `fingraph-dev-cine-mlops`;
   - S3 `serving/cinegraph/registry/`;
   - `reports/offline.md` của champion.
4. Chuẩn bị một email demo chưa đăng ký, ví dụ `demo-<giờ>@example.com`.

## 1. Đặt vấn đề (1 phút)

- Gợi ý top-N phim trên phản hồi ngầm (click, like, mở hồ sơ phim, bấm "Xem").
- Hai tình huống: người dùng cũ, và người dùng mới vừa đăng ký (khởi động lạnh).
- Dữ liệu: MovieLens-25M (25 triệu rating) cộng metadata TMDB, và tương tác thật ghi từ app.

## 2. Người dùng mới, khởi động lạnh (3 phút)

1. Đăng ký, rồi vào onboarding: chọn 2–3 thể loại (ví dụ Sci-Fi, Thriller) và thập niên 1990–2000.
   - Hàng "Dành cho bạn" lúc này do mô hình knowledge-based (L5) sinh: ràng buộc thể loại / thập niên, xếp theo điểm Bayes và độ phổ biến.
2. Thích 3–5 phim trong danh sách onboarding, rồi về trang chủ.
   - Hàng "Dành cho bạn" đổi **ngay**.
   - Với nhóm treatment, hàng này dùng hybrid: ALS fold-in, EASE, ItemKNN, chuỗi, content, rồi LightGBM xếp lại. Nhãn "Vì bạn thích X" lấy từ ItemKNN.
   - Hàng "Vì bạn đã thích X" (L2) và "Thịnh hành" (L1) có ở cả hai nhóm.
3. Mở một phim: mô tả, tag genome, "Phim tương tự" (content, L4). Bấm Thích / Xem / thêm vào danh sách.
4. Quay lại trang chủ: gợi ý đã cập nhật theo phim vừa thích.

Nhóm A/B hiện ở `/api/me` (`ab_group`). Nếu tài khoản demo rơi vào control thì hàng "Dành cho bạn" vẫn là knowledge-based. Khi đó, đăng ký thêm một tài khoản để cho người xem thấy cả hai nhóm.

## 3. Dữ liệu đi đâu (2 phút)

1. Postgres `cinema.app.events`: mỗi impression do server ghi kèm `rec_id`, vị trí, phiên bản model; click, like… do người dùng tạo ra.
2. CDC jdbc (sourcing) → silver `silver_movies.app_event`, `app_feedback`, `app_user`; người dùng giả bị loại ở gold.
3. `gold.movie_interaction` gộp MovieLens với app, quy về thang rating; pretrain chia train/valid/test theo thời gian.

## 4. Đánh giá offline (2 phút)

Mở `offline.md` của champion và chỉ vào các phần sau:
- bảng 8 mô hình × Recall/NDCG/MAP/Hit@K, coverage, novelty, ILD, kèm CI 95%;
- hiệu hybrid − mô hình đơn tốt nhất, có CI bootstrap cặp, ở cả người dùng cũ lẫn mới;
- độ quan trọng đặc trưng của ranker.

## 5. MLOps (2 phút)

1. Step Functions `{"action":"weekly"}`: nạp sự kiện app → silver → gold → pretrain → train trên Fargate → so với champion → email.
2. Cổng champion:
   - bản đầu tiên tự lên;
   - về sau ứng viên đạt cổng thì **chờ người duyệt** (`approve`);
   - có `rollback`.
3. App nạp bản mới trong ≤ 5 phút qua con trỏ SSM `/fingraph/dev/cine/model`, không dừng app.
4. A/B online: `python -m cinerec.abtest`, xem CTR / like-rate của hàng `home.for_you`, treatment so với control, kèm CI.
   - Phần lớn số liệu là của người dùng giả (`cinerec.simulate`).
   - Khẩu vị của người dùng giả lấy từ 1% người dùng MovieLens được giữ riêng, không tham gia học, nên đo được khả năng khái quát.

## Nếu có sự cố

| Triệu chứng | Xử lý |
|---|---|
| `/api/health` có `model_error` | Kiểm con trỏ: `MSYS_NO_PATHCONV=1 aws ssm get-parameter --name /fingraph/dev/cine/model` |
| Đăng ký lỗi 500 | Máy Postgres tắt, hoặc IP đổi: chạy lại `cinema-init.sh`, rồi `docker restart cinegraph` qua SSM |
| Link 502/504 | `docker ps` trên máy portal; `systemctl start cinegraph-deploy` |
