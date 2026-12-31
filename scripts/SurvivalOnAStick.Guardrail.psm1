#requires -Version 5.1

<#
.SYNOPSIS
    Shared guardrail logic for the Survival on a Stick emergency drive.

.DESCRIPTION
    Read-only inventory and target-safety evaluation helpers.

    Nothing in this module writes to a disk. It only enumerates disks and decides
    whether a candidate device is eligible to be a target. All destructive steps
    remain manual and require the separate Stage 8 approval gate.

.NOTES
    Safety contract: docs/safety.md.
#>

function Get-SurvivalOnAStickPropertyValue {
    <#
    .SYNOPSIS
        Safely reads a property value from an object, returning a default when absent.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        $InputObject,

        [Parameter(Mandatory)]
        [string]$Name,

        [Parameter()]
        $DefaultValue = $null
    )

    $property = $InputObject.PSObject.Properties[$Name]
    if ($null -eq $property -or $null -eq $property.Value) {
        return $DefaultValue
    }

    return $property.Value
}

function New-SurvivalOnAStickReason {
    <#
    .SYNOPSIS
        Creates a structured refusal reason.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Code,

        [Parameter(Mandatory)]
        [string]$Detail
    )

    return [PSCustomObject]@{
        Code   = $Code
        Detail = $Detail
    }
}

function New-SurvivalOnAStickCheck {
    <#
    .SYNOPSIS
        Creates a structured check result.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Name,

        [Parameter(Mandatory)]
        [bool]$Passed,

        [Parameter(Mandatory)]
        [string]$Detail
    )

    return [PSCustomObject]@{
        Name   = $Name
        Passed = $Passed
        Detail = $Detail
    }
}

