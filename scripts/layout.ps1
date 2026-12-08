# 布局层：界面状态持久化、响应式定位、折叠与字号缩放。
# 依赖 theme.ps1 的 S()/字体，以及主脚本创建的控件变量。

function Save-UiState {
    try {
        $x = $script:form.Left
        $y = $script:form.Top
        $w = $script:W
        $h = $script:H
        $cv = if ($script:collapsed) { 1 } else { 0 }
        $z = $script:Zoom.ToString($script:inv)
        [System.IO.File]::WriteAllText($script:stateFile, "$x,$y,$w,$h,$cv,$z", $script:enc0)
    } catch { }
}


function Update-FormRegion {
    if ($script:collapsed) {
        $form.Region = $null
        return
    }
    $rp = New-Object System.Drawing.Drawing2D.GraphicsPath
    $rr = S 10
    $rw = $script:W - 1
    $rh = $script:H - 1
    $rp.AddArc(0, 0, $rr, $rr, 180, 90)
    $rp.AddArc($rw - $rr, 0, $rr, $rr, 270, 90)
    $rp.AddArc($rw - $rr, $rh - $rr, $rr, $rr, 0, 90)
    $rp.AddArc(0, $rh - $rr, $rr, $rr, 90, 90)
    $rp.CloseFigure()
    $form.Region = New-Object System.Drawing.Region($rp)
}

# 标题栏单独排布：右侧从右往左 close → fold → badge → tag → title（弹性占剩余宽度）。
# 折叠态窗口高度变化但宽度不变，所以折叠时也要能单独调用这里。
function Set-BarLayout {
    $W = $script:W
    $grid = $script:Grip
    $btnW = S 22
    $closeX = $W - $grid - $btnW - (S 10)
    $foldX  = $closeX - $btnW - (S 6)
    $badgeW = S 54
    $badgeX = $foldX - $badgeW - (S 8)
    $tagW   = S 40
    $tagX   = $badgeX - $tagW - (S 6)
    # 技能图标占标题栏左侧，标题随之右移；图标缺失时标题回到原位
    # 透明底字迹拉宽后约 1.86:1，Zoom 模式下高度撑满标题栏
    $iconS = S 34
    $iconW = (S 34) + (S 29)
    $titleX = S 14
    if ($script:picIcon -and $script:picIcon.Image) {
        $script:picIcon.SetBounds((S 10), (S 3), $iconW, $iconS)
        $titleX = (S 10) + $iconW + (S 8)
    }
    $titleW = $tagX - $titleX - (S 6)
    if ($titleW -lt (S 60)) { $titleW = S 60 }

    $bar.SetBounds(0, 0, $W, (S 40))
    $lblTitle.SetBounds($titleX, (S 10), $titleW, (S 21))
    $lblTag.SetBounds($tagX, (S 12), $tagW, (S 18))
    $lblBadge.SetBounds($badgeX, (S 12), $badgeW, (S 18))
    $btnFold.SetBounds($foldX, (S 9), $btnW, $btnW)
    $btnClose.SetBounds($closeX, (S 9), $btnW, $btnW)
}

function Set-TabLayout {
    $pad = S 14
    $tabW = S 118
    $script:tabStrip.SetBounds(0, (S 40), $script:W, (S 30))
    $script:tabPlan.SetBounds($pad, 0, $tabW, (S 30))
    $script:tabQuick.SetBounds(($pad + $tabW + (S 6)), 0, $tabW, (S 30))
    Set-TabLook
}

