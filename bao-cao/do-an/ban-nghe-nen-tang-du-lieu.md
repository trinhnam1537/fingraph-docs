# Nền tảng dữ liệu FinGraph, bản để nghe

Bản này tóm tắt phần nền tảng dữ liệu của đồ án, viết để nghe bằng trình đọc giọng nói. Nghe hết mất khoảng mười ba tới mười lăm phút. Mọi con số lấy từ báo cáo đồ án, bản ngày 29 tháng 12.

## Một. Bài toán

Dữ liệu của đồ án đến từ mười hai nhóm nguồn: cơ sở dữ liệu quan hệ, luồng Kafka, API và tệp. Gom chúng về một chỗ mới là bước đầu. Phần khó là giữ dữ liệu đúng khi nguồn đổi cấu trúc mà không báo trước, khi một sự kiện bị giao hai lần, khi job chết giữa chừng, hay khi dữ liệu đến trễ hoặc trả về thiếu. Cả nền tảng được thiết kế quanh câu hỏi đó: sự cố nào cũng phải có cách xử lý rõ ràng, và chạy lại phải cho đúng kết quả.

## Hai. Kiến trúc tổng thể

Hãy hình dung ba hàng.

Hàng thứ nhất là xử lý. Bốn job Glue chạy nối tiếp nhau: nạp dữ liệu, silver, gold và ontology. Lịch chạy do EventBridge giữ, Lambda nhận lệnh, còn Step Functions điều phối từng lần chạy.

Hàng thứ hai là lưu trữ. Mọi thứ nằm trên S3 theo định dạng Apache Iceberg, chia bốn tầng: tầng thô gọi là landing, rồi silver, gold và onto.

Hàng thứ ba là phục vụ. Athena để truy vấn, Lake Formation để phân quyền, DynamoDB để tra cứu nhanh theo khoá, và Neptune chỉ bật theo phiên khi cần đi đường nhiều bước trên đồ thị.

Luồng giao dịch thẻ thời gian thực đi riêng, qua Redpanda và ClickHouse trên một máy EC2. Toàn bộ hạ tầng khai báo bằng Terraform.

## Ba. Tầng nạp

Tầng nạp theo ba nguyên tắc.

Nguyên tắc thứ nhất: mỗi nguồn là một file YAML, không viết thêm mã Python. Hiện có năm mươi entry. CI đồng bộ các file này vào một bảng cấu hình trên DynamoDB, nên thêm một nguồn chỉ là thêm một file và merge một lần.

Nguyên tắc thứ hai: tầng thô không áp cấu trúc. Mỗi phản hồi từ nguồn được ghi nguyên văn thành một dòng JSON nén. Nguồn thêm trường mới thì job nạp không hỏng.

Nguyên tắc thứ ba: nạp ít nhất một lần và không bao giờ mất dữ liệu. Ghi lên S3 trước, tiến mốc sau. Nếu chạy lại có phần chồng lấn thì silver khử trùng.

Nguồn nhỏ chạy trên Glue Python Shell, rất rẻ. Nguồn trên khoảng một triệu dòng chạy trên Glue Spark, và cỡ máy chọn ngay trong file YAML, gồm bốn cỡ S, M, L và XL.

Có hai chế độ lấy thay đổi. Chế độ tăng dần chỉ kéo những bản ghi mới hơn mốc, nên cần một cột mốc như thời điểm cập nhật, hoặc offset của Kafka. Chế độ ảnh chụp kéo toàn bộ mỗi lần, rồi để silver so ảnh hôm nay với ảnh hôm trước mà suy ra dòng nào được thêm, sửa hay xoá. Chọn sai chế độ là lỗi nguy hiểm nhất, vì nó im lặng. Dùng chế độ tăng dần trên một nguồn hay bị sửa ngược về quá khứ thì thay đổi bị bỏ sót mà không có lỗi nào báo ra.

Về điều phối: mọi lần chạy, dù đến từ lịch, từ lệnh tay hay từ sự kiện job trước đã xong, đều được quy về cùng một dạng sự kiện. Lambda đọc cấu hình và tạo mã lần chạy. Step Functions giành khoá cho entry đó rồi chạy Glue. Glue ghi dữ liệu, tiến mốc, và ghi manifest sau cùng. Khi đã có manifest, job silver tương ứng được kích tiếp.

## Bốn. Tầng silver

Silver đọc đúng phần dữ liệu thô của một lần chạy, theo danh sách tệp trong manifest, chứ không quét cả thư mục. Nó đọc dữ liệu dưới dạng văn bản và không để Spark tự đoán cấu trúc. Sau đó nó bóc lớp vỏ của phản hồi và bỏ ngay dòng thô, rồi ép kiểu từng cột một cách an toàn, cột nào ép hỏng thì ra giá trị rỗng và được đếm lại. Cuối cùng nó gắn các cột kỹ thuật, khử trùng, kiểm chất lượng và ghi xuống bảng.

