@echo off
setlocal
chcp 65001 >nul
set "CODEXMENU_SCRIPT=%~dp0codexmenu-main.ps1"
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%CODEXMENU_SCRIPT%" %*
exit /b %ERRORLEVEL%
