# Chạy thử trọn luồng data-platform (27-12-2026)

Lần chạy thử này dựng lại đúng điều kiện của máy chủ trên máy cá nhân, gồm 3 phần:
- **Mã:** app release `45c77d2`, đúng bản máy chủ đang chạy.
- **Quyền:** role `data-engineer` cùng session policy của app (`DE_ROLE_ARN`). Phần số liệu vận hành dùng role `ops-viewer`, phần nhân viên dùng role `analyst`.
- **Cấu hình:** biến môi trường lấy từ container trên máy chủ.

Tài khoản demo thuộc nhóm Cognito `data-platform`, trạng thái CONFIRMED.

Luồng đi theo kịch bản demo, gồm mục 2 (phân quyền), mục 6 (Giám sát) và Workspace:
- trang Dữ liệu (danh mục, SQL, chi tiết bảng, lineage);
- Báo cáo;
- 7 tab Giám sát;
- Workspace (job 3 tầng, log, YAML, checkpoint, kiểm cấu hình, kế hoạch backfill);
- Streaming;
- Vòng đời mô hình;
- Truy cập AWS / Console.

Không chạy job thật, không duyệt mô hình, không đổi checkpoint.

Có 3 lời gọi không chạy được trên máy cá nhân: Kiểm cấu hình, trạng thái streaming, tạo link Console. Lý do là TerraformAdmin không có `sts:SetSourceIdentity`. Ba lời gọi này được kiểm riêng bằng đúng session policy và đều chạy (xem mục 2).

## 1. Đạt

| Phần | Kết quả |
|---|---|
| Danh mục | 18 database (có `ops`, `sandbox`, `track_a_bronze`) |
| SQL | 6/6 câu chạy: đọc cột PII, `ops.job_run`, `ops.table_health`, `reco_topk`, `$snapshots` |
| Chi tiết bảng | 5/5 bảng có schema, grant Lake Formation, snapshot. `silver_corebank.trans` chỉ ra job ghi |
| Lineage, Báo cáo | Đạt; đọc được báo cáo trong image và trên S3 |
| Giám sát | 7/7 tab. Tổng quan thấy 2 máy (Kafka, portal), 4 cảnh báo CloudWatch, Reco API sống, chi phí tháng 64,7 / 80 USD |
| Workspace | Job nguồn, silver, transform đều mở được; log Glue của `xfm.gold.aml_detect` có (11 dòng output, 300 dòng error); kế hoạch backfill được |
| Streaming | Trạng thái máy Kafka đọc qua SSM: cờ bật, các unit `cards-stream`, `stream-iceberg`, `kafka-sink.timer` đang chạy |
| Console | Tạo được link đăng nhập Console |
| Step Functions trên Console | **Đạt sau PR hạ tầng #64** (session khác, 27-12). Lúc bắt đầu kiểm, phiên Console bị từ chối `DescribeStateMachineForExecution`, `ListMapRuns`, `ListTagsForResource`, `ListStateMachineVersions`, `ListStateMachineAliases`: trang chi tiết lần chạy báo không có quyền. Role cũ chỉ có 6 action `states:*`, nay là `states:*` |

## 2. Còn lỗi

### 2.1 Quyền khi mở AWS Console từ app

Quyền thật của phiên Console là **phần giao** giữa role `data-engineer` và `console_policy` (`apps/web/workspace.py`). Một bên thiếu là trang Console đó báo AccessDenied.

