<#
.SYNOPSIS
    Privacy and secret-leak check for tracked files in the Survival on a Stick repository.

.DESCRIPTION
    Fails (exit code 1) when git-tracked files:
    - are under forbidden paths or file types: inventory/, logs/, payload/,
      downloads/, *.kdbx, *.hc, *.key, *.keyfile, *.log, *.part, or names
      containing 'header-backup';
    - contain the serial number of a currently connected disk (read-only
      Get-Disk / Get-PhysicalDisk lookup; skipped with -SkipDiskSerialScan or
      when the storage cmdlets are unavailable, for example on a CI runner).

    Intended for the local pre-commit hook (.githooks/pre-commit) and CI
    (.github/workflows/privacy-check.yml). Untracked/gitignored files are not
    examined; only what git would publish is checked.

.PARAMETER RepoPath
    Repository root to check. Default: the parent folder of scripts/.

.PARAMETER SkipDiskSerialScan
    Skip the connected-disk serial comparison.

.PARAMETER PassThru
    Return problem objects to the pipeline.

.EXAMPLE
    .\Test-SurvivalOnAStickRepoPrivacy.ps1

.NOTES
    Read-only. Never prints a full disk serial.
#>
[CmdletBinding()]
param(
    [Parameter()]
    [string]$RepoPath = (Split-Path -Parent $PSScriptRoot),

    [Parameter()]
    [switch]$SkipDiskSerialScan,

    [Parameter()]
    [switch]$PassThru
)

$ErrorActionPreference = 'Stop'

$resolvedRepo = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($RepoPath)
$problems = [System.Collections.Generic.List[object]]::new()

$tracked = @(& git -C $resolvedRepo ls-files)
if ($LASTEXITCODE -ne 0) {
    throw "git ls-files failed in $resolvedRepo"
}

$forbiddenPathRegex = '^(inventory|logs|payload|downloads)/|\.kdbx$|\.kdbx\.|\.hc$|\.key$|\.keyfile$|\.log$|\.part$|header[-_]?backup'

foreach ($file in $tracked) {
    if ($file -match $forbiddenPathRegex) {
        $problems.Add([PSCustomObject]@{
            Check  = 'ForbiddenPath'
            File   = $file
            Detail = 'Forbidden path or file type is tracked in git.'
        })
    }
}

if (-not $SkipDiskSerialScan.IsPresent) {
    $serialCandidates = [System.Collections.Generic.List[string]]::new()
    try {
        foreach ($disk in @(Get-Disk -ErrorAction Stop)) {
            if ($disk.SerialNumber) { $serialCandidates.Add(([string]$disk.SerialNumber).Trim()) }
        }
    } catch {
        Write-Verbose "Get-Disk unavailable; skipping that serial source. $($_.Exception.Message)"
    }
    try {
        foreach ($physicalDisk in @(Get-PhysicalDisk -ErrorAction SilentlyContinue)) {
            if ($physicalDisk.SerialNumber) { $serialCandidates.Add(([string]$physicalDisk.SerialNumber).Trim()) }
        }
    } catch {
        Write-Verbose "Get-PhysicalDisk unavailable; skipping that serial source. $($_.Exception.Message)"
    }

    $serials = @($serialCandidates | Where-Object { $_.Length -ge 8 -and $_ -notmatch '^0+$' } | Select-Object -Unique)
    foreach ($serial in $serials) {
        $hits = @(& git -C $resolvedRepo grep -n -I -i -F -- $serial 2>$null)
        if ($LASTEXITCODE -eq 0 -and $hits.Count -gt 0) {
            $masked = $serial.Substring(0, 2) + '***' + $serial.Substring($serial.Length - 2)
            foreach ($hit in $hits) {
                $file = ($hit -split ':', 2)[0]
                $problems.Add([PSCustomObject]@{
                    Check  = 'DiskSerial'
                    File   = $file
                    Detail = "Tracked content matches a connected disk serial (masked $masked)."
                })
            }
        }
    }
}

if ($problems.Count -gt 0) {
    $problems | Format-Table Check, File, Detail -AutoSize | Out-String | Write-Output
    Write-Output ("Privacy check FAILED: {0} problem(s) across {1} tracked files." -f $problems.Count, $tracked.Count)
} else {
    Write-Output ("Privacy check passed ({0} tracked files scanned)." -f $tracked.Count)
}

if ($PassThru.IsPresent) {
    $problems
}

if ($problems.Count -gt 0) {
    exit 1
}

exit 0
