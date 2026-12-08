# boot-events.ps1 -- runtime state, event handlers and the polling timer.
# Dot-sourced after boot-controls.ps1, so every control already exists.

# ---------------- 运行状态 ----------------
# $script:App.doc / $script:App.dataHash 已在数据与归属校验段加载
$script:editing = $false
$script:editId = ''
$script:editLock = $false
$script:dragging = $false
$script:dragId = ''
$script:dragStartY = 0
$script:dragTarget = -1
$script:rowTop = @{}
$script:rowHMap = @{}
$script:lastRow = $null
$script:renderAllCount = 0
$script:renderRowCount = 0
$script:renderPending = $false
$script:pbarTarget = 0

$cmsRow = New-DarkMenu (New-Object System.Windows.Forms.ContextMenuStrip)
$miDone    = New-MenuItem '标记完成'
$miTodo    = New-MenuItem '退回待办'
$miEdit    = New-MenuItem '编辑文字'
$miCopyRow = New-MenuItem '复制这一行'
$miDel     = New-MenuItem '删除'
[void]$cmsRow.Items.Add($miDone)
[void]$cmsRow.Items.Add($miTodo)
[void]$cmsRow.Items.Add($miEdit)
[void]$cmsRow.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))
[void]$cmsRow.Items.Add($miCopyRow)
[void]$cmsRow.Items.Add($miDel)

function Get-MenuRowId {
    $sc = $cmsRow.SourceControl
    if ($null -eq $sc) { return '' }
    if ($null -eq $sc.Tag) { return '' }
    return [string]$sc.Tag
}

$cmsRow.Add_Opening({
    $id = Get-MenuRowId
    if (-not $id) { $cmsRow.Close(); return }
    $cur = 'todo'
    foreach ($it in $script:App.doc.steps) { if ($it.id -eq $id) { $cur = $it.status } }
    $miDone.Enabled = ($cur -ne 'done')
    $miTodo.Enabled = ($cur -ne 'todo')
})

$miDone.Add_Click({
    $id = Get-MenuRowId
    if ($id) { Set-StatusById $id 'done' }
})
$miTodo.Add_Click({
    $id = Get-MenuRowId
    if ($id) { Set-StatusById $id 'todo' }
})
$miEdit.Add_Click({
    $id = Get-MenuRowId
    if ($id) { Start-Edit $id }
})
$miCopyRow.Add_Click({
    $id = Get-MenuRowId
    if (-not $id) { return }
    $i = 1
    foreach ($s in $script:App.doc.steps) {
        if ($s.id -eq $id) {
            $m = switch ($s.status) { 'done' { '[x]' } 'doing' { '[>]' } default { '[ ]' } }
            try { [System.Windows.Forms.Clipboard]::SetText("$m $i. $($s.text)") } catch { }
            return
        }
        $i++
    }
})
$miDel.Add_Click({
    $id = Get-MenuRowId
    if ($id) { Remove-Step $id }
})

$cmsEmpty = New-DarkMenu (New-Object System.Windows.Forms.ContextMenuStrip)
$miCopyAll  = New-MenuItem '复制全部'
$miClearDone = New-MenuItem '清空已完成'
$miReset    = New-MenuItem '重置'
[void]$cmsEmpty.Items.Add($miCopyAll)
[void]$cmsEmpty.Items.Add($miClearDone)
[void]$cmsEmpty.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))
[void]$cmsEmpty.Items.Add($miReset)
$script:Ui.list.ContextMenuStrip = $cmsEmpty
$script:Ui.content.ContextMenuStrip = $cmsEmpty
$lblGoal.ContextMenuStrip = $cmsEmpty
$script:cmsRow = $cmsRow

$miCopyAll.Add_Click({ Copy-All })
$miClearDone.Add_Click({ Clear-Done })
$miReset.Add_Click({ Reset-All })

