# Shared by the texture scripts: draws the laurel ornaments in light grey, so they can be tinted
# (in game with SetVertexColor, in images with GoldAttributes).

Add-Type -AssemblyName System.Drawing

$Outline = [System.Drawing.Color]::FromArgb(255, 60, 60, 60)

# Point and tangent angle (degrees) at $t on the cubic Bezier $p.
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

# 128x256: left branch of the wreath, stem from the bottom right curving out to the left, tip at the top.
function NewLaurel {
    $bmp, $g = NewCanvas 128 256
    Branch $g @(@(112, 244), @(30, 236), @(8, 120), @(54, 14)) 10 36 20 2
    $g.Dispose()
    return $bmp
}

# 128x64: two short branches leaving the center sideways and curling up, berries in the middle.
function NewSprig {
    $bmp, $g = NewCanvas 128 64
    Branch $g @(@(60, 40), @(44, 44), @(26, 42), @(10, 28)) 3 17 10 1.5
    Branch $g @(@(68, 40), @(84, 44), @(102, 42), @(118, 28)) 3 17 10 1.5
    Berry $g 58 41 4.5
    Berry $g 70 41 4.5
    Berry $g 64 33 4.5
    $g.Dispose()
    return $bmp
}

function Mirror($bmp) {
    $flip = $bmp.Clone()
    $flip.RotateFlip([System.Drawing.RotateFlipType]::RotateNoneFlipX)
    return $flip
}

# Image attributes that tint the light grey ornaments gold.
function GoldAttributes {
    $cm = New-Object System.Drawing.Imaging.ColorMatrix
    $cm.Matrix00 = 1.0; $cm.Matrix11 = 0.8; $cm.Matrix22 = 0.25; $cm.Matrix33 = 1; $cm.Matrix44 = 1
    $ia = New-Object System.Drawing.Imaging.ImageAttributes
    $ia.SetColorMatrix($cm)
    return $ia
}
