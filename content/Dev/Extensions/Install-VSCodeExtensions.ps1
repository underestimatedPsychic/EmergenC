<#
.SYNOPSIS
    Installs the offline VSIX bundle into the portable VS Code on this drive.

.DESCRIPTION
    Calls VSCode\bin\code.cmd --install-extension for every .vsix in this folder.
    Nothing is downloaded: the extensions are installed from the local files into the
    portable profile (VSCode\data\extensions), which keeps everything on the drive.

    Packs are installed in dependency order: Python language tools before the Python
    extension and the .NET Install Tool before C#. GitHub Copilot Chat is a built-in
    extension in VS Code 1.151 and is not part of this bundle.

.EXAMPLE
    .\Install-VSCodeExtensions.ps1

.EXAMPLE
    .\Install-VSCodeExtensions.ps1 -List
#>
[CmdletBinding()]
param(
    [Parameter()]
    [string]$CodeCmd,

    [Parameter()]
    [switch]$List
)

$ErrorActionPreference = 'Stop'

$extensionsDir = $PSScriptRoot
$devRoot = Split-Path -Parent $extensionsDir
if ([string]::IsNullOrWhiteSpace($CodeCmd)) { $CodeCmd = Join-Path $devRoot 'VSCode\bin\code.cmd' }

$order = @(
    'ms-python.vscode-pylance',
    'ms-python.debugpy',
    'ms-python.vscode-python-envs',
    'ms-python.python',
    'ms-dotnettools.vscode-dotnet-runtime',
    'ms-dotnettools.csharp',
    'ms-vscode.cpptools',
    'ms-vscode.powershell',
    'ggml-org.llama-vscode'
)

$files = @(Get-ChildItem -LiteralPath $extensionsDir -Filter '*.vsix' -File | Sort-Object Name)
$ordered = New-Object System.Collections.Generic.List[object]
foreach ($id in $order) {
    foreach ($file in @($files | Where-Object { $_.Name -like "$id-*.vsix" })) {
        $ordered.Add([PSCustomObject]@{ Id = $id; File = $file })
    }
}
foreach ($file in @($files)) {
    $already = @($ordered | Where-Object { $_.File.FullName -eq $file.FullName })
    if ($already.Count -eq 0) { $ordered.Add([PSCustomObject]@{ Id = $file.BaseName; File = $file }) }
}

if ($List.IsPresent) {
    $ordered | ForEach-Object { "{0,-40} {1}" -f $_.Id, $_.File.Name }
    return
}

if (-not (Test-Path -LiteralPath $CodeCmd -PathType Leaf)) {
    throw "Portable VS Code not found at '$CodeCmd'. Extract the /Dev tools first (Update-SurvivalOnAStickPortableTools.ps1 -Destination <drive>:\Dev -Folder Dev -Apply)."
}

$results = New-Object System.Collections.Generic.List[object]
foreach ($entry in $ordered) {
    Write-Host ("Installing {0} ..." -f $entry.File.Name)
    $output = & $CodeCmd --install-extension $entry.File.FullName --force 2>&1
    $code = $LASTEXITCODE
    $results.Add([PSCustomObject]@{ Id = $entry.Id; File = $entry.File.Name; ExitCode = $code; Output = (($output | Select-Object -Last 2) -join ' ') })
}

$results | Format-Table Id, ExitCode, File -AutoSize | Out-String | Write-Host
$failed = @($results | Where-Object { $_.ExitCode -ne 0 })
if ($failed.Count -gt 0) {
    Write-Host ("{0} of {1} extensions failed to install:" -f $failed.Count, $results.Count)
    foreach ($item in $failed) { Write-Host ("  {0}: {1}" -f $item.File, $item.Output) }
    exit 1
}
Write-Host ("Installed {0} offline extensions into {1}" -f $results.Count, (Join-Path $devRoot 'VSCode\data\extensions'))
