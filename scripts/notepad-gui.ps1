param(
    [string]$Data = ''
)

$ErrorActionPreference = 'Stop'

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

Add-Type @'
using System;
using System.Runtime.InteropServices;
public class NpWin32 {
    [DllImport("user32.dll")] public static extern bool ReleaseCapture();
    [DllImport("user32.dll")] public static extern IntPtr SendMessage(IntPtr hWnd, int Msg, int wParam, int lParam);
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
}
'@

[NpWin32]::SetProcessDPIAware() | Out-Null
[System.Windows.Forms.Application]::EnableVisualStyles()

# ---------------- DPI 缩放 ----------------
$script:DpiScale = 1.0
try {
    $g = [System.Drawing.Graphics]::FromHwnd([IntPtr]::Zero)
    $script:DpiScale = [Math]::Round($g.DpiX / 96.0, 2)
    $g.Dispose()
} catch { $script:DpiScale = 1.0 }
if ($script:DpiScale -lt 1) { $script:DpiScale = 1.0 }

function U([double]$v) { return [int]([Math]::Round($v * $script:DpiScale)) }

# ---------------- 数据路径 ----------------
if ([string]::IsNullOrWhiteSpace($Data)) {
    $Data = Join-Path $env:USERPROFILE '.workbuddy\notepad\notepad.json'
}
$script:Data = [System.IO.Path]::GetFullPath($Data)
$dir = Split-Path -Parent $script:Data
if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }

# 尽早写 pid 文件，便于外部判断窗口是否存活
$script:pidFile = "$($script:Data).pid"
$script:enc0 = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText($script:pidFile, [string]$PID, $script:enc0)

# ---------------- 调色板 ----------------
function Cl([string]$h) { return [System.Drawing.ColorTranslator]::FromHtml($h) }
$C = @{
    Bg     = '#22252A'
    Bg2    = '#2B2F35'
    Bg3    = '#1A1C20'
    Line   = '#363B43'
    Fg     = '#E8EAED'
    Muted  = '#8A9099'
    Dim    = '#5C626A'
    Accent = '#4C9AFF'
    Done   = '#3FB950'
    Danger = '#F85149'
}
$FONT = 'Microsoft YaHei UI'
$fTitle = New-Object System.Drawing.Font($FONT, 9.5, [System.Drawing.FontStyle]::Bold)
$fBody  = New-Object System.Drawing.Font($FONT, 9)
$fSmall = New-Object System.Drawing.Font($FONT, 8)
$fSym   = New-Object System.Drawing.Font('Segoe UI Symbol', 10)
$fStrike= New-Object System.Drawing.Font($FONT, 9, [System.Drawing.FontStyle]::Strikeout)

# ---------------- 尺寸 ----------------
$script:W    = U 340
$script:H    = U 542
$script:HMin = U 38
$BARH        = U 34

# ---------------- 数据读写 ----------------
function New-EmptyData {
    return [pscustomobject]@{ goal = ''; steps = @(); notes = '' }
}

function Get-Data {
    $d = New-EmptyData
    if (-not (Test-Path $script:Data)) { return $d }
    try {
        $raw = [System.IO.File]::ReadAllText($script:Data, [System.Text.Encoding]::UTF8)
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
            if ([string]::IsNullOrWhiteSpace($sid)) {
                $sid = [guid]::NewGuid().ToString('N').Substring(0, 6)
            }
            $arr += [pscustomobject]@{ id = $sid; text = [string]$s.text; status = $st }
        }
        $d.steps = $arr
    } catch { }
    return $d
}

function Save-Data($d) {
    $obj = [pscustomobject]@{
        goal    = [string]$d.goal
        steps   = @($d.steps)
        notes   = [string]$d.notes
        updated = (Get-Date).ToString('s')
    }
    $json = ConvertTo-Json -InputObject $obj -Depth 6
    $enc  = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($script:Data, $json, $enc)
    $script:stamp = (Get-Item $script:Data).LastWriteTimeUtc
}

