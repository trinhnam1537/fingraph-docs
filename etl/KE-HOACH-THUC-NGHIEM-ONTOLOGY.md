# Kế hoạch thực nghiệm ontology cho phát hiện rủi ro và đánh giá ontology (12-29)

Hai việc còn lại quan trọng nhất của đồ án (phiếu giao nhiệm vụ: *phát hiện rủi ro* và *đánh giá chất lượng phát hiện*):

1. **Thực nghiệm** (2–3 ngày): ontology có giúp phát hiện rửa tiền tốt hơn hay không, đo bằng con số.
2. **Đánh giá ontology** (1 ngày): ontology có đúng và đủ hay không, theo các phương pháp chuẩn.

## 0. Chọn cách thực nghiệm: **cách a** (luật AML khai báo trong ontology, chạy trên đồ thị)

| | Cách a: kiểu hình trong ontology, chạy trên đồ thị | Cách b: agent ontology và agent text-to-SQL |
|---|---|---|
| Đo cái gì | Chất lượng **phát hiện** (precision, recall theo vụ, tài khoản, giao dịch) | Chất lượng **agent** trả lời câu điều tra |
| Khớp phiếu giao nhiệm vụ | Trực tiếp: "phát hiện rủi ro, đánh giá chất lượng phát hiện" | Gián tiếp |
| Mốc so sánh có sẵn | `gold.aml_detect` trên silver đã có số (AML-DETECT.md mục 4) | `agent/eval` + `agent/baseline.py` đã có |
| Đóng góp mới | Mới: luật thành tri thức khai báo, cùng thước đo với silver, thêm phần mở rộng qua quan hệ sở hữu | Phần lớn đã làm ở AI-AGENT.md (đánh giá 11-18, 11-19, 12-05) |
| Rủi ro | Cạnh `transfersTo` đang gộp theo cặp tài khoản trên cả kỳ (mục 1.2) | Bedrock chỉ Opus 4.6, chạy tuần tự, credential 12 giờ |

Chọn **a**. Nếu còn thời gian, lấy một phần của **b** (khoảng 10 câu điều tra AML chạy trên kết quả của a) để có thêm số đo truy vết, nhưng không bắt buộc.

## 1. Hiện trạng (đã kiểm ngày 12-29)

### 1.1 Đã có

- **4 luật trên silver** (`transforms/gold/aml_detect.py`): FAN_OUT, FAN_IN, CYCLE (2–3 bước), SCATTER_GATHER. Cửa sổ 3 ngày, ngưỡng `FAN_MIN = 5`, `SG_MIN = 3`, `HUB_MAX = 50`.
  - Lần chạy 23-12: 383 giây, 23,9 triệu giao dịch.
  - Luật bất kỳ: precision 0,002, recall 0,58 theo giao dịch; bắt được 63–89% số vụ theo kiểu hình.
- **Ontology** (`ontology/fingraph.ttl`): 55 khai báo `owl:Class`, 33 thuộc tính, `fin:Typology` với 8 kiểu hình SKOS (`fin:FanOut`, `fin:Cycle`...).
  - Các quan hệ: `fin:LaunderingAttempt`, `fin:involvedIn`, `fin:hasTypology`, `fin:isHeldBy` (tài khoản → chủ), `fin:isDirectlyOwnedBy` (OpenSanctions, có tỉ lệ sở hữu), `fin:SanctionedEntity`.
- **Đồ thị** (`track_a_onto`): 3,4 triệu node, 8,5 triệu cạnh. Có 3.747.741 cạnh `fin:transfersTo` và 2.087.786 cạnh `fin:isHeldBy`.
  - Neptune chỉ chứa **vùng điều tra AML** (khoảng 972 nghìn node), không chứa toàn bộ đồ thị.
- **Câu hỏi năng lực**: `ontology/competency_questions.yml`, 20 câu, kết quả 12-12 đạt **17/20** (`etl/cq-coverage.md`).
  - Script `scripts/cq_coverage.py` **không còn trên main**, chỉ nằm ở commit `22a5051` / `65ea04d`; cần khôi phục.
- **Reasoner**: HermiT qua `owlready2` chạy trong pytest (`test_reasoner_tbox_nhat_quan`), báo nhất quán.
- **FIBO**: `ontology/alignment/fibo.ttl` có **15 tiên đề căn chỉnh** (14 lớp, 1 thuộc tính), chỉ dùng `skos:closeMatch` / `skos:broadMatch`.
- **OOPS!**: chưa chạy lần nào.

