# act-task.ps1 -- user action entry points for the plan tab.
# Inline editing, note scrollbar and context menu helpers.
# Data changes live in data-mutate.ps1.

# ---------------- 内联编辑 ----------------
# 编辑框位置 = 行顶层坐标 - 当前滚动量。改字后行高会变，RenderAll 之后也要能重算。
function Set-EditBoxBounds([string]$id) {
    if (-not $script:rowTop.ContainsKey($id)) { return }
    $s = Get-StepById $id
    $isSub = $null -ne $s -and -not [string]::IsNullOrWhiteSpace([string]$s.parent)
    $indent = if ($isSub) { S 20 } else { 0 }
    $tw = $script:listW - $script:ScrollW - (S 42) - $indent
    if ($tw -lt (S 80)) { $tw = S 80 }
    $x = if ($isSub) { S 48 } else { S 28 }
    $y = [int]$script:rowTop[$id] - $script:scrollOffset
    $script:txtEdit.SetBounds($x, $y, $tw, (S 28))
}

# 结束当前编辑并提交。行内的 Panel / Label 都不可获得焦点，点它们编辑框收不到 Leave，
# 所以点击类事件里必须显式调一次，否则编辑框会一直停在原处。
function Stop-Edit {
    if ($script:editing) { Finish-Edit $true }
}

# 提交后不能立刻 RenderAll：调用点通常就在某个控件的点击回调里，马上销毁重建会把
# 这一次的双击 / Click 一起吃掉（双击另一条就编辑不了）。延后一拍再重建。
function Request-RenderAll {
    # Timer 上没有 IsDisposed 可判，取不到就直接同步渲染（初始化早期才会走到）
    if ($null -eq $script:renderTimer) { RenderAll; return }
    if ($script:renderPending) { return }
    $script:renderPending = $true
    $script:renderTimer.Stop()
    $script:renderTimer.Start()
}

function Start-Edit([string]$id) {
    if ($script:collapsed) { return }
    if (-not $script:rowTop.ContainsKey($id)) { return }
    $idx = Get-StepIndex $id
    if ($idx -lt 0) { return }
    $script:editing = $true
    $script:editId = $id
    $script:txtEdit.Text = $script:App.doc.steps[$idx].text
    Set-EditBoxBounds $id
    $script:txtEdit.Visible = $true
    $script:txtEdit.BringToFront()
    $script:txtEdit.Focus() | Out-Null
    $script:txtEdit.SelectionStart = $script:txtEdit.Text.Length
}

function Finish-Edit([bool]$commit) {
    if (-not $script:editing) { return }
    if ($script:editLock) { return }
    $script:editLock = $true
    try {
        $id = $script:editId
        $txt = $script:txtEdit.Text
        $script:editing = $false
        $script:editId = ''
        $script:txtEdit.Visible = $false
        if ($commit -and $id) {
            $t = $txt.Trim()
            if ([string]::IsNullOrWhiteSpace($t)) {
                Remove-Step $id
                return
            }
            $d = Get-NotepadData
            $changed = $false
            foreach ($s in $d.steps) {
                if ($s.id -eq $id -and $s.text -ne $t) { $s.text = $t; $changed = $true }
            }
            if ($changed) {
                Save-NotepadData $d
                $script:App.doc = $d
                # 这里可能正处在点击回调里，重建延后一拍，别把当前这次交互吃掉
                Request-RenderAll
            }
        }
    } finally { $script:editLock = $false }
}

function Update-NoteScroll {
    if ($null -eq $script:txtNote -or $script:txtNote.IsDisposed) { return }
    $availW = [Math]::Max(20, $script:txtNote.ClientSize.Width - 6)
    $bag = New-Object System.Drawing.Size($availW, 0)
    $need = [System.Windows.Forms.TextRenderer]::MeasureText(
        $script:txtNote.Text, $script:txtNote.Font, $bag,
        [System.Windows.Forms.TextFormatFlags]::WordBreak)
    $want = if ($need.Height -gt $script:txtNote.ClientSize.Height) { 'Vertical' } else { 'None' }
    if ($script:txtNote.ScrollBars.ToString() -ne $want) { $script:txtNote.ScrollBars = $want }
}

# ---------------- 右键菜单辅助 ----------------
function New-DarkMenu($m) {
    $m.BackColor = Cl $Pal.Bg2
    $m.ForeColor = Cl $Pal.Fg
    $m.ShowImageMargin = $false
    $m.ShowCheckMargin = $false
    $m.Font = $script:fSmall
    if ($null -ne $script:menuRenderer) { $m.Renderer = $script:menuRenderer }
    return $m
}

function New-MenuItem([string]$text) {
    $mi = New-Object System.Windows.Forms.ToolStripMenuItem
    $mi.Text = $text
    $mi.ForeColor = Cl $Pal.Fg
    $mi.BackColor = Cl $Pal.Bg2
    return $mi
}

function Get-MenuRowId {
    $sc = $script:cmsRow.SourceControl
    if ($null -eq $sc) { return '' }
    if ($null -eq $sc.Tag) { return '' }
    return [string]$sc.Tag
}