$txtNew.Add_KeyDown({
    if ($_.KeyCode -eq 'Enter') {
        $_.SuppressKeyPress = $true
        $v = $txtNew.Text
        $txtNew.Text = ''
        Add-Step $v
    }
})

$btnAdd.Add_Click({
    $v = $txtNew.Text
    $txtNew.Text = ''
    Add-Step $v
})

$txtNote.Add_TextChanged({
    if ($script:noteLock) { return }
    $script:noteLock = $true
    try {
        # 原来这里写的 Get-Data / Save-Data 从未定义过，一输入速记就抛命令未找到
        $d = Get-NotepadData
        $d.notes = $txtNote.Text
        Save-NotepadData $d
        $script:App.doc = $d
    } finally { $script:noteLock = $false }
})

$txtNote.Add_Leave({ Update-NoteScroll })

# ---------------- 内联编辑框的事件 ----------------
# 1.3.x 拆分文件时这四条丢了：当时只剩双击进编辑，出不来。
$txtEdit.Add_KeyDown({
    $e = $_
    if ($e.KeyCode -eq 'Enter') {
        $e.SuppressKeyPress = $true
        if ($script:activeTab -eq 'quick') { Finish-QEdit $true } else { Finish-Edit $true }
    } elseif ($e.KeyCode -eq 'Escape') {
        $e.SuppressKeyPress = $true
        if ($script:activeTab -eq 'quick') { Finish-QEdit $false } else { Finish-Edit $false }
    }
})
# 焦点转移到别的输入框（添加行 / 速记）时走这条；点行内 Label 不会触发 Leave，
# 那条路靠 view-task.ps1 / quickcmd.ps1 里的 Stop-ActiveEdit。
$txtEdit.Add_Leave({
    if ($script:activeTab -eq 'quick') { Finish-QEdit $true } else { Finish-Edit $true }
})

# 点列表空白、标题栏、底部按钮等非行区域也要退出编辑
foreach ($c in @($bar, $lblTitle, $lblTag, $lblBadge, $lblGoal, $script:Ui.list, $script:Ui.content, $txtNew, $txtNote,
                 $btnAdd, $btnCopy, $btnClear, $btnReset, $pbarBg,
                 $script:banner, $script:bannerLbl,
                 $script:tabStrip, $script:tabPlan, $script:tabQuick,
                 $lblQSec, $lblQHint, $txtQNew, $btnQAdd)) {
    if ($null -ne $c) { $c.Add_MouseDown({ Stop-ActiveEdit }) }
}
# 不绑定 Form.Deactivate：它由 WM_ACTIVATE 触发，在 PowerShell 托管 WinForms
# 中可能进入没有默认 Runspace 的原生回调线程。编辑提交由 Leave、Enter、Escape
# 和界面内 MouseDown 路径负责；切回窗口后仍可继续或显式提交当前编辑。

$btnClose.Add_Click({ $form.Close() })
$btnMin.Add_Click({ $form.WindowState = 'Minimized' })
$btnMax.Add_Click({ Toggle-WindowSize })
$btnCopy.Add_Click({ Copy-All })
$btnClear.Add_Click({ Clear-Done })
$btnReset.Add_Click({ Reset-All })

# 快捷命令页：Enter 收藏（Shift+Enter 换行），点 ▶ 送入对话栏
$txtQNew.Add_KeyDown({
    if ($_.KeyCode -eq 'Enter' -and -not $_.Shift) {
        $_.SuppressKeyPress = $true
        Add-QcmdFromInput
    }
})
$btnQAdd.Add_Click({ Add-QcmdFromInput })
[void](New-QcmdMenus)
$script:qHintTimer = New-Object System.Windows.Forms.Timer
$script:qHintTimer.Interval = 2200
$script:qHintTimer.Add_Tick({
    $script:qHintTimer.Stop()
    $script:lblQHint.Text = 'Enter 收藏 · Shift+Enter 换行 · ▶ 送入对话栏'
})


# ---------------- 窗体事件 ----------------
$script:dirtyPos = Get-Date

