<#
.SYNOPSIS
    Opens an offline development shell that uses the portable toolchains under this folder.

.DESCRIPTION
    Prepends the toolchains that are present (PowerShell, Python, Git, Node.js, .NET SDK,
    w64devkit, CMake, VS Code CLI) to PATH for this session and points tool caches
    (dotnet CLI/NuGet, pip, npm, Git HOME, PowerShell history) at .\Home so the host
    profile is not modified. Prints detected versions and leaves the session open.

    Nothing is installed and nothing outside this folder is written.

.EXAMPLE
    Double-click Start-DevShell.cmd (or run: powershell -ExecutionPolicy Bypass -File .\Start-DevShell.ps1)

.NOTES
    The caches and HOME folder created here live on the drive. Delete .\Home to reset them.
#>
[CmdletBinding()]
param()

$devRoot = $PSScriptRoot
$homeDir = Join-Path $devRoot 'Home'
if (-not (Test-Path -LiteralPath $homeDir)) { New-Item -ItemType Directory -Path $homeDir -Force | Out-Null }

$pathAdds = @(
    (Join-Path $devRoot 'w64devkit\bin'),
    (Join-Path $devRoot 'CMake\bin'),
    (Join-Path $devRoot 'dotnet'),
    (Join-Path $devRoot 'Node'),
    (Join-Path $devRoot 'Git\cmd'),
    (Join-Path $devRoot 'Git\bin'),
    (Join-Path $devRoot 'Git\usr\bin'),
    (Join-Path $devRoot 'Python'),
    (Join-Path $devRoot 'Python\Scripts'),
    (Join-Path $devRoot 'PowerShell'),
    (Join-Path $devRoot 'VSCode\bin')
)
foreach ($dir in $pathAdds) {
    if (Test-Path -LiteralPath $dir -PathType Container) { $env:PATH = $dir + ';' + $env:PATH }
}

$env:SURVIVALONASTICK_DEV = $devRoot
$pythonExe = Join-Path $devRoot 'Python\python.exe'
if (Test-Path -LiteralPath $pythonExe) {
    $env:SURVIVALONASTICK_PYTHON = $pythonExe
    $env:PYTHONDONTWRITEBYTECODE = '1'
    $env:PIP_CACHE_DIR = Join-Path $homeDir 'pip-cache'
    $env:PIP_DISABLE_PIP_VERSION_CHECK = '1'
}
if (Test-Path -LiteralPath (Join-Path $devRoot 'dotnet\dotnet.exe')) {
    $env:DOTNET_ROOT = Join-Path $devRoot 'dotnet'
    $env:DOTNET_CLI_TELEMETRY_OPTOUT = '1'
    $env:DOTNET_NOLOGO = '1'
    $env:DOTNET_SKIP_FIRST_TIME_EXPERIENCE = '1'
    $env:DOTNET_CLI_HOME = $homeDir
    $env:NUGET_PACKAGES = Join-Path $homeDir '.nuget\packages'
}
if (Test-Path -LiteralPath (Join-Path $devRoot 'Node\node.exe')) {
    $env:NPM_CONFIG_CACHE = Join-Path $homeDir 'npm-cache'
    $env:NPM_CONFIG_UPDATE_NOTIFIER = 'false'
    $env:NODE_REPL_HISTORY = Join-Path $homeDir 'node_repl_history'
}
$env:HOME = $homeDir

if (Get-Command -Name 'Set-PSReadLineOption' -ErrorAction SilentlyContinue) {
    try { Set-PSReadLineOption -HistorySavePath (Join-Path $homeDir 'pwsh_history.txt') } catch { }
}
try { $Host.UI.RawUI.WindowTitle = 'Survival on a Stick dev shell' } catch { }

Write-Host ''
Write-Host ('Survival on a Stick offline dev shell  -  ' + $devRoot)
Write-Host ''

$tools = @(
    @{ Label = 'pwsh'; Exe = 'PowerShell\pwsh.exe'; Args = @('-NoLogo', '-Command', '$PSVersionTable.PSVersion.ToString()') }
    @{ Label = 'python'; Exe = 'Python\python.exe'; Args = @('--version') }
    @{ Label = 'git'; Exe = 'Git\bin\git.exe'; Args = @('--version') }
    @{ Label = 'node'; Exe = 'Node\node.exe'; Args = @('--version') }
    @{ Label = 'gcc'; Exe = 'w64devkit\bin\gcc.exe'; Args = @('-dumpfullversion') }
    @{ Label = 'cmake'; Exe = 'CMake\bin\cmake.exe'; Args = @('--version') }
    @{ Label = 'dotnet'; Exe = 'dotnet\dotnet.exe'; Args = @('--version') }
)
foreach ($tool in $tools) {
    $exePath = Join-Path $devRoot $tool.Exe
    if (-not (Test-Path -LiteralPath $exePath -PathType Leaf)) { Write-Host ("  {0,-8} (not installed)" -f $tool.Label); continue }
    $version = ''
    try { $version = (& $exePath @($tool.Args) 2>$null | Select-Object -First 1) } catch { $version = '' }
    Write-Host ("  {0,-8} {1}" -f $tool.Label, ([string]$version).Trim())
}

Write-Host ''
Write-Host '  code     VSCode\Code.exe (or VSCode\Start-VSCode.cmd) - portable VS Code'
Write-Host '  zeal     Zeal\zeal.exe - offline docsets (Python, Node, Bash, CMake, SQLite)'
Write-Host '  docs     Reference\tldr, Reference\PowerShell-docs, Reference\Python-Doc'
Write-Host '  rag      Reference\rag\mcp-docs-server.py --search "query" (offline docs search / MCP)'
Write-Host ('  HOME     ' + $homeDir)
Write-Host ''
Write-Host "Type 'exit' to close this shell."
Write-Host ''

Set-Location -LiteralPath $devRoot
