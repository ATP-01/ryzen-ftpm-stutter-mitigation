@echo off
setlocal
title Ryzen fTPM Stutter Mitigation - Verify

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\Verify-Mitigation.ps1"
echo.
pause
