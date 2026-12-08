# 快捷命令页（页2）：行渲染、增删改、使用（自动粘贴到对话栏）。
# 与待办页共用 list / content / scroll / thumb，靠 $script:activeTab 分支。

function Get-QcmdById([string]$key) {
    foreach ($it in @($script:App.qcmdDoc.items)) { if ($it.id -eq $key) { return $it } }
    return $null
}

function Set-QcmdHint([string]$msg) {
    if ($null -eq $script:lblQHint -or $script:lblQHint.IsDisposed) { return }
    $script:lblQHint.Text = $msg
    if ($null -ne $script:qHintTimer) {
        $script:qHintTimer.Stop()
        $script:qHintTimer.Start()
    }
}

function RenderQuickAll {
    $script:App.qcmdDoc = Get-QcmdData
    $items = @($script:App.qcmdDoc.items)
    $script:Ui.content.SuspendLayout()
    foreach ($ctl in @($script:Ui.content.Controls)) {
        if ($ctl -ne $script:dragLine -and $ctl -ne $script:txtEdit) { $ctl.Dispose() }
    }
    $script:Ui.rowCtl = @{}
    $script:rowTop = @{}
    $script:rowHMap = @{}
    $script:lastRow = $null

    if ($items.Count -eq 0) {
        $emp = New-Object System.Windows.Forms.Label
        $emp.Text = '格式：标签|指令（指令可多行）。收藏后点 ▶ 直接送进对话栏'
        $emp.ForeColor = Cl $Pal.Dim
        $emp.Font = $script:fSmall
        $emp.AutoSize = $false
        $emp.SetBounds((S 18), (S 10), ($script:listW - (S 50)), (S 44))
        $script:Ui.content.Controls.Add($emp)
    }

    $rowW = $script:listW - $script:ScrollW - (S 6)
    $txW  = $rowW - (S 66)
    $ry = S 4
    foreach ($it in $items) {
        $label = [string]$it.label
        $preview = ([string]$it.text) -replace "`r?`n", ' '
        if ($preview.Length -gt 90) { $preview = $preview.Substring(0, 90) + '…' }
        $needH = 0
        try {
            $needH = [System.Windows.Forms.TextRenderer]::MeasureText(
                $preview, $script:fSmall,
                (New-Object System.Drawing.Size($txW, (S 900))),
                [System.Windows.Forms.TextFormatFlags]::WordBreak).Height
        } catch { $needH = (S 18) }
        $rowInner = [int]([Math]::Max((S 52), ($needH + (S 42))))

        $row = New-Object System.Windows.Forms.Panel
        $row.SetBounds((S 4), $ry, $rowW, $rowInner)
        $row.Tag = $it.id
        $row.ContextMenuStrip = $script:cmsQ
        $script:Ui.content.Controls.Add($row)
        $script:rowTop[$it.id] = $ry
        $script:rowHMap[$it.id] = $rowInner + (S 2)

        $go = New-Object System.Windows.Forms.Label
        $go.Text = '▶'
        $go.TextAlign = 'MiddleCenter'
        $go.Font = $script:fSym
        $go.ForeColor = Cl $Pal.Accent
        $go.Cursor = 'Hand'
        $go.Tag = $it.id
        $go.SetBounds((S 2), (S 4), (S 24), (S 24))
        $go.Add_Click({ Invoke-Qcmd ([string]$this.Tag) })
        $row.Controls.Add($go)

        $lb = New-Object System.Windows.Forms.Label
        $lb.Text = $label
        $lb.Font = $script:fBody
        $lb.ForeColor = Cl $Pal.Fg
        $lb.AutoSize = $false
        $lb.AutoEllipsis = $true
        $lb.SetBounds((S 30), (S 3), ($txW - (S 60)), (S 22))
        $lb.Tag = $it.id
        $lb.ContextMenuStrip = $script:cmsQ
        $lb.Add_DoubleClick({ Start-QEdit ([string]$this.Tag) })
        $row.Controls.Add($lb)

        $tx = New-Object System.Windows.Forms.Label
        $tx.Text = $preview
        $tx.Font = $script:fSmall
        $tx.ForeColor = Cl $Pal.Muted
        $tx.AutoSize = $false
        $tx.AutoEllipsis = $false
        $tx.SetBounds((S 30), (S 26), $txW, ($rowInner - (S 30)))
        $tx.Tag = $it.id
        $tx.ContextMenuStrip = $script:cmsQ
        $tx.Add_DoubleClick({ Start-QEdit ([string]$this.Tag) })
        $row.Controls.Add($tx)

        $cnt = New-Object System.Windows.Forms.Label
        $cnt.Text = "x$($it.uses)"
        $cnt.TextAlign = 'MiddleRight'
        $cnt.Font = $script:fSmall
        $cnt.ForeColor = Cl $Pal.Dim
        $cnt.SetBounds(($rowW - (S 56)), (S 4), (S 24), (S 20))
        $row.Controls.Add($cnt)

        $dl = New-Object System.Windows.Forms.Label
        $dl.Text = '×'
        $dl.TextAlign = 'MiddleCenter'
        $dl.Font = $script:fSym
        $dl.ForeColor = Cl $Pal.Dim
        $dl.Cursor = 'Hand'
        $dl.Tag = $it.id
        $dl.SetBounds(($rowW - (S 28)), (S 3), (S 22), (S 22))
        $dl.Add_MouseEnter({ $this.ForeColor = (Cl $Pal.Danger) })
        $dl.Add_MouseLeave({ $this.ForeColor = (Cl $Pal.Dim) })
        $dl.Add_Click({ Remove-Qcmd ([string]$this.Tag); $script:App.qcmdHash = (Get-QcmdHash (Get-QcmdData)); RenderQuickAll })
        $row.Controls.Add($dl)

        $script:Ui.rowCtl[$it.id] = @{ row = $row; dot = $go; text = $tx; del = $dl }
        $ry += $rowInner + (S 2)
    }
    $script:Ui.content.ResumeLayout()
    $script:scrollContentH = $ry
    # content 高度必须覆盖全部行，否则滚到底最后一行会被父面板裁掉一截
    $script:Ui.content.Height = [Math]::Max($script:Ui.list.ClientSize.Height, [int]$ry)
    if ($script:scrollOffset -gt ($ry - $script:Ui.list.ClientSize.Height)) {
        $script:scrollOffset = 0
        $script:Ui.content.Top = 0
        Set-ScrollOffset ($ry - $script:Ui.list.ClientSize.Height)
    }
    Update-Scrollbar
}

