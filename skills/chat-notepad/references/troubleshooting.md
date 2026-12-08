# 排障与实现要点

## 排障顺序

1. **窗口没出现** —— 看 `%TEMP%\wbnotepad-err.log`。没有这个文件通常意味着子进程压根没起来。
2. **需要更详细的诊断** —— 创建空文件 `%TEMP%\np-debug-on`，重启窗口后会写 `%TEMP%\np-debug.log`（含数据路径、条目数量、每条 id/状态/文本）。排查完把哨兵文件删掉。
3. **窗口在但读不到数据**（标题显示 `0/1` 而文件里有条目）—— 见下面「变量名冲突」。
4. **窗口卡死或改不动** —— `& $np close` 后重新 `open`。
5. **WMI 创建进程被拦截** —— `np.ps1` 已内置 `Process.Start` 兜底路径，仍失败就是环境策略限制，如实告知用户。
6. **`close` 返回 `CLOSED_FORCED`** —— 窗口线程卡在某个事件里没退出来（常见于对话框未关、剪贴板被占用）。强杀后 `.pos` 没写入，重新打开会回到上一次的尺寸与位置。

日志与临时文件位置：

| 路径 | 用途 |
|---|---|
| `%TEMP%\wbnotepad-err.log` | 启动异常堆栈 |
| `%TEMP%\np-debug.log` | 详细诊断（需 `%TEMP%\np-debug-on` 哨兵文件） |
| `%TEMP%\wbnotepad-*.ps1` | 每次启动生成的临时引导脚本 |

## 实现要点（改脚本前必读）

**1. PowerShell 变量名不区分大小写。** 脚本里用 `$script:Data` 存**路径**、`$script:App.doc` 存**数据对象**。v1.11.0 起数据与界面状态都收进 `state-app.ps1` 的两个哈希表，这条坑基本堵住——但如果往 `$script:` 里新塞裸变量，仍要小心 `$script:data` 与 `$script:Data` 指同一个变量被路径覆盖，窗口读不到数据会显示 `0/1`。同理，脚本作用域的 `foreach ($s in ...)` 会污染其他单字母变量（曾把 DPI 缩放变量 `$script:S` 覆盖掉）。**避免用单字母做脚本级变量。**

**2. 进程必须脱离调用方进程树，并在创建阶段隐藏控制台。** AI 工具在命令结束时清理子进程，`Start-Process` / `wscript` 拉起的窗口会被一起杀掉。必须用 `([wmiclass]'Win32_Process').Create()` 创建，让父进程变成 WMI 服务；同时传入 `Win32_ProcessStartup.ShowWindow = 0`，否则 `powershell.exe` 可能在解析 `-WindowStyle Hidden` 前短暂显示控制台。当前 WMI 提供程序不接受 `CreateFlags = CREATE_NO_WINDOW`（返回 21），不要依赖该字段。

**3. WinForms 的 z-order 是反的。** `Controls.Add` 后添加的控件处在更底层。进度条的填充条必须在加完底槽后 `BringToFront()`，否则被底槽盖住，看起来像没有进度。

**4. 两个 `.ps1` 必须存成带 BOM 的 UTF-8。** Windows PowerShell 5.1 会按 ANSI 解析无 BOM 的 UTF-8 文件，中文字面量变乱码。CI 里有一步专门校验前三字节是否为 `EF BB BF`。

**5. 启动参数必须含 `-STA`。** WinForms 依赖单线程单元，缺了会报线程模式错误。

**6. 数据同步是轮询，不是文件监听。** 窗口每 600ms 比对一次 `notepad.json` 的修改时间。两个脚本写入时都走 `Write-FileAtomic`：先写同目录临时文件，再 `File.Replace` 整体替换，失败重试 8 次后才退回直接覆盖。**不要改回 `WriteAllText` 直接覆盖**，窗口会读到半截 JSON 并把清单渲染成空。

