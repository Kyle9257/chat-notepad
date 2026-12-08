# GUI 主入口：由 notepad-gui.ps1 dot-source。
# 业务函数分别在 theme / layout / tasklist / scrollbar 模块中。

$ErrorActionPreference = 'Stop'

# 脱离继承的控制台。
# 记事本窗口是长驻进程：若它一直挂着调用方（Codex / 终端）的控制台，
# 该控制台就不会随命令结束而销毁，桌面会留下一个 PowerShell / Windows Terminal 窗口。
# 窗口本身不需要控制台，这里第一时间释放，并把标准输出改到空设备，
# 避免后续任何输出撞上已失效的句柄。
Add-Type @'
using System;
using System.Runtime.InteropServices;
public class NpWin32 {
    [DllImport("user32.dll")] public static extern bool ReleaseCapture();
    [DllImport("user32.dll")] public static extern IntPtr SendMessage(IntPtr hWnd, int Msg, int wParam, int lParam);
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("kernel32.dll")] public static extern bool FreeConsole();
}
'@

try {
    [NpWin32]::FreeConsole() | Out-Null
    [Console]::SetOut([System.IO.TextWriter]::Null)
    [Console]::SetError([System.IO.TextWriter]::Null)
} catch {
    # 释放失败不影响窗口本体，忽略。
}

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

# 右键菜单的深色配色。编译失败不影响窗口本体，降级为系统默认配色。
$script:menuRenderer = $null
try {
    Add-Type -ReferencedAssemblies 'System.Windows.Forms', 'System.Drawing' -TypeDefinition @'
using System.Drawing;
using System.Windows.Forms;
public class NpMenuColors : ProfessionalColorTable {
    static readonly Color Bg = ColorTranslator.FromHtml("#2B2F35");
    public override Color ToolStripDropDownBackground { get { return Bg; } }
    public override Color MenuItemSelected { get { return ColorTranslator.FromHtml("#3A4048"); } }
    public override Color MenuItemBorder { get { return ColorTranslator.FromHtml("#F59E0B"); } }
    public override Color ImageMarginGradientBegin { get { return Bg; } }
    public override Color ImageMarginGradientMiddle { get { return Bg; } }
    public override Color ImageMarginGradientEnd { get { return Bg; } }
    public override Color MenuBorder { get { return ColorTranslator.FromHtml("#454B54"); } }
    public override Color SeparatorDark { get { return ColorTranslator.FromHtml("#3A4048"); } }
    public override Color SeparatorLight { get { return Bg; } }
}
'@
    $ct = New-Object NpMenuColors
    $script:menuRenderer = New-Object System.Windows.Forms.ToolStripProfessionalRenderer($ct)
} catch { $script:menuRenderer = $null }

[NpWin32]::SetProcessDPIAware() | Out-Null
[System.Windows.Forms.Application]::EnableVisualStyles()

# ---------------- 路径与模块 ----------------
# 归属：np.ps1 会传 -Data / -Session / -Short。三者都缺时退回旧版全局单文件模式。
if ([string]::IsNullOrWhiteSpace($Data)) {
    $Data = Join-Path $env:USERPROFILE '.workbuddy\notepad\notepad.json'
}
$script:Data = [System.IO.Path]::GetFullPath($Data)
$script:Session = [string]$Session
$script:Short = [string]$Short
$script:Cascade = [int]$Cascade
$dir = Split-Path -Parent $script:Data
if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }

$script:pidFile   = "$($script:Data).pid"
$script:stateFile = "$($script:Data).pos"
$script:closeFlag = "$($script:Data).close"
$script:tabFlag = "$($script:Data).tab"
$script:enc0 = New-Object System.Text.UTF8Encoding($false)
# 尽早写 pid，便于 np.ps1 判断窗口是否存活
[System.IO.File]::WriteAllText($script:pidFile, [string]$PID, $script:enc0)
$script:SkillDir = $PSScriptRoot

