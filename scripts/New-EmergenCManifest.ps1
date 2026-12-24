<#
.SYNOPSIS
    Generates a MANIFEST.sha256 for an EmergenC drive or folder.

.DESCRIPTION
    Recursively hashes files under -Root and writes a sha256sum-style manifest
    (lowercase sha256, two spaces, relative path with forward slashes). Used to
    refresh the drive manifest after payload or documents change and consumed by
    Test-EmergenCWriteVerification.ps1.

    Reads every file under -Root; writes only the manifest file itself.

.PARAMETER Root
    Folder or mounted drive root to hash (for example 'E:\').

.PARAMETER OutputFileName
    Manifest file name written at -Root. Default MANIFEST.sha256.

.PARAMETER ExcludePattern
    Wildcard patterns matched against the relative path to skip. Defaults skip
    System Volume Information, $RECYCLE.BIN, and partial files.

.PARAMETER PassThru
    Return the manifest entry objects to the pipeline.

.EXAMPLE
    .\New-EmergenCManifest.ps1 -Root E:\

.NOTES
    Only the manifest file is written. Everything else is read-only.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string]$Root,

    [Parameter()]
    [string]$OutputFileName = 'MANIFEST.sha256',

    [Parameter()]
    [string[]]$ExcludePattern = @('*System Volume Information*', '*$RECYCLE.BIN*', '*.part', '*.tmp'),

    [Parameter()]
    [switch]$PassThru
)

$ErrorActionPreference = 'Stop'

$resolvedRoot = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Root)
if (-not (Test-Path -LiteralPath $resolvedRoot -PathType Container)) {
    throw "Root folder not found: $resolvedRoot"
}

$rootPrefix = if ($resolvedRoot.EndsWith('\')) { $resolvedRoot } else { $resolvedRoot + '\' }
$entries = [System.Collections.Generic.List[object]]::new()

$files = @(Get-ChildItem -LiteralPath $resolvedRoot -Recurse -File -Force -ErrorAction SilentlyContinue)
foreach ($file in $files) {
    $relative = ($file.FullName.Substring($rootPrefix.Length)) -replace '\\', '/'
    if ($relative -eq $OutputFileName) {
        continue
    }

    $excluded = $false
    foreach ($pattern in $ExcludePattern) {
        if ($relative -like $pattern -or $file.Name -like $pattern) {
            $excluded = $true
            break
        }
    }
    if ($excluded) {
        continue
    }

    $hash = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
    $entries.Add([PSCustomObject]@{
        Sha256       = $hash
        RelativePath = $relative
        SizeBytes    = [int64]$file.Length
    })
}

$sortedEntries = @($entries | Sort-Object -Property RelativePath)
$lines = @($sortedEntries | ForEach-Object { "$($_.Sha256)  $($_.RelativePath)" })
$manifestPath = Join-Path $resolvedRoot $OutputFileName

if ($lines.Count -gt 0) {
    $lines | Set-Content -LiteralPath $manifestPath -Encoding UTF8
} else {
    Set-Content -LiteralPath $manifestPath -Value '' -Encoding UTF8
}

Write-Output ("Wrote {0} entries to {1}" -f $sortedEntries.Count, $manifestPath)

if ($PassThru.IsPresent) {
    $sortedEntries
}