# ---------------- 位置持久化 ----------------
$script:posFile = "$($script:Data).pos"
function Save-Pos {
    try {
        $enc = New-Object System.Text.UTF8Encoding($false)
        [System.IO.File]::WriteAllText($script:posFile, "$($script:form.Left),$($script:form.Top)", $enc)
    } catch { }
}

# ---------------- 窗体 ----------------
$script:collapsed = $false
$script:dirtyPos = Get-Date

$form = New-Object System.Windows.Forms.Form
$form.FormBorderStyle = 'None'
$form.StartPosition   = 'Manual'
$form.Size            = New-Object System.Drawing.Size($script:W, $script:H)
$form.BackColor       = Cl $C.Bg
$form.TopMost         = $true
$form.ShowInTaskbar   = $false
$form.MinimizeBox     = $false
$form.MaximizeBox     = $false
$form.Text            = '对话记事本'
$form.KeyPreview      = $true
$script:form = $form

# 圆角
$rp = New-Object System.Drawing.Drawing2D.GraphicsPath
$rr = U 10
$rw = $script:W - 1
$rh = $script:H - 1
$rp.AddArc(0, 0, $rr, $rr, 180, 90)
$rp.AddArc($rw - $rr, 0, $rr, $rr, 270, 90)
$rp.AddArc($rw - $rr, $rh - $rr, $rr, $rr, 0, 90)
$rp.AddArc(0, $rh - $rr, $rr, $rr, 90, 90)
$rp.CloseFigure()
$form.Region = New-Object System.Drawing.Region($rp)

# 初始位置
$wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
$x = $wa.Right - $script:W - (U 20)
$y = $wa.Top + [int](($wa.Height - $script:H) / 2)
if (Test-Path $script:posFile) {
    try {
        $p = ([System.IO.File]::ReadAllText($script:posFile)).Split(',')
        if ($p.Count -eq 2) {
            $px = [int]$p[0]; $py = [int]$p[1]
            if ($px -gt $wa.Left - $script:W -and $px -lt $wa.Right -and $py -gt $wa.Top - 50 -and $py -lt $wa.Bottom) {
                $x = $px; $y = $py
            }
        }
    } catch { }
}
$form.Location = New-Object System.Drawing.Point($x, $y)

# ---------------- 标题栏 ----------------
$bar = New-Object System.Windows.Forms.Panel
$bar.SetBounds(0, 0, $script:W, $BARH)
$bar.BackColor = Cl $C.Bg2
$form.Controls.Add($bar)

$lblTitle = New-Object System.Windows.Forms.Label
$lblTitle.Text = '对话记事本'
$lblTitle.ForeColor = Cl $C.Fg
$lblTitle.Font = $fTitle
$lblTitle.SetBounds((U 12), (U 9), (U 130), (U 18))
$lblTitle.AutoSize = $false
$bar.Controls.Add($lblTitle)

$lblBadge = New-Object System.Windows.Forms.Label
$lblBadge.Text = '0/0'
$lblBadge.ForeColor = Cl $C.Muted
$lblBadge.Font = $fSmall
$lblBadge.SetBounds((U 150), (U 11), (U 60), (U 16))
$lblBadge.AutoSize = $false
$bar.Controls.Add($lblBadge)

function New-BarBtn([string]$t, [int]$bx) {
    $b = New-Object System.Windows.Forms.Label
    $b.Text = $t
    $b.SetBounds($bx, (U 7), (U 20), (U 20))
    $b.TextAlign = 'MiddleCenter'
    $b.ForeColor = Cl $C.Muted
    $b.Font = $fSym
    $b.Cursor = 'Hand'
    $b.Add_MouseEnter({ $this.ForeColor = (Cl $C.Fg) })
    $b.Add_MouseLeave({ $this.ForeColor = (Cl $C.Muted) })
    return $b
}