function Add-QcmdFromInput {
    $raw = [string]$script:txtQNew.Text
    if ([string]::IsNullOrWhiteSpace($raw)) { return }
    $parts = $raw -split '\|', 2
    $label = ''
    $text = $raw.Trim()
    if ($parts.Count -eq 2) {
        $label = $parts[0].Trim()
        $text = $parts[1].Trim()
    } else {
        $first = ($raw -split "`r?`n")[0]
        $label = if ($first.Length -gt 18) { $first.Substring(0, 18) + '…' } else { $first }
    }
    if ([string]::IsNullOrWhiteSpace($text)) { return }
    [void](Add-Qcmd $label $text)
    $script:txtQNew.Text = ''
    $script:App.qcmdHash = Get-QcmdHash (Get-QcmdData)
    RenderQuickAll
    Set-QcmdHint '已收藏，点 ▶ 送进对话栏'
}

function Invoke-Qcmd([string]$key) {
    $it = Use-Qcmd $key
    if ($null -eq $it) { return }
    $script:App.qcmdHash = Get-QcmdHash (Get-QcmdData)
    $state = Send-QcmdToChat ([string]$it.text)
    RenderQuickAll
    switch ($state) {
        'PASTED_UIA'  { Set-QcmdHint '已粘贴到对话栏，回车即发送' }
        'PASTED_KEYS' { Set-QcmdHint '已粘贴到对话栏，回车即发送' }
        'NO_WINDOW'   { Set-QcmdHint '未找到 WorkBuddy 窗口，已复制，请手动 Ctrl+V' }
        'FOCUS_FAILED' { Set-QcmdHint 'WorkBuddy 未置前，已复制，请手动 Ctrl+V' }
        default       { Set-QcmdHint '粘贴失败，已复制，请手动 Ctrl+V' }
    }
}

