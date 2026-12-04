[CmdletBinding()]
param(
    [string]$LongshotBuild,
    [string]$PatchDir,
    [switch]$DryRunTest
)

$ErrorActionPreference = 'Stop'

# Ensure Single-Threaded Apartment (STA) for WPF
if ([System.Threading.Thread]::CurrentThread.ApartmentState -ne 'STA') {
    $relaunchArgs = @('-STA', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $PSCommandPath)
    if ($LongshotBuild) { $relaunchArgs += @('-LongshotBuild', $LongshotBuild) }
    if ($PatchDir)      { $relaunchArgs += @('-PatchDir', $PatchDir) }
    if ($DryRunTest)    { $relaunchArgs += '-DryRunTest' }
    $proc = Start-Process -FilePath 'powershell.exe' -ArgumentList $relaunchArgs -Wait -PassThru
    exit $proc.ExitCode
}

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms

# --- Detection & Validation Helpers ---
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
    return ''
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
    return ''
}

function Find-LongshotLauncherExe {
    param([string]$BuildPath)
    if ([string]::IsNullOrWhiteSpace($BuildPath)) { return $null }
    $cur = $BuildPath
    for ($i = 0; $i -lt 7; $i++) {
        if ([string]::IsNullOrWhiteSpace($cur)) { break }
        if (Test-Path -LiteralPath $cur -PathType Container) {
            $exe = Join-Path $cur 'LongshotLauncher.exe'
            if (Test-Path -LiteralPath $exe -PathType Leaf) { return $exe }
        }
        $parent = Split-Path -Parent $cur
        if ($parent -eq $cur) { break }
        $cur = $parent
    }
    return $null
}

function Find-GameExe {
    param([string]$BuildPath)
    if ([string]::IsNullOrWhiteSpace($BuildPath)) { return $null }
    $binExe = Join-Path $BuildPath 'bin\longshot.exe'
    if (Test-Path -LiteralPath $binExe -PathType Leaf) { return $binExe }
    $rootExe = Join-Path $BuildPath 'longshot.exe'
    if (Test-Path -LiteralPath $rootExe -PathType Leaf) { return $rootExe }
    return $null
}

function Get-Fnv32Hex {
    param([string]$FilePath)
    if (-not ('LongshotFnvHelper' -as [type])) {
        Add-Type -TypeDefinition @"
using System.IO;
public static class LongshotFnvHelper {
    public static string Fnv32Hex(string path) {
        byte[] bytes = File.ReadAllBytes(path);
        uint h = 0x811C9DC5u;
        unchecked {
            foreach (byte b in bytes) h = (h ^ b) * 0x01000193u;
        }
        return h.ToString("x8");
    }
}
"@
    }
    return [LongshotFnvHelper]::Fnv32Hex($FilePath)
}

function Test-ArabicModDisabled {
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
    foreach ($listPath in $candidates) {
        if (-not [string]::IsNullOrWhiteSpace($listPath) -and (Test-Path -LiteralPath $listPath -PathType Leaf)) {
            try {
                $obj = Get-Content -LiteralPath $listPath -Raw -Encoding UTF8 | ConvertFrom-Json
                if ($null -ne $obj -and $null -ne $obj.mods) {
                    foreach ($m in $obj.mods) {
                        if ($m.id -eq 'local/Arabic_OoT') { return ($m.enabled -eq $false) }
                    }
                }
            } catch { }
            return $false
        }
    }
    $oldList = Join-Path $BuildPath 'longshot_mods.txt'
    if ([string]::IsNullOrWhiteSpace($env:HOS_OPTIONS_FILE) -and (Test-Path -LiteralPath $oldList -PathType Leaf)) {
        $first = Get-Content -LiteralPath $oldList -Encoding UTF8 -ErrorAction SilentlyContinue |
            Where-Object { $_ -eq 'off Arabic_OoT' -or $_ -eq 'on Arabic_OoT' } |
            Select-Object -First 1
        return ($first -eq 'off Arabic_OoT')
    }
    return $false
}

function Get-LanguageFileStatus {
    param([string]$BuildPath)
    $result = @{ Exists = $false; ActiveLang = ''; NeedsEnUs = $false; FilePath = '' }
    if ([string]::IsNullOrWhiteSpace($BuildPath)) { return $result }
    $langFile = Join-Path $BuildPath 'language.txt'
    if (-not (Test-Path -LiteralPath $langFile -PathType Leaf)) { return $result }
    $result.Exists = $true
    $result.FilePath = $langFile
    $lines = Get-Content -LiteralPath $langFile -Encoding UTF8 -ErrorAction SilentlyContinue
    foreach ($raw in $lines) {
        $trim = $raw.Trim()
        if ($trim -eq '' -or $trim.StartsWith('#') -or $trim.StartsWith('//')) { continue }
        $result.ActiveLang = $trim
        break
    }
    if ($result.ActiveLang -ne '' -and $result.ActiveLang -ne 'en-US') {
        $result.NeedsEnUs = $true
    }
    return $result
}

function Set-LanguageFileEnUs {
    param([string]$LangFilePath)
    if (-not (Test-Path -LiteralPath $LangFilePath -PathType Leaf)) { return }
    $lines = @(Get-Content -LiteralPath $LangFilePath -Encoding UTF8)
    $updated = $false
    $out = New-Object System.Collections.Generic.List[string]
    foreach ($raw in $lines) {
        $trim = $raw.Trim()
        if (-not $updated -and $trim -ne '' -and -not $trim.StartsWith('#') -and -not $trim.StartsWith('//')) {
            $out.Add('en-US')
            $updated = $true
        } else {
            $out.Add($raw)
        }
    }
    if (-not $updated) { $out.Add('en-US') }
    [System.IO.File]::WriteAllLines($LangFilePath, $out, (New-Object System.Text.UTF8Encoding($false)))
}

