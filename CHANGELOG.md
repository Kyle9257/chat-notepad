# Changelog

本项目遵循 [语义化版本](https://semver.org/lang/zh-CN/)。

## [2.3.0] - 2026-12-16

### 新增

- DSH 会话身份统一取 `exec.agent.session.id`，不再将 Agent 实例 ID 当作对话 ID；窗口保存宿主、对话、Agent、工作区和运行状态。
- 订阅 DSH `session/event` 与 `agent/assistant-stream` 更新当前请求、工具活动和 Agent 状态；使用独立适配模块及生命周期 disposer。
- 桌面窗口的目标、速记和任务编辑通过 JSONL 结构化事件注入所属 DSH 会话的 next-step inbox，不依赖扫描桌面窗口模拟输入。
- 任务页标题区展示绑定 Agent、工作区和最近活动；旧 JSON 不含新字段时仍可正常读取。

### 修复

- 统一任务分级为与绿、黄、红三盏灯对应的 1–3 级；旧数据的 4 级与旧 `!!!` 前缀兼容归入 3 级。
- **发版后版本号还显示旧值**：skill 元数据里的版本原先写死成 `2.1.2`，2.2.0 发版后 DSH 里仍显示旧版本；现在直接读 `package.json`，并新增测试与 Release 校验，保证 `plugin.json`、`.codex-plugin/plugin.json`、`.agents/plugins/marketplace.json`、`package.json`、`pyproject.toml`、`SKILL.md` 的版本一致。

## [2.2.0] - 2026-12-11

### 新增

- 增加可切换并记住选择的浅色与深色界面主题，保留手写彩虹 NotePad 图标与左侧信号灯灯架。
- 为底部操作按钮增加点击反馈与结果提示。

### 变更

- 统一界面配色与信号灯吊接结构，新增待办提示改为无前缀绿色、`!` 黄色、`!!` 红色三档。
- 修正 F5 调试配置，使其直接加载工作区 `src` 下的 Python/QML 源码。

## [2.1.2] - 2026-12-10

### 修复

- **工具读到乱码的问题**：插件通过管道调用 CLI 时，中文 Windows 输出的是 GBK，而插件按 UTF-8 解码，`list`/`goal` 里的中文全变成乱码。现在 CLI 检测到 stdout 不是控制台（管道、编辑器、CI）就输出 UTF-8，交互式控制台仍用系统编码；`PYTHONIOENCODING` 对 PyInstaller 冻结的 exe 无效，所以修在 Python 侧而不是调用方。

## [2.1.1] - 2026-12-10

### 修复

- **分级映射补齐第 4 级**：前缀此前是 `!`→1、`!!`→2、`!!!`→3，与文档和配色表（`!` 中度、`!!` 核心、`!!!` 重构）差一级，导致模型标的风险永远偏一档、颜色全错。现在是 `!`→2、`!!`→3、`!!!`→4，无前缀仍为 1。
- **非中文代码页不再崩溃**：英文 Windows / CI runner 的 cp1252 控制台打印中文会抛 `UnicodeEncodeError`，`list` 等命令直接退出 1，导致 Release 的便携包冒烟测试失败。现在保留控制台编码、只把无法编码的字符替换掉，并加了回归测试。

## [2.1.0] - 2026-12-10

### 新增

- **DeepSeek Harness 支持**：仓库根新增 `package.json`（声明 `dsh.bundle`）、`cordis.patch.yml` 与 `index.js`，可用 `dsh plugin add` 安装。
- Host 插件注册 `chat-notepad` skill 与 `chat_notepad` 工具，动作为 `open` / `plan` / `add` / `sub` / `level` / `start` / `done` / `todo` / `note` / `list` / `close` / `windows`，全部落到现有便携包命令行，不重写界面。
- 会话身份由 DSH 提供，数据写入 `%LOCALAPPDATA%\ChatNotepad\data\sessions\<短码>.json`；会话短码与 CLI 一致，取 `sha256(会话 id)` 前 8 位。
- 新增 `locale/en.json`、`locale/zh.json` 展示元数据与 `screenshots.json` 截图声明，供插件市场详情页使用。
- Release 工作流新增 Windows 便携包构建任务：打 `v*` 标签时用 PyInstaller 打包并附上 `chat-notepad-windows-x64.zip`，资产名不带版本号，`releases/latest/download/` 链接不会随发版失效；包内 exe 在 CI 里跑一次 `list` 冒烟。
- Release 校验新增四个清单（`plugin.json`、`.codex-plugin/plugin.json`、`package.json`、`pyproject.toml`）版本一致性检查。

### 变更

- `skills/chat-notepad/SKILL.md` 改为两种 host 共用：DSH 侧用 `chat_notepad` 工具，Codex 侧仍用 `chat-notepad.cmd`；`references/` 同步改写为动作对照、数据格式与排障清单。
- 未安装便携包时，`notepad` 工具返回安装步骤而不是假装开窗成功；非 Windows 宿主直接说明不支持。
- `plugin.json`、`.codex-plugin/plugin.json`、Marketplace 清单版本同步到 2.1.0。

### 修复

- `open` 不再清空已有的目标与清单：重开窗口（崩溃后重开、用户关窗再开、或 agent 先写规划再开窗）不会再丢计划；新会话本来就没有数据文件，读到的是空默认值。

## [Unreleased]

### Python + QML 迁移

- 新增 Python JSON 数据模型和原子存储基础，覆盖会话任务、快捷命令、窗口登记和 UI 状态，并以标准库 `unittest` 验证 PowerShell 数据格式兼容性。
- 新增 Python CLI 与任务服务，支持目标、待办、状态、速记和进度查询；新增 PySide6 Essentials `QAbstractListModel` 与 Qt Quick/QML 置顶窗口。
- 增加 `chat-notepad` 与 `python -m chat_notepad` 入口，保留 PowerShell JSON 数据格式兼容，并把 QML 界面加入 wheel。
- 将迁移版截图更新为 QML 界面预览；最终用户免配置运行时和剩余命令迁移仍待完成。

### 修复

- 新增标准 Marketplace 清单与 OpenAI Skill 展示元数据，修正两份 Plugin 清单的 `defaultPrompt` 类型。
- 窗口进程识别同时校验命令行、临时启动脚本和会话数据路径，避免陈旧 PID 被复用后误杀无关 PowerShell 进程。
- GUI 退出后自动删除 `%TEMP%` 中的临时启动脚本。
- 移除 `Form.Deactivate` 上的 PowerShell 回调，避免切换窗口或视觉回归时触发“当前线程没有可用 Runspace”的未处理异常。
- 发布流水线增加官方 Schema、Skill frontmatter、全部 PowerShell 语法与 BOM、tag 版本一致性检查。

### 规划

- 完成快捷命令、二级待办、窗口登记等迁移，并制作包含 Python 与 Qt 运行时的 Windows 插件包。

## [2.0.0] - 2026-12-08

### 变更

- **重构为 Codex Plugin**：新增 Agent Plugins 可移植 `plugin.json` 与 `.codex-plugin/plugin.json` Codex 兼容清单，声明展示信息、能力、图标、截图及 `skills/` 入口。
- 清单标记 `requires_local_executor: true`，明确该 Plugin 依赖本机 Windows PowerShell / WinForms，不能在云端执行器运行。
- `SKILL.md`、运行脚本、窗口图标和参考文档迁入 `skills/chat-notepad/`，形成可独立发现和打包的插件内 Skill。
- Release 工作流改为校验插件清单和 Skill 结构，并发布 `chat-notepad-plugin.zip`。
- 会话归属优先读取 `CODEX_THREAD_ID` / `CODEX_SESSION_ID`；数据目录迁至工作区与用户目录下的 `.codex/chat-notepad`。
- 首次运行自动迁移同会话的旧 `.workbuddy/notepad` 数据和快捷命令收藏，不删除旧数据。
- 快捷命令粘贴优先识别 Codex / ChatGPT 桌面窗口，同时保留 WorkBuddy 兼容。

## [1.13.0] - 2026-12-08

### 变更

- **每行按自己的等级固定配色**：一行是什么级别，写进规划时就是什么颜色，全程不变，不再随「当前执行到哪一行」切换。2 级以上的待办行在 `todo` 状态就已经是黄 / 橙红 / 紫，左侧光条也常驻（暗色），一眼能看出整张清单的风险分布
- 状态只改表达方式，不改色相：`done` 把级别色压暗 55% 并加删除线，`doing` 加亮色光条与呼吸

### 修复

- **行颜色随 doing 等级漂移**：`theme.ps1` 里 v1.9.0 给 `$LvColors` 加的皮肤覆盖（2/3 级改成皮肤色）导致同一行换个 doing 等级就变色，与「每行按自己级别固定配色」直接冲突。删除该覆盖，分级色回到固定值（L1 灰 / L2 `#FBBF24` / L3 `#F87171` / L4 `#C084FC`）

### 修复（工程）

- `Set-RowLook` 里 `Cl (Mix-Color ...)` 会在窗口启动时崩（`Cl` 只吃 `#RRGGBB` 字符串，而 `Mix-Color` 返回 `System.Drawing.Color`），改为直接使用 `Mix-Color` 的返回值
- `main.ps1`（907 行）拆成 `boot-controls.ps1`（362 行，控件搭建）与 `boot-events.ps1`（324 行，事件绑定与外部轮询），主程序只剩路径、窗体、加载顺序与启动段（232 行）；回归脚本补行配色断言

## [1.12.0] - 2026-12-08

### 变更

- **`tasklist.ps1`（829 行）按职责拆成四层**，脚本从平铺变成有方向的分层：
  - `view-anim.ps1`（149 行）— 动效：呼吸、闪光、横幅、进度过渡、双缓冲
  - `view-task.ps1`（425 行）— 渲染：行外观、摘要、增量刷新、整表重建
  - `data-mutate.ps1`（144 行）— 数据变更：状态切换、增删排序、清空、重置、复制全部
  - `act-task.ps1`（117 行）— 交互：内联编辑、速记滚动条、右键菜单辅助
- dot-source 顺序固定 `view-anim → view-task → data-mutate → act-task`，依赖单向（交互调数据变更与渲染，数据变更调渲染，渲染调动效），不再有同一文件内的双向耦合

### 修复

- **写规划时不给待办分级**：技能里早有分级规则，但只写在文档中段，实际执行时经常全清单都是 1 级（整窗全绿，用户看不出哪步有风险）。现在升级为硬性纪律第 2 条，并在工作流首步显式要求每行带前缀；分级表补上「判定标准」列，只问一句「做错了回滚成本多大」

## [1.11.0] - 2026-12-08

### 变更

- **状态收敛为两个容器**：新增 `scripts/state-app.ps1`，跨模块可变状态统一放进 `$script:App`（`doc` / `dataHash` / `qcmdDoc` / `qcmdHash`）与 `$script:Ui`（`list` / `content` / `rowCtl` / `skinLv` / `skinFg` / `skinBg`）。原先 8 个 `$script:` 变量散落在 8 个文件里共 114 处引用，同名覆盖与「改一处漏一处」的口子就此关掉；各模块不再自己声明状态变量
- 加载顺序固定：`state-app.ps1` 排在 dot-source 列表首位，`np.ps1`（CLI 入口）同样加载，避免 `storage.ps1` 往 `$script:App` 登记哈希时容器还不存在

界面与命令行为零变化，回归脚本 20 余项断言全通过。

## [1.10.2] - 2026-12-08

### 变更

- 标题栏图标放大：首行高度 30 → 42，图标从固定 45×24 改为按图片自身宽高比撑满首行（576 宽窗口下约 80×43，面积约 2.6 倍），版本号与三个窗口按钮随首行高度居中
- 折叠态高度同步到新的首行高度，收起来时图标不再被压扁

## [1.10.1] - 2026-12-08

### 变更

- 进度徽标（`0/0`）与会话短码（`#a1b2`）从主题下方上提到主题同一行，靠窗口右侧对齐；标题宽度按剩余空间自动让位，窗口缩到标题不足 96 时先隐掉进度徽标，短码常驻

## [1.10.0] - 2026-12-08

### 变更

- 标题栏分为两行：Notepad 与版本、原生窗口操作；信号灯与当前主题、进度、会话短码。
- 左侧连续圆角灯架，绿 / 黄 / 红灯随任务等级切换；L4 保留紫色兼容，无进行项恢复绿色。
- 背景、边框、当前任务、按钮和进度条同步换肤，完成勾保持绿色。
- 支持任务栏恢复最小化窗口、最大化与还原，保留 Esc 折叠、字号缩放、速记及快捷命令。
- 修复 Tab 下划线高度及隐藏提示文字覆盖标题栏，避免最小化尺寸污染窗口记忆。

### 修复

- **Codex 启动时短暂出现 Windows PowerShell 控制台**：WMI 创建 GUI 进程时传入 `Win32_ProcessStartup.ShowWindow = 0`，在进程创建阶段隐藏控制台；保留 `-WindowStyle Hidden` 与 GUI 启动后的 `FreeConsole()` 作为后续保护。实测 WMI 返回 `0`，启动进程没有可见的 `ConsoleWindowClass`。

## [1.9.0] - 2026-12-08

### 新增

- **界面骨架随 doing 等级换肤**：当前执行项是几级，按钮底色与强调色就跟着呼应——目标文字、进度条、Tab 激活下划线、拖动插入线、添加按钮与底部三个操作按钮，L1 默认橙、L2 黄、L3 橙红、L4 紫；不是整窗变色，悬停高亮不受影响

### 变更

- **默认字号按 Zoom 1.2 布置**：新窗口默认 576×816（原 480×680 @1.0），`Ctrl+0` 恢复默认也回到 1.2；旧的 480×680 默认尺寸启动时自动迁移，手动改过尺寸的窗口不受影响

## [1.8.0] - 2026-12-08

### 新增

- **任务四级分级**：写入规划时用行首 `!`/`!!`/`!!!` 标级（2 中度 / 3 核心 / 4 重构，缺省 1 一般），窗口按级配色——中度黄、核心橙红、重构紫，doing 光条与呼吸动效跟随分级色，行首带对应 `!` 标记。子项自动继承父项分级；事后改级用新命令 `level <序号|id> <1-4>`
- **SKILL.md 自动触发规则**：「何时开启」新增 AI 判定条件（≥4 步、跨 ≥3 轮、多文件改造、逐项排障、长耗时环节），满足即主动开窗并一句话告知，不再依赖用户记得技能存在；1–2 步小任务明确不开

### 变更

- **正文文字提亮**：一级待办 `#8A9099 → #A9B1BB`、次级文字 `#5C626A → #70767F`，深色底上对比度明显提升
- `list` 输出对 2 级以上条目带 `!`/`!!`/`!!!` 标记；数据文件 steps 增加 `level` 字段（老数据自动归一化为 1）；`Get-DataHash` 纳入 `level`，分级变化触发窗口整表重建

## [1.5.5] - 2026-12-07

### 修复

- **在 Codex 里开记事本会留下一个 PowerShell 终端窗口**：记事本窗口是长驻进程，此前一直挂在调用方（Codex / 终端）的控制台上，该控制台不随命令结束而销毁，桌面因此多出一个终端窗口。GUI 启动即调用 `FreeConsole()` 释放控制台，并把标准输出/错误改到空设备，窗口不再拖住终端

## [1.5.4] - 2026-12-07

### 变更

- **脚本目录压平为一级**：`scripts/lib/` 与 `scripts/gui/` 下的 11 个模块合并进 `scripts/`，满足 WorkBuddy 技能平台「根目录/二级目录/文件」的两级结构限制，Release zip 可直接上传平台。`np.ps1` / `notepad-gui.ps1` / `main.ps1` 的 dot-source 路径改为同目录引用（`$PSScriptRoot`），功能无变化

## [1.5.3] - 2026-12-07

### 修复

- **Tab 条右侧没靠边**：右侧缩放手柄从标题栏底开始，盖住了 Tab 条右端 8px，露出一道深色竖条。手柄起点下移到 Tab 条下方，Tab 条背景铺满窗口宽度

## [1.5.2] - 2026-12-07

### 修复

- **待办多了最后一行被遮**：滚动容器 `content` 的高度被固定成视口高度，滚到底时末几行的本地坐标超出 `content` 边界，被 WinForms 父面板裁掉一截。现在 `content` 高度跟随实际内容总高，两页重建行后同步更新；滚动位置收敛时先复位再跳转，避免 early return 让 `content.Top` 停在旧值

## [1.5.1] - 2026-12-07

### 修复

- **点 ▶ 后 WorkBuddy 退出最大化**：自动粘贴置前时无条件调用了 `ShowWindow(SW_RESTORE)`，该命令会把最大化窗口还原成普通窗口。现在只在窗口最小化时才还原；置前失败时不再发送按键，文本留在剪贴板并提示手动 Ctrl+V

## [1.5.0] - 2026-12-07

### 新增

- **快捷命令页**：顶部 Tab 在「规划 / 待办」和「快捷命令」之间切换。常用指令按 `标签|指令` 收藏，Enter 保存，点 ▶ 直接粘贴进 WorkBuddy 对话输入框（只粘贴、不发送，确认后自己回车）。找不到窗口或粘贴失败时，文本留在剪贴板并提示手动 Ctrl+V
- **个人习惯持久化**：收藏落在 `%USERPROFILE%\.workbuddy\notepad\quickcommands.json`，用户级全局一份，跨对话、跨重启都在，不受 `clear` 影响。每条记录使用次数和最近使用时间，用得越多排得越前
- **AI 侧命令**：`qcmd-list` / `qcmd-add` / `qcmd-use`（简写 `qcmd`）/ `qcmd-paste` / `qcmd-rm` / `tab quick|plan`。AI 读 `qcmd` 输出的 TEXT 即可按收藏指令执行
- 快捷命令页支持双击编辑指令、右键改标签 / 删除；两页共用列表与自绘深色滚动条

### 实现

- 新增 `lib/quickstore.ps1`（全局 JSON、原子写、写前重读防多窗口覆盖）、`lib/paste.ps1`（UIA 聚焦 + Ctrl+V 输入）、`gui/tabs.ps1`、`gui/quickcmd.ps1`
- 切页走 `<data>.tab` 哨兵文件，600ms 内生效；`RenderAll` 按当前 Tab 分流，避免两套行控件互相干扰
- 自动粘贴不用 `ValuePattern.SetValue`：Electron 里它只改 DOM、React 状态拿不到，回车发不出去；改为 UIA 只负责聚焦，输入走真实键盘事件

## [1.4.1] - 2026-12-04

### 修复

- **内联编辑退不出来**：双击进入编辑后，点别的条目、点空白、点按钮，编辑框都还停着不动。根因是 1.3.x 拆文件时把 `txtEdit` 的 `KeyDown` / `Leave` 四条绑定丢了；而行内是 Panel + Label，**Label 不可获得焦点**，点它编辑框根本收不到 `Leave`。现在行、圆点、删除键、列表空白、标题栏、底部按钮、窗体失活统一走 `Stop-Edit`，Enter 提交 / Esc 取消也补回来了
- **提交编辑会吃掉当前这一次点击**：`Finish-Edit` 以前同步 `RenderAll`，在控件自己的点击回调里销毁重建，会把同一次的双击（改完 A 立刻双击 B）和圆点 Click 一起吞掉。改为 `Request-RenderAll` 用 1ms 定时器延后一拍重建
- 行重建后编辑框位置按新行高重算（`Set-EditBoxBounds`），改完字行变高、缩放字号后不会再错位；重建时顺手收掉残留的拖拽插入线

## [1.4.0] - 2026-12-04

### 新增

- **多对话多窗口**：桌面不再限制一个记事本。归属键从「工作区」改成「会话 ID」（`CODEBUDDY_SESSION_ID`），取 SHA256 前 8 位做短码，数据落在 `.workbuddy\notepad\sessions\<短码>.json`。同一对话恒定一份数据、一个窗口，换对话自动换一套，**A 对话的更新不可能写到 B**
- **窗口标题跟随对话**：`open -Title "升级3：多对话记事本"` 写入标题，标题栏显示主标题 + 右侧短码（`#a1b2`，颜色按短码取模六色板），`Form.Text` 同步成 `标题 · #短码`，Alt+Tab 也能区分。`title "新标题"` 可在不重开窗的情况下热改
- `windows` 命令：列出桌面所有窗口的短码 / 标题 / pid / 进度 / 数据路径，当前对话那行带 `*`
- `closeall` 命令：一次关掉全部窗口；`close` 则只关自己的
- 窗口上限 4 个，第 5 个 `open` 按 `ts` 淘汰最久没动静的，输出 `EVICTED=#短码`
- 首开窗口按已有窗口数错位偏移（`-Cascade n`），不再几个记事本完全叠在一起
- 旧版 `notepad.json` 自动迁移：仅当本对话第一次开窗且 `sessions\` 为空时认领一次，多对话并存时绝不迁移
- 归属校验：窗口启动时比对数据文件的 `session` 与入参，不一致写 `SESSION_MISMATCH` 到 err log 并拒绝启动

### 修复

- **速记框输入即报错**：`gui/main.ps1` 里调的 `Get-Data` / `Save-Data` 从未定义过，一敲字就抛命令未找到、速记落不了盘。改用 `Get-NotepadData` / `Save-NotepadData`
- **折叠态改字号后标题栏错位**：`Apply-Layout` 首行对折叠态直接 `return`，而 `Set-Zoom` 折叠时改了窗宽。抽出 `Set-BarLayout` 单独排布标题栏，折叠分支也会调用
- 诊断快照补上 `Form.Text` / `Location` / `Session` / `Short` / `Data`，多窗口排查时能直接从 dump 看出归属

### 变更

- 废弃全局 `.active` 单条登记与 `Close-ForeignWindows`，改为 `%USERPROFILE%\.workbuddy\notepad\windows\<短码>.json` 的目录式清单
- `ipc.ps1` 新增 `Add-WindowRecord` / `Remove-WindowRecord` / `Get-WindowRecords` / `Close-WindowRecord`

## [1.3.1] - 2026-12-04

### 修复

- **点圆点切换状态仍卡近一秒**：`Write-FileAtomic` 给 `File.Replace` 传了 `$null` 备份路径，PowerShell 把 `$null` 绑定成空字符串，.NET 直接报「路径的形式不合法」。8 次退避累计约 900ms 才落到兜底 `WriteAllText`，所以每次保存都慢。改为生成真实 `.bak` 临时路径，重试降到 3 次；实测单次保存从 ~950ms 降到 15–30ms
- **滚动滚轮弹异常框并退出窗口**：`list.Add_MouseWheel` 里写了 `$_.SuppressKeyPress = $true`，但滚轮事件参数是 `MouseEventArgs`，没有这个属性（它是 `KeyEventArgs` 的成员）。条目多到需要滚动时必崩，已删
- **`Ctrl` + `+` / `-` / `0` 潜在崩溃**：窗体 `KeyDown` 的 `switch ([string]$e.KeyCode)` 脚本块里 `$_` 会被换成输入字符串，再写 `$_.SuppressKeyPress` 就是对字符串赋值。改为先把事件参数存到 `$e`，全程用 `$e`

## [1.3.0] - 2026-12-04

### 修复

- **状态切换迟钝、整表闪一下**：`Set-StatusById` 原本每次都全量 `Render()`，且原子写改时间戳导致 600ms 轮询再渲染一遍。现在改为增量渲染：`RenderAll()` 只在数量/顺序/文字变化时重建，`RenderRow()` 只更新受影响行；用内容哈希（排除 `updated` 时间戳）替代文件时间戳做变更检测。设 `doing` 时连带降级的那一行也会一起更新
- **滚动条是白色、和深色主题不搭**：`Panel.AutoScroll` 用系统原生滚动条，改不了颜色。改为自绘：8px 深色轨道 `#2B2F35` + 灰色滑块 `#8A9099`，支持滚轮、滑块拖动、轨道点击翻页

### 变更

- 默认窗口 400×560 → **480×680**，最小 320×400 → 360×460；基准字号 9 → 10.5pt，行高基准 26 → 32px，标题栏/按钮/输入框同比放大
- 旧 `.pos` 里存过旧默认尺寸的自动迁移到新默认
- 拖动排序的插入线位置改用 `$script:scrollOffset` 换算，不再依赖 `AutoScrollPosition`

### 重构

- 1298 行的单文件 GUI 拆成模块，主入口只剩 8 行薄包装：

```
scripts/
  np.ps1                  CLI 入口
  lib/storage.ps1         JSON 读写、原子写、内容哈希
  lib/ipc.ps1             单例、pid、.active、关闭哨兵
  gui/main.ps1            窗体与控件创建、事件绑定、轮询、启动
  gui/theme.ps1           调色板、字体、S() 缩放
  gui/layout.ps1          响应式布局、折叠、缩放
  gui/tasklist.ps1        行渲染、增量更新、排序、编辑、右键动作
  gui/scrollbar.ps1       自绘深色滚动条
```

dot-source 共享 `$script:` 作用域，命令与数据格式完全兼容。

### 验证

实测：一次状态切换 `all=2 row=1`（全量次数不动）；自绘滚动条深灰轨道 + 灰滑块可见；12 条含长条目行高 32/52；四种启动场景、跨工作区替换、关闭清理、命令层回归全部通过。

## [1.2.1] - 2026-12-04

### 修复

- **深色背景上文字全黑、看不清**：`Render` 里的 `foreach ($c in @($list.Controls))` 把脚本级调色板 `$C` 覆盖成了控件对象（PowerShell 变量名不区分大小写），`Cl $C.Fg` 取到空值，`Control.ForeColor = Color.Empty` 又回落到系统黑色。调色板改名 `$Pal`，循环变量改名 `$ctl`
- **待办条目显示不全、被截断**：关掉 `AutoEllipsis`，行高按 `TextRenderer.MeasureText` 实测自适应，长条目正常折行
- **界面发窄、最后一行被挡住**：行宽改为「列表宽 − 26」给竖向滚动条留位置，不再触发横向滚动条；默认窗口从 340×560 提到 400×560，列表与速记的高度分配从 0.58 / 0.42 调到 0.62 / 0.38
- **旧版窗口宽度被沿用**：曾保存过旧默认宽度 340 且字号未缩放时，视为「没手动改过」，回落到新的默认宽度

### 新增

- **桌面全局单窗口**：`np.ps1 open` 会先读 `%USERPROFILE%\.workbuddy\notepad\.active`，把属于别的工作区 / 别的对话的遗留窗口请走（先哨兵、1.5 秒超时再强杀），再开当前工作区的窗口，输出 `CLOSED_OTHERS=<路径>`。切换对话后旧窗口不再滞留在桌面
- 窗口即可退出时主动让出 `.active` 登记，用户直接点 `×` 也不会留下脏记录
- `%TEMP%\np-dump-on` 排障开关：存在时每秒把每个控件的颜色 / 字体 / 尺寸写进 `%TEMP%\np-dump.txt`

### 变更

- 拖动排序的插入线位置改为按每行实际高度累加计算，不再依赖固定行高

## [1.2.0] - 2026-12-04

### 新增

- **窗口可拉伸**：拖右边缘、底边、右下角改尺寸，带最小尺寸限制；布局改为响应式，所有控件按窗口宽高实时计算
- **字号缩放**：`Ctrl` + `+` / `-` / `0`，范围 0.8×–1.8×，窗口尺寸与字号同比缩放
- **双击编辑条目**：内联改名，回车保存、`Esc` 取消、清空即删除；编辑期间挂起外部刷新，不会冲掉正在输入的内容
- **拖动排序**：按住条目文字上下拖，超过 6px 进入排序，目标位置有蓝色插入线
- **右键菜单**：条目上可标记完成 / 退回待办 / 编辑 / 复制这一行 / 删除；空白处可复制全部 / 清空已完成 / 重置。深色渲染
- 界面状态记忆扩展为六段：`x,y,w,h,collapsed,zoom`，兼容旧版两段格式

### 变更

- **单击条目文字不再切换状态**，切状态只走左侧圆点 —— 否则双击会先触发两次单击把状态连翻两格
- 底部提示语改为快捷键说明，按钮宽度随窗口宽度按比例分配
- `close` 改为先写哨兵文件请窗口自行退出，3 秒无响应才强制结束；强杀时返回 `CLOSED_FORCED`

### 修复

- **写入非原子**：三个写入点全部改为临时文件 + `File.Replace` 并带重试。此前窗口有概率读到半截 JSON 并渲染成空清单，与 `references/troubleshooting.md` 里写的要求不符
- 折叠状态只写在文档里、代码其实没持久化，现已真正保存并恢复
- 删除 `np.ps1` 中指向不存在的 `launch.vbs` 的死变量
- 单例检测增加进程名校验，pid 被系统复用时不再误判窗口仍存活
- 折叠态启动时列表宽度未初始化，可能因负宽度导致启动异常

## [1.1.0] - 2026-12-04

### 变更

- `SKILL.md` 重构：主文件从 182 行压到 150 行内，只留**决策与纪律**
- 新增「快速开始」三步式上手、「工作流」节拍、「输出约定」（正文不复述清单、优先用 id 引用）、「失败时怎么办」症状对照表
- 详细内容拆到按需加载的 `references/`：
  - `references/commands.md` —— 完整命令表、`list` 输出格式、数据文件 JSON、序号与 id 的区别
  - `references/troubleshooting.md` —— 排障顺序、日志位置，以及改脚本前必读的 7 条实现要点
- CI 同步校验并打包 `references/`

## [1.0.2] - 2026-12-04

### 新增

- frontmatter 补 `slug` / `displayName` / `summary`，满足 SkillHub CLI 与 Agent 发布路径的必填要求（网页发布读 `name` / `display_*`，两套字段并存互不影响）

## [1.0.1] - 2026-12-04

### 修复

- README 的 `git clone` 地址补成真实仓库地址

## [1.0.0] - 2026-12-04

首个版本。

### 新增

- 桌面置顶悬浮窗：无边框、圆角、深色主题，可拖动、位置记忆、可折叠成标题栏
- 目标 / 待办 / 速记三段式面板，单击圆点循环切换「待办 → 进行中 → 完成」，全局只允许一个进行中
- 底部进度条与 `已完成/总数` 计数
- 与 AI 双向同步：窗口 600ms 轮询数据文件，AI 侧的改动实时反映；窗口内的点击 AI 下一轮也能读到
- `np.ps1` 命令行入口：`open` / `close` / `list` / `goal` / `add` / `addmany` / `do` / `done` / `note` / `clear` / `reset`
- 一键复制为 `[ ] / [>] / [x]` 纯文本清单，可直接贴回对话
- 数据按工作区隔离存放，互不干扰

### 已知限制

- 仅支持 Windows（依赖 WinForms 与 WMI）
- 靠轮询同步，非毫秒级
- 同一份数据只允许一个窗口