. (Join-Path $PSScriptRoot 'storage.ps1')
. (Join-Path $PSScriptRoot 'quickstore.ps1')
. (Join-Path $PSScriptRoot 'ipc.ps1')
. (Join-Path $PSScriptRoot 'paste.ps1')
. (Join-Path $PSScriptRoot 'theme.ps1')
. (Join-Path $PSScriptRoot 'scrollbar.ps1')
. (Join-Path $PSScriptRoot 'tasklist.ps1')
. (Join-Path $PSScriptRoot 'tabs.ps1')
. (Join-Path $PSScriptRoot 'quickcmd.ps1')
. (Join-Path $PSScriptRoot 'layout.ps1')
. (Join-Path $PSScriptRoot 'chrome.ps1')

# ---------------- 数据与归属校验 ----------------
$script:doc = Get-NotepadData
$script:dataHash = ''
# 快捷命令是用户级全局数据，启动时读取一次，之后由轮询同步其它窗口的改动
$script:qcmdDoc = Get-QcmdData
$script:qcmdHash = Get-QcmdHash $script:qcmdDoc

# 数据文件里的 session 与本窗口不一致，说明 -Data 指到了别的对话。
# 宁可直接退出也不能继续写，否则就是「A 对话更新到 B」。
if ($script:Session) {
    $fileSession = [string]$script:doc.session
    if ([string]::IsNullOrWhiteSpace($fileSession)) {
        $script:doc.session = $script:Session
        Save-NotepadData $script:doc
    } elseif ($fileSession -ne $script:Session) {
        $log = Join-Path $env:TEMP 'wbnotepad-err.log'
        ("[{0}] SESSION_MISMATCH own={1} file={2} data={3}" -f (Get-Date -Format 's'), $script:Session, $fileSession, $script:Data) |
            Out-File -FilePath $log -Encoding UTF8 -Append
        exit 1
    }
}
$script:dataHash = Get-DataHash $script:doc

# ---------------- 界面状态（位置 / 尺寸 / 折叠 / 缩放） ----------------
# 格式 x,y,w,h,collapsed,zoom；兼容旧版 x,y 两段。
$script:posX = $null; $script:posY = $null
$script:W = 0; $script:H = 0
$script:collapsed = $false
$script:suppressResize = $false

if (Test-Path $script:stateFile) {
    try {
        $parts = ([System.IO.File]::ReadAllText($script:stateFile)).Split(',')
        if ($parts.Count -ge 2) {
            $px = 0; $py = 0
            if ([int]::TryParse($parts[0].Trim(), [ref]$px) -and [int]::TryParse($parts[1].Trim(), [ref]$py)) {
                $script:posX = $px; $script:posY = $py
            }
        }
        if ($parts.Count -ge 6) {
            $tw = 0; $th = 0
            if ([int]::TryParse($parts[2].Trim(), [ref]$tw) -and [int]::TryParse($parts[3].Trim(), [ref]$th)) {
                $script:W = $tw; $script:H = $th
            }
            $script:collapsed = ($parts[4].Trim() -eq '1')
            $tz = 0.0
            if ([double]::TryParse($parts[5].Trim(), [System.Globalization.NumberStyles]::Float, $script:inv, [ref]$tz)) {
                if ($tz -ge 0.8 -and $tz -le 1.8) { $script:Zoom = $tz }
            }
        }
    } catch { }
}
if ($script:Zoom -ne 1.2) { Build-Fonts }

# 旧默认尺寸视为「没手动改过」，迁移到当前默认。
# v1.9.0 默认字号 1.2（窗口随 Zoom 变为 576x816），旧的 480x680 / 338x540 都算没改过
if ($script:W -gt 0 -and $script:W -le [int](485 * $script:DpiScale)) { $script:W = 0 }
if ($script:H -gt 0 -and $script:H -le [int](685 * $script:DpiScale)) { $script:H = 0 }
if ($script:W -le 0) { $script:W = S 480 }
if ($script:H -le 0) { $script:H = S 680 }
$script:W = [Math]::Max($script:W, (S 360))
$script:H = [Math]::Max($script:H, (S 460))

$script:HMin = S 30
$script:Grip = S 8