# --- Localization Table ---
$Strings = @{
    ar = @{
        Title            = 'مثبّت التعريب العربي — Ocarina of Time (Longshot)'
        Subtitle         = 'تثبيت نظيف وقابل للإزالة لتعريب هشام على منفذ Longshot'
        LangBtn          = 'English'
        PathsHeader      = 'المسارات المطلوبة'
        BuildLabel       = 'مجلد نسخة Longshot (يحتوي على .longshot_exefs\main و longshot.exe):'
        PatchLabel       = 'مجلد التعريب (Arabic_Hesham_Zelda_OoT):'
        Browse           = 'تصفح...'
        ValidBuild       = 'صالح'
        InvalidBuild     = 'غير مكتمل'
        ValidPatch       = 'صالح'
        InvalidPatch     = 'غير صالح'
        StatusHeader     = 'الحالة والفحص المسبق'
        ModNotInstalled  = 'التعريب غير مثبّت حالياً'
        ModNeedsRebuild  = 'التعريب مثبّت — يلزم الضغط على Rebuild مرة واحدة في Longshot Launcher'
        ModActive        = 'RTL مفعّل — التعريب جاهز للعب!'
        RebuildTitle     = 'الخطوة الأخيرة: إعادة البناء (Rebuild)'
        RebuildWarn      = 'تحذير: إذا شغّلت اللعبة قبل الضغط على Rebuild، ستظهر الحروف العربية مقلوبة ومنفصلة (ةعباتم)!'
        RebuildSteps     = '١. اضغط «فتح Longshot Launcher» بالأسفل، ثم اختر نسختك واضغط Rebuild مرة واحدة.'
        WatcherBadge     = 'بانتظار اكتمال البناء تلقائياً...'
        BtnPlayGame      = 'تشغيل اللعبة'
        GameRunning      = 'تنبيه: اللعبة (longshot.exe) تعمل حالياً — يُفضّل إغلاقها قبل التثبيت أو إعادة البناء'
        GameNotRunning   = 'اللعبة مغلقة وجاهزة للتعديل'
        LangWarnFormat   = 'لغة اللعبة الحالية في language.txt هي "{0}" وليست "en-US"'
        ChkEnUs          = 'تعيين لغة اللعبة إلى en-US تلقائياً (مطلوب لظهور النصوص العربية)'
        GuideHeader      = 'خطوات التشغيل السريعة (3 خطوات)'
        Step1            = '1. اختر مجلد نسخة Longshot ومجلد التعريب Arabic_Hesham_Zelda_OoT.'
        Step2            = '2. اضغط "تثبيت التعريب" لنسخ الملفات وتوليد باتش arabic_rtl.pchtxt.'
        Step3            = '3. افتح Longshot Launcher واضغط Rebuild مرة واحدة لتطبيق RTL ثم شغّل اللعبة.'
        NupTip           = 'ملاحظة: احتفظ بملف .nup نظيفاً — لا تشغّل Install.bat الخاص بهشام عليه.'
        BtnInstall       = 'تثبيت التعريب'
        BtnUninstall     = 'إزالة التعريب'
        BtnOpenLauncher  = 'فتح Longshot Launcher'
        DetailsHeader    = 'تفاصيل السجل (Log)'
        ReadyStatus      = 'جاهز.'
        WorkingStatus    = 'جاري التنفيذ...'
        DoneSuccess      = 'تمت العملية بنجاح.'
        DoneFail         = 'فشلت العملية — راجع السجل أدناه.'
        BrowseBuildDesc  = 'اختر مجلد نسخة Longshot (مثل ...\builds\stable\v3.2.0)'
        BrowsePatchDesc  = 'اختر مجلد Arabic_Hesham_Zelda_OoT'
    }
    en = @{
        Title            = 'Arabic Mod Installer — Ocarina of Time (Longshot)'
        Subtitle         = 'Clean, reversible installer for Hesham Arabic Localization on Longshot'
        LangBtn          = 'العربية'
        PathsHeader      = 'Required Folders'
        BuildLabel       = 'Longshot Build Folder (contains .longshot_exefs\main and longshot.exe):'
        PatchLabel       = 'Arabic Patch Folder (Arabic_Hesham_Zelda_OoT):'
        Browse           = 'Browse...'
        ValidBuild       = 'Valid'
        InvalidBuild     = 'Invalid'
        ValidPatch       = 'Valid'
        InvalidPatch     = 'Invalid'
        StatusHeader     = 'Live Status & Pre-Flight Checks'
        ModNotInstalled  = 'Arabic mod is not installed'
        ModNeedsRebuild  = 'Installed — Rebuild needed once in Longshot Launcher to apply RTL'
        ModActive        = 'RTL Active — Ready to Play!'
        RebuildTitle     = 'Final Step: Rebuild Required'
        RebuildWarn      = 'Warning: If you launch before Rebuild, Arabic letters will appear reversed (ةعباتم)!'
        RebuildSteps     = '1. Click "Open Longshot Launcher" below, select your build, and click Rebuild once.'
        WatcherBadge     = 'Watching for Rebuild completion...'
        BtnPlayGame      = 'Play Game'
        GameRunning      = 'Warning: longshot.exe is currently running — close it before installing or rebuilding'
        GameNotRunning   = 'Game process is closed and ready'
        LangWarnFormat   = 'Current language.txt is "{0}" instead of "en-US"'
        ChkEnUs          = 'Auto-set language.txt to en-US (required for Arabic text)'
        GuideHeader      = 'Quick 3-Step Guide'
        Step1            = '1. Select your Longshot Build folder and extracted Arabic_Hesham_Zelda_OoT folder.'
        Step2            = '2. Click "Install Arabic Mod" to verify RomFS files and generate arabic_rtl.pchtxt.'
        Step3            = '3. Open Longshot Launcher, click Rebuild once to compile RTL into the game build, then launch!'
        NupTip           = 'Tip: Keep your .nup clean — do NOT run Hesham''s Install.bat on it.'
        BtnInstall       = 'Install Arabic Mod'
        BtnUninstall     = 'Uninstall'
        BtnOpenLauncher  = 'Open Longshot Launcher'
        DetailsHeader    = 'Details Log'
        ReadyStatus      = 'Ready.'
        WorkingStatus    = 'Working...'
        DoneSuccess      = 'Completed successfully.'
        DoneFail         = 'Operation failed — see Details Log below.'
        BrowseBuildDesc  = 'Select Longshot build folder (e.g. ...\builds\stable\v3.2.0)'
        BrowsePatchDesc  = 'Select extracted Arabic_Hesham_Zelda_OoT folder'
    }
}

