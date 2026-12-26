# Đồ án tốt nghiệp: khung LaTeX theo mẫu SoICT, rồi viết lần lượt từng chương

## Context

Báo cáo môn Hệ gợi ý đã xong. Việc tiếp theo là quyển ĐATN, hạn 27/12/2026. Đề tài lấy theo phiếu giao nhiệm vụ: *Xây dựng nền tảng phân tích dữ liệu ngân hàng trên kiến trúc Cloud Data Lakehouse kết hợp tầng ngữ nghĩa dữ liệu để đánh giá phát hiện rủi ro*.

Bạn yêu cầu quyển đồ án tập trung vào ba trục:
1. **Data lakehouse trên AWS.** Phần này phải viết rõ hơn những gì đang có trong tài liệu.
2. **Ontology / knowledge graph (KG).**
3. **AI agent.**

Phát hiện rủi ro gồm gian lận thẻ realtime, rửa tiền theo kiểu hình đồ thị và sàng lọc cấm vận. Đây là bài toán đầu cuối để đánh giá ba trục trên. Hệ gợi ý chỉ chiếm **một mục ngắn, 2–3 trang**, trình bày như một ứng dụng của ontology.

Trình bày theo mẫu `D:\download\ChuNamKhanh_20225018_final.pdf`, tức mẫu ĐATN SoICT. Bìa như sau: GVHD **để trống, điền sau**; chương trình đào tạo và khoa đều là **Khoa học máy tính**; trường là Công nghệ Thông tin và Truyền thông.

## Vị trí, nhánh, quy trình

- Repo `fingraph-docs`. Một session khác đang dùng checkout chung (có worktree `docs/aml-detect`), nên tạo worktree riêng: `git worktree add ../fingraph-docs-thesis -b docs/thesis-latex origin/main`. Push bằng refspec tường minh.
- Thư mục mới: `latex/do-an-tot-nghiep/`. Dự án tự chứa đủ file để có thể zip lên Overleaf.
- Lấy `build.ps1` và cấu hình biber/biblatex từ `latex/bao-cao-he-goi-y` (nhánh `docs/latex-init`, chưa merge vào main), sửa lại cho dự án mới.
- Sau mỗi chương: chạy build tới khi 0 cảnh báo, xem lại các trang PDF, cập nhật `PLAN.md`, rồi commit và push.
- Dùng quy trình review như báo cáo môn: tạo `REVIEW.md` để session reviewer ghi; tôi theo dõi file đó và sửa theo, và không commit file đó.
- Chỉ dùng số liệu có trong tài liệu hoặc báo cáo nguồn. Ghi rõ mức tin cậy của bằng chứng theo mã E1–E8 trong `BAO-CAO-KY-THUAT.md` §3b, ví dụ precision/recall 0,97 / 1,00 của rule gian lận chỉ là kiểm khung backtest.

## Trình bày (`soict.sty`, tách riêng `hust.sty` của báo cáo môn)

Các điểm theo mẫu:
- Khổ A4, chữ 13pt Times New Roman, giãn dòng khoảng 1,3, lề trái 3 cm, lề phải 2 cm.
- Header trái ghi "CHƯƠNG n. TÊN CHƯƠNG" có gạch dưới; số trang ở chân trang, phía ngoài.
- Tiêu đề chương "CHƯƠNG 1. GIỚI THIỆU ĐỀ TÀI": in hoa, đậm, căn giữa.
- Chú thích **bảng đặt trên bảng**, đánh số "Bảng 2.1." in đậm; chú thích hình đặt dưới hình.
- Bảng đặc tả use case hai cột: Tên use case, Tác nhân chính, Tác nhân phụ, Tiền điều kiện, Hậu điều kiện, Luồng sự kiện chính, Luồng phát sinh.

Thứ tự phần đầu, như mẫu:
1. Bìa 1.
2. Bìa 2, có dòng "(Ký và ghi rõ họ tên)" cho GVHD.
3. Lời cảm ơn (bạn tự viết).
4. Tóm tắt nội dung đồ án, cuối có "Sinh viên thực hiện".
5. Mục lục, danh mục hình, danh mục bảng.
6. Danh mục thuật ngữ và từ viết tắt: bảng ba cột Viết tắt / Tiếng Anh / Tiếng Việt.

