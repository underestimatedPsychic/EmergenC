<#
.SYNOPSIS
    Pester tests for the Survival on a Stick guardrail target-safety logic.

.DESCRIPTION
    Uses synthetic disk records only; no real disks are read or written.

    Run with:
        Invoke-Pester -Path .\scripts\tests\SurvivalOnAStick.Guardrail.Tests.ps1
#>

BeforeAll {
    $script:ModulePath = Join-Path (Split-Path -Parent $PSScriptRoot) 'SurvivalOnAStick.Guardrail.psm1'
    Import-Module $script:ModulePath -Force

    function New-TestDisk {
        param(
            [int]$Number = 4,
            [string]$FriendlyName = 'Test USB SSD',
            [string]$SerialNumber = 'TARGET1',
            [string]$BusType = 'USB',
            [double]$SizeGiB = 931,
            [bool]$IsBoot = $false,
            [bool]$IsSystem = $false,
            [bool]$BootFromDisk = $false,
            [bool]$IsOffline = $false,
            [bool]$IsRaidMember = $false,
            [bool]$InStoragePool = $false,
            [bool]$IsDynamic = $false,
            [bool]$PhysicalDiskCorrelated = $true
        )

        [PSCustomObject]@{
            Number                 = $Number
            FriendlyName           = $FriendlyName
            SerialNumber           = $SerialNumber
            BusType                = $BusType
            PhysicalBusType        = $BusType
            MediaType              = 'SSD'
            SizeBytes              = $SizeGiB * 1GB
            SizeGiB                = $SizeGiB
            PartitionStyle         = 'GPT'
            OperationalStatus      = 'Online'
            IsBoot                 = $IsBoot
            IsSystem               = $IsSystem
            BootFromDisk           = $BootFromDisk
            IsOffline              = $IsOffline
            IsRaidMember           = $IsRaidMember
            InStoragePool          = $InStoragePool
            IsDynamic              = $IsDynamic
            PhysicalDiskCorrelated = $PhysicalDiskCorrelated
            PartitionTypes         = @('Basic')
            DriveLetters           = @()
            VolumeLabels           = @()
            FileSystems            = @()
        }
    }

    function Get-ReasonCode {
        param($Verdict)
        @($Verdict.Reasons | ForEach-Object { $_.Code })
    }
}