# --- XAML Definition (Hyrule Dark Theme, no x:Class) ---
[xml]$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Ocarina of Time — Arabic Mod Installer"
        Width="720" Height="680" MinWidth="640" MinHeight="600"
        WindowStartupLocation="CenterScreen"
        Background="#121716" Foreground="#EDF2F0"
        FontFamily="Segoe UI" FontSize="13">
    <Window.Resources>
        <Style TargetType="Button">
            <Setter Property="Background" Value="#24302D"/>
            <Setter Property="Foreground" Value="#EDF2F0"/>
            <Setter Property="BorderBrush" Value="#2A3633"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="Padding" Value="14,8"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd" Background="{TemplateBinding Background}"
                                BorderBrush="{TemplateBinding BorderBrush}"
                                BorderThickness="{TemplateBinding BorderThickness}"
                                CornerRadius="6" Padding="{TemplateBinding Padding}">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Opacity" Value="0.88"/>
                            </Trigger>
                            <Trigger Property="IsEnabled" Value="False">
                                <Setter TargetName="bd" Property="Opacity" Value="0.45"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>
        <Style TargetType="TextBox">
            <Setter Property="Background" Value="#0E1312"/>
            <Setter Property="Foreground" Value="#EDF2F0"/>
            <Setter Property="BorderBrush" Value="#2A3633"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="Padding" Value="8,6"/>
            <Setter Property="VerticalContentAlignment" Value="Center"/>
            <Setter Property="CaretBrush" Value="#D4AF37"/>
        </Style>
    </Window.Resources>

    <ScrollViewer VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled">
    <Grid Margin="18">
        <Grid.RowDefinitions>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="*"/>
        </Grid.RowDefinitions>

        <!-- Header -->
        <Grid Grid.Row="0" Margin="0,0,0,14">
            <Grid.ColumnDefinitions>
                <ColumnDefinition Width="*"/>
                <ColumnDefinition Width="Auto"/>
            </Grid.ColumnDefinitions>
            <StackPanel Grid.Column="0">
                <TextBlock x:Name="TxtTitle" Text="Title" FontSize="20" FontWeight="Bold" Foreground="#D4AF37"/>
                <TextBlock x:Name="TxtSubtitle" Text="Subtitle" FontSize="12.5" Foreground="#9FB0AA" Margin="0,3,0,0"/>
            </StackPanel>
            <Button x:Name="BtnLangToggle" Grid.Column="1" Content="English" VerticalAlignment="Center"
                    Background="#1B2321" BorderBrush="#D4AF37" Foreground="#D4AF37" Padding="14,6"/>
        </Grid>

        <!-- Card 1: Folder Paths -->
        <Border Grid.Row="1" Background="#1B2321" BorderBrush="#2A3633" BorderThickness="1" CornerRadius="8" Padding="14" Margin="0,0,0,10">
            <StackPanel>
                <TextBlock x:Name="TxtPathsHeader" Text="Paths" FontSize="14" FontWeight="SemiBold" Foreground="#D4AF37" Margin="0,0,0,10"/>

                <!-- Build Folder -->
                <Grid Margin="0,0,0,4">
                    <Grid.ColumnDefinitions>
                        <ColumnDefinition Width="*"/>
                        <ColumnDefinition Width="Auto"/>
                    </Grid.ColumnDefinitions>
                    <TextBlock x:Name="TxtBuildLabel" Grid.Column="0" Text="Build" Foreground="#CFE0DA" FontSize="12.5" VerticalAlignment="Center"/>
                    <Border x:Name="BadgeBuildStatus" Grid.Column="1" CornerRadius="4" Padding="8,2" Background="#24302D">
                        <TextBlock x:Name="TxtBuildStatus" Text="?" FontSize="11.5" FontWeight="SemiBold"/>
                    </Border>
                </Grid>
                <Grid Margin="0,0,0,10">
                    <Grid.ColumnDefinitions>
                        <ColumnDefinition Width="*"/>
                        <ColumnDefinition Width="8"/>
                        <ColumnDefinition Width="Auto"/>
                    </Grid.ColumnDefinitions>
                    <TextBox x:Name="TxtBuildPath" Grid.Column="0" FlowDirection="LeftToRight"/>
                    <Button x:Name="BtnBrowseBuild" Grid.Column="2" Content="Browse..." MinWidth="90"/>
                </Grid>

                <!-- Patch Folder -->
                <Grid Margin="0,0,0,4">
                    <Grid.ColumnDefinitions>
                        <ColumnDefinition Width="*"/>
                        <ColumnDefinition Width="Auto"/>
                    </Grid.ColumnDefinitions>
                    <TextBlock x:Name="TxtPatchLabel" Grid.Column="0" Text="Patch" Foreground="#CFE0DA" FontSize="12.5" VerticalAlignment="Center"/>
                    <Border x:Name="BadgePatchStatus" Grid.Column="1" CornerRadius="4" Padding="8,2" Background="#24302D">
                        <TextBlock x:Name="TxtPatchStatus" Text="?" FontSize="11.5" FontWeight="SemiBold"/>
                    </Border>
                </Grid>
                <Grid>
                    <Grid.ColumnDefinitions>
                        <ColumnDefinition Width="*"/>
                        <ColumnDefinition Width="8"/>
                        <ColumnDefinition Width="Auto"/>
                    </Grid.ColumnDefinitions>
                    <TextBox x:Name="TxtPatchPath" Grid.Column="0" FlowDirection="LeftToRight"/>
                    <Button x:Name="BtnBrowsePatch" Grid.Column="2" Content="Browse..." MinWidth="90"/>
                </Grid>
            </StackPanel>
        </Border>

        <!-- Card 2: Live Status & Pre-flight -->
        <Border Grid.Row="2" Background="#1B2321" BorderBrush="#2A3633" BorderThickness="1" CornerRadius="8" Padding="14" Margin="0,0,0,10">
            <StackPanel>
                <TextBlock x:Name="TxtStatusHeader" Text="Status" FontSize="14" FontWeight="SemiBold" Foreground="#D4AF37" Margin="0,0,0,8"/>

                <StackPanel Orientation="Horizontal" Margin="0,0,0,5">
                    <Ellipse x:Name="DotModState" Width="10" Height="10" Fill="#9FB0AA" VerticalAlignment="Center" Margin="0,0,8,0"/>
                    <TextBlock x:Name="TxtModState" Text="..." TextWrapping="Wrap" VerticalAlignment="Center"/>
                </StackPanel>

                <StackPanel Orientation="Horizontal" Margin="0,0,0,5">
                    <Ellipse x:Name="DotProcessState" Width="10" Height="10" Fill="#3FB950" VerticalAlignment="Center" Margin="0,0,8,0"/>
                    <TextBlock x:Name="TxtProcessState" Text="..." TextWrapping="Wrap" VerticalAlignment="Center"/>
                </StackPanel>

                <StackPanel x:Name="PanelLanguageWarning" Visibility="Collapsed" Margin="0,6,0,0">
                    <TextBlock x:Name="TxtLanguageWarn" Text="" Foreground="#F0B429" FontSize="12.5" TextWrapping="Wrap" Margin="0,0,0,4"/>
                    <CheckBox x:Name="ChkSetEnUs" IsChecked="True" Foreground="#EDF2F0" Content="Auto-set language.txt to en-US"/>
                </StackPanel>

                <!-- Prominent Step 2 Rebuild Warning Banner (auto-shown when Rebuild is pending) -->
                <Border x:Name="PanelRebuildWarning" Visibility="Collapsed" Margin="0,10,0,0" Padding="12" CornerRadius="6"
                        Background="#292112" BorderBrush="#F0B429" BorderThickness="1.5">
                    <StackPanel>
                        <TextBlock x:Name="TxtRebuildTitle" Text="Rebuild Required" Foreground="#F0B429" FontWeight="Bold" FontSize="13.5" Margin="0,0,0,3"/>
                        <TextBlock x:Name="TxtRebuildWarn" Text="Warning" Foreground="#FF8B80" FontWeight="SemiBold" FontSize="12.5" TextWrapping="Wrap" Margin="0,0,0,4"/>
                        <TextBlock x:Name="TxtRebuildSteps" Text="Steps" Foreground="#EDF2F0" FontSize="12.5" TextWrapping="Wrap" Margin="0,0,0,4"/>
                        <TextBlock x:Name="TxtWatcherBadge" Text="Watching..." Foreground="#F0B429" FontSize="11.5" FontStyle="Italic"/>
                    </StackPanel>
                </Border>
            </StackPanel>
        </Border>

        <!-- Card 3: 3-Step Visual Guide -->
        <Border Grid.Row="3" Background="#1B2321" BorderBrush="#2A3633" BorderThickness="1" CornerRadius="8" Padding="14" Margin="0,0,0,12">
            <StackPanel>
                <TextBlock x:Name="TxtGuideHeader" Text="Guide" FontSize="14" FontWeight="SemiBold" Foreground="#D4AF37" Margin="0,0,0,6"/>
                <TextBlock x:Name="TxtStep1" Text="1." Foreground="#CFE0DA" TextWrapping="Wrap" Margin="0,0,0,3"/>
                <TextBlock x:Name="TxtStep2" Text="2." Foreground="#CFE0DA" TextWrapping="Wrap" Margin="0,0,0,3"/>
                <TextBlock x:Name="TxtStep3" Text="3." Foreground="#F0B429" FontWeight="SemiBold" TextWrapping="Wrap" Margin="0,0,0,4"/>
                <TextBlock x:Name="TxtNupTip" Text="Tip" Foreground="#9FB0AA" FontSize="12" TextWrapping="Wrap"/>
            </StackPanel>
        </Border>

        <!-- Action Buttons & Progress -->
        <StackPanel Grid.Row="4" Margin="0,0,0,10">
            <Grid Margin="0,0,0,10">
                <Grid.ColumnDefinitions>
                    <ColumnDefinition Width="2*"/>
                    <ColumnDefinition Width="8"/>
                    <ColumnDefinition Width="*"/>
                    <ColumnDefinition Width="8"/>
                    <ColumnDefinition Width="Auto"/>
                </Grid.ColumnDefinitions>
                <Button x:Name="BtnInstall" Grid.Column="0" Content="Install" Background="#D4AF37" Foreground="#121716"
                        BorderBrush="#D4AF37" FontSize="14" FontWeight="Bold" Padding="16,10"/>
                <Button x:Name="BtnUninstall" Grid.Column="2" Content="Uninstall" Background="#242B29" BorderBrush="#F85149"
                        Foreground="#F85149" Padding="12,10"/>
                <Button x:Name="BtnOpenLauncher" Grid.Column="4" Content="Open Launcher" Padding="14,10"/>
            </Grid>
            <Button x:Name="BtnPlayGame" Content="Play Game" Visibility="Collapsed" Margin="0,0,0,10"
                    Background="#2EA043" BorderBrush="#3FB950" Foreground="#FFFFFF" FontSize="14" FontWeight="Bold" Padding="16,10"/>
            <Grid>
                <Grid.ColumnDefinitions>
                    <ColumnDefinition Width="*"/>
                    <ColumnDefinition Width="Auto"/>
                </Grid.ColumnDefinitions>
                <ProgressBar x:Name="ProgBar" Grid.Column="0" Height="10" Minimum="0" Maximum="100" Value="0"
                             Background="#0E1312" Foreground="#D4AF37" BorderBrush="#2A3633" VerticalAlignment="Center"/>
                <TextBlock x:Name="TxtOpStatus" Grid.Column="1" Text="Ready." Foreground="#9FB0AA" FontSize="12"
                           Margin="10,0,0,0" VerticalAlignment="Center"/>
            </Grid>
        </StackPanel>

        <!-- Collapsible Details Log -->
        <Expander x:Name="ExpDetails" Grid.Row="5" Header="Details Log" Foreground="#CFE0DA" IsExpanded="False"
                  Background="#1B2321" BorderBrush="#2A3633" BorderThickness="1" Padding="6">
            <TextBox x:Name="TxtLog" IsReadOnly="True" TextWrapping="Wrap" AcceptsReturn="True"
                     VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Auto"
                     FontFamily="Consolas" FontSize="11.5" FlowDirection="LeftToRight"
                     Background="#0B0F0E" Foreground="#D6E2DE" BorderThickness="0"
                     VerticalContentAlignment="Top" MinHeight="90" MaxHeight="180"/>
        </Expander>
    </Grid>
    </ScrollViewer>