Các cột kỹ thuật gồm một khoá băm từ các cột nghiệp vụ, một mã băm của nội dung để biết dòng có đổi hay không, trạng thái thêm, sửa, xoá hay không đổi, thứ tự thay đổi dùng khi khử trùng, và manifest đã sinh ra dòng đó.

Phần kiểm chất lượng gồm: cột bắt buộc không được rỗng, tỉ lệ ép kiểu hỏng không vượt ngưỡng (mặc định là không), không trùng khoá trong lô, và số dòng tối thiểu. Kiểm nào trượt thì bảng giữ nguyên như cũ.

Có bốn cách ghi. SCD2 dùng cho thực thể đổi chậm như khách hàng hay tài khoản, giữ lịch sử từng lần đổi bằng một câu MERGE duy nhất. SCD4a dùng cho ảnh chụp hằng ngày, mỗi ngày một phân vùng. Append dùng cho sự kiện và giao dịch. Overwrite dùng cho bảng tham chiếu nhỏ. Cách nào cũng phải chạy lại được mà không sinh trùng.

## Năm. Tầng gold và bảo trì

Gold viết tay bằng PySpark theo mô hình chiều: có bảng sự thật khách hàng theo tháng, sự kiện sở hữu sản phẩm, cảnh báo rửa tiền, và các chiều như baseline chi tiêu của từng thẻ. Mọi cột tính đúng thời điểm: cột của tháng nào chỉ dùng giao dịch tới hết tháng đó, nên không có dữ liệu tương lai lọt vào. Gold ghi theo kiểu tính lại toàn bộ, nên chạy lại luôn an toàn.

Iceberg được bảo trì mỗi Chủ nhật qua bốn bước: gom các tệp nhỏ, gom các tệp xoá, cho hết hạn snapshot cũ hơn bảy ngày nhưng luôn giữ ít nhất năm bản, và xoá các tệp mồ côi. Số dòng của mỗi bảng phải khớp trước và sau khi bảo trì, lệch là job báo lỗi. Lần chạy đầu ngày 7 tháng 12, khoảng chín mươi chín triệu dòng khớp tuyệt đối. Riêng bảng staging của luồng thẻ được bảo trì mỗi đêm lúc hai giờ sáng, vì luồng ghi mỗi phút và sinh khoảng một nghìn bốn trăm tệp nhỏ mỗi ngày. Vì luồng vẫn ghi trong lúc gộp, job này so số dòng của từng snapshot gộp với snapshot cha, thay vì so tổng.

## Sáu. Phân quyền

Muốn đọc được dữ liệu, một người phải qua ba lớp. Lớp một là nhóm IAM, quyết định ai được nhận role nào, và luôn bắt buộc xác thực hai lớp. Lớp hai là role, quyết định gọi được API nào. Lớp ba là Lake Formation, quyết định được chạm vào bảng, cột và dòng nào. Data engineer đọc được cột thông tin cá nhân. Analyst không thấy những cột đó. Persona lọc dòng chỉ thấy dòng của chính mình. Tài khoản cá nhân không giữ quyền trực tiếp, mọi quyền đi qua một role được nhận kèm xác thực hai lớp. Từ ngày 27 tháng 12, role data engineer được nâng thành quản trị Lake Formation để mở AWS Console từ ứng dụng không bị thiếu quyền, nhưng nó không tự đổi được danh sách quản trị và bị chặn hẳn khỏi bucket chứa state Terraform. Script kiểm phân quyền đạt mười bảy trên mười bảy mục.

## Bảy. Xử lý các vấn đề dữ liệu

Đây là phần trọng tâm.

### Thay đổi cấu trúc ở nguồn

Cấu trúc được tách làm hai nửa. Tầng thô ghi nguyên văn, tức là đọc mới áp cấu trúc. Silver chỉ bóc những cột đã khai, tức là ghi mới áp cấu trúc.

Nguồn thêm trường mới thì không có lỗi gì. Muốn dùng trường đó thì khai thêm trong entry, và bảng tự thêm cột.

Nguồn đổi định dạng ngày hay số thì phép ép kiểu ra giá trị rỗng và bị đếm. Vượt ngưỡng thì job dừng, bảng giữ nguyên.

Entry đổi kiểu của một cột đã có thì job dừng và không ghi gì, việc đổi kiểu phải làm tay. Hệ thống chỉ tự động thêm cột, không tự động đổi kiểu.

