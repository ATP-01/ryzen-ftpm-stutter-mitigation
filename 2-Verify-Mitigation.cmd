@echo off
setlocal
title Ryzen fTPM Stutter Mitigation - Verify
set "PS_BIN=powershell.exe"
where pwsh.exe >nul 2>&1 && set "PS_BIN=pwsh.exe"
%PS_BIN% -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\Verify-Mitigation.ps1"
echo.
pause
