@echo off
setlocal
title Ryzen fTPM Stutter Mitigation - Tier 1 Apply
set "PS_BIN=powershell.exe"
where pwsh.exe >nul 2>&1 && set "PS_BIN=pwsh.exe"
echo ====================================================================
echo  Tier 1: AMD Ryzen 5000 fTPM Mitigation (WebView2 / Edge OneAuth)
echo ====================================================================
echo.
echo Choose mitigation level:
echo   [1] Standard (Recommended): Edge + WebView2 HKLM policies only
echo       (Keeps TPM 2.0, BitLocker, Passkeys, Anti-Cheat, Edge Sync)
echo   [2] Full: Standard + disable CloudContent / Store auto-download / Search cloud
echo.
set /p "CHOICE=Enter 1 or 2 [default 1]: "
set "EXTRA="
if "%CHOICE%"=="2" set "EXTRA= -IncludeSystemPolicies"
echo.
echo Requesting Administrator permission to write HKLM policy keys...
set "PS_SCRIPT=%~dp0scripts\Apply-WebView2Mitigation.ps1"
%PS_BIN% -NoProfile -Command "$q=[char]34; $f=$env:PS_SCRIPT; $e=$env:EXTRA; $b=$env:PS_BIN; $a='-NoExit -NoProfile -ExecutionPolicy Bypass -File '+$q+$f+$q+$e; Start-Process $b -Verb RunAs -Wait -ArgumentList $a"
if errorlevel 1 pause
