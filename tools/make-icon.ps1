param(
    [string]$Source = "$PSScriptRoot\icon-source.jpg",
    [string]$TgaOut = "$PSScriptRoot\..\TimbermawTracker\Icon.tga",
    [string]$PreviewOut = "$PSScriptRoot\icon-preview.png",
    [int]$Size = 64
)
# Builds the icon shown in the in-game AddOn list (## IconTexture in the .toc): a square crop of
# the source picture, centered horizontally and taken from the top (where the head is), resized.

. "$PSScriptRoot\Tga.ps1"

$src = [System.Drawing.Image]::FromFile((Resolve-Path $Source))
$side = [int]([Math]::Min($src.Width, $src.Height) * 0.9)
$crop = New-Object System.Drawing.Rectangle([int](($src.Width - $side) / 2), 0, $side, $side)

$icon = New-Object System.Drawing.Bitmap($Size, $Size, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$g = [System.Drawing.Graphics]::FromImage($icon)
$g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
$g.DrawImage($src, (New-Object System.Drawing.Rectangle(0, 0, $Size, $Size)), $crop, [System.Drawing.GraphicsUnit]::Pixel)
$g.Dispose()
$src.Dispose()
SaveTga $icon $TgaOut

# Preview: the icon at its real size and enlarged 4x.
$pv = New-Object System.Drawing.Bitmap(($Size * 5 + 30), ($Size * 4 + 20))
$pg = [System.Drawing.Graphics]::FromImage($pv)
$pg.Clear([System.Drawing.Color]::FromArgb(255, 40, 40, 40))
$pg.DrawImage($icon, 10, 10, $Size, $Size)
$pg.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::NearestNeighbor
$pg.DrawImage($icon, ($Size + 20), 10, ($Size * 4), ($Size * 4))
$pg.Dispose()
$pv.Save($PreviewOut, [System.Drawing.Imaging.ImageFormat]::Png)
"Built $TgaOut"
