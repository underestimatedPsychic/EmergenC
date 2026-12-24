<#
.SYNOPSIS
    EmergenC portable tools updater for /Apps (dry-run by default).

.DESCRIPTION
    Handles the approved /Apps portable utilities from the payload manifest.

    For each pinned /Apps item:
    - downloads the pinned release asset (direct URL, or `winget download` when the
      item carries a wingetId and -AllowWinget is passed) into a gitignored cache;
    - verifies SHA-256 before anything is copied; items without a manifest SHA-256
      are reported and skipped (no unverified file is copied);
    - with -Apply copies the verified file into -Destination and writes
      tools-manifest.json there (id, file name, version, sha256, license, source).

    Deliberately does NOT create a VeraCrypt container, copy personal documents,
    or write anywhere except the cache and -Destination.

.PARAMETER ManifestPath
    Payload manifest JSON. Default scripts/EmergenC.PayloadManifest.json.

.PARAMETER CacheDirectory
    Gitignored cache folder. Default <repo>/payload/cache.

.PARAMETER Destination
    Target /Apps folder on the drive (for example 'E:\Apps'). Required with -Apply.

.PARAMETER Apply
    Perform the work. Without it the script prints the plan and writes nothing.

.PARAMETER AllowWinget
    Allow `winget download` for items that have a wingetId but no direct URL.

.PARAMETER Force
    Re-download even when a verified cached copy exists.

.PARAMETER PassThru
    Return result objects to the pipeline.

.EXAMPLE
    .\Update-EmergenCPortableTools.ps1 -Destination E:\Apps

.EXAMPLE
    .\Update-EmergenCPortableTools.ps1 -Destination E:\Apps -AllowWinget -Apply

.NOTES
    Requires a manifest SHA-256 for every copied item.
#>
[CmdletBinding()]
param(
    [Parameter()]
    [string]$ManifestPath = (Join-Path $PSScriptRoot 'EmergenC.PayloadManifest.json'),

    [Parameter()]
    [string]$CacheDirectory = (Join-Path (Split-Path -Parent $PSScriptRoot) 'payload\cache'),

    [Parameter()]
    [string]$Destination,

    [Parameter()]
    [switch]$Apply,

    [Parameter()]
    [switch]$AllowWinget,

    [Parameter()]
    [switch]$Force,

    [Parameter()]
    [switch]$PassThru
)

$ErrorActionPreference = 'Stop'

function Get-EmergenCToolSha256 {
    param([Parameter(Mandatory)][string]$Path)
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

if ($Apply.IsPresent -and [string]::IsNullOrWhiteSpace($Destination)) {
    throw '-Destination is required with -Apply (for example E:\Apps).'
}

$resolvedManifest = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($ManifestPath)
$manifest = Get-Content -LiteralPath $resolvedManifest -Raw | ConvertFrom-Json
$cacheRoot = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($CacheDirectory)
$destinationRoot = if ($Destination) { $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Destination) } else { '' }

$appsItems = @($manifest.items | Where-Object { ([string]$_.folder) -eq 'Apps' -or ([string]$_.folder) -like 'Apps/*' })
$results = [System.Collections.Generic.List[object]]::new()

