# Nền tảng dữ liệu FinGraph, bản để nghe

Bản này kể lại phần nền tảng dữ liệu của đồ án, viết để nghe bằng trình đọc giọng nói. Nghe hết mất khoảng hai mươi phút. Bản này cố ý ít con số và tập trung vào cách làm và lý do. Con số chi tiết nằm trong báo cáo đồ án.

## Một. Bài toán

Dữ liệu của một ngân hàng không nằm ở một chỗ. Thông tin khách hàng và tài khoản nằm ở core banking, giao dịch thẻ ở hệ thống thẻ, hồ sơ vay ở hệ thống tín dụng, còn danh sách cấm vận và tỉ giá đến từ bên ngoài. Mỗi hệ thống do một nhóm khác nhau làm ra, nên mỗi nơi đặt tên một kiểu, cập nhật theo một nhịp và lưu theo một cấu trúc riêng. Trong đồ án, mười hai nhóm nguồn đóng vai các hệ thống đó: có cơ sở dữ liệu quan hệ, có luồng Kafka, có API và có tệp.

Gom tất cả về một chỗ mới chỉ là bước đầu. Phần khó là giữ dữ liệu đúng khi mọi thứ trục trặc, mà trên thực tế thì trục trặc xảy ra gần như hằng ngày. Nguồn thêm hoặc đổi một cột mà không báo trước. Một sự kiện trên đám mây được giao hai lần. Một job bị dừng giữa chừng rồi được chạy lại. Dữ liệu hôm qua đến sau dữ liệu hôm nay. Nguồn trả về thiếu, hoặc xoá bản ghi mà không gửi lệnh xoá.

Điều đáng sợ là phần lớn những sự cố này không gây lỗi rõ ràng. Một sự kiện giao hai lần không làm job thất bại, nó chỉ làm một ngày giao dịch bị đếm gấp đôi. Một nguồn trả thiếu trang không ném lỗi, nó chỉ làm hệ thống tưởng hàng nghìn khách đã bị xoá. Vì vậy cả nền tảng được thiết kế quanh một câu hỏi: với mỗi loại sự cố, cách xử lý đã nằm sẵn trong thiết kế chưa, và chạy lại thì có cho đúng kết quả không.

## Hai. Kiến trúc tổng thể

Hãy hình dung ba hàng.

Hàng thứ nhất là xử lý. Dữ liệu đi qua bốn chặng, mỗi chặng là một job Glue: nạp dữ liệu thô, làm sạch ở tầng silver, tổng hợp ở tầng gold, và dựng đồ thị ở tầng ontology. Lịch chạy do EventBridge giữ, một hàm Lambda nhận lệnh, còn Step Functions điều phối từng lần chạy.

Hàng thứ hai là lưu trữ. Mọi thứ nằm trên S3 theo định dạng bảng Apache Iceberg, chia bốn tầng. Tầng thô gọi là landing giữ nguyên văn những gì nguồn gửi. Silver là dữ liệu đã làm sạch và giữ lịch sử. Gold là dữ liệu đã tổng hợp cho phân tích. Onto là đồ thị tri thức. Iceberg cho phép mỗi lần ghi tạo ra một phiên bản mới của bảng, nên có thể quay lại xem bảng trông thế nào ở một thời điểm cũ.

Hàng thứ ba là phục vụ. Athena để truy vấn SQL, Lake Formation để phân quyền tới từng cột và từng dòng, DynamoDB để tra cứu nhanh theo khoá, và Neptune chỉ được bật theo phiên khi cần đi theo chuỗi quan hệ nhiều bước trên đồ thị.

Luồng giao dịch thẻ thời gian thực đi riêng, qua Redpanda và ClickHouse trên một máy EC2, để phát hiện gian lận trong vài giây. Toàn bộ hạ tầng được khai báo bằng Terraform, nên dựng lại được từ đầu.

