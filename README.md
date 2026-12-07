# 对话记事本 (chat-notepad)

> 和 AI 对话排查问题时，多个待办一刷就找不到了 —— 这个技能在桌面常驻一个悬浮窗，把**当前目标、待办清单、做到第几步**一直摆在你眼前。

![platform](https://img.shields.io/badge/platform-Windows-blue)
![license](https://img.shields.io/badge/license-MIT-green)
![powershell](https://img.shields.io/badge/PowerShell-5.0%2B-5391FE)

![截图](assets/screenshot.png)

## 它是什么

一个 WorkBuddy / Claude Code 技能包，外加一个真正的 Windows 桌面悬浮窗。窗口浮在所有窗口之上，不挡聊天界面，也不需要开浏览器。

## 特性

- **置顶悬浮**：无边框、圆角、深色，拖标题栏移动；位置、尺寸、折叠状态、字号都会记住。默认 480×680，大字号
- **一对话一窗口**：同时开几个对话就有几个记事本，各写各的数据，互不串号。标题栏显示对话主题 + 归属短码（`#a1b2`，带颜色），一眼分清哪个是哪个
- **深色滚动条**：自绘轨道与滑块，不再是系统亮白色；支持滚轮、拖动、点轨道翻页
- **可拉伸**：拖右边缘 / 底边 / 右下角调大小；`Ctrl` + `+` / `-` / `0` 在 0.8×–1.8× 之间缩放字号
- **三段式面板**：目标 / 规划待办 / 速记，都是排查问题时需要一直盯的东西
- **长条目自动换行**：行高按文字实测，写多长都能看全，不会被截成省略号
- **状态机**：单击圆点循环切换 `待办 → 进行中 → 完成`，全局只允许一个「进行中」，一眼看出做到哪一步
- **随手改**：双击条目内联改名，按住上下拖动排序，右键菜单标记 / 退回 / 删除 / 复制。切换状态只重绘那一行，不闪整表
- **双向同步**：AI 改数据文件，窗口 600ms 内刷新；你在窗口里改的，AI 下一轮也读得到
- **折叠**：点 `—` 或按 `Esc` 收成一条标题栏，不挡视线
- **一键复制**：把清单导成 `[ ] / [>] / [x]` 纯文本，直接贴回对话
- **快捷命令页**：顶部 Tab 切到页2，收藏重复发送的指令；点 ▶ 直接粘贴到对话输入框（不自动发送），用得越多排得越前。收藏是用户级全局文件，跨对话、跨重启都在
- **零依赖**：PowerShell + WinForms，不用装任何第三方库

## 最近更新

- **v1.5.3**：修复 Tab 条右端没靠边——缩放手柄不再遮挡 Tab 条，背景铺满窗口宽度
- **v1.5.2**：修复待办多了最后一行被裁切——滚动容器高度跟随内容总高，末行完整可见
- **v1.5.1**：修复点 ▶ 后 WorkBuddy 退出最大化——只在窗口最小化时才还原，置前失败不发按键
- **v1.5.0**：新增快捷命令页——Tab 切换、指令收藏持久化、使用历史与热词置顶、一键送入对话栏

完整记录见 [CHANGELOG.md](CHANGELOG.md)。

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
    ├── notepad-gui.ps1           # 悬浮窗入口（薄包装）
    ├── lib/
    │   ├── storage.ps1           # 对话数据读写、原子写、内容哈希
    │   ├── quickstore.ps1        # 快捷命令的全局 JSON 读写
    │   ├── paste.ps1             # 粘贴指令到 WorkBuddy 对话输入框
    │   └── ipc.ps1               # 窗口登记、pid、关闭哨兵
    └── gui/
        ├── main.ps1              # 窗体与控件、事件绑定、轮询
        ├── theme.ps1             # 调色板、字体、S() 缩放
        ├── layout.ps1            # 响应式布局、折叠、缩放、两页显隐
        ├── tabs.ps1              # 顶部 Tab 切换
        ├── tasklist.ps1          # 页1 行渲染、增量更新、排序、编辑
        ├── quickcmd.ps1          # 页2 快捷命令渲染与送入对话栏
        └── scrollbar.ps1         # 自绘深色滚动条（两页共用）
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

& $np open -Title "排查启动崩溃"   # 打开本对话的窗口，标题即对话主题
& $np goal "排查启动崩溃"       # 设置目标
& $np add "复现问题"            # 加一条待办
& $np do  1                    # 标记为进行中
& $np done 1                   # 标记为完成
& $np note "怀疑是空指针"        # 追加速记
& $np list                     # 查看当前状态
& $np title "改个标题"          # 热改窗口标题
& $np windows                  # 列出桌面所有记事本窗口
& $np qcmd-list                # 列出快捷命令收藏
& $np qcmd-add "标签|指令"      # 收藏一条重复指令
& $np qcmd <序号|id>           # 输出指令原文，AI 可直接执行
& $np tab quick                # 让窗口切到快捷命令页
& $np close                    # 关闭本对话的窗口
```

多开对话时，各自 `open` 自己的窗口即可，`windows` 能列出全部。

完整命令表见 [references/commands.md](references/commands.md)。

### 窗口里怎么操作

| 操作 | 效果 |
|---|---|
| 点左侧圆点 | 待办 → 进行中 → 完成 循环切换 |
| 双击文字 / 右键「编辑文字」 | 内联改名，回车保存，清空即删除该条 |
| 按住文字上下拖 | 调整顺序，松手生效 |
| 右键条目 | 标记完成 / 退回待办 / 编辑 / 复制这一行 / 删除 |
| 右键空白 | 复制全部 / 清空已完成 / 重置 |
| 点顶部「快捷命令」 | 切到页2；输入 `标签\|指令` 后 Enter 收藏 |
| 页2 点 ▶ | 记录使用次数并把指令粘贴到对话输入框（不发送） |
| 页2 双击文字 / 右键 | 编辑指令、改标签、删除 |
| 拖右边缘、底边、右下角 | 改窗口尺寸 |
| `Ctrl` + `+` / `-` / `0` | 字号放大 / 缩小 / 恢复 |
| `Esc` | 折叠 / 展开 |

单击条目文字不切状态，只有左侧圆点切 —— 这样双击才能安全进入编辑。

## 数据存放

每个对话独立一份，互不干扰：

```
<工作区>/.workbuddy/notepad/sessions/<短码>.json          # 该对话的待办与速记
%USERPROFILE%/.workbuddy/notepad/windows/<短码>.json      # 窗口登记（全局，一个窗口一份）
```

短码来自会话 ID 的 SHA256 前 8 位。纯 JSON，可以直接编辑，窗口会自动刷新。数据同目录下的 `.pid` 用于单例检测，`.pos` 记住窗口位置、尺寸、折叠状态和字号。

没有会话 ID 时（普通终端手动跑）退回 `<工作区>/.workbuddy/notepad/notepad.json`，一个工作区一份。

桌面最多同时 4 个窗口，超了自动淘汰最久没动静的那个。

## 环境要求

- **Windows 10 / 11**（依赖 WinForms 与 WMI，不支持 macOS / Linux）
- Windows PowerShell 5.0+ 或 PowerShell 7+
- 无需第三方依赖

## 已知限制

- 靠 600ms 轮询感知外部改动，不是毫秒级
- 编辑条目或拖动排序时，外部改动会延后到停手后才同步
- 同一份数据只允许一个窗口；桌面最多同时 4 个窗口（每个对话一个），第 5 个会淘汰最久没活动的那个
- 界面状态（位置 / 尺寸 / 折叠 / 字号）按数据文件分别记忆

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
