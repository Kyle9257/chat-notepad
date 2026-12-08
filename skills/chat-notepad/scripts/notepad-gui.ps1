param(
    [string]$Data = '',
    [string]$Session = '',
    [string]$Short = '',
    [int]$Cascade = 0
)

# 薄包装：实际逻辑按职责拆在同目录各模块中，由 main.ps1 组装。
# -Session / -Short 标识这个窗口属于哪个对话；-Cascade 是首次开窗时的错位偏移。
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'main.ps1')
