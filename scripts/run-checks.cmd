@echo off
setlocal
set "SCRIPT_DIR=%~dp0"

set "RUN_RELEASE_BUILD=0"
set "RUN_DEBUG_BUILD=0"

:parse_args
if "%~1"=="" goto args_done
if /i "%~1"=="build" (
    set "RUN_RELEASE_BUILD=1"
    shift
    goto parse_args
)
if /i "%~1"=="release" (
    set "RUN_RELEASE_BUILD=1"
    shift
    goto parse_args
)
if /i "%~1"=="debug" (
    set "RUN_DEBUG_BUILD=1"
    shift
    goto parse_args
)
if /i "%~1"=="all" (
    set "RUN_RELEASE_BUILD=1"
    set "RUN_DEBUG_BUILD=1"
    shift
    goto parse_args
)

echo [ERROR] Unknown argument: %~1
echo Usage: %~nx0 [build^|release^|debug^|all]
exit /b 2

:args_done
echo [INFO] Checking project unit registration
call "%SCRIPT_DIR%check-project-units.cmd"
if errorlevel 1 exit /b 1

if "%RUN_RELEASE_BUILD%"=="1" (
    echo.
    echo [INFO] Building Release Win64
    call "%SCRIPT_DIR%..\build.cmd" Release Win64
    if errorlevel 1 exit /b 1
)

if "%RUN_DEBUG_BUILD%"=="1" (
    echo.
    echo [INFO] Building Debug Win64
    call "%SCRIPT_DIR%..\build.cmd" Debug Win64
    if errorlevel 1 exit /b 1
)

echo.
echo [OK] Checks completed.
exit /b 0
