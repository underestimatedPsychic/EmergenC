<#
.SYNOPSIS
    Writes MCP configuration for the offline docs search server with absolute paths.

.DESCRIPTION
    The sample configs in this folder use ${env:SURVIVALONASTICK_DEV} / ${env:SURVIVALONASTICK_PYTHON},
    which only resolve when VS Code was started from Start-DevShell.cmd. This script
    instead writes configuration with the real drive-letter paths:

      - VSCode\data\user-data\User\mcp.json      user-profile MCP config for the portable VS Code
      - <workspace>\.vscode\mcp.json            (with -Workspace) workspace editor config
      - <workspace>\.mcp.json                   (with -Workspace) workspace Copilot native config

    Existing entries in those files are preserved; only the 'survivalOnAStickDocs' server is
    added or replaced. Nothing is downloaded and nothing outside these files is written.

.PARAMETER Workspace
    Optional workspace folder to also write .vscode\mcp.json and .mcp.json into.

.PARAMETER PythonExe
    Python executable to run the server. Default: Dev\Python\python.exe on this drive.

.EXAMPLE
    .\Enable-RagMcp.ps1

.EXAMPLE
    .\Enable-RagMcp.ps1 -Workspace E:\Projects\myrepo
#>
[CmdletBinding()]
param(
    [Parameter()]
    [string]$Workspace,

    [Parameter()]
    [string]$PythonExe
)

$ErrorActionPreference = 'Stop'

$ragDir = $PSScriptRoot
$referenceDir = Split-Path -Parent $ragDir
$devDir = Split-Path -Parent $referenceDir
$serverPath = Join-Path $ragDir 'mcp-docs-server.py'
if ([string]::IsNullOrWhiteSpace($PythonExe)) { $PythonExe = Join-Path $devDir 'Python\python.exe' }

if (-not (Test-Path -LiteralPath $PythonExe -PathType Leaf)) {
    throw "Portable Python not found at '$PythonExe'. Extract the /Dev tools first or pass -PythonExe."
}
if (-not (Test-Path -LiteralPath $serverPath -PathType Leaf)) {
    throw "MCP server not found at '$serverPath'."
}

function Set-SurvivalOnAStickMcpEntry {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$CollectionName,
        [Parameter(Mandatory)][System.Collections.IDictionary]$Entry
    )
    $parent = Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }

    $root = $null
    if (Test-Path -LiteralPath $Path -PathType Leaf) {
        try { $root = Get-Content -LiteralPath $Path -Raw | ConvertFrom-Json } catch { $root = $null }
    }
    if (-not $root) { $root = [PSCustomObject]@{} }
    if (-not $root.PSObject.Properties[$CollectionName]) {
        $root | Add-Member -NotePropertyName $CollectionName -NotePropertyValue ([PSCustomObject]@{}) -Force
    }
    $entryObject = [PSCustomObject]$Entry
    $root.$CollectionName | Add-Member -NotePropertyName 'survivalOnAStickDocs' -NotePropertyValue $entryObject -Force
    $root | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $Path -Encoding UTF8
    Write-Host ("Updated {0}" -f $Path)
}

$stdioEntry = [ordered]@{
    type    = 'stdio'
    command = $PythonExe
    args    = @($serverPath)
}

$userConfigPath = Join-Path $devDir 'VSCode\data\user-data\User\mcp.json'
Set-SurvivalOnAStickMcpEntry -Path $userConfigPath -CollectionName 'servers' -Entry $stdioEntry

if ($Workspace) {
    $workspaceRoot = (Resolve-Path -LiteralPath $Workspace).Path
    Set-SurvivalOnAStickMcpEntry -Path (Join-Path $workspaceRoot '.vscode\mcp.json') -CollectionName 'servers' -Entry $stdioEntry
    $copilotEntry = [ordered]@{
        type    = 'stdio'
        command = $PythonExe
        args    = @($serverPath)
        tools   = @('*')
    }
    Set-SurvivalOnAStickMcpEntry -Path (Join-Path $workspaceRoot '.mcp.json') -CollectionName 'mcpServers' -Entry $copilotEntry
}

Write-Host ''
Write-Host 'Done. Restart VS Code, then open the MCP server list to confirm that survivalOnAStickDocs is running.'
Write-Host ("Try the server directly:  `"$PythonExe`" `"$serverPath`" --search `"get-childitem`"")