</Window>
'@

$reader = New-Object System.Xml.XmlNodeReader $xaml
$Window = [Windows.Markup.XamlReader]::Load($reader)

# Resolve all named controls cleanly
$controlNames = @(
    'TxtTitle', 'TxtSubtitle', 'BtnLangToggle',
    'TxtPathsHeader', 'TxtBuildLabel', 'BadgeBuildStatus', 'TxtBuildStatus', 'TxtBuildPath', 'BtnBrowseBuild',
    'TxtPatchLabel', 'BadgePatchStatus', 'TxtPatchStatus', 'TxtPatchPath', 'BtnBrowsePatch',
    'TxtStatusHeader', 'DotModState', 'TxtModState', 'DotProcessState', 'TxtProcessState',
    'PanelLanguageWarning', 'TxtLanguageWarn', 'ChkSetEnUs',
    'PanelRebuildWarning', 'TxtRebuildTitle', 'TxtRebuildWarn', 'TxtRebuildSteps', 'TxtWatcherBadge',
    'TxtGuideHeader', 'TxtStep1', 'TxtStep2', 'TxtStep3', 'TxtNupTip',
    'BtnInstall', 'BtnUninstall', 'BtnOpenLauncher', 'BtnPlayGame',
    'ProgBar', 'TxtOpStatus', 'ExpDetails', 'TxtLog'
)
$UI = @{}
foreach ($name in $controlNames) {
    $ctrl = $Window.FindName($name)
    if ($null -eq $ctrl) {
        throw "XAML control '$name' failed to resolve."
    }
    $UI[$name] = $ctrl
}

