# view-task.ps1 -- render layer for the plan tab.
# Reads $script:App.doc / $script:Ui only; never mutates data.

function Get-NextStatus([string]$cur) {
    switch ($cur) {
        'todo'  { return 'doing' }
        'doing' { return 'done' }
        default { return 'todo' }
    }
}

function Get-StepIndex([string]$id) {
    $arr = @($script:App.doc.steps)
    for ($i = 0; $i -lt $arr.Count; $i++) { if ($arr[$i].id -eq $id) { return $i } }
    return -1
}

function Get-StepById([string]$id) {
    foreach ($s in $script:App.doc.steps) { if ($s.id -eq $id) { return $s } }
    return $null
}

# 任务分级 1-4：数据层已归一化，这里只兜底（GUI 自己拼的对象可能没有 level）
function Get-StepLevel($s) {
    $v = 1
    try { $v = [Math]::Min(4, [Math]::Max(1, [int]$s.level)) } catch { }
    return $v
}

# 分级标记：2/3/4 级在编号前带 !、!!、!!!，与 addmany 行首前缀语法呼应
function Get-LevelMark([int]$lv) {
    switch ($lv) { 2 { '! ' } 3 { '!! ' } 4 { '!!! ' } default { '' } }
}

# 界面骨架当前皮肤跟随 doing 项的分级，状态本身住在 state-app.ps1 的 $script:Ui。
# 换肤只在等级变化时动控件；RenderStats 每次渲染都会调，等级没变时代价为零。
function Update-Skin {
    $lv = 1
    foreach ($s in @($script:App.doc.steps)) {
        if ($s.status -eq 'doing') { $lv = Get-StepLevel $s; break }
    }
    if ($lv -eq $script:Ui.skinLv) { return }
    $script:Ui.skinLv = $lv
    foreach ($skinKey in $WindowSkins[$lv].Keys) { $Pal[$skinKey] = $WindowSkins[$lv][$skinKey] }
    $skin = $LvSkin[$lv]
    $script:Ui.skinFg = $skin.fg
    $script:Ui.skinBg = $skin.bg
    $fg = Cl $skin.fg
    $bg = Cl $skin.bg
    # 强调类：进度条 / 插入线 / Tab 激活下划线
    $script:pbarFg.BackColor = $fg
    $script:dragLine.BackColor = $fg
    $script:tabLine.BackColor = $fg
    # 按钮骨架：添加按钮（两页）+ 底部三个操作按钮的底色与文字
    foreach ($b in @($script:btnAdd, $script:btnQAdd, $script:btnCopy, $script:btnClear, $script:btnReset)) {
        $b.BackColor = $bg
        $b.ForeColor = $fg
    }
    foreach ($ctl in @($form, $list, $content, $railPanel, $script:tabStrip, $gRight, $gBottom, $gCorner)) {
        if ($ctl) { $ctl.BackColor = Cl $Pal.Bg }
    }
    foreach ($ctl in @($bar, $picIcon, $signalPanel, $scroll)) { if ($ctl) { $ctl.BackColor = Cl $Pal.Bg2 } }
    foreach ($ctl in @($txtNew, $txtNote, $txtQNew, $txtEdit)) {
        $ctl.BackColor = Cl $Pal.Bg3
        $ctl.ForeColor = Cl $Pal.Fg
    }
    $lblTitle.ForeColor = Cl $Pal.Fg
    foreach ($ctl in @($lblBadge, $lblVersion, $btnMin, $btnMax, $btnClose)) { $ctl.ForeColor = Cl $Pal.Muted }
    foreach ($ctl in @($lblSec1, $lblSec2, $lblHint, $lblQSec, $lblQHint)) { $ctl.ForeColor = Cl $Pal.Dim }
    $sep1.BackColor = Cl $Pal.Line
    $pbarBg.BackColor = Cl $Pal.Bg3
    $thumb.BackColor = Cl $Pal.Muted
    Set-TabLook
    if ($script:activeTab -eq 'plan') {
        foreach ($rowId in @($script:Ui.rowCtl.Keys)) { Set-RowLook $rowId }
    } elseif ($script:Ui.rowCtl.Count -gt 0) {
        RenderQuickAll
    }
    $signalPanel.Invalidate()
    $railPanel.Invalidate()
}

