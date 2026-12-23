# Kịch bản demo hệ gợi ý trên app (bản 23-12-2026)

Khoảng 15 phút. Thay cho mục 4 của [KICH-BAN-DEMO.md](KICH-BAN-DEMO.md) khi muốn trình bày kỹ phần gợi ý.

Mọi số dưới đây **đo trên hệ thống thật tối 23-12-2026**:
- Mô hình đang phục vụ: `v2-20261205-1600`, tháng chấm 11/2023, 3.572 khách core banking.
- Santander: champion `v2-20261210-2201`.

Số chỉ đổi khi chạy vòng gợi ý mới. Lịch tuần đang **tắt** tới sau demo.

## Câu chuyện cần kể

> Nhân viên ngân hàng mở hồ sơ một khách và hỏi "nên chào gì, vì sao". Hệ thống trả lời bằng **một sản phẩm, một xác suất và
> các lý do kiểm chứng được**. Nó cũng nói rõ vì sao **không** chào các sản phẩm khác. Marketing đi chiều ngược lại: có sản phẩm,
> tìm khách. Khách thấy cùng gợi ý đó trên kênh của mình. Mọi phản hồi quay về để huấn luyện lần sau. Cuối cùng, cùng kiến trúc
> được kiểm trên dữ liệu ngân hàng thật Santander.

| Phần | Phút | Màn hình |
|---|---|---|
| A. Bức tranh | 1 | Nói, chiếu sơ đồ |
| B. Tư vấn một khách | 5 | Cửa sổ NV: Tư vấn khách |
| C. Chiến dịch | 2 | Cửa sổ NV: Chiến dịch |
| D. Kênh khách hàng | 2 | Cửa sổ KH, và Kênh số (demo) ở NV |
| E. Vòng đời mô hình | 2 | Cửa sổ NV hoặc NT: Vòng đời mô hình |
| F. Kiểm trên Santander | 2 | Cửa sổ NV: Gợi ý trên Santander |
| G. Trợ lý AI (tuỳ chọn) | 1–2 | Cửa sổ NV: Trợ lý AI |

---

## 0. Chuẩn bị

| Việc | Đạt khi |
|---|---|
| App chạy: `.\scripts\portal.ps1 status -Profile fingraph-mcp` (repo hạ tầng) | running; link `https://d2il2y4c8nvtmr.cloudfront.net` mở được |
| Cửa sổ **NV**: Chrome thường, đăng nhập tài khoản nhóm `staff` | Góc dưới thanh bên ghi "Nhân viên" |
| Cửa sổ **KH**: Edge (hoặc profile Chrome khác), đăng nhập tài khoản nhóm `customer` | Ghi "Khách hàng · KH 2"; chỉ có 2 trang |
| Cửa sổ **NT** (tuỳ chọn, cho phần E): tài khoản `data-platform` | Có menu Giám sát |
| Mở trước một lượt: khách 14624, khách 2, trang Chiến dịch, trang Santander | Lần mở đầu chậm vài giây (Athena); sau đó có cache |

**Không làm trước và trong demo:**
- Không chạy `mlops.ps1 run / approve / rollback`, không bấm "Duyệt mô hình" hay "Quay về bản này": số gợi ý sẽ đổi.
- **Không bấm nút phản hồi** ("Khách đồng ý", "Khách không quan tâm") **trên khách 14624 và khách 2**. Phản hồi được ghi thật, và
  khách bị tạm ngưng chào sản phẩm đó một thời gian, nên lần demo sau không còn thẻ gợi ý. Muốn minh hoạ phản hồi thì dùng khách
  **14735** (bước B6).
- Cửa sổ KH: chỉ bấm "Tìm hiểu", **không bấm "Đăng ký"** hay "Ẩn ưu đãi này" (cùng lý do, cho khách 2).

---

## A. Bức tranh (1 phút, nói)

