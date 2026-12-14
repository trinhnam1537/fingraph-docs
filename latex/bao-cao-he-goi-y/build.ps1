# Build without Perl/latexmk: xelatex -> biber -> xelatex x2, output build/main.pdf
#   .\build.ps1          full build
#   .\build.ps1 -Nhanh   single xelatex pass (text-only edits)
# (ASCII only: Windows PowerShell 5.1 reads BOM-less scripts as ANSI)
param([switch]$Nhanh)
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
New-Item -ItemType Directory build -Force | Out-Null

function Invoke-Xelatex {
    xelatex -interaction=nonstopmode -file-line-error -synctex=1 -output-directory=build main.tex | Out-Null
    if ($LASTEXITCODE -ne 0) {
        Select-String -Path build\main.log -Pattern '^.*\.tex:\d+:|^!' -Context 0,2 | Select-Object -First 10 | Out-String | Write-Host
        throw "xelatex failed, see build\main.log"
    }
}

Invoke-Xelatex
if (-not $Nhanh) {
    biber --input-directory build --output-directory build main | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "biber failed, see build\main.blg" }
    Invoke-Xelatex
    Invoke-Xelatex
}
$warn = Select-String -Path build\main.log -Pattern 'Overfull|undefined'
Write-Host ("Done: build\main.pdf ({0} overfull/undefined warnings)" -f @($warn).Count)
