param(
    [string]$AddonDir = "$PSScriptRoot\..\TimbermawTracker",
    [string]$PreviewOut = "$PSScriptRoot\laurel-preview.png"
)
# Draws the TimbermawTracker ornaments in light grey (they are tinted in game) and saves them
# as 32-bit TGA files for WoW, plus a PNG preview of the window with gold ornaments.
#   Laurel.tga  128x256  left branch of the wreath (mirrored in game for the right side)
#   Sprig.tga   128x64   small ornament for the bottom edge: two sprigs and three berries

Add-Type -AssemblyName System.Drawing

$Outline = [System.Drawing.Color]::FromArgb(255, 60, 60, 60)

function Bez([double]$t, $p) {
    $u = 1 - $t
    $x = $u*$u*$u*$p[0][0] + 3*$u*$u*$t*$p[1][0] + 3*$u*$t*$t*$p[2][0] + $t*$t*$t*$p[3][0]
    $y = $u*$u*$u*$p[0][1] + 3*$u*$u*$t*$p[1][1] + 3*$u*$t*$t*$p[2][1] + $t*$t*$t*$p[3][1]
    $dx = 3*$u*$u*($p[1][0]-$p[0][0]) + 6*$u*$t*($p[2][0]-$p[1][0]) + 3*$t*$t*($p[3][0]-$p[2][0])
    $dy = 3*$u*$u*($p[1][1]-$p[0][1]) + 6*$u*$t*($p[2][1]-$p[1][1]) + 3*$t*$t*($p[3][1]-$p[2][1])
    $deg = [Math]::Atan2($dy, $dx) * 180 / [Math]::PI
    return @($x, $y, $deg)
}

function Leaf($g, [double]$x, [double]$y, [double]$angle, [double]$len) {
    $wd = $len * 0.36
    $path = New-Object System.Drawing.Drawing2D.GraphicsPath
    $path.AddBezier(0, 0, ($len*0.3), (-$wd), ($len*0.75), (-$wd*0.7), $len, 0)
    $path.AddBezier($len, 0, ($len*0.75), ($wd*0.7), ($len*0.3), $wd, 0, 0)
    $g.TranslateTransform($x, $y)
    $g.RotateTransform($angle)
    $brush = New-Object System.Drawing.Drawing2D.LinearGradientBrush(
        (New-Object System.Drawing.PointF(0, (-$wd))), (New-Object System.Drawing.PointF(0, $wd)),
        [System.Drawing.Color]::FromArgb(255, 252, 252, 252), [System.Drawing.Color]::FromArgb(255, 175, 175, 175))
    $g.FillPath($brush, $path)
    $g.DrawPath((New-Object System.Drawing.Pen($Outline, 1.3)), $path)
    $g.DrawLine((New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(200, 110, 110, 110), 1)), 1, 0, ($len*0.85), 0)
    $g.ResetTransform()
}

# A stem along the cubic Bezier $p (base to tip) with $n leaf pairs, shrinking towards the tip.
function Branch($g, $p, [int]$n, [double]$maxLen, [double]$minLen, [double]$stem) {
    $dark = New-Object System.Drawing.Pen($Outline, ($stem + 2))
    $light = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(255, 210, 210, 210), $stem)
    foreach ($pen in @($dark, $light)) {
        $pen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
        $pen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
        $g.DrawBezier($pen, $p[0][0], $p[0][1], $p[1][0], $p[1][1], $p[2][0], $p[2][1], $p[3][0], $p[3][1])
    }
    for ($i = 0; $i -lt $n; $i++) {
        $t = 0.05 + $i * (0.86 / [Math]::Max($n - 1, 1))
        $len = $maxLen - ($maxLen - $minLen) * $t
        $a = Bez $t $p
        Leaf $g $a[0] $a[1] ($a[2] - 38) $len
        $b = Bez ($t + 0.035) $p
        Leaf $g $b[0] $b[1] ($b[2] + 38) $len
    }
    $tip = Bez 1.0 $p
    Leaf $g $tip[0] $tip[1] $tip[2] ($minLen * 1.1)
}

