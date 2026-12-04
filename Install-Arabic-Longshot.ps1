[CmdletBinding()]
param(
    [string]$LongshotBuild,
    [string]$PatchDir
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

function Test-ArabicPatchDir {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) { return $false }
    if (-not (Test-Path -LiteralPath $Path -PathType Container)) { return $false }
    $jsonPath = Join-Path $Path 'tools\patch.json'
    $mainPath = Join-Path $Path 'data\main'
    return (Test-Path -LiteralPath $jsonPath -PathType Leaf) -and (Test-Path -LiteralPath $mainPath -PathType Leaf)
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
        # Scan 1 level deep (direct build folders) and 2 levels deep (builds\<channel>\<version>)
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

function Find-ArabicPatchDir {
    $candidates = @(
        $PSScriptRoot,
        (Split-Path -Parent $PSScriptRoot),
        (Join-Path $env:USERPROFILE 'Downloads\Arabic_Hesham_Zelda_OoT'),
        (Join-Path $env:USERPROFILE 'Desktop\Arabic_Hesham_Zelda_OoT')
    )
    foreach ($c in $candidates) {
        if (Test-ArabicPatchDir $c) { return $c }
    }
    $dl = Join-Path $env:USERPROFILE 'Downloads'
    if (Test-Path -LiteralPath $dl -PathType Container) {
        $match = Get-ChildItem -LiteralPath $dl -Directory -ErrorAction SilentlyContinue |
            Where-Object { Test-ArabicPatchDir $_.FullName } |
            Sort-Object LastWriteTime -Descending |
            Select-Object -First 1
        if ($match) { return $match.FullName }
    }
    return $null
}

function Select-FolderPrompt {
    param([string]$Description, [string]$FallbackPrompt)
    if ([Environment]::UserInteractive) {
        try {
            Add-Type -AssemblyName System.Windows.Forms -ErrorAction Stop
            $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
            $dlg.Description = $Description
            $dlg.ShowNewFolderButton = $false
            if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
                return $dlg.SelectedPath
            }
        } catch {
            # Fall back to console prompt below
        }
    }
    return (Read-Host $FallbackPrompt)
}

if ([string]::IsNullOrWhiteSpace($LongshotBuild)) {
    $LongshotBuild = Find-LongshotBuild
    if (-not $LongshotBuild) {
        $LongshotBuild = Select-FolderPrompt `
            -Description 'Select your Longshot build folder (e.g. ...\builds\stable\v3.2.0)' `
            -FallbackPrompt 'Enter path to Longshot build folder (containing .longshot_exefs\main)'
    }
}
if (-not (Test-LongshotBuildDir $LongshotBuild)) {
    throw "Invalid Longshot build folder: '$LongshotBuild'. Expected .longshot_exefs\main and bin\longshot.exe inside."
}

if ([string]::IsNullOrWhiteSpace($PatchDir)) {
    $PatchDir = Find-ArabicPatchDir
    if (-not $PatchDir) {
        $PatchDir = Select-FolderPrompt `
            -Description 'Select your extracted Arabic_Hesham_Zelda_OoT folder (containing tools\patch.json and data\)' `
            -FallbackPrompt 'Enter path to extracted Arabic_Hesham_Zelda_OoT folder'
    }
}
if (-not (Test-ArabicPatchDir $PatchDir)) {
    throw "Invalid Arabic patch folder: '$PatchDir'. Expected tools\patch.json and data\main inside."
}

Write-Host "Longshot build : $LongshotBuild" -ForegroundColor Cyan
Write-Host "Arabic patch   : $PatchDir" -ForegroundColor Cyan

$patchJsonPath = Join-Path $PatchDir 'tools\patch.json'
$patch = Get-Content -LiteralPath $patchJsonPath -Raw -Encoding UTF8 | ConvertFrom-Json

$modRoot  = Join-Path $LongshotBuild 'mods\Arabic_OoT'
$romfsDir = Join-Path $modRoot 'romfs'
$exefsDir = Join-Path $modRoot 'exefs'