```
silver_corebank (giao dịch, tài khoản, thẻ, khoản vay)
   └─► pre-train: mỗi khách × tháng × sản phẩm, nhãn = tháng sau có mở sản phẩm đó không
         └─► LightGBM đa nhiệm (1 mô hình cho mọi sản phẩm) + hiệu chỉnh isotonic theo sản phẩm  → xác suất thật
               └─► luật điều kiện trong ontology (đã có thì không chào; thẻ vàng cần số dư ≥ 50.000 CZK; …)
                     └─► gold: reco_topk (gợi ý), reco_reason (lý do)  ──►  DynamoDB + Reco API (Lambda)  ──►  app
                                                                                     ▲                      │
                                       huấn luyện tuần sau ◄── lake ◄── S3 ◄── phản hồi của nhân viên / khách ◄┘
```

**Nói:** "Mô hình đoán xác suất. Luật nghiệp vụ nằm trong ontology, không nằm trong code, và quyết định sản phẩm nào được phép chào.
Lý do sinh từ dữ liệu của chính khách, so với những người đã từng dùng sản phẩm đó."

---

## B. Tư vấn một khách (5 phút)

Cửa sổ NV.

| # | Làm | Thấy trên màn hình | Nói |
|---|---|---|---|
| B1 | Menu Khách hàng → **Trang chủ** | "Bạn đang tư vấn cho khách nào?" và ô tìm. Các ô số: gợi ý tháng 11/2023, số khách đã chấm, ngày cập nhật | "Gợi ý được chấm sẵn theo tháng cho toàn bộ khách. Nhân viên chỉ cần tìm khách" |
| B2 | Gõ **14624** vào ô tìm (tìm được cả theo tên hoặc số tài khoản) | Hồ sơ **Eduard H.**, TK 0000012008 · south Moravia · KH 14624. Tab **Nên chào gì** | "Tên chỉ hiện dạng rút gọn: tầng dữ liệu đã che họ tên đầy đủ với nhân viên" |
| B3 | Đọc thẻ gợi ý | **Khoản vay, 13,3% khả năng nhận**. Hai lý do: gắn bó 6 tháng, thấp hơn 84% khách (người từng vay có trung vị 10 tháng); rút tiền mặt 11 lần trong 3 tháng, cao hơn 71% khách (trung vị người từng vay là 11). Dòng xanh: "Đủ điều kiện: không thấu chi trong 3 tháng gần nhất". Ô **Cách mở lời** | "13,3% là xác suất đã hiệu chỉnh: trong 100 khách giống thế này thì khoảng 13 người nhận. Mỗi lý do là một con số kiểm chứng được, đặt cạnh mốc của nhóm khách đã từng vay" |
| B4 | Chỉ khung bên phải **Vì sao không chào sản phẩm khác** | Thẻ classic: đã có. Thẻ junior: cần khách 25–60 tuổi. Thẻ vàng: cần số dư bình quân 3 tháng ≥ 50.000 CZK, khách đang có 37.812 CZK | "Đây là luật trong ontology. Đổi ngưỡng thẻ vàng là mọi kênh đổi theo: app, Reco API, trợ lý AI. Không sửa code" |
| B5 | Tab **Hồ sơ 360** | Số dư, tuổi, thời gian gắn bó, khu vực; biểu đồ số dư cuối tháng; dòng tiền 24 tháng. Bấm **Tải quan hệ**: sản phẩm đang giữ, tài khoản, khu vực trên đồ thị tri thức | "Nhân viên kiểm được lý do ngay trên dữ liệu: rút tiền mặt nhiều, số dư dưới ngưỡng vàng" |
| B6 | (Tuỳ chọn) Tìm khách **14735** (Jiřina Š.), bấm **Khách đồng ý** | Thông báo xanh "Đã ghi: …, không chào lại sản phẩm này trong N ngày" | "Phản hồi đi qua Reco API vào lake, thành nhãn cho lần huấn luyện sau. Khách vừa đồng ý thì tạm không chào lại". Làm B6 thì ở C3 Jiřina Š. có thể rời khỏi đầu danh sách |
| B7 | Tìm khách **2** (Boleslav Č.) | **Thẻ vàng, 3,9%**. Lý do: số dư bình quân 3 tháng 74.949 CZK, cao hơn 58% khách (người dùng thẻ vàng có trung vị 72.741); đang dùng thanh toán định kỳ; khách cùng vùng Prague dùng thẻ vàng gấp 2,4 lần mức chung. Đủ điều kiện: số dư ≥ 50.000. Không chào: thẻ classic, thẻ junior, khoản vay vì **đã có** | "Khách khác, gợi ý khác, lý do khác. Xác suất 3,9% thấp, nhưng là sản phẩm duy nhất còn lại mà khách đủ điều kiện. Hệ thống không chào bừa sản phẩm khách đã có" |