### 1.2 Điểm phải xử lý trước khi so sánh

Cạnh `fin:transfersTo` **gộp theo cặp tài khoản trên cả kỳ**: mỗi cạnh có `valid_from = first_date` và trọng số `n_txn`, nhưng **chưa ghi `last_date`** (`transforms/onto/mappings/aml.yml`, mapping `transfers`).

Hệ quả: luật trên đồ thị không có cửa sổ 3 ngày như bản silver. Cách xử lý:
- Thêm `valid_to: last_date` vào mapping, để mỗi cạnh có khoảng hoạt động.
- Coi cạnh "hoạt động trong cửa sổ" khi khoảng hoạt động giao với cửa sổ.
- Đây là xấp xỉ: một cặp giao dịch ngày 3 và ngày 12 vẫn được coi là hoạt động ở ngày 7. Báo cáo ghi rõ điều này và đo luôn ảnh hưởng của nó (mục 2.4).

## 2. Thực nghiệm (cách a), 2–3 ngày

### 2.1 Ngày 1, buổi sáng: khai báo luật trong ontology

Mục tiêu: ngưỡng và cấu trúc luật là **tri thức khai báo**, đọc được và kiểm được, không viết cứng trong code Spark.

- **TBox** (`ontology/fingraph.ttl`):
  - Lớp `fin:DetectionRule`, quan hệ `fin:detects` (DetectionRule → Typology).
  - Thuộc tính tham số: `fin:windowDays`, `fin:minCounterparties`, `fin:minIntermediaries`, `fin:hubMaxDegree`, `fin:maxHops`.
  - `fin:patternQuery`: mẫu SPARQL mô tả luật, để người đọc hiểu và để chạy được trên đồ thị mẫu nhỏ bằng rdflib.
- **4 cá thể luật**:

  | Cá thể | `fin:detects` | Tham số | Ghi chú |
  |---|---|---|---|
  | `fin:RuleFanOut` | `fin:FanOut` | | |
  | `fin:RuleFanIn` | `fin:FanIn` | | |
  | `fin:RuleCycle` | `fin:Cycle` | `fin:maxHops 3` | |
  | `fin:RuleScatterGather` | `fin:ScatterGather` | | `skos:broadMatch fin:Bipartite` |

- **SHACL** (`ontology/shapes/`): mỗi luật có đúng một `fin:detects`, tham số là số nguyên dương.
- **Test**:
  - pytest: HermiT vẫn báo nhất quán, SHACL đạt.
  - Mẫu SPARQL của từng luật chạy trên đồ thị mẫu (fixture) ra đúng cảnh báo mong đợi.
- `tbox.json` (đã sinh từ TTL) mang tham số sang Spark.

### 2.2 Ngày 1, buổi chiều: dựng lại phần AML của đồ thị

- Thêm `valid_to: last_date` vào mapping `transfers` (`aml.yml`), rồi sinh lại `mappings.json`.
- Chạy lại job dựng đồ thị cho nguồn AML, rồi `scripts/onto_acceptance.py`. Nghiệm thu O6–O9 phải vẫn đạt.
- Ghi lần chạy và chi phí vào `ha-tang/SETUP-LOG.md`.

### 2.3 Ngày 2: chạy luật trên đồ thị

- **Job mới** `transforms/gold/aml_detect_graph.py`:
  - Đọc **định nghĩa luật từ TBox**: luật nào, phát hiện kiểu hình nào, ngưỡng bao nhiêu.
  - Chạy mẫu trên `track_a_onto.triple` (`fin:transfersTo` giữa các node `fin:Account`).
  - Loại hub và gộp cảnh báo y như bản silver, để phần khác nhau chỉ còn là *dữ liệu đồ thị* so với *dữ liệu silver*.
- **Bảng ra**: `track_a_gold.aml_graph_alert`. Mỗi cảnh báo giữ `uid` của node và `triple_id` của cạnh, để truy ngược tới đúng cạnh trên đồ thị (thước đo truy vết).
- **Vì sao chạy bằng Spark trên bảng triple mà không chạy trên Neptune**:
  - Neptune chỉ có vùng điều tra và máy db.t4g.medium; quét toàn bộ 3,7 triệu cạnh trên đó không khả thi.
  - Neptune dùng để **kiểm tương đương**: cùng mẫu viết bằng openCypher, chạy trên vùng điều tra, phải ra cùng tập cảnh báo với Spark trên vùng đó. Neptune cũng dùng để mở một vụ khi demo.