**7. 速记框的滚动条不要常显。** 用 `TextRenderer.MeasureText(..., WordBreak)` 量文本高度，溢出才切 `ScrollBars = 'Vertical'`。**只在失焦和外部刷新时判断，不要在 `TextChanged` 里调** —— 改 `ScrollBars` 会重排，输入过程中调用会让光标跳动。

**8. 尺寸一律走 `S()`，不要硬编码像素。** `S()` = 逻辑值 × 系统 DPI × 用户字号系数。布局全部集中在 `Apply-Layout`，按窗口当前宽高算：上下固定区先算，中间剩余空间按 0.58 / 0.42 分给待办列表和速记框。改布局只改 `Apply-Layout`，别在别处 `SetBounds`。字号用 `pt`，不要乘 DPI —— 系统已经按 DPI 换算了，重复乘会双重放大。

**9. 无边框窗口的缩放手柄靠 `WM_NCLBUTTONDOWN`。** 做法是放几个贴着右 / 下 / 右下边的窄 Panel，`MouseDown` 时发 `SendMessage(hwnd, 0xA1, HTxxx, lParam)`。**lParam 必须传屏幕坐标**（`X | Y<<16`），传 0 会让窗口按错误偏移跳动。HT 值：右 `11`、下 `15`、右下 `17`、拖标题 `2`。

**10. 程序化改窗口尺寸要抑制 `Resize` 回调。** 折叠、展开、改字号都会设 `form.Size`，`Resize` 里又会把当前尺寸写回 `$script:W/H` 并重排，来回打架。统一用 `$script:suppressResize` 包住。

**11. 改尺寸时不要每帧重建行控件。** `Resize` 里只调 `Apply-Layout`，再用 160ms 的防抖定时器停顿后 `Render` 一次。否则拖窗口会卡成幻灯片。

**12. 编辑和拖动期间要挂起轮询。** 用户在改某条文字时，`Get-Data` 会把他没保存的内容冲掉。`Check-External` 里只要 `$script:editing` 或 `$script:dragging` 为真就直接返回，**并且不消费修改时间戳**，等停手后下一轮自然补上外部改动。

**13. 单击条目文字不要切状态。** 文字区同时承担双击编辑和拖动排序，单击切状态会让双击先触发两次单击、状态连翻两格。切状态只留给左侧圆点。

**14. 行 Panel 也要设 `Tag = id`。** 右键菜单靠 `ContextMenuStrip.SourceControl.Tag` 定位条目；只给圆点和文字设 Tag 的话，右键点在行的空白处会取不到 id，菜单打不开。

**15. 关闭走哨兵文件，不要直接 `Stop-Process`。** `np.ps1 close` 写 `notepad.json.close`，窗口轮询到后自己 `Close()`，`FormClosing` 里才能保存界面状态、清 pid。直接强杀会丢掉位置和尺寸。

**16. 拖动排序的鼠标捕获要自己管。** Label 不会自动捕获鼠标，拖动中鼠标离开控件就收不到 `MouseMove`。`MouseDown` 里 `$this.Capture = $true`，`MouseUp` 里放开。

**17. 调色板 / 字体这类「大写短名」全局变量，最容易被 `foreach ($c in ...)` 打掉。** v1.2.0 的窗口文字全黑就是这个原因：`Render` 里 `foreach ($c in @($list.Controls))` 之后，脚本级 `$C` 调色板被替换成最后一个控件对象，`Cl $C.Fg` 取到 `$null`，`ColorTranslator.FromHtml('')` 返回 `Color.Empty`。而 `Control.ForeColor = Color.Empty` 的语义是**继承父级**，父级也是空，最终回落到系统 `ControlText`（黑色）——于是深色背景上全是黑字，行背景因为同样继承而「看起来正常」，掩盖了问题。现在的写法是调色板叫 `$Pal`、循环变量叫 `$ctl`，两者都不与任何单字母变量重名。**排查这类问题不要靠猜**：给窗口加个控件快照（`%TEMP%\np-dump-on` 哨兵文件存在时，每秒把每个控件的 `BackColor` / `ForeColor` / `Font` / 尺寸写进 `%TEMP%\np-dump.txt`），一眼就能看出是「颜色算错了」还是「布局算错了」。

