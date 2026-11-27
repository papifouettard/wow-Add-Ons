param([string]$Out = "$PSScriptRoot\..\dist\curseforge-logo.png")
# Draws the CurseForge project logo (512x512 PNG): a Timbermaw furbolg head with blue headdress
# feathers, inside a gold laurel wreath on a dark forest-green medallion. Original artwork, no
# game asset.

. "$PSScriptRoot\Draw.ps1"

function Color([int]$r, [int]$g, [int]$b, [int]$a = 255) { [System.Drawing.Color]::FromArgb($a, $r, $g, $b) }
function Brush($c) { New-Object System.Drawing.SolidBrush($c) }
function Pen($c, [double]$w) {
    $p = New-Object System.Drawing.Pen($c, $w)
    $p.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
    $p.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
    return $p
}
function VGradient([double]$top, [double]$bottom, $from, $to) {
    New-Object System.Drawing.Drawing2D.LinearGradientBrush(
        (New-Object System.Drawing.PointF(0, $top)), (New-Object System.Drawing.PointF(0, $bottom)), $from, $to)
}
function Points($xy) {
    $pts = for ($i = 0; $i -lt $xy.Count; $i += 2) { New-Object System.Drawing.PointF($xy[$i], $xy[$i + 1]) }
    return [System.Drawing.PointF[]]$pts
}
function MirrorX($xy) {
    for ($i = 0; $i -lt $xy.Count; $i++) { if ($i % 2 -eq 0) { $S - $xy[$i] } else { $xy[$i] } }
}

# Blue feather centered on ($cx, $cy), tip towards $angle (degrees), quill towards the other side.
function Feather($g, [double]$cx, [double]$cy, [double]$angle, [double]$len, [double]$wd) {
    $g.TranslateTransform($cx, $cy)
    $g.RotateTransform($angle)
    $vane = New-Object System.Drawing.Drawing2D.GraphicsPath
    $vane.AddBezier((-$len / 2), 0, (-$len / 4), (-$wd), ($len / 3), (-$wd * 0.8), ($len / 2), 0)
    $vane.AddBezier(($len / 2), 0, ($len / 3), ($wd * 0.7), (-$len / 4), ($wd * 0.9), (-$len / 2), 0)
    $g.FillPath((VGradient (-$wd) $wd (Color 110 190 240) (Color 25 70 150)), $vane)
    $g.SetClip($vane)
    $barb = New-Object System.Drawing.Pen((Color 10 35 80 140), 1.5)
    for ($x = (-$len / 2 + 10); $x -lt ($len / 2); $x += 9) {
        $g.DrawLine($barb, $x, 0, ($x + $wd * 0.45), (-$wd))
        $g.DrawLine($barb, $x, 0, ($x + $wd * 0.45), $wd)
    }
    $g.ResetClip()
    $g.DrawPath((New-Object System.Drawing.Pen((Color 10 30 70), 2)), $vane)
    $g.DrawLine((Pen (Color 235 235 225) 3), (-$len / 2 - $len * 0.12), 0, ($len / 2 - 5), 0)
    $g.ResetTransform()
}

$S = 512
$logo, $g = NewCanvas $S $S
$g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic

# Medallion: radial gradient from forest green to near black, thin gold ring.
$disc = New-Object System.Drawing.Drawing2D.GraphicsPath
$disc.AddEllipse(8, 8, ($S - 16), ($S - 16))
$bg = New-Object System.Drawing.Drawing2D.PathGradientBrush($disc)
$bg.CenterColor = Color 34 72 46
$bg.SurroundColors = [System.Drawing.Color[]]@((Color 8 20 12))
$g.FillPath($bg, $disc)
$g.DrawEllipse((New-Object System.Drawing.Pen((Color 214 160 40), 6)), 11, 11, ($S - 22), ($S - 22))
$g.DrawEllipse((New-Object System.Drawing.Pen((Color 255 220 120 160), 1.5)), 22, 22, ($S - 44), ($S - 44))

# Headdress feathers, two on each side, behind the head.
Feather $g 130 170 -150 150 32
Feather $g 122 218 -172 120 26
Feather $g ($S - 130) 170 -30 150 32
Feather $g ($S - 122) 218 -8 120 26

$furDark = Color 60 38 22
$outline = New-Object System.Drawing.Pen($furDark, 3)

