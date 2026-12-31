@echo off
setlocal EnableExtensions
set "HERE=%~dp0"
set "CADDY=%HERE%Caddy\caddy.exe"
if not exist "%CADDY%" (
  echo Caddy was not found at "%CADDY%".
  echo Install the Net pack tools from the Survival on a Stick repository with:
  echo   .\scripts\Update-SurvivalOnAStickPortableTools.ps1 -Destination ^<drive^>:\Net -Folder Net -Apply
  pause
  exit /b 1
)
set "ROOT=%~1"
if "%ROOT%"=="" set "ROOT=%HERE%.."
set "PORT=%~2"
if "%PORT%"=="" set "PORT=8080"
if not exist "%ROOT%\" (
  echo Folder not found: "%ROOT%"
  exit /b 2
)
for %%I in ("%ROOT%") do set "ROOT=%%~fI"

echo Serving folder: %ROOT%
echo.
echo Open one of these in a browser on this PC or another device on the same LAN:
echo   http://localhost:%PORT%/
for /f "tokens=2 delims=:" %%a in ('ipconfig ^| findstr /c:"IPv4 Address"') do (
  for /f "tokens=* delims= " %%b in ("%%a") do echo   http://%%b:%PORT%/
)
echo.
echo Read-only browsing of the folder; there is NO password. Use only on a trusted LAN.
echo Press Ctrl+C to stop, or close this window.
echo.
"%CADDY%" file-server --root "%ROOT%" --listen :%PORT% --browse
if errorlevel 1 pause