**18. 条目行高要按文字实测，不能固定。** 行长文本用 `TextRenderer.MeasureText(text, font, (New-Object Drawing.Size(txW, 900)), TextFormatFlags::WordBreak)` 量高度，行高 = `max(24, 高度 + 10)`。**同时把 `AutoEllipsis` 关掉**：它一旦为 `$true`，Label 就强制单行，长文字直接变省略号，行高再多也没用。行高不固定以后，拖动排序不能再按 `idx = y / RowH` 算索引，要按每行实际高度累加、越过行中线才算换位（`$script:rowHMap` 存 id → 行高）。

**19. 行宽要给滚动条留位置。** 列表用了 `AutoScroll`，竖向滚动条出现时会吃掉约 17px。行宽如果按「列表宽 - 14」算，就会出现横向滚动条，把最后一行盖住一半——用户看到的就是「待办没显示完、被挡住了」。现在行宽是「列表宽 - 26」，滚动条出现也不触发横向滚动。

**20. 滑动条出现后 `AutoScrollPosition` 是负值。** 拖动排序时 `logicalY = PointToClient(鼠标).Y - $list.AutoScrollPosition.Y`，少减这一项，滚动过之后插入线位置会整体偏下。v1.3.0 改成自绘滚动条后不再有 `AutoScrollPosition`，直接 `logicalY = PointToClient(鼠标).Y + $script:scrollOffset`。

**21. 原生滚动条改不了颜色。** `Panel.AutoScroll` 画的是系统滚动条，在深色窗体上就是亮白一条，`BackColor` / `ForeColor` 都管不到。自绘方案：`list` 只当视口（`AutoScroll = $false`），所有行放进 `content` 子面板，滚动时改 `content.Top = -offset`；右侧再叠一个 8px 深色轨道 + 灰色滑块。**z-order 是反的**：`Controls.Add` 后加的在上层，所以必须先加 `content` 再加 `scroll`，否则滚动条会被内容盖住。

**22. 整表重绘的代价是双份的。** 点一次圆点原本会 `Render()` 两遍：本地 `Set-StatusById` 调一遍，原子写改了文件时间戳，600ms 轮询又调一遍。改法有两条，缺一不可：
- **内容哈希代替文件时间戳**：`Get-DataHash` 只序列化 `goal / steps / notes`（排除 `updated` 时间戳，否则每次保存哈希都变）。`Save-NotepadData` 写完立即登记哈希，轮询算出来相同就跳过。
- **增量渲染**：`RenderAll()` 只在数量 / 顺序 / 文字变化时重建控件；`Sync-FromDisk` 先用 `Get-StepSignature`（id + text 序列）判断结构，纯状态切换则调 `RenderRow($changedIds)`，只改那几行的背景 / 圆点 / 文字样式。注意设 `doing` 会把原 `doing` 降回 `todo`，受影响的是**两行**，别只传目标 id。

控件引用存在 `$script:Ui.rowCtl[$id] = @{row; dot; text; del}`。诊断快照的 `STATE` 行会输出 `all=N row=M` 两个计数，实测一次状态切换应该 `row+1` 或 `row+2`、`all` 不动 —— 这是判断增量是否生效最直接的证据。

**23. 拆文件后用 dot-source 共享 `$script:` 作用域。** 实测验证过：`. .\b.ps1` 之后，a.ps1 与 b.ps1 的函数读写 `$script:X` 指向同一份值，裸 `$X` 在顶层也能读到。但有个坑：**被抽走的模块里不能留顶层执行语句**。v1.3.0 拆分时把 `layout.ps1` 里原有的顶层 `Update-FormRegion` 一起带过去了，而 layout 在窗体创建之前就被 dot-source，`$form` 尚不存在 → 启动即报「找不到属性 Region」。所有依赖控件的顶层调用都要留在 `main.ps1` 的启动段。另外 `param()` 只能出现在最外层包装脚本 `notepad-gui.ps1`，被 dot-source 的模块不能再声明参数。

