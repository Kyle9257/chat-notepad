# 对话记事本

![对话记事本 v2.1.0 界面截图](assets/screenshot.png)

面向 AI Agent 工作流的通用任务规划插件，适用于开发、排障、调研等多步骤任务。它在桌面置顶窗口中实时呈现当前目标、待办、完成状态与进度，让任务计划始终清晰可见。同一份技能既能在 DeepSeek Harness 里使用，也能在 Codex 里使用。

## 特点

- **实时同步**：Agent 与用户对任务的更新会同步反映在清单中，减少进度遗漏。
- **Agent 状态**：DeepSeek Harness 下显示当前会话绑定、工作区和近期执行状态；窗口修改会排入所属 Agent 的下一步上下文。
- **对话隔离**：每个对话独立保存任务与速记，多个任务并行时互不干扰。
- **进度清晰**：待办状态、任务等级与完成进度一目了然，便于快速掌握当前重点。
- **随时跟进**：置顶窗口、速记和快捷命令让任务上下文在长对话中保持触手可及。

## 安装

插件本体（技能 + 工具）由本仓库提供；窗口来自仓库的 Windows 便携包，**仅 Windows**，需要先装好窗口，工具才能开窗。

### DeepSeek Harness

```sh
dsh plugin --profile <你的 profile> add github:Kyle9257/chat-notepad
```

也可以在 **插件 → 添加插件** 里填 `github:Kyle9257/chat-notepad`。装好后会多出 `chat-notepad` 技能和 `chat_notepad` 工具（`open` / `plan` / `add` / `sub` / `level` / `start` / `done` / `todo` / `note` / `list` / `close` / `windows`）。

> **更新**：DeepSeek Harness 安装的插件是固定副本，不会自动跟随仓库更新，也没有后台检查新版本；有新版本时重新执行一次 `dsh plugin --profile <你的 profile> add github:Kyle9257/chat-notepad` 覆盖安装即可。以本地目录方式安装（profile 的 `package.json` 里是 `link:D:/...`）时，插件直接读该目录，改完代码重启 DSH 就生效，不需要重新安装。

### Codex

复制本网页链接，告诉 agent 安装此插件；技能内容与 DSH 侧共用同一份 `skills/chat-notepad`。

### 窗口（便携包）

1. 下载 `chat-notepad-windows-x64.zip`：<https://github.com/Kyle9257/chat-notepad/releases/latest/download/chat-notepad-windows-x64.zip>（每次打 tag 由 Release 工作流构建，内嵌 Python 与 Qt 运行时，不用另装环境）。
2. 解压后运行包内 `install_portable.ps1`，版本装进 `%LOCALAPPDATA%\ChatNotepad\versions`，并写好稳定启动器 `%LOCALAPPDATA%\ChatNotepad\chat-notepad.cmd`。
3. 装在别处时设置 `CHAT_NOTEPAD_EXE` 指向 `chat-notepad.exe`。

DeepSeek Harness 插件从 `exec.agent.session.id` 绑定真实对话，并监听宿主会话事件及 Agent 流状态。窗口中的任务、目标和速记修改会作为带插件来源标记的上下文消息注入该会话的 next-step inbox；这会在 Agent 下一步运行时生效，不会自动唤醒或打断当前对话。

自行构建：`python -m venv .venv` → `.venv\Scripts\python -m pip install -e .[build]` → `scripts\build_windows.ps1`。

会话数据位于 `%LOCALAPPDATA%\ChatNotepad\data\sessions\<短码>.json`（DSH 侧）或工作区的 `.codex\chat-notepad\sessions\`（Codex 侧）。
