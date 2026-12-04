[CmdletBinding()]
param(
    [string]$Version = 'v1.1.0'
)

$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
$distDir  = Join-Path $repoRoot 'dist'
$zipPath  = Join-Path $distDir ("OOT-Longshot-Arabic-$Version.zip")

$distributableFiles = @(
    'Launch-GUI.bat',
    'OOT-Arabic-GUI.ps1',
    'Install.bat',
    'Install-Arabic-Longshot.ps1',
    'Uninstall.bat',
    'Uninstall-Arabic-Longshot.ps1',
    'README.md',
    'README.ar.md',
    'LICENSE',
    'CHANGELOG.md',
    'tools\extract_rtl_pchtxt.py'
)

foreach ($rel in $distributableFiles) {
    $full = Join-Path $repoRoot $rel
    if (-not (Test-Path -LiteralPath $full -PathType Leaf)) {
        throw "Missing distributable file: $full"
    }
    $item = Get-Item -LiteralPath $full
    if ($item.Extension -in @('.zs', '.nup') -or $item.Name -eq 'main') {
        throw "Refusing to package copyrighted/binary file: $rel"
    }
}

if (-not (Test-Path -LiteralPath $distDir -PathType Container)) {
    New-Item -ItemType Directory -Path $distDir -Force | Out-Null
}
if (Test-Path -LiteralPath $zipPath -PathType Leaf) {
    Remove-Item -LiteralPath $zipPath -Force
}

Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

$zip = [System.IO.Compression.ZipFile]::Open($zipPath, [System.IO.Compression.ZipArchiveMode]::Create)
try {
    foreach ($rel in $distributableFiles) {
        $full = Join-Path $repoRoot $rel
        $entryName = $rel -replace '\\', '/'
        [void][System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
            $zip,
            $full,
            $entryName,
            [System.IO.Compression.CompressionLevel]::Optimal
        )
    }
}
finally {
    $zip.Dispose()
}

# Verify archive entries and assert 0 copyrighted files inside
$verifyZip = [System.IO.Compression.ZipFile]::OpenRead($zipPath)
try {
    $entries = @($verifyZip.Entries | ForEach-Object { $_.FullName })
    foreach ($e in $entries) {
        $leaf = [System.IO.Path]::GetFileName($e)
        $ext  = [System.IO.Path]::GetExtension($e).ToLowerInvariant()
        if ($ext -in @('.zs', '.nup') -or $leaf -eq 'main') {
            throw "Copyrighted file found in zip: $e"
        }
    }
}
finally {
    $verifyZip.Dispose()
}

$fi   = Get-Item -LiteralPath $zipPath
$hash = (Get-FileHash -LiteralPath $zipPath -Algorithm SHA256).Hash.ToLowerInvariant()

Write-Output "Built release archive: $($fi.FullName)"
Write-Output "Size   : $($fi.Length) bytes"
Write-Output "SHA256 : $hash"
Write-Output "Entries ($($entries.Count)):"
$entries | ForEach-Object { Write-Output "  $_" }
