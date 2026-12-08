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

# v1.9.0 起默认字号按 1.2 布置（实测 1.2 阅读不费眼），Ctrl+0 恢复也回到 1.2
$script:Zoom = 1.2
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

# 任务分级配色：每一行按自己写规划时定的级别固定取色，与「当前执行到哪一行」无关。
# bright 用于文字与光条，dim 用于呼吸暗端与待办态光条。
# 1 级不设色（走默认灰阶），所以这里只定义 2–4 级。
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

# 界面骨架换肤（v1.9.0）：doing 项的等级决定「边框感」控件——按钮底色、强调色、
# Tab 下划线、插入线。不是整窗变色，只让骨架与当前执行的等级呼应。
# fg = 按钮文字 / 强调色，bg = 按钮底色；1 级回落到默认橙 + Bg2。
$WindowSkins = @{
    1 = @{ Bg='#222C26'; Bg2='#2A352D'; Bg3='#1B251E'; Line='#3A4A3F'; Fg='#E0E9E2'; Muted='#B6C1BB'; Dim='#75847B'; Accent='#48C661'; Doing='#48C661'; DoingDim='#27452E'; RowDoing='#2B3E30'; Rail='#34453A'; RailEdge='#526657'; Button='#2C3B30' }
    2 = @{ Bg='#2A2B25'; Bg2='#33352B'; Bg3='#23261C'; Line='#4B4F3C'; Fg='#E8E9DF'; Muted='#C0C3B5'; Dim='#838876'; Accent='#E6C653'; Doing='#E6C653'; DoingDim='#494623'; RowDoing='#41412B'; Rail='#444837'; RailEdge='#6C7453'; Button='#3B402C' }
    3 = @{ Bg='#2C2626'; Bg2='#362D2C'; Bg3='#281E1C'; Line='#503E3B'; Fg='#EAE3DF'; Muted='#C8BAB4'; Dim='#8B7D78'; Accent='#F0846B'; Doing='#F0846B'; DoingDim='#532E26'; RowDoing='#462E2A'; Rail='#493B38'; RailEdge='#775A52'; Button='#402E29' }
    4 = @{ Bg='#29262D'; Bg2='#322D38'; Bg3='#221E28'; Line='#494052'; Fg='#E8E2EE'; Muted='#BDB3C7'; Dim='#84798F'; Accent='#C084FC'; Doing='#C084FC'; DoingDim='#5B2C6F'; RowDoing='#3D2F4A'; Rail='#44394F'; RailEdge='#6C567D'; Button='#3D3048' }
}
foreach ($skinKey in $WindowSkins[1].Keys) { $Pal[$skinKey] = $WindowSkins[1][$skinKey] }
# 分级色不再跟随皮肤。v1.9.0 曾把 2/3 级改成皮肤色，导致「同一行换个 doing 等级就变色」，
# 与「每行按自己级别固定配色」冲突，此处保持 LvColors 原值。
$LvSkin = @{}
foreach ($skinLevel in 1..4) {
    $LvSkin[$skinLevel] = @{ fg=$WindowSkins[$skinLevel].Accent; bg=$WindowSkins[$skinLevel].Button }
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