Trường thay đổi mỗi ngày mà không mang nghĩa nghiệp vụ thì được loại khỏi mã băm, để không sinh ra các phiên bản lịch sử rác.

Điểm yếu còn lại là đổi tên trường. Đường dẫn cũ biến mất, cột thành rỗng, và chỉ bắt được nếu cột đó được khai là không được rỗng. Hướng sửa là cảnh báo khi tỉ lệ rỗng của một cột tăng đột biến.

### Chạy lại và tính idempotent

Trên AWS, chạy lại là chuyện bình thường. EventBridge có thể giao một sự kiện hai lần. Step Functions tự thử lại kể cả khi Glue đã ghi được một phần. Người vận hành thì chạy lại, hoặc chạy bù cả một khoảng ngày. Vì vậy mỗi bước ghi có một khoá riêng: ghi lần hai với cùng khoá phải cho đúng kết quả của lần một.

Với lịch chạy, mã lần chạy được băm theo giờ của lịch, nên lần kích thứ hai bị báo trùng. Với entry đang chạy, có một khoá tự hết hạn, nên lần thứ hai bị báo đang khoá. Mỗi manifest chỉ kích silver đúng một lần, nhờ một khoá lấy từ mã băm của manifest. Ở silver, cách ghi append xoá các dòng của manifest đó rồi thêm lại. SCD2 hoàn tác các phiên bản từ ngày đó rồi áp lại. Gold tính lại toàn bộ. Luồng streaming lưu offset Kafka ngay trong snapshot Iceberg. DynamoDB chỉ cập nhật khi mốc thời gian mới hơn.

### Trùng, trễ, thiếu và xoá

Trùng do chồng lấn là có chủ đích. Mốc được lùi lại một chút để không sót những bản ghi commit muộn. Silver giữ bản mới nhất theo thứ tự thay đổi, nhưng vẫn đếm số dòng trùng, để trùng bất thường lộ ra.

Dữ liệu đến trễ thì bị từ chối có chủ đích. Khi SCD2 gặp một lô cũ hơn bảng, nó báo lỗi sai thứ tự chứ không âm thầm viết lại lịch sử. Muốn viết lại thì chạy bù lại từ ngày đó, tuần tự từng ngày.

Khi dữ liệu bị thiếu, chẳng hạn nguồn trả thiếu trang, phép kiểm số dòng tối thiểu sẽ chặn lại, để tránh đánh dấu xoá hàng loạt. API trả mã thành công nhưng nội dung là lỗi thì silver ghi nhận là không có dữ liệu và giữ nguyên bảng. Một lô rỗng định ghi đè cả bảng thì bị từ chối.

Khi nguồn xoá dữ liệu: nếu nguồn có báo xoá, silver ghi một bản ghi đánh dấu đã xoá. Nếu là nguồn ảnh chụp, khoá nào biến mất thì thành bản ghi xoá mang giá trị cũ. Khoá xuất hiện lại thì có một phiên bản mới. Nguồn xoá cứng không để lại dấu vết thì bắt buộc phải dùng chế độ ảnh chụp.

Về thời gian: phiên Spark ghim múi giờ UTC, nên chạy trên máy cá nhân ở giờ Việt Nam vẫn cho cùng kết quả như trên Glue.

### Lỗi giữa chừng

Hệ thống không cố ngăn job chết. Nó sắp thứ tự ghi sao cho chết ở đâu cũng chạy lại được. Bất biến chung là dữ liệu trước, mốc sau: mốc, manifest, khoá kích hay offset Kafka chỉ tiến khi dữ liệu đã nằm an toàn trên S3.

Nếu job nạp chết sau khi ghi tệp mà trước khi tiến mốc, lần sau nó kéo lại và silver khử phần trùng. Nếu silver chết giữa hai bước của SCD2, chạy lại sẽ làm lại cả hai bước. Với streaming, Iceberg commit trước rồi Kafka mới commit, và khi khởi động lại, offset được đọc từ snapshot Iceberg mới nhất.

Ngày 26 tháng 12, luồng streaming bị giết đột ngột giữa chừng để thử. Ở cả ba phân vùng, số dòng ghi được đúng bằng số offset khác nhau, không mất dòng nào, không trùng dòng nào.

Ngày 20 tháng 12 phát hiện máy Kafka chạy Spot đã bị AWS thu hồi. Máy mới được gắn lại ổ đĩa cũ, và topic, offset cùng Postgres vẫn còn nguyên. Ngày 29 tháng 12 máy lại bị thu hồi. Lần này máy chưa được dựng lại vì phần demo streaming đã xong, còn ổ dữ liệu vẫn được giữ và chụp snapshot hằng ngày.

