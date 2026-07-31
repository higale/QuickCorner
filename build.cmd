@echo off
setlocal EnableExtensions EnableDelayedExpansion

:: Allow callers to provide BDS_ROOT; otherwise locate the latest RAD Studio.
if not defined BDS_ROOT (
    for /f "tokens=*" %%k in ('reg query "HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node\Embarcadero\BDS" 2^>nul') do (
        for /f "tokens=2,*" %%a in ('reg query "%%k" /v RootDir 2^>nul ^| findstr /i "RootDir"') do (
            set "BDS_ROOT=%%b"
        )
    )
)

if not defined BDS_ROOT (
    echo [ERROR] Embarcadero BDS not found. Set BDS_ROOT or install RAD Studio.
    exit /b 1
)

if not "!BDS_ROOT:~-1!"=="\" set "BDS_ROOT=!BDS_ROOT!\"
set "RSVARS=!BDS_ROOT!bin\rsvars.bat"
if not exist "!RSVARS!" (
    echo [ERROR] rsvars.bat not found: !RSVARS!
    exit /b 1
)

echo [INFO] Delphi: !BDS_ROOT!
call "!RSVARS!"
if errorlevel 1 exit /b %errorlevel%

set "CONFIG=%~1"
if not defined CONFIG set "CONFIG=Release"
set "PLATFORM=%~2"
if not defined PLATFORM set "PLATFORM=Win64"
set "TARGET=%~3"
if not defined TARGET set "TARGET=Build"
set "PROJ=%~dp0QuickCorner.dproj"

echo [INFO] Project:  %PROJ%
echo [INFO] Build:    Config=%CONFIG% Platform=%PLATFORM% Target=%TARGET%

msbuild "%PROJ%" /t:%TARGET% /p:Config=%CONFIG% /p:Platform=%PLATFORM% /p:ProjectName=QuickCorner /nologo /v:m
set "BUILD_EXIT=!errorlevel!"
if not "!BUILD_EXIT!"=="0" (
    echo [ERROR] Build failed, exit code: !BUILD_EXIT!
    exit /b !BUILD_EXIT!
)

echo [OK] Build succeeded.
exit /b 0
