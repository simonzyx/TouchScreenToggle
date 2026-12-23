@echo off
rem TouchScreenToggle launcher - author: simonzyx - MIT
rem Double-click to toggle. Pass arguments through, e.g.:
rem   TouchScreenToggle.bat -Action Status
rem   TouchScreenToggle.bat -Version
setlocal
set "PS1=%~dp0TouchScreenToggle.ps1"
set "VER="
for /f "tokens=2 delims='" %%v in ('findstr /c:"$script:Version = " "%PS1%"') do set "VER=%%v"
rem -Version: print the version parsed from the .ps1 and exit, no elevation
if /i "%~1"=="-Version" (
    echo TouchScreenToggle v%VER%
    goto :eof
)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%PS1%" %*
if errorlevel 1 pause
endlocal