# 显示编号不入库：一级按顶层顺序 1. / 二级按父项内顺序 1-
$script:topNo = @{}
$script:childNo = @{}

function Get-StepLabel([string]$id) {
    $s = Get-StepById $id
    if ($null -eq $s) { return '' }
    $mk = Get-LevelMark (Get-StepLevel $s)
    if ([string]::IsNullOrWhiteSpace([string]$s.parent)) {
        $n = if ($script:topNo.ContainsKey($id)) { $script:topNo[$id] } else { 1 }
        return ("{0}{1}. {2}" -f $mk, $n, $s.text)
    }
    $n = if ($script:childNo.ContainsKey($id)) { $script:childNo[$id] } else { 1 }
    return ("{0}{1}- {2}" -f $mk, $n, $s.text)
}

# 结构签名：只包含 id / text / level 与顺序。状态变化不改签名，因此不会触发整表重建。
function Get-StepSignature($d) {
    $parts = @()
    # parent / level 也算结构：父子关系或分级变化必须整表重建，否则编号缩进与配色会停留在旧值
    foreach ($s in @($d.steps)) {
        $parts += ("{0}|{1}={2}={3}" -f $s.id, ([string]$s.parent), $s.text, (Get-StepLevel $s))
    }
    return ($parts -join [char]1)
}

# ---------------- 顶部摘要 ----------------
function RenderStats {
    $d = $script:App.doc
    $total = @($d.steps).Count
    $doneN = @($d.steps | Where-Object { $_.status -eq 'done' }).Count
    $script:lblBadge.Text = "$doneN/$total"

    Update-Skin
    if ([string]::IsNullOrWhiteSpace($d.goal)) {
        $script:lblGoal.Text = '（未设定目标）'
        $script:lblGoal.ForeColor = Cl $Pal.Dim
    } else {
        $script:lblGoal.Text = $d.goal
        $script:lblGoal.ForeColor = Cl $script:Ui.skinFg
    }
    $script:pbarFg.BackColor = if ($total -gt 0 -and $doneN -eq $total) { Cl $Pal.Gold } else { Cl $script:Ui.skinFg }
    Sync-Progress

    if ($script:form.ActiveControl -ne $script:txtNote -and -not $script:editing) {
        $script:txtNote.Text = $d.notes
        Update-NoteScroll
    }
}

