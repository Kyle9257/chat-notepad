# 进程间协作：单例检测、全局活动登记、关闭哨兵。
# 依赖调用方提供 $Data / $PidFile / $CloseFlag / $ActiveFile / $GlobalDir / $enc0。

function Get-WindowPidAt([string]$PidPath) {
    if (-not (Test-Path -LiteralPath $PidPath)) { return $null }
    try {
        $raw = [System.IO.File]::ReadAllText($PidPath).Trim()
        if (-not $raw) { return $null }
        $p = Get-Process -Id ([int]$raw) -ErrorAction SilentlyContinue
        # pid 会被系统复用，进程名对不上就当窗口已退出，顺手清掉陈旧 pid 文件
        if ($p -and $p.ProcessName -match '^(powershell|pwsh)$') { return $p.Id }
        Remove-Item -LiteralPath $PidPath -Force -ErrorAction SilentlyContinue
    } catch { }
    return $null
}

function Get-WindowPid { return Get-WindowPidAt $PidFile }

function Save-ActiveWindow([int]$procId) {
    try {
        if (-not (Test-Path $GlobalDir)) { New-Item -ItemType Directory -Path $GlobalDir -Force | Out-Null }
        $rec = [pscustomobject]@{ data = $Data; pid = $procId; ts = (Get-Date).ToString('s') }
        [System.IO.File]::WriteAllText($ActiveFile, ($rec | ConvertTo-Json -Compress), $enc0)
    } catch { }
}

# 只清掉「属于当前数据」的登记，别的工作区的窗口不能误伤
function Clear-ActiveWindow([string]$forData) {
    try {
        if (-not (Test-Path -LiteralPath $ActiveFile)) { return }
        $act = [System.IO.File]::ReadAllText($ActiveFile) | ConvertFrom-Json
        if ([string]$act.data -eq $forData) {
            Remove-Item -LiteralPath $ActiveFile -Force -ErrorAction SilentlyContinue
        }
    } catch { }
}

# 关闭「属于别的工作区」的窗口：先写哨兵让它自己退（能保全界面状态），1.5 秒不走再强杀。
function Close-ForeignWindows {
    if (-not (Test-Path -LiteralPath $ActiveFile)) { return }
    $entries = @()
    try {
        $raw = [System.IO.File]::ReadAllText($ActiveFile)
        if (-not [string]::IsNullOrWhiteSpace($raw)) { $entries = @($raw | ConvertFrom-Json) }
    } catch { $entries = @() }

    $closed = @()
    foreach ($e in $entries) {
        $dp = [string]$e.data
        if ([string]::IsNullOrWhiteSpace($dp)) { continue }
        if ($dp -eq $Data) { continue }
        $otherPid = Get-WindowPidAt "$dp.pid"
        if (-not $otherPid) { continue }
        try { [System.IO.File]::WriteAllText("$dp.close", '1', $enc0) } catch { }
        for ($k = 0; $k -lt 15; $k++) {
            Start-Sleep -Milliseconds 100
            if (-not (Get-Process -Id $otherPid -ErrorAction SilentlyContinue)) { break }
        }
        if (Get-Process -Id $otherPid -ErrorAction SilentlyContinue) {
            Stop-Process -Id $otherPid -Force -ErrorAction SilentlyContinue
        }
        Remove-Item -LiteralPath "$dp.close", "$dp.pid" -Force -ErrorAction SilentlyContinue
        $closed += $dp
    }
    Remove-Item -LiteralPath $ActiveFile -Force -ErrorAction SilentlyContinue
    if ($closed.Count -gt 0) { Write-Output ("CLOSED_OTHERS=" + ($closed -join ';')) }
}
