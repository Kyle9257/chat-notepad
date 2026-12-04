param(
    [string]$Data = ''
)

# 薄包装：实际逻辑按职责拆在 lib/ 与 gui/ 下，由 main.ps1 组装。
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'gui\main.ps1')
