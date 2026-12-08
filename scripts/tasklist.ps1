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

# 界面骨架当前皮肤：跟随 doing 项的分级。初值 = 1 级默认（橙 + Bg2）。
$script:skinLv = 0
$script:skinFg = '#F59E0B'
$script:skinBg = '#2B2F35'

# 换肤只在等级变化时动控件；RenderStats 每次渲染都会调，等级没变时代价为零。
function Update-Skin {
    $lv = 1
    foreach ($s in @($script:doc.steps)) {
        if ($s.status -eq 'doing') { $lv = Get-StepLevel $s; break }
    }
    if ($lv -eq $script:skinLv) { return }
    $script:skinLv = $lv
    foreach ($skinKey in $WindowSkins[$lv].Keys) { $Pal[$skinKey] = $WindowSkins[$lv][$skinKey] }
    $skin = $LvSkin[$lv]
    $script:skinFg = $skin.fg
    $script:skinBg = $skin.bg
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
        foreach ($rowId in @($script:rowCtl.Keys)) { Set-RowLook $rowId }
    } elseif ($script:rowCtl.Count -gt 0) {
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
    $d = $script:doc
    $total = @($d.steps).Count
    $doneN = @($d.steps | Where-Object { $_.status -eq 'done' }).Count
    $script:lblBadge.Text = "$doneN/$total"

    Update-Skin
    if ([string]::IsNullOrWhiteSpace($d.goal)) {
        $script:lblGoal.Text = '（未设定目标）'
        $script:lblGoal.ForeColor = Cl $Pal.Dim
    } else {
        $script:lblGoal.Text = $d.goal
        $script:lblGoal.ForeColor = Cl $script:skinFg
    }
    $script:pbarFg.BackColor = if ($total -gt 0 -and $doneN -eq $total) { Cl $Pal.Gold } else { Cl $script:skinFg }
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
    $lv = Get-StepLevel $s

    $c.row.BackColor = if ($s.status -eq 'doing') { Cl $Pal.RowDoing } else { Cl $Pal.Bg }
    # 左侧光条：只有 doing 行亮起，颜色由呼吸动画接管（暗端/亮端随分级）；其它状态隐藏
    if ($c.ContainsKey('bar') -and $null -ne $c.bar) {
        if ($s.status -eq 'doing') {
            $c.bar.Visible = $true
            $c.bar.BackColor = Cl (Get-LvColor $lv 'bright')
            Ensure-Anim
        } else {
            $c.bar.Visible = $false
        }
    }
    switch ($s.status) {
        'done'  { $c.dot.Text = '✓'; $c.dot.ForeColor = Cl $Pal.Done }
        'doing' { $c.dot.Text = '◉'; $c.dot.ForeColor = Cl $Pal.Doing }
        default { $c.dot.Text = '○'; $c.dot.ForeColor = Cl $Pal.Dim }
    }
    $isSub = -not [string]::IsNullOrWhiteSpace([string]$s.parent)
    if ($s.status -eq 'done') {
        $c.text.Font = $script:fStrike
        $c.text.ForeColor = Cl $Pal.Dim
    } elseif ($s.status -eq 'doing') {
        $c.text.Font = if ($isSub) { $script:fSmall } else { $script:fBody }
        # doing 文字：普通任务青色，2 级以上用分级色，让「正在做的危险活」一眼可辨
        $c.text.ForeColor = Cl (Get-LvColor $lv 'bright')
    } else {
        $c.text.Font = if ($isSub) { $script:fSmall } else { $script:fBody }
        # todo 文字：2 级以上用分级色，普通项保持原有灰阶（二级更暗）
        $fg = if ($lv -ge 2) { Get-LvColor $lv 'bright' }
              elseif ($isSub) { $Pal.Dim }
              else { $Pal.Muted }
        $c.text.ForeColor = Cl $fg
    }
}

# ---------------- 动效层 ----------------
# 纯 WinForms Timer，约 30fps；每帧只改颜色和宽度，不做局部图形重绘。
# 没有活动动效时 Timer 自动停掉，空闲零开销。

