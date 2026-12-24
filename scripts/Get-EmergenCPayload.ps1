<#
.SYNOPSIS
    EmergenC payload downloader and verifier (Stage 6 helper).

.DESCRIPTION
    Reads the approved payload manifest (scripts/EmergenC.PayloadManifest.json) and
    reports which items are pinned, present, or pending. With -Download it fetches
    pinned items into the local gitignored staging folder (payload/staging),
    verifying SHA-256 when the manifest provides one and discarding any download
    whose hash does not match.

    Never downloads operator-supplied or pending-pin items, and never writes to a
    removable drive.

.PARAMETER ManifestPath
    Payload manifest JSON. Defaults to scripts/EmergenC.PayloadManifest.json.

.PARAMETER Destination
    Local staging folder. Defaults to <repo>/payload/staging (gitignored).

.PARAMETER ItemId
    Optional list of manifest item ids to process. Default: all.

.PARAMETER Download
    Without this switch the script only prints the plan (no network, no files written).

.PARAMETER Force
    Re-download items even when a verified copy already exists in staging.

.PARAMETER PassThru
    Return the result objects to the pipeline.

.EXAMPLE
    .\Get-EmergenCPayload.ps1

.EXAMPLE
    .\Get-EmergenCPayload.ps1 -ItemId ventoy-windows,veracrypt-portable -Download

.NOTES
    Network only; never touches disks.
#>
[CmdletBinding()]
param(
    [Parameter()]
    [string]$ManifestPath = (Join-Path $PSScriptRoot 'EmergenC.PayloadManifest.json'),

    [Parameter()]
    [string]$Destination = (Join-Path (Split-Path -Parent $PSScriptRoot) 'payload\staging'),

    [Parameter()]
    [string[]]$ItemId,

    [Parameter()]
    [switch]$Download,

    [Parameter()]
    [switch]$Force,

    [Parameter()]
    [switch]$PassThru
)

$ErrorActionPreference = 'Stop'

function Get-EmergenCFileSha256 {
    param([Parameter(Mandatory)][string]$Path)
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

$resolvedManifest = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($ManifestPath)
$manifest = Get-Content -LiteralPath $resolvedManifest -Raw | ConvertFrom-Json
$stagingRoot = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Destination)

$items = @($manifest.items)
if ($ItemId) {
    $items = @($items | Where-Object { $ItemId -contains [string]$_.id })
}

$results = [System.Collections.Generic.List[object]]::new()

foreach ($item in $items) {
    $status = [string]$item.status
    $targetDir = Join-Path $stagingRoot (([string]$item.folder) -replace '/', '\')
    $targetPath = Join-Path $targetDir ([string]$item.fileName)
    $fileExists = Test-Path -LiteralPath $targetPath -PathType Leaf
    $expectedHash = if ($item.sha256) { ([string]$item.sha256).ToLowerInvariant() } else { '' }

    if ($status -eq 'operator-supplied') {
        $results.Add([PSCustomObject]@{ Id = $item.id; Status = 'OperatorSupplied'; Action = 'skip'; Path = $targetPath; Detail = 'Operator must supply this file; never downloaded.' })
        continue
    }

    if ($status -notin @('pinned', 'pinned-no-checksum') -or [string]::IsNullOrWhiteSpace([string]$item.url)) {
        $results.Add([PSCustomObject]@{ Id = $item.id; Status = 'PendingPin'; Action = 'skip'; Path = $targetPath; Detail = 'Source/version not pinned yet.' })
        continue
    }

    if ($fileExists -and -not $Force.IsPresent) {
        if ($expectedHash) {
            $actualHash = Get-EmergenCFileSha256 -Path $targetPath
            if ($actualHash -eq $expectedHash) {
                $results.Add([PSCustomObject]@{ Id = $item.id; Status = 'Verified'; Action = 'skip'; Path = $targetPath; Detail = 'SHA-256 matches manifest.' })
                continue
            }
            if (-not $Download.IsPresent) {
                $results.Add([PSCustomObject]@{ Id = $item.id; Status = 'HashMismatch'; Action = 'would-redownload'; Path = $targetPath; Detail = 'Existing staged file does not match manifest SHA-256.' })
                continue
            }
        } else {
            $results.Add([PSCustomObject]@{ Id = $item.id; Status = 'Present'; Action = 'skip'; Path = $targetPath; Detail = 'Staged file exists; manifest has no SHA-256 to verify it.' })
            continue
        }
    }

    if (-not $Download.IsPresent) {
        $results.Add([PSCustomObject]@{ Id = $item.id; Status = 'WouldDownload'; Action = 'plan'; Path = $targetPath; Detail = ("url=" + $item.url) })
        continue
    }

    try {
        if (-not (Test-Path -LiteralPath $targetDir)) {
            New-Item -ItemType Directory -Path $targetDir -Force | Out-Null
        }
        $partPath = "$targetPath.part"
        if (Test-Path -LiteralPath $partPath) {
            Remove-Item -LiteralPath $partPath -Force
        }
        Invoke-WebRequest -Uri ([string]$item.url) -OutFile $partPath -UseBasicParsing -TimeoutSec 7200
        if ($expectedHash) {
            $actualHash = Get-EmergenCFileSha256 -Path $partPath
            if ($actualHash -ne $expectedHash) {
                Remove-Item -LiteralPath $partPath -Force -ErrorAction SilentlyContinue
                $results.Add([PSCustomObject]@{ Id = $item.id; Status = 'DownloadHashMismatch'; Action = 'failed'; Path = $targetPath; Detail = ("expected $expectedHash but got $actualHash") })
                continue
            }
        }
        Move-Item -LiteralPath $partPath -Destination $targetPath -Force
        $sizeMiB = [math]::Round((Get-Item -LiteralPath $targetPath).Length / 1MB, 1)
        $results.Add([PSCustomObject]@{ Id = $item.id; Status = 'Downloaded'; Action = 'downloaded'; Path = $targetPath; Detail = ("sizeMiB=$sizeMiB") })
    } catch {
        $results.Add([PSCustomObject]@{ Id = $item.id; Status = 'DownloadFailed'; Action = 'failed'; Path = $targetPath; Detail = $_.Exception.Message })
    }
}

$results | Format-Table Id, Status, Action, Detail -AutoSize | Out-String | Write-Output

if ($Download.IsPresent) {
    if (-not (Test-Path -LiteralPath $stagingRoot)) {
        New-Item -ItemType Directory -Path $stagingRoot -Force | Out-Null
    }
    $reportPath = Join-Path $stagingRoot 'download-report.json'
    [PSCustomObject]@{
        GeneratedAtUtc = (Get-Date).ToUniversalTime().ToString('o')
        Manifest       = $resolvedManifest
        Results        = @($results)
    } | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $reportPath -Encoding UTF8
    Write-Output ("Report: " + $reportPath)
}

if ($PassThru.IsPresent) {
    $results
}

if (@($results | Where-Object { $_.Action -eq 'failed' }).Count -gt 0) {
    exit 1
}
