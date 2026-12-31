@echo off
setlocal EnableExtensions
set "HERE=%~dp0"
set "LOGDIR=%HERE%Logs"
if not exist "%LOGDIR%" mkdir "%LOGDIR%"
set "STAMP="
for /f "usebackq delims=" %%a in (`powershell -NoProfile -Command "Get-Date -Format yyyyMMdd-HHmmss" 2^>nul`) do set "STAMP=%%a"
if not defined STAMP set "STAMP=check"
set "OUT=%LOGDIR%\Net-Check-%STAMP%.txt"

echo Survival on a Stick Net-Check
echo Saving network diagnostics to:
echo   %OUT%
echo This takes about a minute; the window stays open until it finishes.
echo.

call :log "=== Survival on a Stick Net-Check ==="
call :log "Date: %date% %time%"
call :log "Host: %COMPUTERNAME%   User: %USERNAME%"
call :log ""

call :run "ver"
call :run "ipconfig /all"
call :run "netsh interface show interface"
call :run "netsh wlan show interfaces"
call :run "netsh wlan show networks mode=bssid"
call :run "route print -4"
call :run "arp -a"
call :run "getmac /v /fo list"
call :run "ping -n 2 127.0.0.1"

set "GATEWAY="
for /f "tokens=3" %%g in ('route print -4 ^| findstr /b /r /c:"[ ]*0\.0\.0\.0[ ]*0\.0\.0\.0"') do if not defined GATEWAY set "GATEWAY=%%g"
if defined GATEWAY call :run "ping -n 2 -w 1000 %GATEWAY%"

call :run "ping -n 2 -w 1000 1.1.1.1"
call :run "ping -n 2 -w 1000 8.8.8.8"
call :run "nslookup example.com"
call :run "nslookup example.com 1.1.1.1"
call :run "tracert -d -h 8 -w 1000 1.1.1.1"
call :run "curl -sS -m 8 -I https://example.com"
call :run "netstat -ano | findstr LISTENING"

call :log ""
call :log "=== End ==="
echo.
echo Done. Saved to:
echo   %OUT%
echo Open it in Notepad, or attach it when asking for help.
echo.
if not defined SURVIVALONASTICK_NO_PAUSE pause
exit /b 0

:log
if "%~1"=="" (
  >>"%OUT%" echo.
) else (
  >>"%OUT%" echo %~1
)
exit /b 0

:run
set "CMD=%~1"
>>"%OUT%" echo.
>>"%OUT%" echo ^> %CMD%
cmd /c "%CMD%" >>"%OUT%" 2>&1
exit /b 0
