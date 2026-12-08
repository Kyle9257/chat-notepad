# 升级 3：多对话记事本（v1.4.0）改造方案

> 历史文档：本文记录 v1.x 基于 WorkBuddy 的多窗口升级方案，路径和环境变量均为旧版设计。v2 当前结构与安装方式请以根目录 README 和 `skills/chat-notepad/references/` 为准。

## 结论

不新增程序。现有 `open` 本身就是「一次调用 = 一个独立 powershell 进程 + 一个独立 WinForms 窗体」，
唯一把多窗口拦死的是 `ipc.ps1` 里的全局单例 `Close-ForeignWindows`。

改造核心只有一条：**归属键从「工作区」换成「对话（session）」**。窗口归属自动、无需 AI 记忆任何 ID。

## 一、归属键：对话 ID 从哪来（已实测）

| 事实 | 结论 |
|---|---|
| 工具进程环境里有 `CODEBUDDY_SESSION_ID=d9245d6c-...`，`CLAUDE_SESSION_ID` 同值 | `np.ps1` 直接读环境变量即可自动确定归属 |
| WMI 创建的子进程环境里该变量为空（实测） | 窗口进程**不继承**，必须用命令行参数传入 |
| 新对话 = 新 session id | 天然对应「一对话一窗口」 |

`np.ps1` 解析顺序：

```
$Session = $env:CODEBUDDY_SESSION_ID → $env:CLAUDE_SESSION_ID → ''（回退 legacy）
$Short   = SHA256($Session) 前 8 位十六进制      例：a1b2c3d4
$Tag     = $Short 前 4 位                        例：a1b2
```

- 有 session：`<工作区>\.workbuddy\notepad\sessions\<short>.json`
- 无 session（用户在普通终端手跑）：退回 `notepad.json`，保持现有单窗口行为，不参与上限管理

## 二、数据与登记布局

| 路径 | 作用 | 生命周期 |
|---|---|---|
| `<工作区>\.workbuddy\notepad\sessions\<short>.json` | 该对话的记事本数据 | 长期保留 |
| `<工作区>\.workbuddy\notepad\sessions\<short>.json.pos / .pid / .close` | 窗口位置、pid、关闭哨兵 | 随窗口 |
| `%USERPROFILE%\.workbuddy\notepad\windows\<short>.json` | 窗口登记 `{session, short, data, pid, title, ts}` | 启动写、退出删 |
| ~~`%USERPROFILE%\.workbuddy\notepad\.active`~~ | **废弃**，改为上一行的目录式清单 | — |

数据文件新增两个字段：

```json
{ "session": "d9245d6c-...", "title": "多窗口升级", "goal": "", "steps": [], "notes": "", "updated": "" }
```

## 三、标题机制（用户要求 3）

1. `open -Title "多窗口升级方案"` —— AI 按当前对话主题起 6–14 字标题，写入 data 的 `title`。
2. 未传标题时默认 `<工作区目录名>`；同工作区已有窗口则追加 ` #2`。
3. 标题只存在 data 里，**GUI 不接收标题参数**：`np.ps1` 启动窗口前写入，窗口轮询更新。所以 `title "新标题"` 能热改，不用重开窗。
4. 显示三处：
   - 标题栏：`lblTitle`（主标题，AutoEllipsis 单行截断）+ 新增 `lblTag`（`#a1b2`，颜色由 short 取模色板，多窗口一眼区分）
   - `$form.Text = "$title · #$tag"`（Alt+Tab、任务栏悬浮可见）
   - 折叠态只剩标题栏，同样带 tag

## 四、防串号：三道防线（用户要求 2）

| 层 | 机制 | 挡住什么 |
|---|---|---|
| 1 文件隔离 | data 按 session 分文件，`add/done/list` 默认路径由环境变量推导 | A 的写入落到 B 的文件 |
| 2 窗口校验 | GUI 收 `-Session`，比对自己 data 里的 `session` 字段；不一致写 err log 并拒绝启动 | 手工 `-Data` 指错文件 |
| 3 命令回显 | `open` 与 `list` 输出 `SESSION=` / `TITLE=` / `DATA=` | AI 误跨对话操作，输出即可核对 |

关键点：**AI 不需要传任何会话参数**。`np.ps1` 从环境变量推导，AI 想串都串不了。
「AI 忘记指定路径」这类失误在这个设计下不存在。

## 五、窗口生命周期

- `open`：算 session → 该 data 已有活窗口 → `ALREADY_RUNNING pid=`；否则启动。
- `close`：只关自己（写自己的 `<data>.close`）。
- `closeall`：新增，枚举 `windows/*.json` 全关。
- `windows`：新增，列出所有窗口 `#tag / title / pid / progress / alive / data`，死进程顺手清理登记。
- 上限 4 个：第 5 个 `open` 时按 `ts` 关掉最久未活动的，输出 `EVICTED=#tag`。
- 首次开窗级联：`-Cascade n` 让窗口基准位置偏移 `n*24` 像素，避免叠死；有 `.pos` 记忆则忽略。
- 孤儿处理：恢复旧对话后 session id 变化会留下旧窗口，由上限机制或 `closeall` 清理。

## 六、文件级改造清单

