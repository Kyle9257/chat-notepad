# 对话记事本 (chat-notepad)

> 长对话里步骤一刷就过，规划容易忘、重复指令打不完 —— 这个 Codex Plugin 在桌面常驻一个悬浮窗，**盯住任务规划**，并把**常用指令**收在旁边一键送入对话。

![platform](https://img.shields.io/badge/platform-Windows-blue)
![license](https://img.shields.io/badge/license-MIT-green)
![python](https://img.shields.io/badge/Python-3.10%2B-3776AB)
![qt](https://img.shields.io/badge/PySide6-Qt%20Quick-41CD52)

![对话记事本 Python + QML 迁移版界面预览](assets/screenshot.png)

一个面向 Codex 的 Windows 插件，包含 `chat-notepad` Skill 与桌面悬浮窗。当前桌面程序由 Python、PySide6 和 Qt Quick/QML 实现；项目仍保留旧版 PowerShell 文件供兼容参考，迁移状态见 [Python/QML 迁移记录](docs/python-qml-migration.md)。

源码开发环境可在仓库根目录创建虚拟环境并安装：

```powershell
python -m venv .venv
.venv\Scripts\python -m pip install -e .
.venv\Scripts\chat-notepad open --title "当前对话主题"
```

VS Code 中打开仓库后按 **F5**，选择 **Chat Notepad (QML)** 即可启动并调试；也可以运行 **Terminal → Run Task → Run Chat Notepad**。首次打开时安装推荐的 Python 扩展，并先在终端执行上面的依赖安装命令。示例窗口数据保存在 `.workbuddy\vscode-preview.json`，不会覆盖日常对话数据。

Windows x64 便携 ZIP 已构建，并在隔离的临时用户目录中验证了解压安装、升级保留旧版本、稳定启动器参数转发，以及打包 GUI 的启动、登记和关闭。真实桌面上的布局与 DPI 裁切仍需目视验收。

当前界面支持规划与快捷命令两页、顶层规划添加、嵌套待办展示、任务分级、速记、多窗口登记和 `.pos` 窗口状态兼容。快捷命令会尝试粘贴到已打开的 Codex/ChatGPT 窗口；无法粘贴时，文本仍保留在剪贴板。

底部输入框或“+”可添加顶层规划；单击待办行会将其设为进行中，双击会标记完成并保留该行选中高亮，行尾按钮可删除待办。右键菜单已移除；二级待办的新增和级别调整可通过 CLI 完成。

Windows 便携包可在 64 位 Python 环境中构建：先执行 `.venv\Scripts\python -m pip install -e ".[build]"`，再运行 `powershell -ExecutionPolicy Bypass -File scripts\build_windows.ps1`。版本化 ZIP 输出到 `dist\chat-notepad-windows-x64-<版本>.zip`；若压缩阶段失败，可用 `-ArchiveOnly` 从已有构建目录重试。解压后运行 `install_portable.ps1`，再通过 `%LOCALAPPDATA%\ChatNotepad\chat-notepad.cmd` 启动；升级会保留旧版本，任务数据仍存放在原有 Codex 数据目录。

## 功能一：任务规划

把当前目标、待办、完成进度一直摆在眼前，不随对话滚动消失。AI 每完成一步自动打勾，你也能在窗口里直接勾选，双向同步。

**当前界面能力**：规划页展示任务状态、分级、进度和速记；快捷命令页管理常用指令。窗口置顶，可调整大小、折叠和缩放；规划数据按对话隔离，快捷命令按用户共享。

命令示例：

```powershell
$np = Join-Path $env:LOCALAPPDATA 'ChatNotepad\chat-notepad.cmd'
& $np open --title "排查启动崩溃" # 开窗，标题即对话主题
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

## 快捷命令

多轮对话或重开对话后，总有几条指令要重复发给 AI。把它们在窗口里收藏，用的时候点一下直接进对话输入框，不用重新打字。

- **页面切换**：规划页与快捷命令页可在窗口内切换；CLI 支持 `tab quick` / `tab plan`。
- **收藏管理**：通过 `qcmd-add` 添加 `标签|指令`，用 `qcmd-list` 查看，`qcmd-rm` 删除。
- **粘贴指令**：`qcmd-paste` 或界面操作会尝试将文本粘贴到已打开的对话窗口，但不会发送；目标不可用时文本仍保留在剪贴板。
- **用户级保存**：收藏存储在 `%USERPROFILE%\.codex\chat-notepad\quickcommands.json`，跨对话共享。

命令示例：

```powershell
& $np qcmd-add "排查模板|帮我定位这个问题：`n1. 看日志`n2. 复现`n3. 给结论"
& $np qcmd-list                # 列出全部收藏（含 id / 使用次数）
& $np qcmd 3803a6              # 输出指令原文，AI 可直接执行
& $np qcmd-paste 3803a6        # 次数 +1，粘贴到对话输入框
& $np tab quick                # 让窗口切到快捷命令页
```

## Plugin 结构

根目录 `plugin.json` 是 Agent Plugins 可移植清单，Codex 也可使用 `.codex-plugin/plugin.json` 兼容清单。宿主从 `skills/` 发现 Skill；Windows 桌面运行时通过单独的便携 ZIP 分发，安装后 Skill 调用稳定启动器。

## 安装

Plugin 安装会提供 Skill；桌面运行时是独立的 Windows 便携 ZIP，需要单独构建或获取 Release 并运行包内的 `install_portable.ps1`。完成后 Skill 通过稳定启动器打开窗口。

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

只想用窗口、不需要 AI 联动，先安装 Windows 便携包，再运行：

```powershell
& "$env:LOCALAPPDATA\ChatNotepad\chat-notepad.cmd" open
```

## 用法

装好后在任意对话里说：

> 开启记事本

Codex 会拉起窗口，把当前任务的目标和步骤写进去；每完成一步，窗口里的圆点自己变成勾。完整命令表见 [skills/chat-notepad/references/commands.md](skills/chat-notepad/references/commands.md)。

### 窗口里怎么操作

| 操作 | 效果 |
|---|---|
| 在底部输入框输入后回车，或点“+” | 添加顶层规划 |
| 单击待办行 | 设为进行中 |
| 双击待办行 | 标记完成并保持该行选中 |
| 拖动待办行 | 调整顺序 |
| 点行尾删除按钮 | 删除待办 |
| 右键待办行 | 无右键菜单 |
| `sub` / `submany` / `level` CLI 命令 | 新增二级待办、调整分级 |
| `Esc` | 折叠 / 展开 |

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

- **Windows 10 / 11**；当前桌面运行时不支持 macOS / Linux。
- 使用便携包时无需单独安装 Python；源码开发需要 Python 3.10+、项目依赖和 Windows PowerShell。
- 通过 Plugin 使用 Skill 时，需要 Codex 本地桌面执行器（Plugin 清单已标记 `requires_local_executor`）。

## 已知限制

- 靠 600ms 轮询感知外部改动，不是毫秒级
- 编辑条目或拖动排序时，外部改动会延后到停手后才同步
- 同一份数据只允许一个窗口；不同会话可以各自开窗，目前没有固定窗口数上限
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
# 安装源码开发依赖后，在仓库根目录运行
.venv\Scripts\chat-notepad.exe open --title "开发预览"
.venv\Scripts\python.exe -m unittest discover -s tests
```

桌面 QML 代码位于 `src/chat_notepad/qml/`；Python CLI 与窗口服务位于 `src/chat_notepad/`。

## License

MIT，见 [LICENSE](LICENSE)。
