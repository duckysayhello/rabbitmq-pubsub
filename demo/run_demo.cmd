@echo off
cd /d "%~dp0"
start "" conhost.exe powershell -NoProfile -ExecutionPolicy Bypass -NoExit -File "%~dp0demo.ps1"
