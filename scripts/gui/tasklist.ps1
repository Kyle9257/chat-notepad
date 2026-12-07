# 待办列表层：行渲染、增量状态更新、排序、编辑、右键菜单动作。
# 只放函数定义；控件创建与事件绑定由 main.ps1 在窗体就绪后完成。

function Get-NextStatus([string]$cur) {
    switch ($cur) {
        'todo'  { return 'doing' }
        'doing' { return 'done' }
        default { return 'todo' }
    }
}

function Get-StepIndex([string]$id) {
    $arr = @($script:doc.steps)
    for ($i = 0; $i -lt $arr.Count; $i++) { if ($arr[$i].id -eq $id) { return $i } }
    return -1
}

function Get-StepById([string]$id) {
    foreach ($s in $script:doc.steps) { if ($s.id -eq $id) { return $s } }
    return $null
}

# 结构签名：只包含 id / text 与顺序。状态变化不改签名，因此不会触发整表重建。
function Get-StepSignature($d) {
    $parts = @()
    foreach ($s in @($d.steps)) { $parts += ("{0}={1}" -f $s.id, $s.text) }
    return ($parts -join [char]1)
}

# ---------------- 顶部摘要 ----------------
function RenderStats {
    $d = $script:doc
    $total = @($d.steps).Count
    $doneN = @($d.steps | Where-Object { $_.status -eq 'done' }).Count
    $script:lblBadge.Text = "$doneN/$total"

    if ([string]::IsNullOrWhiteSpace($d.goal)) {
        $script:lblGoal.Text = '（未设定目标）'
        $script:lblGoal.ForeColor = Cl $Pal.Dim
    } else {
        $script:lblGoal.Text = $d.goal
        $script:lblGoal.ForeColor = Cl $Pal.Accent
    }
    $script:pbarFg.BackColor = if ($total -gt 0 -and $doneN -eq $total) { Cl $Pal.Done } else { Cl $Pal.Accent }
    Sync-Progress

    if ($script:form.ActiveControl -ne $script:txtNote -and -not $script:editing) {
        $script:txtNote.Text = $d.notes
        Update-NoteScroll
    }
}

# ---------------- 单行的外观 ----------------
function Set-RowLook([string]$id) {
    if (-not $script:rowCtl.ContainsKey($id)) { return }
    $s = Get-StepById $id
    if ($null -eq $s) { return }
    $c = $script:rowCtl[$id]

    $c.row.BackColor = if ($s.status -eq 'doing') { Cl '#2B3341' } else { Cl $Pal.Bg }
    switch ($s.status) {
        'done'  { $c.dot.Text = '✓'; $c.dot.ForeColor = Cl $Pal.Done }
        'doing' { $c.dot.Text = '◉'; $c.dot.ForeColor = Cl $Pal.Accent }
        default { $c.dot.Text = '○'; $c.dot.ForeColor = Cl $Pal.Dim }
    }
    if ($s.status -eq 'done') {
        $c.text.Font = $script:fStrike
        $c.text.ForeColor = Cl $Pal.Dim
    } elseif ($s.status -eq 'doing') {
        $c.text.Font = $script:fBody
        $c.text.ForeColor = Cl $Pal.Fg
    } else {
        $c.text.Font = $script:fBody
        $c.text.ForeColor = Cl $Pal.Muted
    }
}

# 增量更新：只改指定行的颜色/字体/圆点，不销毁重建任何控件。
function RenderRow([string[]]$ids) {
    $script:renderRowCount++
    foreach ($id in $ids) { if ($id) { Set-RowLook $id } }
    RenderStats
}

# 判断外部改动是「纯状态切换」还是「结构变化」，前者走增量路径
function Sync-FromDisk {
    $d = Get-NotepadData
    $h = Get-DataHash $d
    if ($h -eq $script:dataHash) {
        # 内容哈希刻意不含 title / session，所以标题热改时哈希不变，这里单独跟上
        $script:doc.title = [string]$d.title
        return
    }

    $old = $script:doc
    $script:dataHash = $h
    $script:doc = $d

    if ((Get-StepSignature $old) -eq (Get-StepSignature $d)) {
        $changed = @()
        for ($i = 0; $i -lt @($d.steps).Count; $i++) {
            $a = $old.steps[$i]; $b = $d.steps[$i]
            if ($a.status -ne $b.status) { $changed += [string]$b.id }
        }
        RenderRow $changed
    } else {
        RenderAll
    }
}

