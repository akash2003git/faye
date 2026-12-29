@echo off
setlocal
set "SCRIPT=%~dp0scripts\faye-launcher.ps1"
if not exist "%SCRIPT%" (
    echo Error: Launcher script not found at "%SCRIPT%".
    pause
    exit /b 1
)
where pwsh >nul 2>&1
if %ERRORLEVEL%==0 (
    start "" pwsh -NoProfile -STA -WindowStyle Hidden -ExecutionPolicy Bypass -File "%SCRIPT%" %*
) else (
    start "" powershell -NoProfile -STA -WindowStyle Hidden -ExecutionPolicy Bypass -File "%SCRIPT%" %*
)
exit /b 0
