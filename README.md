# 对话记事本 (chat-notepad)

> 和 AI 对话排查问题时，多个待办一刷就找不到了 —— 这个技能在桌面常驻一个悬浮窗，把**当前目标、待办清单、做到第几步**一直摆在你眼前。

![platform](https://img.shields.io/badge/platform-Windows-blue)
![license](https://img.shields.io/badge/license-MIT-green)
![powershell](https://img.shields.io/badge/PowerShell-5.0%2B-5391FE)

![截图](assets/screenshot.png)

## 它是什么

一个 WorkBuddy / Claude Code 技能包，外加一个真正的 Windows 桌面悬浮窗。窗口浮在所有窗口之上，不挡聊天界面，也不需要开浏览器。

## 特性

- **置顶悬浮**：无边框、圆角、深色，拖标题栏移动，位置会记住
- **三段式面板**：目标 / 规划待办 / 速记，都是排查问题时需要一直盯的东西
- **状态机**：单击圆点循环切换 `待办 → 进行中 → 完成`，全局只允许一个「进行中」，一眼看出做到哪一步
- **双向同步**：AI 改数据文件，窗口 600ms 内刷新；你在窗口里点的，AI 下一轮也读得到
- **折叠**：点 `—` 或按 `Esc` 收成一条标题栏，不挡视线
- **一键复制**：把清单导成 `[ ] / [>] / [x]` 纯文本，直接贴回对话
- **零依赖**：PowerShell + WinForms，不用装任何第三方库

## 安装

### 方式一：下载 Release（最简单）

1. 到 [Releases](../../releases) 下载最新的 `chat-notepad.zip`
2. 解压，把整个 `chat-notepad` 文件夹放到：

   ```
   %USERPROFILE%\.workbuddy\skills\
   ```

   项目级安装则放到 `<项目目录>\.workbuddy\skills\`
3. 重启 WorkBuddy

### 方式二：git clone

```bash
cd %USERPROFILE%\.workbuddy\skills
git clone https://github.com/Kyle9257/chat-notepad.git chat-notepad
```

之后 `git pull` 即可升级。

### 方式三：让 AI 帮你装

把 zip 交给 WorkBuddy，说一句：

> 帮我把这个技能装到用户级技能目录，并重启后生效

### 装完的目录结构

```
~/.workbuddy/skills/chat-notepad/
├── SKILL.md                      # 技能主文件，AI 读这个
├── README.md
├── CHANGELOG.md
├── LICENSE
├── references/                   # 按需加载的详细文档
│   ├── commands.md               # 完整命令表 + 数据格式
│   └── troubleshooting.md        # 排障 + 改脚本前必读
├── assets/                       # 截图与图标，不参与运行
└── scripts/
    ├── np.ps1                    # 命令行入口
    └── notepad-gui.ps1           # 悬浮窗本体
```

### 不装技能也能用

只想用窗口、不需要 AI 联动：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File ".\chat-notepad\scripts\np.ps1" open
```

## 使用

装好后在任意对话里说：

> 开启记事本

AI 会拉起窗口，并把当前任务的目标和步骤写进去；每完成一步，窗口里的圆点自己变成勾。

手动用命令行也行：

```powershell
$np = "$env:USERPROFILE\.workbuddy\skills\chat-notepad\scripts\np.ps1"

& $np open                     # 打开窗口
& $np goal "排查启动崩溃"       # 设置目标
& $np add "复现问题"            # 加一条待办
& $np do  1                    # 标记为进行中
& $np done 1                   # 标记为完成
& $np note "怀疑是空指针"        # 追加速记
& $np list                     # 查看当前状态
& $np close                    # 关闭窗口
```

完整命令表见 [references/commands.md](references/commands.md)。

## 数据存放

每个工作区独立一份，互不干扰：

```
<工作区>/.workbuddy/notepad/notepad.json
```

纯 JSON，可以直接编辑，窗口会自动刷新。同一目录下的 `.pid` 用于单例检测，`.pos` 记住窗口位置。

## 环境要求

- **Windows 10 / 11**（依赖 WinForms 与 WMI，不支持 macOS / Linux）
- Windows PowerShell 5.0+ 或 PowerShell 7+
- 无需第三方依赖

## 已知限制

- 靠 600ms 轮询感知外部改动，不是毫秒级
- 同一份数据只允许一个窗口
- 折叠状态与窗口位置按数据文件分别记忆

## 卸载

删除 `~/.workbuddy/skills/chat-notepad` 目录即可。各工作区的 `.workbuddy/notepad/` 需要单独清理。

## 开发

```powershell
# 直接跑
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/np.ps1 open
```

改完 `scripts/*.ps1` 后务必确认文件仍是 **UTF-8 with BOM** —— PowerShell 5.1 读无 BOM 的 UTF-8 会把中文解析成乱码。CI 里也有这项检查。

## License

MIT，见 [LICENSE](LICENSE)。