# ---------------- 整表重建（只在数量/顺序/文字变化时调用） ----------------
function RenderAll {
    $script:renderAllCount++
    # 两页共用同一个视口 / 滚动条，按当前 Tab 决定渲染哪套行
    if ($script:activeTab -eq 'quick') { RenderQuickAll; return }
    $d = $script:doc
    RenderStats

    $script:content.SuspendLayout()
    foreach ($ctl in @($script:content.Controls)) {
        if ($ctl -ne $script:dragLine -and $ctl -ne $script:txtEdit) { $ctl.Dispose() }
    }
    $script:rowCtl = @{}
    $script:rowTop = @{}
    $script:rowHMap = @{}
    $script:lastRow = $null

    if (@($d.steps).Count -eq 0) {
        $emp = New-Object System.Windows.Forms.Label
        $emp.Text = '把当前问题的排查步骤写进来'
        $emp.ForeColor = Cl $Pal.Dim
        $emp.Font = $script:fSmall
        $emp.SetBounds((S 18), (S 10), (S 280), (S 22))
        $emp.AutoSize = $false
        $script:content.Controls.Add($emp)
    }

    # 自绘滚动条占据右侧 ScrollW，行宽要把它扣掉
    $rowW = $script:listW - $script:ScrollW - (S 6)
    $txW  = $rowW - (S 58)
    $ry = S 4

    foreach ($s in @($d.steps)) {
        $txFont = if ($s.status -eq 'done') { $script:fStrike } else { $script:fBody }
        $needH = 0
        try {
            $needH = [System.Windows.Forms.TextRenderer]::MeasureText(
                [string]$s.text, $txFont,
                (New-Object System.Drawing.Size($txW, (S 900))),
                [System.Windows.Forms.TextFormatFlags]::WordBreak).Height
        } catch { $needH = (S 18) }
        $rowInner = [Math]::Max((S 28), ($needH + (S 12)))

        $row = New-Object System.Windows.Forms.Panel
        $row.SetBounds((S 4), $ry, $rowW, $rowInner)
        $row.Tag = $s.id
        $row.Add_MouseDown({ Stop-Edit })
        $script:rowTop[$s.id] = $ry

        $dot = New-Object System.Windows.Forms.Label
        $dot.TextAlign = 'MiddleCenter'
        $dot.Font = $script:fSym
        $dotY = [int](($rowInner - (S 20)) / 2)
        if ($dotY -lt (S 2)) { $dotY = S 2 }
        $dot.SetBounds((S 2), $dotY, (S 20), (S 20))
        $dot.Cursor = 'Hand'
        $dot.Tag = $s.id
        $dot.Add_MouseDown({ Stop-Edit })
        $dot.Add_Click({
            $id = [string]$this.Tag
            $cur = 'todo'
            foreach ($it in $script:doc.steps) { if ($it.id -eq $id) { $cur = $it.status } }
            Set-StatusById $id (Get-NextStatus $cur)
        })

        $tx = New-Object System.Windows.Forms.Label
        $tx.Text = $s.text
        # AutoEllipsis 为 true 会强制单行，长文字直接变省略号
        $tx.AutoEllipsis = $false
        $tx.AutoSize = $false
        $tx.TextAlign = 'MiddleLeft'
        $tx.SetBounds((S 28), (S 4), $txW, ($rowInner - (S 8)))
        $tx.Cursor = 'Hand'
        $tx.Tag = $s.id

        # 文字区：按住拖动超过 6px 进入排序，双击进编辑。单击文字不切状态（切状态走左侧圆点）。
        $tx.Add_MouseDown({
            Stop-Edit
            if ([System.Windows.Forms.Control]::MouseButtons -ne [System.Windows.Forms.MouseButtons]::Left) { return }
            $script:dragId = [string]$this.Tag
            $script:dragStartY = [System.Windows.Forms.Cursor]::Position.Y
            $script:dragging = $false
            $script:dragTarget = -1
            $this.Capture = $true
        })
        $tx.Add_MouseMove({
            if ($script:dragId -ne [string]$this.Tag) { return }
            if ([System.Windows.Forms.Control]::MouseButtons -eq [System.Windows.Forms.MouseButtons]::None) { return }
            $dy = [Math]::Abs([System.Windows.Forms.Cursor]::Position.Y - $script:dragStartY)
            if (-not $script:dragging -and $dy -lt (S 6)) { return }
            $script:dragging = $true
            $p = $script:list.PointToClient([System.Windows.Forms.Cursor]::Position)
            $logicalY = $p.Y + $script:scrollOffset
            $n = @($script:doc.steps).Count
            $idx = $n - 1
            $lineY = S 4
            $acc = S 4
            for ($k = 0; $k -lt $n; $k++) {
                $sid = [string]$script:doc.steps[$k].id
                $h = [int]$script:rowHMap[$sid]
                if ($h -le 0) { $h = S 32 }
                if ($logicalY -lt ($acc + ($h / 2))) { $idx = $k; $lineY = $acc; break }
                $acc += $h
                $lineY = $acc
                $idx = $k
            }
            if ($logicalY -ge $acc) { $idx = $n - 1; $lineY = $acc }
            if ($idx -lt 0) { $idx = 0 }
            if ($idx -gt $n - 1) { $idx = $n - 1 }
            $script:dragTarget = $idx
            $script:dragLine.SetBounds(0, $lineY, ($script:listW - $script:ScrollW), (S 2))
            $script:dragLine.Visible = $true
            $script:dragLine.BringToFront()
        })
        $tx.Add_MouseUp({
            $this.Capture = $false
            $script:dragLine.Visible = $false
            $wasDrag = $script:dragging
            $tid = $script:dragTarget
            $id = $script:dragId
            $script:dragging = $false
            $script:dragId = ''
            $script:dragTarget = -1
            if ($wasDrag -and $tid -ge 0 -and $id) { Move-Step $id $tid }
        })
        $tx.Add_DoubleClick({ Start-Edit ([string]$this.Tag) })

        $dl = New-Object System.Windows.Forms.Label
        $dl.Text = '×'
        $dl.TextAlign = 'MiddleCenter'
        $dl.Font = $script:fSym
        $dl.SetBounds(($rowW - (S 26)), (S 2), (S 22), (S 22))
        $dl.Cursor = 'Hand'
        $dl.Tag = $s.id
        $dl.Add_MouseDown({ Stop-Edit })
        $dl.Add_MouseEnter({ $this.ForeColor = (Cl $Pal.Danger) })
        $dl.Add_MouseLeave({ $this.ForeColor = (Cl $Pal.Dim) })
        $dl.Add_Click({ Remove-Step ([string]$this.Tag) })

        $row.Controls.Add($dot)
        $row.Controls.Add($tx)
        $row.Controls.Add($dl)
        $row.ContextMenuStrip = $script:cmsRow
        $dot.ContextMenuStrip = $script:cmsRow
        $tx.ContextMenuStrip = $script:cmsRow

        $script:content.Controls.Add($row)
        $script:rowCtl[$s.id] = @{ row = $row; dot = $dot; text = $tx; del = $dl }
        $script:lastRow = $row
        $script:rowHMap[$s.id] = $rowInner + (S 2)
        $ry += $rowInner + (S 2)
    }

    # 统一在这里套用状态配色，创建时就对，省掉一次二次遍历
    foreach ($s in @($d.steps)) { Set-RowLook ([string]$s.id) }

    # 行重建后行高可能变了（改过文字 / 缩放字号），编辑框要跟着重算位置
    if ($script:txtEdit -and $script:txtEdit.Visible) {
        if ($script:editing -and $script:editId) { Set-EditBoxBounds $script:editId }
        $script:txtEdit.BringToFront()
    }
    # 重建把行控件换了，正在进行的拖拽已经没有意义，连同插入线一起收掉，免得残留
    if ($script:dragging) {
        $script:dragging = $false
        $script:dragId = ''
        $script:dragTarget = -1
        $script:dragLine.Visible = $false
    }
    $script:content.ResumeLayout()

    $script:scrollContentH = $ry
    # content 高度必须覆盖全部行，否则滚到底最后一行会被父面板裁掉一截
    $script:content.Height = [Math]::Max($script:list.ClientSize.Height, [int]$ry)
    # 行内容重建后滚动位置要收敛到合法范围
    if ($script:scrollOffset -gt ($ry - $script:list.ClientSize.Height)) {
        $script:scrollOffset = 0
        $script:content.Top = 0
        Set-ScrollOffset ($ry - $script:list.ClientSize.Height)
    }
    Update-Scrollbar
}