$script:CurrentLang = 'ar'
$script:IsBusy = $false
$script:LauncherExe = $null
$script:GameExe = $null
$script:RebuildTimer = New-Object System.Windows.Threading.DispatcherTimer
$script:RebuildTimer.Interval = [TimeSpan]::FromSeconds(2)

function Set-BadgeStyle {
    param($Border, $TextBlock, [string]$Text, [string]$BgHex, [string]$FgHex)
    $TextBlock.Text = $Text
    $Border.Background = ([System.Windows.Media.BrushConverter]::new()).ConvertFromString($BgHex)
    $TextBlock.Foreground = ([System.Windows.Media.BrushConverter]::new()).ConvertFromString($FgHex)
}

function Set-DotColor {
    param($Ellipse, [string]$Hex)
    $Ellipse.Fill = ([System.Windows.Media.BrushConverter]::new()).ConvertFromString($Hex)
}

function Apply-Language {
    param([string]$Lang)
    $script:CurrentLang = $Lang
    $t = $Strings[$Lang]

    $Window.FlowDirection = if ($Lang -eq 'ar') {
        [System.Windows.FlowDirection]::RightToLeft
    } else {
        [System.Windows.FlowDirection]::LeftToRight
    }
    $Window.Title                 = $t.Title
    $UI.TxtTitle.Text             = $t.Title
    $UI.TxtSubtitle.Text          = $t.Subtitle
    $UI.BtnLangToggle.Content     = $t.LangBtn
    $UI.TxtPathsHeader.Text       = $t.PathsHeader
    $UI.TxtBuildLabel.Text        = $t.BuildLabel
    $UI.BtnBrowseBuild.Content    = $t.Browse
    $UI.TxtPatchLabel.Text        = $t.PatchLabel
    $UI.BtnBrowsePatch.Content    = $t.Browse
    $UI.TxtStatusHeader.Text      = $t.StatusHeader
    $UI.ChkSetEnUs.Content        = $t.ChkEnUs
    $UI.TxtGuideHeader.Text       = $t.GuideHeader
    $UI.TxtStep1.Text             = $t.Step1
    $UI.TxtStep2.Text             = $t.Step2
    $UI.TxtStep3.Text             = $t.Step3
    $UI.TxtNupTip.Text            = $t.NupTip
    $UI.BtnInstall.Content        = $t.BtnInstall
    $UI.BtnUninstall.Content      = $t.BtnUninstall
    $UI.BtnOpenLauncher.Content   = $t.BtnOpenLauncher
    $UI.BtnPlayGame.Content       = $t.BtnPlayGame
    $UI.TxtRebuildTitle.Text      = $t.RebuildTitle
    $UI.TxtRebuildWarn.Text       = $t.RebuildWarn
    $UI.TxtRebuildSteps.Text      = $t.RebuildSteps
    $UI.TxtWatcherBadge.Text      = $t.WatcherBadge
    $UI.ExpDetails.Header         = $t.DetailsHeader
    if (-not $script:IsBusy) {
        $UI.TxtOpStatus.Text = $t.ReadyStatus
    }
    Update-LiveState
}

