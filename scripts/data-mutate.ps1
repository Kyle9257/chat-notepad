# data-mutate.ps1 -- data mutation for the plan list.
# Pure logic: reads and writes $script:App.doc, saves via storage.ps1,
# then asks the render layer for an incremental refresh.

# ---------------- 数据变更入口 ----------------
function Set-StatusById([string]$id, [string]$st) {
    $d = Get-NotepadData
    $affected = @()
    if ($st -eq 'doing') {
        foreach ($s in $d.steps) {
            if ($s.status -eq 'doing' -and $s.id -ne $id) { $s.status = 'todo'; $affected += [string]$s.id }
        }
    }
    foreach ($s in $d.steps) {
        if ($s.id -eq $id) { $s.status = $st; $affected += [string]$s.id }
    }
    Save-NotepadData $d
    $script:App.doc = $d
    RenderRow $affected
    if ($st -eq 'done') { Start-DoneFx $id }
}

function Add-Step([string]$text) {
    if ([string]::IsNullOrWhiteSpace($text)) { return }
    $d = Get-NotepadData
    $hasDoing = @($d.steps | Where-Object { $_.status -eq 'doing' }).Count -gt 0
    $st = if ($hasDoing) { 'todo' } else { 'doing' }
    $sid = [guid]::NewGuid().ToString('N').Substring(0, 6)
    $d.steps = @($d.steps) + @([pscustomobject]@{ id = $sid; text = $text.Trim(); status = $st; parent = ''; level = 1 })
    Save-NotepadData $d
    $script:App.doc = $d
    RenderAll
    Scroll-ToBottom
}

# 一级块 = 该项 + 紧跟其后的所有子项；二级块只含自己，同级约束靠 parent 比对。
function Get-BlockRange($arr, [int]$index) {
    $item = $arr[$index]
    $parent = [string]$item.parent
    $start = $index
    $end = $index
    if ([string]::IsNullOrWhiteSpace($parent)) {
        while (($end + 1) -lt $arr.Count -and [string]$arr[$end + 1].parent -eq $item.id) { $end++ }
    }
    return @{ start = $start; end = $end; parent = $parent; count = ($end - $start + 1) }
}

function Move-Step([string]$id, [int]$toIdx) {
    $d = Get-NotepadData
    $arr = @($d.steps)
    $from = -1
    for ($i = 0; $i -lt $arr.Count; $i++) { if ($arr[$i].id -eq $id) { $from = $i; break } }
    if ($from -lt 0 -or $toIdx -lt 0 -or $toIdx -ge $arr.Count) { return }
    $src = Get-BlockRange $arr $from
    $dst = Get-BlockRange $arr $toIdx
    # 只允许同级内排序：一级不能拖进子项，子项也不能拖到别的父项下
    if ($src.parent -ne $dst.parent) { return }
    if ($toIdx -ge $src.start -and $toIdx -le $src.end) { return }

    $block = @()
    for ($i = $src.start; $i -le $src.end; $i++) { $block += $arr[$i] }
    $out = New-Object System.Collections.ArrayList
    for ($i = 0; $i -lt $arr.Count; $i++) {
        if ($i -ge $src.start -and $i -le $src.end) { continue }
        [void]$out.Add($arr[$i])
    }
    $origInsert = if ($dst.start -gt $src.end) { $dst.end + 1 } else { $dst.start }
    $insertAt = if ($origInsert -gt $src.end) { $origInsert - $block.Count } else { $origInsert }
    if ($insertAt -lt 0) { $insertAt = 0 }
    if ($insertAt -gt $out.Count) { $insertAt = $out.Count }
    foreach ($it in $block) { $out.Insert($insertAt, $it); $insertAt++ }

    $d.steps = @($out.ToArray())
    Save-NotepadData $d
    $script:App.doc = $d
    RenderAll
}

function Remove-Step([string]$id) {
    $d = Get-NotepadData
    $target = @($d.steps | Where-Object { $_.id -eq $id })
    if ($target.Count -eq 0) { return }
    $drop = @($id)
    if ([string]::IsNullOrWhiteSpace([string]$target[0].parent)) {
        $drop += @($d.steps | Where-Object { [string]$_.parent -eq $id } | ForEach-Object { [string]$_.id })
    }
    $d.steps = @($d.steps | Where-Object { $drop -notcontains $_.id })
    Save-NotepadData $d
    $script:App.doc = $d
    RenderAll
}

function Clear-Done {
    $d = Get-NotepadData
    $removedParents = @()
    foreach ($s in $d.steps) {
        if ([string]::IsNullOrWhiteSpace([string]$s.parent) -and $s.status -eq 'done') { $removedParents += [string]$s.id }
    }
    $keep = @()
    foreach ($s in $d.steps) {
        if ($s.status -eq 'done') { continue }
        if (-not [string]::IsNullOrWhiteSpace([string]$s.parent) -and $removedParents -contains [string]$s.parent) { continue }
        $keep += $s
    }
    $d.steps = $keep
    Save-NotepadData $d
    $script:App.doc = $d
    RenderAll
}

function Reset-All {
    $r = [System.Windows.Forms.MessageBox]::Show('清空全部待办和速记？' + "`n" + '（目标也一并清除）', '确认', 'YesNo', 'Question')
    if ($r -eq 'Yes') {
        $d = New-EmptyData
        Save-NotepadData $d
        $script:App.doc = $d
        RenderAll
    }
}

function Copy-All {
    $d = $script:App.doc
    $lines = @()
    if ($d.goal) { $lines += "目标：$($d.goal)"; $lines += '' }
    $all = @($d.steps)
    $top = @($all | Where-Object { [string]::IsNullOrWhiteSpace([string]$_.parent) })
    $i = 1
    foreach ($s in $top) {
        $m = switch ($s.status) { 'done' { '[x]' } 'doing' { '[>]' } default { '[ ]' } }
        $lines += "$m $i. $($s.text)"
        $children = @($all | Where-Object { [string]$_.parent -eq $s.id })
        $j = 1
        foreach ($c in $children) {
            $cm = switch ($c.status) { 'done' { '[x]' } 'doing' { '[>]' } default { '[ ]' } }
            $lines += "    $cm $j- $($c.text)"
            $j++
        }
        $i++
    }
    if ($d.notes -and $d.notes.Trim()) { $lines += ''; $lines += '备注：'; $lines += $d.notes.Trim() }
    $t = if ($lines.Count -gt 0) { $lines -join "`r`n" } else { '（空）' }
    try { [System.Windows.Forms.Clipboard]::SetText($t) } catch { }
}

