# 数据层：JSON 读写、原子写、内容哈希。
# 由 np.ps1 与 GUI 共同 dot-source；依赖调用方提供 $script:Data（数据文件绝对路径）。

# 原子写：先写同目录临时文件，再整体替换目标。
# 直接 WriteAllText 会让对端轮询读到半截 JSON，渲染成空清单。
function Write-FileAtomic([string]$Path, [string]$Text) {
    $enc = New-Object System.Text.UTF8Encoding($false)
    $tag = [guid]::NewGuid().ToString('N').Substring(0, 8)
    $tmp = "$Path.$tag.tmp"
    $bak = "$Path.$tag.bak"
    [System.IO.File]::WriteAllText($tmp, $Text, $enc)
    for ($i = 0; $i -lt 3; $i++) {
        try {
            if (Test-Path -LiteralPath $Path) {
                # PowerShell 会把 $null 绑定成空字符串，File.Replace 直接报「路径的形式不合法」，
                # 8 次退避累计约 900ms，表现为每次点圆点都卡近一秒。必须给一个真实备份路径。
                [System.IO.File]::Replace($tmp, $Path, $bak, $true)
            } else {
                [System.IO.File]::Move($tmp, $Path)
            }
            Remove-Item -LiteralPath $bak -Force -ErrorAction SilentlyContinue
            return
        } catch {
            Remove-Item -LiteralPath $bak -Force -ErrorAction SilentlyContinue
            if ($i -lt 2) { Start-Sleep -Milliseconds (20 * ($i + 1)) }
        }
    }
    try { [System.IO.File]::WriteAllText($Path, $Text, $enc) }
    finally {
        Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
        Remove-Item -LiteralPath $bak -Force -ErrorAction SilentlyContinue
    }
}

# session 标识归属对话，title 是标题栏显示名。两者都由调用方写入，数据层只负责存取。
function New-EmptyData {
    return [pscustomobject]@{ session = ''; title = ''; goal = ''; steps = @(); notes = '' }
}

# 容错读取：坏 JSON / 空文件 / 缺字段都返回空清单，不抛异常
function Get-NotepadData {
    $d = New-EmptyData
    if (-not (Test-Path -LiteralPath $script:Data)) { return $d }
    try {
        $raw = [System.IO.File]::ReadAllText($script:Data, [System.Text.Encoding]::UTF8)
        if ([string]::IsNullOrWhiteSpace($raw)) { return $d }
        $o = $raw | ConvertFrom-Json
        if ($null -ne $o.session) { $d.session = [string]$o.session }
        if ($null -ne $o.title)   { $d.title   = [string]$o.title }
        if ($null -ne $o.goal)  { $d.goal  = [string]$o.goal }
        if ($null -ne $o.notes) { $d.notes = [string]$o.notes }
        $arr = @()
        $topIds = @{}
        $seenIds = @{}
        foreach ($s in @($o.steps)) {
            if ($null -eq $s) { continue }
            if ([string]::IsNullOrWhiteSpace([string]$s.text)) { continue }
            $st = [string]$s.status
            if ($st -notin @('todo', 'doing', 'done')) { $st = 'todo' }
            $rawId = [string]$s.id
            $sid = $rawId
            if ([string]::IsNullOrWhiteSpace($sid) -or $seenIds.ContainsKey($sid)) {
                do { $sid = [guid]::NewGuid().ToString('N').Substring(0, 6) }
                while ($seenIds.ContainsKey($sid))
            }
            $seenIds[$sid] = $true
            # parent 为空 = 一级；非空必须指向前面出现过的一级 id，否则降为一级，避免孤儿和三级嵌套
            $par = ([string]$s.parent).Trim()
            if ($par -ne '' -and ($par -eq $rawId -or -not $topIds.ContainsKey($par))) { $par = '' }
            # 任务分级 1-4：缺省 / 越界 / 非法都归一化为 1，老数据天然兼容
            $lv = 1
            try { $lv = [Math]::Min(4, [Math]::Max(1, [int]$s.level)) } catch { }
            $arr += [pscustomobject]@{ id = $sid; text = [string]$s.text; status = $st; parent = $par; level = $lv }
            if ($par -eq '') { $topIds[$sid] = $true }
        }
        $d.steps = $arr
    } catch { }
    return $d
}

# 序列化时排除 updated 时间戳，否则每次保存哈希都变，轮询会误判成外部改动
function Get-DataHash($d) {
    try {
        $steps = @($d.steps | ForEach-Object {
            [pscustomobject]@{
                id = [string]$_.id; text = [string]$_.text; status = [string]$_.status; parent = [string]$_.parent; level = [int]$_.level
            }
        })
        $canonical = [pscustomobject]@{
            goal  = [string]$d.goal
            steps = $steps
            notes = [string]$d.notes
        } | ConvertTo-Json -Depth 6 -Compress
        $bytes = [System.Text.Encoding]::UTF8.GetBytes($canonical)
        $sha = [System.Security.Cryptography.SHA256]::Create()
        try { return [BitConverter]::ToString($sha.ComputeHash($bytes)).Replace('-', '') }
        finally { $sha.Dispose() }
    } catch { return '' }
}

function Save-NotepadData($d) {
    $obj = [pscustomobject]@{
        session = [string]$d.session
        title   = [string]$d.title
        goal    = [string]$d.goal
        steps   = @($d.steps)
        notes   = [string]$d.notes
        updated = (Get-Date).ToString('s')
    }
    $json = ConvertTo-Json -InputObject $obj -Depth 6
    Write-FileAtomic $script:Data $json
    # 立即登记本次写入的内容哈希，轮询比对相同就跳过，避免一次点击渲染两遍
    $script:App.dataHash = Get-DataHash $d
}

function Resolve-Index([string]$key) {
    $d = Get-NotepadData
    if (@($d.steps).Count -eq 0) { return $null }
    # id 命中任意层级；数字序号只认一级项的显示序号，与 list 输出保持一致
    foreach ($s in $d.steps) { if ($s.id -eq $key) { return $s } }
    $n = 0
    if ([int]::TryParse($key, [ref]$n)) {
        $top = @($d.steps | Where-Object { [string]::IsNullOrWhiteSpace([string]$_.parent) })
        if ($n -ge 1 -and $n -le $top.Count) { return $top[$n - 1] }
    }
    return $null
}