Để thấy các phần ghép với nhau thế nào, hãy theo một khách hàng mới được mở trong core banking. Đến lịch, Lambda đọc cấu hình của nguồn bảng khách hàng và khởi chạy Step Functions. Step Functions giành khoá cho nguồn đó, để hai lần chạy không chồng nhau, rồi chạy job nạp. Job đọc những dòng mới hơn mốc lần trước, ghi nguyên văn xuống tầng thô, ghi kèm một danh sách tệp gọi là manifest, rồi mới lưu mốc mới. Có manifest, job silver được kích tiếp: nó đọc đúng những tệp đó, làm sạch, và ghi vào bảng khách hàng có lịch sử. Lần chạy sau, gold và ontology cập nhật hồ sơ của khách đó. Cuối cùng, chuyên viên phân tích truy vấn khách này mà không thấy họ tên hay số giấy tờ, vì Lake Formation đã che các cột đó.

## Ba. Tầng nạp

Tầng nạp theo ba nguyên tắc. Cả ba đến từ cùng một quan sát: phần lớn sự cố của tầng nạp không phải do mã viết sai, mà do nguồn thay đổi.

Nguyên tắc thứ nhất: mỗi nguồn là một tệp cấu hình YAML, không viết thêm mã Python. Tệp này khai báo kiểu nguồn, cách kết nối, câu truy vấn, cách lấy thay đổi, lịch chạy và cỡ máy. Hiện có năm mươi tệp như vậy. Hệ thống CI đồng bộ các tệp này vào một bảng cấu hình trên DynamoDB, nên thêm một nguồn chỉ là thêm một tệp và merge một lần, không phải sửa hạ tầng. Lambda còn có một chế độ chỉ kiểm cấu hình và trả lại tham số, không chạy Glue, nên thử một nguồn mới không tốn tiền.

Nguyên tắc thứ hai: tầng thô không áp cấu trúc. Mỗi phản hồi từ nguồn được ghi nguyên văn thành một dòng JSON nén. Nhờ vậy, nguồn thêm trường mới thì job nạp không hỏng, và không có thông tin nào bị mất trước khi kịp đọc.

Nguyên tắc thứ ba: nạp ít nhất một lần và không bao giờ mất dữ liệu. Dữ liệu được ghi lên S3 trước, mốc tiến độ mới được lưu sau. Nếu làm ngược lại, mốc đã tiến mà dữ liệu chưa ghi, thì phần đó mất vĩnh viễn mà không ai biết. Làm đúng thứ tự thì cái giá chỉ là đôi khi đọc lại một phần đã đọc, và silver sẽ khử phần trùng đó.

Về cỡ máy: nguồn nhỏ chạy trên Glue Python Shell, chỉ dùng một phần nhỏ của một đơn vị tính toán nên rất rẻ. Nguồn lớn chạy trên Glue Spark, và cỡ máy được chọn ngay trong tệp cấu hình, gồm bốn cỡ từ nhỏ tới rất lớn. Chỉ có một job Glue cho mỗi loại, còn cỡ máy được truyền vào cho từng lần chạy.

Có hai chế độ lấy thay đổi. Chế độ tăng dần chỉ kéo những bản ghi mới hơn mốc, nên rẻ, nhưng cần một cột mốc tin được như thời điểm cập nhật, hoặc offset của Kafka. Mỗi lần đọc, mốc được lùi lại một chút, vì một giao dịch bắt đầu trước mốc nhưng ghi xong sau mốc vẫn mang giá trị mốc cũ. Chế độ ảnh chụp kéo toàn bộ mỗi lần, rồi để silver so ảnh hôm nay với ảnh hôm trước mà suy ra dòng nào được thêm, sửa hay xoá. Chọn sai chế độ là lỗi nguy hiểm nhất, vì nó im lặng. Dùng chế độ tăng dần trên một nguồn hay bị sửa ngược về quá khứ thì thay đổi bị bỏ sót mà không có lỗi nào báo ra.

Về điều phối: mọi lần chạy, dù đến từ lịch, từ lệnh tay hay từ sự kiện job trước đã xong, đều được quy về cùng một dạng sự kiện. Lambda đọc cấu hình và tạo mã lần chạy. Step Functions giành khoá cho nguồn đó rồi chạy Glue. Glue ghi dữ liệu, tiến mốc, và ghi manifest sau cùng. Manifest ghi sau cùng nghĩa là silver hễ thấy manifest thì chắc chắn mọi tệp của lần chạy đã nằm trên S3.

