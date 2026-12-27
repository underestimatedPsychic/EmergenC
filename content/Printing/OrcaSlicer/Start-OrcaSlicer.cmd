@echo off
setlocal
if not exist "%~dp0data_dir" mkdir "%~dp0data_dir"
if not exist "%~dp0data_dir\EBWebView" mkdir "%~dp0data_dir\EBWebView"
set "WEBVIEW2_USER_DATA_FOLDER=%~dp0data_dir\EBWebView"
start "" "%~dp0orca-slicer.exe" --datadir "%~dp0data_dir" %*
endlocal
