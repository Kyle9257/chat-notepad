# 排障

## 工具说“没找到 Chat Notepad 桌面程序”

窗口来自仓库的 Windows 便携包，不是插件自带的二进制。装好之后工具才能开窗。

1. 下载 <https://github.com/Kyle9257/chat-notepad/releases/latest/download/chat-notepad-windows-x64.zip>（每次打 tag 由 Release 工作流构建，内嵌 Python 与 Qt 运行时）。
2. 解压后运行包内 `install_portable.ps1`，它会把版本放进 `%LOCALAPPDATA%\ChatNotepad\versions`，并写好稳定启动器 `%LOCALAPPDATA%\ChatNotepad\chat-notepad.cmd`。
3. 验证：`& "$env:LOCALAPPDATA\ChatNotepad\chat-notepad.cmd" --help` 能输出命令帮助。
4. 装在非默认位置时，设置环境变量 `CHAT_NOTEPAD_EXE` 指向 `chat-notepad.exe`，再重启 DSH。

## 窗口没出现，但命令有输出

`open` 会拉起独立进程，命令返回时窗口可能还没画出来。等 1–2 秒再判断；仍然没有时看一遍第 1 条的安装验证。

工具返回 `OPEN_TRIGGERED` 而不是 `OPENED pid=...` 时，说明子进程启动了但没在 4 秒内写出 `.pid`——通常是 PySide6 依赖缺失或安装包不完整，重装便携包。

## 两个窗口的数据串了

用 `windows` 动作看短码与数据路径。每个会话应有各自的数据文件；短码相同才是真串了，此时删掉对应的 `%LOCALAPPDATA%\ChatNotepad\data\sessions\<短码>.json` 后重新 `open`。

## 状态没同步

窗口约 500–600ms 轮询一次文件。用户正在编辑文字或拖动排序时窗口会暂停接受外部改动，停手后补上。写入的改动不会丢，只是延后生效。

## 关闭相关

- `close` 只关本对话窗口；窗口没在跑时返回 `WINDOW_NOT_RUNNING`，不是错误。
- 残留的 `.pid` / `.lock` 会在下次 `open` 时清理，不要手写这些文件。
- 数据文件不会因为你关窗而删除。

## 仅 Windows

非 Windows 宿主上工具会直接返回“仅支持 Windows”，不要改用网页或截图模拟窗口。