$btnFold  = New-BarBtn '—' ($script:W - (U 54))
$btnClose = New-BarBtn '×' ($script:W - (U 28))
$btnClose.ForeColor = Cl $C.Muted
$bar.Controls.Add($btnFold)
$bar.Controls.Add($btnClose)

function Enable-Drag($ctrl) {
    $ctrl.Add_MouseDown({
        [NpWin32]::ReleaseCapture() | Out-Null
        [NpWin32]::SendMessage($script:form.Handle, 0xA1, 0x2, 0) | Out-Null
    })
}
Enable-Drag $bar
Enable-Drag $lblTitle
Enable-Drag $lblBadge

# ---------------- 目标 ----------------
$lblGoal = New-Object System.Windows.Forms.Label
$lblGoal.SetBounds((U 12), (U 42), ($script:W - (U 24)), (U 34))
$lblGoal.ForeColor = Cl $C.Accent
$lblGoal.Font = $fSmall
$lblGoal.AutoSize = $false
$form.Controls.Add($lblGoal)

$sep1 = New-Object System.Windows.Forms.Panel
$sep1.SetBounds((U 12), (U 80), ($script:W - (U 24)), 1)
$sep1.BackColor = Cl $C.Line
$form.Controls.Add($sep1)

# ---------------- 规划标题 ----------------
$lblSec1 = New-Object System.Windows.Forms.Label
$lblSec1.Text = '规划 / 待办'
$lblSec1.ForeColor = Cl $C.Dim
$lblSec1.Font = $fSmall
$lblSec1.SetBounds((U 12), (U 86), (U 120), (U 16))
$lblSec1.AutoSize = $false
$form.Controls.Add($lblSec1)

# ---------------- 列表 ----------------
$list = New-Object System.Windows.Forms.Panel
$list.SetBounds(0, (U 104), $script:W, (U 190))
$list.BackColor = Cl $C.Bg
$list.AutoScroll = $true
$form.Controls.Add($list)

# ---------------- 添加行 ----------------
$txtNew = New-Object System.Windows.Forms.TextBox
$txtNew.SetBounds((U 12), (U 300), ($script:W - (U 56)), (U 24))
$txtNew.BorderStyle = 'FixedSingle'
$txtNew.BackColor = Cl $C.Bg3
$txtNew.ForeColor = Cl $C.Fg
$txtNew.Font = $fBody
$form.Controls.Add($txtNew)

$btnAdd = New-Object System.Windows.Forms.Label
$btnAdd.Text = '+'
$btnAdd.TextAlign = 'MiddleCenter'
$btnAdd.SetBounds(($script:W - (U 38)), (U 300), (U 26), (U 24))
$btnAdd.BackColor = Cl $C.Bg2
$btnAdd.ForeColor = Cl $C.Accent
$btnAdd.Font = $fSym
$btnAdd.Cursor = 'Hand'
$form.Controls.Add($btnAdd)

# ---------------- 速记 ----------------
$lblSec2 = New-Object System.Windows.Forms.Label
$lblSec2.Text = '速记'
$lblSec2.ForeColor = Cl $C.Dim
$lblSec2.Font = $fSmall
$lblSec2.SetBounds((U 12), (U 332), (U 60), (U 16))
$lblSec2.AutoSize = $false
$form.Controls.Add($lblSec2)

$txtNote = New-Object System.Windows.Forms.TextBox
$txtNote.Multiline = $true
$txtNote.ScrollBars = 'None'
$txtNote.AcceptsReturn = $true
$txtNote.BorderStyle = 'FixedSingle'
$txtNote.BackColor = Cl $C.Bg3
$txtNote.ForeColor = Cl $C.Fg
$txtNote.Font = $fBody
$txtNote.SetBounds((U 12), (U 352), ($script:W - (U 24)), (U 124))
$form.Controls.Add($txtNote)

# ---------------- 进度条 ----------------
$pbarBg = New-Object System.Windows.Forms.Panel
$pbarBg.SetBounds((U 12), (U 486), ($script:W - (U 24)), (U 5))
$pbarBg.BackColor = Cl '#2F343B'
$form.Controls.Add($pbarBg)