$script:flashMap = @{}                       # id -> 完成时刻（绿色闪光 600ms 渐隐）
$script:bannerStart = [DateTime]::MinValue   # 横幅出现时刻（约 2s 后淡出隐藏）
$script:bannerGold = $false
$script:pbarShown = -1                       # 进度条当前显示宽度，-1 表示还没初始化
$script:animPhaseTick = 0

function Enable-DoubleBuffer($ctl) {
    # Panel.DoubleBuffered 是 protected 属性，走反射打开，消除改色时的闪烁
    try {
        $pi = $ctl.GetType().GetProperty('DoubleBuffered', [System.Reflection.BindingFlags]'Instance,NonPublic,Public')
        if ($null -ne $pi) { $pi.SetValue($ctl, $true, $null) }
    } catch { }
}

function Mix-Color([string]$hexA, [string]$hexB, [double]$t) {
    if ($t -lt 0) { $t = 0 }; if ($t -gt 1) { $t = 1 }
    $a = [System.Drawing.ColorTranslator]::FromHtml($hexA)
    $b = [System.Drawing.ColorTranslator]::FromHtml($hexB)
    $r = [int]([Math]::Round($a.R + ($b.R - $a.R) * $t))
    $g = [int]([Math]::Round($a.G + ($b.G - $a.G) * $t))
    $bl = [int]([Math]::Round($a.B + ($b.B - $a.B) * $t))
    return [System.Drawing.Color]::FromArgb($r, $g, $bl)
}

function Ensure-Anim {
    if ($null -ne $script:animTimer -and -not $script:animTimer.Enabled) {
        $script:animTimer.Start()
    }
}

# 完成动效入口：绿色闪光 + 顶部横幅。本地点击和外部磁盘同步都会走这里。
function Start-DoneFx([string]$id) {
    $s = Get-StepById $id
    if ($null -eq $s) { return }
    $script:flashMap[$id] = [DateTime]::Now
    $total = @($script:doc.steps).Count
    $doneN = @($script:doc.steps | Where-Object { $_.status -eq 'done' }).Count
    if ($total -gt 0 -and $doneN -eq $total) {
        Show-Banner ("全部完成 {0}/{1} · {2}" -f $doneN, $total, $s.text) $true
    } else {
        Show-Banner ("✓ 已完成 · {0}" -f $s.text) $false
    }
    Ensure-Anim
}

function Show-Banner([string]$text, [bool]$gold) {
    if ($null -eq $script:banner -or $script:banner.IsDisposed) { return }
    $script:bannerStart = [DateTime]::Now
    $script:bannerGold = $gold
    $w = $script:listW - $script:ScrollW
    if ($w -lt (S 120)) { $w = S 120 }
    $script:banner.SetBounds(0, 0, $w, (S 24))
    $script:bannerLbl.SetBounds((S 10), 0, ($w - (S 16)), (S 24))
    $script:bannerLbl.Text = $text
    # 首帧直接落实色，等下一帧动画接管，避免闪一下默认底色
    if ($gold) {
        $script:banner.BackColor = Cl '#4D3B14'
        $script:bannerLbl.ForeColor = Cl $Pal.Gold
    } else {
        $script:banner.BackColor = Cl '#1E4D3C'
        $script:bannerLbl.ForeColor = Cl $Pal.Done
    }
    $script:banner.Visible = $true
    $script:banner.BringToFront()
}