v1.11.0 起跨模块状态只走两个容器，都由 `state-app.ps1` 声明，**任何模块不得再自己声明 `$script:` 状态变量**：
- `$script:App` —— 落盘数据：`doc` / `dataHash` / `qcmdDoc` / `qcmdHash`
- `$script:Ui` —— 界面状态：`list` / `content` / `rowCtl` / `skinLv` / `skinFg` / `skinBg`

`state-app.ps1` 必须排在 dot-source 列表第一位：`storage.ps1` 写完文件会把哈希登记进 `$script:App`，`view-task.ps1` / `chrome.ps1` 一加载就要读 `$script:Ui.skinLv`。`np.ps1`（CLI 入口）同样要加载它，否则 `$script:App` 是 `$null`，`storage.ps1` 一赋值就抛「在此对象上找不到属性 dataHash」。

v1.12.0 起 `tasklist.ps1` 按职责拆成四层，dot-source 顺序固定为 **`view-anim.ps1` → `view-task.ps1` → `data-mutate.ps1` → `act-task.ps1`**：交互层调数据变更与渲染，数据变更层调渲染层，渲染层调动效层。顺序错了照样能跑（函数在调用时才解析），但顶层语句会失序——`view-anim.ps1` 里的 `$script:flashMap` 等状态必须在 `Update-Anim` 被定义前就位。

v1.13.0 把 `main.ps1` 再切成三段：`main.ps1`（232 行，路径 / 窗体 / dot-source 顺序 / 启动）、`boot-controls.ps1`（362 行，控件搭建）、`boot-events.ps1`（324 行，事件绑定与外部轮询）。`boot-*` 里全是顶层语句，**必须在所有函数定义（含 `Set-RowLook` / `Apply-Layout`）之后加载**，否则控件一建就去找还没定义的函数。

**38. 行配色与等级色的两层坑。** ①`$LvColors` 曾被 v1.9.0 的皮肤覆盖改写（2/3 级换成皮肤色），导致同一行换个 doing 等级就变色。分级色是「行自己的属性」，与当前执行到哪一行无关，`theme.ps1` 里必须保持 `$LvColors` 原值（L2 `#FBBF24`/`#7C5A0F`、L3 `#F87171`/`#7F2A22`、L4 `#C084FC`/`#5B2C6F`）。②`Cl()` 只接受 `#RRGGBB` 字符串，`Mix-Color` 返回的是 `System.Drawing.Color` —— 写 `Cl (Mix-Color ...)` 会在窗口启动瞬间抛「Color [A=255, R=..] 不是 Int32 的有效值」，err log 只留 `BOOT`，表现是窗口根本打不开。混色结果直接用，别再套 `Cl`。

**24. 放大字号要连控件尺寸一起改。** 只把 `fBody` 从 9pt 改到 10.5pt，行高/标题栏/按钮高度不变会挤成一团。v1.3.0 的配套值：默认窗口 480×680、最小 360×460、`barH` 40、`pad` 14、行高基准 32、添加行 28、底部按钮 28。`theme.ps1` 管字号，`layout.ps1` 管位置，`view-task.ps1` 管行内尺寸，三处要一起动。

**25. `File.Replace` 不能传 `$null` 备份路径。** PowerShell 会把 `$null` 绑定成空字符串，.NET 抛「路径的形式不合法」。v1.3.0 因此每次原子写都要重试 8 次（退避累计约 900ms）才落到 `WriteAllText`，表现为点圆点切换状态卡一秒 —— 而且语法、日志都不报错，只有计时才能发现。正确做法是每次生成真实备份路径 `"$Path.$tag.bak"`，替换成功后删掉。重试降到 3 次即可。用 Stopwatch 量 `Save-NotepadData`：修复前 ~950ms，修复后 15–30ms。