# 拖动缩放时每一帧都重建行控件会卡，停手 160ms 后再重排一次
$script:resizeTimer = New-Object System.Windows.Forms.Timer
$script:resizeTimer.Interval = 160
$script:resizeTimer.Add_Tick({
    $script:resizeTimer.Stop()
    if (-not $script:collapsed) { RenderAll }
})

# 提交编辑后的延迟重建：点击回调里立刻销毁重建会吞掉本次双击，等消息处理完再重建
$script:renderTimer = New-Object System.Windows.Forms.Timer
$script:renderTimer.Interval = 1
$script:renderTimer.Add_Tick({
    $script:renderTimer.Stop()
    $script:renderPending = $false
    if (-not $script:collapsed) { RenderAll }
})

# 动效定时器：约 30fps。只在有活动动效（呼吸 / 闪光 / 横幅 / 进度过渡）时运行，
# 没事干时 Update-Anim 会自己停掉，空闲零开销
$script:animTimer = New-Object System.Windows.Forms.Timer
$script:animTimer.Interval = 33
$script:animTimer.Add_Tick({ Update-Anim })

$form.Add_Resize({
    if ($form.WindowState -eq 'Minimized') { return }
    $btnMax.Text = if ($form.WindowState -eq 'Maximized') { '❐' } else { '□' }
    Ensure-Anim
    if ($script:suppressResize -or $script:collapsed) { return }
    if ($form.Width -eq $script:W -and $form.Height -eq $script:H) { return }
    $script:W = $form.Width
    $script:H = $form.Height
    Apply-Layout
    Update-FormRegion
    $script:resizeTimer.Stop()
    $script:resizeTimer.Start()
    $now = Get-Date
    if (($now - $script:dirtyPos).TotalMilliseconds -gt 700) {
        $script:dirtyPos = $now
        Save-UiState
    }
})

$form.Add_LocationChanged({
    $now = Get-Date
    if (($now - $script:dirtyPos).TotalMilliseconds -gt 700) {
        $script:dirtyPos = $now
        Save-UiState
    }
})

$form.Add_FormClosing({
    try { Save-UiState } catch { }
    if ($script:timer) { $script:timer.Stop() }
    if ($script:renderTimer) { $script:renderTimer.Stop() }
    if ($script:qHintTimer) { $script:qHintTimer.Stop() }
    if ($script:animTimer) { $script:animTimer.Stop() }
    Remove-Item -LiteralPath $script:pidFile -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $script:closeFlag -Force -ErrorAction SilentlyContinue
    # 退出时撤掉自己的窗口登记（用户直接点 × 的情况也要撤），别处枚举才不会看到幽灵窗口
    try { Remove-WindowRecord $script:Short } catch { }
})

$form.Add_KeyDown({
    # switch 的脚本块里 $_ 会被换成 switch 的输入字符串，
    # 直接写 $_.SuppressKeyPress 会对字符串赋值而抛异常。先把事件参数存到 $e。
    $e = $_
    if ($script:editing) { return }
    if ($e.Control) {
        switch ([string]$e.KeyCode) {
            'Oemplus'   { $e.SuppressKeyPress = $true; Set-Zoom ($script:Zoom + 0.1) }
            'Add'       { $e.SuppressKeyPress = $true; Set-Zoom ($script:Zoom + 0.1) }
            'OemMinus'  { $e.SuppressKeyPress = $true; Set-Zoom ($script:Zoom - 0.1) }
            'Subtract'  { $e.SuppressKeyPress = $true; Set-Zoom ($script:Zoom - 0.1) }
            'D0'        { $e.SuppressKeyPress = $true; Set-Zoom 1.2 }
            'NumPad0'   { $e.SuppressKeyPress = $true; Set-Zoom 1.2 }
        }
        return
    }
    if ($e.KeyCode -eq 'Escape') {
        $e.SuppressKeyPress = $true
        Set-Collapsed (-not $script:collapsed)
    }
})


