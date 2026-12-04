# 进程间协作：单例检测、全局活动登记、关闭哨兵。
# 依赖调用方提供 $Data / $PidFile / $CloseFlag / $ActiveFile / $GlobalDir / $enc0。

# ---------------- v1.4.0 多对话窗口登记 ----------------
# 桌面不再只允许一个窗口：每个对话（session）一份登记文件，互不干扰。
# 依赖调用方提供 $Data / $WinDir / $enc0（未提供则在此兜底）。
if ([string]::IsNullOrWhiteSpace($WinDir)) {
    $WinDir = Join-Path $env:USERPROFILE '.workbuddy\notepad\windows'
}
if ($null -eq $enc0) { $enc0 = New-Object System.Text.UTF8Encoding($false) }

function Get-WindowRecordPath([string]$s) {
    if ([string]::IsNullOrWhiteSpace($s)) { return '' }
    return (Join-Path $WinDir "$s.json")
}

# 登记/刷新一个窗口。同名登记直接覆盖，ts 因而总是最新一次活动时间（LRU 依赖它）。
function Add-WindowRecord([string]$s, [int]$procId, [string]$title, [string]$session) {
    if ([string]::IsNullOrWhiteSpace($s)) { return }
    try {
        if (-not (Test-Path $WinDir)) { New-Item -ItemType Directory -Path $WinDir -Force | Out-Null }
        $rec = [pscustomobject]@{
            session = $session
            short   = $s
            data    = $Data
            pid     = $procId
            title   = $title
            ts      = (Get-Date).ToString('s')
        }
        [System.IO.File]::WriteAllText((Get-WindowRecordPath $s), ($rec | ConvertTo-Json -Compress), $enc0)
    } catch { }
}

function Remove-WindowRecord([string]$s) {
    $p = Get-WindowRecordPath $s
    if (-not $p) { return }
    Remove-Item -LiteralPath $p -Force -ErrorAction SilentlyContinue
}

# 枚举全部存活窗口，顺手清掉死进程留下的登记。
function Get-WindowRecords {
    $out = @()
    if (-not (Test-Path $WinDir)) { return $out }
    foreach ($f in @(Get-ChildItem -LiteralPath $WinDir -Filter '*.json' -File -ErrorAction SilentlyContinue)) {
        $rec = $null
        try {
            $raw = [System.IO.File]::ReadAllText($f.FullName)
            if (-not [string]::IsNullOrWhiteSpace($raw)) { $rec = $raw | ConvertFrom-Json }
        } catch { $rec = $null }
        $alive = $false
        if ($null -ne $rec) {
            $procId = 0
            if ([int]::TryParse([string]$rec.pid, [ref]$procId)) {
                $pr = Get-Process -Id $procId -ErrorAction SilentlyContinue
                # pid 会被复用，进程名对不上就当窗口已退出
                if ($pr -and $pr.ProcessName -match '^(powershell|pwsh)$') { $alive = $true }
            }
        }
        if ($alive) { $out += $rec }
        else { Remove-Item -LiteralPath $f.FullName -Force -ErrorAction SilentlyContinue }
    }
    return $out
}

# 关掉登记里的一条窗口：先递哨兵让它自己退（能保全界面状态），超时再强杀。
function Close-WindowRecord($rec) {
    if ($null -eq $rec) { return }
    $dp = [string]$rec.data
    $procId = 0
    [void][int]::TryParse([string]$rec.pid, [ref]$procId)
    if ($dp) { try { [System.IO.File]::WriteAllText("$dp.close", '1', $enc0) } catch { } }
    if ($procId -gt 0) {
        for ($k = 0; $k -lt 15; $k++) {
            Start-Sleep -Milliseconds 100
            if (-not (Get-Process -Id $procId -ErrorAction SilentlyContinue)) { break }
        }
        if (Get-Process -Id $procId -ErrorAction SilentlyContinue) {
            Stop-Process -Id $procId -Force -ErrorAction SilentlyContinue
            # 强杀是异步的，返回时进程可能还没被回收；等一小会儿，调用方紧接着查登记才不会误判存活
            for ($k = 0; $k -lt 5; $k++) {
                Start-Sleep -Milliseconds 100
                if (-not (Get-Process -Id $procId -ErrorAction SilentlyContinue)) { break }
            }
        }
    }
    if ($dp) { Remove-Item -LiteralPath "$dp.close", "$dp.pid" -Force -ErrorAction SilentlyContinue }
    Remove-WindowRecord ([string]$rec.short)
}

# ---------------- 旧版全局单窗口逻辑（第 4 步移除） ----------------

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