**26. `SuppressKeyPress` 只有 `KeyEventArgs` 有。** `MouseWheel` 的参数是 `MouseEventArgs`，写 `$_.SuppressKeyPress = $true` 会在滚动时抛「在此对象上找不到属性」并弹异常框、退出窗口。滚轮不需要压键，直接读 `$_.Delta`。反过来，`KeyDown` 里用 `switch ([string]$e.KeyCode)` 时，`switch` 脚本块内的 `$_` 是输入字符串（如 `'Oemplus'`），不是事件参数；必须先把 `$_` 存到 `$e`，再在分支里写 `$e.SuppressKeyPress`。

**27. 事件处理器的异常不走外层 try/catch。** `np.ps1` 启动包装捕获不到 WinForms 事件里的异常，只会弹系统对话框然后退出，`wbnotepad-err.log` 里只有 `BOOT`。排查这类崩溃：把 `scripts/` 下的模块复制到 `%TEMP%`，在主入口的 `Application.Run` 前注入带 try/catch 的调用（状态切换、添加、滚轮、快捷键），直接跑副本脚本看异常栈。滚轮事件可以用反射触发：

```powershell
$om = [System.Windows.Forms.Control].GetMethod('OnMouseWheel', [System.Reflection.BindingFlags]'Instance,NonPublic')
$mea = (New-Object System.Windows.Forms.MouseEventArgs -ArgumentList @([System.Windows.Forms.MouseButtons]::None, 1, 10, 10, 120)).PSObject.BaseObject
$om.Invoke($script:Ui.list, [object[]]@($mea))
```

注意要加 `.PSObject.BaseObject`，否则 PowerShell 传进去的是 `PSObject`，反射调用会报类型转换失败。

**28. 归属不能按"工作区"分，必须按"对话"分。** 同一个工作区可以同时开几个对话，按工作区落数据必然串号（v1.3.x 就是这个毛病）。v2 优先从 `CODEX_THREAD_ID`、`CODEX_SESSION_ID` 取会话 ID，再兼容 `CODEBUDDY_SESSION_ID`、`CLAUDE_SESSION_ID`、`WB_SESSION_ID`，取 SHA256 前 8 位做短码当文件名。
但有个坑：**WMI 的 `Win32_Process.Create` 创建的子进程不继承这个环境变量**（实测拿到空值），而窗口正是这样启动的。所以 `np.ps1` 必须把 `-Session` / `-Short` 显式写进启动命令行，靠继承会得到空 session 然后静默退回旧路径。

**29. 标题要在内容哈希之外单独同步。** `Get-DataHash` 刻意只算 goal/steps/notes，这样改标题不会引起整表重渲染。但副作用是 `Sync-FromDisk` 在哈希相等时提前 `return`，`$script:App.doc` 不刷新，标题就永远停在旧值。v1.4.0 的修法是在那个 `return` 之前补一行 `$script:App.doc.title = [string]$d.title`。

**30. 两个窗口的数据串了怎么查。** 顺序：① `& $np windows` 看每行的短码与数据路径是否各自独立，同一行短码重复就是登记写错；② `%TEMP%\wbnotepad-err.log` 里搜 `SESSION_MISMATCH`，那是窗口启动时发现数据文件的 `session` 与入参不一致，已主动退出（说明有人手工 `-Data` 指错了文件）；③ 确认 `np.ps1` 是在带 `CODEX_THREAD_ID` 或 `CODEX_SESSION_ID` 的环境里跑的 —— 在普通终端里跑会退回单文件模式。

**31. 多窗口测试要把 `USERPROFILE` 指到临时目录。** 窗口登记是全局的（`%USERPROFILE%\.codex\chat-notepad\windows`），直接在真实环境里连开 5 个去测上限淘汰，会把你桌面正在用的记事本一起淘汰掉。测试脚本里先 `$env:USERPROFILE = "$env:TEMP\np-test\home"` 再调用 `np.ps1`，登记目录跟着隔离。注意 GUI 由 WMI 启动、不继承该变量，它退出时删的是真实目录下的同名登记（不存在，无害）。