function Update-LiveState {
    $t = $Strings[$script:CurrentLang]
    $buildPath = $UI.TxtBuildPath.Text.Trim()
    $patchPath = $UI.TxtPatchPath.Text.Trim()

    $buildValid = Test-LongshotBuildDir $buildPath
    $patchValid = Test-ArabicPatchDir $patchPath

    if ($buildValid) {
        Set-BadgeStyle $UI.BadgeBuildStatus $UI.TxtBuildStatus $t.ValidBuild '#1A3624' '#3FB950'
    } else {
        Set-BadgeStyle $UI.BadgeBuildStatus $UI.TxtBuildStatus $t.InvalidBuild '#382B14' '#F0B429'
    }

    if ($patchValid) {
        Set-BadgeStyle $UI.BadgePatchStatus $UI.TxtPatchStatus $t.ValidPatch '#1A3624' '#3FB950'
    } else {
        Set-BadgeStyle $UI.BadgePatchStatus $UI.TxtPatchStatus $t.InvalidPatch '#382B14' '#F0B429'
    }

    # Check longshot.exe process
    $running = @(Get-Process -Name 'longshot' -ErrorAction SilentlyContinue)
    if ($running.Count -gt 0) {
        Set-DotColor $UI.DotProcessState '#F0B429'
        $UI.TxtProcessState.Text = $t.GameRunning
        $UI.TxtProcessState.Foreground = ([System.Windows.Media.BrushConverter]::new()).ConvertFromString('#F0B429')
    } else {
        Set-DotColor $UI.DotProcessState '#3FB950'
        $UI.TxtProcessState.Text = $t.GameNotRunning
        $UI.TxtProcessState.Foreground = ([System.Windows.Media.BrushConverter]::new()).ConvertFromString('#9FB0AA')
    }

    # Check mod + exefs_patches.txt state and language.txt
    if ($buildValid) {
        $modDir    = Join-Path $buildPath 'mods\Arabic_OoT'
        $pchtxt    = Join-Path $modDir 'exefs\arabic_rtl.pchtxt'
        $patchesTx = Join-Path $buildPath 'exefs_patches.txt'
        $script:LauncherExe = Find-LongshotLauncherExe $buildPath
        $script:GameExe     = Find-GameExe $buildPath
        $UI.BtnOpenLauncher.IsEnabled = ($null -ne $script:LauncherExe)

        if (-not (Test-Path -LiteralPath $modDir -PathType Container)) {
            $script:RebuildTimer.Stop()
            Set-DotColor $UI.DotModState '#9FB0AA'
            $UI.TxtModState.Text = $t.ModNotInstalled
            $UI.PanelRebuildWarning.Visibility = [System.Windows.Visibility]::Collapsed
            $UI.BtnPlayGame.Visibility = [System.Windows.Visibility]::Collapsed
        } elseif ((Test-Path -LiteralPath $pchtxt -PathType Leaf) -and (Test-Path -LiteralPath $patchesTx -PathType Leaf) -and -not (Test-ArabicModDisabled $buildPath)) {
            $fnv = Get-Fnv32Hex $pchtxt
            $ptContent = Get-Content -LiteralPath $patchesTx -Raw -ErrorAction SilentlyContinue
            $pattern = '(?m)^Arabic_OoT\tarabic_rtl\.pchtxt\t' + [regex]::Escape($fnv) + '\tcode(?:\t|$)'
            if ($ptContent -match $pattern) {
                $script:RebuildTimer.Stop()
                Set-DotColor $UI.DotModState '#3FB950'
                $UI.TxtModState.Text = $t.ModActive
                $UI.PanelRebuildWarning.Visibility = [System.Windows.Visibility]::Collapsed
                $UI.BtnPlayGame.Visibility = if ($script:GameExe) { [System.Windows.Visibility]::Visible } else { [System.Windows.Visibility]::Collapsed }
            } else {
                Set-DotColor $UI.DotModState '#F0B429'
                $UI.TxtModState.Text = $t.ModNeedsRebuild
                $UI.PanelRebuildWarning.Visibility = [System.Windows.Visibility]::Visible
                $UI.BtnPlayGame.Visibility = [System.Windows.Visibility]::Collapsed
                if (-not $script:RebuildTimer.IsEnabled -and -not $DryRunTest) { $script:RebuildTimer.Start() }
            }
        } else {
            Set-DotColor $UI.DotModState '#F0B429'
            $UI.TxtModState.Text = $t.ModNeedsRebuild
            $UI.PanelRebuildWarning.Visibility = [System.Windows.Visibility]::Visible
            $UI.BtnPlayGame.Visibility = [System.Windows.Visibility]::Collapsed
            if (-not $script:RebuildTimer.IsEnabled -and -not $DryRunTest) { $script:RebuildTimer.Start() }
        }

        $langInfo = Get-LanguageFileStatus $buildPath
        if ($langInfo.NeedsEnUs) {
            $UI.PanelLanguageWarning.Visibility = [System.Windows.Visibility]::Visible
            $UI.TxtLanguageWarn.Text = ($t.LangWarnFormat -f $langInfo.ActiveLang)
        } else {
            $UI.PanelLanguageWarning.Visibility = [System.Windows.Visibility]::Collapsed
        }
    } else {
        $script:RebuildTimer.Stop()
        Set-DotColor $UI.DotModState '#9FB0AA'
        $UI.TxtModState.Text = $t.ModNotInstalled
        $UI.PanelLanguageWarning.Visibility = [System.Windows.Visibility]::Collapsed
        $UI.PanelRebuildWarning.Visibility = [System.Windows.Visibility]::Collapsed
        $UI.BtnPlayGame.Visibility = [System.Windows.Visibility]::Collapsed
        $script:LauncherExe = $null
        $script:GameExe = $null
        $UI.BtnOpenLauncher.IsEnabled = $false
    }

    if (-not $script:IsBusy) {
        $UI.BtnInstall.IsEnabled   = ($buildValid -and $patchValid)
        $UI.BtnUninstall.IsEnabled = $buildValid
    }
}