$pbarFg = New-Object System.Windows.Forms.Panel
$pbarFg.SetBounds((U 12), (U 486), 0, (U 5))
$pbarFg.BackColor = Cl $C.Accent
$form.Controls.Add($pbarFg)
$pbarFg.BringToFront()

# ---------------- 底部按钮 ----------------
function New-FootBtn([string]$t, [int]$bx, [int]$bw) {
    $b = New-Object System.Windows.Forms.Label
    $b.Text = $t
    $b.TextAlign = 'MiddleCenter'
    $b.SetBounds($bx, (U 500), $bw, (U 22))
    $b.BackColor = Cl $C.Bg2
    $b.ForeColor = Cl $C.Muted
    $b.Font = $fSmall
    $b.Cursor = 'Hand'
    $b.Add_MouseEnter({ $this.BackColor = (Cl '#333941'); $this.ForeColor = (Cl $C.Fg) })
    $b.Add_MouseLeave({ $this.BackColor = (Cl $C.Bg2); $this.ForeColor = (Cl $C.Muted) })
    return $b
}

$btnCopy  = New-FootBtn '复制全部' (U 12) (U 76)
$btnClear = New-FootBtn '清空已完成' (U 94) (U 76)
$btnReset = New-FootBtn '重置' (U 176) (U 52)
$form.Controls.Add($btnCopy)
$form.Controls.Add($btnClear)
$form.Controls.Add($btnReset)

$lblHint = New-Object System.Windows.Forms.Label
$lblHint.Text = '单击圆点切换状态'
$lblHint.ForeColor = Cl $C.Dim
$lblHint.Font = $fSmall
$lblHint.SetBounds((U 236), (U 503), (U 96), (U 16))
$lblHint.AutoSize = $false
$form.Controls.Add($lblHint)

# ---------------- 状态与渲染 ----------------
$script:doc  = Get-Data
$script:stamp = if (Test-Path $script:Data) { (Get-Item $script:Data).LastWriteTimeUtc } else { [datetime]::MinValue }

if (Test-Path (Join-Path $env:TEMP 'np-debug-on')) {
    $dbg = @()
    $dbg += "DATA=$($script:Data)"
    $dbg += "EXISTS=$(Test-Path -LiteralPath $script:Data)"
    $dbg += "DATA_NULL=$($null -eq $script:doc)"
    $dbg += "DATA_TYPE=$(if ($null -eq $script:doc) { 'NULL' } else { $script:doc.GetType().FullName })"
    if ($null -ne $script:doc) {
        $dbg += "GOAL=[$($script:doc.goal)]"
        $dbg += "STEPS_NULL=$($null -eq $script:doc.steps)"
        $dbg += "STEPS_COUNT=$(@($script:doc.steps).Count)"
        $i = 0
        foreach ($sv in @($script:doc.steps)) { $dbg += "  [$i] id=$($sv.id) st=$($sv.status) txt=$($sv.text)"; $i++ }
    }
    try {
        $rawProbe = [System.IO.File]::ReadAllText($script:Data, [System.Text.Encoding]::UTF8)
        $dbg += "RAW_LEN=$($rawProbe.Length)"
        $dbg += "RAW_HEAD=$($rawProbe.Substring(0, [Math]::Min(80, $rawProbe.Length)))"
        $oprobe = $rawProbe | ConvertFrom-Json
        $dbg += "O_STEPS_TYPE=$(if ($null -eq $oprobe.steps) { 'NULL' } else { $oprobe.steps.GetType().FullName })"
        $dbg += "O_STEPS_N=$(@($oprobe.steps).Count)"
    } catch {
        $dbg += "RAW_ERR=$($_.Exception.Message)"
    }
    $dbg -join "`r`n" | Out-File -FilePath (Join-Path $env:TEMP 'np-debug.log') -Encoding UTF8 -Append
}

function Get-NextStatus([string]$cur) {
    switch ($cur) {
        'todo'  { return 'doing' }
        'doing' { return 'done' }
        default { return 'todo' }
    }
}

