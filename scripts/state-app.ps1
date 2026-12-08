# 状态容器：跨模块可变状态的唯一入口。
# 约定：数据类只进 $script:App（来自 JSON、需要落盘）；界面类只进 $script:Ui
#（控件引用、字号、皮肤、交互开关）。其它脚本通过 $script:App.xxx / $script:Ui.xxx
# 读写，不再各自声明 $script: 变量，避免同名覆盖与「改一处漏一处」。

# App：会话归属 + 两份数据（规划 / 快捷命令）及其内容哈希
$script:App = @{
    doc      = $null   # 规划数据，Get-NotepadData 的结果
    dataHash = ''      # doc 的内容哈希，600ms 轮询靠它判断外部是否改动
    qcmdDoc  = $null   # 快捷命令数据，用户级全局，跨对话共享
    qcmdHash = ''
}

# Ui：界面骨架与交互状态
$script:Ui = @{
    list    = $null    # 列表视口
    content = $null    # 行内容面板（滚动时整块上移）
    rowCtl  = @{}      # 行 id -> 该行控件组
    skinLv  = 0        # 当前皮肤等级，0 = 尚未初始化
    skinFg  = '#F59E0B'
    skinBg  = '#2B2F35'
}