# ---------------- 窗体 ----------------
$form = New-Object System.Windows.Forms.Form
$form.FormBorderStyle = 'None'
$form.StartPosition   = 'Manual'
$form.Size            = New-Object System.Drawing.Size($script:W, $script:H)
$form.BackColor       = Cl $Pal.Bg
$form.TopMost         = $true
$form.ShowInTaskbar   = $true
$form.MinimizeBox     = $true
$form.MaximizeBox     = $true
$form.Text            = '对话记事本'
$form.KeyPreview      = $true
$form.MinimumSize     = New-Object System.Drawing.Size((S 360), (S 460))
$script:form = $form

# 初始位置：默认贴右上，有记忆则恢复（越界自动丢弃）
$wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
$x = $wa.Right - $script:W - (S 20)
$y = $wa.Top + [int](($wa.Height - $script:H) / 2)
if ($null -ne $script:posX -and $null -ne $script:posY) {
    if ($script:posX -gt $wa.Left - $script:W -and $script:posX -lt $wa.Right -and $script:posY -gt $wa.Top - 50 -and $script:posY -lt $wa.Bottom) {
        $x = $script:posX; $y = $script:posY
    }
} elseif ($script:Cascade -gt 0) {
    # 桌面上已有 N 个记事本，新窗口错开一点，避免完全叠在一起
    $step = S 26
    $x -= $step * $script:Cascade
    $y += $step * $script:Cascade
    if ($x -lt $wa.Left + (S 8)) { $x = $wa.Left + (S 8) }
    if ($y + $script:H -gt $wa.Bottom) { $y = $wa.Bottom - $script:H }
}
$form.Location = New-Object System.Drawing.Point($x, $y)
# 圆角区域要在窗体和尺寸都就绪后再算，不能在 layout.ps1 加载时执行
Update-FormRegion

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
    $t = [string]$script:doc.title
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
$list = New-Object System.Windows.Forms.Panel
$list.BackColor = Cl $Pal.Bg
# 原生 AutoScroll 的滚动条是系统亮白色，在深色窗体上很突兀，改为自绘
$list.AutoScroll = $false
$form.Controls.Add($list)
$script:list = $list

# 所有行放进内容面板，滚动时整块上移
$content = New-Object System.Windows.Forms.Panel
$content.BackColor = Cl $Pal.Bg
$content.SetBounds(0, 0, $list.Width, $list.Height)
$list.Controls.Add($content)
$script:content = $content

# 后添加的控件在上层，滚动条必须压在内容面板右侧
$scroll = New-Object System.Windows.Forms.Panel
$scroll.BackColor = Cl $Pal.Bg2
$scroll.Visible = $false
$list.Controls.Add($scroll)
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
$content.Controls.Add($script:dragLine)

# 内容面板开双缓冲，行呼吸 / 闪光改色时不闪
Enable-DoubleBuffer $content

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
$list.Controls.Add($banner)
$script:banner = $banner
$script:bannerLbl = $bannerLbl

# 内联编辑框（只有正在编辑某一条时才显示，跟着滚动）
$txtEdit = New-Object System.Windows.Forms.TextBox
$txtEdit.BorderStyle = 'FixedSingle'
$txtEdit.BackColor = Cl $Pal.Bg3
$txtEdit.ForeColor = Cl $Pal.Fg
$txtEdit.Font = $script:fBody
$txtEdit.Visible = $false
$content.Controls.Add($txtEdit)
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
$btnAdd.BackColor = Cl $script:skinBg
$btnAdd.ForeColor = Cl $script:skinFg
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
$btnQAdd.BackColor = Cl $script:skinBg
$btnQAdd.ForeColor = Cl $script:skinFg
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
    $b.BackColor = Cl $script:skinBg
    $b.ForeColor = Cl $script:skinFg
    $b.Font = $script:fSmall
    $b.Cursor = 'Hand'
    # 悬停态固定提亮；离开时回到当前皮肤色（跟随 doing 等级，不能写死 Bg2）
    $b.Add_MouseEnter({ $this.BackColor = (Cl '#3A4048'); $this.ForeColor = (Cl $Pal.Fg) })
    $b.Add_MouseLeave({ $this.BackColor = (Cl $script:skinBg); $this.ForeColor = (Cl $script:skinFg) })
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

