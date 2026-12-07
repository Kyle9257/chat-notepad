param(
    [Parameter(Position = 0, Mandatory = $true)]
    [string]$Action,

    [Parameter(Position = 1)]
    [string]$Arg = '',

    [string]$Data = '',
    [string]$Session = '',
    [string]$Title = '',

    [switch]$Json
)

$ErrorActionPreference = 'Stop'
$SkillDir = Split-Path -Parent $MyInvocation.MyCommand.Path

# ---------------- 对话归属 ----------------
# 归属键取当前进程环境里的会话 ID：同一对话内恒定，换对话自然换成另一份数据、另一个窗口。
# 窗口进程由 WMI 创建、不继承环境变量（实测 CODEBUDDY_SESSION_ID 为空），
# 所以下面必须把它作为命令行参数显式递下去。
if ([string]::IsNullOrWhiteSpace($Session)) {
    foreach ($n in @('CODEBUDDY_SESSION_ID', 'CLAUDE_SESSION_ID', 'WB_SESSION_ID')) {
        $v = [Environment]::GetEnvironmentVariable($n)
        if (-not [string]::IsNullOrWhiteSpace($v)) { $Session = $v.Trim(); break }
    }
}
$Short = ''
if ($Session) {
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $bytes = $sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($Session))
        $Short = ([BitConverter]::ToString($bytes)).Replace('-', '').Substring(0, 8).ToLower()
    } finally { $sha.Dispose() }
}
$Tag = if ($Short) { $Short.Substring(0, 4) } else { '' }
$Workspace = (Get-Location).Path

if ([string]::IsNullOrWhiteSpace($Data)) {
    if ($Short) {
        $Data = Join-Path $Workspace ".workbuddy\notepad\sessions\$Short.json"
    } else {
        # 没有会话 ID（普通终端手动跑）时退回旧版：一个工作区一个文件、一个窗口
        $Data = Join-Path $Workspace '.workbuddy\notepad\notepad.json'
    }
}
$Data = [System.IO.Path]::GetFullPath($Data)
$DataDir = Split-Path -Parent $Data
if (-not (Test-Path $DataDir)) { New-Item -ItemType Directory -Path $DataDir -Force | Out-Null }

$PidFile = "$Data.pid"
$CloseFlag = "$Data.close"
$GuiScript = Join-Path $SkillDir 'notepad-gui.ps1'

# 桌面允许多个记事本并存：每个对话一份数据、一份窗口登记，互不干扰。
$GlobalDir  = Join-Path $env:USERPROFILE '.workbuddy\notepad'
$WinDir     = Join-Path $GlobalDir 'windows'
$MaxWindows = 4
$enc0 = New-Object System.Text.UTF8Encoding($false)

# 公共模块：存储与进程协作。dot-source 后共享同一脚本作用域。
. (Join-Path $PSScriptRoot 'storage.ps1')
. (Join-Path $PSScriptRoot 'quickstore.ps1')
. (Join-Path $PSScriptRoot 'ipc.ps1')

# qcmd 是 qcmd-use 的简写：AI 读输出的 TEXT 直接执行，等价于一键下发收藏指令
if ($Action.ToLower() -eq 'qcmd') { $Action = 'qcmd-use' }

