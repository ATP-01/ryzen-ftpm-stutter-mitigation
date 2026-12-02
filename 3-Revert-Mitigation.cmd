@echo off
setlocal
title Ryzen fTPM Stutter Mitigation - Rollback

echo ====================================================================
echo  Revert All AMD Ryzen fTPM Stutter Mitigation Policies
echo ====================================================================
echo.
echo Requesting Administrator permission to remove HKLM policy keys...
powershell -NoProfile -Command ^
  "Start-Process powershell.exe -Verb RunAs -Wait -ArgumentList '-NoProfile -ExecutionPolicy Bypass -Command \"& ''%~dp0scripts\Revert-WebView2Mitigation.ps1'' -IncludeSystemPolicies; Write-Host ''''; Read-Host ''Press Enter to close''\"'"