- **Phần chỉ cần sửa tham số trên đồ thị**: CYCLE dài 4 bước (`fin:maxHops 4`). Bản silver phải viết thêm một phép nối; trên đồ thị chỉ đổi tham số. Báo số vụ CYCLE bắt thêm được.

### 2.4 Ngày 2, buổi chiều: đánh giá cùng thước đo

Script đánh giá dùng chung cho cả hai bản, nhãn IBM chỉ dùng để chấm:

| Mức | Precision / recall | Vì sao cần |
|---|---|---|
| **Vụ** (theo kiểu hình) | Recall: vụ có ít nhất một tài khoản trong cảnh báo | Thước đo điều tra viên quan tâm |
| **Tài khoản** | Tài khoản trong cảnh báo so với tài khoản dính vụ | Công bằng nhất, vì đồ thị gộp cạnh theo cặp tài khoản |
| **Giao dịch** | Giao dịch của cặp tài khoản trong cửa sổ (chỉ nối lại silver để chấm) | Để đặt cạnh bảng có sẵn ở AML-DETECT.md |

- **Bảng so sánh**: luật × mức × (silver, đồ thị). Ghi kèm thời gian chạy, chi phí Glue, số dòng code mỗi luật.
- **Đo ảnh hưởng của xấp xỉ khoảng hoạt động**: chạy bản silver ở chế độ "cửa sổ = cả kỳ". Nếu số của nó gần với bản đồ thị, phần chênh với silver gốc là do độ phân giải thời gian chứ không do đồ thị.

### 2.5 Ngày 3: phần mở rộng dựa trên quan hệ trong ontology

1. **Mở rộng qua chủ sở hữu**: tài khoản trong cảnh báo → `fin:isHeldBy` → chủ (`fin:Party`) → các tài khoản khác của cùng chủ, kể cả ở ngân hàng khác.
   - Đo: bắt thêm bao nhiêu vụ / tài khoản rửa tiền thật, và precision của phần mở rộng.
   - Cách viết đúng: silver làm được việc này nhưng phải viết phép nối riêng cho từng nguồn. Trên đồ thị, đây là **một quan hệ chung giữa các nguồn**, viết một lần và truy vết được.
2. **Chuỗi sở hữu tới đối tượng cấm vận** (OpenSanctions, dữ liệu thật):
   - Tìm các thực thể bị đối tượng cấm vận sở hữu **trực tiếp hoặc gián tiếp** (tối đa 3 bước `fin:isDirectlyOwnedBy`, tính tỉ lệ sở hữu cộng dồn) mà bản thân không có trong danh sách. Cách này giống quy tắc 50% của OFAC.
   - Đo số thực thể như vậy, phân bố theo số bước, và nêu 2–3 ví dụ kèm đường đi.
   - Đây là truy vấn đường đi nhiều bước, chỗ đồ thị mạnh nhất.
3. **Khớp tên với danh sách cấm vận**: dùng hàng đợi `same_as_review` đã có.
   - Phải nói thẳng: tên chủ tài khoản trong IBM AML là tên tổng hợp ("Corporation #1"), nên **gần như chắc chắn không có khớp thật**.
   - Phần này chỉ trình bày cơ chế và đường truy vết, **không đưa precision / recall**.
4. **Demo**: một truy vấn openCypher trên Neptune, mở một vụ CYCLE từ cảnh báo tới chủ sở hữu.

### 2.6 Ngày 3, buổi chiều: viết kết quả

- Mục mới trong `etl/AML-DETECT.md` (hoặc file riêng `etl/AML-ONTOLOGY-EXPERIMENT.md`), gồm:
  - bảng so sánh, phân tích 5 cảnh báo sai điển hình, giới hạn;
  - con số chính đưa vào `BAO-CAO-KY-THUAT.md`.
- Ghi tham số cùng mọi con số.

## 3. Đánh giá ontology, 1 ngày