Cuối quyển: các phụ lục rồi tài liệu tham khảo. Đề mục đều bằng tiếng Việt; mẫu để sót "CONTENTS / LIST OF FIGURES" bằng tiếng Anh, mình không lặp lại lỗi đó.

## Khung nội dung và nguồn

| Chương | Mục chính | Nguồn (`fingraph-docs/…`) |
|---|---|---|
| 1. Giới thiệu đề tài | 1.1 Đặt vấn đề: dữ liệu ngân hàng phân tán nhiều nguồn và thiếu ngữ nghĩa; rủi ro gian lận, AML, cấm vận cần nối dữ liệu xuyên nguồn; LLM không có căn cứ thì không dùng được. 1.2 Mục tiêu và phạm vi, ánh xạ từng mục của phiếu giao nhiệm vụ. 1.3 Định hướng giải pháp: ba trục cùng bài toán rủi ro. 1.4 Đóng góp. 1.5 Bố cục | phiếu, `etl/BAO-CAO-KY-THUAT.md`, `etl/SAN-PHAM-CUOI.md` |
| 2. Khảo sát và phân tích yêu cầu | 2.1 Khảo sát: data warehouse, data lake, lakehouse; so sánh với giải pháp tương tự (bảng so sánh như Bảng 2.1 của mẫu). 2.2 Nguồn dữ liệu: khoảng 10 nguồn (Berka, corebank simulator, IBM AML, OpenSanctions, Santander, MBD, Bank Marketing, luồng thẻ…), mỗi nguồn ghi quy mô và kiểu nạp. 2.3 Tác nhân: data engineer, analyst/BA, RM, điều tra viên AML, quản trị dữ liệu, khách hàng. 2.4 Use case tổng quát (sơ đồ TikZ), phân rã theo nền tảng dữ liệu / KG / agent / phát hiện rủi ro, đặc tả 5–6 use case quan trọng. 2.5 Yêu cầu chức năng. 2.6 Yêu cầu phi chức năng: bảo mật và phân quyền theo persona, tái lập, chi phí, độ trễ | `etl/SOURCING-ARCHITECTURE.md`, `etl/ARCHITECTURE-ROLES.md`, `etl/SAN-PHAM-CUOI.md` §2, `etl/AI-AGENT.md` §1 |
| 3. Nền tảng lý thuyết và công nghệ | 3.1 Lakehouse, kiến trúc medallion, Apache Iceberg (snapshot, time travel, tiến hoá schema, bảo trì), CDC, SCD2. 3.2 Dịch vụ AWS dùng trong hệ thống: S3, Glue, Athena, Lake Formation, Lambda, DynamoDB, EC2, Neptune, IAM/KMS, CloudWatch. 3.3 Streaming: Kafka/Redpanda, ClickHouse, Grafana. 3.4 Ontology và KG: RDF, RDFS/OWL 2, logic mô tả, OWA và SHACL, SKOS, TBox/ABox, thời gian kép, suy diễn, hợp nhất thực thể. 3.5 Agent LLM: vòng tool-use kiểu ReAct, grounding, MCP. 3.6 IaC bằng Terraform, CI/CD bằng GitHub Actions | `etl/KG-ONTOLOGY-THEORY.md`, `etl/NEPTUNE.md` §1, `etl/SILVER-ARCHITECTURE.md`, `ha-tang/STREAMING.md` |
| 4. Thiết kế, triển khai và đánh giá hệ thống (chương dài nhất; lakehouse viết kỹ) | 4.1 Kiến trúc tổng thể: batch và streaming, các tầng ingest / storage / processing / serving (TikZ). 4.2 **Hạ tầng AWS**: VPC, subnet, endpoint, máy nguồn; IAM và persona; Lake Formation che cột, lọc dòng; KMS, Secrets; mô-đun Terraform (`network, lakehouse, catalog, sourcing, silver, transforms, governance, kafka, neptune, ops, orchestrator, portal, recsys_api…`); hai môi trường dev/prd; CI/CD. 4.3 **Tầng sourcing**: orchestrator Lambda, `job_config`/`job_log` trên DynamoDB, Glue Python Shell và Spark, hai chế độ CDC, manifest, lập lịch. 4.4 **Tầng silver**: Glue job, writer SCD2 / SCD4a / simple, DDL và tiến hoá schema, khử trùng lặp, chất lượng dữ liệu; 10 database, 36 bảng. 4.5 **Tầng gold**: bảng fact/dim, `transforms`, bảo trì Iceberg. 4.6 **Tầng ontology**: TBox, mapping, `load_schema → build_graph → derive → export_neptune`, lưu KG trong Iceberg, Neptune theo phiên. 4.7 **AI agent**: kiến trúc, tool, semantic catalog, tầng chỉ số, agent khách hàng, triển khai CLI/MCP/Lambda. 4.8 **Phát hiện rủi ro**: realtime Redpanda → ClickHouse → Grafana; AML theo kiểu hình đồ thị (`gold.aml_detect`); sàng lọc cấm vận. 4.9 Ứng dụng: portal, app nhân viên, màn hình điều tra cảnh báo, dashboard. 4.10 Kiểm thử. 4.11 Hiệu năng và so sánh công nghệ: độ trễ, thông lượng, thời gian truy vấn, chi phí | `etl/SOURCING-ARCHITECTURE.md`, `etl/SILVER-ARCHITECTURE.md`, `etl/TRANSFORMS.md`, `etl/iceberg-maintenance.md`, `ha-tang/iam-setup.md`, `ha-tang/SETUP-LOG.md`, `etl/ONTOLOGY.md`, `etl/NEPTUNE.md`, `etl/AI-AGENT.md` §2–12, `ha-tang/REALTIME-FRAUD.md`, `etl/AML-DETECT.md`, `etl/KIEM-THU-APP.md`, `etl/PERF.md`, `BAO-CAO-KY-THUAT.md` §7; mã `terraform/modules/*` (repo hạ tầng) |
| 5. Các giải pháp và đóng góp nổi bật (mỗi mục chia Vấn đề / Giải pháp / Kết quả) | 5.1 Lakehouse đa nguồn cấu hình hoá, chạy lại không trùng dữ liệu (CDC, SCD2, bản ghi hiện hành, bảo trì Iceberg có kiểm số dòng). 5.2 Phân quyền nhiều tầng bằng persona và Lake Formation: lockdown đạt 9/9 mục kiểm, agent khách hàng rò 0 dòng. 5.3 KG trong Iceberg: uid tất định, thời gian kép, bao đóng tính sẵn; nghiệm thu O1–O10; trả lời được 17/20 câu hỏi năng lực (CQ). 5.4 Agent có căn cứ trên ontology: đạt 90% so với 68% của đối chứng, +22 điểm phần trăm, CI [+8; +38], McNemar p = 0,015; từ chối đúng 92% so với 50%. 5.5 Phát hiện rủi ro: backtest đúng thời điểm (bằng chứng E5), luật AML theo kiểu hình, cấm vận qua hàng đợi duyệt. 5.6 Ứng dụng ontology cho hệ gợi ý: luật SHACL khớp 100%, lý do gợi ý (2–3 trang, rút từ báo cáo môn) | `etl/onto-acceptance.md`, `etl/cq-coverage.md`, `bao-cao/agent/eval/results/aggregate*.md`, `etl/AI-AGENT.md` §9.6, `BAO-CAO-KY-THUAT.md` §3b, §5, `etl/AML-DETECT.md`, `SETUP-LOG` (lockdown 11-18) |
| 6. Kết luận và hướng phát triển | Kết luận theo ba trục. Hạn chế: dữ liệu mô phỏng hoặc tổng hợp (IBM AML chiếm 84,8% số node); agent mới chạy 1 lượt; bộ câu do tác giả viết; rule gian lận đo trên gian lận mô phỏng. Hướng phát triển | `BAO-CAO-KY-THUAT.md` §8, `etl/AI-AGENT.md` §13 |
| Phụ lục | A. Triển khai và chạy lại (Terraform, runbook). B. Danh mục bảng lakehouse, topic Kafka, endpoint. C. Bộ câu hỏi đánh giá agent | `ha-tang/RUNBOOK-KHOI-DONG.md`, `etl/SAN-PHAM-CUOI.md` §5, `agent/eval/questions.yml` |