switch ($Action.ToLower()) {

    'open' {
        Remove-Item -LiteralPath $CloseFlag -Force -ErrorAction SilentlyContinue

        # 本对话已经有窗口：刷新活动时间后直接复用，不再开第二个
        $existing = Get-WindowPid
        $d = Get-NotepadData
        $curTitle = [string]$d.title
        if ($existing) {
            if (-not [string]::IsNullOrWhiteSpace($Title)) { $curTitle = $Title.Trim() }
            elseif ([string]::IsNullOrWhiteSpace($curTitle)) { $curTitle = Split-Path -Leaf $Workspace }
            Add-WindowRecord $Short $existing $curTitle $Session
            Write-Output "ALREADY_RUNNING pid=$existing"
            Write-Output "SESSION=$Session"
            Write-Output "SHORT=$Short"
            Write-Output "TITLE=$curTitle"
            Write-Output "DATA=$Data"
            exit 0
        }

        # 旧版单文件迁移：仅当本对话第一次开窗、sessions 目录还是空的，才认领旧数据。
        # 已经有别的对话在用就不能迁移，否则就是「A 的内容跑到 B」。
        if ($Short -and -not (Test-Path -LiteralPath $Data)) {
            $legacy = Join-Path $Workspace '.workbuddy\notepad\notepad.json'
            $sessDir = Split-Path -Parent $Data
            $sibling = @(Get-ChildItem -LiteralPath $sessDir -Filter '*.json' -File -ErrorAction SilentlyContinue)
            if ($sibling.Count -eq 0 -and (Test-Path -LiteralPath $legacy)) {
                $raw = ''
                try { $raw = [System.IO.File]::ReadAllText($legacy, [System.Text.Encoding]::UTF8) } catch { }
                if (-not [string]::IsNullOrWhiteSpace($raw)) {
                    [System.IO.File]::WriteAllText($Data, $raw, $enc0)
                    Write-Output "MIGRATED_FROM=$legacy"
                }
            }
        }

        # 标题：显式传入 > 数据里已有的 > 位置参数 > 工作区目录名
        $d = Get-NotepadData
        $label = ''
        if (-not [string]::IsNullOrWhiteSpace($Title)) { $label = $Title.Trim() }
        elseif (-not [string]::IsNullOrWhiteSpace([string]$d.title)) { $label = [string]$d.title }
        elseif (-not [string]::IsNullOrWhiteSpace($Arg)) { $label = $Arg.Trim() }
        else { $label = Split-Path -Leaf $Workspace }
        if ($Short) { $d.session = $Session }
        $d.title = $label
        if ($Short -or -not (Test-Path -LiteralPath $Data)) { Save-NotepadData $d }

        # 桌面窗口上限：超了淘汰最久没动静的那个，避免长期堆积一屏
        $others = @(Get-WindowRecords | Where-Object { [string]$_.short -ne $Short })
        if ($others.Count -ge $MaxWindows) {
            $need = $others.Count - $MaxWindows + 1
            $evict = @($others | Sort-Object { [string]$_.ts } | Select-Object -First $need)
            $names = @()
            foreach ($e in $evict) {
                $names += '#' + [string]$e.short
                Close-WindowRecord $e
            }
            Write-Output ("EVICTED=" + ($names -join ';'))
        }
        # 已有窗口数决定新窗口的错位台阶，避免几个记事本完全叠在一起
        $cascade = @(Get-WindowRecords | Where-Object { [string]$_.short -ne $Short }).Count

        $tmpPs1 = Join-Path $env:TEMP ('wbnotepad-' + [guid]::NewGuid().ToString('N').Substring(0, 8) + '.ps1')
        $logFile = Join-Path $env:TEMP 'wbnotepad-err.log'
        $escGui  = $GuiScript.Replace("'", "''")
        $escData = $Data.Replace("'", "''")
        $escLog  = $logFile.Replace("'", "''")
        $escSess = $Session.Replace("'", "''")
        $escShort = $Short.Replace("'", "''")
        $launchBody = @"
"[{0}] BOOT pid=`$PID" -f (Get-Date -Format 's') | Out-File -FilePath '$escLog' -Encoding UTF8 -Append
try {
    `$ErrorActionPreference = 'Stop'
    & '$escGui' -Data '$escData' -Session '$escSess' -Short '$escShort' -Cascade $cascade
    "[{0}] EXIT normally" -f (Get-Date -Format 's') | Out-File -FilePath '$escLog' -Encoding UTF8 -Append
} catch {
    ("[{0}] {1}`r`n{2}`r`n" -f (Get-Date -Format 's'), `$_.Exception.Message, `$_.ScriptStackTrace) |
        Out-File -FilePath '$escLog' -Encoding UTF8 -Append
}
"@
        $encBom = New-Object System.Text.UTF8Encoding($true)
        [System.IO.File]::WriteAllText($tmpPs1, $launchBody, $encBom)

        # 用 WMI 创建进程：父进程为 WMI 服务，脱离当前 Shell 的进程树，
        # 避免调用方（终端 / AI 工具）退出时把窗口一起清掉。
        $psExe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
        $cmdLine = '"' + $psExe + '" -NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + $tmpPs1 + '"'
        $created = $false
        try {
            $r = ([wmiclass]'Win32_Process').Create($cmdLine)
            if ($r.ReturnValue -eq 0) { $created = $true }
        } catch { }
        if (-not $created) {
            try {
                $psi = New-Object System.Diagnostics.ProcessStartInfo
                $psi.FileName = $psExe
                $psi.Arguments = '-NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + $tmpPs1 + '"'
                $psi.UseShellExecute = $false
                $psi.CreateNoWindow = $true
                $psi.WorkingDirectory = $DataDir
                [System.Diagnostics.Process]::Start($psi) | Out-Null
                $created = $true
            } catch { }
        }
        Start-Sleep -Milliseconds 1800
        $p = Get-WindowPid
        if ($p) {
            Add-WindowRecord $Short $p $label $Session
            Write-Output "OPENED pid=$p"
            Write-Output "SESSION=$Session"
            Write-Output "SHORT=$Short"
            Write-Output "TITLE=$label"
            Write-Output "DATA=$Data"
        } else {
            Write-Output "OPEN_TRIGGERED (窗口启动中，若 3 秒后仍未见，检查 PowerShell 执行策略)"
            Write-Output "SESSION=$Session"
            Write-Output "DATA=$Data"
        }
    }

    'list' {
        $d = Get-NotepadData
        $total = @($d.steps).Count
        $doneN = @($d.steps | Where-Object { $_.status -eq 'done' }).Count
        if ($Json) {
            $d | Add-Member -NotePropertyName progress -NotePropertyValue "$doneN/$total" -Force -PassThru | ConvertTo-Json -Depth 6
            exit 0
        }
        Write-Output "GOAL: $(if ($d.goal) { $d.goal } else { '(未设定)' })"
        if ($total -eq 0) {
            Write-Output '(无待办)'
        } else {
            $i = 1
            foreach ($s in $d.steps) {
                $m = switch ($s.status) { 'done' { '[x]' } 'doing' { '[>]' } default { '[ ]' } }
                Write-Output ("{0} {1}. {2}  (id:{3})" -f $m, $i, $s.text, $s.id)
                $i++
            }
        }
        Write-Output "PROGRESS: $doneN/$total"
        if ($d.notes -and $d.notes.Trim()) { Write-Output "NOTES: $($d.notes.Trim())" }
        Write-Output "SESSION: $Session"
        Write-Output "TITLE: $(if ($d.title) { $d.title } else { '(未设定)' })"
        Write-Output "DATA: $Data"
        $wp = Get-WindowPid
        Write-Output "WINDOW: $(if ($wp) { "running pid=$wp" } else { 'not running' })"
    }

    'add' {
        if ([string]::IsNullOrWhiteSpace($Arg)) { Write-Output 'ERROR: missing text'; exit 1 }
        $d = Get-NotepadData
        $hasDoing = @($d.steps | Where-Object { $_.status -eq 'doing' }).Count -gt 0
        $st = if ($hasDoing) { 'todo' } else { 'doing' }
        $sid = [guid]::NewGuid().ToString('N').Substring(0, 6)
        $d.steps = @($d.steps) + @([pscustomobject]@{ id = $sid; text = $Arg.Trim(); status = $st })
        Save-NotepadData $d
        Write-Output "ADDED id=$sid status=$st : $($Arg.Trim())"
    }

    'addmany' {
        if ([string]::IsNullOrWhiteSpace($Arg)) { Write-Output 'ERROR: missing text'; exit 1 }
        $d = Get-NotepadData
        $hasDoing = @($d.steps | Where-Object { $_.status -eq 'doing' }).Count -gt 0
        foreach ($line in ($Arg -split "`n")) {
            $t = $line.Trim().TrimStart('-', '*', ' ')
            if ([string]::IsNullOrWhiteSpace($t)) { continue }
            if ($hasDoing) {
                $st = 'todo'
            } else {
                $st = 'doing'
                $hasDoing = $true
            }
            $sid = [guid]::NewGuid().ToString('N').Substring(0, 6)
            $d.steps = @($d.steps) + @([pscustomobject]@{ id = $sid; text = $t; status = $st })
        }
        Save-NotepadData $d
        Write-Output "ADDED_MANY total=$(@($d.steps).Count)"
    }

    'goal' {
        $d = Get-NotepadData
        $d.goal = $Arg.Trim()
        Save-NotepadData $d
        Write-Output "GOAL_SET: $($d.goal)"
    }

    'note' {
        $d = Get-NotepadData
        if ($Arg.StartsWith('+')) {
            $add = $Arg.Substring(1).Trim()
            $d.notes = if ($d.notes.Trim()) { $d.notes.TrimEnd() + "`r`n" + $add } else { $add }
        } else {
            $d.notes = $Arg
        }
        Save-NotepadData $d
        Write-Output 'NOTES_UPDATED'
    }

    'do' { $s = Resolve-Index $Arg
        if (-not $s) { Write-Output "NOT_FOUND: $Arg"; exit 1 }
        $d = Get-NotepadData
        foreach ($x in $d.steps) { if ($x.status -eq 'doing' -and $x.id -ne $s.id) { $x.status = 'todo' } }
        foreach ($x in $d.steps) { if ($x.id -eq $s.id) { $x.status = 'doing' } }
        Save-NotepadData $d
        Write-Output "DOING: $($s.text)"
    }

    'done' { $s = Resolve-Index $Arg
        if (-not $s) { Write-Output "NOT_FOUND: $Arg"; exit 1 }
        $d = Get-NotepadData
        foreach ($x in $d.steps) { if ($x.id -eq $s.id) { $x.status = 'done' } }
        Save-NotepadData $d
        Write-Output "DONE: $($s.text)"
        Write-Output "PROGRESS: $(@($d.steps | Where-Object { $_.status -eq 'done' }).Count)/$(@($d.steps).Count)"
    }

    'todo' { $s = Resolve-Index $Arg
        if (-not $s) { Write-Output "NOT_FOUND: $Arg"; exit 1 }
        $d = Get-NotepadData
        foreach ($x in $d.steps) { if ($x.id -eq $s.id) { $x.status = 'todo' } }
        Save-NotepadData $d
        Write-Output "TODO: $($s.text)"
    }

    'rm' { $s = Resolve-Index $Arg
        if (-not $s) { Write-Output "NOT_FOUND: $Arg"; exit 1 }
        $d = Get-NotepadData
        $d.steps = @($d.steps | Where-Object { $_.id -ne $s.id })
        Save-NotepadData $d
        Write-Output "REMOVED: $($s.text)"
    }

    'clear' {
        Save-NotepadData ([pscustomobject]@{ goal = ''; steps = @(); notes = '' })
        Write-Output 'CLEARED'
    }

    'clear-done' {
        $d = Get-NotepadData
        $d.steps = @($d.steps | Where-Object { $_.status -ne 'done' })
        Save-NotepadData $d
        Write-Output 'DONE_ITEMS_CLEARED'
    }

    'title' {
        if ([string]::IsNullOrWhiteSpace($Arg)) { Write-Output 'ERROR: missing title'; exit 1 }
        $d = Get-NotepadData
        $d.title = $Arg.Trim()
        if ($Short -and [string]::IsNullOrWhiteSpace([string]$d.session)) { $d.session = $Session }
        Save-NotepadData $d
        # 窗口 600ms 内轮询到标题变化，无需重启窗口
        $wp = Get-WindowPid
        if ($wp) { Add-WindowRecord $Short $wp $d.title $Session }
        Write-Output "TITLE_SET: $($d.title)"
    }

    'qcmd-list' {
        $a = @((Get-QcmdData).items)
        if ($a.Count -eq 0) { Write-Output '(无快捷命令)' }
        $i = 1
        foreach ($it in $a) {
            $preview = ([string]$it.text) -replace "`r?`n", ' '
            if ($preview.Length -gt 70) { $preview = $preview.Substring(0, 70) + '…' }
            Write-Output ("{0}. [{1}] {2}  (id:{3}, uses:{4})" -f $i, $it.label, $preview, $it.id, $it.uses)
            $i++
        }
        Write-Output "TOTAL=$($a.Count)"
        Write-Output "STORE=$(Get-QcmdPath)"
    }

    'qcmd-add' {
        $parts = $Arg -split '\|', 2
        if ($parts.Count -eq 2) {
            $label = $parts[0].Trim()
            $text = $parts[1].Trim()
        } else {
            $label = ''
            $text = $Arg.Trim()
        }
        if ([string]::IsNullOrWhiteSpace($text)) { Write-Output 'ERROR: missing text'; exit 1 }
        $it = Add-Qcmd $label $text
        Write-Output "ADDED id=$($it.id) label=$($it.label)"
    }

    'qcmd-rm' {
        if ([string]::IsNullOrWhiteSpace($Arg)) { Write-Output 'ERROR: missing id'; exit 1 }
        $ok = Remove-Qcmd $Arg.Trim()
        Write-Output "REMOVED=$ok"
    }

    'qcmd-use' {
        $it = Use-Qcmd $Arg.Trim()
        if ($null -eq $it) { Write-Output "NOT_FOUND: $Arg"; exit 1 }
        Write-Output "USES=$($it.uses)"
        Write-Output 'TEXT:'
        Write-Output ([string]$it.text)
    }

    'qcmd-paste' {
        $it = Use-Qcmd $Arg.Trim()
        if ($null -eq $it) { Write-Output "NOT_FOUND: $Arg"; exit 1 }
        . (Join-Path $PSScriptRoot 'paste.ps1')
        $state = Send-QcmdToChat ([string]$it.text)
        Write-Output "PASTE_STATE=$state"
        Write-Output ([string]$it.text)
    }

    'tab' {
        $want = $Arg.Trim().ToLower()
        if ($want -notin @('plan', 'quick')) { Write-Output 'ERROR: tab must be plan|quick'; exit 1 }
        try { [System.IO.File]::WriteAllText("$Data.tab", $want, $enc0) } catch { }
        Write-Output "TAB_SET: $want"
    }

    'windows' {
        $recs = @(Get-WindowRecords | Sort-Object { [string]$_.ts })
        if ($recs.Count -eq 0) { Write-Output 'NO_WINDOWS' }
        foreach ($r in $recs) {
            $prog = ''
            try {
                $o = [System.IO.File]::ReadAllText([string]$r.data, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
                $t = @($o.steps).Count
                $dn = @($o.steps | Where-Object { $_.status -eq 'done' }).Count
                $prog = "$dn/$t"
            } catch { $prog = '?' }
            $mark = if ($Session -and [string]$r.session -eq $Session) { '*' } else { ' ' }
            Write-Output ("{0}#{1}  {2}  pid={3}  {4}  {5}" -f $mark, [string]$r.short, [string]$r.title, [string]$r.pid, $prog, [string]$r.data)
        }
        Write-Output "TOTAL=$($recs.Count)"
    }

    'closeall' {
        $recs = @(Get-WindowRecords)
        foreach ($r in $recs) { Close-WindowRecord $r }
        Write-Output "CLOSED_ALL=$($recs.Count)"
    }

    'close' {
        # 只关自己这一份：别的对话的窗口不该被这里带走
        Remove-WindowRecord $Short
        $p = Get-WindowPid
        if (-not $p) {
            Remove-Item -LiteralPath $PidFile, $CloseFlag -Force -ErrorAction SilentlyContinue
            Write-Output 'WINDOW_NOT_RUNNING'
            exit 0
        }
        # 先递哨兵让窗口自己走 FormClosing（会存位置 / 清 pid），
        # 强杀会丢掉位置和未落盘的界面状态。
        try {
            $encFlag = New-Object System.Text.UTF8Encoding($false)
            [System.IO.File]::WriteAllText($CloseFlag, '1', $encFlag)
        } catch { }
        for ($i = 0; $i -lt 20; $i++) {
            Start-Sleep -Milliseconds 150
            if (-not (Get-Process -Id $p -ErrorAction SilentlyContinue)) {
                Remove-Item -LiteralPath $CloseFlag -Force -ErrorAction SilentlyContinue
                Write-Output "CLOSED pid=$p"
                exit 0
            }
        }
        Stop-Process -Id $p -Force -ErrorAction SilentlyContinue
        Remove-Item -LiteralPath $PidFile, $CloseFlag -Force -ErrorAction SilentlyContinue
        Write-Output "CLOSED_FORCED pid=$p"
    }

    default {
        Write-Output 'USAGE: np.ps1 <open|list|add|addmany|goal|note|title|do|done|todo|rm|clear|clear-done|qcmd-list|qcmd-add|qcmd-rm|qcmd-use|qcmd|qcmd-paste|tab|windows|close|closeall> [arg] [-Title text] [-Data path] [-Json]'
        exit 1
    }
}