function Get-SurvivalOnAStickDiskInventory {
    <#
    .SYNOPSIS
        Enumerates disks as normalised, read-only records.

    .DESCRIPTION
        Combines Get-Disk, Get-PhysicalDisk, Get-Partition, Get-Volume, and Storage
        cmdlets into one normalised record per disk. Records include RAID, Storage
        Spaces, and dynamic-disk indicators so the target-safety evaluator can
        hard-refuse members.

    .OUTPUTS
        PSCustomObject[] — one record per disk.

    .NOTES
        Read-only. Never writes to any disk.
    #>
    [CmdletBinding()]
    param()

    $physicalDisks = @(Get-PhysicalDisk -ErrorAction SilentlyContinue)
    $partitions = @(Get-Partition -ErrorAction SilentlyContinue)
    $volumes = @(Get-Volume -ErrorAction SilentlyContinue)
    $diagnostics = [System.Collections.Generic.List[string]]::new()

    $virtualDiskMembers = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $poolMemberSerials = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    try {
        foreach ($virtualDisk in @(Get-VirtualDisk -ErrorAction SilentlyContinue)) {
            foreach ($member in @(Get-PhysicalDisk -VirtualDisk $virtualDisk -ErrorAction SilentlyContinue)) {
                if ($member.SerialNumber) {
                    [void]$virtualDiskMembers.Add(([string]$member.SerialNumber).Trim())
                }
            }
        }
    } catch {
        $diagnostics.Add("Virtual disk membership could not be enumerated: $($_.Exception.Message)")
    }

    try {
        foreach ($pool in @(Get-StoragePool -ErrorAction SilentlyContinue | Where-Object { -not $_.IsPrimordial })) {
            foreach ($member in @(Get-PhysicalDisk -StoragePool $pool -ErrorAction SilentlyContinue)) {
                if ($member.SerialNumber) {
                    [void]$poolMemberSerials.Add(([string]$member.SerialNumber).Trim())
                }
            }
        }
    } catch {
        $diagnostics.Add("Storage pool membership could not be enumerated: $($_.Exception.Message)")
    }

    $records = foreach ($disk in @(Get-Disk)) {
        $number = [int]$disk.Number
        $serial = ''
        if ($null -ne $disk.SerialNumber) {
            $serial = ([string]$disk.SerialNumber).Trim()
        }

        $physical = $physicalDisks | Where-Object { [int]$_.DeviceId -eq $number } | Select-Object -First 1
        if (-not $physical -and $serial -ne '') {
            $physical = $physicalDisks | Where-Object { ([string]$_.SerialNumber).Trim() -eq $serial } | Select-Object -First 1
        }
        $physicalCorrelated = [bool]$physical

        $diskPartitions = @($partitions | Where-Object { [int]$_.DiskNumber -eq $number })
        $drives = @($diskPartitions | Where-Object { $_.DriveLetter } | ForEach-Object { [string]$_.DriveLetter })
        $diskVolumes = @($volumes | Where-Object { $_.DriveLetter -and ($drives -contains [string]$_.DriveLetter) })

        $partitionTypes = @($diskPartitions | ForEach-Object { [string]$_.Type } | Select-Object -Unique)
        $isDynamic = @($partitionTypes | Where-Object { $_ -match 'Dynamic' }).Count -gt 0

        $busType = [string]$disk.BusType
        $physicalBus = ''
        if ($physical) {
            $physicalBus = [string]$physical.BusType
        }

        $isRaidMember = ($busType -eq 'RAID') -or ($physicalBus -eq 'RAID')
        $inStoragePool = ($serial -ne '') -and ($virtualDiskMembers.Contains($serial) -or $poolMemberSerials.Contains($serial))

        $sizeBytes = [double]$disk.Size
        $sizeGiB = [math]::Round($sizeBytes / 1GB, 2)

        [PSCustomObject]@{
            Number            = $number
            FriendlyName      = [string]$disk.FriendlyName
            SerialNumber      = $serial
            BusType           = $busType
            PhysicalBusType   = $physicalBus
            MediaType         = if ($physical) { [string]$physical.MediaType } else { '' }
            SizeBytes         = $sizeBytes
            SizeGiB           = $sizeGiB
            PartitionStyle    = [string]$disk.PartitionStyle
            OperationalStatus = ([string]::Join(',', @($disk.OperationalStatus)))
            IsBoot            = [bool]$disk.IsBoot
            IsSystem          = [bool]$disk.IsSystem
            BootFromDisk      = [bool]$disk.BootFromDisk
            IsOffline         = [bool]$disk.IsOffline
            IsRaidMember      = [bool]$isRaidMember
            InStoragePool     = [bool]$inStoragePool
            IsDynamic         = [bool]$isDynamic
            PhysicalDiskCorrelated = $physicalCorrelated
            PartitionTypes    = $partitionTypes
            DriveLetters      = $drives
            VolumeLabels      = @($diskVolumes | ForEach-Object { [string]$_.FileSystemLabel })
            FileSystems       = @($diskVolumes | ForEach-Object { [string]$_.FileSystem })
        }
    }

    if ($diagnostics.Count -gt 0) {
        Write-Warning ($diagnostics -join '; ')
    }

    return $records
}

