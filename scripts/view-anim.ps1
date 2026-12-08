# view-anim.ps1 -- animation layer driven by WinForms timers.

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
    $total = @($script:App.doc.steps).Count
    $doneN = @($script:App.doc.steps | Where-Object { $_.status -eq 'done' }).Count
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
    foreach ($s in @($script:App.doc.steps)) {
        if ($s.status -ne 'doing') { continue }
        $c = $script:Ui.rowCtl[[string]$s.id]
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
            $c = $script:Ui.rowCtl[$id]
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

