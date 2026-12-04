[CmdletBinding()]
param(
    [string]$LongshotBuild
)

$ErrorActionPreference = 'Stop'

function Test-LongshotBuildDir {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) { return $false }
    if (-not (Test-Path -LiteralPath $Path -PathType Container)) { return $false }
    $mainExefs = Join-Path $Path '.longshot_exefs\main'
    $exeBin    = Join-Path $Path 'bin\longshot.exe'
    $exeRoot   = Join-Path $Path 'longshot.exe'
    return (Test-Path -LiteralPath $mainExefs -PathType Leaf) -and (
        (Test-Path -LiteralPath $exeBin -PathType Leaf) -or (Test-Path -LiteralPath $exeRoot -PathType Leaf)
    )
}

function Find-LongshotBuild {
    $searchRoots = New-Object System.Collections.Generic.List[string]
    foreach ($drive in @('C', 'D', 'E', 'F')) {
        $drvRoot = "${drive}:\"
        if (-not (Test-Path -LiteralPath $drvRoot -PathType Container)) { continue }
        $searchRoots.Add("${drive}:\QuiverLauncher\data\apps\LongshotLauncher-LongshotLauncher\LongshotLauncher-data\builds")
        $searchRoots.Add("${drive}:\Games\QuiverLauncher\data\apps\LongshotLauncher-LongshotLauncher\LongshotLauncher-data\builds")
        Get-ChildItem -LiteralPath $drvRoot -Directory -Filter 'Longshot*' -ErrorAction SilentlyContinue | ForEach-Object {
            $searchRoots.Add($_.FullName)
            $searchRoots.Add((Join-Path $_.FullName 'builds'))
            $searchRoots.Add((Join-Path $_.FullName 'LongshotLauncher-data\builds'))
        }
    }
    foreach ($base in @(
        (Join-Path $env:LOCALAPPDATA 'QuiverLauncher\data\apps\LongshotLauncher-LongshotLauncher\LongshotLauncher-data\builds'),
        (Join-Path $env:USERPROFILE 'Games\QuiverLauncher\data\apps\LongshotLauncher-LongshotLauncher\LongshotLauncher-data\builds')
    )) { $searchRoots.Add($base) }
    foreach ($parentDir in @($env:LOCALAPPDATA, $env:APPDATA, (Join-Path $env:USERPROFILE 'Downloads'))) {
        if (Test-Path -LiteralPath $parentDir -PathType Container) {
            Get-ChildItem -LiteralPath $parentDir -Directory -Filter 'Longshot*' -ErrorAction SilentlyContinue | ForEach-Object {
                $searchRoots.Add($_.FullName)
                $searchRoots.Add((Join-Path $_.FullName 'builds'))
                $searchRoots.Add((Join-Path $_.FullName 'LongshotLauncher-data\builds'))
            }
        }
    }

    $seen = @{}
    $candidates = @()
    foreach ($root in $searchRoots) {
        if (-not (Test-Path -LiteralPath $root -PathType Container)) { continue }
        if ((Test-LongshotBuildDir $root) -and -not $seen.ContainsKey($root.ToLowerInvariant())) {
            $seen[$root.ToLowerInvariant()] = $true
            $candidates += (Get-Item -LiteralPath $root)
        }
        Get-ChildItem -LiteralPath $root -Directory -ErrorAction SilentlyContinue | ForEach-Object {
            if ((Test-LongshotBuildDir $_.FullName) -and -not $seen.ContainsKey($_.FullName.ToLowerInvariant())) {
                $seen[$_.FullName.ToLowerInvariant()] = $true
                $candidates += $_
            }
            Get-ChildItem -LiteralPath $_.FullName -Directory -ErrorAction SilentlyContinue | ForEach-Object {
                if ((Test-LongshotBuildDir $_.FullName) -and -not $seen.ContainsKey($_.FullName.ToLowerInvariant())) {
                    $seen[$_.FullName.ToLowerInvariant()] = $true
                    $candidates += $_
                }
            }
        }
    }
    if ($candidates.Count -ge 1) {
        return ($candidates | Sort-Object LastWriteTime -Descending | Select-Object -First 1).FullName
    }
    return $null
}

if ([string]::IsNullOrWhiteSpace($LongshotBuild)) {
    $LongshotBuild = Find-LongshotBuild
    if (-not $LongshotBuild) {
        $LongshotBuild = Read-Host 'Enter path to Longshot build folder (e.g. ...\builds\stable\v3.2.0)'
    }
}
if (-not (Test-LongshotBuildDir $LongshotBuild)) {
    throw "Invalid Longshot build folder: '$LongshotBuild'"
}

$modDir = Join-Path $LongshotBuild 'mods\Arabic_OoT'
if (Test-Path -LiteralPath $modDir -PathType Container) {
    Remove-Item -LiteralPath $modDir -Recurse -Force
    Write-Host "Removed mod folder: $modDir" -ForegroundColor Green
    Write-Host "Note: If you previously clicked 'Rebuild' in Longshot Launcher, click 'Rebuild' once more to revert the ExeFS RTL patch from the game build." -ForegroundColor Yellow
} else {
    Write-Host "Mod folder not found (already uninstalled): $modDir" -ForegroundColor Cyan
}