function Get-SurvivalOnAStickRefusalReason {
    <#
    .SYNOPSIS
        Evaluates one disk record against the Survival on a Stick target-safety rules.

    .DESCRIPTION
        Returns a list of refusal reasons. An empty list means the disk record
        passes every single-disk check. Cross-disk checks (duplicate serials,
        exactly one USB device connected) are done by Test-SurvivalOnAStickTargetSelection.

    .OUTPUTS
        PSCustomObject[] — refusal reasons (Code, Detail). Empty when the record passes.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        $Disk,

        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$ApprovedSerial,

        [Parameter()]
        [double]$ExpectedSizeGiB = 931,

        [Parameter()]
        [double]$SizeToleranceGiB = 60
    )

    $reasons = [System.Collections.Generic.List[object]]::new()

    $busType = [string](Get-SurvivalOnAStickPropertyValue $Disk 'BusType' '')
    $physicalBusType = [string](Get-SurvivalOnAStickPropertyValue $Disk 'PhysicalBusType' '')
    $serial = ([string](Get-SurvivalOnAStickPropertyValue $Disk 'SerialNumber' '')).Trim()
    $friendlyName = [string](Get-SurvivalOnAStickPropertyValue $Disk 'FriendlyName' '')
    $sizeGiB = [double](Get-SurvivalOnAStickPropertyValue $Disk 'SizeGiB' 0)
    $isBoot = [bool](Get-SurvivalOnAStickPropertyValue $Disk 'IsBoot' $false)
    $isSystem = [bool](Get-SurvivalOnAStickPropertyValue $Disk 'IsSystem' $false)
    $bootFromDisk = [bool](Get-SurvivalOnAStickPropertyValue $Disk 'BootFromDisk' $false)
    $isOffline = [bool](Get-SurvivalOnAStickPropertyValue $Disk 'IsOffline' $false)
    $isRaidMember = [bool](Get-SurvivalOnAStickPropertyValue $Disk 'IsRaidMember' $false)
    $inStoragePool = [bool](Get-SurvivalOnAStickPropertyValue $Disk 'InStoragePool' $false)
    $isDynamic = [bool](Get-SurvivalOnAStickPropertyValue $Disk 'IsDynamic' $false)
    $physicalDiskCorrelated = [bool](Get-SurvivalOnAStickPropertyValue $Disk 'PhysicalDiskCorrelated' $true)

    if ($busType -ne 'USB') {
        $reasons.Add((New-SurvivalOnAStickReason -Code 'BUS_TYPE_NOT_USB' -Detail "Disk '$friendlyName' has BusType '$busType'; target must be USB."))
    }

    if ($isBoot -or $isSystem -or $bootFromDisk) {
        $reasons.Add((New-SurvivalOnAStickReason -Code 'BOOT_OR_SYSTEM_DISK' -Detail "Disk '$friendlyName' is the boot/system disk."))
    }

    if ($isOffline) {
        $reasons.Add((New-SurvivalOnAStickReason -Code 'DISK_OFFLINE' -Detail "Disk '$friendlyName' is offline."))
    }

    if ($isRaidMember -or $busType -eq 'RAID' -or $physicalBusType -eq 'RAID') {
        $reasons.Add((New-SurvivalOnAStickReason -Code 'RAID_MEMBER' -Detail "Disk '$friendlyName' is a RAID disk or controller-array member (BusType '$busType')."))
    }

    if ($inStoragePool) {
        $reasons.Add((New-SurvivalOnAStickReason -Code 'STORAGE_POOL_MEMBER' -Detail "Disk '$friendlyName' is a Storage Spaces pool member."))
    }

    if ($isDynamic) {
        $reasons.Add((New-SurvivalOnAStickReason -Code 'DYNAMIC_DISK' -Detail "Disk '$friendlyName' is a dynamic disk."))
    }

    if (-not $physicalDiskCorrelated) {
        $reasons.Add((New-SurvivalOnAStickReason -Code 'PHYSICAL_DISK_UNVERIFIED' -Detail "Disk '$friendlyName' could not be correlated with a Get-PhysicalDisk record; controller-masked members are refused."))
    }

    if ([string]::IsNullOrWhiteSpace($serial)) {
        $reasons.Add((New-SurvivalOnAStickReason -Code 'MISSING_SERIAL' -Detail "Disk '$friendlyName' has no readable serial number."))
    }

    if ([string]::IsNullOrWhiteSpace($ApprovedSerial)) {
        $reasons.Add((New-SurvivalOnAStickReason -Code 'NO_APPROVED_SERIAL' -Detail 'No approved target serial was supplied.'))
    } elseif (-not [string]::IsNullOrWhiteSpace($serial) -and
        -not [string]::Equals($serial, $ApprovedSerial.Trim(), [System.StringComparison]::OrdinalIgnoreCase)) {
        $reasons.Add((New-SurvivalOnAStickReason -Code 'SERIAL_NOT_APPROVED' -Detail "Disk '$friendlyName' serial does not match the approved target serial."))
    }

    if ($sizeGiB -lt ($ExpectedSizeGiB - $SizeToleranceGiB) -or $sizeGiB -gt ($ExpectedSizeGiB + $SizeToleranceGiB)) {
        $reasons.Add((New-SurvivalOnAStickReason -Code 'SIZE_OUT_OF_RANGE' -Detail "Disk '$friendlyName' is $sizeGiB GiB; expected $ExpectedSizeGiB +/- $SizeToleranceGiB GiB."))
    }

    return @($reasons)
}