Describe 'Test-SurvivalOnAStickTargetSelection' {
    It 'allows a single approved USB target with matching serial and size' {
        $disks = @(New-TestDisk -BusType 'USB' -SerialNumber 'TARGET1' -SizeGiB 931)

        $verdict = Test-SurvivalOnAStickTargetSelection -Disk $disks -ApprovedSerial 'TARGET1'

        $verdict.Decision | Should -Be 'Allowed'
        @($verdict.Reasons).Count | Should -Be 0
    }

    It 'refuses an internal NVMe system disk' {
        $disks = @(New-TestDisk -BusType 'NVMe' -SerialNumber 'INTERNAL' -SizeGiB 465 -IsBoot $true -IsSystem $true -BootFromDisk $true)

        $verdict = Test-SurvivalOnAStickTargetSelection -Disk $disks -ApprovedSerial 'INTERNAL'

        $verdict.Decision | Should -Be 'Refused'
        (Get-ReasonCode $verdict) | Should -Contain 'NO_USB_DISK'
    }

    It 'records non-USB and boot/system refusal reasons for an internal disk' {
        $disk = New-TestDisk -BusType 'NVMe' -SerialNumber 'INTERNAL' -SizeGiB 465 -IsBoot $true -IsSystem $true -BootFromDisk $true

        $reasons = @(Get-SurvivalOnAStickRefusalReason -Disk $disk -ApprovedSerial 'INTERNAL')
        $codes = @($reasons | ForEach-Object { $_.Code })

        $codes | Should -Contain 'BUS_TYPE_NOT_USB'
        $codes | Should -Contain 'BOOT_OR_SYSTEM_DISK'
    }

    It 'refuses a RAID member disk even when the serial matches' {
        $disk = New-TestDisk -BusType 'RAID' -SerialNumber 'RAIDMEMBER' -SizeGiB 465 -IsRaidMember $true

        $reasons = @(Get-SurvivalOnAStickRefusalReason -Disk $disk -ApprovedSerial 'RAIDMEMBER')
        $codes = @($reasons | ForEach-Object { $_.Code })

        $codes | Should -Contain 'RAID_MEMBER'
        $codes | Should -Contain 'BUS_TYPE_NOT_USB'

        $verdict = Test-SurvivalOnAStickTargetSelection -Disk @($disk) -ApprovedSerial 'RAIDMEMBER'
        $verdict.Decision | Should -Be 'Refused'
        (Get-ReasonCode $verdict) | Should -Contain 'NO_USB_DISK'
    }

    It 'refuses a RAID member flagged on a USB record' {
        $disks = @(New-TestDisk -BusType 'USB' -SerialNumber 'TARGET1' -SizeGiB 931 -IsRaidMember $true)

        $verdict = Test-SurvivalOnAStickTargetSelection -Disk $disks -ApprovedSerial 'TARGET1'

        $verdict.Decision | Should -Be 'Refused'
        (Get-ReasonCode $verdict) | Should -Contain 'RAID_MEMBER'
    }

    It 'refuses a Storage Spaces pool member' {
        $disks = @(New-TestDisk -BusType 'USB' -SerialNumber 'TARGET1' -SizeGiB 931 -InStoragePool $true)

        $verdict = Test-SurvivalOnAStickTargetSelection -Disk $disks -ApprovedSerial 'TARGET1'

        $verdict.Decision | Should -Be 'Refused'
        (Get-ReasonCode $verdict) | Should -Contain 'STORAGE_POOL_MEMBER'
    }

    It 'refuses a dynamic disk' {
        $disks = @(New-TestDisk -BusType 'USB' -SerialNumber 'TARGET1' -SizeGiB 931 -IsDynamic $true)

        $verdict = Test-SurvivalOnAStickTargetSelection -Disk $disks -ApprovedSerial 'TARGET1'

        $verdict.Decision | Should -Be 'Refused'
        (Get-ReasonCode $verdict) | Should -Contain 'DYNAMIC_DISK'
    }

    It 'refuses when more than one USB disk is connected' {
        $disks = @(
            New-TestDisk -Number 4 -BusType 'USB' -SerialNumber 'TARGET1' -SizeGiB 931
            New-TestDisk -Number 5 -BusType 'USB' -SerialNumber 'MUSICSTICK' -SizeGiB 32
        )

        $verdict = Test-SurvivalOnAStickTargetSelection -Disk $disks -ApprovedSerial 'TARGET1'

        $verdict.Decision | Should -Be 'Refused'
        (Get-ReasonCode $verdict) | Should -Contain 'MULTIPLE_USB_DISKS_CONNECTED'
    }

    It 'refuses when no USB disk is connected' {
        $disks = @(New-TestDisk -BusType 'NVMe' -SerialNumber 'INTERNAL' -SizeGiB 465 -IsBoot $true -IsSystem $true)

        $verdict = Test-SurvivalOnAStickTargetSelection -Disk $disks -ApprovedSerial 'TARGET1'

        $verdict.Decision | Should -Be 'Refused'
        (Get-ReasonCode $verdict) | Should -Contain 'NO_USB_DISK'
    }

    It 'refuses a USB disk whose size is out of range' {
        $disks = @(New-TestDisk -BusType 'USB' -SerialNumber 'TARGET1' -SizeGiB 32)

        $verdict = Test-SurvivalOnAStickTargetSelection -Disk $disks -ApprovedSerial 'TARGET1'

        $verdict.Decision | Should -Be 'Refused'
        (Get-ReasonCode $verdict) | Should -Contain 'SIZE_OUT_OF_RANGE'
    }

    It 'refuses a USB disk whose serial does not match the approved serial' {
        $disks = @(New-TestDisk -BusType 'USB' -SerialNumber 'OTHER' -SizeGiB 931)

        $verdict = Test-SurvivalOnAStickTargetSelection -Disk $disks -ApprovedSerial 'TARGET1'

        $verdict.Decision | Should -Be 'Refused'
        (Get-ReasonCode $verdict) | Should -Contain 'SERIAL_NOT_APPROVED'
    }

    It 'refuses a USB disk with no serial number' {
        $disks = @(New-TestDisk -BusType 'USB' -SerialNumber '' -SizeGiB 931)

        $verdict = Test-SurvivalOnAStickTargetSelection -Disk $disks -ApprovedSerial 'TARGET1'

        $verdict.Decision | Should -Be 'Refused'
        (Get-ReasonCode $verdict) | Should -Contain 'MISSING_SERIAL'
    }

    It 'refuses when the approved serial is empty' {
        $disks = @(New-TestDisk -BusType 'USB' -SerialNumber 'TARGET1' -SizeGiB 931)

        $verdict = Test-SurvivalOnAStickTargetSelection -Disk $disks -ApprovedSerial ''

        $verdict.Decision | Should -Be 'Refused'
        (Get-ReasonCode $verdict) | Should -Contain 'NO_APPROVED_SERIAL'
    }

    It 'refuses when serial numbers are duplicated across disks' {
        $disks = @(
            New-TestDisk -Number 4 -BusType 'USB' -SerialNumber 'DUP' -SizeGiB 931
            New-TestDisk -Number 0 -BusType 'NVMe' -SerialNumber 'DUP' -SizeGiB 465 -IsBoot $true -IsSystem $true
        )

        $verdict = Test-SurvivalOnAStickTargetSelection -Disk $disks -ApprovedSerial 'DUP'

        $verdict.Decision | Should -Be 'Refused'
        (Get-ReasonCode $verdict) | Should -Contain 'DUPLICATE_SERIAL'
    }

    It 'refuses a USB disk marked as boot or system' {
        $disks = @(New-TestDisk -BusType 'USB' -SerialNumber 'TARGET1' -SizeGiB 931 -IsBoot $true)

        $verdict = Test-SurvivalOnAStickTargetSelection -Disk $disks -ApprovedSerial 'TARGET1'

        $verdict.Decision | Should -Be 'Refused'
        (Get-ReasonCode $verdict) | Should -Contain 'BOOT_OR_SYSTEM_DISK'
    }

    It 'refuses an offline USB disk' {
        $disks = @(New-TestDisk -BusType 'USB' -SerialNumber 'TARGET1' -SizeGiB 931 -IsOffline $true)

        $verdict = Test-SurvivalOnAStickTargetSelection -Disk $disks -ApprovedSerial 'TARGET1'

        $verdict.Decision | Should -Be 'Refused'
        (Get-ReasonCode $verdict) | Should -Contain 'DISK_OFFLINE'
    }

    It 'refuses a disk that could not be correlated with a physical-disk record' {
        $disks = @(New-TestDisk -BusType 'USB' -SerialNumber 'TARGET1' -SizeGiB 931 -PhysicalDiskCorrelated $false)

        $verdict = Test-SurvivalOnAStickTargetSelection -Disk $disks -ApprovedSerial 'TARGET1'

        $verdict.Decision | Should -Be 'Refused'
        (Get-ReasonCode $verdict) | Should -Contain 'PHYSICAL_DISK_UNVERIFIED'
    }
}

