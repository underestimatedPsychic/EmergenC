@echo off
setlocal
if not exist "%~dp0data\config" mkdir "%~dp0data\config"
if not exist "%~dp0data\scripts" mkdir "%~dp0data\scripts"
if not exist "%~dp0data\datafiles" mkdir "%~dp0data\datafiles"
if not exist "%~dp0data\extensions" mkdir "%~dp0data\extensions"
set "BLENDER_USER_CONFIG=%~dp0data\config"
set "BLENDER_USER_SCRIPTS=%~dp0data\scripts"
set "BLENDER_USER_DATAFILES=%~dp0data\datafiles"
set "BLENDER_USER_EXTENSIONS=%~dp0data\extensions"
start "" "%~dp0blender.exe" %*
endlocal
