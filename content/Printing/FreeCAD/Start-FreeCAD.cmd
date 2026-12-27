@echo off
setlocal
if not exist "%~dp0data" mkdir "%~dp0data"
set "FREECAD_USER_HOME=%~dp0data"
start "" "%~dp0bin\freecad.exe" %*
endlocal
