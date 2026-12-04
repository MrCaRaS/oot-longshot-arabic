# Changelog

## v1.1.0 (Script GUI) & Portable v1.3.0 — 2026-12-05
- Added **Standalone Portable Installer (`portable/` -> `OOT-Arabic-Portable-v1.3.0-win-x64.zip`)**:
  - Self-contained delta installer (`Arabic Installer.exe` + `libzstd.dll`) requiring no separate `Arabic_Hesham_Zelda_OoT` download.
  - Bilingual (Arabic RTL default + English LTR toggle) WPF UI.
  - Automatic Longshot build detection across drives `C:`–`F:` and user profile folders.
  - Auto-enables `local/Arabic_OoT` in `mods.json` / `longshot_mods.txt`.
  - Prominent Step 2 Rebuild warning card + live 2-second `DispatcherTimer` watcher + **Open Longshot Launcher** and **Play Game** buttons.
  - Added `--uninstall` CLI mode & GUI **Uninstall** button, dynamic FNV-1a verification, and `--dry-run` check.
- Upgraded **Script GUI & CLI (`v1.1.0` -> `OOT-Longshot-Arabic-v1.1.0.zip`)**:
  - Added auto-enable `local/Arabic_OoT` in `Install-Arabic-Longshot.ps1`.
  - Added prominent Step 2 RTL warning banner, live 2-second `DispatcherTimer` Rebuild watcher, and **Play Game** button to `OOT-Arabic-GUI.ps1`.

## v1.0.0 — 2026-12-04
- Initial public release of `OOT-Longshot-Arabic`.
- Bilingual (Arabic RTL / English LTR) Hyrule-themed WPF GUI (`OOT-Arabic-GUI.ps1` + `Launch-GUI.bat`).
- Pure PowerShell 5.1 / inline C# CLI installer and uninstaller (`Install-Arabic-Longshot.ps1`, `Uninstall-Arabic-Longshot.ps1`, `Install.bat`, `Uninstall.bat`) with zero Python dependency for end users.
- Automatic RomFS placement and SHA-256 verification against `tools\patch.json`, plus dynamic NSO0 `.text` diffing to generate `exefs\arabic_rtl.pchtxt`.
