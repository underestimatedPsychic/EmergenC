@echo off
setlocal
set "ROOT=%~dp0"
if exist "%ROOT%PowerShell\pwsh.exe" (
  "%ROOT%PowerShell\pwsh.exe" -NoLogo -NoExit -ExecutionPolicy Bypass -File "%ROOT%Start-DevShell.ps1" %*
) else (
  powershell.exe -NoLogo -NoExit -ExecutionPolicy Bypass -File "%ROOT%Start-DevShell.ps1" %*
)
