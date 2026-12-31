@echo off
setlocal EnableExtensions
rem Survival on a Stick - mount the vault and open it in File Explorer.
rem Double-click it: it asks Windows for administrator rights (VeraCrypt installs its
rem driver on the first mount) and then runs Mount-Vault.ps1 next to this file.

set "HERE=%~dp0"
set "SCRIPT=%HERE%Mount-Vault.ps1"
set "PS=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if not exist "%PS%" set "PS=powershell.exe"

if not exist "%SCRIPT%" (
  echo Mount-Vault.ps1 was not found next to this file:
  echo   %SCRIPT%
  pause
  exit /b 1
)

rem Administrator rights?
net session >nul 2>&1
if errorlevel 1 (
  echo Administrator rights are needed to mount the vault. Asking Windows...
  "%PS%" -NoProfile -ExecutionPolicy Bypass -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
  if errorlevel 1 (
    echo.
    echo The elevation prompt was cancelled.
    echo Right-click Mount-Vault.cmd and choose "Run as administrator".
    pause
  )
  exit /b 0
)

"%PS%" -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT%" %*
set "RC=%ERRORLEVEL%"
echo.
if not defined SURVIVALONASTICK_NO_PAUSE pause
exit /b %RC%
