# CineGraph: app xem phim có hệ gợi ý, chạy trên data platform FinGraph

Đề tài môn Hệ gợi ý (IT4613). App và mô hình nằm ở repo riêng `trinhnam1537/cinegraph`, **tách hẳn khỏi app FinGraph**:
repo, container, cổng, link, DB, ECR, con trỏ và vòng MLOps đều riêng. Phần dùng chung với FinGraph là hạ tầng data platform:
luồng sourcing → silver → gold → pretrain (repo ETL), máy Postgres nguồn, và máy portal (chạy chung máy, container riêng).

Link app: **https://d1bo3eiles6ck1.cloudfront.net**. Cách dựng lại hạ tầng ghi ở `ha-tang/SETUP-LOG.md`, mục "CineGraph, bước 1/2".

## 1. Bài toán

**Gợi ý top-N phim cá nhân hoá trên phản hồi ngầm**, gồm hai tình huống:

- **Người dùng cũ:** từ lịch sử, đoán các phim họ sẽ đánh giá cao trong 6 tháng tới.
- **Người dùng mới** (khởi động lạnh): người vừa đăng ký trong app chọn thể loại, thích vài phim, và nhận gợi ý cập nhật ngay.

Nhãn dương:
- MovieLens: rating ≥ 4.
- App: like, "Xem", watchlist = 4,5; mở hồ sơ phim = 3,5 (chưa đủ là dương); dislike = 1; tự chấm sao thì giữ nguyên điểm.
- Nếu một phim có nhiều tín hiệu: dislike thắng, rồi tới điểm tự chấm, rồi tới tín hiệu khác.

## 2. Dữ liệu

| Nguồn | Vào lake bằng | Bảng silver (`silver_movies`) |
|---|---|---|
| MovieLens-25M (GroupLens): 25.000.095 rating, 162 nghìn người dùng, 62 nghìn phim, genome 1.128 tag | `local/movielens_inbox.py` → `landing/_inbox/movielens/` → sourcing s3file (parquet) | `ml_rating`, `ml_movie`, `ml_link`, `ml_tag`, `ml_genome_tag`, `ml_genome_score` |
| TMDB `movies_metadata.csv` (Kaggle, 45 nghìn phim): mô tả, poster, thời lượng, ngôn ngữ, hãng | sourcing s3file (csv gzip, đọc bằng python vì có ô nhiều dòng) | `tmdb_movie` |
| App (Postgres `cinema`, schema `app` trên máy nguồn) | sourcing jdbc CDC (`fingraph/src/cine_pg`, role chỉ đọc `etl_reader`) | `app_user` (scd2), `app_event` (append), `app_feedback` (scd2) |

Poster tải thẳng từ CDN `image.tmdb.org`, không cần API key. **Không có PII nào lên lake**: email, mật khẩu (băm) và tên hiển thị chỉ nằm trong Postgres.

Gold (`transforms/gold/movies.py`):
- `movie_interaction`: MovieLens + app, quy về thang rating, khoá `ml:<id>` / `app:<id>`;
- `movie_catalog`;
- `movie_user`: hồ sơ onboarding, không PII.

Người dùng giả của simulator bị loại khỏi `movie_interaction`, trừ khi chạy với `INCLUDE_SIMULATED=1`.

Pretrain (`transforms/pretrain/movies.py`) chia theo thời gian, dùng chung một mốc cho mọi người dùng:

| Split | Khoảng | Dòng | Người dùng | Dương |
|---|---|---:|---:|---:|
| train | đến 2018-11-20 | 23.619.532 | 155.927 | 11.763.990 |
| valid | 2018-11-21 → 2019-05-20 | 752.196 | 7.856 | 377.564 |
| test | 2019-05-21 → 2019-11-21 | 628.367 | 6.904 | 311.257 |

Sự kiện app luôn được xếp vào train. Bản xuất parquet nằm ở `s3://…/serving/cinegraph/{gold,pretrain}/`; task train đọc thẳng từ đây, không qua Athena.

## 3. Mô hình (`cinerec/models.py`, `hybrid.py`)

