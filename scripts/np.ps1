param(
    [Parameter(Position = 0, Mandatory = $true)]
    [string]$Action,

    [Parameter(Position = 1)]
    [string]$Arg = '',

    [string]$Data = '',

    [switch]$Json
)

$ErrorActionPreference = 'Stop'
$SkillDir = Split-Path -Parent $MyInvocation.MyCommand.Path

if ([string]::IsNullOrWhiteSpace($Data)) {
    $Data = Join-Path (Get-Location).Path '.workbuddy\notepad\notepad.json'
}
$Data = [System.IO.Path]::GetFullPath($Data)
$DataDir = Split-Path -Parent $Data
if (-not (Test-Path $DataDir)) { New-Item -ItemType Directory -Path $DataDir -Force | Out-Null }

$PidFile = "$Data.pid"
$GuiScript = Join-Path $SkillDir 'notepad-gui.ps1'
$Launcher  = Join-Path $SkillDir 'launch.vbs'

function Get-NotepadData {
    $d = [pscustomobject]@{ goal = ''; steps = @(); notes = '' }
    if (-not (Test-Path $Data)) { return $d }
    try {
        $raw = [System.IO.File]::ReadAllText($Data, [System.Text.Encoding]::UTF8)
        if ([string]::IsNullOrWhiteSpace($raw)) { return $d }
        $o = $raw | ConvertFrom-Json
        if ($null -ne $o.goal)  { $d.goal  = [string]$o.goal }
        if ($null -ne $o.notes) { $d.notes = [string]$o.notes }
        $arr = @()
        foreach ($s in @($o.steps)) {
            if ($null -eq $s) { continue }
            if ([string]::IsNullOrWhiteSpace([string]$s.text)) { continue }
            $st = [string]$s.status
            if ($st -notin @('todo', 'doing', 'done')) { $st = 'todo' }
            $sid = [string]$s.id
            if ([string]::IsNullOrWhiteSpace($sid)) { $sid = [guid]::NewGuid().ToString('N').Substring(0, 6) }
            $arr += [pscustomobject]@{ id = $sid; text = [string]$s.text; status = $st }
        }
        $d.steps = $arr
    } catch { }
    return $d
}

function Save-NotepadData($d) {
    $obj = [pscustomobject]@{
        goal    = [string]$d.goal
        steps   = @($d.steps)
        notes   = [string]$d.notes
        updated = (Get-Date).ToString('s')
    }
    $json = ConvertTo-Json -InputObject $obj -Depth 6
    $enc  = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($Data, $json, $enc)
}

function Resolve-Index([string]$key) {
    $d = Get-NotepadData
    if (@($d.steps).Count -eq 0) { return $null }
    foreach ($s in $d.steps) { if ($s.id -eq $key) { return $s } }
    $n = 0
    if ([int]::TryParse($key, [ref]$n)) {
        if ($n -ge 1 -and $n -le @($d.steps).Count) { return $d.steps[$n - 1] }
    }
    return $null
}

function Get-WindowPid {
    if (-not (Test-Path $PidFile)) { return $null }
    try {
        $raw = [System.IO.File]::ReadAllText($PidFile).Trim()
        if (-not $raw) { return $null }
        $p = Get-Process -Id ([int]$raw) -ErrorAction SilentlyContinue
        if ($p) { return $p.Id }
    } catch { }
    return $null
}

switch ($Action.ToLower()) {

    'open' {
        $existing = Get-WindowPid
        if ($existing) {
            Write-Output "ALREADY_RUNNING pid=$existing"
            Write-Output "DATA=$Data"
            exit 0
        }
        if (-not (Test-Path $Data)) { Save-NotepadData (Get-NotepadData) }
        $tmpPs1 = Join-Path $env:TEMP ('wbnotepad-' + [guid]::NewGuid().ToString('N').Substring(0, 8) + '.ps1')
        $logFile = Join-Path $env:TEMP 'wbnotepad-err.log'
        $escGui  = $GuiScript.Replace("'", "''")
        $escData = $Data.Replace("'", "''")
        $escLog  = $logFile.Replace("'", "''")
        $launchBody = @"
"[{0}] BOOT pid=`$PID" -f (Get-Date -Format 's') | Out-File -FilePath '$escLog' -Encoding UTF8 -Append
try {
    `$ErrorActionPreference = 'Stop'
    & '$escGui' -Data '$escData'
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
            Write-Output "OPENED pid=$p"
            Write-Output "DATA=$Data"
        } else {
            Write-Output "OPEN_TRIGGERED (窗口启动中，若 3 秒后仍未见，检查 PowerShell 执行策略)"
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

    'close' {
        $p = Get-WindowPid
        if ($p) {
            Stop-Process -Id $p -Force -ErrorAction SilentlyContinue
            Remove-Item $PidFile -Force -ErrorAction SilentlyContinue
            Write-Output "CLOSED pid=$p"
        } else {
            Write-Output 'WINDOW_NOT_RUNNING'
        }
    }

    default {
        Write-Output 'USAGE: np.ps1 <open|list|add|addmany|goal|note|do|done|todo|rm|clear|clear-done|close> [arg] [-Data path] [-Json]'
        exit 1
    }
}