function Set-StatusById([string]$id, [string]$st) {
    $d = Get-Data
    if ($st -eq 'doing') {
        foreach ($s in $d.steps) { if ($s.status -eq 'doing' -and $s.id -ne $id) { $s.status = 'todo' } }
    }
    foreach ($s in $d.steps) { if ($s.id -eq $id) { $s.status = $st } }
    Save-Data $d
    $script:doc = $d
    Render
}

function Update-PanelHeight {
    if ($script:collapsed) {
        $form.Height = $script:HMin
        $form.Region = $null
    } else {
        $form.Height = $script:H
        $np2 = New-Object System.Drawing.Drawing2D.GraphicsPath
        $rr2 = U 10
        $rw2 = $script:W - 1
        $rh2 = $script:H - 1
        $np2.AddArc(0, 0, $rr2, $rr2, 180, 90)
        $np2.AddArc($rw2 - $rr2, 0, $rr2, $rr2, 270, 90)
        $np2.AddArc($rw2 - $rr2, $rh2 - $rr2, $rr2, $rr2, 0, 90)
        $np2.AddArc(0, $rh2 - $rr2, $rr2, $rr2, 90, 90)
        $np2.CloseFigure()
        $form.Region = New-Object System.Drawing.Region($np2)
    }
}

function Set-BodyVisible([bool]$v) {
    foreach ($c in @($lblGoal, $sep1, $lblSec1, $list, $txtNew, $btnAdd, $lblSec2, $txtNote, $pbarBg, $pbarFg, $btnCopy, $btnClear, $btnReset, $lblHint)) {
        $c.Visible = $v
    }
}

# 速记框滚动条按内容自动显示；只在失焦/外部刷新时调用，避免输入过程中重排导致光标跳动
function Update-NoteScroll {
    if ($null -eq $txtNote -or $txtNote.IsDisposed) { return }
    $availW = [Math]::Max(20, $txtNote.ClientSize.Width - 6)
    $bag = New-Object System.Drawing.Size($availW, 0)
    $need = [System.Windows.Forms.TextRenderer]::MeasureText(
        $txtNote.Text, $txtNote.Font, $bag,
        [System.Windows.Forms.TextFormatFlags]::WordBreak)
    $want = if ($need.Height -gt $txtNote.ClientSize.Height) { 'Vertical' } else { 'None' }
    if ($txtNote.ScrollBars.ToString() -ne $want) { $txtNote.ScrollBars = $want }
}