# ---------------- 布局 ----------------


# ---------------- 运行状态 ----------------
# $script:doc / $script:dataHash 已在数据与归属校验段加载
$script:editing = $false
$script:editId = ''
$script:editLock = $false
$script:dragging = $false
$script:dragId = ''
$script:dragStartY = 0
$script:dragTarget = -1
$script:rowCtl = @{}
$script:rowTop = @{}
$script:rowHMap = @{}
$script:lastRow = $null
$script:renderAllCount = 0
$script:renderRowCount = 0
$script:renderPending = $false
$script:pbarTarget = 0

$cmsRow = New-DarkMenu (New-Object System.Windows.Forms.ContextMenuStrip)
$miDone    = New-MenuItem '标记完成'
$miTodo    = New-MenuItem '退回待办'
$miEdit    = New-MenuItem '编辑文字'
$miCopyRow = New-MenuItem '复制这一行'
$miDel     = New-MenuItem '删除'
[void]$cmsRow.Items.Add($miDone)
[void]$cmsRow.Items.Add($miTodo)
[void]$cmsRow.Items.Add($miEdit)
[void]$cmsRow.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))
[void]$cmsRow.Items.Add($miCopyRow)
[void]$cmsRow.Items.Add($miDel)

function Get-MenuRowId {
    $sc = $cmsRow.SourceControl
    if ($null -eq $sc) { return '' }
    if ($null -eq $sc.Tag) { return '' }
    return [string]$sc.Tag
}

$cmsRow.Add_Opening({
    $id = Get-MenuRowId
    if (-not $id) { $cmsRow.Close(); return }
    $cur = 'todo'
    foreach ($it in $script:doc.steps) { if ($it.id -eq $id) { $cur = $it.status } }
    $miDone.Enabled = ($cur -ne 'done')
    $miTodo.Enabled = ($cur -ne 'todo')
})

$miDone.Add_Click({
    $id = Get-MenuRowId
    if ($id) { Set-StatusById $id 'done' }
})
$miTodo.Add_Click({
    $id = Get-MenuRowId
    if ($id) { Set-StatusById $id 'todo' }
})
$miEdit.Add_Click({
    $id = Get-MenuRowId
    if ($id) { Start-Edit $id }
})
$miCopyRow.Add_Click({
    $id = Get-MenuRowId
    if (-not $id) { return }
    $i = 1
    foreach ($s in $script:doc.steps) {
        if ($s.id -eq $id) {
            $m = switch ($s.status) { 'done' { '[x]' } 'doing' { '[>]' } default { '[ ]' } }
            try { [System.Windows.Forms.Clipboard]::SetText("$m $i. $($s.text)") } catch { }
            return
        }
        $i++
    }
})
$miDel.Add_Click({
    $id = Get-MenuRowId
    if ($id) { Remove-Step $id }
})

$cmsEmpty = New-DarkMenu (New-Object System.Windows.Forms.ContextMenuStrip)
$miCopyAll  = New-MenuItem '复制全部'
$miClearDone = New-MenuItem '清空已完成'
$miReset    = New-MenuItem '重置'
[void]$cmsEmpty.Items.Add($miCopyAll)
[void]$cmsEmpty.Items.Add($miClearDone)
[void]$cmsEmpty.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))
[void]$cmsEmpty.Items.Add($miReset)
$list.ContextMenuStrip = $cmsEmpty
$content.ContextMenuStrip = $cmsEmpty
$lblGoal.ContextMenuStrip = $cmsEmpty
$script:cmsRow = $cmsRow

$miCopyAll.Add_Click({ Copy-All })
$miClearDone.Add_Click({ Clear-Done })
$miReset.Add_Click({ Reset-All })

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
        # 原来这里写的 Get-Data / Save-Data 从未定义过，一输入速记就抛命令未找到
        $d = Get-NotepadData
        $d.notes = $txtNote.Text
        Save-NotepadData $d
        $script:doc = $d
    } finally { $script:noteLock = $false }
})

