@echo off
setlocal
title Ryzen fTPM Stutter Mitigation - Apply

echo ====================================================================
echo  AMD Ryzen 5000 fTPM Stutter Mitigation (WebView2 / Edge OneAuth)
echo ====================================================================
echo.
echo Choose mitigation level:
echo   [1] Standard (Recommended): Edge + WebView2 HKLM policies only
echo       (Preserves Microsoft Account ^& Edge bookmark/password sync)
echo   [2] Full: Standard + disable CloudContent / Store auto-download / Search cloud
echo.
set /p "CHOICE=Enter 1 or 2 [default 1]: "

set "EXTRA="
if "%CHOICE%"=="2" set "EXTRA=-IncludeSystemPolicies"

echo.
echo Requesting Administrator permission to write HKLM policy keys...
powershell -NoProfile -Command ^
  "Start-Process powershell.exe -Verb RunAs -Wait -ArgumentList '-NoProfile -ExecutionPolicy Bypass -Command \"& ''%~dp0scripts\Apply-WebView2Mitigation.ps1'' %EXTRA%; Write-Host ''''; Read-Host ''Press Enter to close''\"'"
