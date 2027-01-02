# Các dự án LaTeX

| Thư mục | Nội dung | Trạng thái |
|---|---|---|
| [`bao-cao-he-goi-y/`](bao-cao-he-goi-y/) | Báo cáo cuối kỳ IT4613 Hệ gợi ý (Santander + core banking). Kế hoạch viết: [PLAN.md](bao-cao-he-goi-y/PLAN.md) | đang viết |
| `do-an-tot-nghiep/` | Đồ án tốt nghiệp (lakehouse + ontology, phát hiện rủi ro) | làm sau khi xong báo cáo môn |

Mỗi dự án tự chứa đủ file, có bản `hust.sty` riêng (trình bày theo mẫu SoICT, giống báo cáo Nhóm 06).

## Build trên máy (MiKTeX)

Cần XeLaTeX, không dùng pdfLaTeX.

```powershell
cd latex\bao-cao-he-goi-y
.\build.ps1          # xelatex -> biber -> xelatex x2, ra build\main.pdf
.\build.ps1 -Nhanh   # một lượt xelatex khi chỉ sửa chữ
```

- `latexmk` có sẵn cấu hình trong `.latexmkrc`, nhưng chỉ chạy được khi máy đã cài Perl (ví dụ Strawberry Perl). Máy hiện chưa có Perl, nên tạm dùng `build.ps1`.
- VS Code với LaTeX Workshop: công thức mặc định của extension là latexmk. Khi chưa có Perl, thêm công thức `xelatex → biber → xelatex → xelatex` trong settings (`latex-workshop.latex.recipes`), hoặc build bằng `build.ps1` rồi mở `build/main.pdf`.
- Lần đầu build, MiKTeX tự tải các gói còn thiếu. Nếu tải bị timeout, mở MiKTeX Console → Settings → Package repository và chọn mirror khác.

## Đưa lên Overleaf

1. Nén cả thư mục dự án thành zip, bỏ thư mục `build/` ra ngoài.
2. Trên Overleaf chọn New Project → Upload Project.
3. Xoá file `.latexmkrc`, vì `out_dir` trong đó làm hỏng phần xem trước của Overleaf.
4. Vào Menu → Compiler, chọn **XeLaTeX**.

Times New Roman không có trên Overleaf. `hust.sty` sẽ tự chuyển sang TeX Gyre Termes, dáng chữ gần như giống hệt.

## Quy ước khi viết

- Ghi chú việc còn dở bằng `\todo{...}`, hiện thành chữ đỏ trong PDF. Khi xuất bản nộp, bỏ comment dòng `\nhapfalse` trong `main.tex` để ẩn hết.
- Đầu mỗi mục có comment `% Nguồn: ...` trỏ về tài liệu trong repo này mà số liệu được lấy ra.
- Số thập phân viết bằng dấu phẩy (`0,821`). Trong bảng dùng cột `S` của siunitx: nhập `0.821`, PDF sẽ in `0,821`.
