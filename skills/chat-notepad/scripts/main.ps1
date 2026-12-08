# GUI 主入口：由 notepad-gui.ps1 dot-source。
# 业务函数分别在 theme / layout / view-task / view-anim / act-task / scrollbar 模块中。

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
    $Data = Join-Path $env:USERPROFILE '.codex\chat-notepad\notepad.json'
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

# 状态容器必须先于其它模块加载：view-task / chrome 一进来就要读 $script:Ui.skinLv
. (Join-Path $PSScriptRoot 'state-app.ps1')
. (Join-Path $PSScriptRoot 'storage.ps1')
. (Join-Path $PSScriptRoot 'quickstore.ps1')
. (Join-Path $PSScriptRoot 'ipc.ps1')
. (Join-Path $PSScriptRoot 'paste.ps1')
. (Join-Path $PSScriptRoot 'theme.ps1')
. (Join-Path $PSScriptRoot 'scrollbar.ps1')
# 四层顺序固定：动效 → 渲染 → 数据变更 → 交互。
# 依赖单向：交互调数据变更与渲染，数据变更调渲染，渲染调动效。
. (Join-Path $PSScriptRoot 'view-anim.ps1')
. (Join-Path $PSScriptRoot 'view-task.ps1')
. (Join-Path $PSScriptRoot 'data-mutate.ps1')
. (Join-Path $PSScriptRoot 'act-task.ps1')
. (Join-Path $PSScriptRoot 'tabs.ps1')
. (Join-Path $PSScriptRoot 'quickcmd.ps1')
. (Join-Path $PSScriptRoot 'layout.ps1')
. (Join-Path $PSScriptRoot 'chrome.ps1')

# ---------------- 数据与归属校验 ----------------
$script:App.doc = Get-NotepadData
# 快捷命令是用户级全局数据，启动时读取一次，之后由轮询同步其它窗口的改动
$script:App.qcmdDoc = Get-QcmdData
$script:App.qcmdHash = Get-QcmdHash $script:App.qcmdDoc

# 数据文件里的 session 与本窗口不一致，说明 -Data 指到了别的对话。
# 宁可直接退出也不能继续写，否则就是「A 对话更新到 B」。
if ($script:Session) {
    $fileSession = [string]$script:App.doc.session
    if ([string]::IsNullOrWhiteSpace($fileSession)) {
        $script:App.doc.session = $script:Session
        Save-NotepadData $script:App.doc
    } elseif ($fileSession -ne $script:Session) {
        $log = Join-Path $env:TEMP 'wbnotepad-err.log'
        ("[{0}] SESSION_MISMATCH own={1} file={2} data={3}" -f (Get-Date -Format 's'), $script:Session, $fileSession, $script:Data) |
            Out-File -FilePath $log -Encoding UTF8 -Append
        exit 1
    }
}
$script:App.dataHash = Get-DataHash $script:App.doc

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

$script:HMin = S 42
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


# ---------------- controls and events ----------------
# All controls first, then event binding. Split into two files only to keep
# each file readable; top-level order is unchanged.
. (Join-Path $PSScriptRoot 'boot-controls.ps1')
. (Join-Path $PSScriptRoot 'boot-events.ps1')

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
