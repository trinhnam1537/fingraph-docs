# Rà soát app FinGraph theo 3 chế độ (12-22)

Phạm vi: app React + FastAPI duy nhất (`apps/web` trong repo ETL) sau khi bỏ Streamlit (PR ETL #54–#58, hạ tầng #52–#54).
Mục tiêu: chỉ ra phần nào đủ cho demo ngày 27-12, phần nào còn thiếu để gọi là sản phẩm chạy thật.

## 1. Bức tranh chung

| Chế độ | Nhóm Cognito | Role AWS chạy truy vấn | Trang |
|---|---|---|---|
| Khách hàng | `customer` + `custom:client_id` | `customer-client-<id>` (Lake Formation lọc dòng) | Tài khoản của tôi, Ưu đãi cho bạn |
| Nhân viên | `staff` | `analyst` (che PII) | Trang chủ, Tư vấn khách 360, Trợ lý AI, Chiến dịch, Vòng đời mô hình (xem), AML, Gian lận, Dữ liệu (danh mục + SQL), Ưu đãi (demo) |
| Nền tảng dữ liệu | `data-platform` | `data-engineer` chỉ đọc; `ops_viewer` cho giám sát | Mọi trang nhân viên + Giám sát (tổng quan, xếp hạng job, streaming, chi phí, bảng & Spark, **nhật ký truy cập**), duyệt / quay lại mô hình |

Phân quyền do máy chủ quyết định. Gọi API của chế độ khác bị trả về 403, đã có test. Mã khách lấy từ token, không lấy từ URL hay body.

## 2. Đã làm trong đợt này

| Việc | Vì sao | PR |
|---|---|---|
| Hạn mức trợ lý AI đếm ở DynamoDB, trừ nguyên tử | Trước đây đếm trong bộ nhớ: deploy lại là reset, nhiều tab hỏi cùng lúc thì vượt hạn mức | ETL #56, hạ tầng #53 |
| Mỗi 5 phút hỏi lại Cognito (nhóm, mã khách, có bị khoá không) | Cookie phiên sống 12 giờ: khoá tài khoản thì người đó vẫn dùng được tới khi phiên hết hạn | ETL #56, hạ tầng #53 |
| Header bảo mật (HSTS, nosniff, Referrer-Policy, Permissions-Policy) | Chuẩn tối thiểu cho web ngân hàng | ETL #56 |
| Bỏ tham số Streamlit còn sót trên máy portal | Cổng 8502 và các biến `FINGRAPH_UI…` không còn ý nghĩa | hạ tầng #53 |
| Tab **Nhật ký truy cập** | App có ghi `[audit]` nhưng không chỗ nào xem được. Kiểm soát nội bộ cần trả lời được câu "ai đã chạy SQL / xuất danh sách khách / duyệt mô hình" | ETL #58, hạ tầng #54 |
| Tải mã theo trang | JS ban đầu giảm từ 548 xuống 318 kB. Khách hàng không phải tải mã của nhân viên | ETL #58 |
| Sửa test chạy trên Python 3.9 | CI main đỏ thì Deploy dev bị bỏ qua | ETL #57 |

## 3. Còn thiếu, xếp theo mức độ

### P1: nên làm trước demo 27-12 (nhỏ, rủi ro thấp)

1. **Tạo tài khoản khách cho demo:**
   `scripts/portal-user.ps1 add -Group customer -ClientId 2`, dùng email do chủ đồ án chọn.
   Nếu chưa có tài khoản này thì không demo được chế độ khách trên link thật.
2. **Kiểm 3 tài khoản trên link CloudFront** theo `KIEM-THU-APP.md`:
   - Trang Dữ liệu: DE thấy 16 DB, nhân viên thấy 14.
   - Khách chỉ thấy 2 trang.
   - Tài khoản nhân viên gọi `/api/monitor/jobs` thì bị 403.
   - Tab Nhật ký có dòng đăng nhập của cả 3 tài khoản.
3. **Đồng bộ YAML lịch corebank:** DynamoDB đang bật lịch 19:00, nhưng `sourcing_etl/sources/corebank/*.yml` (mục `schedule`) vẫn ghi tắt. Lần deploy cấu hình kế tiếp sẽ tắt lịch này.

### P2: cần cho "chạy thật", làm sau demo

| # | Việc | Chế độ | Lý do nghiệp vụ |
|---|---|---|---|
| 1 | **Lake Formation F2:** analyst chỉ thấy 4 DB chính; khách chuyển sang `silver_corebank`, lọc dòng | Nhân viên, khách | Nguyên tắc quyền tối thiểu. Hiện analyst vẫn thấy 14 DB |
| 2 | **Đồng ý xử lý dữ liệu và từ chối nhận gợi ý** (consent / opt-out) | Khách | Nghị định 13/2023 về bảo vệ dữ liệu cá nhân: gợi ý sản phẩm dựa trên giao dịch là xử lý dữ liệu cá nhân cho mục đích tiếp thị. Cần lưu lựa chọn (bảng app-state) và để Reco API tôn trọng lựa chọn đó |
| 3 | **SourceIdentity = email** khi assume role | Cả 3 | CloudTrail và lịch sử Athena ghi đúng người, không chỉ dòng `[audit]` của app |
| 4 | **Role `platform_reader` riêng** | Nền tảng | Hiện app assume role data-engineer rồi chặn bằng session policy. Một role chỉ đọc riêng dễ kiểm toán hơn |
| 5 | **Quản trị người dùng trong app:** thêm, khoá, đổi nhóm | Nền tảng | Hiện chỉ làm được bằng script PowerShell trên máy quản trị |
| 6 | **Lịch sử và lưu câu SQL** của từng người | Nhân viên | DA/BA hay chạy lại cùng một câu. Cũng giúp kiểm toán |
| 7 | **Chạy lại job lỗi từ bảng xếp hạng** (gọi Lambda kích job) | Nền tảng | Hiện phải vào Lambda Console. Cần thêm quyền `lambda:InvokeFunction` cho đúng một hàm và ghi audit |
| 8 | **Xuất danh sách chiến dịch cần duyệt 2 người** khi vượt N dòng | Nhân viên | Xuất hàng nghìn khách là việc nhạy cảm; hiện chỉ ghi audit |
| 9 | **WAF trên CloudFront** (giới hạn tốc độ, bộ luật AWS managed) và **Cognito advanced security** | Cả 3 | Chống dò mật khẩu, bot |
| 10 | **Cảnh báo từ audit:** một người chạy quá X câu SQL hoặc xuất quá Y dòng trong một giờ thì gửi email qua SNS (alerting đã có) | Nền tảng | Phát hiện lạm dụng quyền, đúng với đề tài phát hiện rủi ro |

### P3: kỹ thuật, làm khi có thời gian

- Cache phía máy chủ đang nằm trong bộ nhớ từng container. Chạy nhiều bản thì mỗi bản tự gọi Athena; với một máy hiện tại thì chấp nhận được.
- Cookie phiên lưu claims ngay trong cookie (đã ký). Muốn đăng xuất mọi thiết bị cùng lúc thì cần lưu phiên phía máy chủ (bảng app-state).
- File bí mật vẫn gắn ở đường dẫn `/app/.streamlit/secrets.toml`. Chỉ là tên, nhưng nên đổi cùng lúc ở cả hai repo.
- Trang Tổng quan của Giám sát gọi 4 nguồn khác nhau. Nếu một nguồn chậm thì trang chờ theo; có thể tách thành từng thẻ tải riêng.
