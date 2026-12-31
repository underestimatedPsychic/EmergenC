@echo off
setlocal EnableExtensions
set "HERE=%~dp0"
set "TOR=%HERE%tor-expert\tor\tor.exe"
set "TORDATA=%HERE%tor-expert\data"
set "DATADIR=%HERE%TorData"
if not exist "%TOR%" (
  echo The Tor expert bundle was not unpacked at "%TOR%".
  echo Install the Net pack tools from the Survival on a Stick repository with:
  echo   .\scripts\Update-SurvivalOnAStickPortableTools.ps1 -Destination ^<drive^>:\Net -Folder Net -Apply
  pause
  exit /b 1
)
if not exist "%DATADIR%" mkdir "%DATADIR%"
echo Starting Tor. Keep this window open while you use the proxy.
echo SOCKS5 proxy address: 127.0.0.1:9050
echo Point your browser or app at SOCKS5 127.0.0.1 port 9050 (DNS through the proxy).
echo Press Ctrl+C to stop Tor.
echo.
"%TOR%" --SocksPort 127.0.0.1:9050 --GeoIPFile "%TORDATA%\geoip" --GeoIPv6File "%TORDATA%\geoip6" --DataDirectory "%DATADIR%" --Log "notice file %DATADIR%\tor.log"
if errorlevel 1 pause