function Update-Anim {
    $now = [DateTime]::Now
    $active = $false

    if ($script:collapsed -or $form.WindowState -eq [System.Windows.Forms.FormWindowState]::Minimized) {
        $script:animTimer.Stop()
        return
    }

    # 1) doing 呼吸：圆点与光条在该分级「暗端→亮端」之间正弦过渡（周期 1.8s）
    $phase = ($now.TimeOfDay.TotalMilliseconds % 1800) / 1800.0
    $sine = (1 - [Math]::Cos($phase * 2 * [Math]::PI)) / 2
    foreach ($s in @($script:doc.steps)) {
        if ($s.status -ne 'doing') { continue }
        $c = $script:rowCtl[[string]$s.id]
        if ($null -eq $c -or -not $c.ContainsKey('bar')) { continue }
        $lv = Get-StepLevel $s
        $col = Mix-Color (Get-LvColor $lv 'dim') (Get-LvColor $lv 'bright') $sine
        $c.dot.ForeColor = $col
        $c.bar.BackColor = $col
        $active = $true
    }

    # 2) done 闪光：行背景从绿底渐回正常底色，600ms 后恢复状态配色
    if ($script:flashMap.Count -gt 0) {
        $expired = @()
        foreach ($id in @($script:flashMap.Keys)) {
            $c = $script:rowCtl[$id]
            if ($null -eq $c) { $expired += $id; continue }
            $ms = ($now - [DateTime]$script:flashMap[$id]).TotalMilliseconds
            if ($ms -ge 600) {
                $expired += $id
                Set-RowLook $id
            } else {
                $c.row.BackColor = Mix-Color '#2A6B4F' $Pal.Bg ($ms / 600.0)
                $active = $true
            }
        }
        foreach ($id in $expired) { $script:flashMap.Remove($id) }
    }

    # 3) 横幅：前 1.4s 实色，最后 0.6s 渐隐到背景色后隐藏
    if ($script:banner.Visible) {
        $ms = ($now - $script:bannerStart).TotalMilliseconds
        if ($ms -ge 2000) {
            $script:banner.Visible = $false
        } else {
            $active = $true
            if ($script:bannerGold) {
                $f = Mix-Color $Pal.Gold $Pal.Dim ([Math]::Max(0, ($ms - 1400)) / 600.0)
                $bg = Mix-Color '#4D3B14' $Pal.Bg ([Math]::Max(0, ($ms - 1400)) / 600.0)
            } else {
                $f = Mix-Color $Pal.Done $Pal.Dim ([Math]::Max(0, ($ms - 1400)) / 600.0)
                $bg = Mix-Color '#1E4D3C' $Pal.Bg ([Math]::Max(0, ($ms - 1400)) / 600.0)
            }
            $script:bannerLbl.ForeColor = $f
            $script:banner.BackColor = $bg
        }
    }

    # 4) 进度条平滑：每帧向目标宽度靠近一截
    if ($script:pbarShown -ge 0 -and $null -ne $script:pbarFg) {
        $target = [int]$script:pbarTarget
        $cur = [int]$script:pbarShown
        if ($cur -ne $target) {
            $step = [Math]::Max(1, [Math]::Abs($target - $cur) / 6)
            $cur = if ($cur -lt $target) { [Math]::Min($target, ($cur + $step)) } else { [Math]::Max($target, ($cur - $step)) }
            $cur = [int]$cur
            $script:pbarFg.Width = $cur
            $script:pbarShown = $cur
            $active = $true
        }
    }

    if (-not $active) { $script:animTimer.Stop() }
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
    $d = $script:doc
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
            foreach ($it in $script:doc.steps) { if ($it.id -eq $id) { $cur = $it.status } }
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
        $script:rowCtl[$s.id] = @{ row = $row; dot = $dot; text = $tx; del = $dl; bar = $glow }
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
    if ($st -eq 'done') { Start-DoneFx $id }
}

function Add-Step([string]$text) {
    if ([string]::IsNullOrWhiteSpace($text)) { return }
    $d = Get-NotepadData
    $hasDoing = @($d.steps | Where-Object { $_.status -eq 'doing' }).Count -gt 0
    $st = if ($hasDoing) { 'todo' } else { 'doing' }
    $sid = [guid]::NewGuid().ToString('N').Substring(0, 6)
    $d.steps = @($d.steps) + @([pscustomobject]@{ id = $sid; text = $text.Trim(); status = $st; parent = ''; level = 1 })
    Save-NotepadData $d
    $script:doc = $d
    RenderAll
    Scroll-ToBottom
}