function Apply-Layout {
    Set-BarLayout
    if ($script:collapsed) { return }
    $W = $script:W
    $H = $script:H
    $grid = $script:Grip
    $pad = S 14
    $barH = S 40
    $tabH = S 30
    $inner = $W - (2 * $pad) - $grid
    $rowH = S 32

    $script:Pad = $pad
    $script:BarH = $barH
    $script:RowH = $rowH

    Set-TabLayout
    $bodyTop = $barH + $tabH + (S 6)

    # 底部自下而上
    $footH = S 28
    $footY = $H - $grid - (S 4) - $footH
    $pbarY = $footY - (S 10)
    $noteBottom = $pbarY - (S 10)

    $addH = S 28
    $noteLblH = S 18
    $listGap = S 6
    $noteGap = S 6
    $lblGap = S 2

    if ($script:activeTab -eq 'quick') {
        # 页2：列表占满主体，添加行贴在底部
        $lblQSec.SetBounds($pad, $bodyTop, (S 190), (S 18))
        $lblQHint.SetBounds(($pad + (S 196)), $bodyTop, ($inner - (S 196)), (S 18))
        $listTop = $bodyTop + (S 18) + (S 2)
        $qAddH = S 46
        $qAddY = $H - $grid - (S 8) - $qAddH
        $listH = $qAddY - (S 6) - $listTop
        if ($listH -lt (S 100)) { $listH = S 100 }
        $txtQNew.SetBounds($pad, $qAddY, ($inner - (S 42)), $qAddH)
        $btnQAdd.SetBounds($W - $grid - (S 38), $qAddY, (S 32), $qAddH)
    } else {
        # 页1：list → gap → 添加行 → gap → 速记标题 → gap → 速记框
        $lblGoal.SetBounds($pad, $bodyTop, $inner, (S 38))
        $y = $bodyTop + (S 38) + (S 4)
        $sep1.SetBounds($pad, $y, $inner, 1)
        $y += (S 6)
        $lblSec1.SetBounds($pad, $y, (S 140), (S 18))
        $y += (S 18) + (S 2)
        $listTop = $y

        $flex = $noteBottom - $listTop - ($listGap + $addH + $noteGap + $noteLblH + $lblGap)
        if ($flex -lt (S 120)) { $flex = S 120 }
        $listH = [int]($flex * 0.62)
        $noteH = $flex - $listH

        $addY = $listTop + $listH + $listGap
        $txtNew.SetBounds($pad, $addY, ($inner - (S 42)), $addH)
        $btnAdd.SetBounds($W - $grid - (S 38), $addY, (S 32), $addH)

        $noteLblY = $addY + $addH + $noteGap
        $lblSec2.SetBounds($pad, $noteLblY, (S 70), $noteLblH)
        $txtNote.SetBounds($pad, ($noteLblY + $noteLblH + $lblGap), $inner, $noteH)

        $script:pbarW = $inner
        $pbarBg.SetBounds($pad, $pbarY, $inner, (S 5))
        $pbarFg.Top = $pbarY
        $pbarFg.Left = $pad
        $pbarFg.Height = (S 5)

        $gap = S 6
        $bw1 = [int]($inner * 0.26)
        $bw2 = [int]($inner * 0.26)
        $bw3 = [int]($inner * 0.18)
        $bx = $pad
        $btnCopy.SetBounds($bx, $footY, $bw1, $footH); $bx += $bw1 + $gap
        $btnClear.SetBounds($bx, $footY, $bw2, $footH); $bx += $bw2 + $gap
        $btnReset.SetBounds($bx, $footY, $bw3, $footH); $bx += $bw3 + $gap
        $hintW = $pad + $inner - $bx
        $lblHint.Visible = ($hintW -gt (S 62))
        if ($lblHint.Visible) { $lblHint.SetBounds($bx, ($footY + (S 3)), $hintW, (S 18)) }
    }

    $script:listW = $W - $grid
    $list.SetBounds(0, $listTop, $script:listW, $listH)
    # 内容区扣掉自绘滚动条宽度；滚动条压在右侧上层。
    # content 高度必须覆盖全部行，不能只等于视口高度：行超出 content 边界时，
    # 滚到底最后一行会被父面板裁掉一截。高度取「视口」与「已有内容」的较大值。
    $contentH = [Math]::Max($listH, [int]$script:scrollContentH)
    $content.SetBounds(0, 0, ($script:listW - $script:ScrollW), $contentH)
    $scroll.SetBounds(($script:listW - $script:ScrollW), 0, $script:ScrollW, $listH)
    Update-Scrollbar

    # 右侧缩放手柄从 Tab 条下方开始，避免盖住 Tab 条右端留下一道深色竖条
    $gRight.SetBounds($W - $grid, ($barH + $tabH), $grid, $H - $barH - $tabH - $grid)
    $gBottom.SetBounds(0, $H - $grid, $W - $grid, $grid)
    $gCorner.SetBounds($W - $grid, $H - $grid, $grid, $grid)

    if ($script:activeTab -eq 'plan') { Sync-Progress }
}

function Sync-Progress {
    if ($script:collapsed) { return }
    $pct = 0.0
    $total = @($script:doc.steps).Count
    if ($total -gt 0) {
        $doneN = @($script:doc.steps | Where-Object { $_.status -eq 'done' }).Count
        $pct = [double]$doneN / [double]$total
    }
    $script:pbarTarget = [int]($script:pbarW * $pct)
    if ($script:pbarShown -lt 0) {
        # 首次渲染直接落位，不播动画
        $script:pbarShown = $script:pbarTarget
        $pbarFg.Width = $script:pbarTarget
    } elseif ($script:pbarShown -ne $script:pbarTarget) {
        Ensure-Anim
    }
}