## Bốn. Tầng silver

Silver đọc đúng phần dữ liệu thô của một lần chạy, theo danh sách tệp trong manifest, chứ không quét cả thư mục. Đọc theo manifest có hai lợi ích: silver không bao giờ đọc phải tệp đang ghi dở, và biết chính xác dòng nào đến từ lần nạp nào.

Các bước bên trong khá đơn giản. Silver đọc dữ liệu dưới dạng văn bản và không để Spark tự đoán cấu trúc, vì đoán thì mỗi lần có thể ra một kiểu. Nó bóc lớp vỏ của phản hồi và bỏ ngay dòng thô, để không kéo cả phản hồi lớn theo từng bản ghi. Sau đó nó ép kiểu từng cột một cách an toàn: cột nào ép hỏng thì ra giá trị rỗng và được đếm lại. Cuối cùng nó gắn các cột kỹ thuật, khử trùng, kiểm chất lượng và ghi xuống bảng.

Các cột kỹ thuật giống nhau trên mọi bảng: một khoá băm từ các cột nghiệp vụ, một mã băm của nội dung để biết dòng có đổi hay không, trạng thái thêm, sửa, xoá hay không đổi, thứ tự thay đổi dùng khi khử trùng, và manifest đã sinh ra dòng đó. Nhờ cột cuối, dòng nào cũng truy ngược được về đúng lần nạp đã ghi nó.

Phần kiểm chất lượng gồm: cột bắt buộc không được rỗng, không có giá trị ép kiểu hỏng, không trùng khoá trong lô, và số dòng không thấp bất thường. Kiểm nào trượt thì bảng giữ nguyên như cũ và job báo lỗi. Mức mặc định được đặt chặt có chủ đích. Một lần chạy bị dừng chỉ làm dữ liệu chậm một nhịp và có cảnh báo. Còn một giá trị sai lọt qua sẽ đi thẳng xuống gold, đồ thị và mô hình, nơi rất khó lần ngược về nguyên nhân.

Có bốn cách ghi, chọn theo bản chất dữ liệu. SCD2 dùng cho thực thể đổi chậm như khách hàng hay tài khoản: mỗi lần đổi, phiên bản cũ được đóng lại và phiên bản mới được thêm vào, nên trả lời được câu hỏi tại ngày nào đó khách có thông tin gì. SCD4a dùng cho ảnh chụp công bố lại hằng ngày như danh sách cấm vận, mỗi ngày một phân vùng. Append dùng cho sự kiện và giao dịch. Overwrite dùng cho bảng tham chiếu nhỏ. Với mỗi cách ghi, câu hỏi quan trọng nhất không phải ghi lần đầu thế nào, mà là chạy lại thì có an toàn không, vì chạy lại là việc xảy ra thường xuyên.

## Năm. Tầng gold và bảo trì

Gold được viết tay bằng PySpark theo mô hình chiều. Có các bảng sự thật như hồ sơ khách theo tháng, sự kiện khách bắt đầu giữ một sản phẩm, cảnh báo rửa tiền, và các bảng chiều như thói quen chi tiêu của từng thẻ. Gold không khai báo bằng YAML, vì logic của nó có cửa sổ trượt, nhãn nhìn về tương lai và chia tập theo thời gian, khai báo bằng cấu hình sẽ thành tự viết một ngôn ngữ lập trình nửa vời.

Quy tắc quan trọng nhất của gold là đúng thời điểm: cột của tháng nào chỉ dùng giao dịch tới hết tháng đó. Quy tắc này nghe hiển nhiên nhưng rất dễ vi phạm ngầm, chẳng hạn khi đếm sản phẩm khách đang giữ từ bảng hiện tại thay vì từ lịch sử. Khi đó mô hình được thấy cả những gì xảy ra sau này, và kết quả đánh giá đẹp giả tạo.

