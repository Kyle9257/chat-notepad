# boot-controls.ps1 -- control creation for the notepad window.
# Dot-sourced by main.ps1 after the form exists; declares every control and
# the drag / grip helpers. Event binding lives in boot-events.ps1.

# ---------------- 标题栏 ----------------
$bar = New-Object System.Windows.Forms.Panel
$bar.BackColor = Cl $Pal.Bg2
$form.Controls.Add($bar)

$lblTitle = New-Object System.Windows.Forms.Label
$lblTitle.Text = '对话记事本'
$lblTitle.ForeColor = Cl $Pal.Fg
$lblTitle.Font = $script:fTitle
$lblTitle.AutoSize = $false
# 标题来自对话主题，可能比较长；标题栏只有一行，截断比换行合理
$lblTitle.AutoEllipsis = $true
$bar.Controls.Add($lblTitle)

# 技能图标：标题栏左侧小图 + 窗体图标（无边框窗体的 Icon 只在 Alt+Tab 等处生效）
# 标题栏用透明底裁边版（icon-titlebar.png），字迹更满；缺文件回退到 icon.png
$picIcon = New-Object System.Windows.Forms.PictureBox
$picIcon.SizeMode = 'Zoom'
$picIcon.BackColor = Cl $Pal.Bg2
try {
    $root = Split-Path -Parent $PSScriptRoot
    $tbPath = Join-Path $root 'icon-titlebar.png'
    $iconPath = Join-Path $root 'icon.png'
    $iconLog = Join-Path $env:TEMP 'wbnotepad-err.log'
    $usePath = if (Test-Path $tbPath) { $tbPath } else { $iconPath }
    if (Test-Path $usePath) {
        # FromFile 会锁住文件直到进程退出，改用字节流副本，同步更新不再被占用
        $bytes = [System.IO.File]::ReadAllBytes($usePath)
        $ms = New-Object System.IO.MemoryStream(,$bytes)
        $script:iconImg = [System.Drawing.Image]::FromStream($ms)
        $picIcon.Image = $script:iconImg
        if (Test-Path $iconPath) {
            $fb = [System.IO.File]::ReadAllBytes($iconPath)
            $fms = New-Object System.IO.MemoryStream(,$fb)
            $fullImg = [System.Drawing.Image]::FromStream($fms)
            $form.Icon = [System.Drawing.Icon]::FromHandle($fullImg.GetHicon())
            $fullImg.Dispose()
        }
        ("[{0}] ICON-LOADED path={1} size={2}x{3}" -f (Get-Date -Format 's'), $usePath, $script:iconImg.Width, $script:iconImg.Height) |
            Out-File -FilePath $iconLog -Encoding UTF8 -Append
    } else {
        ("[{0}] ICON-MISSING path={1}" -f (Get-Date -Format 's'), $iconPath) |
            Out-File -FilePath $iconLog -Encoding UTF8 -Append
    }
} catch {
    ("[{0}] ICON-ERROR {1}" -f (Get-Date -Format 's'), $_.Exception.Message) |
        Out-File -FilePath (Join-Path $env:TEMP 'wbnotepad-err.log') -Encoding UTF8 -Append
}
$bar.Controls.Add($picIcon)
$script:picIcon = $picIcon

$lblVersion = New-Object System.Windows.Forms.Label
$lblVersion.TextAlign = 'MiddleLeft'
$versionMatch = Select-String -LiteralPath (Join-Path (Split-Path $PSScriptRoot -Parent) 'SKILL.md') -Pattern '^version:\s*(.+)$'
$lblVersion.Text = if ($versionMatch) { 'v' + $versionMatch.Matches[0].Groups[1].Value.Trim() } else { '' }
$lblVersion.Font = $script:fSmall
$lblVersion.ForeColor = Cl $Pal.Muted
$bar.Controls.Add($lblVersion)
$signalPanel = New-Object System.Windows.Forms.Panel
$signalPanel.Add_Paint({ Paint-Signal $_.Graphics })
$bar.Controls.Add($signalPanel)
Enable-DoubleBuffer $signalPanel
$railPanel = New-Object System.Windows.Forms.Panel
$railPanel.Add_Paint({ Paint-Rail $_.Graphics })
$form.Controls.Add($railPanel)
Enable-DoubleBuffer $railPanel

# 归属短码：多窗口并存时靠它 + 颜色区分是哪个对话的窗口
$lblTag = New-Object System.Windows.Forms.Label
$lblTag.Text = ''
$lblTag.TextAlign = 'MiddleRight'
$lblTag.ForeColor = Cl (Get-TagColor $script:Short)
$lblTag.Font = $script:fSmall
$lblTag.AutoSize = $false
$bar.Controls.Add($lblTag)