Describe 'Test-SurvivalOnAStickTarget.ps1 with a mock inventory file' {
    It 'allows a matching mock inventory and does not write to any disk' {
        $inventoryFile = Join-Path $TestDrive 'inventory.json'
        $inventory = [PSCustomObject]@{
            Disks = @(
                [PSCustomObject]@{
                    Number = 4; FriendlyName = 'Mock USB SSD'; SerialNumber = 'TARGET1'; BusType = 'USB';
                    MediaType = 'SSD'; SizeBytes = (931 * 1GB); SizeGiB = 931; PartitionStyle = 'GPT';
                    OperationalStatus = 'Online'; IsBoot = $false; IsSystem = $false; BootFromDisk = $false;
                    IsOffline = $false; IsRaidMember = $false; InStoragePool = $false; IsDynamic = $false;
                    PartitionTypes = @('Basic'); DriveLetters = @(); VolumeLabels = @(); FileSystems = @()
                },
                [PSCustomObject]@{
                    Number = 0; FriendlyName = 'Mock NVMe'; SerialNumber = 'INTERNAL'; BusType = 'NVMe';
                    MediaType = 'SSD'; SizeBytes = (465 * 1GB); SizeGiB = 465; PartitionStyle = 'GPT';
                    OperationalStatus = 'Online'; IsBoot = $true; IsSystem = $true; BootFromDisk = $true;
                    IsOffline = $false; IsRaidMember = $false; InStoragePool = $false; IsDynamic = $false;
                    PartitionTypes = @('Basic'); DriveLetters = @('C'); VolumeLabels = @('OS'); FileSystems = @('NTFS')
                }
            )
        }
        $inventory | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $inventoryFile -Encoding UTF8

        $verdict = & (Join-Path (Split-Path -Parent $PSScriptRoot) 'Test-SurvivalOnAStickTarget.ps1') -ApprovedSerial 'TARGET1' -InventoryFile $inventoryFile -PassThru

        $verdict.Decision | Should -Be 'Allowed'
    }

    It 'exits non-zero for RAID, Storage Spaces, dynamic, or uncorrelated USB disks' {
        $scriptPath = Join-Path (Split-Path -Parent $PSScriptRoot) 'Test-SurvivalOnAStickTarget.ps1'
        $cases = @(
            @{ Name = 'raid'; IsRaidMember = $true; InStoragePool = $false; IsDynamic = $false; PhysicalDiskCorrelated = $true },
            @{ Name = 'pool'; IsRaidMember = $false; InStoragePool = $true; IsDynamic = $false; PhysicalDiskCorrelated = $true },
            @{ Name = 'dynamic'; IsRaidMember = $false; InStoragePool = $false; IsDynamic = $true; PhysicalDiskCorrelated = $true },
            @{ Name = 'uncorrelated'; IsRaidMember = $false; InStoragePool = $false; IsDynamic = $false; PhysicalDiskCorrelated = $false }
        )

        foreach ($case in $cases) {
            $inventoryFile = Join-Path $TestDrive ("inventory-{0}.json" -f $case.Name)
            $inventory = [PSCustomObject]@{
                Disks = @(
                    [PSCustomObject]@{
                        Number = 4; FriendlyName = 'Mock USB SSD'; SerialNumber = 'TARGET1'; BusType = 'USB';
                        MediaType = 'SSD'; SizeBytes = (931 * 1GB); SizeGiB = 931; PartitionStyle = 'GPT';
                        OperationalStatus = 'Online'; IsBoot = $false; IsSystem = $false; BootFromDisk = $false;
                        IsOffline = $false; IsRaidMember = $case.IsRaidMember; InStoragePool = $case.InStoragePool;
                        IsDynamic = $case.IsDynamic; PhysicalDiskCorrelated = $case.PhysicalDiskCorrelated;
                        PartitionTypes = @('Basic'); DriveLetters = @(); VolumeLabels = @(); FileSystems = @()
                    }
                )
            }
            $inventory | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $inventoryFile -Encoding UTF8

            & pwsh -NoProfile -File $scriptPath -ApprovedSerial 'TARGET1' -InventoryFile $inventoryFile | Out-Null
            $LASTEXITCODE | Should -Not -Be 0 -Because ("case {0} must refuse with a non-zero exit code" -f $case.Name)
        }
    }
}