# ---------------- 外部变更轮询 ----------------
# 内容哈希比对：本地写入时已登记哈希，轮询不会再重渲染一遍。
function Check-External {
    if (Test-Path $script:closeFlag) { $form.Close(); return }
    # AI 侧 np.ps1 tab quick|plan 写这个哨兵，窗口下一轮切页（比模拟鼠标点击可靠）
    if (Test-Path $script:tabFlag) {
        try {
            $want = ([System.IO.File]::ReadAllText($script:tabFlag)).Trim()
            if ($want -eq 'quick' -or $want -eq 'plan') { Set-ActiveTab $want }
        } catch {
            ("[{0}] TAB_SWITCH_FAILED {1}" -f (Get-Date -Format 's'), $_.Exception.Message) |
                Out-File -FilePath "$env:TEMP\wbnotepad-err.log" -Encoding UTF8 -Append
        }
        Remove-Item -LiteralPath $script:tabFlag -Force -ErrorAction SilentlyContinue
    }
    if ($script:editing -or $script:dragging) { return }
    Sync-FromDisk
    Sync-Title
    Sync-QcmdFromDisk
}

$script:timer = New-Object System.Windows.Forms.Timer
$script:timer.Interval = 600
$script:timer.Add_Tick({ Check-External })
$script:timer.Start()

# ---------------- 诊断快照 ----------------
# 排障用：设置 NP_DUMP=<文件路径> 启动窗口，1 秒后把每个控件的 BackColor / ForeColor / Font 写进该文件。
function Write-CtlDump([string]$Path) {
    $lines = New-Object System.Collections.Generic.List[string]
    $lines.Add("STATE zoom=$($script:Zoom) dpi=$($script:DpiScale) form=$($form.Width)x$($form.Height) collapsed=$($script:collapsed) tab=$($script:activeTab) all=$($script:renderAllCount) row=$($script:renderRowCount)")
    $lines.Add("SCROLL offset=$($script:scrollOffset) contentH=$($script:scrollContentH) viewH=$($script:Ui.list.ClientSize.Height) listH=$($script:Ui.list.Height) contentTop=$($script:Ui.content.Top) contentH=$($script:Ui.content.Height)")
    $lines.Add("FORM back=$($form.BackColor.ToArgb().ToString('X8')) fore=$($form.ForeColor.ToArgb().ToString('X8')) loc=$($form.Left),$($form.Top) text=[$($form.Text)] session=[$($script:Session)] short=[$($script:Short)] data=[$($script:Data)]")
    $q = New-Object System.Collections.Queue
    $q.Enqueue((New-Object psobject -Property @{ C = $form; Depth = 0 }))
    $guard = 0
    while ($q.Count -gt 0 -and $guard -lt 400) {
        $guard++
        $node = $q.Dequeue()
        $ctl = $node.C
        foreach ($child in $ctl.Controls) {
            $nm = $child.GetType().Name
            $txt = ''
            try { $txt = [string]$child.Text } catch { }
            if ($txt.Length -gt 18) { $txt = $txt.Substring(0, 18) + '…' }
            $txt = $txt -replace "`r?`n", '\n'
            $b = $child.BackColor.ToArgb().ToString('X8')
            $f = $child.ForeColor.ToArgb().ToString('X8')
            $ft = 'null'
            if ($null -ne $child.Font) { $ft = "$($child.Font.Name)/$([Math]::Round($child.Font.Size,1))" }
            $lines.Add(("{0}{1} b={2} f={3} font={4} vis={5} x={6} y={7} {8}x{9} [{10}]" -f ('  ' * $node.Depth), $nm, $b, $f, $ft, $child.Visible, $child.Left, $child.Top, $child.Width, $child.Height, $txt))
            if ($child.HasChildren) {
                $q.Enqueue((New-Object psobject -Property @{ C = $child; Depth = ($node.Depth + 1) }))
            }
        }
    }
    try { [System.IO.File]::WriteAllLines($Path, $lines, $script:enc0) } catch { }
}