**Không dùng khách 3757** (đã có thẻ vàng vẫn được chào thẻ classic). Nếu bị hỏi: thiếu luật "không chào hạng thấp hơn". Luật này đã
viết ở ETL #49 (ontology 1.2), merge sau demo.

---

## C. Chiến dịch: có sản phẩm, tìm khách (2 phút)

Cửa sổ NV, Marketing → **Chiến dịch**. Giữ mặc định: sản phẩm **Khoản vay**, **200** khách, chi phí **60 CZK** một lần liên hệ.

| # | Thấy | Nói |
|---|---|---|
| C1 | **Khách có thể liên hệ: 906**, đã loại 124 khách đối chứng và khách vừa phản hồi | "Danh sách đã bỏ khách không đủ điều kiện và nhóm đối chứng. Nhóm đối chứng không bao giờ được chào, để đo hiệu quả thật" |
| C2 | **Dự kiến nhận: khoảng 45 khách**, **+113% so với chọn ngẫu nhiên**; giá trị dự kiến khoảng 271 nghìn CZK; **lãi khoảng 21,6 lần chi phí** | "Có xác suất đã hiệu chỉnh nên cộng lại được thành số khách dự kiến và tiền. Mô hình chỉ xếp hạng thì không làm được việc này" |
| C3 | Bảng khách: đầu bảng Jiřina Š. 75%, Vanda K. 67% | |
| C4 | Đổi số khách thành 50 rồi 1.000 | Số dự kiến và lãi trên chi phí đổi theo; liên hệ càng nhiều thì tỉ lệ nhận giảm dần | "Marketing chọn được điểm dừng theo ngân sách" |
| C5 | (Nói) **Tải danh sách (CSV)** | | "Mỗi lần xuất danh sách đều ghi nhật ký: ai xuất, sản phẩm nào, bao nhiêu khách (tab Nhật ký truy cập ở nhóm nền tảng)" |

Giá trị sản phẩm và chi phí liên hệ là **giả định** để so các chính sách, không phải số của ngân hàng thật. Nói rõ nếu bị hỏi.

---

## D. Kênh khách hàng (2 phút)

| # | Cửa sổ | Làm | Thấy | Nói |
|---|---|---|---|---|
| D1 | **KH** | Menu **Ưu đãi cho bạn** | Thẻ vàng, lời lẽ viết cho khách | "Cùng một kết quả gợi ý, nhưng lời cho khách khác lời cho nhân viên. Khách không thấy xác suất" |
| D2 | KH | Bấm **Tìm hiểu** | Phần mô tả mở ra | "Cú bấm cũng là một phản hồi, ghi kênh app" |
| D3 | KH | Gõ `/khach/14624` trên thanh địa chỉ | Quay về Tài khoản của tôi | "Khách chỉ thấy gợi ý của mình. Mã khách lấy từ tài khoản đăng nhập, không từ đường dẫn" |
| D4 | **NV** | Kênh số (demo) → **Ưu đãi cho bạn**, chọn khách mẫu | Khung điện thoại mô phỏng app ngân hàng | Dùng khi không mở được cửa sổ KH |

---

