# 自绘深色滚动条。
# WinForms 的 Panel.AutoScroll 用系统原生滚动条，在深色窗体上是亮白色且改不了颜色。
# 这里改成：list 只做视口，content 承载所有行并按 scrollOffset 上下位移，
# 右侧单独放一条深色轨道 + 灰色滑块，滚轮 / 拖动 / 点击轨道都由自己处理。

$script:ScrollW = S 8
$script:scrollOffset = 0
$script:scrollContentH = 0
$script:thumbDrag = $false
$script:thumbGrabY = 0
$script:thumbStartOffset = 0

function Get-ScrollMax {
    $viewH = $script:Ui.list.ClientSize.Height
    if ($viewH -le 0) { $viewH = $script:Ui.list.Height }
    return [Math]::Max(0, ($script:scrollContentH - $viewH))
}

function Set-ScrollOffset([int]$v) {
    $max = Get-ScrollMax
    if ($v -lt 0) { $v = 0 }
    if ($v -gt $max) { $v = $max }
    if ($v -eq $script:scrollOffset) { return }
    $script:scrollOffset = $v
    $script:Ui.content.Top = -$v
    Update-Scrollbar
}

function Update-Scrollbar {
    if ($null -eq $script:scroll -or $script:scroll.IsDisposed) { return }
    $max = Get-ScrollMax
    $viewH = $script:Ui.list.ClientSize.Height
    if ($viewH -le 0) { $viewH = $script:Ui.list.Height }

    if ($max -le 0) {
        $script:scroll.Visible = $false
        if ($script:scrollOffset -ne 0) {
            $script:scrollOffset = 0
            $script:Ui.content.Top = 0
        }
        return
    }
    $script:scroll.Visible = $true

    # 滑块长度按可视区 / 内容总高的比例，最少 28px 保证能抓得住
    $thumbH = [int]($viewH * $viewH / [Math]::Max(1, $script:scrollContentH))
    $minThumb = S 32
    if ($thumbH -lt $minThumb) { $thumbH = $minThumb }
    if ($thumbH -gt ($viewH - (S 4))) { $thumbH = $viewH - (S 4) }
    if ($thumbH -lt (S 12)) { $thumbH = S 12 }

    $travel = $viewH - $thumbH
    $y = 0
    if ($max -gt 0) { $y = [int]($travel * $script:scrollOffset / $max) }
    $script:thumb.SetBounds(0, $y, $script:ScrollW, $thumbH)
}

function Scroll-ToBottom {
    Set-ScrollOffset (Get-ScrollMax)
}

function Scroll-By([int]$deltaY) {
    Set-ScrollOffset ($script:scrollOffset - $deltaY)
}

# 事件绑定：控件创建完毕后由 main.ps1 调用
function Bind-Scrollbar {
    $script:Ui.list.Add_MouseWheel({
        # MouseEventArgs 没有 SuppressKeyPress（那是 KeyEventArgs 的成员）。
        # 之前写这一行会在滚动时抛「找不到属性 SuppressKeyPress」，弹异常框并退出窗口。
        $e = $_
        if (-not $script:scroll.Visible) { return }
        $step = [int]([Math]::Sign($e.Delta) * (S 40))
        Set-ScrollOffset ($script:scrollOffset - $step)
    })

    $script:thumb.Add_MouseDown({
        if ($_.Button -ne [System.Windows.Forms.MouseButtons]::Left) { return }
        $script:thumbDrag = $true
        $script:thumbGrabY = $_.Y
        $script:thumbStartOffset = $script:scrollOffset
        $this.Capture = $true
    })
    $script:thumb.Add_MouseMove({
        if (-not $script:thumbDrag) { return }
        $viewH = $script:Ui.list.ClientSize.Height
        $travel = $viewH - $this.Height
        if ($travel -le 0) { return }
        $max = Get-ScrollMax
        $delta = $_.Y - $script:thumbGrabY
        Set-ScrollOffset ([int]($script:thumbStartOffset + $delta * $max / $travel))
    })
    $script:thumb.Add_MouseUp({
        $script:thumbDrag = $false
        $this.Capture = $false
    })
    $script:thumb.Add_MouseEnter({ $this.BackColor = Cl $Pal.Fg })
    $script:thumb.Add_MouseLeave({ if (-not $script:thumbDrag) { $this.BackColor = Cl $Pal.Muted } })

    # 点轨道翻页：滑块之外的区域按一屏距离跳
    $script:scroll.Add_MouseDown({
        if ($_.Button -ne [System.Windows.Forms.MouseButtons]::Left) { return }
        if ($script:thumb.Bounds.Contains($_.Location)) { return }
        $page = $script:Ui.list.ClientSize.Height
        if ($_.Y -lt $script:thumb.Top) { $page = -$page }
        Set-ScrollOffset ($script:scrollOffset + $page)
    })
}
