# 排障与实现要点

## 排障顺序

1. **窗口没出现** —— 看 `%TEMP%\wbnotepad-err.log`。没有这个文件通常意味着子进程压根没起来。
2. **需要更详细的诊断** —— 创建空文件 `%TEMP%\np-debug-on`，重启窗口后会写 `%TEMP%\np-debug.log`（含数据路径、条目数量、每条 id/状态/文本）。排查完把哨兵文件删掉。
3. **窗口在但读不到数据**（标题显示 `0/1` 而文件里有条目）—— 见下面「变量名冲突」。
4. **窗口卡死或改不动** —— `& $np close` 后重新 `open`。
5. **WMI 创建进程被拦截** —— `np.ps1` 已内置 `Process.Start` 兜底路径，仍失败就是环境策略限制，如实告知用户。

日志与临时文件位置：

| 路径 | 用途 |
|---|---|
| `%TEMP%\wbnotepad-err.log` | 启动异常堆栈 |
| `%TEMP%\np-debug.log` | 详细诊断（需 `%TEMP%\np-debug-on` 哨兵文件） |
| `%TEMP%\wbnotepad-*.ps1` | 每次启动生成的临时引导脚本 |

## 实现要点（改脚本前必读）

**1. PowerShell 变量名不区分大小写。** 脚本里用 `$script:Data` 存**路径**、`$script:doc` 存**数据对象**。若把数据变量写回 `$script:data`，两者是同一个变量，数据对象会被路径覆盖，窗口读不到数据并显示 `0/1`。同理，脚本作用域的 `foreach ($s in ...)` 会污染其他单字母变量（曾把 DPI 缩放变量 `$script:S` 覆盖掉）。**避免用单字母做脚本级变量。**

**2. 进程必须脱离调用方进程树。** AI 工具在命令结束时清理子进程，`Start-Process` / `wscript` 拉起的窗口会被一起杀掉。必须用 `([wmiclass]'Win32_Process').Create()` 创建，让父进程变成 WMI 服务。

**3. WinForms 的 z-order 是反的。** `Controls.Add` 后添加的控件处在更底层。进度条的填充条必须在加完底槽后 `BringToFront()`，否则被底槽盖住，看起来像没有进度。

**4. 两个 `.ps1` 必须存成带 BOM 的 UTF-8。** Windows PowerShell 5.1 会按 ANSI 解析无 BOM 的 UTF-8 文件，中文字面量变乱码。CI 里有一步专门校验前三字节是否为 `EF BB BF`。

**5. 启动参数必须含 `-STA`。** WinForms 依赖单线程单元，缺了会报线程模式错误。

**6. 数据同步是轮询，不是文件监听。** 窗口每 600ms 比对一次 `notepad.json` 的修改时间。写文件时要保证**原子性**：先写临时文件再 `Move-Item` 覆盖，避免窗口读到半截 JSON。

**7. 速记框的滚动条不要常显。** 用 `TextRenderer.MeasureText(..., WordBreak)` 量文本高度，溢出才切 `ScrollBars = 'Vertical'`。**只在失焦和外部刷新时判断，不要在 `TextChanged` 里调** —— 改 `ScrollBars` 会重排，输入过程中调用会让光标跳动。

## 校验脚本改动

改完 `.ps1` 先做语法检查，不要直接跑：

```powershell
$errs = $null; $tk = $null
[System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$tk, [ref]$errs) | Out-Null
if ($errs.Count -gt 0) { $errs | ForEach-Object { "L$($_.Extent.StartLineNumber): $($_.Message)" } } else { "SYNTAX OK" }
```

改完要验证三件事：窗口能打开、`list` 能读到已有条目、窗口里点击圆点能改状态。
