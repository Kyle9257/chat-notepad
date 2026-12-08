# 快捷命令存储：用户级全局 JSON，所有对话共享，不进 per-session 数据。
# 依赖 storage.ps1 的 Write-FileAtomic；由 np.ps1 与 GUI 共同 dot-source。

function Get-QcmdPath {
    $path = Join-Path $env:USERPROFILE '.codex\chat-notepad\quickcommands.json'
    if (-not (Test-Path -LiteralPath $path)) {
        $legacy = Join-Path $env:USERPROFILE '.workbuddy\notepad\quickcommands.json'
        if (Test-Path -LiteralPath $legacy) {
            $dir = Split-Path -Parent $path
            if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
            try { Copy-Item -LiteralPath $legacy -Destination $path -ErrorAction Stop } catch { }
        }
    }
    return $path
}

# 容错读取：坏 JSON / 空文件 / 缺字段都返回空清单，不抛异常
function Get-QcmdData {
    $d = [pscustomobject]@{ version = 1; items = @() }
    $p = Get-QcmdPath
    if (-not (Test-Path -LiteralPath $p)) { return $d }
    try {
        $raw = [System.IO.File]::ReadAllText($p, [System.Text.Encoding]::UTF8)
        if ([string]::IsNullOrWhiteSpace($raw)) { return $d }
        $o = $raw | ConvertFrom-Json
        $v = 1
        if ($null -ne $o.version) { [void][int]::TryParse([string]$o.version, [ref]$v) }
        $d.version = $v
        $arr = @()
        foreach ($it in @($o.items)) {
            if ($null -eq $it) { continue }
            $text = [string]$it.text
            if ([string]::IsNullOrWhiteSpace($text)) { continue }
            $id = [string]$it.id
            if ([string]::IsNullOrWhiteSpace($id)) { $id = [guid]::NewGuid().ToString('N').Substring(0, 6) }
            $label = [string]$it.label
            if ([string]::IsNullOrWhiteSpace($label)) { $label = $text }
            $uses = 0
            [void][int]::TryParse([string]$it.uses, [ref]$uses)
            $arr += [pscustomobject]@{
                id = $id; label = $label; text = $text; uses = $uses; lastUsed = [string]$it.lastUsed
            }
        }
        $d.items = $arr
    } catch { }
    return $d
}

# 内容哈希：供 GUI 轮询感知跨窗口改动。uses 参与哈希，使用次数变化会触发重排。
function Get-QcmdHash($d) {
    try {
        $items = @($d.items | ForEach-Object {
            [pscustomobject]@{
                id = [string]$_.id; label = [string]$_.label
                text = [string]$_.text; uses = [int]$_.uses
            }
        })
        $canonical = [pscustomobject]@{ version = [int]$d.version; items = $items } |
            ConvertTo-Json -Depth 6 -Compress
        $bytes = [System.Text.Encoding]::UTF8.GetBytes($canonical)
        $sha = [System.Security.Cryptography.SHA256]::Create()
        try { return [BitConverter]::ToString($sha.ComputeHash($bytes)).Replace('-', '') }
        finally { $sha.Dispose() }
    } catch { return '' }
}

function Save-QcmdData($d) {
    $obj = [pscustomobject]@{
        version = 1
        items = @($d.items | ForEach-Object {
            [pscustomobject]@{
                id = [string]$_.id; label = [string]$_.label; text = [string]$_.text
                uses = [int]$_.uses; lastUsed = [string]$_.lastUsed
            }
        })
    }
    $p = Get-QcmdPath
    $dir = Split-Path -Parent $p
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    Write-FileAtomic $p (ConvertTo-Json -InputObject $obj -Depth 6)
    $script:App.qcmdHash = Get-QcmdHash $d
}

# 稳定排序：uses 降序，同次数保持原有顺序（收藏时的先后顺序不会被打乱）
function Sort-QcmdItems($items) {
    $out = New-Object System.Collections.ArrayList
    foreach ($it in @($items)) {
        $u = [int]$it.uses
        $idx = $out.Count
        for ($i = 0; $i -lt $out.Count; $i++) {
            if ([int]$out[$i].uses -lt $u) { $idx = $i; break }
        }
        [void]$out.Insert($idx, $it)
    }
    return @($out.ToArray())
}

function Resolve-Qcmd([string]$key) {
    $d = Get-QcmdData
    foreach ($it in $d.items) { if ($it.id -eq $key) { return $it } }
    $n = 0
    if ([int]::TryParse($key, [ref]$n)) {
        $a = @($d.items)
        if ($n -ge 1 -and $n -le $a.Count) { return $a[$n - 1] }
    }
    return $null
}

# 写前重读磁盘：多个记事本同时改快捷命令时，后写的不会覆盖先写的新增/删除。
function Add-Qcmd([string]$label, [string]$text) {
    if ([string]::IsNullOrWhiteSpace($text)) { return $null }
    $d = Get-QcmdData
    $item = [pscustomobject]@{
        id = [guid]::NewGuid().ToString('N').Substring(0, 6)
        label = if ([string]::IsNullOrWhiteSpace($label)) { $text } else { $label.Trim() }
        text = $text.Trim(); uses = 0; lastUsed = ''
    }
    $d.items = Sort-QcmdItems @(@($d.items) + @($item))
    Save-QcmdData $d
    return $item
}

function Update-Qcmd([string]$key, [string]$label, [string]$text) {
    $d = Get-QcmdData
    $found = $null
    foreach ($it in $d.items) { if ($it.id -eq $key) { $found = $it; break } }
    if ($null -eq $found) { return $null }
    if (-not [string]::IsNullOrWhiteSpace($label)) { $found.label = $label.Trim() }
    if (-not [string]::IsNullOrWhiteSpace($text)) { $found.text = $text.Trim() }
    Save-QcmdData $d
    return $found
}

function Remove-Qcmd([string]$key) {
    $d = Get-QcmdData
    $target = Resolve-Qcmd $key
    if ($null -eq $target) { return $false }
    $d.items = @($d.items | Where-Object { $_.id -ne $target.id })
    Save-QcmdData $d
    return $true
}

# 记录一次使用：次数 +1、最近使用时间刷新、按热词置顶，返回最新文本。
function Use-Qcmd([string]$key) {
    $d = Get-QcmdData
    $found = $null
    foreach ($it in $d.items) { if ($it.id -eq $key) { $found = $it; break } }
    if ($null -eq $found) {
        $n = 0
        if ([int]::TryParse($key, [ref]$n)) {
            $a = @($d.items)
            if ($n -ge 1 -and $n -le $a.Count) { $found = $a[$n - 1] }
        }
    }
    if ($null -eq $found) { return $null }
    $found.uses = [int]$found.uses + 1
    $found.lastUsed = (Get-Date).ToString('s')
    $d.items = Sort-QcmdItems @($d.items)
    Save-QcmdData $d
    return $found
}
