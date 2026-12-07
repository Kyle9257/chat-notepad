# 顶部 Tab：规划 / 待办（页1）与快捷命令（页2）。
# list / content / scroll / thumb 两页共用，Tab 切换时重渲染成对应内容。

$script:activeTab = 'plan'

function Set-TabLook {
    if ($null -eq $script:tabPlan -or $script:tabPlan.IsDisposed) { return }
    $isPlan = ($script:activeTab -eq 'plan')
    $a = $script:tabPlan
    $b = $script:tabQuick
    $a.BackColor = if ($isPlan) { Cl $Pal.Bg3 } else { Cl $Pal.Bg2 }
    $b.BackColor = if ($isPlan) { Cl $Pal.Bg2 } else { Cl $Pal.Bg3 }
    $a.ForeColor = if ($isPlan) { Cl $Pal.Fg } else { Cl $Pal.Muted }
    $b.ForeColor = if ($isPlan) { Cl $Pal.Muted } else { Cl $Pal.Fg }
    $script:tabLine.Left = if ($isPlan) { $a.Left } else { $b.Left }
    $script:tabLine.Width = if ($isPlan) { $a.Width } else { $b.Width }
}

function New-TabStrip($owner) {
    $strip = New-Object System.Windows.Forms.Panel
    $strip.BackColor = Cl $Pal.Bg2
    $owner.Controls.Add($strip)

    $a = New-Object System.Windows.Forms.Label
    $a.Text = '规划 / 待办'
    $a.TextAlign = 'MiddleCenter'
    $a.Font = $script:fSmall
    $a.Cursor = 'Hand'
    $a.Tag = 'plan'
    $a.Add_Click({ Set-ActiveTab 'plan' })
    $strip.Controls.Add($a)

    $b = New-Object System.Windows.Forms.Label
    $b.Text = '快捷命令'
    $b.TextAlign = 'MiddleCenter'
    $b.Font = $script:fSmall
    $b.Cursor = 'Hand'
    $b.Tag = 'quick'
    $b.Add_Click({ Set-ActiveTab 'quick' })
    $strip.Controls.Add($b)

    $line = New-Object System.Windows.Forms.Panel
    $line.BackColor = Cl $Pal.Accent
    $strip.Controls.Add($line)

    $script:tabStrip = $strip
    $script:tabPlan = $a
    $script:tabQuick = $b
    $script:tabLine = $line
    return $strip
}

function Set-ActiveTab([string]$tab) {
    if ($tab -ne 'quick') { $tab = 'plan' }
    if ($script:activeTab -eq $tab) { Set-TabLook; return }
    Stop-ActiveEdit
    $script:activeTab = $tab
    Set-TabLook
    Set-PageVisible ($tab -eq 'plan')
    Apply-Layout
    Set-ScrollOffset 0
    RenderAll
    if (-not $script:collapsed) { $txtNew.Focus() | Out-Null }
}

function Stop-ActiveEdit {
    if ($script:activeTab -eq 'quick') { Stop-QEdit; return }
    Stop-Edit
}