function Render {
    $d = $script:doc

    $total = @($d.steps).Count
    $doneN = @($d.steps | Where-Object { $_.status -eq 'done' }).Count
    $lblBadge.Text = "$doneN/$total"

    if ([string]::IsNullOrWhiteSpace($d.goal)) {
        $lblGoal.Text = '（未设定目标）'
        $lblGoal.ForeColor = Cl $C.Dim
    } else {
        $lblGoal.Text = $d.goal
        $lblGoal.ForeColor = Cl $C.Accent
    }

    $pct = if ($total -gt 0) { [double]$doneN / [double]$total } else { 0 }
    $fw = [int]((($script:W - (U 24))) * $pct)
    $pbarFg.Width = $fw
    $pbarFg.BackColor = if ($total -gt 0 -and $doneN -eq $total) { Cl $C.Done } else { Cl $C.Accent }

    if ($script:form.ActiveControl -ne $txtNote) { $txtNote.Text = $d.notes; Update-NoteScroll }

    $list.SuspendLayout()
    while ($list.Controls.Count -gt 0) { $list.Controls[0].Dispose() }

    if ($total -eq 0) {
        $emp = New-Object System.Windows.Forms.Label
        $emp.Text = '把当前问题的排查步骤写进来'
        $emp.ForeColor = Cl $C.Dim
        $emp.Font = $fSmall
        $emp.SetBounds((U 16), (U 8), (U 260), (U 20))
        $emp.AutoSize = $false
        $list.Controls.Add($emp)
    }

    $rowW = $script:W - (U 26)
    $ry = U 4
    foreach ($s in $d.steps) {
        $row = New-Object System.Windows.Forms.Panel
        $row.SetBounds((U 4), $ry, $rowW, (U 24))
        $row.BackColor = if ($s.status -eq 'doing') { Cl '#2B3341' } else { Cl $C.Bg }

        $dot = New-Object System.Windows.Forms.Label
        $dot.TextAlign = 'MiddleCenter'
        $dot.Font = $fSym
        $dot.SetBounds((U 2), (U 3), (U 18), (U 18))
        $dot.Cursor = 'Hand'
        $dot.Tag = $s.id
        switch ($s.status) {
            'done'  { $dot.Text = '✓'; $dot.ForeColor = Cl $C.Done }
            'doing' { $dot.Text = '◉'; $dot.ForeColor = Cl $C.Accent }
            default { $dot.Text = '○'; $dot.ForeColor = Cl $C.Dim }
        }
        $dot.Add_Click({
            $id = [string]$this.Tag
            $cur = 'todo'
            foreach ($it in $script:doc.steps) { if ($it.id -eq $id) { $cur = $it.status } }
            Set-StatusById $id (Get-NextStatus $cur)
        })

        $tx = New-Object System.Windows.Forms.Label
        $tx.Text = $s.text
        $tx.AutoEllipsis = $true
        $tx.AutoSize = $false
        $tx.SetBounds((U 24), (U 3), ($rowW - (U 50)), (U 18))
        if ($s.status -eq 'done') {
            $tx.Font = $fStrike
            $tx.ForeColor = Cl $C.Dim
        } elseif ($s.status -eq 'doing') {
            $tx.Font = $fBody
            $tx.ForeColor = Cl $C.Fg
        } else {
            $tx.Font = $fBody
            $tx.ForeColor = Cl $C.Muted
        }
        $tx.Cursor = 'Hand'
        $tx.Tag = $s.id
        $tx.Add_Click({
            $id = [string]$this.Tag
            $cur = 'todo'
            foreach ($it in $script:doc.steps) { if ($it.id -eq $id) { $cur = $it.status } }
            Set-StatusById $id (Get-NextStatus $cur)
        })

        $dl = New-Object System.Windows.Forms.Label
        $dl.Text = '×'
        $dl.TextAlign = 'MiddleCenter'
        $dl.Font = $fSym
        $dl.SetBounds(($rowW - (U 24)), (U 2), (U 20), (U 20))
        $dl.ForeColor = Cl $C.Dim
        $dl.Cursor = 'Hand'
        $dl.Tag = $s.id
        $dl.Add_MouseEnter({ $this.ForeColor = (Cl $C.Danger) })
        $dl.Add_MouseLeave({ $this.ForeColor = (Cl $C.Dim) })
        $dl.Add_Click({
            $id = [string]$this.Tag
            $d2 = Get-Data
            $d2.steps = @($d2.steps | Where-Object { $_.id -ne $id })
            Save-Data $d2
            $script:doc = $d2
            Render
        })

        $row.Controls.Add($dot)
        $row.Controls.Add($tx)
        $row.Controls.Add($dl)
        $list.Controls.Add($row)
        $ry += U 26
    }
    $list.ResumeLayout()
}

# ---------------- 事件 ----------------
function Add-Step([string]$text) {
    if ([string]::IsNullOrWhiteSpace($text)) { return }
    $d = Get-Data
    $hasDoing = @($d.steps | Where-Object { $_.status -eq 'doing' }).Count -gt 0
    $st = if ($hasDoing) { 'todo' } else { 'doing' }
    $sid = [guid]::NewGuid().ToString('N').Substring(0, 6)
    $d.steps = @($d.steps) + @([pscustomobject]@{ id = $sid; text = $text.Trim(); status = $st })
    Save-Data $d
    $script:doc = $d
    Render
    $list.ScrollControlIntoView($list.Controls[$list.Controls.Count - 1])
}

