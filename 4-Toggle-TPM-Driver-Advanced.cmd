@echo off
setlocal
title Ryzen fTPM Stutter Mitigation - Tier 2 TPM Driver (Advanced)
set "PS_BIN=powershell.exe"
where pwsh.exe >nul 2>&1 && set "PS_BIN=pwsh.exe"
echo ====================================================================
echo  Tier 2 (Advanced): Reversible TPM Driver Toggle (Services\TPM)
echo ====================================================================
echo  Stops kernel cng.sys periodic TPM RNG polling on pre-AGESA 1.2.0.7
echo  laptops (100%% cure). Zero BIOS modding, zero system-file renaming.
echo.
echo  WARNING before disabling TPM:
echo    - BitLocker MUST be OFF (script checks and aborts if active)
echo    - Verify password login via Win+L first (turn off Passwordless)
echo    - TPM-dependent anti-cheat (e.g. Valorant) and old TPM passkeys
echo      will not work while disabled (PIN/Fingerprint can be re-enrolled)
echo.
echo Choose action:
echo   [1] Check TPM Status and BitLocker Safety (Read-Only, Recommended first)
echo   [2] Disable TPM Driver (Start=4, requires reboot - 100%% stutter cure)
echo   [3] Restore Default TPM Driver (Start=3, requires reboot)
echo.
set /p "CHOICE=Enter 1, 2, or 3 [default 1]: "
set "PS_SCRIPT=%~dp0scripts\Set-TpmDriverState.ps1"
if "%CHOICE%"=="2" goto :disable
if "%CHOICE%"=="3" goto :enable
%PS_BIN% -NoProfile -ExecutionPolicy Bypass -File "%PS_SCRIPT%" -Action Status
echo.
pause
exit /b 0
:disable
echo Requesting Administrator permission to set Services\TPM Start=4...
%PS_BIN% -NoProfile -Command "$q=[char]34; $f=$env:PS_SCRIPT; $b=$env:PS_BIN; $a='-NoExit -NoProfile -ExecutionPolicy Bypass -File '+$q+$f+$q+' -Action Disable'; Start-Process $b -Verb RunAs -Wait -ArgumentList $a"
if errorlevel 1 pause
exit /b 0
:enable
echo Requesting Administrator permission to restore Services\TPM Start=3...
%PS_BIN% -NoProfile -Command "$q=[char]34; $f=$env:PS_SCRIPT; $b=$env:PS_BIN; $a='-NoExit -NoProfile -ExecutionPolicy Bypass -File '+$q+$f+$q+' -Action Enable'; Start-Process $b -Verb RunAs -Wait -ArgumentList $a"
if errorlevel 1 pause
exit /b 0