$lblBadge = New-Object System.Windows.Forms.Label
$lblBadge.Text = '0/0'
$lblBadge.TextAlign = 'MiddleRight'
$lblBadge.ForeColor = Cl $Pal.Muted
$lblBadge.Font = $script:fSmall
$lblBadge.AutoSize = $false
$bar.Controls.Add($lblBadge)

function New-BarBtn([string]$t) {
    $b = New-Object System.Windows.Forms.Label
    $b.Text = $t
    $b.TextAlign = 'MiddleCenter'
    $b.ForeColor = Cl $Pal.Muted
    $b.Font = $script:fSym
    $b.Cursor = 'Hand'
    $b.Add_MouseEnter({ $this.ForeColor = (Cl $Pal.Fg) })
    $b.Add_MouseLeave({ $this.ForeColor = (Cl $Pal.Muted) })
    return $b
}

$btnClose = New-BarBtn '×'
$btnMin = New-BarBtn '−'
$btnMax = New-BarBtn '□'
$bar.Controls.Add($btnClose)
$bar.Controls.Add($btnMin)
$bar.Controls.Add($btnMax)
$chromeTips = New-Object System.Windows.Forms.ToolTip
$chromeTips.SetToolTip($btnMin, '最小化')
$chromeTips.SetToolTip($btnMax, '最大化 / 还原')
$chromeTips.SetToolTip($btnClose, '关闭')

function Send-NcDrag([int]$hit) {
    # WM_NCLBUTTONDOWN 的 lParam 是屏幕坐标，传 0 会让窗口按错误偏移跳动
    $pt = [System.Windows.Forms.Cursor]::Position
    $lp = [long]($pt.X -band 0xFFFF) -bor ([long]($pt.Y -band 0xFFFF) -shl 16)
    if ($lp -ge 0x80000000L) { $lp = $lp - 0x100000000L }
    [NpWin32]::ReleaseCapture() | Out-Null
    [NpWin32]::SendMessage($script:form.Handle, 0xA1, $hit, [int]$lp) | Out-Null
}

function Enable-Drag($ctrl) {
    $ctrl.Add_MouseDown({ Send-NcDrag 0x2 })
}
Enable-Drag $bar
Enable-Drag $lblTitle
Enable-Drag $lblTag
Enable-Drag $lblBadge
Enable-Drag $picIcon
Enable-Drag $lblVersion
Enable-Drag $signalPanel
$bar.Add_DoubleClick({ Toggle-WindowSize })

# ---------------- 顶部 Tab ----------------
[void](New-TabStrip $form)

# 标题与短码都来自数据文件，所以 `title "新标题"` 能热改，不用重开窗。
function Sync-Title {
    $t = [string]$script:App.doc.title
    if ([string]::IsNullOrWhiteSpace($t)) { $t = '对话记事本' }
    $tag = ''
    if ($script:Short) {
        $n = [Math]::Min(4, $script:Short.Length)
        $tag = '#' + $script:Short.Substring(0, $n)
    }
    if ($lblTitle.Text -ne $t) { $lblTitle.Text = $t }
    if ($lblTag.Text -ne $tag) { $lblTag.Text = $tag }
    $full = if ($tag) { "$t · $tag" } else { $t }
    # Form.Text 决定 Alt+Tab 和任务栏悬浮提示，多窗口时是最快的辨认方式
    if ($form.Text -ne $full) { $form.Text = $full }
}

# ---------------- 目标 ----------------
$lblGoal = New-Object System.Windows.Forms.Label
$lblGoal.ForeColor = Cl $Pal.Accent
$lblGoal.Font = $script:fSmall
$lblGoal.AutoSize = $false
$form.Controls.Add($lblGoal)

$sep1 = New-Object System.Windows.Forms.Panel
$sep1.BackColor = Cl $Pal.Line
$form.Controls.Add($sep1)

$lblSec1 = New-Object System.Windows.Forms.Label
$lblSec1.Text = '规划 / 待办'
$lblSec1.ForeColor = Cl $Pal.Dim
$lblSec1.Font = $script:fSmall
$lblSec1.AutoSize = $false
$form.Controls.Add($lblSec1)