| Trang Console | Bị từ chối | Bên chặn | Hậu quả |
|---|---|---|---|
| CloudWatch → Alarms, Dashboards | `cloudwatch:DescribeAlarms`, `ListDashboards` | role | Link cảnh báo trên Giám sát mở ra trang lỗi |
| Logs của vòng gợi ý tuần (ECS) | `logs:FilterLogEvents` trên `/ecs/fingraph-dev-recsys-weekly` | role | Không xem được log train / chấm điểm hằng tuần |
| ECS (task của vòng gợi ý tuần, Step Functions gọi) | `ecs:ListClusters`, `ListTasks`, `DescribeTasks`, `ListTaskDefinitions` | role **và** console_policy | Từ execution `recsys-weekly` bấm sang task ECS thì lỗi |
| EventBridge Scheduler / Rules | `scheduler:ListSchedules`, `events:ListRules` | role (Scheduler); role + policy (Rules) | Không xem được lịch job |
| Lambda trigger: tab cấu hình, quyền, tag | `GetFunctionConfiguration`, `GetPolicy`, `ListTags`, `ListEventSourceMappings` | role (GetFunctionConfiguration, GetPolicy bị chặn cả hai bên) | Trang Lambda mở được nhưng các tab trống / lỗi |
| DynamoDB job-config / job-log: tab Backups, TTL, Tags | `DescribeContinuousBackups`, `DescribeTimeToLive`, `ListTagsOfResource` | role | Xem item được; tab "Additional settings" báo lỗi |
| EC2 → trạng thái máy | `ec2:DescribeInstanceStatus` | role | Cột Status check trống |
| S3 → danh sách bucket | `s3:ListAllMyBuckets`, `s3:GetBucketLocation` | console_policy | Role đã có sau #64, nhưng session policy chưa nên trang S3 vẫn trống |

Sửa:
- **Repo hạ tầng** (role `persona-access`): thêm các action ở cột "role", giới hạn trong tài nguyên `fingraph-dev-*`.
- **Repo ETL** (`console_policy`): thêm `ecs:List*`, `ecs:Describe*`, `events:List*`, `events:Describe*`, `lambda:GetFunctionConfiguration`, `lambda:GetPolicy`, `s3:ListAllMyBuckets`, `s3:GetBucketLocation`.

### 2.2 Lỗi app

| # | Lỗi | Bằng chứng | Sửa |
|---|---|---|---|
| 1 | **"Kiểm cấu hình" với job silver luôn thất bại, nhưng giao diện báo thành công** | Lambda trigger trả `{"ok": false, "error": "job slv.* can \"manifest\" hoac \"data_date\""}` với HTTP 200, còn giao diện (`workspace.tsx:107`) hiện ô xanh "Đã gửi: OK". Job nguồn thì đạt (trả `glue_args`) | Backend: `validate_job` truyền manifest gần nhất cho `slv.*`, và `ok: false` thì trả 409. Giao diện: `ok === false` thì hiện ô đỏ |
| 2 | **Tab Độ tươi trống** (`tracked: 0`) | Chỉ 3 entry corebank có `alert.max_age_hours`, và đang tắt lịch | Như bản rà soát lần 2, mục P0 #3 |
| 3 | Log của lần chạy cũ báo "Chưa có log" / "Chưa tìm thấy lần chạy Glue" | `src.aml_patterns`, `slv.berka_account` (lần chạy từ tháng trước) | Ghi rõ "log đã hết hạn giữ (N ngày)" thay vì "đang khởi động" |

### 2.3 Đã sửa trên main từ lần rà soát trước

- Workspace không còn hiện 3 job `iceberg_maintenance` chưa triển khai (`deployed_glue_jobs`).
- Giám sát hiện `as_of` (thời điểm số liệu).

## 3. Lưu ý bảo mật sau PR hạ tầng #64

Role `data-engineer` nay có `glue:*`, `states:*`, `s3:Get*`/`List*` trên bucket lakehouse, và managed policy `AWSLakeFormationDataAdmin`.
- **Data lake admin của Lake Formation cấp và thu hồi được quyền dữ liệu cho mọi role**, kể cả mở cột PII cho analyst hay bỏ filter dòng của khách. Trước đây việc này chỉ LF admin làm được.
- Phải chạy lại `lf-check.py` trước khi chiếu mục 2.8 (17/17), vì có thể có ca kiểm "DE không cấp quyền được".
- PR #65 (đang mở) thêm Deny trên bucket state Terraform.