**Đối chiếu phiếu giao nhiệm vụ:** bảng fact/dim nằm ở 4.5; dashboard tuân thủ và màn hình điều tra cảnh báo ở 4.8–4.9; độ trễ, thông lượng, thời gian truy vấn ở 4.11; so sánh công nghệ ở 2.1 và 4.11; chất lượng phát hiện rủi ro ở 5.5. Mục nào chưa có trong mã hoặc tài liệu thì ghi `\todo` và báo bạn, không tự bịa.

**Hình:**
- Vẽ bằng TikZ: kiến trúc tổng thể, sơ đồ hạ tầng AWS, luồng medallion, pipeline ontology, vòng lặp agent, use case tổng quát.
- Ảnh chụp do bạn cung cấp: Grafana, màn hình điều tra AML, app.

## Thứ tự viết (hạn 27/12)

| Ngày | Việc |
|---|---|
| 19/12 | Dựng khung: `soict.sty`, bìa, phần đầu, khung 6 chương có `\section` kèm ghi chú nguồn, `PLAN.md`, `refs.bib` ban đầu; build sạch rồi push |
| 19–21/12 | Chương 4, phần lakehouse viết kỹ, sau đó ontology, agent, rủi ro |
| 21–22/12 | Chương 2 và chương 3 |
| 22–23/12 | Chương 5 |
| 23–24/12 | Chương 1, chương 6, phụ lục, tóm tắt |
| 24–26/12 | Sửa theo review, ảnh chụp, bỏ `\nhap`, bản chốt |

