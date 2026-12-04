<div align="center">

# Hesham Arabic Translation Fix for OoT Longshot Recomp

*Native Right-to-Left (RTL) fix & bilingual installer for The Legend of Zelda: Ocarina of Time (Switch 2) on Longshot PC Recompiler.*

**English** • [العربية](README.ar.md)

[![Latest Release](https://img.shields.io/github/v/release/MrCaRaS/oot-longshot-arabic?style=flat-square&color=blue&label=Latest%20Release)](https://github.com/MrCaRaS/oot-longshot-arabic/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/MrCaRaS/oot-longshot-arabic/total?style=flat-square&color=success&label=Downloads)](https://github.com/MrCaRaS/oot-longshot-arabic/releases)
[![License](https://img.shields.io/github/license/MrCaRaS/oot-longshot-arabic?style=flat-square)](LICENSE)
[![Platform](https://img.shields.io/badge/Platform-Windows%20x64-0078D6?style=flat-square)](https://github.com/MrCaRaS/oot-longshot-arabic)
[![Longshot](https://img.shields.io/badge/Longshot-v3.2.0%2B-D4AF37?style=flat-square)](https://github.com/MrCaRaS/oot-longshot-arabic)

### [Download Latest Release (`OOT-Longshot-Arabic-v1.1.0.zip`)](https://github.com/MrCaRaS/oot-longshot-arabic/releases/latest)

</div>

---

> [!IMPORTANT]
> **Keep your base `.nup` clean!**  
> Do **NOT** run `Arabic_Hesham_Zelda_OoT\Install.bat` on your `.nup` ROM. Longshot requires an unmodified base `.nup` (v1.1.1) to build cleanly. If you already patched your `.nup`, run Hesham's `Uninstall.bat` first to restore it before using Longshot.

---

## Compatibility Matrix

| Component | Supported Target |
|---|---|
| **Game** | The Legend of Zelda: Ocarina of Time (Switch 2) — **v1.1.1** |
| **Recompiler / Port** | **Longshot** `v3.2.0+` |
| **Operating System** | **Windows 10 / 11 (x64)** |
| **Save Data** | **100% untouched** (`LongshotLauncher-data\user\save` is never modified) |

---

## Quick Start (3 Steps)

1. **Get Hesham's Official Arabic Patch:**  
   Download the Arabic translation package from **[arabichesham.com](https://arabichesham.com/games/the-legend-of-zelda-ocarina-of-time)** and extract it locally (so `tools\patch.json` and `data\` are present).
2. **Launch the Bilingual Installer:**  
   Download **`OOT-Longshot-Arabic-v1.1.0.zip`** from [Releases](https://github.com/MrCaRaS/oot-longshot-arabic/releases/latest), extract it, and double-click **`Launch-GUI.bat`**.  
   *(If Windows SmartScreen warns on first run, click **More info** → **Run anyway**.)*
3. **Install & Rebuild Once:**  
   Click **Install Arabic Mod** → click **Open Longshot Launcher** → click **Rebuild** once → wait for the **Live Rebuild Watcher** to turn green (**RTL Active — Ready to Play!**) → click **Play Game**!

---

## Alternative CLI Usage

Prefer command-line scripts or batch automation?

- **Install:** Double-click **`Install.bat`** (or run `.\Install-Arabic-Longshot.ps1` in PowerShell), then open Longshot Launcher and click **Rebuild** once.
- **Uninstall:** Double-click **`Uninstall.bat`** (or run `.\Uninstall-Arabic-Longshot.ps1`, or click **Uninstall** in the GUI) to remove `mods\Arabic_OoT\`, then click **Rebuild** once in Longshot Launcher to revert the ExeFS RTL patch from the game build.

---

## Building Standalone Portable EXE (For Developers)

If you want to compile a self-contained binary delta installer (`Arabic Installer.exe`) from your verified local build and extracted patch folder:

```powershell
python portable\build.py `
  --build "<path-to-Longshot-build>" `
  --translation "<path-to-Arabic_Hesham_Zelda_OoT>" `
  --zstd-dll "<path-to-libzstd.dll>" `
  --zstd-license "<path-to-Zstandard-LICENSE.txt>" `
  --output "dist\OOT-Arabic-Portable-v1.3.0-win-x64.zip"
```

Requires Python (`zstandard` package) and .NET Framework 4 (`csc.exe`). The resulting archive embeds zstd binary deltas rather than copyrighted game files.

---

## How the RTL Fix Works

Longshot translates Switch 2 machine code ahead-of-time into `longshot.exe`, so it cannot load raw modded `exefs\main` NSO binaries at runtime—it only compiles `.ips` / `.pchtxt` ExeFS patches placed inside `mods\<ModName>\exefs\` during **Rebuild**, alongside RomFS overrides in `mods\<ModName>\romfs\`.

```mermaid
flowchart LR
    A["Baseline .longshot_exefs/main"] --> C["NSO0 .text Diff"]
    B["Arabic_Hesham_Zelda_OoT/data/main"] --> C
    C --> D["mods/Arabic_OoT/exefs/arabic_rtl.pchtxt"]
    E["8 RomFS Assets + patch.json SHA-256"] --> F["mods/Arabic_OoT/romfs/"]
    D --> G["Longshot Launcher Rebuild"]
    F --> H["longshot.exe Runtime"]
    G --> H
```

This installer automates everything cleanly:
1. Places and SHA-256 verifies all 8 localized RomFS files (`Font2`, `Mals`, `System\Resource`, `UI\Layout2Archive`) under `mods\Arabic_OoT\romfs\`.
2. Diffs your local baseline `.longshot_exefs\main` against `Arabic_Hesham_Zelda_OoT\data\main` `.text` segments (verifying `NSO0` magic and matching `Module ID`) to generate `mods\Arabic_OoT\exefs\arabic_rtl.pchtxt` (3-byte hook + RTL code cave).
3. Sets `language.txt` to `en-US` and auto-enables `local/Arabic_OoT` in `mods.json`, then watches `exefs_patches.txt` in real time until **Rebuild** finishes.

---

## Troubleshooting & FAQ

- **The game still shows English text:**  
  Longshot only loads `USen.Product.110.sarc.zs` when the game language is `en-US`. Make sure `language.txt` in your Longshot build folder is set to `en-US` (the GUI checks this automatically and provides a one-click fix).
- **Arabic letters are reversed or disconnected (`ةعباتم`):**  
  `arabic_rtl.pchtxt` has not been compiled into the game build yet. Open **Longshot Launcher**, ensure `Arabic_OoT` is enabled, and click **Rebuild** once.
- **Are my save files safe?**  
  Yes. This tool only writes inside `<LongshotBuild>\mods\Arabic_OoT\` (plus `language.txt` and enabling `local/Arabic_OoT` in `mods.json`). Your saves in `LongshotLauncher-data\user\save` are never modified or deleted.
- **Should I patch my `.nup` file?**  
  No—always keep your `.nup` unmodified. Longshot expects a clean Switch 2 `v1.1.1` `.nup`.

---

## Credits & Disclaimer

- **Arabic Localization & RTL Patch:** **[Hesham (Arabic Hesham)](https://arabichesham.com/games/the-legend-of-zelda-ocarina-of-time)** — Arabic translation, fonts, UI textures, and original RTL ExeFS code cave.
- **Longshot PC Recompiler & Launcher:** **MagicBeanDev** and the Longshot contributors.
- **Disclaimer:** This repository is an independent, MIT-licensed installer utility. **Zero copyrighted game files or translation assets are hosted or distributed in this repository.**