# ---------------- 列表：视口 + 内容面板 + 自绘滚动条 ----------------
$script:Ui.list = New-Object System.Windows.Forms.Panel
$script:Ui.list.BackColor = Cl $Pal.Bg
# 原生 AutoScroll 的滚动条是系统亮白色，在深色窗体上很突兀，改为自绘
$script:Ui.list.AutoScroll = $false
$form.Controls.Add($script:Ui.list)

# 所有行放进内容面板，滚动时整块上移
$script:Ui.content = New-Object System.Windows.Forms.Panel
$script:Ui.content.BackColor = Cl $Pal.Bg
$script:Ui.content.SetBounds(0, 0, $script:Ui.list.Width, $script:Ui.list.Height)
$script:Ui.list.Controls.Add($script:Ui.content)

# 后添加的控件在上层，滚动条必须压在内容面板右侧
$scroll = New-Object System.Windows.Forms.Panel
$scroll.BackColor = Cl $Pal.Bg2
$scroll.Visible = $false
$script:Ui.list.Controls.Add($scroll)
$script:scroll = $scroll

$thumb = New-Object System.Windows.Forms.Panel
$thumb.BackColor = Cl $Pal.Muted
$thumb.Cursor = 'Hand'
$scroll.Controls.Add($thumb)
$script:thumb = $thumb

# 拖动排序时的插入位置指示线（放在内容面板里，跟着滚动）
$script:dragLine = New-Object System.Windows.Forms.Panel
$script:dragLine.BackColor = Cl $Pal.Accent
$script:dragLine.Visible = $false
$script:Ui.content.Controls.Add($script:dragLine)

# 内容面板开双缓冲，行呼吸 / 闪光改色时不闪
Enable-DoubleBuffer $script:Ui.content

# 完成提示横幅：压在 list 视口顶层，2 秒自动淡出
$banner = New-Object System.Windows.Forms.Panel
$banner.Visible = $false
$bannerLbl = New-Object System.Windows.Forms.Label
$bannerLbl.AutoSize = $false
$bannerLbl.AutoEllipsis = $true
$bannerLbl.TextAlign = 'MiddleLeft'
$bannerLbl.Font = $script:fSmall
$bannerLbl.ForeColor = Cl $Pal.Done
$bannerLbl.BackColor = [System.Drawing.Color]::Transparent
$banner.Controls.Add($bannerLbl)
$script:Ui.list.Controls.Add($banner)
$script:banner = $banner
$script:bannerLbl = $bannerLbl

# 内联编辑框（只有正在编辑某一条时才显示，跟着滚动）
$txtEdit = New-Object System.Windows.Forms.TextBox
$txtEdit.BorderStyle = 'FixedSingle'
$txtEdit.BackColor = Cl $Pal.Bg3
$txtEdit.ForeColor = Cl $Pal.Fg
$txtEdit.Font = $script:fBody
$txtEdit.Visible = $false
$script:Ui.content.Controls.Add($txtEdit)
$script:txtEdit = $txtEdit

# ---------------- 添加行 ----------------
$txtNew = New-Object System.Windows.Forms.TextBox
$txtNew.BorderStyle = 'FixedSingle'
$txtNew.BackColor = Cl $Pal.Bg3
$txtNew.ForeColor = Cl $Pal.Fg
$txtNew.Font = $script:fBody
$form.Controls.Add($txtNew)

$btnAdd = New-Object System.Windows.Forms.Label
$btnAdd.Text = '+'
$btnAdd.TextAlign = 'MiddleCenter'
$btnAdd.BackColor = Cl $script:Ui.skinBg
$btnAdd.ForeColor = Cl $script:Ui.skinFg
$btnAdd.Font = $script:fSym
$btnAdd.Cursor = 'Hand'
$form.Controls.Add($btnAdd)

# ---------------- 速记 ----------------
$lblSec2 = New-Object System.Windows.Forms.Label
$lblSec2.Text = '速记'
$lblSec2.ForeColor = Cl $Pal.Dim
$lblSec2.Font = $script:fSmall
$lblSec2.AutoSize = $false
$form.Controls.Add($lblSec2)

$txtNote = New-Object System.Windows.Forms.TextBox
$txtNote.Multiline = $true
$txtNote.ScrollBars = 'None'
$txtNote.AcceptsReturn = $true
$txtNote.BorderStyle = 'FixedSingle'
$txtNote.BackColor = Cl $Pal.Bg3
$txtNote.ForeColor = Cl $Pal.Fg
$txtNote.Font = $script:fBody
$form.Controls.Add($txtNote)