function Test-SurvivalOnAStickTargetSelection {
    <#
    .SYNOPSIS
        Evaluates a disk inventory and returns an allow/refuse verdict for the target.

    .DESCRIPTION
        Enforces the cross-disk rules from docs/safety.md:
        - exactly one USB storage device connected,
        - no duplicate serial numbers,
        - the single USB device passes every single-disk refusal rule.

    .OUTPUTS
        PSCustomObject with Decision ('Allowed' or 'Refused'), Target, Reasons, Checks.

    .EXAMPLE
        $disks = Get-SurvivalOnAStickDiskInventory
        Test-SurvivalOnAStickTargetSelection -Disk $disks -ApprovedSerial 'ABC123' -ExpectedSizeGiB 931
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$Disk,

        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$ApprovedSerial,

        [Parameter()]
        [double]$ExpectedSizeGiB = 931,

        [Parameter()]
        [double]$SizeToleranceGiB = 60
    )

    $reasons = [System.Collections.Generic.List[object]]::new()
    $checks = [System.Collections.Generic.List[object]]::new()
    $target = $null

    $usbDisks = @($Disk | Where-Object { [string](Get-SurvivalOnAStickPropertyValue $_ 'BusType' '') -eq 'USB' })

    if ($usbDisks.Count -eq 0) {
        $reasons.Add((New-SurvivalOnAStickReason -Code 'NO_USB_DISK' -Detail 'No USB disk is connected.'))
        $checks.Add((New-SurvivalOnAStickCheck -Name 'SingleUsbDisk' -Passed $false -Detail 'No USB disk connected.'))
    } elseif ($usbDisks.Count -gt 1) {
        $serials = @($usbDisks | ForEach-Object { [string](Get-SurvivalOnAStickPropertyValue $_ 'SerialNumber' '(no serial)') })
        $reasons.Add((New-SurvivalOnAStickReason -Code 'MULTIPLE_USB_DISKS_CONNECTED' -Detail ("{0} USB disks are connected ({1}); unplug every USB storage device except the target." -f $usbDisks.Count, ($serials -join ', '))))
        $checks.Add((New-SurvivalOnAStickCheck -Name 'SingleUsbDisk' -Passed $false -Detail ("{0} USB disks connected." -f $usbDisks.Count)))
    } else {
        $target = $usbDisks[0]
        $checks.Add((New-SurvivalOnAStickCheck -Name 'SingleUsbDisk' -Passed $true -Detail 'Exactly one USB disk is connected.'))
    }

    $nonEmptySerials = @($Disk | ForEach-Object { ([string](Get-SurvivalOnAStickPropertyValue $_ 'SerialNumber' '')).Trim() } | Where-Object { $_ -ne '' })
    $duplicateSerials = @($nonEmptySerials | Group-Object | Where-Object { $_.Count -gt 1 } | ForEach-Object { $_.Name })
    if ($duplicateSerials.Count -gt 0) {
        $reasons.Add((New-SurvivalOnAStickReason -Code 'DUPLICATE_SERIAL' -Detail ("Duplicate serial number(s): {0}" -f ($duplicateSerials -join ', '))))
        $checks.Add((New-SurvivalOnAStickCheck -Name 'UniqueSerials' -Passed $false -Detail 'Duplicate serial numbers present.'))
    } else {
        $checks.Add((New-SurvivalOnAStickCheck -Name 'UniqueSerials' -Passed $true -Detail 'All disk serial numbers are unique.'))
    }

    if ($target) {
        $diskReasons = @(Get-SurvivalOnAStickRefusalReason -Disk $target -ApprovedSerial $ApprovedSerial -ExpectedSizeGiB $ExpectedSizeGiB -SizeToleranceGiB $SizeToleranceGiB)
        foreach ($diskReason in $diskReasons) {
            $reasons.Add($diskReason)
        }

        $targetBusType = [string](Get-SurvivalOnAStickPropertyValue $target 'BusType' '')
        $targetSerial = ([string](Get-SurvivalOnAStickPropertyValue $target 'SerialNumber' '')).Trim()
        $checks.Add((New-SurvivalOnAStickCheck -Name 'TargetIsUsb' -Passed ($targetBusType -eq 'USB') -Detail ("Target BusType: " + $targetBusType)))
        $checks.Add((New-SurvivalOnAStickCheck -Name 'TargetSerialApproved' -Passed (-not [string]::IsNullOrWhiteSpace($ApprovedSerial) -and [string]::Equals($targetSerial, $ApprovedSerial.Trim(), [System.StringComparison]::OrdinalIgnoreCase)) -Detail ("Approved serial supplied: " + (-not [string]::IsNullOrWhiteSpace($ApprovedSerial)))))
    }

    $decision = if ($reasons.Count -eq 0) { 'Allowed' } else { 'Refused' }

    return [PSCustomObject]@{
        Decision = $decision
        Target   = $target
        Reasons  = @($reasons)
        Checks   = @($checks)
    }
}