$txtNote.Add_Leave({ Update-NoteScroll })

# ---------------- 内联编辑框的事件 ----------------
# 1.3.x 拆分文件时这四条丢了：当时只剩双击进编辑，出不来。
$txtEdit.Add_KeyDown({
    $e = $_
    if ($e.KeyCode -eq 'Enter') {
        $e.SuppressKeyPress = $true
        if ($script:activeTab -eq 'quick') { Finish-QEdit $true } else { Finish-Edit $true }
    } elseif ($e.KeyCode -eq 'Escape') {
        $e.SuppressKeyPress = $true
        if ($script:activeTab -eq 'quick') { Finish-QEdit $false } else { Finish-Edit $false }
    }
})
# 焦点转移到别的输入框（添加行 / 速记）时走这条；点行内 Label 不会触发 Leave，
# 那条路靠 tasklist.ps1 / quickcmd.ps1 里的 Stop-ActiveEdit。
$txtEdit.Add_Leave({
    if ($script:activeTab -eq 'quick') { Finish-QEdit $true } else { Finish-Edit $true }
})

# 点列表空白、标题栏、底部按钮等非行区域也要退出编辑
foreach ($c in @($bar, $lblTitle, $lblTag, $lblBadge, $lblGoal, $list, $content, $txtNew, $txtNote,
                 $btnAdd, $btnCopy, $btnClear, $btnReset, $pbarBg,
                 $script:banner, $script:bannerLbl,
                 $script:tabStrip, $script:tabPlan, $script:tabQuick,
                 $lblQSec, $lblQHint, $txtQNew, $btnQAdd)) {
    if ($null -ne $c) { $c.Add_MouseDown({ Stop-ActiveEdit }) }
}
# 切到别的窗口也算离开，不然编辑框会一直挂在最上面
$form.Add_Deactivate({ Stop-Edit })

$btnClose.Add_Click({ $form.Close() })
$btnMin.Add_Click({ $form.WindowState = 'Minimized' })
$btnMax.Add_Click({ Toggle-WindowSize })
$btnCopy.Add_Click({ Copy-All })
$btnClear.Add_Click({ Clear-Done })
$btnReset.Add_Click({ Reset-All })

# 快捷命令页：Enter 收藏（Shift+Enter 换行），点 ▶ 送入对话栏
$txtQNew.Add_KeyDown({
    if ($_.KeyCode -eq 'Enter' -and -not $_.Shift) {
        $_.SuppressKeyPress = $true
        Add-QcmdFromInput
    }
})
$btnQAdd.Add_Click({ Add-QcmdFromInput })
[void](New-QcmdMenus)
$script:qHintTimer = New-Object System.Windows.Forms.Timer
$script:qHintTimer.Interval = 2200
$script:qHintTimer.Add_Tick({
    $script:qHintTimer.Stop()
    $script:lblQHint.Text = 'Enter 收藏 · Shift+Enter 换行 · ▶ 送入对话栏'
})


# ---------------- 窗体事件 ----------------
$script:dirtyPos = Get-Date

# 拖动缩放时每一帧都重建行控件会卡，停手 160ms 后再重排一次
$script:resizeTimer = New-Object System.Windows.Forms.Timer
$script:resizeTimer.Interval = 160
$script:resizeTimer.Add_Tick({
    $script:resizeTimer.Stop()
    if (-not $script:collapsed) { RenderAll }
})

# 提交编辑后的延迟重建：点击回调里立刻销毁重建会吞掉本次双击，等消息处理完再重建
$script:renderTimer = New-Object System.Windows.Forms.Timer
$script:renderTimer.Interval = 1
$script:renderTimer.Add_Tick({
    $script:renderTimer.Stop()
    $script:renderPending = $false
    if (-not $script:collapsed) { RenderAll }
})