## E. Vòng đời mô hình (2 phút)

Cửa sổ NV (xem) hoặc NT (người duyệt), Marketing → **Vòng đời mô hình**.

| # | Thấy | Nói |
|---|---|---|
| E1 | **Các phiên bản**: `v2-20261205-1600` gắn **Đang dùng**; các bản cũ "Đã từng dùng" hoặc có nút "Quay về bản này" (chỉ nhóm nền tảng) | "Mỗi tuần hệ thống tự nạp dữ liệu, chấm điểm, huấn luyện ứng viên. **Người** quyết định có thay mô hình hay không" |
| E2 | **Vòng chạy gần đây**: kiểm dữ liệu, so ứng viên với bản đang dùng, trạng thái | "Dữ liệu không đạt thì giữ gợi ý cũ, không đẩy gợi ý hỏng ra khách" |
| E3 | **Phản hồi của khách** và **Đánh giá và độ lệch của bản đang phục vụ** | "Theo dõi được chất lượng sau khi đưa vào dùng, không chỉ lúc huấn luyện" |

**Không bấm** "Duyệt mô hình này" hay "Quay về bản này".

---

## F. Kiểm trên dữ liệu thật Santander (2 phút)

Cửa sổ NV, Marketing → **Gợi ý trên Santander**. Đây là trang tạm (ETL #60), gỡ sau demo.

**Bài toán:**
- Khách cá nhân thật của Santander, bộ dữ liệu công khai Kaggle 2016: 13,6 triệu dòng, 17 tháng.
- Với mỗi khách ở tháng t, đoán khách **mở thêm** sản phẩm nào trong 22 sản phẩm ở tháng t+1: tài khoản, thẻ tín dụng, ghi nợ tự động,
  trả lương, tiền gửi, quỹ, vay…
- Kiểm trên khách tháng 04/2016, so với thực tế tháng 05/2016. Mô hình chỉ học từ các tháng trước.

| # | Thấy | Nói |
|---|---|---|
| F1 | 4 ô số: **gợi ý đầu đúng 81,3%** (ngẫu nhiên 6,5%), MAP@3 **0,858**, 184.885 khách kiểm tra (5.644 khách thật sự mở thêm), mỗi khách chọn trong khoảng 20 sản phẩm | "Cùng kiến trúc với core banking, không viết lại mô hình" |
| F2 | Bảng **So với các cách khác**: kiểu Kaggle 82,1%; của nhóm 81,3%; gợi ý lại thứ từng giữ 70,8%; phổ biến nhất 45% | "Nói thẳng: **thua cách kiểu Kaggle 0,006 MAP@3**, có ý nghĩa thống kê. Đổi lại, mô hình cho **xác suất đã hiệu chỉnh**, thứ cần cho trang Chiến dịch vừa xem. Cách kiểu Kaggle chỉ trả lời 'nếu khách mua thì mua gì'" |
| F3 | **Nhắm khách cho chiến dịch**: top 1% khách mua thẻ tín dụng gấp **58 lần** ngẫu nhiên; trả lương gấp 60 lần | |
| F4 | **Mô hình dựa vào gì**: "Bỏ sản phẩm này từ bao lâu" đứng đầu, khoảng 42% | "Giới hạn trung thực: phần lớn lượt mua là **mở lại** sản phẩm cũ. Luật đơn giản 'gợi ý lại thứ từng giữ' đã đúng 71%" |
| F5 | **Từng sản phẩm**: vay cá nhân, vay mua nhà gắn "quá ít lượt" | "Vì vậy bài toán cho vay vẫn dùng dữ liệu core banking" |
| F6 | **Dữ liệu thật trong lake**: 17 tháng, 931 nghìn khách tháng cuối; mỗi tháng chỉ vài phần trăm khách mở thêm | "Đọc trực tiếp từ lake bằng quyền của tài khoản đang đăng nhập" |

**Nếu hỏi "cho xem gợi ý một khách Santander":** chưa có. Santander mới được đánh giá offline, chưa chấm và phục vụ từng khách. Phục vụ
khách hằng ngày là phần core banking ở mục B.

---

## G. Trợ lý AI (tuỳ chọn, 1–2 phút)

Cửa sổ NV, Khách hàng → **Trợ lý AI**. Mỗi câu mất 15–30 giây. Hỏi từng câu, vừa chờ vừa nói trợ lý đang tra gì.

| Câu | Kỳ vọng | Nói |
|---|---|---|
| Nên chào sản phẩm gì cho Khách 2, vì sao? | Thẻ vàng, đúng các lý do ở B7 | "Trợ lý đọc kết quả của hệ gợi ý, không tự nghĩ ra" |
| Vì sao không chào khoản vay cho Khách 2? | Vì khách đã có khoản vay | |

Mỗi tài khoản có hạn mức câu hỏi mỗi ngày: đừng hỏi thử quá nhiều trước giờ demo.

---

## Câu hỏi hay gặp

| Câu hỏi | Trả lời ngắn |
|---|---|
| 13,3% thấp, sao vẫn chào? | Mức nền chỉ vài phần trăm khách mở sản phẩm mỗi tháng. 13,3% là cao so với nền; nhân viên quyết định có chào hay không |
| Xác suất "đã hiệu chỉnh" là gì? | Sau khi mô hình chấm, mỗi sản phẩm có một hàm isotonic ánh xạ điểm thành tỉ lệ thật quan sát được. Nói 13% thì khoảng 13% khách như vậy nhận thật. Sai số hiệu chỉnh (ECE) trên Santander dưới 0,001 |
| Lý do lấy từ đâu, có phải AI bịa? | Không. Lý do tính từ dữ liệu của khách, so với phân phối của khách đã dùng sản phẩm. Giới tính, tuổi không bao giờ thành lý do; vùng chỉ xuất hiện ở dạng so sánh nhóm ("khách cùng vùng Prague dùng thẻ vàng gấp 2,4 lần"), không nói về cá nhân khách |
| Hit@1 0,79–0,81 có cao bất thường? | Không: mỗi khách có khoảng 4 (core banking) đến 20 (Santander) sản phẩm đủ điều kiện, ngẫu nhiên chỉ đạt 0,27 và 0,07 |
| Đo hiệu quả thật thế nào? | 10% khách là nhóm đối chứng không bao giờ được chào; so tỉ lệ mở sản phẩm giữa hai nhóm. A/B mô phỏng chỉ kiểm phương pháp, chưa phải đo người dùng thật |
| Mô hình cũ hơn dữ liệu thì sao? | Vòng tuần kiểm độ lệch dữ liệu và chất lượng; ứng viên mới chỉ thay khi người duyệt đồng ý; quay về bản cũ được |
| Vì sao không dùng LLM để gợi ý? | Cần xác suất hiệu chỉnh, lý do kiểm chứng được, chi phí thấp cho hàng nghìn khách mỗi tháng. LLM chỉ dùng ở trợ lý, đọc lại kết quả có sẵn |

## Dự phòng

| Triệu chứng | Làm |
|---|---|
| Trang khách quay lâu | Lần đầu Athena mất vài giây; chờ, hoặc mở trước ở bước chuẩn bị |
| "Khách này chưa có bản chấm" | Gõ sai mã; dùng 14624 hoặc 2 |
| Khách 14624 / 2 không còn thẻ gợi ý, hiện "Đã ghi…" | Đã có người bấm phản hồi: chuyển sang khách 14735 hoặc 14904 (Vanda K.) ở đầu danh sách Chiến dịch |
| Trang Santander báo "Chưa đọc được bảng thống kê" | Phần đánh giá vẫn hiện; bỏ qua F6 |
| Reco API lỗi | App vẫn đọc gợi ý từ bảng gold; trợ lý AI cũng vậy |
| Hết phiên đăng nhập | Đăng nhập lại (cần mã MFA) |