# ---------------- 快捷命令页专属 ----------------
$lblQSec = New-Object System.Windows.Forms.Label
$lblQSec.Text = '快捷命令 · 标签|指令'
$lblQSec.ForeColor = Cl $Pal.Dim
$lblQSec.Font = $script:fSmall
$lblQSec.AutoSize = $false
$lblQSec.AutoEllipsis = $true
$form.Controls.Add($lblQSec)

$lblQHint = New-Object System.Windows.Forms.Label
$lblQHint.Text = 'Enter 收藏 · Shift+Enter 换行 · ▶ 送入对话栏'
$lblQHint.ForeColor = Cl $Pal.Dim
$lblQHint.Font = $script:fSmall
$lblQHint.AutoSize = $false
$lblQHint.TextAlign = 'MiddleRight'
$lblQHint.AutoEllipsis = $true
$form.Controls.Add($lblQHint)

$txtQNew = New-Object System.Windows.Forms.TextBox
$txtQNew.Multiline = $true
$txtQNew.AcceptsReturn = $true
$txtQNew.ScrollBars = 'Vertical'
$txtQNew.BorderStyle = 'FixedSingle'
$txtQNew.BackColor = Cl $Pal.Bg3
$txtQNew.ForeColor = Cl $Pal.Fg
$txtQNew.Font = $script:fBody
$form.Controls.Add($txtQNew)

$btnQAdd = New-Object System.Windows.Forms.Label
$btnQAdd.Text = '+'
$btnQAdd.TextAlign = 'MiddleCenter'
$btnQAdd.BackColor = Cl $script:Ui.skinBg
$btnQAdd.ForeColor = Cl $script:Ui.skinFg
$btnQAdd.Font = $script:fSym
$btnQAdd.Cursor = 'Hand'
$form.Controls.Add($btnQAdd)

# ---------------- 进度条 ----------------
$pbarBg = New-Object System.Windows.Forms.Panel
$pbarBg.BackColor = Cl '#2F343B'
$form.Controls.Add($pbarBg)

$pbarFg = New-Object System.Windows.Forms.Panel
$pbarFg.BackColor = Cl $Pal.Accent
$form.Controls.Add($pbarFg)
$pbarFg.BringToFront()

# ---------------- 底部按钮 ----------------
function New-FootBtn([string]$t) {
    $b = New-Object System.Windows.Forms.Label
    $b.Text = $t
    $b.TextAlign = 'MiddleCenter'
    $b.BackColor = Cl $script:Ui.skinBg
    $b.ForeColor = Cl $script:Ui.skinFg
    $b.Font = $script:fSmall
    $b.Cursor = 'Hand'
    # 悬停态固定提亮；离开时回到当前皮肤色（跟随 doing 等级，不能写死 Bg2）
    $b.Add_MouseEnter({ $this.BackColor = (Cl '#3A4048'); $this.ForeColor = (Cl $Pal.Fg) })
    $b.Add_MouseLeave({ $this.BackColor = (Cl $script:Ui.skinBg); $this.ForeColor = (Cl $script:Ui.skinFg) })
    return $b
}

$btnCopy  = New-FootBtn '复制全部'
$btnClear = New-FootBtn '清空已完成'
$btnReset = New-FootBtn '重置'
$form.Controls.Add($btnCopy)
$form.Controls.Add($btnClear)
$form.Controls.Add($btnReset)

$lblHint = New-Object System.Windows.Forms.Label
$lblHint.Text = 'Ctrl +/- 字号'
$lblHint.ForeColor = Cl $Pal.Dim
$lblHint.Font = $script:fSmall
$lblHint.AutoSize = $false
$form.Controls.Add($lblHint)

# ---------------- 缩放手柄 ----------------
# 无边框窗体的四边缩放需要自己接 WM_NCLBUTTONDOWN；这里做右 / 下 / 右下三向，
# 足够日常调整，且不依赖子控件命中测试的坑。
function New-Grip([string]$cursor, [int]$hit) {
    $gp = New-Object System.Windows.Forms.Panel
    $gp.BackColor = Cl $Pal.Bg
    $gp.Cursor = $cursor
    $gp.Tag = $hit
    $gp.Add_MouseDown({
        Send-NcDrag ([int]$this.Tag)
    })
    return $gp
}
$gRight  = New-Grip 'SizeWE' 11
$gBottom = New-Grip 'SizeNS' 15
$gCorner = New-Grip 'SizeNWSE' 17
$form.Controls.Add($gRight)
$form.Controls.Add($gBottom)
$form.Controls.Add($gCorner)
$gRight.BringToFront()
$gBottom.BringToFront()
$gCorner.BringToFront()
