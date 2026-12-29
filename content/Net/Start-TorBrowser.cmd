@echo off
setlocal EnableExtensions
set "HERE=%~dp0"
set "TB="
for %%P in (
  "%HERE%TorBrowser\Start Tor Browser.exe"
  "%HERE%TorBrowser\Browser\firefox.exe"
  "%HERE%TorBrowser\Tor Browser\Start Tor Browser.exe"
  "%HERE%TorBrowser\Tor Browser\Browser\firefox.exe"
  "%HERE%TorBrowser\TorBrowser\Browser\firefox.exe"
) do if not defined TB if exist "%%~P" set "TB=%%~P"
if not defined TB (
  echo Tor Browser was not found under "%HERE%TorBrowser".
  echo Run the pinned Tor Browser installer once and install it into:
  echo   %HERE%TorBrowser
  echo then run this launcher again. Installer file:
  echo   TorBrowser\tor-browser-windows-x86_64-portable-16.0.4.exe
  echo For a command-line SOCKS5 proxy use Start-TorProxy.cmd instead.
  pause
  exit /b 1
)
start "" "%TB%" %*
