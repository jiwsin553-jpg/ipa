Add-Type -AssemblyName System.Drawing

$size = 1024
$bmp = New-Object System.Drawing.Bitmap($size, $size)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
$g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
$g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality

# Background: deep navy
$bgRect = New-Object System.Drawing.Rectangle(0, 0, $size, $size)
$bgBrush = New-Object System.Drawing.Drawing2D.LinearGradientBrush($bgRect, [System.Drawing.Color]::FromArgb(255, 10, 17, 28), [System.Drawing.Color]::FromArgb(255, 4, 7, 11), 45.0)
$g.FillRectangle($bgBrush, $bgRect)

# Ambient glow behind the drop
$glowPath = New-Object System.Drawing.Drawing2D.GraphicsPath
$glowPath.AddEllipse(180, 200, 700, 700)
$glowBrush = New-Object System.Drawing.Drawing2D.PathGradientBrush($glowPath)
$glowBrush.CenterColor = [System.Drawing.Color]::FromArgb(90, 0, 140, 255)
$glowBrush.SurroundColors = @([System.Drawing.Color]::FromArgb(0, 0, 140, 255))
$g.FillPath($glowBrush, $glowPath)

# Droplet silhouette
$drop = New-Object System.Drawing.Drawing2D.GraphicsPath
$drop.StartFigure()
$drop.AddBezier(512, 130, 620, 300, 802, 430, 802, 604)
$drop.AddBezier(802, 604, 802, 780, 668, 900, 512, 900)
$drop.AddBezier(512, 900, 356, 900, 222, 780, 222, 604)
$drop.AddBezier(222, 604, 222, 430, 404, 300, 512, 130)
$drop.CloseFigure()

$dropRect = New-Object System.Drawing.Rectangle(222, 130, 580, 770)
$dropBrush = New-Object System.Drawing.Drawing2D.LinearGradientBrush($dropRect, [System.Drawing.Color]::FromArgb(255, 0, 132, 255), [System.Drawing.Color]::FromArgb(255, 0, 224, 255), 60.0)
$g.FillPath($dropBrush, $drop)

# Subtle rim light on the droplet
$rim = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(70, 255, 255, 255), 6)
$g.DrawPath($rim, $drop)

# Letter B carved out of the drop (negative space)
$font = New-Object System.Drawing.Font("Segoe UI Black", 330, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
$format = New-Object System.Drawing.StringFormat
$format.Alignment = [System.Drawing.StringAlignment]::Center
$format.LineAlignment = [System.Drawing.StringAlignment]::Center
$textBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 8, 14, 22))
$textRect = New-Object System.Drawing.RectangleF(0, 290, 1024, 470)
$g.DrawString("B", $font, $textBrush, $textRect, $format)

# Fine specular highlight top-left
$hl = New-Object System.Drawing.Drawing2D.GraphicsPath
$hl.AddEllipse(300, 300, 150, 210)
$hlBrush = New-Object System.Drawing.Drawing2D.PathGradientBrush($hl)
$hlBrush.CenterColor = [System.Drawing.Color]::FromArgb(55, 255, 255, 255)
$hlBrush.SurroundColors = @([System.Drawing.Color]::FromArgb(0, 255, 255, 255))
$g.FillPath($hlBrush, $hl)

$out = "E:\Projeto-AguaIOS\BznWater\Resources\Assets.xcassets\AppIcon.appiconset\AppIcon-1024.png"
$bmp.Save($out, [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose()
$bmp.Dispose()
Write-Output "saved $out"