| # | Việc | Cách làm | Kết quả đưa vào báo cáo |
|---|---|---|---|
| E1 | **Phủ 20 câu hỏi năng lực** | Khôi phục `scripts/cq_coverage.py` từ commit `22a5051`, chạy lại trên TBox mới và đồ thị đã dựng lại. Ghi thêm cột "trả lời **đúng**" cho các câu đã có đáp án trong `agent/eval/questions.yml`. Ba câu thiếu dữ liệu (CQ3 `frequentlyFollowedBy`, CQ7 `spendsAt`, CQ11 `Dataset` / `derivedFrom`): đóng CQ11 nếu kịp (lineage đã có ở app), hai câu còn lại ghi lý do. | Bảng 20 câu: trả lời được / bằng TBox / thiếu dữ liệu / đúng |
| E2 | **Reasoner** | HermiT (`owlready2`): kiểm nhất quán, số lớp không thoả mãn (phải là 0), phân loại (số quan hệ lớp cha–con suy ra thêm), thời gian chạy. Chạy thêm trên TBox cộng một mẫu ABox (một vụ AML cùng chủ sở hữu, vài nghìn cá thể) để bắt vi phạm domain / range. `pyshacl` trên cùng mẫu: số vi phạm theo shape. | Bảng: nhất quán, 0 lớp không thoả mãn, số tiên đề suy ra, thời gian, vi phạm SHACL |
| E3 | **OOPS!** | Gửi `fingraph.ttl` lên API REST của OOPS! (`oops.linkeddata.es`). Repo ETL public, TTL không có dữ liệu cá nhân. Sửa các pitfall *critical* / *important*, rồi chạy lại. Pitfall cố ý giữ lại (ví dụ thiếu quan hệ ngược) phải ghi lý do. Nếu dịch vụ không hoạt động: tự rà theo danh mục pitfall P01–P41. | Bảng pitfall theo mức, trước và sau khi sửa |
| E4 | **Căn chỉnh FIBO** | Kiểm 15 IRI trong `fibo.ttl` **có tồn tại** trong bản FIBO production (script tải FIBO và đối chiếu). Đo tỉ lệ lớp chính được căn chỉnh và loại khớp (close / broad). Tìm tương ứng FIBO cho các lớp AML (`Typology`, `LaunderingAttempt`, `SanctionedEntity`, `DetectionRule`) và `isHeldBy`; lớp nào không có tương ứng thì ghi rõ. | Bảng căn chỉnh: số lớp, % lớp, loại khớp, IRI hợp lệ |
| E5 | Chỉ số cấu trúc (nếu kịp) | Script `rdflib`: số lớp, số thuộc tính, độ sâu cây lớp, độ phong phú thuộc tính và quan hệ (OntoMetrics) | Một bảng ngắn |

## 4. Thứ tự và sản phẩm

| Ngày | Việc | PR / sản phẩm |
|---|---|---|
| 1 | 2.1 TBox luật + SHACL + test; 2.2 mapping `valid_to`, dựng lại đồ thị AML, nghiệm thu | ETL: TBox + mapping + test; SETUP-LOG |
| 2 | 2.3 job `aml_detect_graph`; 2.4 đánh giá, bảng so sánh | ETL: job + script đánh giá + test; bảng `track_a_gold.aml_graph_*` |
| 3 | 2.5 mở rộng (sở hữu, chuỗi cấm vận, Neptune); 2.6 viết kết quả | ETL: phần mở rộng; docs: kết quả thực nghiệm |
| 4 | E1–E5 đánh giá ontology | ETL: `cq_coverage.py`, script OOPS! / FIBO / metrics; docs: `etl/cq-coverage.md` mới, mục đánh giá ontology |

Mỗi PR phải có CI xanh trước khi merge. Mỗi lần chạy trên AWS ghi vào SETUP-LOG.

## 5. Rủi ro và cách đỡ

| Rủi ro | Đỡ |
|---|---|
| Dựng lại đồ thị lâu hoặc tốn | Chỉ dựng lại nguồn AML. Nghiệm thu bằng `onto_acceptance.py` trước khi chạy luật |
| Phép nối 2–3 bước trên 3,7 triệu cạnh hết bộ nhớ | Giữ `HUB_MAX` như silver. Tăng worker; giảm `WINDOW_DAYS` thì phải ghi lại |
| Xấp xỉ khoảng hoạt động làm tăng báo nhầm | Đo riêng (mục 2.4). Nếu chênh lớn, thêm cạnh theo ngày cho riêng AML (bảng riêng, không đẩy lên Neptune) |
| OOPS! không hoạt động | Rà tay theo danh mục pitfall, ghi rõ là rà tay |
| Kết quả đồ thị kém hơn silver | Vẫn là kết quả. Phân tích vì sao (độ phân giải thời gian) và nêu phần đồ thị làm được mà silver làm khó (sở hữu, chuỗi cấm vận, CYCLE dài) |