Gold ghi theo kiểu tính lại toàn bộ mỗi lần. Nghe có vẻ phí, nhưng nó làm vận hành đơn giản hơn nhiều: không có trạng thái nào tích luỹ giữa các lần chạy, nên sửa logic xong thì chạy lại là bảng đúng.

Iceberg cần được bảo trì định kỳ, vì mỗi lần ghi để lại tệp mới, tệp xoá và phiên bản cũ. Để lâu, truy vấn phải mở nhiều tệp hơn và dung lượng tăng dần. Job bảo trì chạy hằng tuần qua bốn bước: gom các tệp nhỏ, gom các tệp xoá, cho hết hạn những phiên bản cũ, và xoá các tệp mồ côi. Số dòng của mỗi bảng phải khớp trước và sau khi bảo trì, lệch là job báo lỗi, vì bảo trì về nguyên tắc không được đổi nội dung bảng. Lần chạy đầu, số dòng của mọi bảng khớp tuyệt đối.

Riêng bảng staging của luồng thẻ được bảo trì mỗi đêm, vì luồng ghi mỗi phút và sinh hơn một nghìn tệp nhỏ mỗi ngày. Ở đây không thể so tổng số dòng, vì luồng vẫn đang ghi trong lúc gộp. Job vì vậy so số dòng của từng phiên bản gộp với phiên bản ngay trước nó.

## Sáu. Phân quyền

Muốn đọc được dữ liệu, một người phải qua ba lớp. Lớp một là nhóm IAM, quyết định ai được nhận role nào, và luôn bắt buộc xác thực hai lớp. Lớp hai là role, quyết định gọi được dịch vụ nào. Lớp ba là Lake Formation, quyết định được chạm vào bảng, cột và dòng nào.

Mỗi vai trò công việc là một persona. Data engineer đọc được cột thông tin cá nhân để vận hành. Analyst đọc được dữ liệu nhưng không thấy các cột đó. Persona khách hàng chỉ thấy đúng những dòng của chính mình. Quyền được đặt ở tầng dữ liệu chứ không ở ứng dụng, nên mọi công cụ, kể cả trợ lý dùng mô hình ngôn ngữ, đều thấy cùng một phần dữ liệu đã được che và lọc. Dù ai đó tìm cách lừa trợ lý bằng một câu hỏi khéo léo, truy vấn sinh ra vẫn không vượt được Lake Formation.

Có một cái bẫy dễ mắc khi bật Lake Formation. Để tương thích ngược, nó mặc định cho phép ai có quyền đọc S3 thì đọc được dữ liệu. Khi đó mọi luật che cột chỉ tồn tại trên giấy. Đồ án có một script khoá quyền để gỡ cái mặc định này, rồi một script khác kiểm lại bằng truy vấn thật dưới từng persona, thay vì chỉ đọc cấu hình. Mọi lần kiểm đều đạt toàn bộ các mục.

Tài khoản cá nhân không giữ quyền trực tiếp, mọi quyền đi qua một role được nhận kèm xác thực hai lớp. Về sau, role data engineer được nâng thành quản trị Lake Formation để mở AWS Console từ ứng dụng không bị thiếu quyền. Nhưng nó không tự đổi được danh sách quản trị, và bị chặn hẳn khỏi bucket chứa trạng thái Terraform. Mọi lần dùng quyền đều để lại dấu vết để kiểm toán.

## Bảy. Xử lý các vấn đề dữ liệu

Đây là phần trọng tâm. Các phần trước đi theo chiều dữ liệu chảy. Phần này đi theo chiều ngược lại: dữ liệu có thể hỏng theo những cách nào, và tầng nào chặn từng cách. Có ba nguyên tắc xuyên suốt. Một là không mất dữ liệu: tầng thô giữ nguyên văn mọi lần nạp. Hai là chạy lại bao nhiêu lần cũng cho cùng kết quả. Ba là lỗi phải lộ ra: thà job dừng và báo lỗi, còn hơn ghi dữ liệu sai mà không ai biết.

### Thay đổi cấu trúc ở nguồn

