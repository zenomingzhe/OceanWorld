@echo off
setlocal
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\launch.ps1" -Editor
if errorlevel 1 pause
