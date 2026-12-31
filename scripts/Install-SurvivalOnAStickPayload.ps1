<#
.SYNOPSIS
    Copies the staged Survival on a Stick payload onto a Ventoy target drive (Stage 8/9 helper).

.DESCRIPTION
    Default mode is a dry-run plan: it validates the mounted drive letter and prints
    what would be copied, without writing anything.

    With -Apply it:
    1. Validates the drive is an exFAT USB volume with a Ventoy VTOYEFI partition,
       not a boot/system disk (same checks as the write-verification script).
    2. Copies every staged manifest item from the staging folder into its target
       folder layout on the drive, verifying SHA-256 where the manifest provides one.
    3. Skips operator-supplied, pending and not-staged items.

    Does not erase or partition the drive. Use New-SurvivalOnAStickManifest.ps1 afterwards
    and Test-SurvivalOnAStickWriteVerification.ps1 to confirm the result.

.PARAMETER Source
    Staging folder created by Get-SurvivalOnAStickPayload.ps1. Default <repo>/payload/staging.

.PARAMETER DriveLetter
    Data-volume drive letter of the Ventoy drive, for example 'E' or 'E:'.

.PARAMETER ManifestPath
    Payload manifest JSON. Default scripts/SurvivalOnAStick.PayloadManifest.json.

.PARAMETER Apply
    Perform the copy. Without it the script only prints the plan.

.PARAMETER PassThru
    Return result objects to the pipeline.

.EXAMPLE
    .\Install-SurvivalOnAStickPayload.ps1 -DriveLetter E

.EXAMPLE
    .\Install-SurvivalOnAStickPayload.ps1 -DriveLetter E -Apply

.NOTES
    Safety contract: docs/safety.md. Validates the target before any write.
#>
[CmdletBinding()]
param(
    [Parameter()]
    [string]$Source,

    [Parameter(Mandatory)]
    [string]$DriveLetter,

    [Parameter()]
    [string]$ManifestPath,

    [Parameter()]
    [switch]$Apply,

    [Parameter()]
    [switch]$PassThru
)

$ErrorActionPreference = 'Stop'
$scriptRoot = $PSScriptRoot
if ([string]::IsNullOrWhiteSpace($scriptRoot)) { $scriptRoot = Split-Path -Parent $MyInvocation.MyCommand.Path }
if ([string]::IsNullOrWhiteSpace($Source)) { $Source = Join-Path (Split-Path -Parent $scriptRoot) 'payload\staging' }
if ([string]::IsNullOrWhiteSpace($ManifestPath)) { $ManifestPath = Join-Path $scriptRoot 'SurvivalOnAStick.PayloadManifest.json' }
Import-Module (Join-Path $scriptRoot 'SurvivalOnAStick.Guardrail.psm1') -Force

function Get-SurvivalOnAStickSha256 {
    param([Parameter(Mandatory)][string]$Path)
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

$letter = $DriveLetter.Trim().TrimEnd(':').ToUpperInvariant()
$targetRoot = "${letter}:\"

$layoutChecks = @(Get-SurvivalOnAStickDriveLayoutCheck -DriveLetter $DriveLetter)
$failedLayout = @($layoutChecks | Where-Object { -not $_.Passed })
if ($failedLayout.Count -gt 0) {
    Write-Output 'REFUSED: drive is not a valid Ventoy exFAT USB volume.'
    foreach ($check in $failedLayout) {
        Write-Output ("  FAIL {0}: {1}" -f $check.Name, $check.Detail)
    }
    exit 1
}

$resolvedManifest = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($ManifestPath)
$manifest = Get-Content -LiteralPath $resolvedManifest -Raw | ConvertFrom-Json
$stagingRoot = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Source)

$results = [System.Collections.Generic.List[object]]::new()

foreach ($item in @($manifest.items)) {
    $status = [string]$item.status
    $sourcePath = Join-Path (Join-Path $stagingRoot (([string]$item.folder) -replace '/', '\')) ([string]$item.fileName)
    $targetPath = Join-Path (Join-Path $targetRoot (([string]$item.folder) -replace '/', '\')) ([string]$item.fileName)
    $expectedHash = if ($item.sha256) { ([string]$item.sha256).ToLowerInvariant() } else { '' }

    if ($status -eq 'operator-supplied') {
        $results.Add([PSCustomObject]@{ Id = $item.id; Status = 'OperatorSupplied'; Source = $sourcePath; Target = $targetPath })
        continue
    }

    if ($status -notin @('pinned', 'pinned-no-checksum', 'repo', 'local')) {
        $results.Add([PSCustomObject]@{ Id = $item.id; Status = 'PendingPin'; Source = $sourcePath; Target = $targetPath })
        continue
    }

    if (-not (Test-Path -LiteralPath $sourcePath -PathType Leaf)) {
        $results.Add([PSCustomObject]@{ Id = $item.id; Status = 'NotStaged'; Source = $sourcePath; Target = $targetPath })
        continue
    }

    if (-not $Apply.IsPresent) {
        $results.Add([PSCustomObject]@{ Id = $item.id; Status = 'WouldCopy'; Source = $sourcePath; Target = $targetPath })
        continue
    }

    try {
        $targetDir = Split-Path -Path $targetPath -Parent
        if (-not (Test-Path -LiteralPath $targetDir)) {
            New-Item -ItemType Directory -Path $targetDir -Force | Out-Null
        }
        Copy-Item -LiteralPath $sourcePath -Destination $targetPath -Force

        $sourceHash = Get-SurvivalOnAStickSha256 -Path $sourcePath
        $targetHash = Get-SurvivalOnAStickSha256 -Path $targetPath
        $hashOk = ($sourceHash -eq $targetHash)
        if ($expectedHash) {
            $hashOk = $hashOk -and ($expectedHash -eq $targetHash)
        }

        if ($hashOk) {
            $results.Add([PSCustomObject]@{ Id = $item.id; Status = 'Copied'; Source = $sourcePath; Target = $targetPath })
        } else {
            $results.Add([PSCustomObject]@{ Id = $item.id; Status = 'CopyHashMismatch'; Source = $sourcePath; Target = $targetPath })
        }
    } catch {
        $results.Add([PSCustomObject]@{ Id = $item.id; Status = ('CopyFailed: ' + $_.Exception.Message); Source = $sourcePath; Target = $targetPath })
    }
}

$results | Format-Table Id, Status -AutoSize | Out-String | Write-Output

if ($Apply.IsPresent) {
    $failures = @($results | Where-Object { $_.Status -eq 'CopyHashMismatch' -or $_.Status -like 'CopyFailed*' })
    Write-Output ("Copied: {0} | Failures: {1}" -f (@($results | Where-Object { $_.Status -eq 'Copied' }).Count, $failures.Count))
} else {
    Write-Output 'Dry run only. Re-run with -Apply to copy.'
}

if ($PassThru.IsPresent) {
    $results
}

if ($Apply.IsPresent -and @($results | Where-Object { $_.Status -eq 'CopyHashMismatch' -or $_.Status -like 'CopyFailed*' }).Count -gt 0) {
    exit 1
}
