param([string]$Out)
Add-Type -AssemblyName System.Drawing

$size = 1024
# 24 bpp: App-Icons dürfen keinen Alphakanal haben.
$bmp = New-Object System.Drawing.Bitmap($size, $size, [System.Drawing.Imaging.PixelFormat]::Format24bppRgb)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
$g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality

function C($r, $gr, $b) { [System.Drawing.Color]::FromArgb(255, $r, $gr, $b) }

# Hintergrund: dunkles Petrol, oben etwas heller.
$rect = New-Object System.Drawing.Rectangle(0, 0, $size, $size)
$bg = New-Object System.Drawing.Drawing2D.LinearGradientBrush($rect, (C 22 56 60), (C 6 18 22), 90)
$g.FillRectangle($bg, $rect)

# Dezente Höhenlinien wie auf der Karte.
$contour = New-Object System.Drawing.Pen((C 30 70 74), 6)
foreach ($i in 0..5) {
    $y = 140 + $i * 150
    $g.DrawBezier($contour, -50, $y, 300, ($y - 90), 650, ($y + 110), 1100, ($y - 40))
}

# Straße: S-Kurve vom unteren Rand zum Ziel oben rechts.
$p0 = New-Object System.Drawing.PointF(330, 1120)
$p1 = New-Object System.Drawing.PointF(250, 700)
$p2 = New-Object System.Drawing.PointF(790, 690)
$p3 = New-Object System.Drawing.PointF(700, 330)

$shadow = New-Object System.Drawing.Pen((C 4 12 14), 150)
$shadow.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
$shadow.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
$g.DrawBezier($shadow, $p0.X, ($p0.Y + 14), $p1.X, ($p1.Y + 14), $p2.X, ($p2.Y + 14), $p3.X, ($p3.Y + 14))

$road = New-Object System.Drawing.Pen((C 255 176 32), 128)
$road.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
$road.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
$g.DrawBezier($road, $p0, $p1, $p2, $p3)

# Mittellinie.
$dash = New-Object System.Drawing.Pen((C 120 72 0), 16)
$dash.DashPattern = [single[]]@(3.2, 2.6)
$dash.DashCap = [System.Drawing.Drawing2D.DashCap]::Round
$g.DrawBezier($dash, $p0, $p1, $p2, $p3)

# Ziel: weißer Ring mit mintgrünem Kern, wie der Standort in der App.
$cx = 700; $cy = 300
$halo = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 30, 92, 80))
$g.FillEllipse($halo, ($cx - 150), ($cy - 150), 300, 300)
$white = New-Object System.Drawing.SolidBrush((C 255 255 255))
$g.FillEllipse($white, ($cx - 98), ($cy - 98), 196, 196)
$mint = New-Object System.Drawing.SolidBrush((C 77 217 158))
$g.FillEllipse($mint, ($cx - 64), ($cy - 64), 128, 128)

$g.Dispose()
$bmp.Save($Out, [System.Drawing.Imaging.ImageFormat]::Png)
$bmp.Dispose()
Write-Output "ok $Out"
