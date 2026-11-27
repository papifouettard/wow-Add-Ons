param([string]$Addon = "TimbermawTracker")
# Builds dist\<Addon>-<version>.zip, ready to upload to CurseForge: the addon folder at the root
# of the archive, without Dev.lua and without its line in the .toc, so the release has no
# development commands, and without the assistant notes (CLAUDE.md).

$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

$root = Resolve-Path "$PSScriptRoot\.."
$source = Join-Path $root $Addon
$toc = Join-Path $source "$Addon.toc"
$version = (Select-String -Path $toc -Pattern '^## Version:\s*(\S+)').Matches[0].Groups[1].Value

$stage = Join-Path ([System.IO.Path]::GetTempPath()) "$Addon-release"
if (Test-Path $stage) { Remove-Item $stage -Recurse -Force }
$target = Join-Path $stage $Addon
New-Item -ItemType Directory -Path $target | Out-Null
$devOnly = @("Dev.lua", "CLAUDE.md")
Get-ChildItem $source -File | Where-Object { $devOnly -notcontains $_.Name } | Copy-Item -Destination $target

$tocLines = [System.IO.File]::ReadAllLines((Join-Path $target "$Addon.toc"))
$kept = $tocLines | Where-Object { $_ -ne "Dev.lua" -and $_ -notmatch '^# Dev\.lua' }
[System.IO.File]::WriteAllLines((Join-Path $target "$Addon.toc"), [string[]]$kept)

$dist = Join-Path $root "dist"
New-Item -ItemType Directory -Path $dist -Force | Out-Null
$zip = Join-Path $dist "$Addon-$version.zip"
if (Test-Path $zip) { Remove-Item $zip -Force }
# Entries are added one by one so their paths use "/": Windows PowerShell's CreateFromDirectory
# writes "\", which CurseForge and non-Windows unzip tools read as part of the file name.
$archive = [System.IO.Compression.ZipFile]::Open($zip, [System.IO.Compression.ZipArchiveMode]::Create)
Get-ChildItem $target -File | ForEach-Object {
    [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive, $_.FullName, "$Addon/$($_.Name)",
        [System.IO.Compression.CompressionLevel]::Optimal) | Out-Null
}
$archive.Dispose()
Remove-Item $stage -Recurse -Force

$archive = [System.IO.Compression.ZipFile]::OpenRead($zip)
$archive.Entries | ForEach-Object { $_.FullName }
$archive.Dispose()
"Built $zip"