function Append-LogLine {
    param([string]$Line)
    $UI.TxtLog.AppendText($Line + [Environment]::NewLine)
    $UI.TxtLog.ScrollToEnd()
}

function Invoke-ScriptWithStreaming {
    param(
        [string]$ScriptPath,
        [string[]]$ScriptArgs
    )
    $t = $Strings[$script:CurrentLang]
    $script:IsBusy = $true
    $UI.BtnInstall.IsEnabled      = $false
    $UI.BtnUninstall.IsEnabled    = $false
    $UI.BtnBrowseBuild.IsEnabled  = $false
    $UI.BtnBrowsePatch.IsEnabled  = $false
    $UI.ProgBar.IsIndeterminate   = $false
    $UI.ProgBar.Value             = 10
    $UI.TxtOpStatus.Text          = $t.WorkingStatus
    $UI.ExpDetails.IsExpanded     = $true
    $UI.TxtLog.Clear()

    $argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"' + $ScriptPath + '"')) + $ScriptArgs
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName               = 'powershell.exe'
    $psi.Arguments              = ($argList -join ' ')
    $psi.UseShellExecute        = $false
    $psi.CreateNoWindow         = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError  = $true
    $psi.StandardOutputEncoding = [System.Text.Encoding]::UTF8
    $psi.StandardErrorEncoding  = [System.Text.Encoding]::UTF8

    $proc = New-Object System.Diagnostics.Process
    $proc.StartInfo = $psi
    [void]$proc.Start()

    $outTask = $proc.StandardOutput.ReadLineAsync()
    $errTask = $proc.StandardError.ReadLineAsync()
    $stepCount = 0

    while (-not $proc.HasExited -or -not $outTask.IsCompleted -or -not $errTask.IsCompleted) {
        if ($outTask.IsCompleted) {
            $line = $outTask.Result
            if ($null -ne $line) {
                Append-LogLine $line
                $stepCount++
                $UI.ProgBar.Value = [Math]::Min(95, 10 + ($stepCount * 6))
                $outTask = $proc.StandardOutput.ReadLineAsync()
            }
        }
        if ($errTask.IsCompleted) {
            $eline = $errTask.Result
            if ($null -ne $eline) {
                Append-LogLine ("[ERR] " + $eline)
                $errTask = $proc.StandardError.ReadLineAsync()
            }
        }
        [System.Windows.Threading.Dispatcher]::CurrentDispatcher.Invoke(
            [Action]{},
            [System.Windows.Threading.DispatcherPriority]::Background
        )
        Start-Sleep -Milliseconds 30
    }

    # Drain any remaining buffered lines
    while ($null -ne ($rem = $proc.StandardOutput.ReadLine())) { Append-LogLine $rem }
    while ($null -ne ($erem = $proc.StandardError.ReadLine())) { Append-LogLine ("[ERR] " + $erem) }

    $exitCode = $proc.ExitCode
    $proc.Dispose()

    $script:IsBusy = $false
    $UI.BtnBrowseBuild.IsEnabled = $true
    $UI.BtnBrowsePatch.IsEnabled = $true
    $UI.ProgBar.Value = if ($exitCode -eq 0) { 100 } else { 0 }
    $UI.TxtOpStatus.Text = if ($exitCode -eq 0) { $t.DoneSuccess } else { $t.DoneFail }
    $UI.TxtOpStatus.Foreground = ([System.Windows.Media.BrushConverter]::new()).ConvertFromString(
        $(if ($exitCode -eq 0) { '#3FB950' } else { '#F85149' })
    )
    Update-LiveState
    return $exitCode
}

