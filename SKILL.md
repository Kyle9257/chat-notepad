---
name: chat-notepad
slug: chat-notepad
display_name: 对话记事本
displayName: 对话记事本
display_name_en: Conversation Notepad
description: 对话记事本 —— 在对话旁弹出一个始终置顶、可拖动的 Windows 桌面小窗，实时展示目标、待办清单与完成进度，避免长对话中步骤被消息淹没。当用户说"开启记事本/打开对话记事本/弹出记事本"、抱怨"步骤太多记不住/消息刷过去了/要往上翻"、要求"把待办列出来盯着/记录当前规划/显示做到哪一步"，或在明显多步骤的排查与开发任务中希望实时看到进度时应使用本技能。每个对话自动拥有独立窗口与独立数据，多对话并行时互不干扰；本技能会启动独立的桌面悬浮窗（非浏览器页面），并在整个对话过程中与 AI 双向同步进度。
description_zh: 在对话旁弹出置顶可拖动的桌面小窗，实时展示目标、待办与完成进度；AI 每完成一步自动打勾，用户也可在窗口里手动勾选，双向同步。每个对话一个独立窗口，标题显示对话主题。
description_en: Pop up an always-on-top draggable desktop widget showing the current goal, task checklist and progress in real time. One independent window per conversation, titled by the conversation topic, with two-way sync between AI and the user.
summary: 在对话旁弹出置顶可拖动的桌面小窗，实时显示当前目标、待办清单与完成进度；AI 每完成一步自动打勾，用户也能在窗口里直接勾选。每个对话独立一窗、标题即对话主题，多对话并行互不串数据。
examples_zh:
  - "开启对话记事本"
  - "步骤太多了，帮我弹个记事本盯着"
  - "把这次排查的待办列出来，显示做到哪一步"
examples_en:
  - "Open the conversation notepad"
  - "Pop up a notepad to track these steps"
version: 1.5.5
author: Kyle
license: MIT
agent_created: true
---

# 对话记事本

## 它是什么

一个**独立的 Windows 桌面悬浮窗**（PowerShell + WinForms，无边框、置顶、可拖动、可折叠、可拉伸调大小、DPI 自适应、可选字号缩放；默认 480×680，深色自绘滚动条）。它与当前对话通过一份 JSON 文件双向同步：AI 改文件 → 窗口 600ms 内刷新；用户在窗口里勾选 / 改文字 / 拖动排序 / 写速记 → 文件立刻更新 → AI 下次读取就能看到。

**每个对话一个独立窗口**：数据文件按对话隔离，标题取对话主题，窗口右上角还有一枚归属短码（如 `#a1b2`）和对应颜色。同时开几个对话就有几个记事本，各写各的，不会串。

**不要用 HTML 页面或浏览器预览替代本技能**，它的核心价值就是常驻桌面的原生悬浮窗。

## 何时开启

用户表达以下任一意图时直接开启，无需反问：

- "开启记事本" / "打开对话记事本" / "弹个记事本"
- "步骤太多"、"消息刷过去了"、"要往上翻才看得到"、"记不住做到哪了"
- 多步骤排查、多文件改造、需逐项确认的调试任务，且用户表达了想盯进度
- 用户已在用记事本聊后续（窗口开着就继续用，不要重复开）

## 硬性纪律

1. **一个对话一个窗口**。归属由会话 ID 自动推导，你不需要传任何 ID，也串不到别的对话去。同一对话重复 `open` 返回 `ALREADY_RUNNING`，不会开第二个。
2. **每完成一步立刻同步**，禁止攒到最后一次性更新。更新 = `done <n>` + `do <n+1>`。
3. **每次回复用户前，若记事本在运行，先 `list` 一次**。用户在窗口里手动勾过的项以文件为准，不要凭对话记忆判断进度。
4. **全局只允许一个 `doing`**。`do` 命令会自动把其它 doing 降回 todo。
5. **只关自己的窗口**。`close` 只影响当前对话，不要用 `closeall` 去清别的对话（那是用户明确要求时才用的）。
6. 任务结束或用户说"关掉"时，执行 `close`。

## 快速开始

三步，缺一不可。

**第一步，定位脚本。** 唯一入口是 `scripts/np.ps1`，默认位置：

```powershell
$np = "$env:USERPROFILE\.workbuddy\skills\chat-notepad\scripts\np.ps1"
```

路径不存在（装到了 `.codebuddy\skills` 或项目级目录）时按顺序探测，取第一个命中的：