$txtNew.Add_KeyDown({
    if ($_.KeyCode -eq 'Enter') {
        $_.SuppressKeyPress = $true
        $v = $txtNew.Text
        $txtNew.Text = ''
        Add-Step $v
    }
})

$btnAdd.Add_Click({
    $v = $txtNew.Text
    $txtNew.Text = ''
    Add-Step $v
})

$txtNote.Add_TextChanged({
    if ($script:noteLock) { return }
    $script:noteLock = $true
    try {
        $d = Get-Data
        $d.notes = $txtNote.Text
        Save-Data $d
        $script:doc = $d
    } finally { $script:noteLock = $false }
})

$txtNote.Add_Leave({ Update-NoteScroll })

$btnFold.Add_Click({
    $script:collapsed = -not $script:collapsed
    Set-BodyVisible (-not $script:collapsed)
    $btnFold.Text = if ($script:collapsed) { '＋' } else { '—' }
    Update-PanelHeight
})

$btnClose.Add_Click({ $form.Close() })

$btnCopy.Add_Click({
    $d = $script:doc
    $lines = @()
    if ($d.goal) { $lines += "目标：$($d.goal)"; $lines += '' }
    $i = 1
    foreach ($s in $d.steps) {
        $m = switch ($s.status) { 'done' { '[x]' } 'doing' { '[>]' } default { '[ ]' } }
        $lines += "$m $i. $($s.text)"
        $i++
    }
    if ($d.notes -and $d.notes.Trim()) { $lines += ''; $lines += '备注：'; $lines += $d.notes.Trim() }
    $t = if ($lines.Count -gt 0) { $lines -join "`r`n" } else { '（空）' }
    try { [System.Windows.Forms.Clipboard]::SetText($t) } catch { }
})

$btnClear.Add_Click({
    $d = Get-Data
    $d.steps = @($d.steps | Where-Object { $_.status -ne 'done' })
    Save-Data $d
    $script:doc = $d
    Render
})

$btnReset.Add_Click({
    $r = [System.Windows.Forms.MessageBox]::Show('清空全部待办和速记？' + "`n" + '（目标也一并清除）', '确认', 'YesNo', 'Question')
    if ($r -eq 'Yes') {
        $d = New-EmptyData
        Save-Data $d
        $script:doc = $d
        Render
    }
})

$form.Add_LocationChanged({
    $now = Get-Date
    if (($now - $script:dirtyPos).TotalMilliseconds -gt 700) {
        $script:dirtyPos = $now
        Save-Pos
    }
})

$form.Add_FormClosing({
    Save-Pos
    $pf = "$($script:Data).pid"
    if (Test-Path $pf) { Remove-Item $pf -Force -ErrorAction SilentlyContinue }
    $script:timer.Stop()
})

# 快捷键：Ctrl+Enter 在输入框里也算添加；Esc 折叠
$form.Add_KeyDown({
    if ($_.KeyCode -eq 'Escape') {
        $script:collapsed = -not $script:collapsed
        Set-BodyVisible (-not $script:collapsed)
        $btnFold.Text = if ($script:collapsed) { '＋' } else { '—' }
        Update-PanelHeight
    }
})

# ---------------- 外部变更轮询 ----------------
function Check-External {
    if (-not (Test-Path $script:Data)) { return }
    try {
        $t = (Get-Item $script:Data).LastWriteTimeUtc
        if ($t -ne $script:stamp) {
            $script:stamp = $t
            $script:doc = Get-Data
            Render
        }
    } catch { }
}

$script:timer = New-Object System.Windows.Forms.Timer
$script:timer.Interval = 600
$script:timer.Add_Tick({ Check-External })
$script:timer.Start()

# ---------------- 启动 ----------------
Render
Set-BodyVisible $true
$form.Add_Shown({
    $form.Activate()
    $txtNew.Focus() | Out-Null
})
[System.Windows.Forms.Application]::Run($form)
