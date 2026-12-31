<#
.SYNOPSIS
    Survival on a Stick target-safety gate (Stage 5). Read-only evaluation; never writes to a disk.

.DESCRIPTION
    Evaluates the connected disks and returns an Allowed/Refused verdict for the
    single USB device that matches the approved target serial.

    Refusal rules enforced here:
    - target must be USB storage,
    - internal/system/boot disks are refused,
    - RAID disks and controller-array members are refused,
    - Storage Spaces pool members and dynamic disks are refused,
    - missing or duplicate serial numbers are refused,
    - serial must match the approved serial,
    - size must be within ExpectedSizeGiB +/- SizeToleranceGiB,
    - exactly one USB storage device must be connected.

    This script only evaluates and logs. It does NOT install Ventoy, format, or copy
    anything. Those actions stay manual under the separate Stage 8 approval gate.

.PARAMETER ApprovedSerial
    The serial number recorded for the approved target in docs/media.md.

.PARAMETER InventoryFile
    Optional path to an inventory.json produced by Get-SurvivalOnAStickInventory.ps1.
    When omitted the live disks are enumerated read-only.

.PARAMETER ExpectedSizeGiB
    Expected usable size in GiB. Default 931 (1 TB nominal).

.PARAMETER SizeToleranceGiB
    Allowed deviation from ExpectedSizeGiB. Default 60.

.PARAMETER LogPath
    Optional path to append a timestamped dry-run evaluation line.

.PARAMETER PassThru
    Returns the verdict object to the pipeline.

.EXAMPLE
    .\Test-SurvivalOnAStickTarget.ps1 -ApprovedSerial 'SERIAL123' -LogPath ..\logs\target-gate.log

.NOTES
    Safety contract: docs/safety.md. Read-only.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [AllowEmptyString()]
    [string]$ApprovedSerial,

    [Parameter()]
    [string]$InventoryFile,

    [Parameter()]
    [double]$ExpectedSizeGiB = 931,

    [Parameter()]
    [double]$SizeToleranceGiB = 60,

    [Parameter()]
    [string]$LogPath,

    [Parameter()]
    [switch]$PassThru
)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'SurvivalOnAStick.Guardrail.psm1') -Force

if ($InventoryFile) {
    $resolvedInventory = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($InventoryFile)
    $inventory = Get-Content -LiteralPath $resolvedInventory -Raw | ConvertFrom-Json
    $disks = @($inventory.Disks)
} else {
    $disks = @(Get-SurvivalOnAStickDiskInventory)
}

$verdict = Test-SurvivalOnAStickTargetSelection -Disk $disks -ApprovedSerial $ApprovedSerial -ExpectedSizeGiB $ExpectedSizeGiB -SizeToleranceGiB $SizeToleranceGiB

Write-Output ("Decision: {0}" -f $verdict.Decision)
if ($verdict.Target) {
    Write-Output ("Target:   [{0}] {1} | bus {2} | {3} GiB | serial {4}" -f $verdict.Target.Number, $verdict.Target.FriendlyName, $verdict.Target.BusType, $verdict.Target.SizeGiB, $verdict.Target.SerialNumber)
}
foreach ($reason in $verdict.Reasons) {
    Write-Output ("REFUSED  {0}: {1}" -f $reason.Code, $reason.Detail)
}

if ($LogPath) {
    $resolvedLog = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($LogPath)
    $logDirectory = Split-Path -Path $resolvedLog -Parent
    if ($logDirectory -and -not (Test-Path -LiteralPath $logDirectory)) {
        New-Item -ItemType Directory -Path $logDirectory -Force | Out-Null
    }

    $targetSummary = if ($verdict.Target) {
        ("[{0}] {1} serial={2} bus={3} sizeGiB={4}" -f $verdict.Target.Number, $verdict.Target.FriendlyName, $verdict.Target.SerialNumber, $verdict.Target.BusType, $verdict.Target.SizeGiB)
    } else {
        '(no USB target)'
    }
    $reasonCodes = @($verdict.Reasons | ForEach-Object { $_.Code })
    $logLine = "{0} | decision={1} | target={2} | reasons={3}" -f (Get-Date).ToString('o'), $verdict.Decision, $targetSummary, ($(if ($reasonCodes.Count) { $reasonCodes -join ',' } else { 'none' }))
    Add-Content -LiteralPath $resolvedLog -Value $logLine -Encoding UTF8
}

if ($PassThru.IsPresent) {
    $verdict
}

if ($verdict.Decision -ne 'Allowed') {
    exit 1
}