# Ears.
foreach ($x in @(178, ($S - 178))) {
    $g.FillEllipse((VGradient 114 186 (Color 215 170 120) (Color 160 112 70)), ($x - 36), 114, 72, 72)
    $g.DrawEllipse($outline, ($x - 36), 114, 72, 72)
    $g.FillEllipse((Brush (Color 125 82 52)), ($x - 18), 132, 36, 36)
}

# Cheek tufts sticking out of the lower sides of the head.
$tuft = @(165, 245, 136, 282, 163, 280, 146, 316, 178, 306, 176, 338, 210, 322, 215, 300)
foreach ($xy in @($tuft, (MirrorX $tuft))) {
    $g.FillPolygon((Brush (Color 168 120 76)), (Points $xy))
    $g.DrawPolygon($outline, (Points $xy))
}

# Head.
$head = New-Object System.Drawing.Drawing2D.GraphicsPath
$head.AddEllipse(151, 140, 210, 200)
$g.FillPath((VGradient 140 340 (Color 228 188 138) (Color 150 105 65)), $head)

# Headband with gold beads, clipped to the head.
$g.SetClip($head)
$g.FillRectangle((Brush (Color 92 52 30)), 140, 172, 232, 18)
for ($x = 163; $x -le 349; $x += 22) {
    $g.FillEllipse((Brush (Color 236 186 60)), ($x - 5), 176, 10, 10)
}
$g.ResetClip()
$g.DrawPath($outline, $head)

# Angry brows and amber eyes.
$g.DrawLine((Pen $furDark 7), 194, 203, 234, 216)
$g.DrawLine((Pen $furDark 7), ($S - 194), 203, ($S - 234), 216)
foreach ($x in @(218, ($S - 218))) {
    $g.FillEllipse((Brush (Color 255 192 40)), ($x - 12), 220, 24, 14)
    $g.FillEllipse((Brush (Color 30 18 10)), ($x - 4), 221, 8, 12)
}

# Muzzle, nose, open mouth with fangs.
$g.FillEllipse((VGradient 250 335 (Color 240 220 186) (Color 200 170 130)), 201, 250, 110, 85)
$g.DrawEllipse((New-Object System.Drawing.Pen((Color 120 80 50), 2)), 201, 250, 110, 85)
$g.DrawLine((Pen $furDark 3), 256, 282, 256, 298)
$g.FillEllipse((Brush (Color 70 18 18)), 230, 296, 52, 24)
$g.DrawEllipse((New-Object System.Drawing.Pen($furDark, 2)), 230, 296, 52, 24)
$fang = Brush (Color 250 248 235)
$g.FillPolygon($fang, (Points @(239, 298, 246, 298, 243, 313)))
$g.FillPolygon($fang, (Points @(($S - 239), 298, ($S - 246), 298, ($S - 243), 313)))
$g.FillEllipse((Brush (Color 35 25 22)), 234, 256, 44, 28)
$g.FillEllipse((Brush (Color 130 120 120)), 244, 261, 12, 6)

# Gold wreath around it, closed at the bottom by the berry sprig. Drawn at full size on their own
# canvas (scaling the 128x256 laurel texture would show its clipped base), then tinted gold.
$wreath, $wg = NewCanvas $S $S
$c = $S / 2
Branch $wg @(@(218, 431), @(96, 419), @(64, 248), @(132, 91)) 10 53 30 3
Branch $wg @(@(($S - 218), 431), @(($S - 96), 419), @(($S - 64), 248), @(($S - 132), 91)) 10 53 30 3
Branch $wg @(@(($c - 5), 436), @(($c - 25), 441), @(($c - 48), 438), @(($c - 68), 421)) 3 21 12 2
Branch $wg @(@(($c + 5), 436), @(($c + 25), 441), @(($c + 48), 438), @(($c + 68), 421)) 3 21 12 2
Berry $wg ($c - 8) 437 5.6
Berry $wg ($c + 8) 437 5.6
Berry $wg $c 427 5.6
$wg.Dispose()
$g.DrawImage($wreath, (New-Object System.Drawing.Rectangle(0, 0, $S, $S)), 0, 0, $S, $S,
    [System.Drawing.GraphicsUnit]::Pixel, (GoldAttributes))
$g.Dispose()

New-Item -ItemType Directory -Path (Split-Path $Out) -Force | Out-Null
$logo.Save($Out, [System.Drawing.Imaging.ImageFormat]::Png)
"Built $Out"