Cấu trúc được tách làm hai nửa. Tầng thô ghi nguyên văn, tức là đọc mới áp cấu trúc. Silver chỉ bóc những cột đã khai, tức là ghi mới áp cấu trúc. Nhờ vậy, nguồn đổi cấu trúc không bao giờ làm hỏng job nạp, mà chỉ ảnh hưởng tới silver.

Nguồn thêm trường mới thì không có lỗi gì. Muốn dùng trường đó thì khai thêm trong cấu hình, và bảng tự thêm cột. Iceberg theo dõi cột bằng mã số chứ không bằng tên, nên thêm cột chỉ sửa siêu dữ liệu, không phải ghi lại dữ liệu cũ.

Nguồn đổi định dạng ngày hay số thì phép ép kiểu ra giá trị rỗng và bị đếm. Vượt ngưỡng thì job dừng, bảng giữ nguyên.

Cấu hình đổi kiểu của một cột đã có thì job dừng và không ghi gì, việc đổi kiểu phải làm tay. Lý do là nới một số nguyên lên số lớn hơn thì an toàn, nhưng ép chuỗi thành ngày thì có thể làm mất dữ liệu. Hệ thống không tự đoán mà dừng lại chờ người quyết.

Trường thay đổi mỗi ngày mà không mang nghĩa nghiệp vụ, như ngày xuất bản của tệp, được loại khỏi mã băm, để không sinh ra các phiên bản lịch sử rác.

Điểm yếu còn lại là đổi tên trường. Đường dẫn cũ biến mất, cột thành rỗng, và chỉ bắt được nếu cột đó được khai là không được rỗng. Hướng sửa là cảnh báo khi tỉ lệ rỗng của một cột tăng đột biến so với lần trước.

### Chạy lại và tính idempotent

Trên AWS, chạy lại là chuyện bình thường. EventBridge chỉ hứa giao sự kiện ít nhất một lần, nên có thể giao hai lần. Step Functions tự thử lại kể cả khi Glue đã ghi được một phần. Người vận hành thì chạy lại, hoặc chạy bù cả một khoảng ngày. Vì vậy mỗi bước ghi có một khoá riêng, gọi là khoá idempotent: ghi lần hai với cùng khoá phải cho đúng kết quả của lần một.

Với lịch chạy, mã lần chạy được băm theo giờ của lịch, nên lần kích thứ hai bị báo trùng. Với nguồn đang chạy, có một khoá tự hết hạn, nên lần thứ hai bị báo đang khoá. Mỗi manifest chỉ kích silver đúng một lần, nhờ một khoá lấy từ mã băm của manifest. Ở silver, cách ghi append xoá các dòng của manifest đó rồi thêm lại. SCD2 hoàn tác các phiên bản từ ngày đó rồi áp lại. Gold tính lại toàn bộ. Luồng streaming lưu offset Kafka ngay trong phiên bản Iceberg, nên dữ liệu và mốc hoặc cùng có, hoặc cùng không. DynamoDB chỉ cập nhật khi mốc thời gian mới hơn, để một lần chạy cũ đến muộn không đè lên lần mới.

### Trùng, trễ, thiếu và xoá

Trùng do chồng lấn là có chủ đích. Mốc được lùi lại một chút để không sót những bản ghi ghi xong muộn. Silver giữ bản mới nhất theo thứ tự thay đổi, nhưng vẫn đếm số dòng trùng trước khi khử, để trùng do chồng lấn được nuốt êm, còn trùng bất thường của nguồn vẫn lộ ra.

Dữ liệu đến trễ thì bị từ chối có chủ đích. Khi SCD2 gặp một lô cũ hơn dữ liệu đã có trong bảng, nó báo lỗi sai thứ tự chứ không âm thầm viết lại lịch sử. Muốn viết lại thì người vận hành chạy bù từ ngày đó, tuần tự từng ngày.

