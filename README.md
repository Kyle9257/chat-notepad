# 对话记事本 (chat-notepad)

> 长对话里步骤一刷就过，规划容易忘、重复指令打不完 —— 这个 Codex Plugin 在桌面常驻一个悬浮窗，**盯住任务规划**，并把**常用指令**收在旁边一键送入对话。

![platform](https://img.shields.io/badge/platform-Windows-blue)
![license](https://img.shields.io/badge/license-MIT-green)
![python](https://img.shields.io/badge/Python-3.10%2B-3776AB)
![qt](https://img.shields.io/badge/PySide6-Qt%20Quick-41CD52)

![对话记事本 Python + QML 迁移版界面预览](assets/screenshot.png)

一个面向 Codex 的 Windows 插件，包含 `chat-notepad` Skill 与桌面悬浮窗。Python 负责命令、任务状态与 JSON 持久化；PySide6 + Qt Quick/QML 负责原生窗口和交互。当前 Python/QML 迁移分支正在逐步替换旧 PowerShell + WinForms 实现，迁移状态见 [Python/QML 迁移记录](docs/python-qml-migration.md)。

迁移分支目前提供源码预览。开发环境可在仓库根目录创建虚拟环境并安装：

```powershell
python -m venv .venv
.venv\Scripts\python -m pip install -e .
.venv\Scripts\chat-notepad open --title "当前对话主题"
```

VS Code 中打开仓库后按 **F5**，选择 **Chat Notepad (QML)** 即可启动并调试；也可以运行 **Terminal → Run Task → Run Chat Notepad**。首次打开时安装推荐的 Python 扩展，并先在终端执行上面的依赖安装命令。示例窗口数据保存在 `.workbuddy\vscode-preview.json`，不会覆盖日常对话数据。

面向最终用户的独立 Windows 运行时与插件安装包仍在迁移计划中。

> 下方较早的功能说明记录的是 PowerShell + WinForms 版行为。当前迁移版已实现双页界面、目标与嵌套待办、进度、分级、速记、快捷命令收藏及 `.pos` 窗口状态兼容。快捷命令会复制到剪贴板；自动粘贴、窗口登记和免安装打包仍在迁移中。

当前 Python/QML 界面中，单击待办行会将其设为进行中，双击待办行会标记完成并保留该行选中高亮；右键菜单提供文字编辑等操作。

## 功能一：任务规划

把当前目标、待办、完成进度一直摆在眼前，不随对话滚动消失。AI 每完成一步自动打勾，你也能在窗口里直接勾选，双向同步。

**窗口结构（v2.0.0）**：顶部为透明图标、版本与最小化 / 最大化还原 / 关闭按钮，图标按自身宽高比撑满首行；下一行是左侧信号灯与当前对话主题，进度和归属短码靠右贴在同一行。左侧横杆、竖杆与底杆连续圆滑衔接。下方保留待办清单、添加行、速记框、进度条和底部三个操作按钮。

当前进行项控制整窗配色：L1 绿、L2 黄、L3 红；L4 保留紫色并亮红灯，无进行项恢复绿色。完成勾始终为绿色。最小化后可从任务栏恢复，Esc 继续支持折叠。

- **一对话一窗口**：数据按对话隔离，同时开几个对话就有几个记事本，各写各的，互不串号。桌面最多同时 4 个，第 5 个会淘汰最久没动静的
- **状态机**：单击左侧圆点循环切换 `待办 → 进行中 → 完成`，全局只允许一个「进行中」，一眼看出做到哪一步。AI 侧 `done` / `do` 命令同样受此约束
- **双向同步**：AI 改数据文件，窗口 600ms 内刷新；你在窗口里勾选、改文字、拖动排序、写速记，AI 下一轮 `list` 就能读到真实状态
- **随手改**：双击条目内联改名（回车保存，清空即删）；按住文字上下拖动排序；右键条目标记完成 / 退回 / 编辑 / 复制 / 删除，右键空白复制全部 / 清空已完成 / 重置
- **长条目自动换行**：行高按文字实测，写多长都看全；待办多了出现滚动条（自绘深色），滚到底最后一行完整可见
- **AI 写入**：`goal` 设目标，`add` / `addmany` 加待办（批量时首个自动设为进行中），`done` / `do` / `todo` 改状态，`note` 写速记
- **一屏掌控**：`Esc` 收成一条标题栏；`Ctrl` + `+` / `-` / `0` 调字号（0.8×–1.8×）；拖右边缘 / 底边 / 右下角改尺寸；位置、尺寸、折叠状态、字号都记住
- **一键复制**：把清单导成 `[ ] / [>] / [x]` 纯文本，直接贴回对话

命令示例：

```powershell
$np = Resolve-Path '.\skills\chat-notepad\scripts\np.ps1' # 仓库开发模式
& $np open -Title "排查启动崩溃"   # 开窗，标题即对话主题
& $np goal "排查启动崩溃"         # 设目标
& $np addmany @'
复现问题
定位根因
回归验证
'@                                # 批量加待办，首个自动进行中
& $np done 1                      # 第 1 步完成
& $np do 2                        # 第 2 步进行中（自动把其它 doing 降回 todo）
& $np note "怀疑是空指针"          # 速记
& $np list                        # 查看真实状态
```

`list` 输出以清单为主体，附会话与窗口状态，`id` 稳定可跨轮次引用：

```
GOAL: 排查启动崩溃
[x] 1. 复现问题  (id:fce6b3)
[>] 2. 定位根因  (id:3803a6)
[ ] 3. 回归验证  (id:78a87d)
PROGRESS: 1/3
```

## 功能二：快捷命令

多轮对话或重开对话后，总有几条指令要重复发给 AI。把它们在窗口里收藏，用的时候点一下直接进对话输入框，不用重新打字。

- **顶部 Tab 切换**：「规划 / 待办」与「快捷命令」两页，窗口里点一下即切；AI 侧用 `tab quick` / `tab plan`
- **收藏**：在页2 输入框按 `标签|指令` 格式输入，Enter 保存（指令可多行，Shift+Enter 换行）；AI 侧用 `qcmd-add "标签|指令"`
- **一键送入**：点行首 ▶，指令直接粘贴进 Codex / ChatGPT 桌面对话输入框（**只粘贴、不发送**，确认后自己回车）。找不到窗口或置前失败时，文本留在剪贴板并提示手动 Ctrl+V，不误触别的输入框
- **个人习惯绑定**：收藏落在 `%USERPROFILE%\.codex\chat-notepad\quickcommands.json`，用户级全局一份，跨对话、跨重启都在，不受 `clear` 影响；首次运行会迁移旧 `.workbuddy` 收藏
- **使用历史**：每条记录使用次数和最近使用时间，用得越多排得越前（热词置顶），同次数保持收藏顺序
- **随手管理**：双击指令文字编辑，右键改标签 / 删除；AI 侧 `qcmd-list` / `qcmd` / `qcmd-paste` / `qcmd-rm`

命令示例：

```powershell
& $np qcmd-add "排查模板|帮我定位这个问题：`n1. 看日志`n2. 复现`n3. 给结论"
& $np qcmd-list                # 列出全部收藏（含 id / 使用次数）
& $np qcmd 3803a6              # 输出指令原文，AI 可直接执行
& $np qcmd-paste 3803a6        # 次数 +1，粘贴到对话输入框
& $np tab quick                # 让窗口切到快捷命令页
```

## Plugin 结构

根目录 `plugin.json` 是 Agent Plugins 可移植清单，Codex 也可使用 `.codex-plugin/plugin.json` 兼容清单。两者共同声明这是一个仅桌面可用的 Plugin；宿主从 `skills/` 发现内置 Skill。窗口程序与参考资料跟随 Skill 一起打包，因此 Skill 被加载后可以使用相对路径稳定定位运行入口。

## 安装

### 方式一：从 GitHub Marketplace 安装

```powershell
codex plugin marketplace add Kyle9257/chat-notepad
codex plugin add chat-notepad@chat-notepad
```

### 方式二：加载本地开发副本

```powershell
git clone https://github.com/Kyle9257/chat-notepad.git
Set-Location chat-notepad
codex plugin marketplace add .
codex plugin add chat-notepad@chat-notepad
```

之后在仓库中执行 `git pull` 即可更新开发副本。Release 中的 `chat-notepad-plugin.zip` 用于离线分发和归档；解压后同样可以在其根目录执行后两条本地安装命令。

### 方式三：让 Codex 帮你安装

把仓库地址或解压后的插件目录交给 Codex，说一句：

> 帮我注册并启用这个本地 Codex Plugin

### 装完的目录结构

```
chat-notepad/
├── plugin.json                    # Agent Plugins 可移植清单
├── .codex-plugin/
│   └── plugin.json               # Codex 兼容清单、展示信息与 Skill 入口
├── README.md
├── CHANGELOG.md
├── LICENSE
├── assets/                       # Plugin 商店图标与截图
└── skills/
    └── chat-notepad/
        ├── SKILL.md              # Codex 工作流与调用纪律
        ├── icon.png              # 窗口运行时图标
        ├── icon-titlebar.png
        ├── references/           # 命令与排障文档
        └── scripts/
            ├── np.ps1            # 命令行入口
            ├── notepad-gui.ps1   # 悬浮窗入口
            └── ...               # 窗口、数据、交互与 IPC 模块
```

### 不装技能也能用

只想用窗口、不需要 AI 联动：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File ".\chat-notepad\skills\chat-notepad\scripts\np.ps1" open
```

## 用法

装好后在任意对话里说：

> 开启记事本

Codex 会拉起窗口，把当前任务的目标和步骤写进去；每完成一步，窗口里的圆点自己变成勾。完整命令表见 [skills/chat-notepad/references/commands.md](skills/chat-notepad/references/commands.md)。

### 窗口里怎么操作

| 操作 | 效果 |
|---|---|
| 点左侧圆点 | 待办 → 进行中 → 完成 循环切换 |
| 双击文字 / 右键「编辑文字」 | 内联改名，回车保存，清空即删除该条 |
| 按住文字上下拖 | 调整顺序，松手生效 |
| 右键条目 | 标记完成 / 退回待办 / 编辑 / 复制这一行 / 删除 |
| 右键空白 | 复制全部 / 清空已完成 / 重置 |
| 滚轮 / 拖右侧滑块 / 点轨道 | 滚动列表（自绘深色滚动条） |
| 点顶部「快捷命令」 | 切到页2；输入 `标签\|指令` 后 Enter 收藏 |
| 页2 点 ▶ | 记录使用次数并把指令粘贴到对话输入框（不发送） |
| 页2 双击文字 / 右键 | 编辑指令、改标签、删除 |
| 拖右边缘、底边、右下角 | 改窗口尺寸 |
| `Ctrl` + `+` / `-` / `0` | 字号放大 / 缩小 / 恢复 |
| `Esc` | 折叠 / 展开 |

单击条目文字不切状态，只有左侧圆点切 —— 这样双击才能安全进入编辑。

## 数据存放

任务规划按对话独立一份，快捷命令用户级全局一份：

```
<工作区>/.codex/chat-notepad/sessions/<短码>.json         # 该对话的待办与速记
%USERPROFILE%/.codex/chat-notepad/windows/<短码>.json     # 窗口登记（全局，一个窗口一份）
%USERPROFILE%/.codex/chat-notepad/quickcommands.json      # 快捷命令收藏（全局，跨对话共享）
```

短码来自会话 ID 的 SHA256 前 8 位。纯 JSON，可以直接编辑，窗口会自动刷新。数据同目录下的 `.pid` 用于单例检测，`.pos` 记住窗口位置、尺寸、折叠状态和字号。

Codex 中优先使用 `CODEX_THREAD_ID` / `CODEX_SESSION_ID`。没有会话 ID 时（普通终端手动跑）退回 `<工作区>/.codex/chat-notepad/notepad.json`，一个工作区一份。首次打开会自动迁移同会话的旧 `.workbuddy/notepad` 数据。

## 环境要求

- **Windows 10 / 11**（依赖 WinForms 与 WMI，不支持 macOS / Linux）
- Windows PowerShell 5.0+ 或 PowerShell 7+
- Codex 本地桌面执行器（Plugin 清单已标记 `requires_local_executor`）
- 无需第三方依赖

## 已知限制

- 靠 600ms 轮询感知外部改动，不是毫秒级
- 编辑条目或拖动排序时，外部改动会延后到停手后才同步
- 同一份数据只允许一个窗口；桌面最多同时 4 个窗口（每个对话一个），第 5 个会淘汰最久没活动的那个
- 快捷命令送入对话靠 UI Automation 聚焦与模拟 Ctrl+V；多个 Codex / ChatGPT 桌面窗口并存时取首个可用主窗口
- 界面状态（位置 / 尺寸 / 折叠 / 字号）按数据文件分别记忆

## 最近更新

- **v2.0.0**：重构为 Codex Plugin——新增可移植 `plugin.json` 与 `.codex-plugin/plugin.json` 兼容清单，Skill、运行脚本和参考资料迁入 `skills/chat-notepad/`；会话归属接入 `CODEX_THREAD_ID`，数据迁至 `.codex/chat-notepad` 并自动兼容旧 `.workbuddy` 数据；快捷命令支持 Codex / ChatGPT 桌面窗口
- **v1.13.0**：每行按自己的等级固定配色——写进规划是什么级别就显示什么颜色，不再随「执行到哪一行」切换；删掉 v1.9.0 的 `$LvColors` 皮肤覆盖（那是行色漂移的根因）；`main.ps1` 拆出 `boot-controls` / `boot-events`
- **v1.12.0**：`tasklist.ps1` 拆成 `view-anim` / `view-task` / `data-mutate` / `act-task` 四层，依赖单向；修「写规划不分级」——分级升级为硬性纪律，每条待办都要判「做错了回滚成本多大」
- **v1.11.0**：脚本状态收敛——跨模块可变状态统一进 `state-app.ps1` 的 `$script:App` / `$script:Ui` 两个容器，各模块不再自持状态变量（行为零变化，为后续拆文件铺路）
- **v1.10.2**：标题栏图标放大到按图片宽高比撑满首行（576 宽窗口约 80×43），版本号与窗口按钮居中；折叠高度随首行同步
- **v1.10.1**：进度徽标与会话短码上提到主题同一行、靠右对齐；窗口收窄到标题不足 96 时自动隐掉进度徽标，短码常驻
- **v1.10.0**：重做双行标题栏与交通灯主题，支持最小化、最大化和任务栏恢复；修复 Codex 启动时 PowerShell 控制台闪现，WMI 从进程创建阶段以隐藏窗口方式启动 GUI
- **v1.9.0**：界面骨架随 doing 等级换肤——按钮底色、进度条、Tab 下划线等与当前执行项的分级呼应；默认字号按 Zoom 1.2 布置，新窗口 576×816
- **v1.8.0**：新增任务四级分级——规划里用 `!`/`!!`/`!!!` 标级（中度黄 / 核心橙红 / 重构紫），窗口配色、doing 光条与呼吸动效随级变化，`level` 命令可事后改级；SKILL.md 增加 AI 自动触发规则，多步骤任务不再等用户开口；待办正文文字提亮
- **v1.5.5**：修复在 Codex 里开记事本会留下 PowerShell 终端窗口——GUI 启动后释放自身控制台，不再拖住终端
- **v1.5.4**：脚本目录压平为一级（`scripts/lib/`、`scripts/gui/` 合并进 `scripts/`），满足 WorkBuddy 技能平台两级目录限制，可直接上传 zip
- **v1.5.3**：修复 Tab 条右端没靠边——缩放手柄不再遮挡 Tab 条，背景铺满窗口宽度
- **v1.5.2**：修复待办多了最后一行被裁切——滚动容器高度跟随内容总高，末行完整可见
- **v1.5.1**：修复点 ▶ 后 WorkBuddy 退出最大化——只在窗口最小化时才还原，置前失败不发按键
- **v1.5.0**：新增快捷命令页——Tab 切换、指令收藏持久化、使用历史与热词置顶、一键送入对话栏

完整记录见 [CHANGELOG.md](CHANGELOG.md)。

## 卸载

在 Codex Plugins 中禁用或卸载 `Conversation Notepad`。各工作区的 `.codex/chat-notepad/` 和 `%USERPROFILE%\.codex\chat-notepad\` 是用户数据，需要时再单独清理；旧版 `.workbuddy/notepad/` 不会被自动删除。

## 开发

```powershell
# 直接跑
powershell -NoProfile -ExecutionPolicy Bypass -File skills/chat-notepad/scripts/np.ps1 open
```

改完 `skills/chat-notepad/scripts/*.ps1` 后务必确认入口脚本仍是 **UTF-8 with BOM** —— PowerShell 5.1 读无 BOM 的 UTF-8 会把中文解析成乱码。CI 里也有这项检查。

## License

MIT，见 [LICENSE](LICENSE)。
