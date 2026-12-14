# latexmk: XeLaTeX + biber, file trung gian và PDF nằm trong build/
# Khi đưa lên Overleaf: xoá file này, chọn Compiler = XeLaTeX trong Menu.
$pdf_mode = 5;
$out_dir = 'build';
$bibtex_use = 2;
$xelatex = 'xelatex -synctex=1 -interaction=nonstopmode -file-line-error %O %S';
@default_files = ('main.tex');