| 文件 | 位置 | 改动 |
|---|---|---|
| `lib/storage.ps1` | `New-EmptyData` 35-37 | 加 `session` / `title` 字段 |
| | `Get-NotepadData` 40-64 | 读出 `session` / `title` |
| | `Save-NotepadData` 86-97 | 写回两字段；`Get-DataHash` **不含 title**（标题变化不触发清单重渲染） |
| | 新增 71 行附近 | 补 `Get-Data` / `Save-Data`（见第八条 bug 1） |
| `lib/ipc.ps1` | 全文重写 | 删 `Save-ActiveWindow` / `Clear-ActiveWindow` / `Close-ForeignWindows`；新增 `Add-WindowRecord($short,$pid)` / `Remove-WindowRecord($short)` / `Get-WindowRecords`（自动剔除死 pid）/ `Close-WindowRecord($rec)` |
| `np.ps1` | 16-19 | data 路径改为 session 推导（含 legacy 回退） |
| | 27-31 | `.active` 三行删除，改 `$WinDir`、`$Short`、`$Tag` |
| | 39-102 `open` | 去掉 `Close-ForeignWindows`；加 `-Title` / `-Cascade`；写 data.title；上限 4 的 LRU 淘汰；登记窗口 |
| | 新增 `title` | 改 data.title，输出 `TITLE_SET:` |
| | 新增 `windows` / `closeall` | 见第五条 |
| | 226-252 `close` | `Clear-ActiveWindow` → `Remove-WindowRecord` |
| | `notepad-gui.ps1` 1-2 | param 加 `-Session` / `-Cascade` |
| | `gui/main.ps1` 46-58 | 默认 data 路径按 session；新增 session 校验（不一致 → err log + exit）；`$Cascade` 应用到初始位置 |
| | `gui/main.ps1` 120 | `$form.Text` 由 title 生成 |
| | `gui/main.ps1` 138-155 | 标题栏加 `lblTag`；`lblTitle` 去掉固定 150 宽 |
| | `gui/main.ps1` 459-468 | `Get-Data`/`Save-Data` → `Get-NotepadData`/`Save-NotepadData`（bug 1） |
| | `gui/main.ps1` 513-526 | FormClosing 删 `.active` 那段 → `Remove-WindowRecord` |
| | `gui/main.ps1` 551-562 | `Check-External` 里先 `Sync-Title`（比对 data.title，变了就更新 label 与 Form.Text），再 `Sync-FromDisk` |
| | `gui/layout.ps1` 34-35 | `if ($script:collapsed) { return }` → 先 `Set-BarLayout` 再 return（bug 2） |
| | `gui/layout.ps1` 48-53 | 标题栏右侧倒推排布：close → fold → badge → tag → title(弹性) |
| | `gui/layout.ps1` 190-206 | `Set-Zoom` 加 `lblTag.Font` |
| `gui/theme.ps1` | 21-32 | 加 `$TagColors` 六色板 + `Get-TagColor($short)` |

标题栏排布（从右往左，`$grid` = S 8）：

```
close  x = W - grid - S 32,  w = S 22
fold   x = close.x - S 28,    w = S 22
badge  x = fold.x - S 62,     w = S 54
tag    x = badge.x - S 46,    w = S 40
title  x = S 14,              w = tag.x - S 14 - S 6   (最小 S 60)
```

## 七、文档与版本

- `SKILL.md`：数据路径规则、`open` 必带 `-Title`、新增命令、纪律改为「不 close 别人的窗口」、上限 4。
- `references/commands.md`：命令表、`windows` 输出样例、新数据格式。
- `references/troubleshooting.md`：补「两窗口串数据怎么查」「孤儿窗口」「session 为空」三条。
- `CHANGELOG.md` / `README.md` / frontmatter `version: 1.4.0`。
- 安装目录 `~\.workbuddy\skills\chat-notepad` 是独立 clone，改完要同步，旧版备份到 `scripts/_bak-1.3.1/`。

## 八、顺带修掉的两个既有 bug

1. **`gui/main.ps1:463-465` 调用的 `Get-Data` / `Save-Data` 从未定义**（全仓 grep 只有这两处使用）。
   用户在速记框输入会抛 `CommandNotFoundException`，速记写不进去。修：改用 `Get-NotepadData` / `Save-NotepadData`。
2. **折叠态 `Ctrl+=` 改字号后标题栏不重排**：`Apply-Layout` 首行对折叠态直接 return，而 `Set-Zoom` 折叠时改了宽度。
   修：把标题栏布局抽成 `Set-BarLayout`，`Apply-Layout` 与折叠分支都调用。

## 九、验证清单（运行时验证，不编译）

1. 同一工作区两个对话分别 `open -Title A` / `open -Title B` → 两个窗口并存，标题与 tag 不同。
2. 在 A 窗口 `add`，B 窗口 `add` → 两边清单互不出现对方条目；`windows` 显示两条记录、进度各自独立。
3. `title "改过的名字"` → 600ms 内窗口标题更新，不重启。
4. 同对话重复 `open` → `ALREADY_RUNNING`。
5. 连开 5 个 → 第 5 个输出 `EVICTED=`，桌面仍 4 个。
6. `close` 只关当前；`closeall` 全关；点 × 之后 `windows` 不再列出该窗口。
7. legacy 场景（清空 `CODEBUDDY_SESSION_ID` 手动跑）→ 回到 `notepad.json`，行为与 1.3.1 一致。
8. 速记框输入 → 不再报错，`notes` 落盘（bug 1）。
9. 折叠态 `Ctrl+=` → 标题栏与 tag 一起缩放不错位（bug 2）。