foreach ($item in $appsItems) {
    $id = [string]$item.id
    $fileName = [string]$item.fileName
    $status = [string]$item.status
    $expectedHash = if ($item.sha256) { ([string]$item.sha256).ToLowerInvariant() } else { '' }
    $url = if ($item.url) { [string]$item.url } else { '' }
    $wingetId = if ($item.wingetId) { [string]$item.wingetId } else { '' }
    $cachePath = Join-Path $cacheRoot $fileName

    if ($status -notin @('pinned', 'pinned-no-checksum')) {
        $results.Add([PSCustomObject]@{ Id = $id; Status = 'PendingPin'; Detail = 'Not pinned in the manifest yet.' })
        continue
    }

    if ([string]::IsNullOrWhiteSpace($expectedHash)) {
        $results.Add([PSCustomObject]@{ Id = $id; Status = 'NoChecksum'; Detail = 'Manifest has no SHA-256; refusing to copy an unverified file.' })
        continue
    }

    $cachedValid = $false
    if ((Test-Path -LiteralPath $cachePath -PathType Leaf) -and -not $Force.IsPresent) {
        $cachedValid = ((Get-EmergenCToolSha256 -Path $cachePath) -eq $expectedHash)
    }

    if (-not $Apply.IsPresent) {
        $planStatus = if ($cachedValid) { 'WouldCopyFromCache' } elseif ($url) { 'WouldDownload' } elseif ($wingetId -and $AllowWinget.IsPresent) { 'WouldDownloadWinget' } else { 'NoSource' }
        $targetDetail = if ($destinationRoot) { 'target=' + (Join-Path $destinationRoot $fileName) } else { $fileName }
        $results.Add([PSCustomObject]@{ Id = $id; Status = $planStatus; Detail = $targetDetail })
        continue
    }

    try {
        if (-not $cachedValid) {
            if (-not (Test-Path -LiteralPath $cacheRoot)) {
                New-Item -ItemType Directory -Path $cacheRoot -Force | Out-Null
            }

            if ($url) {
                $partPath = "$cachePath.part"
                if (Test-Path -LiteralPath $partPath) { Remove-Item -LiteralPath $partPath -Force }
                Invoke-WebRequest -Uri $url -OutFile $partPath -UseBasicParsing -TimeoutSec 3600
                $actualHash = Get-EmergenCToolSha256 -Path $partPath
                if ($actualHash -ne $expectedHash) {
                    Remove-Item -LiteralPath $partPath -Force -ErrorAction SilentlyContinue
                    $results.Add([PSCustomObject]@{ Id = $id; Status = 'DownloadHashMismatch'; Detail = ("expected $expectedHash got $actualHash") })
                    continue
                }
                Move-Item -LiteralPath $partPath -Destination $cachePath -Force
                $cachedValid = $true
            } elseif ($wingetId -and $AllowWinget.IsPresent) {
                $winget = Get-Command -Name 'winget' -ErrorAction SilentlyContinue
                if (-not $winget) {
                    $results.Add([PSCustomObject]@{ Id = $id; Status = 'WingetUnavailable'; Detail = 'winget is not on PATH.' })
                    continue
                }

                $wingetDir = Join-Path $cacheRoot ("winget-" + $id)
                if (-not (Test-Path -LiteralPath $wingetDir)) { New-Item -ItemType Directory -Path $wingetDir -Force | Out-Null }
                & $winget.Source download --id $wingetId --download-directory $wingetDir --accept-package-agreements --accept-source-agreements | Out-Null
                if ($LASTEXITCODE -ne 0) {
                    $results.Add([PSCustomObject]@{ Id = $id; Status = 'WingetFailed'; Detail = ("winget download exit code $LASTEXITCODE") })
                    continue
                }

                $downloaded = @(Get-ChildItem -LiteralPath $wingetDir -Recurse -File -ErrorAction SilentlyContinue | Where-Object { (Get-EmergenCToolSha256 -Path $_.FullName) -eq $expectedHash } | Select-Object -First 1)
                if ($downloaded.Count -eq 0) {
                    $results.Add([PSCustomObject]@{ Id = $id; Status = 'WingetNoMatchingHash'; Detail = 'No winget-downloaded file matched the manifest SHA-256.' })
                    continue
                }
                Copy-Item -LiteralPath $downloaded[0].FullName -Destination $cachePath -Force
                $cachedValid = $true
            } else {
                $results.Add([PSCustomObject]@{ Id = $id; Status = 'NoSource'; Detail = 'No direct URL and winget is not allowed for this item.' })
                continue
            }
        }

        if (-not (Test-Path -LiteralPath $destinationRoot)) {
            New-Item -ItemType Directory -Path $destinationRoot -Force | Out-Null
        }
        $targetPath = Join-Path $destinationRoot $fileName
        Copy-Item -LiteralPath $cachePath -Destination $targetPath -Force
        $targetHash = Get-EmergenCToolSha256 -Path $targetPath
        if ($targetHash -eq $expectedHash) {
            $results.Add([PSCustomObject]@{ Id = $id; Status = 'Copied'; Detail = "sha256 verified; $fileName" })
        } else {
            $results.Add([PSCustomObject]@{ Id = $id; Status = 'CopyHashMismatch'; Detail = 'Destination hash does not match manifest SHA-256.' })
        }
    } catch {
        $results.Add([PSCustomObject]@{ Id = $id; Status = 'Failed'; Detail = $_.Exception.Message })
    }
}

if ($Apply.IsPresent) {
    $toolEntries = [System.Collections.Generic.List[object]]::new()
    foreach ($item in $appsItems) {
        $expectedHash = if ($item.sha256) { ([string]$item.sha256).ToLowerInvariant() } else { '' }
        if (-not $expectedHash) { continue }
        $targetPath = Join-Path $destinationRoot ([string]$item.fileName)
        if ((Test-Path -LiteralPath $targetPath -PathType Leaf) -and ((Get-EmergenCToolSha256 -Path $targetPath) -eq $expectedHash)) {
            $source = if ($item.url) { [string]$item.url } elseif ($item.wingetId) { 'winget:' + [string]$item.wingetId } else { '' }
            $toolEntries.Add([PSCustomObject]@{
                id      = [string]$item.id
                file    = [string]$item.fileName
                version = [string]$item.version
                sha256  = $expectedHash
                license = [string]$item.license
                source  = $source
            })
        }
    }
    $toolsManifestPath = Join-Path $destinationRoot 'tools-manifest.json'
    [PSCustomObject]@{
        schemaVersion = 1
        generatedUtc  = (Get-Date).ToUniversalTime().ToString('o')
        tools         = @($toolEntries)
    } | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $toolsManifestPath -Encoding UTF8
    Write-Output ("Wrote {0} entries to {1}" -f $toolEntries.Count, $toolsManifestPath)
}

$results | Format-Table Id, Status, Detail -AutoSize | Out-String | Write-Output

if ($PassThru.IsPresent) {
    $results
}

$failedStatuses = @('DownloadHashMismatch', 'WingetFailed', 'WingetNoMatchingHash', 'CopyHashMismatch', 'Failed')
if (@($results | Where-Object { $failedStatuses -contains $_.Status }).Count -gt 0) {
    exit 1
}
