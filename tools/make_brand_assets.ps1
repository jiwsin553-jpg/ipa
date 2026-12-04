# Regenerates the brand asset catalog entries from the three master PNGs.
# Requires Windows PowerShell + System.Drawing (no external tools).
# The masters live in Design/Brand (kept in the repository for reproducibility).
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing

$root = Split-Path -Parent $PSScriptRoot
$brandDir = Join-Path $root "Design\Brand"
$assets = Join-Path $root "BznWater\Resources\Assets.xcassets"

if (-not (Test-Path $brandDir)) {
    throw "Missing $brandDir. Keep the three master PNGs in Design/Brand."
}

$masters = @{
    "transparente" = Join-Path $brandDir "bzn_water_transparente.png"
    "branco"       = Join-Path $brandDir "bzn_water_branco.png"
    "marinho"      = Join-Path $brandDir "bzn_water_azul_marinho.png"
}

foreach ($key in $masters.Keys) {
    if (-not (Test-Path $masters[$key])) { throw "Missing master: $($masters[$key])" }
}

function Get-ContentBounds {
    param([System.Drawing.Bitmap]$Bitmap, [string]$Mode)
    $minX = $Bitmap.Width; $minY = $Bitmap.Height; $maxX = -1; $maxY = -1
    for ($y = 0; $y -lt $Bitmap.Height; $y += 2) {
        for ($x = 0; $x -lt $Bitmap.Width; $x += 2) {
            $c = $Bitmap.GetPixel($x, $y)
            if ($Mode -eq "alpha") {
                $has = $c.A -gt 8
            } else {
                $has = -not ($c.R -gt 245 -and $c.G -gt 245 -and $c.B -gt 245)
            }
            if ($has) {
                if ($x -lt $minX) { $minX = $x }
                if ($x -gt $maxX) { $maxX = $x }
                if ($y -lt $minY) { $minY = $y }
                if ($y -gt $maxY) { $maxY = $y }
            }
        }
    }
    if ($maxX -lt 0) { return $null }
    return @{ X = $minX; Y = $minY; W = ($maxX - $minX + 1); H = ($maxY - $minY + 1) }
}

