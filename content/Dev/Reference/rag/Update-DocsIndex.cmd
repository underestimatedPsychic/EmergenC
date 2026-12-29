@echo off
setlocal
set "PY=%EMERGENC_PYTHON%"
if not defined PY set "PY=%~dp0..\..\Python\python.exe"
if not exist "%PY%" (
  echo Portable Python not found at "%PY%".
  echo Open Start-DevShell.cmd first, or set EMERGENC_PYTHON to python.exe.
  exit /b 1
)
"%PY%" "%~dp0mcp-docs-server.py" --update-index %*
exit /b %ERRORLEVEL%
