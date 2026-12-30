@echo off
setlocal
set "SCRIPT=%~dp0scripts\faye-launcher.ps1"
set "HIDDEN=%~dp0scripts\faye-hidden.vbs"
if not exist "%SCRIPT%" (
    echo Error: Launcher script not found at "%SCRIPT%".
    pause
    exit /b 1
)
if not exist "%HIDDEN%" (
    echo Error: Hidden launcher shim not found at "%HIDDEN%".
    pause
    exit /b 1
)
start "" wscript.exe //nologo "%~dp0scripts\faye-hidden.vbs" "%SCRIPT%" %*
exit /b 0
