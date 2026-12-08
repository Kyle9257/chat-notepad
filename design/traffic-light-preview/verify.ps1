param([string]$Output = '')
$ErrorActionPreference = 'Stop'
$repo = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
if (-not $Output) { $Output = Join-Path $repo 'output/chrome-verification' }
[void][System.IO.Directory]::CreateDirectory($Output)
$reportPath = Join-Path $Output 'result.txt'
$Data = Join-Path $Output 'fixture.json'
$Session = 'chrome-verification'
$Short = 'verify01'
$Cascade = 0
$env:USERPROFILE = Join-Path $Output 'home'
$fixture = @{
    version=1; title='交通灯界面优化'; session=$Session; goal='目标：三级红绿灯换肤'; notes='保留速记与快捷命令功能。'
    steps=@(
        @{id='first'; text='theme 三级色板'; status='doing'; level=1; parent=''},
        @{id='done'; text='storage 错位 1-3'; status='done'; level=1; parent=''},
        @{id='next'; text='np 前缀映射'; status='todo'; level=1; parent=''},
        @{id='risk'; text='tasklist 整窗换肤'; status='todo'; level=2; parent=''}
    )
}
[System.IO.File]::WriteAllText($Data, ($fixture | ConvertTo-Json -Depth 6), (New-Object Text.UTF8Encoding($false)))
[IO.File]::WriteAllText("$Data.pos", '80,80,576,816,0,1.2')

