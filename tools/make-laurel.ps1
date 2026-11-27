param(
    [string]$AddonDir = "$PSScriptRoot\..\TimbermawTracker",
    [string]$PreviewOut = "$PSScriptRoot\laurel-preview.png"
)
# Saves the TimbermawTracker ornaments as 32-bit TGA files for WoW (light grey, tinted in game),
# plus a PNG preview of the window with gold ornaments.
#   Laurel.tga  128x256  left branch of the wreath (mirrored in game for the right side)
#   Sprig.tga   128x64   small ornament for the bottom edge: two sprigs and three berries

. "$PSScriptRoot\Draw.ps1"
. "$PSScriptRoot\Tga.ps1"

$laurel = NewLaurel
$sprig = NewSprig
SaveTga $laurel "$AddonDir\Laurel.tga"
SaveTga $sprig "$AddonDir\Sprig.tga"

# Preview: a 300x130 window at Exalted with gold ornaments, the standing dial and the sprig.
$pv = New-Object System.Drawing.Bitmap(460, 230)
$pg = [System.Drawing.Graphics]::FromImage($pv)
$pg.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
$pg.Clear([System.Drawing.Color]::FromArgb(255, 40, 40, 40))
$gold = [System.Drawing.Color]::FromArgb(255, 255, 190, 25)
$pg.FillRectangle((New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 20, 12, 0))), 80, 50, 300, 130)
$pg.DrawRectangle((New-Object System.Drawing.Pen($gold, 3)), 80, 50, 300, 130)
$ia = GoldAttributes
$px = [System.Drawing.GraphicsUnit]::Pixel
$flip = Mirror $laurel
$pg.DrawImage($laurel, (New-Object System.Drawing.Rectangle(38, 78, 56, 112)), 0, 0, 128, 256, $px, $ia)
$pg.DrawImage($flip, (New-Object System.Drawing.Rectangle(366, 78, 56, 112)), 0, 0, 128, 256, $px, $ia)
$pg.DrawImage($sprig, (New-Object System.Drawing.Rectangle(198, 164, 64, 32)), 0, 0, 128, 64, $px, $ia)
# Dial mock-up: 120x30 plaque centered on the top edge, standing name and a thin bar.
$pg.FillRectangle((New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 30, 18, 0))), 170, 43, 120, 30)
$pg.DrawRectangle((New-Object System.Drawing.Pen($gold, 2)), 170, 43, 120, 30)
$font = New-Object System.Drawing.Font("Arial", 8, [System.Drawing.FontStyle]::Bold)
$sf = New-Object System.Drawing.StringFormat; $sf.Alignment = [System.Drawing.StringAlignment]::Center
$pg.DrawString("Exalted", $font, (New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 255, 128, 0))), (New-Object System.Drawing.RectangleF(170, 46, 120, 14)), $sf)
$pg.FillRectangle((New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 60, 40, 10))), 182, 63, 96, 4)
$pg.FillRectangle((New-Object System.Drawing.SolidBrush($gold)), 182, 63, 60, 4)
$pg.Dispose()
$pv.Save($PreviewOut, [System.Drawing.Imaging.ImageFormat]::Png)

$full = New-Object System.Drawing.Bitmap(384, 256)
$fg = [System.Drawing.Graphics]::FromImage($full)
$fg.Clear([System.Drawing.Color]::FromArgb(255, 40, 40, 40))
$fg.DrawImage($laurel, 0, 0)
$fg.DrawImage($flip, 128, 0)
$fg.DrawImage($sprig, 256, 96)
$fg.Dispose()
$full.Save(($PreviewOut -replace '\.png$', '-full.png'), [System.Drawing.Imaging.ImageFormat]::Png)
"ok"
