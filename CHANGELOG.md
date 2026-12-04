# Changelog

## v1.0.0 — 2026-12-04
- Initial public release of the Longshot Arabic Mod Installer (`OOT-Longshot-Arabic`).
- Bilingual (Arabic RTL / English LTR) Hyrule-themed WPF GUI (`OOT-Arabic-GUI.ps1` + `Launch-GUI.bat`).
- Pure PowerShell 5.1 / inline C# CLI installer and uninstaller (`Install-Arabic-Longshot.ps1`, `Uninstall-Arabic-Longshot.ps1`, `Install.bat`, `Uninstall.bat`) with zero Python dependency for end users.
- Automatic RomFS placement and SHA-256 verification against `tools\patch.json`.
- Dynamic NSO0 `.text` diffing to generate Longshot-compatible `exefs\arabic_rtl.pchtxt`.
- Multi-drive auto-detection for Longshot builds (`C:`–`F:`) and `Arabic_Hesham_Zelda_OoT`, `language.txt` `en-US` pre-flight check, live mod/rebuild status detection, and release zip packager (`tools\Build-ReleaseZip.ps1`).
