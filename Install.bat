@echo off
setlocal
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Install-Arabic-Longshot.ps1" %*
echo.
pause
