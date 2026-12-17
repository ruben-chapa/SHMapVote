@echo off
setlocal
set "SCRIPT_DIR=%~dp0"
if "%~1"=="" (
    powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%add_maps.ps1"
    echo.
    pause
) else (
    powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%add_maps.ps1" %*
)
endlocal
