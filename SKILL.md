---
name: chat-notepad
slug: chat-notepad
display_name: 对话记事本
displayName: 对话记事本
display_name_en: Conversation Notepad
description: 对话记事本 —— 在对话旁弹出一个始终置顶、可拖动的 Windows 桌面小窗，实时展示目标、待办清单与完成进度，避免长对话中步骤被消息淹没。当用户说"开启记事本/打开对话记事本/弹出记事本"、抱怨"步骤太多记不住/消息刷过去了/要往上翻"、要求"把待办列出来盯着/记录当前规划/显示做到哪一步"，或在明显多步骤的排查与开发任务中希望实时看到进度时应使用本技能。本技能会启动独立的桌面悬浮窗（非浏览器页面），并在整个对话过程中与 AI 双向同步进度。
description_zh: 在对话旁弹出置顶可拖动的桌面小窗，实时展示目标、待办与完成进度；AI 每完成一步自动打勾，用户也可在窗口里手动勾选，双向同步。
description_en: Pop up an always-on-top draggable desktop widget showing the current goal, task checklist and progress in real time, with two-way sync between AI and the user.
summary: 在对话旁弹出置顶可拖动的桌面小窗，实时显示当前目标、待办清单与完成进度；AI 每完成一步自动打勾，用户也能在窗口里直接勾选，双向同步，长对话里不再需要往回翻。
examples_zh:
  - "开启对话记事本"
  - "步骤太多了，帮我弹个记事本盯着"
  - "把这次排查的待办列出来，显示做到哪一步"
examples_en:
  - "Open the conversation notepad"
  - "Pop up a notepad to track these steps"
version: 1.0.2
author: Kyle
license: MIT
agent_created: true
---

# 对话记事本

## 它是什么

一个**独立的 Windows 桌面悬浮窗**（PowerShell + WinForms，无边框、置顶、可拖动、可折叠、DPI 自适应）。它与当前对话通过一份 JSON 文件双向同步：

- AI 更新文件 → 窗口 600ms 内自动刷新
- 用户在窗口里点圆点 / 加条目 / 写速记 → 文件立刻更新 → AI 下次读取即可看到

**不要用 HTML 页面或浏览器预览替代本技能**，它的核心价值就是常驻桌面的原生悬浮窗。

**平台限制**：仅 Windows（依赖 WinForms 与 WMI）。macOS / Linux 上不要尝试启动，直接告知用户不支持。

## 何时开启

用户表达以下任一意图时直接开启，无需反问：

- "开启记事本" / "打开对话记事本" / "弹个记事本"
- "步骤太多"、"消息刷过去了"、"要往上翻才看得到"、"记不住做到哪了"
- 多步骤排查、多文件改造、需逐项确认的调试任务，且用户表达了想盯进度
- 用户已在用记事本聊后续（窗口开着就继续用，不要重复开）

## 硬性纪律

1. **一次对话一个窗口**。`open` 自带单例检测，重复调用返回 `ALREADY_RUNNING`，不会开第二个。
2. **每完成一步立刻同步**，禁止攒到最后一次性更新。更新 = `done <n>` + `do <n+1>`。
3. **每次回复用户前，若记事本在运行，先 `list` 一次**。用户在窗口里手动勾过的项以文件为准，不要凭对话记忆判断进度。
4. **全局只允许一个 `doing`**。`do` 命令会自动把其它 doing 降回 todo。
5. 任务结束或用户说"关掉"时，执行 `close`。

## 定位脚本

本技能根目录下的 `scripts/np.ps1` 是唯一入口。默认安装位置：

```powershell
$np = "$env:USERPROFILE\.workbuddy\skills\chat-notepad\scripts\np.ps1"
```

若该路径不存在（装到了 `.codebuddy\skills` 或项目级 `.workbuddy\skills`），按下列顺序探测实际位置后替换：

```powershell
$np = @(
  "$env:USERPROFILE\.workbuddy\skills\chat-notepad\scripts\np.ps1",
  "$env:USERPROFILE\.codebuddy\skills\chat-notepad\scripts\np.ps1",
  ".workbuddy\skills\chat-notepad\scripts\np.ps1",
  ".codebuddy\skills\chat-notepad\scripts\np.ps1"
) | Where-Object { Test-Path $_ } | Select-Object -First 1
```

后续命令中的 `$np` 均指该路径。

## 启动

```powershell
& $np open
```