# 一级块 = 该项 + 紧跟其后的所有子项；二级块只含自己，同级约束靠 parent 比对。
function Get-BlockRange($arr, [int]$index) {
    $item = $arr[$index]
    $parent = [string]$item.parent
    $start = $index
    $end = $index
    if ([string]::IsNullOrWhiteSpace($parent)) {
        while (($end + 1) -lt $arr.Count -and [string]$arr[$end + 1].parent -eq $item.id) { $end++ }
    }
    return @{ start = $start; end = $end; parent = $parent; count = ($end - $start + 1) }
}

function Move-Step([string]$id, [int]$toIdx) {
    $d = Get-NotepadData
    $arr = @($d.steps)
    $from = -1
    for ($i = 0; $i -lt $arr.Count; $i++) { if ($arr[$i].id -eq $id) { $from = $i; break } }
    if ($from -lt 0 -or $toIdx -lt 0 -or $toIdx -ge $arr.Count) { return }
    $src = Get-BlockRange $arr $from
    $dst = Get-BlockRange $arr $toIdx
    # 只允许同级内排序：一级不能拖进子项，子项也不能拖到别的父项下
    if ($src.parent -ne $dst.parent) { return }
    if ($toIdx -ge $src.start -and $toIdx -le $src.end) { return }

    $block = @()
    for ($i = $src.start; $i -le $src.end; $i++) { $block += $arr[$i] }
    $out = New-Object System.Collections.ArrayList
    for ($i = 0; $i -lt $arr.Count; $i++) {
        if ($i -ge $src.start -and $i -le $src.end) { continue }
        [void]$out.Add($arr[$i])
    }
    $origInsert = if ($dst.start -gt $src.end) { $dst.end + 1 } else { $dst.start }
    $insertAt = if ($origInsert -gt $src.end) { $origInsert - $block.Count } else { $origInsert }
    if ($insertAt -lt 0) { $insertAt = 0 }
    if ($insertAt -gt $out.Count) { $insertAt = $out.Count }
    foreach ($it in $block) { $out.Insert($insertAt, $it); $insertAt++ }

    $d.steps = @($out.ToArray())
    Save-NotepadData $d
    $script:doc = $d
    RenderAll
}

function Remove-Step([string]$id) {
    $d = Get-NotepadData
    $target = @($d.steps | Where-Object { $_.id -eq $id })
    if ($target.Count -eq 0) { return }
    $drop = @($id)
    if ([string]::IsNullOrWhiteSpace([string]$target[0].parent)) {
        $drop += @($d.steps | Where-Object { [string]$_.parent -eq $id } | ForEach-Object { [string]$_.id })
    }
    $d.steps = @($d.steps | Where-Object { $drop -notcontains $_.id })
    Save-NotepadData $d
    $script:doc = $d
    RenderAll
}

function Clear-Done {
    $d = Get-NotepadData
    $removedParents = @()
    foreach ($s in $d.steps) {
        if ([string]::IsNullOrWhiteSpace([string]$s.parent) -and $s.status -eq 'done') { $removedParents += [string]$s.id }
    }
    $keep = @()
    foreach ($s in $d.steps) {
        if ($s.status -eq 'done') { continue }
        if (-not [string]::IsNullOrWhiteSpace([string]$s.parent) -and $removedParents -contains [string]$s.parent) { continue }
        $keep += $s
    }
    $d.steps = $keep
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
    $all = @($d.steps)
    $top = @($all | Where-Object { [string]::IsNullOrWhiteSpace([string]$_.parent) })
    $i = 1
    foreach ($s in $top) {
        $m = switch ($s.status) { 'done' { '[x]' } 'doing' { '[>]' } default { '[ ]' } }
        $lines += "$m $i. $($s.text)"
        $children = @($all | Where-Object { [string]$_.parent -eq $s.id })
        $j = 1
        foreach ($c in $children) {
            $cm = switch ($c.status) { 'done' { '[x]' } 'doing' { '[>]' } default { '[ ]' } }
            $lines += "    $cm $j- $($c.text)"
            $j++
        }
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