```powershell
$np = @(
  "$env:USERPROFILE\.workbuddy\skills\chat-notepad\scripts\np.ps1",
  "$env:USERPROFILE\.codebuddy\skills\chat-notepad\scripts\np.ps1",
  ".workbuddy\skills\chat-notepad\scripts\np.ps1",
  ".codebuddy\skills\chat-notepad\scripts\np.ps1"
) | Where-Object { Test-Path $_ } | Select-Object -First 1
```

后续命令里的 `$np` 都指这个路径。执行策略阻止脚本时改用：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$np" open
```

**第二步，开窗并写目标。**

```powershell
& $np open -Title "多窗口升级方案"
& $np goal "排查登录接口超时"
```

`open` 返回 `OPENED pid=xxx` 或 `ALREADY_RUNNING pid=xxx`。

**`-Title` 必须给**：它就是这个窗口的标题栏文字，用当前对话的主题写 6–14 个字（例："升级3：多对话记事本"、"修复登录超时"、"周报初稿"）。多开几个对话时，用户全靠标题和右上角短码区分窗口，随便起个"对话记事本"等于没起。

数据按**对话**隔离，落在 `<工作区>\.workbuddy\notepad\sessions\<短码>.json`，不需要你算路径；要指定数据文件就追加 `-Data "绝对路径.json"`。

**两个页面**：顶部 Tab 切换「规划 / 待办」与「快捷命令」。快捷命令是用户级全局收藏，落在 `%USERPROFILE%\.workbuddy\notepad\quickcommands.json`，跨对话、跨重启都在。每条按 `标签|指令` 添加，点 ▶ 把指令粘贴进 WorkBuddy 对话输入框（只粘贴、不发送），失败时文本留在剪贴板并提示手动粘贴。

标题之后还能改：

```powershell
& $np title "改过的标题"     # 600ms 内窗口标题跟着变，不用重开窗
& $np windows                # 列出桌面所有记事本：短码 / 标题 / pid / 进度 / 数据路径
```

**第三步，一次性写入规划。**

```powershell
& $np addmany @"
定位超时发生在哪一层
修复连接池未释放
回归测试
"@
```

`addmany` 按行拆分，第一项自动设为 `doing`。只加一条用 `& $np add "文本"`。

## 工作流

每轮都照这个节拍走，不要跳步：

1. 开始时 `goal` + `addmany` 把规划写进去
2. 每干完一步：`done <刚完成的序号>`，紧接着 `do <下一项的序号>`
3. 回复用户前 `list`，确认文件里的真实状态
4. 全部结束后 `close`

`list` 输出以清单为主体，末尾附带会话与窗口状态：

```
GOAL: 排查登录接口超时
[x] 1. 定位超时发生在哪一层  (id:fce6b3)
[>] 2. 修复连接池未释放  (id:3803a6)
[ ] 3. 回归测试  (id:78a87d)
PROGRESS: 1/3
SESSION: d9245d6c-...        ← 归属对话，核对用
TITLE: 修复登录超时           ← 窗口标题
WINDOW: running pid=12345
```

## 窗口里用户能动什么

以下操作都不经过 AI，直接改数据文件，下一次 `list` 才看得到：

| 操作 | 效果 |
|---|---|
| 点左侧圆点 | 待办 → 进行中 → 完成 循环切换 |
| 双击条目文字 | 内联改名，回车保存，清空则删除该条 |
| 按住条目上下拖 | 调整顺序 |
| 右键条目 / 空白处 | 标记完成、删除、复制；复制全部、清空已完成、重置 |
| 拖右边缘 / 底边 / 右下角 | 改窗口尺寸（默认 480×680，最小 360×460） |
| `Ctrl` + `+` / `-` / `0` | 放大、缩小、恢复字号（0.8×–1.8×） |
| `Esc` | 折叠 / 展开 |
| 点顶部「快捷命令」Tab | 切到页2；`标签\|指令` 后 Enter 收藏，点 ▶ 送入对话栏 |
| 双击快捷命令文字 / 右键 | 编辑指令、改标签、删除；使用次数自动累加并置顶 |

所以**不要凭对话记忆假设清单还是原样**：用户可能已经改了文字、删了条目、重排了顺序。以 `list` 结果为准，引用一律用 id。

## 输出约定

- 进度靠**窗口**呈现，正文里不要复述整张清单，最多一句"第 2 步进行中，还剩 1 步"。
- 引用条目用序号或 6 位 id（`3803a6`）。序号随列表顺序变化，id 稳定，跨轮次引用 id 更稳。
- 不要在正文里贴 `list` 的完整原始输出，用户已经能看见窗口。
- 用户手动勾过的项以 `list` 结果为准，与对话记录冲突时不辩解，按文件状态继续。

## 快捷命令（AI 侧）

```powershell
& $np qcmd-list                 # 列出全部收藏（含 id / 使用次数）
& $np qcmd-add "标签|指令文本"   # 新增，指令可多行
& $np qcmd-use <id|序号>        # 记录一次使用并输出指令原文，AI 可直接照做
& $np qcmd <id|序号>            # qcmd-use 的简写
& $np qcmd-paste <id|序号>      # 记录使用并把指令粘贴进 WorkBuddy 对话输入框
& $np qcmd-rm <id|序号>         # 删除
& $np tab quick                 # 让窗口切到快捷命令页（plan 切回页1）
```

## 平台与限制

- **仅 Windows**（依赖 WinForms 与 WMI）。macOS / Linux 不要尝试启动，直接告知用户不支持。
- 窗口进程启动后会立刻 `FreeConsole()` 释放调用方的控制台，所以**不会**在桌面留下 PowerShell / Windows Terminal 窗口；调用方是 Codex 或终端时这条尤其重要。
- 靠 600ms 轮询同步，不是毫秒级实时。
- 用户正在编辑某条文字或拖动排序时，窗口会暂停接受外部改动，停手后才同步。此时你写入的改动不会丢，只是延后生效。
- 同一份数据只允许一个窗口。
- **多对话并存**：数据按对话分开，窗口也是每个对话一个，互不干扰。桌面最多同时 4 个，第 5 个 `open` 会淘汰最久没动静的那个（输出 `EVICTED=#短码`）。用户也可以点窗口右上角 `×`，或让你执行 `close`（只关自己）/ `closeall`（全关）。
- **没有会话 ID 时退回旧行为**：在普通终端手动跑 `np.ps1` 时拿不到 `CODEBUDDY_SESSION_ID`，此时一个工作区一个 `notepad.json`、一个窗口，便于脚本化测试。