function Start-QEdit([string]$key) {
    if (-not $script:rowTop.ContainsKey($key)) { return }
    $it = Get-QcmdById $key
    if ($null -eq $it) { return }
    $script:editing = $true
    $script:editId = $key
    $script:txtEdit.Text = [string]$it.text
    Set-EditBoxBounds $key
    $script:txtEdit.Visible = $true
    $script:txtEdit.BringToFront()
    $script:txtEdit.Focus() | Out-Null
    $script:txtEdit.SelectionStart = $script:txtEdit.Text.Length
}

function Finish-QEdit([bool]$commit) {
    if (-not $script:editing -or $script:editLock) { return }
    $script:editLock = $true
    try {
        $id = $script:editId
        $txt = $script:txtEdit.Text
        $script:editing = $false
        $script:editId = ''
        $script:txtEdit.Visible = $false
        if ($commit -and $id -and -not [string]::IsNullOrWhiteSpace($txt)) {
            [void](Update-Qcmd $id '' $txt)
            $script:App.qcmdHash = Get-QcmdHash (Get-QcmdData)
            RenderQuickAll
        }
    } finally { $script:editLock = $false }
}

function Stop-QEdit {
    if ($script:editing -and $script:activeTab -eq 'quick') { Finish-QEdit $true }
}

function Sync-QcmdFromDisk {
    $d = Get-QcmdData
    $h = Get-QcmdHash $d
    if ($h -eq $script:App.qcmdHash) { return }
    $script:App.qcmdHash = $h
    $script:App.qcmdDoc = $d
    if ($script:activeTab -eq 'quick' -and -not $script:editing) { RenderQuickAll }
}

function New-QcmdMenus {
    $m = New-DarkMenu (New-Object System.Windows.Forms.ContextMenuStrip)
    $use = New-MenuItem '送入对话栏'
    $edit = New-MenuItem '编辑指令'
    $rename = New-MenuItem '改标签'
    $del = New-MenuItem '删除'
    [void]$m.Items.Add($use)
    [void]$m.Items.Add($edit)
    [void]$m.Items.Add($rename)
    [void]$m.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))
    [void]$m.Items.Add($del)
    $use.Add_Click({ $id = Get-QcmdMenuId; if ($id) { Invoke-Qcmd $id } })
    $edit.Add_Click({ $id = Get-QcmdMenuId; if ($id) { Start-QEdit $id } })
    $rename.Add_Click({
        $id = Get-QcmdMenuId
        $it = Get-QcmdById $id
        if ($null -eq $it) { return }
        $v = [Microsoft.VisualBasic.Interaction]::InputBox('新标签', '快捷命令', [string]$it.label)
        if (-not [string]::IsNullOrWhiteSpace($v)) {
            [void](Update-Qcmd $id $v '')
            $script:App.qcmdHash = Get-QcmdHash (Get-QcmdData)
            RenderQuickAll
        }
    })
    $del.Add_Click({ $id = Get-QcmdMenuId; if ($id) { [void](Remove-Qcmd $id); $script:App.qcmdHash = Get-QcmdHash (Get-QcmdData); RenderQuickAll } })
    $script:cmsQ = $m
}

function Get-QcmdMenuId {
    $sc = $script:cmsQ.SourceControl
    if ($null -eq $sc -or $null -eq $sc.Tag) { return '' }
    return [string]$sc.Tag
}
