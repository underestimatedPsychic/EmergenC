@echo off
setlocal
set "HERE=%~dp0"
set "ARIA=%HERE%aria2\aria2c.exe"
if "%~1"=="" (
  echo Usage: Get-Torrent.cmd ^<magnet-uri-or-torrent-url^> [more items] [aria2 options]
  echo Example: Get-Torrent.cmd "magnet:?xt=urn:btih:43ad39be4370e4f15ce1086c0ab7b3bef2fd13e5"
  echo Files are saved to: "%HERE%Downloads"
  echo See Legal-Torrents.html for legal magnets; pass --seed-time=0 to stop seeding after download.
  exit /b 2
)
if not exist "%ARIA%" (
  echo aria2c.exe was not found at "%ARIA%".
  echo Install it from the Survival on a Stick repository with:
  echo   .\scripts\Update-SurvivalOnAStickPortableTools.ps1 -Destination ^<drive^>:\Torrents -Folder Torrents -Apply
  exit /b 1
)
if not exist "%HERE%Downloads" mkdir "%HERE%Downloads"
"%ARIA%" --dir="%HERE%Downloads" --continue=true --summary-interval=15 --seed-ratio=1.0 %*