Khi dữ liệu bị thiếu, chẳng hạn nguồn trả thiếu trang, phép kiểm số dòng tối thiểu sẽ chặn lại. Nếu không có phép kiểm này, cách ghi ảnh chụp sẽ tưởng những bản ghi vắng mặt là đã bị xoá, và đánh dấu xoá hàng loạt. API trả mã thành công nhưng nội dung là lỗi thì silver ghi nhận là không có dữ liệu và giữ nguyên bảng. Một lô rỗng định ghi đè cả bảng thì bị từ chối, để một lần lỗi nguồn không xoá sạch bảng tham chiếu.

Khi nguồn xoá dữ liệu: nếu nguồn có báo xoá, silver ghi một bản ghi đánh dấu đã xoá. Nếu là nguồn ảnh chụp, khoá nào biến mất thì thành bản ghi xoá mang giá trị cũ, nên vẫn biết đã xoá cái gì. Khoá xuất hiện lại thì có một phiên bản mới, lịch sử cũ giữ nguyên. Nguồn xoá cứng không để lại dấu vết thì bắt buộc phải dùng chế độ ảnh chụp.

Về thời gian: phiên Spark được ghim múi giờ UTC, nên chạy trên máy cá nhân ở giờ Việt Nam vẫn cho cùng kết quả như trên Glue.

### Lỗi giữa chừng

Hệ thống không cố ngăn job chết, vì điều đó là không thể. Nó sắp thứ tự ghi sao cho chết ở đâu cũng chạy lại được. Bất biến chung là dữ liệu trước, mốc sau: mốc, manifest, khoá kích hay offset Kafka chỉ tiến khi dữ liệu đã nằm an toàn trên S3.

Nếu job nạp chết sau khi ghi tệp mà trước khi tiến mốc, lần sau nó kéo lại và silver khử phần trùng. Nếu silver chết giữa hai bước của SCD2, chạy lại sẽ làm lại cả hai bước. Với streaming, Iceberg ghi trước rồi Kafka mới lưu offset, và khi khởi động lại, offset được đọc từ phiên bản Iceberg mới nhất chứ không từ Kafka.

Để thử, luồng streaming bị giết đột ngột giữa chừng, không có cơ hội dọn dẹp. Sau khi nó tự khởi động lại, ở mọi phân vùng, số dòng ghi được đúng bằng số offset khác nhau, và các offset liền nhau không có khoảng trống. Nghĩa là không mất dòng nào, không trùng dòng nào.

Máy Kafka chạy loại giá rẻ mà AWS có thể thu hồi, và nó đã bị thu hồi thật, hai lần. Lần đầu, máy mới được dựng lại và gắn lại ổ đĩa cũ, nên chủ đề, offset và cơ sở dữ liệu vẫn còn nguyên. Lần thứ hai xảy ra sau khi phần demo streaming đã xong, nên máy chưa được dựng lại, còn ổ dữ liệu vẫn được giữ và chụp snapshot hằng ngày.

### Chạy bù và khôi phục

Tầng thô là nguồn để phát lại: mọi tầng phía sau đều dựng lại được từ đó, nên tầng thô được giữ hơn một năm. Lệnh chạy bù luôn lập kế hoạch trước, và bước này chỉ đọc: có bao nhiêu manifest, bao nhiêu bản ghi, sẽ tốn bao nhiêu lần chạy Glue. Khi chạy thật, nó chụp mốc phiên bản của bảng đích, chạy tuần tự theo thứ tự manifest, dừng ngay ở lỗi đầu tiên, và in sẵn lệnh quay lui. Lệnh này còn gộp được các manifest cùng một ngày thành một lần chạy, nên với luồng thẻ, số lần chạy Glue giảm khoảng ba lần.

Sao lưu cũng được siết lại sau một lần rà soát. Lỗ hổng nguy hiểm nhất là tầng thô từng tự xoá sau một tháng, tức silver đã thành bản duy nhất của lịch sử cũ. Giờ tầng thô được giữ lâu, S3 bật lưu phiên bản cũ trong hai tuần, hai bảng nhật ký trên DynamoDB bật khôi phục theo thời điểm, và ổ đĩa máy nguồn được chụp snapshot hằng ngày. Một job ghi sai thì quay lui phiên bản Iceberg trong vài phút. Xoá nhầm tệp trên S3 thì không mất gì nếu phát hiện trong vòng hai tuần.

