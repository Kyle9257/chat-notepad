# 主题与缩放：调色板、字体构建、S() 尺寸换算。
# 由 GUI 主脚本 dot-source；所有共享状态都落在 $script: 作用域。

# ---------------- DPI 与缩放 ----------------
# DpiScale 由系统 DPI 决定，Zoom 由用户 Ctrl+/- 调整；尺寸一律走 S()，字号走 pt（系统已按 DPI 换算）。
$script:DpiScale = 1.0
try {
    $g = [System.Drawing.Graphics]::FromHwnd([IntPtr]::Zero)
    $script:DpiScale = [Math]::Round($g.DpiX / 96.0, 2)
    $g.Dispose()
} catch { $script:DpiScale = 1.0 }
if ($script:DpiScale -lt 1) { $script:DpiScale = 1.0 }

$script:Zoom = 1.0
$script:inv = [System.Globalization.CultureInfo]::InvariantCulture

function S([double]$v) { return [int]([Math]::Round($v * $script:DpiScale * $script:Zoom)) }

# ---------------- 调色板 ----------------
function Cl([string]$h) { return [System.Drawing.ColorTranslator]::FromHtml($h) }
$Pal = @{
    Bg       = '#22252A'
    Bg2      = '#2B2F35'
    Bg3      = '#1A1C20'
    Line     = '#363B43'
    Fg       = '#E8EAED'
    Muted    = '#A9B1BB'   # 一级待办正文（v1.8.0 提亮，原 #8A9099）
    Dim      = '#70767F'   # 次级文字 / 二级待办（原 #5C626A）
    Accent   = '#F59E0B'   # 强调橙：目标文字 / 进度条 / 插入线 / 加号
    Doing    = '#22D3EE'   # 进行中青：圆点 / 光条 / 行文字
    DoingDim = '#155E6B'   # 呼吸暗端
    RowDoing = '#262B36'   # doing 行底
    Done     = '#34D399'   # 完成绿
    Gold     = '#FBBF24'   # 全部完成庆祝金
    Danger   = '#F85149'
}
$FONT = 'Microsoft YaHei UI'

# 任务分级配色（1=一般不设色，走默认灰阶）：
# bright 用于 todo/doing 文字与光条亮端，dim 用于呼吸暗端。1 级回落到 Doing 青。
$LvColors = @{
    2 = @{ bright = '#FBBF24'; dim = '#7C5A0F' }   # 中度：黄
    3 = @{ bright = '#F87171'; dim = '#7F2A22' }   # 核心：橙红
    4 = @{ bright = '#C084FC'; dim = '#5B2C6F' }   # 重构：紫
}
function Get-LvColor([int]$lv, [string]$which) {
    if ($LvColors.ContainsKey($lv)) { return $LvColors[$lv][$which] }
    if ($which -eq 'bright') { return $Pal.Doing }
    return $Pal.DoingDim
}

# 多窗口并存时靠 tag 颜色区分归属：短码字符和取模取色，同一对话永远同色。
$TagColors = @('#4C9AFF', '#3FB950', '#D29922', '#A371F7', '#39C5CF', '#F778BA')
function Get-TagColor([string]$s) {
    if ([string]::IsNullOrWhiteSpace($s)) { return '#8A9099' }
    $v = 0
    foreach ($ch in $s.ToCharArray()) { $v += [int]$ch }
    return $TagColors[$v % $TagColors.Count]
}

$script:fTitle = $null; $script:fBody = $null; $script:fSmall = $null; $script:fSym = $null; $script:fStrike = $null
function Build-Fonts {
    $z = $script:Zoom
    $script:fTitle  = New-Object System.Drawing.Font($FONT, ([float](11 * $z)), [System.Drawing.FontStyle]::Bold)
    $script:fBody   = New-Object System.Drawing.Font($FONT, ([float](10.5 * $z)))
    $script:fSmall  = New-Object System.Drawing.Font($FONT, ([float](9 * $z)))
    $script:fSym    = New-Object System.Drawing.Font('Segoe UI Symbol', ([float](11.5 * $z)))
    $script:fStrike = New-Object System.Drawing.Font($FONT, ([float](10.5 * $z)), [System.Drawing.FontStyle]::Strikeout)
}
Build-Fonts
