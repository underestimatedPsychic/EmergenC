<#
.SYNOPSIS
    Read-only Survival on a Stick environment inventory (Stage 2).

.DESCRIPTION
    Enumerates every disk, partition, volume, Storage Spaces object, and shows the
    host hardware class (CPU, RAM, GPU, OS, firmware, free space).

    This script is strictly read-only. It never partitions, formats, or writes to a
    disk. When -OutputDirectory is supplied it writes inventory.json and
    inventory.txt there; that directory is gitignored because the raw report
    contains disk serial numbers.

.PARAMETER OutputDirectory
    Optional directory for inventory.json and inventory.txt. Created when missing.

.PARAMETER Redacted
    Omits serial numbers from all output (safe to share). Default output includes
    serials for the operator's local records.

.PARAMETER PassThru
    Returns the inventory object to the pipeline.

.EXAMPLE
    .\Get-SurvivalOnAStickInventory.ps1 -OutputDirectory ..\inventory

.EXAMPLE
    .\Get-SurvivalOnAStickInventory.ps1 -Redacted -PassThru

.NOTES
    Safety contract: docs/safety.md. Read-only.
#>
[CmdletBinding()]
param(
    [Parameter()]
    [string]$OutputDirectory,

    [Parameter()]
    [switch]$Redacted,

    [Parameter()]
    [switch]$PassThru
)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'SurvivalOnAStick.Guardrail.psm1') -Force

function Get-SurvivalOnAStickHardware {
    $processor = Get-CimInstance -ClassName Win32_Processor | Select-Object -First 1
    $memoryModules = @(Get-CimInstance -ClassName Win32_PhysicalMemory)
    $memoryBytes = ($memoryModules | Measure-Object -Property Capacity -Sum).Sum
    $videoControllers = @(Get-CimInstance -ClassName Win32_VideoController)
    $operatingSystem = Get-CimInstance -ClassName Win32_OperatingSystem

    $gpus = foreach ($controller in $videoControllers) {
        $memoryMiB = $null
        $smi = Get-Command -Name 'nvidia-smi' -ErrorAction SilentlyContinue
        if ($smi -and ($controller.Name -match 'NVIDIA')) {
            try {
                $smiOutput = & $smi.Source --query-gpu=memory.total --format=csv,noheader,nounits 2>$null | Select-Object -First 1
                if ($smiOutput) {
                    $memoryMiB = [double]($smiOutput.ToString().Trim())
                }
            } catch {
                $memoryMiB = $null
            }
        }

        [PSCustomObject]@{
            Name      = [string]$controller.Name
            MemoryMiB = $memoryMiB
        }
    }

    [PSCustomObject]@{
        CpuName          = [string]$processor.Name
        CpuCores         = [int]$processor.NumberOfCores
        CpuLogical       = [int]$processor.NumberOfLogicalProcessors
        RamGiB           = if ($memoryBytes) { [math]::Round($memoryBytes / 1GB, 1) } else { 0 }
        Gpus             = @($gpus)
        OperatingSystem  = [string]$operatingSystem.Caption
        OsVersion        = [string]$operatingSystem.Version
        FirmwareType     = [string]$env:firmware_type
        PowerShell       = $PSVersionTable.PSVersion.ToString()
    }
}

function Get-SurvivalOnAStickVolumeSpace {
    $drives = @(Get-PSDrive -PSProvider FileSystem)
    foreach ($drive in $drives) {
        [PSCustomObject]@{
            Name        = [string]$drive.Name
            Root        = [string]$drive.Root
            UsedGiB     = if ($drive.Used) { [math]::Round($drive.Used / 1GB, 1) } else { 0 }
            FreeGiB     = if ($drive.Free) { [math]::Round($drive.Free / 1GB, 1) } else { 0 }
        }
    }
}

$diskRecords = @(Get-SurvivalOnAStickDiskInventory)
if ($Redacted.IsPresent) {
    foreach ($record in $diskRecords) {
        $record.SerialNumber = '<redacted>'
    }
}

$inventory = [PSCustomObject]@{
    GeneratedAtUtc = (Get-Date).ToUniversalTime().ToString('o')
    Redacted       = [bool]$Redacted.IsPresent
    Hardware       = Get-SurvivalOnAStickHardware
    Disks          = $diskRecords
    StoragePools   = @(Get-StoragePool -ErrorAction SilentlyContinue | ForEach-Object {
        [PSCustomObject]@{
            FriendlyName      = [string]$_.FriendlyName
            IsPrimordial      = [bool]$_.IsPrimordial
            OperationalStatus = ([string]::Join(',', @($_.OperationalStatus)))
            HealthStatus      = [string]$_.HealthStatus
        }
    })
    VirtualDisks   = @(Get-VirtualDisk -ErrorAction SilentlyContinue | ForEach-Object {
        [PSCustomObject]@{
            FriendlyName  = [string]$_.FriendlyName
            HealthStatus  = [string]$_.HealthStatus
            SizeGiB       = [math]::Round([double]$_.Size / 1GB, 1)
        }
    })
    Subsystems     = @(Get-StorageSubSystem -ErrorAction SilentlyContinue | ForEach-Object {
        [PSCustomObject]@{
            FriendlyName = [string]$_.FriendlyName
            HealthStatus = [string]$_.HealthStatus
        }
    })
    FreeSpace      = @(Get-SurvivalOnAStickVolumeSpace)
}

$lines = [System.Collections.Generic.List[string]]::new()
$lines.Add("Survival on a Stick read-only inventory — $($inventory.GeneratedAtUtc)")
$lines.Add("Hardware: $($inventory.Hardware.CpuName) | $($inventory.Hardware.CpuCores) cores / $($inventory.Hardware.CpuLogical) threads | $($inventory.Hardware.RamGiB) GiB RAM | $($inventory.Hardware.OperatingSystem) | firmware $($inventory.Hardware.FirmwareType)")
$lines.Add('')
$lines.Add('Disks:')
foreach ($disk in $inventory.Disks) {
    $lines.Add(("  [{0}] {1} | bus {2} | {3} GiB | serial {4} | boot {5} | system {6} | raid {7} | pool {8} | dynamic {9} | offline {10} | partitions {11}" -f `
        $disk.Number, $disk.FriendlyName, $disk.BusType, $disk.SizeGiB, $disk.SerialNumber, $disk.IsBoot, $disk.IsSystem, $disk.IsRaidMember, $disk.InStoragePool, $disk.IsDynamic, $disk.IsOffline, (($disk.PartitionTypes) -join ',')))
}
$lines.Add('')
$lines.Add("Storage pools: $(($inventory.StoragePools | ForEach-Object { "$($_.FriendlyName)[primordial=$($_.IsPrimordial)]" }) -join ', ')")
$lines.Add("Virtual disks: $($inventory.VirtualDisks.Count)")

Write-Output ($lines -join [Environment]::NewLine)

if ($OutputDirectory) {
    $resolvedOutput = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputDirectory)
    if (-not (Test-Path -LiteralPath $resolvedOutput)) {
        New-Item -ItemType Directory -Path $resolvedOutput -Force | Out-Null
    }

    $jsonPath = Join-Path $resolvedOutput 'inventory.json'
    $textPath = Join-Path $resolvedOutput 'inventory.txt'
    $inventory | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $jsonPath -Encoding UTF8
    $lines | Set-Content -LiteralPath $textPath -Encoding UTF8
    Write-Verbose "Wrote $jsonPath"
    Write-Verbose "Wrote $textPath"
}

if ($PassThru.IsPresent) {
    $inventory
}