function Berry($g, [double]$x, [double]$y, [double]$r) {
    $brush = New-Object System.Drawing.Drawing2D.LinearGradientBrush(
        (New-Object System.Drawing.PointF(0, ($y - $r))), (New-Object System.Drawing.PointF(0, ($y + $r))),
        [System.Drawing.Color]::FromArgb(255, 255, 255, 255), [System.Drawing.Color]::FromArgb(255, 160, 160, 160))
    $g.FillEllipse($brush, ($x - $r), ($y - $r), (2 * $r), (2 * $r))
    $g.DrawEllipse((New-Object System.Drawing.Pen($Outline, 1.3)), ($x - $r), ($y - $r), (2 * $r), (2 * $r))
}

function NewCanvas([int]$w, [int]$h) {
    $bmp = New-Object System.Drawing.Bitmap($w, $h, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.Clear([System.Drawing.Color]::Transparent)
    return @($bmp, $g)
}

# Uncompressed 32-bit BGRA TGA, bottom-left origin.
function SaveTga($bmp, [string]$path) {
    $w = $bmp.Width; $h = $bmp.Height
    $rect = New-Object System.Drawing.Rectangle(0, 0, $w, $h)
    $data = $bmp.LockBits($rect, [System.Drawing.Imaging.ImageLockMode]::ReadOnly, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $stride = $data.Stride
    $pixels = New-Object byte[] ($stride * $h)
    [System.Runtime.InteropServices.Marshal]::Copy($data.Scan0, $pixels, 0, $pixels.Length)
    $bmp.UnlockBits($data)
    $header = [byte[]](0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0, ($w -band 255), ($w -shr 8), ($h -band 255), ($h -shr 8), 32, 8)
    $out = New-Object System.IO.MemoryStream
    $out.Write($header, 0, 18)
    for ($row = $h - 1; $row -ge 0; $row--) { $out.Write($pixels, $row * $stride, $w * 4) }
    [System.IO.File]::WriteAllBytes($path, $out.ToArray())
}

# Laurel: stem from the bottom right, curving out to the left, tip at the top.
$laurel, $g = NewCanvas 128 256
Branch $g @(@(112, 244), @(30, 236), @(8, 120), @(54, 14)) 10 36 20 2
$g.Dispose()
SaveTga $laurel "$AddonDir\Laurel.tga"

# Sprig: two short branches leaving the center sideways and curling up, berries in the middle.
$sprig, $g = NewCanvas 128 64
$left = @(@(60, 40), @(44, 44), @(26, 42), @(10, 28))
$right = @(@(68, 40), @(84, 44), @(102, 42), @(118, 28))
Branch $g $left 3 17 10 1.5
Branch $g $right 3 17 10 1.5
Berry $g 58 41 4.5
Berry $g 70 41 4.5
Berry $g 64 33 4.5
$g.Dispose()
SaveTga $sprig "$AddonDir\Sprig.tga"

# Preview: a 300x130 window at Exalted with gold ornaments, the standing dial and the sprig.
$pv = New-Object System.Drawing.Bitmap(460, 230)
$pg = [System.Drawing.Graphics]::FromImage($pv)
$pg.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
$pg.Clear([System.Drawing.Color]::FromArgb(255, 40, 40, 40))
$gold = [System.Drawing.Color]::FromArgb(255, 255, 190, 25)
$pg.FillRectangle((New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 20, 12, 0))), 80, 50, 300, 130)
$pg.DrawRectangle((New-Object System.Drawing.Pen($gold, 3)), 80, 50, 300, 130)
$cm = New-Object System.Drawing.Imaging.ColorMatrix
$cm.Matrix00 = 1.0; $cm.Matrix11 = 0.8; $cm.Matrix22 = 0.25; $cm.Matrix33 = 1; $cm.Matrix44 = 1
$ia = New-Object System.Drawing.Imaging.ImageAttributes
$ia.SetColorMatrix($cm)
$px = [System.Drawing.GraphicsUnit]::Pixel
$pg.DrawImage($laurel, (New-Object System.Drawing.Rectangle(38, 78, 56, 112)), 0, 0, 128, 256, $px, $ia)
$flip = $laurel.Clone(); $flip.RotateFlip([System.Drawing.RotateFlipType]::RotateNoneFlipX)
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