# 动效定时器：约 30fps。只在有活动动效（呼吸 / 闪光 / 横幅 / 进度过渡）时运行，
# 没事干时 Update-Anim 会自己停掉，空闲零开销
$script:animTimer = New-Object System.Windows.Forms.Timer
$script:animTimer.Interval = 33
$script:animTimer.Add_Tick({ Update-Anim })

$form.Add_Resize({
    if ($form.WindowState -eq 'Minimized') { return }
    $btnMax.Text = if ($form.WindowState -eq 'Maximized') { '❐' } else { '□' }
    Ensure-Anim
    if ($script:suppressResize -or $script:collapsed) { return }
    if ($form.Width -eq $script:W -and $form.Height -eq $script:H) { return }
    $script:W = $form.Width
    $script:H = $form.Height
    Apply-Layout
    Update-FormRegion
    $script:resizeTimer.Stop()
    $script:resizeTimer.Start()
    $now = Get-Date
    if (($now - $script:dirtyPos).TotalMilliseconds -gt 700) {
        $script:dirtyPos = $now
        Save-UiState
    }
})

$form.Add_LocationChanged({
    $now = Get-Date
    if (($now - $script:dirtyPos).TotalMilliseconds -gt 700) {
        $script:dirtyPos = $now
        Save-UiState
    }
})

$form.Add_FormClosing({
    try { Save-UiState } catch { }
    if ($script:timer) { $script:timer.Stop() }
    if ($script:renderTimer) { $script:renderTimer.Stop() }
    if ($script:qHintTimer) { $script:qHintTimer.Stop() }
    if ($script:animTimer) { $script:animTimer.Stop() }
    Remove-Item -LiteralPath $script:pidFile -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $script:closeFlag -Force -ErrorAction SilentlyContinue
    # 退出时撤掉自己的窗口登记（用户直接点 × 的情况也要撤），别处枚举才不会看到幽灵窗口
    try { Remove-WindowRecord $script:Short } catch { }
})

$form.Add_KeyDown({
    # switch 的脚本块里 $_ 会被换成 switch 的输入字符串，
    # 直接写 $_.SuppressKeyPress 会对字符串赋值而抛异常。先把事件参数存到 $e。
    $e = $_
    if ($script:editing) { return }
    if ($e.Control) {
        switch ([string]$e.KeyCode) {
            'Oemplus'   { $e.SuppressKeyPress = $true; Set-Zoom ($script:Zoom + 0.1) }
            'Add'       { $e.SuppressKeyPress = $true; Set-Zoom ($script:Zoom + 0.1) }
            'OemMinus'  { $e.SuppressKeyPress = $true; Set-Zoom ($script:Zoom - 0.1) }
            'Subtract'  { $e.SuppressKeyPress = $true; Set-Zoom ($script:Zoom - 0.1) }
            'D0'        { $e.SuppressKeyPress = $true; Set-Zoom 1.2 }
            'NumPad0'   { $e.SuppressKeyPress = $true; Set-Zoom 1.2 }
        }
        return
    }
    if ($e.KeyCode -eq 'Escape') {
        $e.SuppressKeyPress = $true
        Set-Collapsed (-not $script:collapsed)
    }
})


# ---------------- 外部变更轮询 ----------------
# 内容哈希比对：本地写入时已登记哈希，轮询不会再重渲染一遍。
function Check-External {
    if (Test-Path $script:closeFlag) { $form.Close(); return }
    # AI 侧 np.ps1 tab quick|plan 写这个哨兵，窗口下一轮切页（比模拟鼠标点击可靠）
    if (Test-Path $script:tabFlag) {
        try {
            $want = ([System.IO.File]::ReadAllText($script:tabFlag)).Trim()
            if ($want -eq 'quick' -or $want -eq 'plan') { Set-ActiveTab $want }
        } catch {
            ("[{0}] TAB_SWITCH_FAILED {1}" -f (Get-Date -Format 's'), $_.Exception.Message) |
                Out-File -FilePath "$env:TEMP\wbnotepad-err.log" -Encoding UTF8 -Append
        }
        Remove-Item -LiteralPath $script:tabFlag -Force -ErrorAction SilentlyContinue
    }
    if ($script:editing -or $script:dragging) { return }
    Sync-FromDisk
    Sync-Title
    Sync-QcmdFromDisk
}

