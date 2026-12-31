<#
.SYNOPSIS
    Survival on a Stick post-write verification (Stage 5 guardrail, run after Stage 8).

.DESCRIPTION
    Read-only verification of a written Survival on a Stick drive:
    - drive letter resolves to an exFAT volume,
    - the disk is USB and not the boot/system disk,
    - a Ventoy EFI partition (label VTOYEFI) exists on the disk,
    - expected top-level folders exist,
    - MANIFEST.sha256 exists and every listed hash matches (unless -SkipHash).

    Only files listed in the manifest are checked. A file on the drive that is not
    listed (app settings, caches, logs, downloads, a new note) is ignored, so a
    manifest of the static payload stays valid on a drive that has been used.
    Never modifies the drive.

.PARAMETER DriveLetter
    Drive letter of the mounted exFAT data volume, for example 'E' or 'E:'.

.PARAMETER ExpectedFolders
    Top-level folders that must exist on the data volume.

.PARAMETER ManifestFileName
    Name of the checksum manifest at the volume root. Default 'MANIFEST.sha256'.

.PARAMETER SkipHash
    Checks that the manifest exists and is parseable but does not compute hashes.

.PARAMETER PassThru
    Returns the verdict object to the pipeline.

.EXAMPLE
    .\Test-SurvivalOnAStickWriteVerification.ps1 -DriveLetter E

.NOTES
    Safety contract: docs/safety.md. Read-only.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string]$DriveLetter,

    [Parameter()]
    [string[]]$ExpectedFolders = @('ISO', 'AI', 'Kiwix', 'Apps', 'Recovery', 'ESP32', 'Vault', 'Docs', 'Maps', 'Radio', 'Dev', 'Printing', 'Comms', 'Bench', 'Power', 'Mobility', 'FieldOps', 'Torrents', 'Net', 'Mobile'),

    [Parameter()]
    [string]$ManifestFileName = 'MANIFEST.sha256',

    [Parameter()]
    [switch]$SkipHash,

    [Parameter()]
    [switch]$PassThru
)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'SurvivalOnAStick.Guardrail.psm1') -Force

$checks = [System.Collections.Generic.List[object]]::new()
function Add-Check {
    param([string]$Name, [bool]$Passed, [string]$Detail)
    $checks.Add([PSCustomObject]@{ Name = $Name; Passed = $Passed; Detail = $Detail })
}

$letter = $DriveLetter.Trim().TrimEnd(':').ToUpperInvariant()
$root = "${letter}:\"

foreach ($layoutCheck in (Get-SurvivalOnAStickDriveLayoutCheck -DriveLetter $DriveLetter)) {
    $checks.Add($layoutCheck)
}

foreach ($folder in $ExpectedFolders) {
    $folderPath = Join-Path $root $folder
    Add-Check -Name ("Folder:" + $folder) -Passed (Test-Path -LiteralPath $folderPath -PathType Container) -Detail "Expected folder $folder."
}

$manifestPath = Join-Path $root $ManifestFileName
$manifestExists = Test-Path -LiteralPath $manifestPath -PathType Leaf
Add-Check -Name 'ManifestPresent' -Passed $manifestExists -Detail "Manifest $ManifestFileName at volume root."

$manifestMatched = 0
$manifestMismatched = 0
$manifestMissing = 0
$manifestInvalid = 0
if ($manifestExists) {
    $manifestLines = @(Get-Content -LiteralPath $manifestPath | Where-Object { $_.Trim() -ne '' })
    foreach ($manifestLine in $manifestLines) {
        if ($manifestLine -notmatch '^([0-9a-fA-F]{64})\s+\*?(.+)$') {
            $manifestInvalid++
            continue
        }
        $expectedHash = $Matches[1].ToLowerInvariant()
        $relativePath = $Matches[2].Trim() -replace '/', '\'
        $filePath = Join-Path $root $relativePath

        if (-not (Test-Path -LiteralPath $filePath -PathType Leaf)) {
            $manifestMissing++
            continue
        }

        if ($SkipHash.IsPresent) {
            $manifestMatched++
            continue
        }

        $actualHash = (Get-FileHash -LiteralPath $filePath -Algorithm SHA256).Hash.ToLowerInvariant()
        if ($actualHash -eq $expectedHash) {
            $manifestMatched++
        } else {
            $manifestMismatched++
        }
    }

    $hashesOk = (-not $SkipHash.IsPresent) -and ($manifestMismatched -eq 0) -and ($manifestMissing -eq 0) -and ($manifestInvalid -eq 0) -and ($manifestMatched -gt 0)
    if ($SkipHash.IsPresent) {
        Add-Check -Name 'ManifestParseable' -Passed (($manifestMissing -eq 0) -and ($manifestInvalid -eq 0) -and ($manifestMatched -gt 0)) -Detail ("matched={0} missing={1} invalid={2}" -f $manifestMatched, $manifestMissing, $manifestInvalid)
    } else {
        Add-Check -Name 'ManifestAllHashesMatch' -Passed $hashesOk -Detail ("matched={0} mismatched={1} missing={2} invalid={3}" -f $manifestMatched, $manifestMismatched, $manifestMissing, $manifestInvalid)
    }
}

$failed = @($checks | Where-Object { -not $_.Passed })
$verdict = [PSCustomObject]@{
    Decision  = if ($failed.Count -eq 0) { 'Pass' } else { 'Fail' }
    Drive     = $root
    Checks    = @($checks)
    Failed    = @($failed)
}

Write-Output ("Verification: {0} ({1} checks, {2} failed)" -f $verdict.Decision, $checks.Count, $failed.Count)
foreach ($check in $verdict.Failed) {
    Write-Output ("FAIL  {0}: {1}" -f $check.Name, $check.Detail)
}

if ($PassThru.IsPresent) {
    $verdict
}

if ($verdict.Decision -ne 'Pass') {
    exit 1
}