# Clean up legacy misplaced folders if present from older manual installs
foreach ($legacy in @('exefs_disabled', 'Font2', 'Mals', 'System', 'UI')) {
    $legacyPath = Join-Path $modRoot $legacy
    if (Test-Path -LiteralPath $legacyPath) {
        Remove-Item -LiteralPath $legacyPath -Recurse -Force
    }
}

Write-Host "`n[1/2] Installing and verifying RomFS localization files..." -ForegroundColor Yellow
$romfsCount = 0
foreach ($entry in $patch.files) {
    if ($entry.romfs -eq 'exefs/main') { continue }
    $srcPath  = Join-Path $PatchDir ($entry.path -replace '/', '\')
    $destPath = Join-Path $romfsDir ($entry.romfs -replace '/', '\')
    if (-not (Test-Path -LiteralPath $srcPath -PathType Leaf)) {
        throw "Missing source file in patch folder: $srcPath"
    }
    $destParent = Split-Path -Parent $destPath
    if (-not (Test-Path -LiteralPath $destParent -PathType Container)) {
        New-Item -ItemType Directory -Path $destParent -Force | Out-Null
    }
    Copy-Item -LiteralPath $srcPath -Destination $destPath -Force

    $fi = Get-Item -LiteralPath $destPath
    $hash = (Get-FileHash -LiteralPath $destPath -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($fi.Length -ne $entry.size -or $hash -ne $entry.sha256.ToLowerInvariant()) {
        throw "SHA-256 / size mismatch for $($entry.romfs): got size=$($fi.Length) hash=$hash"
    }
    $romfsCount++
    Write-Host "  OK  $($entry.romfs) ($($fi.Length) bytes)" -ForegroundColor Green
}

Write-Host "`n[2/2] Generating Longshot ExeFS RTL patch (arabic_rtl.pchtxt)..." -ForegroundColor Yellow
if (-not ('LongshotNsoDiffer' -as [type])) {
    Add-Type -TypeDefinition @"
using System;
using System.Collections.Generic;
using System.IO;
using System.Text;

public static class LongshotNsoDiffer
{
    private struct NsoText
    {
        public byte[] ModuleId;
        public uint TextMemOffset;
        public uint RodataMemOffset;
        public byte[] TextBytes;
    }

    private static NsoText ReadNsoText(string path)
    {
        using (var fs = File.OpenRead(path))
        using (var br = new BinaryReader(fs))
        {
            byte[] hdr = br.ReadBytes(0x100);
            if (hdr.Length < 0x100 || hdr[0] != (byte)'N' || hdr[1] != (byte)'S' || hdr[2] != (byte)'O' || hdr[3] != (byte)'0')
                throw new InvalidDataException("Not a valid NSO0 file: " + path);

            uint flags = BitConverter.ToUInt32(hdr, 0x0C);
            if ((flags & 1u) != 0)
                throw new InvalidDataException("Compressed .text NSO0 is not supported: " + path);

            uint textFo = BitConverter.ToUInt32(hdr, 0x10);
            uint textMo = BitConverter.ToUInt32(hdr, 0x14);
            uint textSz = BitConverter.ToUInt32(hdr, 0x18);
            uint roMo   = BitConverter.ToUInt32(hdr, 0x24);
            uint textCsz = BitConverter.ToUInt32(hdr, 0x60);

            if (textCsz != textSz)
                throw new InvalidDataException(".text compressed_size != size in " + path);

            byte[] moduleId = new byte[32];
            Buffer.BlockCopy(hdr, 0x40, moduleId, 0, 32);

            fs.Seek(textFo, SeekOrigin.Begin);
            byte[] textBytes = br.ReadBytes((int)textSz);
            if (textBytes.Length != (int)textSz)
                throw new InvalidDataException("Truncated .text segment in " + path);

            return new NsoText
            {
                ModuleId = moduleId,
                TextMemOffset = textMo,
                RodataMemOffset = roMo,
                TextBytes = textBytes
            };
        }
    }

    public static string GeneratePchtxt(string baseMainPath, string modMainPath, string outPath)
    {
        NsoText b = ReadNsoText(baseMainPath);
        NsoText m = ReadNsoText(modMainPath);

        for (int i = 0; i < 32; i++)
        {
            if (b.ModuleId[i] != m.ModuleId[i])
                throw new InvalidDataException("NSO0 Module ID mismatch between Longshot baseline and modded main.");
        }
        if (b.TextMemOffset != m.TextMemOffset || b.RodataMemOffset != m.RodataMemOffset)
            throw new InvalidDataException("NSO0 segment memory layout mismatch.");
        if ((ulong)m.TextBytes.Length > (ulong)(b.RodataMemOffset - b.TextMemOffset))
            throw new InvalidDataException("Modded .text exceeds .rodata boundary.");

        int regionLen = Math.Max(b.TextBytes.Length, m.TextBytes.Length);
        int lastDiff = -1;
        for (int i = regionLen - 1; i >= 0; i--)
        {
            byte bv = i < b.TextBytes.Length ? b.TextBytes[i] : (byte)0;
            byte mv = i < m.TextBytes.Length ? m.TextBytes[i] : (byte)0;
            if (bv != mv) { lastDiff = i; break; }
        }
        if (lastDiff < 0)
            throw new InvalidDataException("No differences found between baseline and modded .text.");

        var bidSb = new StringBuilder(40);
        for (int i = 0; i < 20; i++) bidSb.Append(b.ModuleId[i].ToString("X2"));

        var lines = new List<string>();
        lines.Add("@nsobid-" + bidSb.ToString());
        lines.Add("@flag offset_shift 0x100");
        lines.Add("@enabled");

        int totalBytes = 0;
        int chunkCount = 0;
        int idx = 0;
        int limit = lastDiff + 1;

        while (idx < limit)
        {
            byte bv = idx < b.TextBytes.Length ? b.TextBytes[idx] : (byte)0;
            byte mv = idx < m.TextBytes.Length ? m.TextBytes[idx] : (byte)0;
            if (bv == mv) { idx++; continue; }

            int start = idx;
            var hex = new StringBuilder(64);
            while (idx < limit && (idx - start) < 32)
            {
                byte cb = idx < b.TextBytes.Length ? b.TextBytes[idx] : (byte)0;
                byte cm = idx < m.TextBytes.Length ? m.TextBytes[idx] : (byte)0;
                if (cb == cm) break;
                hex.Append(cm.ToString("x2"));
                idx++;
            }

            uint memOff = b.TextMemOffset + (uint)start;
            if (memOff + (uint)(idx - start) > b.RodataMemOffset)
                throw new InvalidDataException("Patch write crosses .rodata boundary.");

            lines.Add(memOff.ToString("x8") + " " + hex.ToString());
            totalBytes += (idx - start);
            chunkCount++;
        }

        lines.Add("@stop");

        string dir = Path.GetDirectoryName(Path.GetFullPath(outPath));
        if (!string.IsNullOrEmpty(dir)) Directory.CreateDirectory(dir);
        File.WriteAllText(outPath, string.Join("\n", lines) + "\n", new UTF8Encoding(false));
        return string.Format("{0} lines, {1} bytes", chunkCount, totalBytes);
    }
}
"@
}

if (-not (Test-Path -LiteralPath $exefsDir -PathType Container)) {
    New-Item -ItemType Directory -Path $exefsDir -Force | Out-Null
}
$baseMain  = Join-Path $LongshotBuild '.longshot_exefs\main'
$modMain   = Join-Path $PatchDir 'data\main'
$pchtxtOut = Join-Path $exefsDir 'arabic_rtl.pchtxt'
$patchStats = [LongshotNsoDiffer]::GeneratePchtxt($baseMain, $modMain, $pchtxtOut)
Write-Host "  OK  exefs\arabic_rtl.pchtxt ($patchStats)" -ForegroundColor Green

# Auto-enable local/Arabic_OoT in mods.json / longshot_mods.txt if currently disabled
function Enable-ArabicModInLists {
    param([string]$BuildPath)
    $candidates = New-Object System.Collections.Generic.List[string]
    if (-not [string]::IsNullOrWhiteSpace($env:HOS_OPTIONS_FILE)) {
        $candidates.Add((Join-Path (Split-Path -Parent ([System.IO.Path]::GetFullPath($env:HOS_OPTIONS_FILE))) 'mods.json'))
    } else {
        $cur = $BuildPath
        for ($i = 0; $i -lt 7; $i++) {
            if ([string]::IsNullOrWhiteSpace($cur)) { break }
            if ((Test-Path -LiteralPath (Join-Path $cur 'builds.json') -PathType Leaf) -and
                (Test-Path -LiteralPath (Join-Path $cur 'toolchains') -PathType Container)) {
                $candidates.Add((Join-Path $cur 'user\mods.json'))
                break
            }
            $parent = Split-Path -Parent $cur
            if ($parent -eq $cur) { break }
            $cur = $parent
        }
        $noteFile = Join-Path $BuildPath 'modcache\mods_json.txt'
        if (Test-Path -LiteralPath $noteFile -PathType Leaf) {
            $noted = (Get-Content -LiteralPath $noteFile -Encoding UTF8 -ErrorAction SilentlyContinue | Select-Object -First 1)
            if (-not [string]::IsNullOrWhiteSpace($noted) -and [System.IO.Path]::IsPathRooted($noted.Trim())) {
                $candidates.Add($noted.Trim())
            }
        }
        $candidates.Add((Join-Path $BuildPath 'mods.json'))
    }

    $seen = @{}
    foreach ($listPath in $candidates) {
        if ([string]::IsNullOrWhiteSpace($listPath)) { continue }
        $norm = $listPath.ToLowerInvariant()
        if ($seen.ContainsKey($norm)) { continue }
        $seen[$norm] = $true
        if (-not (Test-Path -LiteralPath $listPath -PathType Leaf)) { continue }
        try {
            $obj = Get-Content -LiteralPath $listPath -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($null -ne $obj -and $null -ne $obj.mods) {
                $changed = $false
                foreach ($m in $obj.mods) {
                    if ($m.id -eq 'local/Arabic_OoT' -and $m.enabled -eq $false) {
                        $m.enabled = $true
                        $changed = $true
                    }
                }
                if ($changed) {
                    $jsonOut = $obj | ConvertTo-Json -Depth 10
                    [System.IO.File]::WriteAllText($listPath, $jsonOut, (New-Object System.Text.UTF8Encoding($false)))
                    Write-Host "  OK  Auto-enabled local/Arabic_OoT in $listPath" -ForegroundColor Green
                }
            }
        } catch { }
    }

    $oldList = Join-Path $BuildPath 'longshot_mods.txt'
    if ([string]::IsNullOrWhiteSpace($env:HOS_OPTIONS_FILE) -and (Test-Path -LiteralPath $oldList -PathType Leaf)) {
        try {
            $lines = @(Get-Content -LiteralPath $oldList -Encoding UTF8)
            $changed = $false
            for ($i = 0; $i -lt $lines.Count; $i++) {
                if ($lines[$i] -eq 'off Arabic_OoT') {
                    $lines[$i] = 'on Arabic_OoT'
                    $changed = $true
                }
            }
            if ($changed) {
                [System.IO.File]::WriteAllLines($oldList, $lines, (New-Object System.Text.UTF8Encoding($false)))
                Write-Host "  OK  Auto-enabled Arabic_OoT in $oldList" -ForegroundColor Green
            }
        } catch { }
    }
}
Enable-ArabicModInLists -BuildPath $LongshotBuild

Write-Host "`n============================================================" -ForegroundColor Cyan
Write-Host "Installation complete! ($romfsCount RomFS files + ExeFS RTL patch)" -ForegroundColor Green
Write-Host "IMPORTANT NEXT STEP:" -ForegroundColor Yellow
Write-Host "  1. Open Longshot Launcher."
Write-Host "  2. Click 'Rebuild' ONCE so Longshot compiles arabic_rtl.pchtxt into the game build."
Write-Host "  3. Launch the game and enjoy!"
Write-Host "------------------------------------------------------------" -ForegroundColor DarkGray
Write-Host "Ahamm khatwa ba'd al-tathbit:" -ForegroundColor Yellow
Write-Host "  Iftah Longshot Launcher wa idghat 'Rebuild' marra wahida litatbiq al-RTL."
Write-Host "============================================================`n" -ForegroundColor Cyan