function Assert-Ui($condition, [string]$message) {
    if (-not $condition) { throw $message }
}
function Save-Snapshot([string]$name) {
    $form.Refresh()
    [System.Windows.Forms.Application]::DoEvents()
    $bitmap = New-Object System.Drawing.Bitmap($form.Width, $form.Height)
    try {
        $form.DrawToBitmap($bitmap, (New-Object System.Drawing.Rectangle(0,0,$form.Width,$form.Height)))
        $bitmap.Save((Join-Path $Output "$name.png"))
        if ($name -eq 'level-2') {
            $capture = [Drawing.Graphics]::FromImage($bitmap)
            try {
                $capture.CopyFromScreen($form.Location, [Drawing.Point]::Empty, $form.Size)
                $bitmap.Save((Join-Path $Output "$name-screen.png"))
            } finally { $capture.Dispose() }
        }
    } finally { $bitmap.Dispose() }
}
function Verify-Window {
    $form.Show()
    $timer.Stop(); $animTimer.Stop()
    foreach ($testLevel in 1..4) {
        $script:App.doc.steps[0].level = $testLevel
        RenderAll
        Assert-Ui ($script:Ui.skinLv -eq $testLevel) "Skin did not change to $testLevel"
        Assert-Ui ($form.BackColor -eq (Cl $WindowSkins[$testLevel].Bg)) 'Form skin mismatch'
        Assert-Ui ($btnCopy.ForeColor -eq (Cl $WindowSkins[$testLevel].Accent)) 'Button skin mismatch'
        Assert-Ui ($script:Ui.rowCtl['done'].dot.ForeColor -eq (Cl $Pal.Done)) 'Completed mark changed'
        Save-Snapshot "level-$testLevel"
    }
    $script:App.doc.steps[0].status = 'todo'
    RenderStats
    Assert-Ui ($script:Ui.skinLv -eq 1) 'Idle state must be green'
    # 行配色规则（v1.13.0）：每行按写入规划时定下的等级固定取色，与当前 doing 落在哪一行无关。
    foreach ($step in $script:App.doc.steps) { $step.status = 'todo' }
    RenderAll
    Assert-Ui ($script:Ui.rowCtl['risk'].text.ForeColor -eq (Cl (Get-LvColor 2 'bright'))) 'L2 todo row must use its own level color'
    Assert-Ui ($script:Ui.rowCtl['risk'].dot.ForeColor -eq (Cl (Get-LvColor 2 'bright'))) 'L2 todo mark must use its own level color'
    Assert-Ui ($script:Ui.rowCtl['risk'].bar.Visible) 'L2 todo row must keep level bar'
    Assert-Ui ($script:Ui.rowCtl['risk'].bar.BackColor -eq (Cl (Get-LvColor 2 'dim'))) 'L2 todo bar must use dim level color'
    Assert-Ui ($script:Ui.rowCtl['next'].text.ForeColor -eq (Cl $Pal.Muted)) 'L1 todo row must stay muted'
    Assert-Ui (-not $script:Ui.rowCtl['next'].bar.Visible) 'L1 todo row must hide level bar'
    $riskColor = $script:Ui.rowCtl['risk'].text.ForeColor
    $script:App.doc.steps[2].status = 'doing'
    RenderAll
    Assert-Ui ($script:Ui.rowCtl['risk'].text.ForeColor -eq $riskColor) 'L2 row color must not follow the doing row'
    Assert-Ui ($script:Ui.rowCtl['next'].text.ForeColor -eq (Cl $Pal.Doing)) 'L1 doing row must use doing color'
    $script:App.doc.steps[2].status = 'todo'
    RenderAll
    $script:App.doc.title = '很长的当前记事本主题，用于检查窗口缩小时的省略和控件间距'
    Sync-Title
    foreach ($zoomValue in @(0.8, 1.2, 1.8)) {
        Set-Zoom $zoomValue
        $form.Size = New-Object Drawing.Size((S 360),(S 460))
        Apply-Layout
        RenderAll
        Assert-Ui ($lblVersion.Right -le $btnMin.Left) 'Version overlaps minimize'
        Assert-Ui ($picIcon.Left -ge 0 -and $picIcon.Right -le $lblVersion.Left) 'Icon overlaps version'
        Assert-Ui ($picIcon.Bottom -le $signalPanel.Top) 'Icon overlaps traffic lights'
        Assert-Ui ($picIcon.Height -ge (S 30)) 'Icon too small'
        Assert-Ui ($btnMin.Bottom -le $bar.Height) 'Buttons outside bar'
        Assert-Ui ($lblTitle.Right -lt $form.Width) 'Title outside window'
        Assert-Ui ($lblTag.Top -eq $lblTitle.Top) 'Tag not on title row'
        Assert-Ui ($lblTitle.Right -le $lblTag.Left) 'Title overlaps tag'
        Assert-Ui ($lblTag.Right -le $form.Width) 'Tag outside window'
        if ($lblBadge.Visible) {
            Assert-Ui ($lblBadge.Top -eq $lblTitle.Top) 'Badge not on title row'
            Assert-Ui ($lblBadge.Right -le $lblTag.Left) 'Badge overlaps tag'
            Assert-Ui ($lblTitle.Right -le $lblBadge.Left) 'Title overlaps badge'
        }
        Assert-Ui ($txtNote.Bottom -lt $pbarBg.Top) 'Notes overlap progress'
        Assert-Ui ($btnReset.Right -lt $form.Width) 'Footer outside window'
        Save-Snapshot "minimum-$zoomValue"
    }
    Set-Collapsed $true
    Assert-Ui (-not $signalPanel.Visible) 'Signal visible when folded'
    Set-Collapsed $false
    Assert-Ui ($signalPanel.Visible) 'Signal did not return'
    Toggle-WindowSize
    Assert-Ui ($form.WindowState -eq 'Maximized') 'Maximize failed'
    Toggle-WindowSize
    Assert-Ui ($form.WindowState -eq 'Normal') 'Restore failed'
    $normalSize = $form.Size
    $form.WindowState = 'Minimized'
    Assert-Ui ($script:W -eq $normalSize.Width) 'Minimize overwrote size'
    $form.WindowState = 'Normal'
    Set-ActiveTab 'quick'
    $txtQNew.Text = 'Preview|Show current progress'
    Add-QcmdFromInput
    $quickItem = @(Get-QcmdData).items[0]
    Assert-Ui ($quickItem.label -eq 'Preview') 'Quick command add failed'
    Start-QEdit $quickItem.id
    $txtEdit.Text = 'Show updated progress'
    Finish-QEdit $true
    Assert-Ui ((Get-QcmdById $quickItem.id).text -eq 'Show updated progress') 'Quick command edit failed'
    $script:App.doc.steps[0].status = 'doing'
    $script:App.doc.steps[0].level = 2
    RenderStats
    Assert-Ui ($script:Ui.skinLv -eq 2) 'Quick tab skin stale'
    Set-ActiveTab 'plan'
    Save-NotepadData $script:App.doc
    $renderBefore = $script:renderAllCount
    Set-StatusById 'next' 'doing'
    Assert-Ui ($script:renderAllCount -eq $renderBefore) 'Status change rebuilt list'
    Assert-Ui (@($script:App.doc.steps | Where-Object status -eq 'doing').Count -eq 1) 'Multiple doing items'
    Add-Step 'Added item'
    $addedId = $script:App.doc.steps[-1].id
    Start-Edit $addedId
    $txtEdit.Text = 'Edited item'
    Finish-Edit $true
    Assert-Ui ((Get-StepById $addedId).text -eq 'Edited item') 'Inline edit failed'
    Move-Step $addedId 0
    Assert-Ui ($script:App.doc.steps[0].id -eq $addedId) 'Reorder failed'
    $script:App.doc.steps = @($script:App.doc.steps[0]) + @([pscustomobject]@{id='child';text='Child item';status='todo';level=1;parent=$addedId}) + @($script:App.doc.steps | Select-Object -Skip 1)
    Save-NotepadData $script:App.doc
    RenderAll
    Move-Step 'child' 3
    Assert-Ui ($script:App.doc.steps[1].id -eq 'child') 'Child crossed ownership boundary'
    Remove-Step $addedId
    Assert-Ui (-not (Get-StepById 'child')) 'Child not removed with parent'
    $external = Get-NotepadData
    $external.title = 'Updated title'
    Save-NotepadData $external
    Sync-FromDisk
    Sync-Title
    Assert-Ui ($lblTitle.Text -eq 'Updated title') 'Title update failed'
    $sessionScript = Join-Path $repo 'skills/chat-notepad/scripts/np.ps1'
    # 直接在当前 PowerShell 宿主中调用 CLI。嵌套 powershell.exe 会依赖有效的
    # 控制台句柄，在 Codex 桌面运行时中可能以 Win32 ERROR_INVALID_HANDLE 失败。
    & $sessionScript goal 'Session A' -Data (Join-Path $Output 'session-a.json') -Session 'test-a' | Out-Null
    & $sessionScript goal 'Session B' -Data (Join-Path $Output 'session-b.json') -Session 'test-b' | Out-Null
    $sessionA = [IO.File]::ReadAllText((Join-Path $Output 'session-a.json')) | ConvertFrom-Json
    $sessionB = [IO.File]::ReadAllText((Join-Path $Output 'session-b.json')) | ConvertFrom-Json
    Assert-Ui ($sessionA.goal -eq 'Session A' -and $sessionB.goal -eq 'Session B') 'Session files mixed'
    Save-UiState
    Assert-Ui (([IO.File]::ReadAllText($stateFile).Split(',')).Count -eq 6) 'Invalid UI state'
    $form.Close()
}

try {
    $mainPath = Join-Path $repo 'skills/chat-notepad/scripts/main.ps1'
    $source = [IO.File]::ReadAllText($mainPath)
    $scriptRootLiteral = "'" + (Join-Path $repo 'skills/chat-notepad/scripts').Replace("'","''") + "'"
    $source = $source.Replace('$PSScriptRoot', $scriptRootLiteral)
    $source = $source.Replace('[System.Windows.Forms.Application]::Run($form)', 'Verify-Window')
    . ([scriptblock]::Create($source))
    [IO.File]::WriteAllText($reportPath, 'PASS: L1-L4 themes, per-row fixed level colors (todo rows keep their own level color, independent of the doing row), idle, layouts at 0.8/1.2/1.8, fold, maximize/restore, minimize, tabs, UI state, incremental status, add/edit/reorder/delete, child ownership and cascading delete, title sync, quick command add/edit, session file isolation.')
} catch {
    [IO.File]::WriteAllText($reportPath, ($_ | Out-String) + "`n" + $_.ScriptStackTrace)
    exit 1
}