# 折叠 /  Tab 切换都走这里：list 与滚动条两页共用，始终随窗口主体显隐。
function Set-BodyVisible([bool]$v) {
    $plan = ($script:activeTab -eq 'plan')
    $script:tabStrip.Visible = $v
    $list.Visible = $v
    foreach ($ctl in @($lblGoal, $sep1, $lblSec1, $txtNew, $btnAdd, $lblSec2, $txtNote,
                       $pbarBg, $pbarFg, $btnCopy, $btnClear, $btnReset, $lblHint)) {
        $ctl.Visible = ($v -and $plan)
    }
    foreach ($ctl in @($lblQSec, $txtQNew, $btnQAdd, $lblQHint)) {
        $ctl.Visible = ($v -and -not $plan)
    }
    foreach ($ctl in @($gRight, $gBottom, $gCorner)) { $ctl.Visible = $v }
}

function Set-PageVisible([bool]$plan) {
    Set-BodyVisible (-not $script:collapsed)
}

function Set-Collapsed([bool]$v) {
    $script:suppressResize = $true
    $script:collapsed = $v
    Set-BodyVisible (-not $v)
    $btnFold.Text = if ($v) { '＋' } else { '—' }
    if ($v) {
        $form.MinimumSize = New-Object System.Drawing.Size(0, 0)
        if ($script:dragLine) { $script:dragLine.Visible = $false }
        if ($txtEdit.Visible) { Finish-Edit $false }
        $form.Height = $script:HMin
        $form.Region = $null
    } else {
        $form.Height = $script:H
        Update-FormRegion
        $form.MinimumSize = New-Object System.Drawing.Size((S 320), (S 400))
        Apply-Layout
        RenderAll
    }
    $script:suppressResize = $false
    Save-UiState
}


function Set-Zoom([double]$target) {
    if ($target -lt 0.8) { $target = 0.8 }
    if ($target -gt 1.8) { $target = 1.8 }
    $target = [Math]::Round($target, 2)
    if ([Math]::Abs($target - $script:Zoom) -lt 0.001) { return }
    $ratio = $target / $script:Zoom
    $script:Zoom = $target
    Build-Fonts

    $script:suppressResize = $true
    $script:W = [int]([Math]::Round($script:W * $ratio))
    $script:H = [int]([Math]::Round($script:H * $ratio))
    $script:W = [Math]::Max($script:W, (S 320))
    $script:H = [Math]::Max($script:H, (S 400))
    $script:HMin = S 38
    $script:Grip = S 8
    if (-not $script:collapsed) {
        $form.MinimumSize = New-Object System.Drawing.Size((S 320), (S 400))
        $form.Size = New-Object System.Drawing.Size($script:W, $script:H)
        Update-FormRegion
    } else {
        $form.Width = $script:W
    }

    $lblTitle.Font = $script:fTitle
    $lblTag.Font = $script:fSmall
    $lblBadge.Font = $script:fSmall
    $btnFold.Font = $script:fSym
    $btnClose.Font = $script:fSym
    $lblGoal.Font = $script:fSmall
    $lblSec1.Font = $script:fSmall
    $lblSec2.Font = $script:fSmall
    $lblHint.Font = $script:fSmall
    $txtNew.Font = $script:fBody
    $txtNote.Font = $script:fBody
    $txtEdit.Font = $script:fBody
    $btnAdd.Font = $script:fSym
    $btnCopy.Font = $script:fSmall
    $btnClear.Font = $script:fSmall
    $btnReset.Font = $script:fSmall
    $cmsRow.Font = $script:fSmall
    $cmsEmpty.Font = $script:fSmall
    $script:tabPlan.Font = $script:fSmall
    $script:tabQuick.Font = $script:fSmall
    $lblQSec.Font = $script:fSmall
    $lblQHint.Font = $script:fSmall
    $txtQNew.Font = $script:fBody
    $btnQAdd.Font = $script:fSym
    if ($null -ne $script:bannerLbl) { $script:bannerLbl.Font = $script:fSmall }
    if ($null -ne $script:cmsQ) { $script:cmsQ.Font = $script:fSmall }

    Apply-Layout
    RenderAll
    # 折叠态时 Apply-Layout 会提前返回，标题栏要单独重排，否则改字号后标题和 tag 会错位
    Set-BarLayout
    $script:suppressResize = $false
    Save-UiState
}

