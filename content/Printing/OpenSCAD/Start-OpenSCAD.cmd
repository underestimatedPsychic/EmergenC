@echo off
setlocal
if not exist "%~dp0data\localappdata" mkdir "%~dp0data\localappdata"
set "LOCALAPPDATA=%~dp0data\localappdata"
start "" "%~dp0openscad.exe" %*
endlocal