### Chạy bù và khôi phục

Tầng thô landing giữ bốn trăm ngày, và là nguồn để phát lại: mọi tầng phía sau đều dựng lại được từ đó. Lệnh chạy bù luôn lập kế hoạch trước, và bước này chỉ đọc: có bao nhiêu manifest, bao nhiêu bản ghi, sẽ tốn bao nhiêu lần chạy Glue. Khi chạy thật, nó chụp mốc snapshot của bảng đích, chạy tuần tự theo thứ tự manifest, dừng ngay ở lỗi đầu tiên, và in sẵn lệnh quay lui. Ví dụ ngày 19 tháng 12, bảng giao dịch thẻ có bốn mươi ba manifest tồn, gộp theo ngày thì chỉ còn mười bốn lần chạy Glue.

Từ ngày 20 tháng 12, sao lưu được siết lại. S3 bật versioning, giữ bản cũ mười bốn ngày. Hai bảng nhật ký trên DynamoDB bật khôi phục theo thời điểm, giữ ba mươi lăm ngày. Ổ đĩa máy nguồn được chụp snapshot hằng ngày, giữ bảy bản. Một job ghi sai thì quay lui snapshot Iceberg trong vài phút. Xoá nhầm tệp trên S3 thì không mất gì trong vòng mười bốn ngày.

## Tám. Mở rộng, hiệu năng và chi phí

Tính tới ngày 18 tháng 11, tầng nạp đã chạy một nghìn một trăm hai mươi sáu lượt với tám mươi tư phẩy bảy triệu bản ghi. Bảng silver lớn nhất có ba mươi mốt phẩy chín triệu dòng, chạy trong năm trăm lẻ bảy giây, tức khoảng bảy mươi nghìn dòng mỗi giây, tốn khoảng ba mươi mốt xu. Bảng nhỏ nhất chỉ có bảy mươi bảy dòng, dùng chung đúng một mã. Muốn mở rộng thì chỉ cần đổi một trường cấu hình, không phải sửa mã.

Tra cứu theo khoá trên DynamoDB mất khoảng sáu mươi mili giây. Reco API qua Lambda mất khoảng hai trăm năm mươi mili giây. Truy vấn Athena mất từ một tới hai giây. Vì vậy đường phục vụ người dùng cuối đi qua DynamoDB, còn Athena dùng cho phân tích.

Chi phí khoảng mười sáu phẩy sáu đô la mỗi ba mươi ngày, tính tới ngày 17 tháng 11. Sau khi thêm ứng dụng và luồng streaming, tháng 12 dự báo khoảng bảy mươi tám đô la, bằng chín mươi bảy phần trăm ngân sách tám mươi đô la. Điểm nghẽn là các máy chạy liên tục và ngân sách, chứ không phải phần serverless. Điều chưa chứng minh được là tăng số worker trên cùng một bộ dữ liệu thì có nhanh hơn hay không.

## Chín. Phần còn lại, nói ngắn

Tầng ngữ nghĩa gồm một ontology và một đồ thị tri thức ba phẩy bốn triệu nút, tám phẩy năm triệu cạnh, lưu ngay trong Iceberg. Nó làm nền cho một trợ lý dữ liệu chỉ đọc. Trên cùng bộ câu hỏi, trợ lý đúng chín mươi phần trăm, so với sáu mươi tám phần trăm của cách sinh SQL trực tiếp. Đồ thị cũng cung cấp đặc trưng quan hệ cho mô hình rủi ro. Với rủi ro tín dụng trên Berka, AUC tăng từ không phẩy tám chín một lên không phẩy chín hai bốn. Với lọc cảnh báo rửa tiền, PR-AUC tăng từ không phẩy một chín một lên không phẩy ba hai không.

## Mười. Hạn chế cần nhớ khi bị hỏi

Một: thứ tự áp manifest trong cùng một bảng mới chỉ là cố gắng tốt nhất. Thử lại có thể gây lỗi sai thứ tự, và khi đó phải chạy bù.

Hai: đổi tên trường ở nguồn là lỗi im lặng, chỉ bắt được qua kiểm không rỗng.

Ba: hoàn tác SCD2 gồm ba commit nên không nguyên tử. Khoá kích theo manifest có thể kẹt ở trạng thái chờ, nếu đã giành khoá mà Step Functions không chạy; lúc đó phải chạy lại bằng tay với cờ force. Chạy bù cũng chưa tự kích.

Bốn: phần lớn dữ liệu là mô phỏng hoặc tổng hợp, nên các kết quả chứng minh cơ chế đúng, chưa phải chất lượng trên dữ liệu ngân hàng thật.

Hết.
