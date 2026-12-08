# Window chrome shares the existing DPI scale and palette.
function New-ChromePath([float]$x, [float]$y, [float]$width, [float]$height, [float]$radius) {
    $path = New-Object System.Drawing.Drawing2D.GraphicsPath
    $diameter = $radius * 2
    $path.AddArc($x, $y, $diameter, $diameter, 180, 90)
    $path.AddArc(($x + $width - $diameter), $y, $diameter, $diameter, 270, 90)
    $path.AddArc(($x + $width - $diameter), ($y + $height - $diameter), $diameter, $diameter, 0, 90)
    $path.AddArc($x, ($y + $height - $diameter), $diameter, $diameter, 90, 90)
    $path.CloseFigure()
    return $path
}

function Paint-Signal($graphics) {
    $saved = $graphics.Save()
    $graphics.SmoothingMode = 'AntiAlias'
    $scale = [float]($script:DpiScale * $script:Zoom)
    $graphics.ScaleTransform($scale, $scale)
    $case = New-ChromePath 38 18 118 37 8
    $brush = New-Object System.Drawing.SolidBrush (Cl $Pal.Bg3)
    $pen = New-Object System.Drawing.Pen (Cl $Pal.RailEdge), 1
    try {
        $graphics.FillPath($brush, $case)
        $graphics.DrawPath($pen, $case)
        foreach ($lampX in @(57, 94, 131)) {
            $graphics.DrawLine($pen, [float]$lampX, 7.0, [float]$lampX, 18.0)
        }
        $topRail = New-Object System.Drawing.Drawing2D.GraphicsPath
        try {
            $topRail.AddLine(158.0, 6.0, 20.0, 6.0)
            $topRail.AddBezier(20.0, 6.0, 7.0, 6.0, 7.0, 6.0, 7.0, 20.0)
            $topRail.AddLine(7.0, 20.0, 7.0, 70.0)
            $pen.Width = 5; $pen.Color = Cl $Pal.Rail
            $pen.StartCap = 'Round'
            $graphics.DrawPath($pen, $topRail)
            $pen.Width = 0.8; $pen.Color = Cl $Pal.RailEdge
            $graphics.DrawPath($pen, $topRail)
        } finally { $topRail.Dispose() }
        $lampColors = @('#35503B', '#554B2D', '#583730')
        $bright = @('#40BF59', '#DFC044', '#E36D53')
        $core = @('#A4F1AE', '#FFF0A5', '#FFC0A0')
        $activeLamp = if ($script:skinLv -ge 3) { 2 } elseif ($script:skinLv -eq 2) { 1 } else { 0 }
        for ($lampIndex = 0; $lampIndex -lt 3; $lampIndex++) {
            $lampX = 57 + 37 * $lampIndex
            $brush.Color = Cl $Pal.Bg
            $graphics.FillEllipse($brush, [float]($lampX-13), 23.0, 26.0, 26.0)
            $graphics.DrawEllipse($pen, [float]($lampX-13), 23.0, 26.0, 26.0)
            $brush.Color = Cl $(if ($lampIndex -eq $activeLamp) { $bright[$lampIndex] } else { $lampColors[$lampIndex] })
            $graphics.FillEllipse($brush, [float]($lampX-10), 26.0, 20.0, 20.0)
            if ($lampIndex -eq $activeLamp) {
                $brush.Color = Cl $core[$lampIndex]
                $graphics.FillEllipse($brush, [float]($lampX-5), 31.0, 10.0, 10.0)
            }
        }
    } finally {
        $case.Dispose(); $brush.Dispose(); $pen.Dispose()
        $graphics.Restore($saved)
    }
}

function Paint-Rail($graphics) {
    $saved = $graphics.Save()
    $graphics.SmoothingMode = 'AntiAlias'
    $scale = [float]($script:DpiScale * $script:Zoom)
    $graphics.ScaleTransform($scale, $scale)
    $height = [float]($script:railPanel.Height / $scale)
    $path = New-Object System.Drawing.Drawing2D.GraphicsPath
    $pen = New-Object System.Drawing.Pen (Cl $Pal.Rail), 5
    $pen.StartCap = 'Round'; $pen.EndCap = 'Round'
    try {
        $path.AddLine(7.0, 0.0, 7.0, ($height-17))
        $path.AddBezier(7.0, ($height-17), 7.0, ($height-6), 7.0, ($height-6), 20.0, ($height-6))
        $path.AddLine(20.0, ($height-6), 27.0, ($height-6))
        $graphics.DrawPath($pen, $path)
        $pen.Color = Cl $Pal.RailEdge
        $pen.Width = 0.8
        $graphics.DrawPath($pen, $path)
    } finally {
        $path.Dispose(); $pen.Dispose(); $graphics.Restore($saved)
    }
}

function Toggle-WindowSize {
    if ($script:collapsed) { Set-Collapsed $false }
    if ($form.WindowState -eq 'Maximized') {
        $form.WindowState = 'Normal'
    } else {
        $boundsProperty = $form.GetType().GetProperty('MaximizedBounds', [Reflection.BindingFlags]'Instance,NonPublic')
        $boundsProperty.SetValue($form, [System.Windows.Forms.Screen]::FromControl($form).WorkingArea, $null)
        $form.WindowState = 'Maximized'
    }
}
