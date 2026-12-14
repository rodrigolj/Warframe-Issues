@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0add-image.ps1" %*
exit /b %ERRORLEVEL%