## 失败时怎么办

| 症状 | 处置 |
|---|---|
| `open` 没反应、窗口没出现 | 看 `%TEMP%\wbnotepad-err.log`；仍不明就创建空文件 `%TEMP%\np-debug-on` 后重启窗口，读 `%TEMP%\np-debug.log` |
| 窗口显示 `0/1` 或读不到已有条目 | 数据变量被路径变量覆盖的经典症状，见 `references/troubleshooting.md` |
| 报 `ALREADY_RUNNING` | 正常，**本对话**的窗口已在跑；直接继续 `list` / `goal` / `addmany` |
| `open` 输出带 `EVICTED=#xxxx` | 正常，桌面已有 4 个窗口，最久没动静的那个被淘汰给新窗口让位 |
| 两个窗口的数据串了 | 不该发生。先 `windows` 看短码和数据路径是否各自独立；再看 `%TEMP%\wbnotepad-err.log` 有没有 `SESSION_MISMATCH`（那是窗口启动参数被手工指错文件，已拒绝启动） |
| 窗口文字和背景糊成一片、看不清 | 调色板被同名局部变量覆盖了（PowerShell 变量不区分大小写），见 `references/troubleshooting.md` 第 17 条 |
| `close` 返回 `CLOSED_FORCED` | 窗口 3 秒内没响应，已被强制结束；界面状态（尺寸 / 折叠 / 展开高度）本次未保存，重新 `open` 会回到上一次记住的尺寸 |
| 命令报错但窗口正常 | 以窗口和 `list` 为准，命令失败不必重开窗口 |
| 脚本被 WMI 拦截 | `np.ps1` 已内置 `Process.Start` 兜底，仍失败则告知用户环境受限 |
| 窗口卡死、改不动 | `& $np close` 后重新 `open` |

**任何情况下都不要伪造进度**。改动没验证就说完成了，用户看窗口一眼就会发现不一致。

## 参考资料（按需加载，不要一次全读）

| 文件 | 内容 |
|---|---|
| `references/commands.md` | 完整命令表、`list` 输出、数据文件 JSON 格式、序号与 id 的区别 |
| `references/troubleshooting.md` | 排障细节，以及**修改脚本前必读**的实现要点（变量名冲突、进程脱离、BOM、z-order 等） |