| Bài | Mô hình | Vai trò |
|---|---|---|
| L1/L8 | Popularity (365 ngày gần nhất theo đồng hồ MovieLens) | Mốc so sánh; hàng "Thịnh hành" |
| L2 | ItemKNN cosine có shrink | Ứng viên; hàng "Vì bạn đã thích X"; lý do cho từng gợi ý |
| L3 | ALS (implicit, fold-in giải chính xác cho mọi người dùng, giống lúc phục vụ), BPR, EASE (đóng, 20 nghìn phim) | Ứng viên chính; người dùng mới gợi ý được ngay |
| L4 | Content: genome 1.128 chiều (chuẩn hoá) + thể loại, hồ sơ người dùng giảm dần theo thời gian | Phim tương tự; phim ít tương tác |
| L5 | Knowledge-based: ràng buộc thể loại / thập niên lúc onboarding + điểm Bayes + độ phổ biến | Khởi động lạnh; nhánh control của A/B |
| L6 | Chuỗi Markov item→item 3 bước, có trọng số giảm dần | Gợi ý theo phiên |
| L7 | **Hybrid 2 tầng:** ứng viên từ 6 mô hình → **LightGBM LambdaRank** (điểm, hạng của từng mô hình, độ phổ biến, Bayes, năm, độ hợp thể loại…) | **Champion** |

Không dùng deep learning, theo yêu cầu môn học. Siêu tham số được dò trên valid (`cinerec/tune.py`), báo cáo trên test.

## 4. Đánh giá offline (`cinerec/train.py`, `metrics.py`)

Giao thức gồm 3 lần học:
- **A:** học trên train; dữ liệu cho ranker sinh từ valid, gồm người dùng cũ và người dùng mới trong valid (onboarding = 5 phim thích đầu tiên).
- **B:** học trên train+valid; đánh giá trên test, cả người dùng cũ (≥ 5 dương trong lịch sử) lẫn người dùng mới gia nhập trong test.
- **C:** học trên toàn bộ dữ liệu để sinh artifact phục vụ.

Độ đo:
- Recall@10/20/50, NDCG@10, MAP@10, HitRate@10;
- coverage, novelty, ILD;
- CI 95% bootstrap theo người dùng;
- hiệu hybrid − mô hình đơn tốt nhất, CI bootstrap cặp.

**1% người dùng MovieLens** (băm crc32) được giữ riêng: họ không tham gia lần học nào, chỉ làm khẩu vị cho simulator.

**Champion hiện tại `v20261231-1441-f74c`** (vòng 1, tự lên). Số liệu gốc ở `bao-cao/recsys-phim/so-lieu/`.

| | Người dùng | Hybrid NDCG@10 | Mô hình đơn tốt nhất | Hiệu (CI 95%) | So với popularity |
|---|---:|---:|---|---|---:|
| Người dùng cũ | 3.523 | 0,1695 | EASE 0,1136 | +0,056 [+0,048; +0,063] | +149% |
| Người dùng mới | 2.896 | 0,4396 | ItemKNN 0,3846 | +0,055 [+0,049; +0,060] | +29% |

- Tầng 1 phủ 55% phim đích (candidate recall 0,552).
- Coverage@10 của hybrid (0,103) thấp hơn EASE (0,163): hybrid chính xác hơn nhưng kém đa dạng hơn.

**Tham số chạy (chữ ký đánh giá, mọi ứng viên sau phải giữ nguyên mới so được với champion):**
- `train.py` mặc định: `--eval-users 100000 --cold-users 100000 --rank-users 40000 --ease-items 20000`. Thực tế dùng hết: eval_users = 3.523, cold_users = 2.896.
- `min_item_train = 20`, `min_user_train = 5`, `sim_holdout_pct = 1`, test bắt đầu 2019-05-21.
- Siêu tham số từ `_ops/cine/hp/best.json` (tune vòng 1, `tune-20261231`). Siêu tham số không nằm trong chữ ký: được phép đổi giữa các vòng.

Vòng 1 trên Fargate (16 vCPU / 64 GB):
- tune 17,5 phút, train + đánh giá + artifact khoảng 25 phút;
- container app dùng 433 MB RAM, giới hạn 900 MB.

**A/B online** (31/12): 222 người dùng giả (nhóm giữ riêng), 31.800 impression ở `home.for_you`.
- CTR: treatment 0,0236, control 0,0146, hiệu **+0,0090 [+0,0049; +0,0132]** (+61%).
- Like-rate: +0,0069 [+0,0033; +0,0108] (+69%).

