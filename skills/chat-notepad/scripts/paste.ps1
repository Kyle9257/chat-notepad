Add-Type -AssemblyName System.Windows.Forms -ErrorAction SilentlyContinue

# 把快捷命令送进 Codex / ChatGPT 桌面端对话输入框，同时保留 WorkBuddy 兼容。
# UIA 只负责定位并聚焦 Edit 控件，输入统一走 Ctrl+V —— 真实键盘事件能触发输入框的 onChange，
# 直接 ValuePattern.SetValue 在 Electron 里只改 DOM 值、React 状态拿不到，按回车发不出内容。

Add-Type @'
using System;
using System.Runtime.InteropServices;
public class NpPasteWin32 {
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
    [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
}
'@ -ErrorAction SilentlyContinue

function Send-QcmdToChat([string]$text) {
    # 任何失败都把文本留在剪贴板，用户可以手动 Ctrl+V
    try { [System.Windows.Forms.Clipboard]::SetText($text) } catch { }
    $procs = @()
    foreach ($processName in @('ChatGPT', 'Codex', 'OpenAI.Codex', 'WorkBuddy-app')) {
        $procs += @(Get-Process -Name $processName -ErrorAction SilentlyContinue |
            Where-Object { $_.MainWindowHandle -ne [IntPtr]::Zero })
    }
    $procs = @($procs | Sort-Object Id -Unique)
    if ($procs.Count -eq 0) { return 'NO_WINDOW' }

    $hwnd = $procs[0].MainWindowHandle
    try {
        # SW_RESTORE 会把最大化窗口还原成普通窗口，只在最小化时才调用。
        if ([NpPasteWin32]::IsIconic($hwnd)) {
            [NpPasteWin32]::ShowWindow($hwnd, 9) | Out-Null
            Start-Sleep -Milliseconds 100
        }
        [NpPasteWin32]::SetForegroundWindow($hwnd) | Out-Null
        Start-Sleep -Milliseconds 120
        # 置前失败时绝不发送按键，避免粘到别的窗口。
        if ([NpPasteWin32]::GetForegroundWindow().ToInt64() -ne $hwnd.ToInt64()) { return 'FOCUS_FAILED' }

        # 找到输入框就聚焦它；找不到时保留宿主应用原有焦点（通常就在输入框）。
        $focused = $false
        try {
            Add-Type -AssemblyName UIAutomationClient -ErrorAction SilentlyContinue
            Add-Type -AssemblyName UIAutomationTypes -ErrorAction SilentlyContinue
            $root = [System.Windows.Automation.AutomationElement]::FromHandle($hwnd)
            $cond = New-Object System.Windows.Automation.PropertyCondition(
                [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                [System.Windows.Automation.ControlType]::Edit)
            $edits = $root.FindAll([System.Windows.Automation.TreeScope]::Descendants, $cond)
            for ($editIndex = $edits.Count - 1; $editIndex -ge 0; $editIndex--) {
                $candidate = $edits.Item($editIndex)
                if ($candidate.Current.IsEnabled -and $candidate.Current.IsKeyboardFocusable) {
                    $candidate.SetFocus()
                    $focused = $true
                    break
                }
            }
        } catch { $focused = $false }

        [System.Windows.Forms.SendKeys]::SendWait('^v')
        if ($focused) { return 'PASTED_UIA' }
        return 'PASTED_KEYS'
    } catch { return 'FAILED' }
}