# ---------------- 数据变更入口 ----------------
function Set-StatusById([string]$id, [string]$st) {
    $d = Get-NotepadData
    $affected = @()
    if ($st -eq 'doing') {
        foreach ($s in $d.steps) {
            if ($s.status -eq 'doing' -and $s.id -ne $id) { $s.status = 'todo'; $affected += [string]$s.id }
        }
    }
    foreach ($s in $d.steps) {
        if ($s.id -eq $id) { $s.status = $st; $affected += [string]$s.id }
    }
    Save-NotepadData $d
    $script:doc = $d
    RenderRow $affected
}

function Add-Step([string]$text) {
    if ([string]::IsNullOrWhiteSpace($text)) { return }
    $d = Get-NotepadData
    $hasDoing = @($d.steps | Where-Object { $_.status -eq 'doing' }).Count -gt 0
    $st = if ($hasDoing) { 'todo' } else { 'doing' }
    $sid = [guid]::NewGuid().ToString('N').Substring(0, 6)
    $d.steps = @($d.steps) + @([pscustomobject]@{ id = $sid; text = $text.Trim(); status = $st })
    Save-NotepadData $d
    $script:doc = $d
    RenderAll
    Scroll-ToBottom
}

function Move-Step([string]$id, [int]$toIdx) {
    $d = Get-NotepadData
    $arr = @($d.steps)
    $from = -1
    for ($i = 0; $i -lt $arr.Count; $i++) { if ($arr[$i].id -eq $id) { $from = $i; break } }
    if ($from -lt 0) { return }
    $toIdx = [Math]::Max(0, [Math]::Min($toIdx, $arr.Count - 1))
    if ($toIdx -eq $from) { return }
    $item = $arr[$from]
    $out = New-Object System.Collections.ArrayList
    for ($i = 0; $i -lt $arr.Count; $i++) {
        if ($i -eq $from) { continue }
        [void]$out.Add($arr[$i])
    }
    $out.Insert([Math]::Min($toIdx, $out.Count), $item)
    $d.steps = @($out.ToArray())
    Save-NotepadData $d
    $script:doc = $d
    RenderAll
}

