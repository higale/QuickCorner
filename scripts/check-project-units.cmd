@echo off
setlocal

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0check-project-units.ps1"
exit /b %errorlevel%
