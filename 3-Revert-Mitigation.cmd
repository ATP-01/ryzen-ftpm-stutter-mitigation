@echo off
setlocal
title Ryzen fTPM Stutter Mitigation - Rollback
echo ====================================================================
echo  Revert All AMD Ryzen fTPM Stutter Mitigation Policies
echo ====================================================================
echo.
echo Requesting Administrator permission to remove HKLM policy keys...
set "PS_SCRIPT=%~dp0scripts\Revert-WebView2Mitigation.ps1"
powershell -NoProfile -Command "$q=[char]34; $f=$env:PS_SCRIPT; $a='-NoExit -NoProfile -ExecutionPolicy Bypass -File '+$q+$f+$q+' -IncludeSystemPolicies'; Start-Process powershell.exe -Verb RunAs -Wait -ArgumentList $a"
if errorlevel 1 pause