function Remove-Step([string]$id) {
    $d = Get-NotepadData
    $d.steps = @($d.steps | Where-Object { $_.id -ne $id })
    Save-NotepadData $d
    $script:doc = $d
    RenderAll
}

function Clear-Done {
    $d = Get-NotepadData
    $d.steps = @($d.steps | Where-Object { $_.status -ne 'done' })
    Save-NotepadData $d
    $script:doc = $d
    RenderAll
}

function Reset-All {
    $r = [System.Windows.Forms.MessageBox]::Show('清空全部待办和速记？' + "`n" + '（目标也一并清除）', '确认', 'YesNo', 'Question')
    if ($r -eq 'Yes') {
        $d = New-EmptyData
        Save-NotepadData $d
        $script:doc = $d
        RenderAll
    }
}

function Copy-All {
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
}

# ---------------- 内联编辑 ----------------
# 编辑框位置 = 行顶层坐标 - 当前滚动量。改字后行高会变，RenderAll 之后也要能重算。
function Set-EditBoxBounds([string]$id) {
    if (-not $script:rowTop.ContainsKey($id)) { return }
    $tw = $script:listW - $script:ScrollW - (S 42)
    if ($tw -lt (S 80)) { $tw = S 80 }
    $y = [int]$script:rowTop[$id] - $script:scrollOffset
    $script:txtEdit.SetBounds((S 28), $y, $tw, (S 28))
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
    $script:txtEdit.Text = $script:doc.steps[$idx].text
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
                $script:doc = $d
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