返回 `OPENED pid=xxx` 或 `ALREADY_RUNNING pid=xxx`。数据按**当前工作区**隔离，落在 `<工作区>\.workbuddy\notepad\notepad.json`。要指定数据文件就追加 `-Data "绝对路径.json"`（同一份数据只会有一个窗口）。

若执行策略阻止脚本，改用：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$np" open
```

## 建立规划

```powershell
& $np goal "排查登录接口超时"
& $np addmany @"
定位超时发生在哪一层
修复连接池未释放
回归测试
"@
```

`addmany` 按行拆分，第一项自动设为 `doing`。也可用 `& $np add "文本"` 逐条添加。

## 推进进度

```powershell
& $np done 1        # 第 1 项完成（也可传 id，如 fce6b3）
& $np do 2          # 第 2 项进行中
& $np list          # 查看当前状态
```

`list` 输出示例：

```
GOAL: 排查登录接口超时
[x] 1. 定位超时发生在哪一层  (id:fce6b3)
[>] 2. 修复连接池未释放  (id:3803a6)
[ ] 3. 回归测试  (id:78a87d)
PROGRESS: 1/3
```

## 命令表

| 命令 | 作用 |
|---|---|
| `open` | 启动悬浮窗（单例） |
| `list` | 查看目标、清单、进度、窗口状态 |
| `add "文本"` | 追加一项待办 |
| `addmany "多行文本"` | 批量追加（换行分隔，首个自动设为进行中） |
| `goal "文本"` | 设置/更新目标 |
| `do <序号\|id>` | 标记进行中（自动降级其它 doing） |
| `done <序号\|id>` | 标记完成 |
| `todo <序号\|id>` | 退回待办 |
| `rm <序号\|id>` | 删除一项 |
| `note "文本"` | 覆盖速记 |
| `note "+文本"` | 追加速记（保留原内容） |
| `clear-done` | 清除所有已完成 |
| `clear` | 全部清空 |
| `close` | 关闭窗口 |

序号从 1 开始，随列表顺序变化；id 是稳定的 6 位字符串，更可靠。

## 窗口交互

- **单击圆点**：待办 → 进行中 → 完成 循环
- **输入框 + Enter / + 按钮**：添加新条目
- **右侧 ×**：删除条目
- **速记框**：直接输入，自动保存
- **拖标题栏**：移动（位置自动记住）
- **`—`**：折叠成一条标题栏；**`×`**：关闭
- **Esc**：折叠/展开

## 数据文件

`<工作区>\.workbuddy\notepad\notepad.json`：

```json
{
  "goal": "当前目标",
  "steps": [
    { "id": "fce6b3", "text": "步骤描述", "status": "todo|doing|done" }
  ],
  "notes": "速记内容",
  "updated": "2026-12-04T15:01:00"
}
```

急用时可直接用 Write/Edit 改该文件，窗口会自动刷新；但**优先用 `np.ps1` 命令**，避免 JSON 格式错误与并发覆盖。

## 排障

- 窗口没出现：看 `%TEMP%\wbnotepad-err.log`
- 需要详细诊断：创建空文件 `%TEMP%\np-debug-on`，重启窗口后会写 `%TEMP%\np-debug.log`（排查完删掉）
- 窗口卡死或改不动：`& $np close` 后重新 `open`
- WMI 创建进程被拦截：`np.ps1` 已内置 `Process.Start` 兜底路径

## 实现要点（修改脚本前必读）

- **PowerShell 变量名不区分大小写**。脚本里用 `$script:Data` 存路径、`$script:doc` 存数据对象；若把数据变量写回 `$script:data`，两者会互相覆盖，窗口读不到数据并显示 `0/1`。同理，脚本作用域的 `foreach ($s in ...)` 会污染其他单字母变量。
- **进程必须脱离调用方进程树**。AI 工具在命令结束时清理子进程，`Start-Process` / `wscript` 拉起的窗口会被一起杀掉，所以用 `([wmiclass]'Win32_Process').Create()` 创建，父进程为 WMI 服务。
- **WinForms 的 `Controls.Add` 后添加的控件在 z-order 更底层**，进度条填充需 `BringToFront()` 才不被底槽盖住。
- 两个 `.ps1` 必须保存为**带 BOM 的 UTF-8**，否则 Windows PowerShell 5.1 会把中文字面量解析成乱码。
- 启动参数必须含 `-STA`，WinForms 依赖单线程单元。
