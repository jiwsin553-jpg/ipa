Add-Type -AssemblyName System.Drawing

$size = 1024
$bmp = New-Object System.Drawing.Bitmap($size, $size)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
$g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
$g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
$g.CompositingQuality = [System.Drawing.Drawing2D.CompositingQuality]::HighQuality

# ---------------------------------------------------------------- background
$bgRect = New-Object System.Drawing.Rectangle(0, 0, $size, $size)
$bgBrush = New-Object System.Drawing.Drawing2D.LinearGradientBrush(
    $bgRect,
    [System.Drawing.Color]::FromArgb(255, 13, 27, 45),
    [System.Drawing.Color]::FromArgb(255, 3, 6, 11),
    55.0)
$g.FillRectangle($bgBrush, $bgRect)

function Add-Glow($g, $x, $y, $w, $h, $color, $alpha) {
    $path = New-Object System.Drawing.Drawing2D.GraphicsPath
    $path.AddEllipse($x, $y, $w, $h)
    $brush = New-Object System.Drawing.Drawing2D.PathGradientBrush($path)
    $brush.CenterColor = [System.Drawing.Color]::FromArgb($alpha, $color.R, $color.G, $color.B)
    $brush.SurroundColors = @([System.Drawing.Color]::FromArgb(0, $color.R, $color.G, $color.B))
    $g.FillPath($brush, $path)
    $brush.Dispose()
    $path.Dispose()
}

Add-Glow $g 430 -220 780 780 ([System.Drawing.Color]::FromArgb(0, 120, 255)) 120
Add-Glow $g -260 380 760 760 ([System.Drawing.Color]::FromArgb(0, 224, 255)) 85

# ------------------------------------------------------------------ ripples
for ($i = 0; $i -lt 3; $i++) {
    $r = 300 + ($i * 62)
    $pen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(16 - ($i * 4), 160, 225, 255), 3)
    $g.DrawEllipse($pen, 512 - $r, 566 - $r, $r * 2, $r * 2)
    $pen.Dispose()
}

# ------------------------------------------------------------------- droplet
$drop = New-Object System.Drawing.Drawing2D.GraphicsPath
$drop.StartFigure()
$drop.AddBezier(512, 132, 636, 330, 800, 468, 800, 616)
$drop.AddBezier(800, 616, 800, 786, 670, 892, 512, 892)
$drop.AddBezier(512, 892, 354, 892, 224, 786, 224, 616)
$drop.AddBezier(224, 616, 224, 468, 388, 330, 512, 132)
$drop.CloseFigure()

$dropRect = New-Object System.Drawing.Rectangle(224, 132, 576, 760)
$dropBrush = New-Object System.Drawing.Drawing2D.LinearGradientBrush(
    $dropRect,
    [System.Drawing.Color]::FromArgb(255, 62, 232, 255),
    [System.Drawing.Color]::FromArgb(255, 0, 92, 255),
    90.0)
$g.FillPath($dropBrush, $drop)

# Bottom inner shadow, clipped to the droplet.
$oldClip = $g.Clip
$g.SetClip($drop)
$shadowRect = New-Object System.Drawing.Rectangle(200, 560, 624, 360)
$shadowBrush = New-Object System.Drawing.Drawing2D.LinearGradientBrush(
    $shadowRect,
    [System.Drawing.Color]::FromArgb(0, 0, 0, 0),
    [System.Drawing.Color]::FromArgb(110, 0, 20, 60),
    90.0)
$g.FillRectangle($shadowBrush, $shadowRect)

# Soft specular highlight (layered to avoid a hard edge).
$hl = New-Object System.Drawing.Drawing2D.GraphicsPath
$hl.AddEllipse(324, 296, 136, 210)
$hlBrush = New-Object System.Drawing.Drawing2D.PathGradientBrush($hl)
$hlBrush.CenterColor = [System.Drawing.Color]::FromArgb(95, 255, 255, 255)
$hlBrush.SurroundColors = @([System.Drawing.Color]::FromArgb(0, 255, 255, 255))
$g.FillPath($hlBrush, $hl)

$hl2 = New-Object System.Drawing.Drawing2D.GraphicsPath
$hl2.AddEllipse(356, 330, 70, 110)
$hl2Brush = New-Object System.Drawing.Drawing2D.PathGradientBrush($hl2)
$hl2Brush.CenterColor = [System.Drawing.Color]::FromArgb(120, 255, 255, 255)
$hl2Brush.SurroundColors = @([System.Drawing.Color]::FromArgb(0, 255, 255, 255))
$g.FillPath($hl2Brush, $hl2)
$g.Clip = $oldClip

# Rim light.
$rim = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(95, 255, 255, 255), 5)
$g.DrawPath($rim, $drop)

# ------------------------------------------------------------------ monogram
$font = New-Object System.Drawing.Font("Segoe UI Black", 272, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
$format = New-Object System.Drawing.StringFormat
$format.Alignment = [System.Drawing.StringAlignment]::Center
$format.LineAlignment = [System.Drawing.StringAlignment]::Center

$shadowBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(70, 0, 24, 64))
$g.DrawString("B", $font, $shadowBrush, (New-Object System.Drawing.RectangleF(4, 466, 1024, 420)), $format)

$textBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::White)
$g.DrawString("B", $font, $textBrush, (New-Object System.Drawing.RectangleF(0, 452, 1024, 420)), $format)

# ---------------------------------------------------------------------- save
$out = "E:\Projeto-AguaIOS\BznWater\Resources\Assets.xcassets\AppIcon.appiconset\AppIcon-1024.png"
$bmp.Save($out, [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose()
$bmp.Dispose()
Write-Output "saved $out"
