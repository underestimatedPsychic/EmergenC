@echo off
setlocal
set "HERE=%~dp0"
set "QBT=%HERE%qBittorrent\qBittorrentPortable.exe"
if not exist "%QBT%" (
  echo qBittorrent Portable was not found at "%QBT%".
  echo Install it from the Survival on a Stick repository with:
  echo   .\scripts\Update-SurvivalOnAStickPortableTools.ps1 -Destination ^<drive^>:\Torrents -Folder Torrents -Apply
  pause
  exit /b 1
)
start "" "%QBT%" %*