$script:timer = New-Object System.Windows.Forms.Timer
$script:timer.Interval = 600
$script:timer.Add_Tick({ Check-External })
$script:timer.Start()

# ---------------- 诊断快照 ----------------
# 排障用：设置 NP_DUMP=<文件路径> 启动窗口，1 秒后把每个控件的 BackColor / ForeColor / Font 写进该文件。
function Write-CtlDump([string]$Path) {
    $lines = New-Object System.Collections.Generic.List[string]
    $lines.Add("STATE zoom=$($script:Zoom) dpi=$($script:DpiScale) form=$($form.Width)x$($form.Height) collapsed=$($script:collapsed) tab=$($script:activeTab) all=$($script:renderAllCount) row=$($script:renderRowCount)")
    $lines.Add("SCROLL offset=$($script:scrollOffset) contentH=$($script:scrollContentH) viewH=$($script:list.ClientSize.Height) listH=$($script:list.Height) contentTop=$($script:content.Top) contentH=$($script:content.Height)")
    $lines.Add("FORM back=$($form.BackColor.ToArgb().ToString('X8')) fore=$($form.ForeColor.ToArgb().ToString('X8')) loc=$($form.Left),$($form.Top) text=[$($form.Text)] session=[$($script:Session)] short=[$($script:Short)] data=[$($script:Data)]")
    $q = New-Object System.Collections.Queue
    $q.Enqueue((New-Object psobject -Property @{ C = $form; Depth = 0 }))
    $guard = 0
    while ($q.Count -gt 0 -and $guard -lt 400) {
        $guard++
        $node = $q.Dequeue()
        $ctl = $node.C
        foreach ($child in $ctl.Controls) {
            $nm = $child.GetType().Name
            $txt = ''
            try { $txt = [string]$child.Text } catch { }
            if ($txt.Length -gt 18) { $txt = $txt.Substring(0, 18) + '…' }
            $txt = $txt -replace "`r?`n", '\n'
            $b = $child.BackColor.ToArgb().ToString('X8')
            $f = $child.ForeColor.ToArgb().ToString('X8')
            $ft = 'null'
            if ($null -ne $child.Font) { $ft = "$($child.Font.Name)/$([Math]::Round($child.Font.Size,1))" }
            $lines.Add(("{0}{1} b={2} f={3} font={4} vis={5} x={6} y={7} {8}x{9} [{10}]" -f ('  ' * $node.Depth), $nm, $b, $f, $ft, $child.Visible, $child.Left, $child.Top, $child.Width, $child.Height, $txt))
            if ($child.HasChildren) {
                $q.Enqueue((New-Object psobject -Property @{ C = $child; Depth = ($node.Depth + 1) }))
            }
        }
    }
    try { [System.IO.File]::WriteAllLines($Path, $lines, $script:enc0) } catch { }
}


# ---------------- 启动 ----------------
if ($env:NP_DUMP -or (Test-Path "$env:TEMP\np-dump-on")) {
    $script:dumpPath = if ($env:NP_DUMP) { $env:NP_DUMP } else { "$env:TEMP\np-dump.txt" }
    $script:dumpTimer = New-Object System.Windows.Forms.Timer
    $script:dumpTimer.Interval = 1000
    $script:dumpTimer.Add_Tick({
        try { Write-CtlDump $script:dumpPath } catch { }
    })
    $script:dumpTimer.Start()
}

Sync-Title
Set-TabLook
Apply-Layout
RenderAll
Bind-Scrollbar
if ($script:collapsed) {
    Set-Collapsed $true
} else {
    Set-BodyVisible $true
}
$form.Add_Shown({
    $form.Activate()
    if ($script:activeTab -eq 'quick') { $txtQNew.Focus() | Out-Null }
    else { $txtNew.Focus() | Out-Null }
})
[System.Windows.Forms.Application]::Run($form)