## Tám. Mở rộng, hiệu năng và chi phí

Về mở rộng: từ một bảng vài chục dòng tới một bảng vài chục triệu dòng, hệ thống vẫn dùng chung đúng một mã nạp và một mã silver. Muốn có thêm tài nguyên thì chỉ cần đổi một trường cấu hình, không phải sửa mã. Với nguồn nhỏ, phần lớn thời gian của một lần chạy là thời gian khởi động job, không phải thời gian xử lý dữ liệu. Đó là lý do nguồn nhỏ dùng Python Shell thay vì Spark.

Về độ trễ, có ba mức rõ rệt. Tra cứu theo khoá trên DynamoDB mất vài chục mili giây. Qua Reco API thì chậm hơn vài lần nhưng vẫn dưới nửa giây. Truy vấn Athena mất khoảng một tới hai giây. Vì vậy đường phục vụ người dùng cuối đi qua DynamoDB, còn Athena dùng cho phân tích và truy vết, nơi cần lịch sử và phân quyền chứ không cần phản hồi tức thì.

Về chi phí: phần serverless như Glue, Athena và S3 xử lý gần như toàn bộ dữ liệu nhưng chỉ tốn một phần nhỏ, vì chỉ tính tiền khi chạy. Phần lớn chi phí đến từ các máy chạy liên tục. Hai quyết định giữ chi phí thấp là không dùng NAT gateway và chỉ bật Neptune theo phiên. Khi thêm ứng dụng web và luồng streaming, chi phí tháng cuối lên sát ngân sách. Điều chưa chứng minh được là tăng số worker trên cùng một bộ dữ liệu thì nhanh hơn bao nhiêu.

## Chín. Phần còn lại, nói ngắn

Tầng ngữ nghĩa gồm một ontology mô tả các khái niệm nghiệp vụ, và một đồ thị tri thức hàng triệu nút dựng từ silver, lưu ngay trong Iceberg chứ không trong một cơ sở dữ liệu đồ thị chạy thường trực. Mỗi nút có định danh không đổi qua các lần dựng lại, mỗi cạnh có thời gian hiệu lực.

Đồ thị làm nền cho một trợ lý dữ liệu chỉ đọc. Trợ lý không tự viết SQL mà gọi các công cụ hẹp đi theo khái niệm của ontology, và mọi dữ kiện nó nói ra phải trích được tới bản ghi gốc. Trên cùng bộ câu hỏi, trợ lý đúng nhiều hơn rõ rệt so với cách cho mô hình tự viết SQL, nhất là ở những câu lẽ ra phải từ chối.

Đồ thị cũng cung cấp đặc trưng quan hệ cho mô hình rủi ro, như số đối tác chuyển tiền hay tỉ lệ nợ xấu của vùng. Thêm các đặc trưng này làm mô hình rủi ro tín dụng tốt hơn có ý nghĩa thống kê, và giúp đội điều tra rửa tiền làm ít việc hơn: để vẫn bắt được chín phần mười số vụ, họ chỉ cần xem khoảng một phần ba số cảnh báo thay vì hai phần ba.

## Mười. Hạn chế cần nhớ khi bị hỏi

Một: thứ tự áp manifest trong cùng một bảng mới chỉ là cố gắng tốt nhất. Thử lại có thể gây lỗi sai thứ tự, và khi đó phải chạy bù.

Hai: đổi tên trường ở nguồn là lỗi im lặng, chỉ bắt được qua kiểm không rỗng.

Ba: hoàn tác SCD2 gồm ba lần ghi nên không nguyên tử. Khoá kích theo manifest có thể kẹt ở trạng thái chờ, nếu đã giành khoá mà Step Functions không chạy; lúc đó phải chạy lại bằng tay. Chạy bù cũng chưa tự kích.

Bốn: phần lớn dữ liệu là mô phỏng hoặc tổng hợp, nên các kết quả chứng minh cơ chế đúng, chưa phải chất lượng trên dữ liệu ngân hàng thật.

Hết.