function Get-SurvivalOnAStickDriveLayoutCheck {
    <#
    .SYNOPSIS
        Checks that a mounted drive letter is an exFAT USB volume with a Ventoy boot partition.

    .DESCRIPTION
        Read-only layout checks shared by the write-verification and payload-copy scripts.
        Returns Name/Passed/Detail check records so callers can include them in their verdict.

    .OUTPUTS
        PSCustomObject[] — check records.

    .EXAMPLE
        Get-SurvivalOnAStickDriveLayoutCheck -DriveLetter E
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$DriveLetter
    )

    $checks = [System.Collections.Generic.List[object]]::new()
    $letter = $DriveLetter.Trim().TrimEnd(':').ToUpperInvariant()
    $root = "${letter}:\"

    $checks.Add((New-SurvivalOnAStickCheck -Name 'VolumePresent' -Passed (Test-Path -LiteralPath $root) -Detail "Volume $root present."))

    $volume = Get-Volume -DriveLetter $letter -ErrorAction SilentlyContinue
    $checks.Add((New-SurvivalOnAStickCheck -Name 'FileSystemExfat' -Passed ([bool]$volume -and ([string]$volume.FileSystem -eq 'exFAT')) -Detail ("FileSystem: " + $(if ($volume) { [string]$volume.FileSystem } else { 'not found' }))))

    $partition = Get-Partition -DriveLetter $letter -ErrorAction SilentlyContinue | Select-Object -First 1
    $disk = $null
    if ($partition) {
        $disk = Get-Disk -Number $partition.DiskNumber -ErrorAction SilentlyContinue
    }

    $targetBusType = if ($disk) { [string]$disk.BusType } else { 'disk not found' }
    $checks.Add((New-SurvivalOnAStickCheck -Name 'DiskIsUsb' -Passed ([bool]$disk -and ($targetBusType -eq 'USB')) -Detail ("BusType: " + $targetBusType)))
    $checks.Add((New-SurvivalOnAStickCheck -Name 'TargetNotBootOrSystem' -Passed ([bool]$disk -and (-not $disk.IsBoot) -and (-not $disk.IsSystem)) -Detail ("IsBoot=$($disk.IsBoot) IsSystem=$($disk.IsSystem)")))

    $ventoyPartition = $false
    if ($disk) {
        $diskPartitions = @(Get-Partition -DiskNumber $disk.Number -ErrorAction SilentlyContinue)
        foreach ($diskPartition in $diskPartitions) {
            $partitionVolume = $diskPartition | Get-Volume -ErrorAction SilentlyContinue
            if ($partitionVolume -and ([string]$partitionVolume.FileSystemLabel -eq 'VTOYEFI')) {
                $ventoyPartition = $true
            }
        }
    }
    $checks.Add((New-SurvivalOnAStickCheck -Name 'VentoyBootPartition' -Passed $ventoyPartition -Detail 'A VTOYEFI partition exists on the target disk.'))

    return @($checks)
}

Export-ModuleMember -Function Get-SurvivalOnAStickDiskInventory, Get-SurvivalOnAStickRefusalReason, Test-SurvivalOnAStickTargetSelection, Get-SurvivalOnAStickPropertyValue, Get-SurvivalOnAStickDriveLayoutCheck