function New-SquareMark {
    param(
        [string]$SourcePath,
        [string]$Mode,
        [string]$OutputPath,
        [int]$Size
    )
    $img = [System.Drawing.Image]::FromFile($SourcePath)
    try {
        $bmp = [System.Drawing.Bitmap]::new($img)
        try {
            $b = Get-ContentBounds -Bitmap $bmp -Mode $Mode
            if ($null -eq $b) { throw "No content found in $SourcePath" }

            # Crop the original padding and rebuild a square canvas with an 8%
            # optical margin, so the mark is crisp at every @1x/@2x/@3x size.
            $margin = [int]([Math]::Max($b.W, $b.H) * 0.08)
            $square = [Math]::Max($b.W, $b.H) + ($margin * 2)
            $canvas = [System.Drawing.Bitmap]::new($square, $square, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
            try {
                $g = [System.Drawing.Graphics]::FromImage($canvas)
                try {
                    $g.CompositingMode = [System.Drawing.Drawing2D.CompositingMode]::SourceCopy
                    if ($Mode -eq "alpha") {
                        $g.Clear([System.Drawing.Color]::Transparent)
                    } else {
                        $g.Clear([System.Drawing.Color]::White)
                    }
                    $g.CompositingMode = [System.Drawing.Drawing2D.CompositingMode]::SourceOver
                    $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
                    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
                    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality

                    $destX = $margin + [int](($square - $margin * 2 - $b.W) / 2)
                    $destY = $margin + [int](($square - $margin * 2 - $b.H) / 2)
                    $dest = [System.Drawing.Rectangle]::new($destX, $destY, $b.W, $b.H)
                    $src = [System.Drawing.Rectangle]::new($b.X, $b.Y, $b.W, $b.H)
                    $g.DrawImage($bmp, $dest, $src, [System.Drawing.GraphicsUnit]::Pixel)
                } finally { $g.Dispose() }

                $out = [System.Drawing.Bitmap]::new($Size, $Size, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
                try {
                    $g2 = [System.Drawing.Graphics]::FromImage($out)
                    try {
                        if ($Mode -eq "alpha") {
                            $g2.Clear([System.Drawing.Color]::Transparent)
                        } else {
                            $g2.Clear([System.Drawing.Color]::White)
                        }
                        $g2.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
                        $g2.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
                        $g2.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
                        $g2.DrawImage($canvas, 0, 0, $Size, $Size)
                    } finally { $g2.Dispose() }
                    $out.Save($OutputPath, [System.Drawing.Imaging.ImageFormat]::Png)
                } finally { $out.Dispose() }
            } finally { $canvas.Dispose() }
        } finally { $bmp.Dispose() }
    } finally { $img.Dispose() }
}

function Write-ImageSet {
    param([string]$Folder, [string]$BaseName, [int[]]$Sizes)
    $scaleNames = @("", "@2x", "@3x")
    $entries = @()
    for ($i = 0; $i -lt $Sizes.Count; $i++) {
        $fname = "$BaseName$($scaleNames[$i]).png"
        $entries += "    {`n      `"filename`" : `"$fname`",`n      `"idiom`" : `"universal`",`n      `"scale`" : `"$($i + 1)x`"`n    }"
    }
    $json = "{`n  `"images`" : [`n" + ($entries -join ",`n") + "`n  ],`n  `"info`" : {`n    `"author`" : `"xcode`",`n    `"version`" : 1`n  }`n}`n"
    $path = Join-Path $Folder "Contents.json"
    [System.IO.File]::WriteAllText($path, $json, [System.Text.UTF8Encoding]::new($false))
}

function Write-UTF8 {
    param([string]$Path, [string]$Text)
    [System.IO.File]::WriteAllText($Path, $Text, [System.Text.UTF8Encoding]::new($false))
}

# BrandLogo (transparent) — dark surfaces, onboarding and the adaptive mark.
$logoDir = Join-Path $assets "BrandLogo.imageset"
New-Item -ItemType Directory -Force -Path $logoDir | Out-Null
New-SquareMark -SourcePath $masters["transparente"] -Mode "alpha" -OutputPath (Join-Path $logoDir "BrandLogo.png") -Size 256
New-SquareMark -SourcePath $masters["transparente"] -Mode "alpha" -OutputPath (Join-Path $logoDir "BrandLogo@2x.png") -Size 512
New-SquareMark -SourcePath $masters["transparente"] -Mode "alpha" -OutputPath (Join-Path $logoDir "BrandLogo@3x.png") -Size 768
Write-ImageSet -Folder $logoDir -BaseName "BrandLogo" -Sizes @(256, 512, 768)

# BrandLogoLight (white master) — only on genuinely white surfaces in light mode.
$lightDir = Join-Path $assets "BrandLogoLight.imageset"
New-Item -ItemType Directory -Force -Path $lightDir | Out-Null
New-SquareMark -SourcePath $masters["branco"] -Mode "white" -OutputPath (Join-Path $lightDir "BrandLogoLight.png") -Size 256
New-SquareMark -SourcePath $masters["branco"] -Mode "white" -OutputPath (Join-Path $lightDir "BrandLogoLight@2x.png") -Size 512
New-SquareMark -SourcePath $masters["branco"] -Mode "white" -OutputPath (Join-Path $lightDir "BrandLogoLight@3x.png") -Size 768
Write-ImageSet -Folder $lightDir -BaseName "BrandLogoLight" -Sizes @(256, 512, 768)

# LaunchLogo (transparent, 120 pt) — used by UILaunchScreen.
$launchDir = Join-Path $assets "LaunchLogo.imageset"
New-Item -ItemType Directory -Force -Path $launchDir | Out-Null
New-SquareMark -SourcePath $masters["transparente"] -Mode "alpha" -OutputPath (Join-Path $launchDir "LaunchLogo.png") -Size 120
New-SquareMark -SourcePath $masters["transparente"] -Mode "alpha" -OutputPath (Join-Path $launchDir "LaunchLogo@2x.png") -Size 240
New-SquareMark -SourcePath $masters["transparente"] -Mode "alpha" -OutputPath (Join-Path $launchDir "LaunchLogo@3x.png") -Size 360
Write-ImageSet -Folder $launchDir -BaseName "LaunchLogo" -Sizes @(120, 240, 360)

# App icon: the official navy master, already 1024x1024 and completely opaque.
# iOS 16+ accepts a single 1024 asset; the system derives the other sizes.
$iconDir = Join-Path $assets "AppIcon.appiconset"
New-Item -ItemType Directory -Force -Path $iconDir | Out-Null
Copy-Item -Force $masters["marinho"] (Join-Path $iconDir "AppIcon-1024.png")
Remove-Item -Force (Join-Path $iconDir "AppIcon-1024-dark.png") -ErrorAction SilentlyContinue
Remove-Item -Force (Join-Path $iconDir "AppIcon-1024-tinted.png") -ErrorAction SilentlyContinue
$iconJSON = @"
{
  "images" : [
    {
      "filename" : "AppIcon-1024.png",
      "idiom" : "universal",
      "platform" : "ios",
      "size" : "1024x1024"
    }
  ],
  "info" : {
    "author" : "xcode",
    "version" : 1
  }
}
"@
Write-UTF8 (Join-Path $iconDir "Contents.json") $iconJSON

# Launch background: light #F1F5FA, dark #071525.
$launchBgDir = Join-Path $assets "LaunchBackground.colorset"
New-Item -ItemType Directory -Force -Path $launchBgDir | Out-Null
$launchBgJSON = @"
{
  "colors" : [
    {
      "color" : {
        "color-space" : "srgb",
        "components" : {
          "alpha" : "1.000",
          "blue" : "0.980",
          "green" : "0.961",
          "red" : "0.945"
        }
      },
      "idiom" : "universal"
    },
    {
      "appearances" : [
        {
          "appearance" : "luminosity",
          "value" : "dark"
        }
      ],
      "color" : {
        "color-space" : "srgb",
        "components" : {
          "alpha" : "1.000",
          "blue" : "0.145",
          "green" : "0.082",
          "red" : "0.027"
        }
      },
      "idiom" : "universal"
    }
  ],
  "info" : {
    "author" : "xcode",
    "version" : 1
  }
}
"@
Write-UTF8 (Join-Path $launchBgDir "Contents.json") $launchBgJSON

Write-Host "Brand assets generated in $assets"