# --- Wire Events ---
$UI.BtnLangToggle.Add_Click({
    $next = if ($script:CurrentLang -eq 'ar') { 'en' } else { 'ar' }
    Apply-Language $next
})

$UI.TxtBuildPath.Add_TextChanged({ Update-LiveState })
$UI.TxtPatchPath.Add_TextChanged({ Update-LiveState })

$UI.BtnBrowseBuild.Add_Click({
    $t = $Strings[$script:CurrentLang]
    $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
    $dlg.Description = $t.BrowseBuildDesc
    if (Test-Path -LiteralPath $UI.TxtBuildPath.Text) { $dlg.SelectedPath = $UI.TxtBuildPath.Text }
    if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
        $UI.TxtBuildPath.Text = $dlg.SelectedPath
    }
})

$UI.BtnBrowsePatch.Add_Click({
    $t = $Strings[$script:CurrentLang]
    $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
    $dlg.Description = $t.BrowsePatchDesc
    if (Test-Path -LiteralPath $UI.TxtPatchPath.Text) { $dlg.SelectedPath = $UI.TxtPatchPath.Text }
    if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
        $UI.TxtPatchPath.Text = $dlg.SelectedPath
    }
})

$UI.BtnInstall.Add_Click({
    $buildPath = $UI.TxtBuildPath.Text.Trim()
    $patchPath = $UI.TxtPatchPath.Text.Trim()
    $installScript = Join-Path $PSScriptRoot 'Install-Arabic-Longshot.ps1'

    if ($UI.PanelLanguageWarning.Visibility -eq [System.Windows.Visibility]::Visible -and $UI.ChkSetEnUs.IsChecked) {
        $langInfo = Get-LanguageFileStatus $buildPath
        if ($langInfo.Exists) { Set-LanguageFileEnUs $langInfo.FilePath }
    }

    $argsList = @('-LongshotBuild', ('"' + $buildPath + '"'), '-PatchDir', ('"' + $patchPath + '"'))
    [void](Invoke-ScriptWithStreaming -ScriptPath $installScript -ScriptArgs $argsList)
})

$UI.BtnUninstall.Add_Click({
    $buildPath = $UI.TxtBuildPath.Text.Trim()
    $uninstallScript = Join-Path $PSScriptRoot 'Uninstall-Arabic-Longshot.ps1'
    $argsList = @('-LongshotBuild', ('"' + $buildPath + '"'))
    [void](Invoke-ScriptWithStreaming -ScriptPath $uninstallScript -ScriptArgs $argsList)
})

$UI.BtnOpenLauncher.Add_Click({
    if ($script:LauncherExe -and (Test-Path -LiteralPath $script:LauncherExe -PathType Leaf)) {
        Start-Process -FilePath $script:LauncherExe
    }
})

$UI.BtnPlayGame.Add_Click({
    if ($script:GameExe -and (Test-Path -LiteralPath $script:GameExe -PathType Leaf)) {
        Start-Process -FilePath $script:GameExe -WorkingDirectory (Split-Path -Parent $script:GameExe)
    }
})

$script:RebuildTimer.Add_Tick({
    if (-not $script:IsBusy) { Update-LiveState }
})

$Window.Add_Closing({
    $script:RebuildTimer.Stop()
})

# --- Initial Populate ---
$UI.TxtBuildPath.Text = if ($LongshotBuild) { $LongshotBuild } else { Find-LongshotBuild }
$UI.TxtPatchPath.Text = if ($PatchDir) { $PatchDir } else { Find-ArabicPatchDir }
Apply-Language 'ar'

if ($DryRunTest) {
    # Exercise English toggle as well to verify all strings & FlowDirection switch cleanly
    Apply-Language 'en'
    Apply-Language 'ar'
    $arCheck = ($UI.TxtTitle.Text -match '[\u0600-\u06FF]')
    Write-Output "DRY_RUN_OK: Controls=$($UI.Count), ArabicPresent=$arCheck, FlowDir=$($Window.FlowDirection), BuildDetected=$($UI.TxtBuildPath.Text), PatchDetected=$($UI.TxtPatchPath.Text)"
    exit 0
}

[void]$Window.ShowDialog()
