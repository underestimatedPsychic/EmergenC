@echo off
setlocal
rem Extract the llama.cpp zips in AI\llama.cpp into cpu\, cuda\ and vulkan\ next to them.
rem Uses the built-in .NET zip classes (Windows PowerShell 5.1 compatible), so it works
rem offline with no extra tools. (Expand-Archive -Force fails on 5.1 with a missing
rem ExtractToDirectory overload, and tar.exe cannot restore the zip timestamps on exFAT.)
set "BASE=%~dp0llama.cpp"
if not exist "%BASE%" (
  echo llama.cpp folder not found: "%BASE%"
  exit /b 1
)
set "FOUND=0"
for %%F in ("%BASE%\llama-b*-bin-win-cpu-x64.zip") do (
  set "FOUND=1"
  call :extract "%%~fF" "%BASE%\cpu"
  if errorlevel 1 exit /b 1
)
for %%F in ("%BASE%\llama-b*-bin-win-vulkan-x64.zip") do (
  set "FOUND=1"
  call :extract "%%~fF" "%BASE%\vulkan"
  if errorlevel 1 exit /b 1
)
for %%F in ("%BASE%\llama-b*-bin-win-cuda-*-x64.zip") do (
  set "FOUND=1"
  call :extract "%%~fF" "%BASE%\cuda"
  if errorlevel 1 exit /b 1
)
for %%F in ("%BASE%\cudart-llama-bin-win-cuda-*-x64.zip") do (
  set "FOUND=1"
  call :extract "%%~fF" "%BASE%\cuda"
  if errorlevel 1 exit /b 1
)
if "%FOUND%"=="0" (
  echo No llama.cpp zip files found in "%BASE%".
  exit /b 1
)
echo Done. llama-server.exe is under "%BASE%\cpu", "%BASE%\cuda" or "%BASE%\vulkan".
exit /b 0

:extract
if not exist "%~2" mkdir "%~2"
echo Extracting %~nx1 to %~2 ...
powershell -NoProfile -ExecutionPolicy Bypass -Command "$ErrorActionPreference='Stop'; Add-Type -AssemblyName System.IO.Compression.FileSystem; $zip=[System.IO.Compression.ZipFile]::OpenRead('%~1'); try { foreach ($e in $zip.Entries) { if (-not $e.Name) { continue }; $p = Join-Path '%~2' $e.FullName; $parent = Split-Path -Parent $p; if (-not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Force -Path $parent | Out-Null }; [System.IO.Compression.ZipFileExtensions]::ExtractToFile($e, $p, $true) } } finally { $zip.Dispose() }"
if errorlevel 1 (
  echo Failed to extract %~nx1
  exit /b 1
)
exit /b 0