## Kiểm tra

- `.\build.ps1` trong `latex/do-an-tot-nghiep` cho ra `build/main.pdf`: 0 overfull, không còn tham chiếu hay trích dẫn chưa định nghĩa, biber không báo WARN.
- So bìa, phần đầu, header, chú thích bảng/hình với mẫu ChuNamKhanh: xem ảnh trang PDF.
- Mỗi con số trong chương đối chiếu với file nguồn ghi trong comment `% Nguồn:` ở đầu mục.
- `git status` sạch (trừ `REVIEW.md`); không commit `build/`.

## Tiến độ

| Ngày | Việc | Trạng thái |
|---|---|---|
| 19/12 | Khung: soict.sty, bìa, phần đầu, khung 6 chương, phụ lục, refs.bib | xong |
| 19/12 | Chương 4 đủ 12 mục (4.1–4.12), build 0 cảnh báo | xong |
| 19/12 | Chương 2: khảo sát, 12 nhóm nguồn, use case (hình + 6 đặc tả), yêu cầu | xong |
| 19/12 | Chương 3: lakehouse/Iceberg, AWS, luồng, ontology/KG, agent, IaC | xong |
| 19/12 | Chương 5: 6 giải pháp, mức bằng chứng, mục gợi ý (ontology) | xong (AML chờ số đo) |
| 19/12 | Chương 1 (bảng đối chiếu phiếu), chương 6; thêm 4.2.5 giám sát và cảnh báo (phiếu nội dung 3) | xong |
| 19/12 | Phụ lục A (triển khai), B (35 bảng silver, 2 topic, endpoint), C (61 + 7 câu hỏi agent); tóm tắt | xong |
| 26/12 | Cập nhật theo app mới (một app, Workspace, Giám sát 7 tab, SQL ghi, backfill; bỏ chế độ khách và trang Santander); luồng staging; kết quả AML 23/12; 6 ảnh chụp app; test 909 tại 597fa5c; UC5 vận hành | xong |

### `\todo` còn mở cần tác giả cung cấp hoặc chạy

- Độ trễ Kafka → ClickHouse (`stream-latency.ps1` hoặc hàng "Độ trễ luồng" trên Grafana, cần bật streaming) cho 4.11.
- (Tuỳ chọn) bảng chi phí tháng 12 theo nhóm dịch vụ; hiện chỉ có tổng 62,88 USD và dự báo 77,97 USD (26/12).
- Số dòng bảng AML / Santander (4.4); đối chiếu tên bảng gold với Glue catalog (21 bảng) (4.5).
- Lời cảm ơn, tên GVHD (phiếu ghi: Lê Đức Trung), kiểm email sinh viên.
- Lý do không dùng Superset, Databricks (1.2).
- (Tuỳ chọn) chạy thêm 2 lượt agent cho cả hai cấu hình để có CI qua lượt (5.4).
- Ảnh tổng quan tuân thủ: cột "Số cảnh báo" (181.235) khác tổng của `aml_alert` (196.493 theo AML-DETECT.md); cần xác nhận vì sao.
