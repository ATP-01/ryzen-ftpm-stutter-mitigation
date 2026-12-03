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
if "%CHOICE%"=="2" set "EXTRA= -IncludeSystemPolicies"
echo.
echo Requesting Administrator permission to write HKLM policy keys...
set "PS_SCRIPT=%~dp0scripts\Apply-WebView2Mitigation.ps1"
powershell -NoProfile -Command "$q=[char]34; $f=$env:PS_SCRIPT; $e=$env:EXTRA; $a='-NoExit -NoProfile -ExecutionPolicy Bypass -File '+$q+$f+$q+$e; Start-Process powershell.exe -Verb RunAs -Wait -ArgumentList $a"
if errorlevel 1 pause
