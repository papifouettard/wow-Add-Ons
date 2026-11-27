param([string]$Addon = "TimbermawTracker")
# Builds dist\<Addon>-<version>.zip, ready to upload to CurseForge: the addon folder at the root
# of the archive, without Dev.lua and without its line in the .toc, so the release has no
# development commands.

$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.IO.Compression.FileSystem

$root = Resolve-Path "$PSScriptRoot\.."
$source = Join-Path $root $Addon
$toc = Join-Path $source "$Addon.toc"
$version = (Select-String -Path $toc -Pattern '^## Version:\s*(\S+)').Matches[0].Groups[1].Value

$stage = Join-Path ([System.IO.Path]::GetTempPath()) "$Addon-release"
if (Test-Path $stage) { Remove-Item $stage -Recurse -Force }
$target = Join-Path $stage $Addon
New-Item -ItemType Directory -Path $target | Out-Null
Get-ChildItem $source -File | Where-Object { $_.Name -ne "Dev.lua" } | Copy-Item -Destination $target

$tocLines = [System.IO.File]::ReadAllLines((Join-Path $target "$Addon.toc"))
$kept = $tocLines | Where-Object { $_ -ne "Dev.lua" -and $_ -notmatch '^# Dev\.lua' }
[System.IO.File]::WriteAllLines((Join-Path $target "$Addon.toc"), [string[]]$kept)

$dist = Join-Path $root "dist"
New-Item -ItemType Directory -Path $dist -Force | Out-Null
$zip = Join-Path $dist "$Addon-$version.zip"
if (Test-Path $zip) { Remove-Item $zip -Force }
[System.IO.Compression.ZipFile]::CreateFromDirectory($target, $zip, [System.IO.Compression.CompressionLevel]::Optimal, $true)
Remove-Item $stage -Recurse -Force

$archive = [System.IO.Compression.ZipFile]::OpenRead($zip)
$archive.Entries | ForEach-Object { $_.FullName }
$archive.Dispose()
"Built $zip"
