@echo off
setlocal
title Ryzen fTPM Stutter Mitigation - Tier 1 Rollback
set "PS_BIN=powershell.exe"
where pwsh.exe >nul 2>&1 && set "PS_BIN=pwsh.exe"
echo ====================================================================
echo  Revert Tier 1 Edge / WebView2 / System Mitigation Policies
echo ====================================================================
echo.
echo Requesting Administrator permission to remove HKLM policy keys...
set "PS_SCRIPT=%~dp0scripts\Revert-WebView2Mitigation.ps1"
%PS_BIN% -NoProfile -Command "$q=[char]34; $f=$env:PS_SCRIPT; $b=$env:PS_BIN; $a='-NoExit -NoProfile -ExecutionPolicy Bypass -File '+$q+$f+$q+' -IncludeSystemPolicies'; Start-Process $b -Verb RunAs -Wait -ArgumentList $a"
if errorlevel 1 pause
