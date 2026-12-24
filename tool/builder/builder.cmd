@echo off
where pwsh >nul 2>nul
if %ERRORLEVEL%==0 (
    pwsh -NoProfile -ExecutionPolicy Bypass -File "%~dp0builder.ps1" %*
) else (
    powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0builder.ps1" %*
)