**32. 点别处退出编辑不能只靠 `Leave`。** WinForms 的 `Label` 不可获得焦点，点它就是焦点原地不动，`txtEdit` 收不到 `Leave`，编辑框会一直挂着（1.4.1 修的正是这个）。凡是「点击即收起」的交互，要在被点的那一侧主动调 `Stop-Edit`（row / dot / × / 列表空白 / 按钮 / `Form.Deactivate`），别指望失焦事件。

**33. 提交后立刻 `RenderAll` 会吃掉当前这一次交互。** `Finish-Edit` 若同步重建行控件，正在派发事件的那个控件会被 `Dispose`：同一次双击的第二下、圆点的 `Click` 都收不到，表现为「改完 A 双击 B 进不去编辑」。用 1ms 定时器（`Request-RenderAll`）延后一拍，等消息处理完再重建；重建后编辑框位置要按新行高重算。

**34. 两个 Tab 共用同一套列表 / 滚动条控件。** `list` / `content` / `scroll` / `thumb` 不复制第二份，`RenderAll` 开头按 `$script:activeTab` 分流，`RenderQuickAll` 只重建行、绝不回调 `RenderAll`（会递归）。切页顺序固定：`Set-PageVisible` → `Apply-Layout`（list 尺寸变了）→ `Set-ScrollOffset 0` → `RenderAll` → `Update-Scrollbar`。顺序错了滚动位置会按上一页的内容高度收敛，表现为切过去看不到最后几行。

**35. AI 侧切页走哨兵文件，不要模拟鼠标。** `np.ps1 tab quick|plan` 写 `<data>.tab`，窗口轮询读到后 `Set-ActiveTab` 并删文件。AI 工具进程里 `Add-Type` 被沙箱拦，UIA 也拿不到 WinForms `Label` 的 `InvokePattern`，模拟点击这条路不通。

**36. 自动粘贴只让 UIA 负责聚焦，输入必须走 Ctrl+V。** Codex / ChatGPT 桌面端使用非标准编辑控件，`ValuePattern.SetValue` 可能只改 UI 值而没有触发应用状态。当前按 `ChatGPT`、`Codex`、`OpenAI.Codex`、`WorkBuddy-app` 的顺序查找主窗口，先 `ShowWindow(SW_RESTORE)` + `SetForegroundWindow`，再用 UIA 找 `ControlType.Edit` 聚焦，最后 `SendKeys.SendWait('^v')`。找不到 Edit 控件时保留原有焦点直接 Ctrl+V；任何失败都把文本留在剪贴板，界面提示手动粘贴。

**37. `$pid` 是 PowerShell 只读自动变量，不能拿来存父项 id。** 在 `Add-SubSteps` 里写 `$pid = $parent.id` 会直接抛「无法覆盖变量 PID」。用 `$parentId` 这类名字。同类保留名还有 `$input` / `$args` / `$host` / `$error`。

## 校验脚本改动

改完 `.ps1` 先做语法检查，不要直接跑：

```powershell
$errs = $null; $tk = $null
[System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$tk, [ref]$errs) | Out-Null
if ($errs.Count -gt 0) { $errs | ForEach-Object { "L$($_.Extent.StartLineNumber): $($_.Message)" } } else { "SYNTAX OK" }
```

改完要验证这几件事：窗口能打开（进程存活、`%TEMP%\wbnotepad-err.log` 里只有 `BOOT` / `EXIT normally`）、`list` 能读到已有条目、圆点能改状态、`.pos` 写完是六段。有二级待办时还要验：`sub` / `submany` 插在父项之后、`do <子项id>` 会把父项 doing 降级、一级不能拖进二级、删父项级联删子项。

`.pos`、`.pid`、`.close` 都在数据文件同目录，排查完记得别提交进仓库。
