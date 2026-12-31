<#
.SYNOPSIS
    Copies personal documents into a mounted Survival on a Stick vault (Stage 9 helper).

.DESCRIPTION
    Dry-run by default: lists what would be copied and the total size without writing.
    With -Apply it copies each source into -Destination, preserving each source
    folder's name, verifies every copy with SHA-256, and writes
    DOCUMENTS-MANIFEST.sha256 at the destination root.

    -Destination is normally the mounted VeraCrypt container (unlock it first).
    The script does not unlock or create a container.

.PARAMETER Source
    One or more files or folders to copy into the vault.

.PARAMETER Destination
    Destination folder (mounted vault root). Must exist when -Apply is used.

.PARAMETER ExcludePattern
    Wildcard patterns matched against the leaf name or relative path to skip.

.PARAMETER ManifestFileName
    Checksum manifest written at the destination root after -Apply.

.PARAMETER Apply
    Perform the copy. Without it the script only reports the plan.

.PARAMETER PassThru
    Return result objects to the pipeline.

.EXAMPLE
    .\Copy-SurvivalOnAStickDocuments.ps1 -Source 'C:\Documents\IDs','C:\Documents\Insurance' -Destination 'V:\'

.EXAMPLE
    .\Copy-SurvivalOnAStickDocuments.ps1 -Source 'C:\Documents\IDs' -Destination 'V:\' -Apply

.NOTES
    Writes only to -Destination and only with -Apply.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string[]]$Source,

    [Parameter(Mandatory)]
    [string]$Destination,

    [Parameter()]
    [string[]]$ExcludePattern = @('*.tmp', '*.part', 'desktop.ini', 'Thumbs.db'),

    [Parameter()]
    [string]$ManifestFileName = 'DOCUMENTS-MANIFEST.sha256',

    [Parameter()]
    [switch]$Apply,

    [Parameter()]
    [switch]$PassThru
)

$ErrorActionPreference = 'Stop'

function Get-SurvivalOnAStickDocumentSha256 {
    param([Parameter(Mandatory)][string]$Path)
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

function Test-SurvivalOnAStickExcluded {
    param([Parameter(Mandatory)][string]$RelativePath, [Parameter(Mandatory)][string]$LeafName, [string[]]$Patterns)
    foreach ($pattern in $Patterns) {
        if ($RelativePath -like $pattern -or $LeafName -like $pattern) {
            return $true
        }
    }
    return $false
}

$destinationRoot = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Destination)
if ($Apply.IsPresent -and -not (Test-Path -LiteralPath $destinationRoot -PathType Container)) {
    throw "Destination folder not found: $destinationRoot. Mount the vault first."
}

$plan = [System.Collections.Generic.List[object]]::new()

foreach ($sourceItem in $Source) {
    $resolvedSource = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($sourceItem)
    if (-not (Test-Path -LiteralPath $resolvedSource)) {
        $plan.Add([PSCustomObject]@{ Source = $resolvedSource; Destination = ''; RelativePath = ''; SizeBytes = 0; Status = 'MissingSource' })
        continue
    }

    if (Test-Path -LiteralPath $resolvedSource -PathType Leaf) {
        $leaf = Split-Path -Path $resolvedSource -Leaf
        if (Test-SurvivalOnAStickExcluded -RelativePath $leaf -LeafName $leaf -Patterns $ExcludePattern) {
            continue
        }
        $destPath = Join-Path $destinationRoot $leaf
        $plan.Add([PSCustomObject]@{
            Source        = $resolvedSource
            Destination   = $destPath
            RelativePath  = $leaf
            SizeBytes     = [int64](Get-Item -LiteralPath $resolvedSource).Length
            Status        = 'WouldCopy'
        })
        continue
    }

    $sourceFolderName = Split-Path -Path $resolvedSource -Leaf
    if ([string]::IsNullOrWhiteSpace($sourceFolderName)) {
        $sourceFolderName = 'documents'
    }
    $sourcePrefix = if ($resolvedSource.EndsWith('\')) { $resolvedSource } else { $resolvedSource + '\' }
    $sourceFiles = @(Get-ChildItem -LiteralPath $resolvedSource -Recurse -File -Force -ErrorAction SilentlyContinue)
    foreach ($file in $sourceFiles) {
        $relativeInSource = ($file.FullName.Substring($sourcePrefix.Length)) -replace '\\', '/'
        $relativePath = "$sourceFolderName/$relativeInSource"
        if (Test-SurvivalOnAStickExcluded -RelativePath $relativePath -LeafName $file.Name -Patterns $ExcludePattern) {
            continue
        }
        $destPath = Join-Path (Join-Path $destinationRoot $sourceFolderName) ($relativeInSource -replace '/', '\')
        $plan.Add([PSCustomObject]@{
            Source        = $file.FullName
            Destination   = $destPath
            RelativePath  = $relativePath
            SizeBytes     = [int64]$file.Length
            Status        = 'WouldCopy'
        })
    }
}

$plannedFiles = @($plan | Where-Object { $_.Status -eq 'WouldCopy' })
$totalMiB = if ($plannedFiles.Count -gt 0) { [math]::Round((($plannedFiles | Measure-Object -Property SizeBytes -Sum).Sum) / 1MB, 2) } else { 0 }
Write-Output ("Planned files: {0} | total: {1} MiB" -f $plannedFiles.Count, $totalMiB)

if (-not $Apply.IsPresent) {
    $plan | Select-Object -First 20 | Format-Table RelativePath, SizeBytes, Status -AutoSize | Out-String | Write-Output
    Write-Output 'Dry run only. Re-run with -Apply to copy and verify.'
    if ($PassThru.IsPresent) {
        $plan
    }
    return
}

$copied = [System.Collections.Generic.List[object]]::new()
foreach ($entry in $plan) {
    if ($entry.Status -ne 'WouldCopy') {
        continue
    }
    try {
        $destDir = Split-Path -Path $entry.Destination -Parent
        if (-not (Test-Path -LiteralPath $destDir)) {
            New-Item -ItemType Directory -Path $destDir -Force | Out-Null
        }
        Copy-Item -LiteralPath $entry.Source -Destination $entry.Destination -Force

        $sourceHash = Get-SurvivalOnAStickDocumentSha256 -Path $entry.Source
        $destHash = Get-SurvivalOnAStickDocumentSha256 -Path $entry.Destination
        if ($sourceHash -eq $destHash) {
            $entry.Status = 'Copied'
            $copied.Add([PSCustomObject]@{ Sha256 = $destHash; RelativePath = $entry.RelativePath })
        } else {
            $entry.Status = 'CopyHashMismatch'
        }
    } catch {
        $entry.Status = 'CopyFailed: ' + $_.Exception.Message
    }
}

if ($copied.Count -gt 0) {
    $manifestLines = @($copied | Sort-Object -Property RelativePath | ForEach-Object { "$($_.Sha256)  $($_.RelativePath)" })
    $manifestPath = Join-Path $destinationRoot $ManifestFileName
    $manifestLines | Set-Content -LiteralPath $manifestPath -Encoding UTF8
    Write-Output ("Wrote {0} entries to {1}" -f $copied.Count, $manifestPath)
}

$failures = @($plan | Where-Object { $_.Status -eq 'CopyHashMismatch' -or $_.Status -eq 'MissingSource' -or $_.Status -like 'CopyFailed*' })
Write-Output ("Copied: {0} | Failures: {1}" -f $copied.Count, $failures.Count)

if ($PassThru.IsPresent) {
    $plan
}

if ($failures.Count -gt 0) {
    exit 1
}