Hạn chế cần nêu:
- genome-scores của GroupLens tính trên toàn bộ ML-25M (có cả 6 tháng test), nên mô hình content và đặc trưng `has_genome` dùng một phần thông tin tương lai;
- thống kê hiển thị trên app (số đánh giá, điểm trung bình) lấy từ toàn bộ dữ liệu, nhưng **không** đưa vào mô hình (mô hình dùng `item_stats` tính trong cửa sổ học).

## 5. App (`app/`)

- **Backend:** FastAPI, cổng 8700.
  - Đăng ký / đăng nhập: argon2 + cookie JWT httpOnly; khoá ký `jwt_secret` nằm trong secret `fingraph/app/cine_pg`.
  - Onboarding: thể loại, thập niên, thích ≥ 3 phim.
  - Trang chủ có các hàng: "Dành cho bạn", "Vì bạn đã thích X", "Thịnh hành", theo thể loại, danh sách của tôi.
  - Trang phim có phim tương tự; có tìm kiếm và thư viện.
- **Giao diện:** React 19 + Vite, nền tối, poster TMDB. Không phát phim; nút "Xem" chỉ ghi sự kiện `play_click`.
- **Ghi vào Postgres `cinema.app`:**
  - `users`, `profiles` (gồm `ab_group`);
  - `events`: impression do server ghi, click, open_detail, like/dislike, watchlist, play_click, rate, search; có `rec_id`, `position`, `model_version`;
  - `feedback`.
- **Phục vụ online:** từ artifact trên S3, không qua DynamoDB. App đọc con trỏ SSM `/fingraph/dev/cine/model` mỗi 5 phút; nếu con trỏ đổi thì nạp bản mới ở nền, không dừng app.
- **A/B:** gán ngẫu nhiên 50/50 lúc đăng ký.
  - treatment: hàng "Dành cho bạn" dùng hybrid;
  - control: hàng đó dùng knowledge-based.
  - Các hàng khác giống nhau ở cả hai nhóm, kể cả hàng itemknn "Vì bạn đã thích X". Vì vậy chỉ số A/B **chỉ đo trên `home.for_you`** (`cinerec/abtest.py`).

## 6. MLOps

```
CI (GitHub Actions, OIDC role fingraph-dev-cine-ci)
  test -> build app (arm64) + train (amd64) -> ECR -> SSM /fingraph/dev/cine/release
máy portal: cinegraph-deploy.timer (2 phút) kéo image theo release -> container "cinegraph" (900 MB RAM, swap 2 GB)

Step Functions fingraph-dev-cine-mlops (Fargate 16 vCPU / 64 GB, lịch tuần TẮT)
  weekly : Ingest (CDC 3 bảng app -> silver -> gold.movies -> pretrain.movies) -> Train -> email tóm tắt
  train  : chỉ Train
  approve / rollback : đặt con trỏ model
```

Bước Train (`python -m cinerec.pipeline train`) làm 3 việc:
- học, đánh giá và ghi `serving/cinegraph/registry/<version>/` (artifacts, `metrics.json`, `offline.md`);
- so với champion theo **cổng**: NDCG@10 của hybrid ở cả người dùng cũ lẫn mới không được kém hơn quá 0,002;
- cổng chỉ so được khi hai bản cùng chữ ký đánh giá (số người dùng đánh giá, ngưỡng, mốc test, % giữ riêng) và từ vựng phim lệch ≤ 2%; nếu không thì "không so được", không cho lên.

Chưa có champion thì bản đầu tiên tự lên. Sau đó, **người duyệt** quyết định:
- duyệt: `{"action":"approve","run_id":"…","by":"…"}`;
- quay về bản cũ: `{"action":"rollback","version":"…","by":"…"}`.

Thứ tự ghi khi đổi champion: `champion.json` → `history.json` → con trỏ SSM. Nếu đặt con trỏ lỗi thì `champion.json` được trả về bản cũ.

Lưu ý: đổi danh sách `SIGNATURE` trong pipeline thì champion cũ sẽ "không so được". Đường chuyển tiếp là chấm lại champion bằng cấu hình mới: rollback rồi chạy train.

Lệnh chạy tay:

```bash
aws stepfunctions start-execution --state-machine-arn arn:aws:states:ap-southeast-1:439024108643:stateMachine:fingraph-dev-cine-mlops \
  --input '{"action":"weekly"}'
python -m cinerec.simulate --url https://d1bo3eiles6ck1.cloudfront.net --lake <lake> --users 60 --sessions 6
python -m cinerec.abtest --out reports/abtest.md
```
