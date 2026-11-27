# Shared by the texture scripts: saves a System.Drawing bitmap as a WoW-readable TGA
# (uncompressed 32-bit BGRA, bottom-left origin). Dimensions must be powers of two.

Add-Type -AssemblyName System.Drawing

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