# ---------------- 单行的外观 ----------------
# 配色规则：每行按「写入规划时定下的等级」固定取色，与当前执行到哪一行无关。
#   L1 一般 → 默认灰阶（二级更暗）；L2 黄 / L3 橙红 / L4 紫，todo / doing / done 全程不变
# 状态只影响表达方式：done 加删除线并把颜色压暗一档，doing 加光条与呼吸。
function Set-RowLook([string]$id) {
    if (-not $script:Ui.rowCtl.ContainsKey($id)) { return }
    $s = Get-StepById $id
    if ($null -eq $s) { return }
    $c = $script:Ui.rowCtl[$id]
    $lv = Get-StepLevel $s
    $isSub = -not [string]::IsNullOrWhiteSpace([string]$s.parent)
    $ranked = ($lv -ge 2)

    $c.row.BackColor = if ($s.status -eq 'doing') { Cl $Pal.RowDoing } else { Cl $Pal.Bg }

    # 左侧光条：2 级以上常驻（待办暗色 / 进行中亮色 + 呼吸），1 级只在 doing 时亮
    if ($c.ContainsKey('bar') -and $null -ne $c.bar) {
        if ($s.status -eq 'doing') {
            $c.bar.Visible = $true
            $c.bar.BackColor = Cl (Get-LvColor $lv 'bright')
            Ensure-Anim
        } elseif ($ranked) {
            $c.bar.Visible = $true
            $c.bar.BackColor = Cl (Get-LvColor $lv 'dim')
        } else {
            $c.bar.Visible = $false
        }
    }

    # 圆点：颜色始终跟着行的等级，完成勾保持绿色
    switch ($s.status) {
        'done'  { $c.dot.Text = '✓'; $c.dot.ForeColor = Cl $Pal.Done }
        'doing' { $c.dot.Text = '◉'; $c.dot.ForeColor = Cl (Get-LvColor $lv 'bright') }
        default {
            $c.dot.Text = '○'
            $c.dot.ForeColor = if ($ranked) { Cl (Get-LvColor $lv 'bright') } else { Cl $Pal.Dim }
        }
    }

    $c.text.Font = if ($s.status -eq 'done') { $script:fStrike }
                   elseif ($isSub) { $script:fSmall }
                   else { $script:fBody }
    if ($ranked) {
        # 分级色全程不变；done 时压暗一半，仍能看出这一项原本是什么级别。
        # Mix-Color 直接返回 Color，不能再套 Cl（Cl 只接受 #RRGGBB 字符串）。
        $c.text.ForeColor = if ($s.status -eq 'done') {
            Mix-Color (Get-LvColor $lv 'bright') $Pal.Bg 0.55
        } else {
            Cl (Get-LvColor $lv 'bright')
        }
    } else {
        $c.text.ForeColor = if ($s.status -eq 'done') { Cl $Pal.Dim }
                            elseif ($s.status -eq 'doing') { Cl $Pal.Doing }
                            elseif ($isSub) { Cl $Pal.Dim }
                            else { Cl $Pal.Muted }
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
    if ($h -eq $script:App.dataHash) {
        # 内容哈希刻意不含 title / session，所以标题热改时哈希不变，这里单独跟上
        $script:App.doc.title = [string]$d.title
        return
    }

    $old = $script:App.doc
    $script:App.dataHash = $h
    $script:App.doc = $d

    if ((Get-StepSignature $old) -eq (Get-StepSignature $d)) {
        $changed = @()
        for ($i = 0; $i -lt @($d.steps).Count; $i++) {
            $a = $old.steps[$i]; $b = $d.steps[$i]
            if ($a.status -ne $b.status) { $changed += [string]$b.id }
        }
        RenderRow $changed
        # AI 侧把某项标成 done 也要有可见反馈，和本地点击走同一条动效入口
        foreach ($cid in $changed) {
            if ((Get-StepById $cid).status -eq 'done') { Start-DoneFx $cid }
        }
    } else {
        RenderAll
    }
}

# ---------------- 整表重建（只在数量/顺序/文字变化时调用） ----------------
function RenderAll {
    $script:renderAllCount++
    # 两页共用同一个视口 / 滚动条，按当前 Tab 决定渲染哪套行
    if ($script:activeTab -eq 'quick') { RenderStats; RenderQuickAll; return }
    $d = $script:App.doc
    RenderStats

    # 每次重建先按当前顺序算好显示编号，供行文字与复制全部共用
    $script:topNo = @{}
    $script:childNo = @{}
    $childCounters = @{}
    $t = 0
    foreach ($s in @($d.steps)) {
        $sid = [string]$s.id
        if ([string]::IsNullOrWhiteSpace([string]$s.parent)) {
            $t++
            $script:topNo[$sid] = $t
            $childCounters[$sid] = 0
        } else {
            $p = [string]$s.parent
            if (-not $childCounters.ContainsKey($p)) { $childCounters[$p] = 0 }
            $childCounters[$p]++
            $script:childNo[$sid] = $childCounters[$p]
        }
    }

    $script:Ui.content.SuspendLayout()
    foreach ($ctl in @($script:Ui.content.Controls)) {
        if ($ctl -ne $script:dragLine -and $ctl -ne $script:txtEdit) { $ctl.Dispose() }
    }
    $script:Ui.rowCtl = @{}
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
        $script:Ui.content.Controls.Add($emp)
    }

    # 自绘滚动条占据右侧 ScrollW，行宽要把它扣掉
    $rowW = $script:listW - $script:ScrollW - (S 6)
    $txW  = $rowW - (S 58)
    $ry = S 4

    foreach ($s in @($d.steps)) {
        $isSub = -not [string]::IsNullOrWhiteSpace([string]$s.parent)
        $indent = if ($isSub) { S 20 } else { 0 }
        $textW = $txW - $indent
        $txFont = if ($s.status -eq 'done') { $script:fStrike } elseif ($isSub) { $script:fSmall } else { $script:fBody }
        $needH = 0
        try {
            $needH = [System.Windows.Forms.TextRenderer]::MeasureText(
                (Get-StepLabel ([string]$s.id)), $txFont,
                (New-Object System.Drawing.Size($textW, (S 900))),
                [System.Windows.Forms.TextFormatFlags]::WordBreak).Height
        } catch { $needH = (S 18) }
        $rowInner = [Math]::Max((S 28), ($needH + (S 12)))

        $row = New-Object System.Windows.Forms.Panel
        $row.SetBounds((S 4), $ry, $rowW, $rowInner)
        $row.Tag = $s.id
        $row.Add_MouseDown({ Stop-Edit })
        Enable-DoubleBuffer $row
        $script:rowTop[$s.id] = $ry

        # 左侧光条：doing 状态呼吸点亮，其它状态隐藏
        $glow = New-Object System.Windows.Forms.Panel
        $glow.SetBounds(0, 0, (S 3), $rowInner)
        $glow.Visible = $false
        $row.Controls.Add($glow)

        $dot = New-Object System.Windows.Forms.Label
        $dot.TextAlign = 'MiddleCenter'
        $dot.Font = $script:fSym
        $dotY = [int](($rowInner - (S 20)) / 2)
        if ($dotY -lt (S 2)) { $dotY = S 2 }
        $dotX = if ($isSub) { S 22 } else { S 2 }
        $dot.SetBounds($dotX, $dotY, (S 20), (S 20))
        $dot.Cursor = 'Hand'
        $dot.Tag = $s.id
        $dot.Add_MouseDown({ Stop-Edit })
        $dot.Add_Click({
            $id = [string]$this.Tag
            $cur = 'todo'
            foreach ($it in $script:App.doc.steps) { if ($it.id -eq $id) { $cur = $it.status } }
            Set-StatusById $id (Get-NextStatus $cur)
        })

        $tx = New-Object System.Windows.Forms.Label
        $tx.Text = Get-StepLabel ([string]$s.id)
        # AutoEllipsis 为 true 会强制单行，长文字直接变省略号
        $tx.AutoEllipsis = $false
        $tx.AutoSize = $false
        $tx.TextAlign = 'MiddleLeft'
        $txX = if ($isSub) { S 48 } else { S 28 }
        $tx.SetBounds($txX, (S 4), $textW, ($rowInner - (S 8)))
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
            $p = $script:Ui.list.PointToClient([System.Windows.Forms.Cursor]::Position)
            $logicalY = $p.Y + $script:scrollOffset
            $n = @($script:App.doc.steps).Count
            $idx = $n - 1
            $lineY = S 4
            $acc = S 4
            for ($k = 0; $k -lt $n; $k++) {
                $sid = [string]$script:App.doc.steps[$k].id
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

        $script:Ui.content.Controls.Add($row)
        $script:Ui.rowCtl[$s.id] = @{ row = $row; dot = $dot; text = $tx; del = $dl; bar = $glow }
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
    $script:Ui.content.ResumeLayout()

    $script:scrollContentH = $ry
    # content 高度必须覆盖全部行，否则滚到底最后一行会被父面板裁掉一截
    $script:Ui.content.Height = [Math]::Max($script:Ui.list.ClientSize.Height, [int]$ry)
    # 行内容重建后滚动位置要收敛到合法范围
    if ($script:scrollOffset -gt ($ry - $script:Ui.list.ClientSize.Height)) {
        $script:scrollOffset = 0
        $script:Ui.content.Top = 0
        Set-ScrollOffset ($ry - $script:Ui.list.ClientSize.Height)
    }
    Update-Scrollbar
}

