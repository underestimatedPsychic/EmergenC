<#
.SYNOPSIS
    Pester tests for the payload manifest and the Stage 6/9 file tools.

.DESCRIPTION
    Runs entirely inside the Pester TestDrive; never touches real drives.

    Run with:
        Invoke-Pester -Path .\scripts\tests\SurvivalOnAStick.PayloadTools.Tests.ps1
#>

BeforeAll {
    $script:ScriptsDir = Split-Path -Parent $PSScriptRoot
    $script:ManifestPath = Join-Path $script:ScriptsDir 'SurvivalOnAStick.PayloadManifest.json'
}

Describe 'SurvivalOnAStick.PayloadManifest.json' {
    BeforeAll {
        $script:Manifest = Get-Content -LiteralPath $script:ManifestPath -Raw | ConvertFrom-Json
    }

    It 'has a schema version and items' {
        $script:Manifest.schemaVersion | Should -Be 1
        @($script:Manifest.items).Count | Should -BeGreaterThan 5
    }

    It 'has unique item ids' {
        $ids = @($script:Manifest.items | ForEach-Object { $_.id })
        @($ids | Group-Object | Where-Object { $_.Count -gt 1 }).Count | Should -Be 0
    }

    It 'uses only known statuses' {
        $allowed = @('pinned', 'pinned-no-checksum', 'pending-pin', 'pending-selection', 'operator-supplied', 'repo', 'local')
        foreach ($item in $script:Manifest.items) {
            $allowed | Should -Contain $item.status
        }
    }

    It 'targets only approved top-level folders' {
        $allowedTop = @('ISO', 'AI', 'Kiwix', 'Apps', 'Recovery', 'ESP32', 'Docs', 'Maps', 'Radio', 'Dev', 'Printing', 'Comms', 'Bench', 'Power', 'Mobility', 'FieldOps', 'Torrents', 'Net', 'Mobile', 'Vault', 'ventoy')
        foreach ($item in $script:Manifest.items) {
            $top = ($item.folder -split '/')[0]
            $allowedTop | Should -Contain $top
        }
    }

    It 'stages the Ventoy VHD boot plugin in the drive-root ventoy folder' {
        $zipItem = @($script:Manifest.items | Where-Object { $_.id -eq 'ventoy-vhdboot' })
        $imgItem = @($script:Manifest.items | Where-Object { $_.id -eq 'ventoy-vhdboot-img' })
        $zipItem.Count | Should -Be 1
        $imgItem.Count | Should -Be 1
        $zipItem[0].status | Should -Be 'pinned'
        $zipItem[0].sha256 | Should -Match '^[0-9a-f]{64}$'
        $imgItem[0].status | Should -Be 'local'
        $imgItem[0].folder | Should -Be 'ventoy'
        $imgItem[0].fileName | Should -Be 'ventoy_vhdboot.img'
        $imgItem[0].url | Should -BeNullOrEmpty
        $imgItem[0].sha256 | Should -Match '^[0-9a-f]{64}$'
    }

    It 'repo items define a sourcePath that exists and matches the manifest hash' {
        foreach ($item in @($script:Manifest.items | Where-Object { $_.status -eq 'repo' })) {
            $item.sourcePath | Should -Match '^content/'
            $source = Join-Path (Split-Path -Parent $script:ScriptsDir) $item.sourcePath
            Test-Path -LiteralPath $source -PathType Leaf | Should -BeTrue
            (Get-FileHash -LiteralPath $source -Algorithm SHA256).Hash.ToLowerInvariant() | Should -Be $item.sha256
        }
    }

    It 'local items have a fileName and sha256 and no download URL' {
        foreach ($item in @($script:Manifest.items | Where-Object { $_.status -eq 'local' })) {
            $item.fileName | Should -Not -BeNullOrEmpty
            $item.sha256 | Should -Match '^[0-9a-f]{64}$'
            $item.url | Should -BeNullOrEmpty
        }
    }

    It 'pinned items have an https URL and a valid sha256' {
        foreach ($item in @($script:Manifest.items | Where-Object { $_.status -eq 'pinned' })) {
            $item.url | Should -Match '^https://'
            $item.sha256 | Should -Match '^[0-9a-f]{64}$'
        }
    }

    It 'pinned-no-checksum items have an https URL' {
        foreach ($item in @($script:Manifest.items | Where-Object { $_.status -eq 'pinned-no-checksum' })) {
            $item.url | Should -Match '^https://'
        }
    }

    It 'operator-supplied items are never downloaded' {
        foreach ($item in @($script:Manifest.items | Where-Object { $_.status -eq 'operator-supplied' })) {
            $item.url | Should -BeNullOrEmpty
        }
    }

    It 'pinned /Apps items define an install plan' {
        $allowedTypes = @('copy', 'zip', '7z', 'paf', 'nested7z', 'calibre-portable')
        foreach ($item in @($script:Manifest.items | Where-Object { $_.folder -eq 'Apps' -and $_.status -eq 'pinned' })) {
            $allowedTypes | Should -Contain $item.installType
            $item.targetFolder | Should -Not -BeNullOrEmpty
            $item.launch | Should -Not -BeNullOrEmpty
        }
    }

    It 'pinned items with checksumSource use known provenance values' {
        foreach ($item in @($script:Manifest.items | Where-Object { $_.status -eq 'pinned' -and $_.checksumSource })) {
            @('publisher', 'computed-at-pin') | Should -Contain $item.checksumSource
        }
    }

    It 'pinned Dev items define the install plan the Dev tool installer needs' {
        $allowedTypes = @('zip', '7z', 'tar', 'tgz')
        foreach ($item in @($script:Manifest.items | Where-Object { $_.status -eq 'pinned' -and $_.folder -like 'Dev*' -and $_.folder -ne 'Dev/Extensions' })) {
            $allowedTypes | Should -Contain $item.installType
            $item.targetFolder | Should -Not -BeNullOrEmpty
        }
        foreach ($item in @($script:Manifest.items | Where-Object { $_.status -eq 'pinned' -and $_.folder -eq 'Dev' })) {
            $item.launch | Should -Not -BeNullOrEmpty
        }
    }

    It 'Dev VSIX items are gzip-encoded marketplace pins with update checks' {
        $vsixItems = @($script:Manifest.items | Where-Object { $_.folder -eq 'Dev/Extensions' -and $_.status -eq 'pinned' })
        $vsixItems.Count | Should -BeGreaterThan 0
        foreach ($item in $vsixItems) {
            $item.status | Should -Be 'pinned'
            $item.encoding | Should -Be 'gzip'
            $item.fileName | Should -Match '\.vsix$'
            $item.url | Should -Match 'marketplace\.visualstudio\.com'
            $item.updateCheck.type | Should -Be 'vscodeMarketplace'
            $item.updateCheck.extensionId | Should -Not -BeNullOrEmpty
        }
    }
}

Describe 'New-SurvivalOnAStickManifest.ps1' {
    It 'hashes all files under the root and writes MANIFEST.sha256' {
        $root = Join-Path $TestDrive 'manifest-root'
        New-Item -ItemType Directory -Path (Join-Path $root 'sub') -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $root 'a.txt') -Value 'alpha' -Encoding UTF8
        Set-Content -LiteralPath (Join-Path $root 'sub\b.txt') -Value 'beta' -Encoding UTF8

        & (Join-Path $script:ScriptsDir 'New-SurvivalOnAStickManifest.ps1') -Root $root | Out-Null

        $manifestFile = Join-Path $root 'MANIFEST.sha256'
        Test-Path -LiteralPath $manifestFile | Should -BeTrue
        $lines = @(Get-Content -LiteralPath $manifestFile | Where-Object { $_.Trim() -ne '' })
        $lines.Count | Should -Be 2
        foreach ($line in $lines) {
            $line | Should -Match '^[0-9a-f]{64}  (a\.txt|sub/b\.txt)$'
        }

        $aHash = (Get-FileHash -LiteralPath (Join-Path $root 'a.txt') -Algorithm SHA256).Hash.ToLowerInvariant()
        ($lines | Where-Object { $_ -like '*  a.txt' }) | Should -Be "$aHash  a.txt"
    }

    It 'skips the files the drive writes about itself unless -Full is passed' {
        $root = Join-Path $TestDrive 'manifest-static-scope'
        foreach ($dir in @('Kiwix', 'Dev\Reference\rag', 'Dev\Reference\rag\__pycache__', 'Logs', 'Torrents\Downloads', 'Apps\sumatrapdfcache', 'Vault')) {
            New-Item -ItemType Directory -Path (Join-Path $root $dir) -Force | Out-Null
        }
        Set-Content -LiteralPath (Join-Path $root 'Kiwix\keep.txt') -Value 'payload' -Encoding UTF8
        Set-Content -LiteralPath (Join-Path $root 'Vault\SurvivalOnAStick-Vault.hc') -Value 'container' -Encoding UTF8
        Set-Content -LiteralPath (Join-Path $root 'Dev\Reference\rag\ask_docs.py') -Value 'code' -Encoding UTF8
        Set-Content -LiteralPath (Join-Path $root 'Dev\Reference\rag\docs-index.sqlite') -Value 'index' -Encoding UTF8
        Set-Content -LiteralPath (Join-Path $root 'Dev\Reference\rag\docs-index.lock') -Value '' -Encoding UTF8
        Set-Content -LiteralPath (Join-Path $root 'Dev\Reference\rag\__pycache__\ask_docs.cpython-315.pyc') -Value 'cache' -Encoding UTF8
        Set-Content -LiteralPath (Join-Path $root 'Logs\Net-Check-2026-12-30.txt') -Value 'log' -Encoding UTF8
        Set-Content -LiteralPath (Join-Path $root 'Torrents\Downloads\movie.torrent') -Value 'dl' -Encoding UTF8
        Set-Content -LiteralPath (Join-Path $root 'Apps\sumatrapdfcache\page.png') -Value 'png' -Encoding UTF8
        Set-Content -LiteralPath (Join-Path $root 'Apps\SumatraPDF-settings.txt') -Value 'settings' -Encoding UTF8

        & (Join-Path $script:ScriptsDir 'New-SurvivalOnAStickManifest.ps1') -Root $root | Out-Null

        $manifestFile = Join-Path $root 'MANIFEST.sha256'
        $lines = @(Get-Content -LiteralPath $manifestFile | Where-Object { $_.Trim() -ne '' })
        @($lines | ForEach-Object { ($_ -split '  ', 2)[1] }) | Sort-Object | Should -Be @('Dev/Reference/rag/ask_docs.py', 'Kiwix/keep.txt')

        $scopeFile = Join-Path $root 'MANIFEST.scope.txt'
        Test-Path -LiteralPath $scopeFile | Should -BeTrue
        $scope = Get-Content -LiteralPath $scopeFile -Raw
        $scope | Should -Match 'static payload \(default\)'
        $scope | Should -Match 'docs-index\.\*'
        $scope | Should -Match '8 files skipped by the exclude patterns'

        & (Join-Path $script:ScriptsDir 'New-SurvivalOnAStickManifest.ps1') -Root $root -Full | Out-Null

        $fullLines = @(Get-Content -LiteralPath $manifestFile | Where-Object { $_.Trim() -ne '' })
        $fullLines.Count | Should -Be 10
        ($fullLines -join "`n") | Should -Match 'Torrents/Downloads/movie\.torrent'
        ($fullLines -join "`n") | Should -Match 'Logs/Net-Check-2026-12-30\.txt'
        ($fullLines -join "`n") | Should -Match '__pycache__/ask_docs\.cpython-315\.pyc'
        Get-Content -LiteralPath $scopeFile -Raw | Should -Match 'whole drive \(-Full\)'
    }
}

Describe 'Copy-SurvivalOnAStickDocuments.ps1' {
    It 'does not copy on dry run and copies with -Apply' {
        $sourceFolder = Join-Path $TestDrive 'Docs'
        $destination = Join-Path $TestDrive 'dest'
        New-Item -ItemType Directory -Path (Join-Path $sourceFolder 'IDs') -Force | Out-Null
        New-Item -ItemType Directory -Path $destination -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $sourceFolder 'IDs\id.txt') -Value 'id-doc' -Encoding UTF8
        Set-Content -LiteralPath (Join-Path $sourceFolder 'note.txt') -Value 'note' -Encoding UTF8

        $dryRunOutput = & (Join-Path $script:ScriptsDir 'Copy-SurvivalOnAStickDocuments.ps1') -Source $sourceFolder -Destination $destination
        ($dryRunOutput -join "`n") | Should -Match 'Planned files: 2'
        Test-Path -LiteralPath (Join-Path $destination 'Docs') | Should -BeFalse

        & (Join-Path $script:ScriptsDir 'Copy-SurvivalOnAStickDocuments.ps1') -Source $sourceFolder -Destination $destination -Apply | Out-Null

        Test-Path -LiteralPath (Join-Path $destination 'Docs\IDs\id.txt') | Should -BeTrue
        Test-Path -LiteralPath (Join-Path $destination 'Docs\note.txt') | Should -BeTrue
        $docManifest = Join-Path $destination 'DOCUMENTS-MANIFEST.sha256'
        Test-Path -LiteralPath $docManifest | Should -BeTrue
        @(Get-Content -LiteralPath $docManifest | Where-Object { $_.Trim() -ne '' }).Count | Should -Be 2
    }
}

Describe 'New-SurvivalOnAStickVault.ps1' {
    BeforeAll {
        $script:VaultScript = Join-Path $script:ScriptsDir 'New-SurvivalOnAStickVault.ps1'
        $script:FormatStub = Join-Path $TestDrive 'VeraCrypt Format-x64.exe'
        if (-not (Test-Path -LiteralPath $script:FormatStub)) {
            Set-Content -LiteralPath $script:FormatStub -Value 'stub' -Encoding ASCII
        }
        $script:VaultPlanRoot = Join-Path $TestDrive 'vault-plan'
        New-Item -ItemType Directory -Path (Join-Path $script:VaultPlanRoot 'Vault') -Force | Out-Null
        $script:VaultPlanPath = Join-Path $script:VaultPlanRoot 'Vault\SurvivalOnAStick-Vault.hc'
        $script:VaultHeaderFolder = Join-Path $TestDrive 'vault-headers'
    }

    It 'plans a container in -DryRun without creating it' {
        $output = & $script:VaultScript -ContainerPath $script:VaultPlanPath -Size 10 -FormatExe $script:FormatStub -HeaderBackupFolder $script:VaultHeaderFolder -DryRun
        $text = $output -join "`n"
        $text | Should -Match 'DRY RUN - nothing created\. Would create 10G at'
        $text | Should -Match 'AES / SHA-512 / NTFS'
        Test-Path -LiteralPath $script:VaultPlanPath | Should -BeFalse
    }

    It 'treats a bare number as GB and rejects unusable sizes' {
        $output = & $script:VaultScript -ContainerPath $script:VaultPlanPath -Size 12 -FormatExe $script:FormatStub -DryRun
        ($output -join "`n") | Should -Match 'Would create 12G at'

        { & $script:VaultScript -ContainerPath $script:VaultPlanPath -Size 0 -FormatExe $script:FormatStub -DryRun } | Should -Throw '*not a usable vault*'
        { & $script:VaultScript -ContainerPath $script:VaultPlanPath -Size 'abc' -FormatExe $script:FormatStub -DryRun } | Should -Throw '*whole number*'
        { & $script:VaultScript -ContainerPath $script:VaultPlanPath -Size '15000M' -FormatExe $script:FormatStub -DryRun } | Should -Not -Throw
    }

    It 'refuses a size outside the plan range unless -AllowOutOfRange is given' {
        { & $script:VaultScript -ContainerPath $script:VaultPlanPath -Size 30 -FormatExe $script:FormatStub -DryRun } | Should -Throw '*outside the plan*'

        $output = & $script:VaultScript -ContainerPath $script:VaultPlanPath -Size 30 -AllowOutOfRange -FormatExe $script:FormatStub -DryRun
        ($output -join "`n") | Should -Match 'Would create 30G at'
    }

    It 'refuses to touch an existing container and asks for a VeraCrypt Format that exists' {
        $existing = Join-Path $script:VaultPlanRoot 'Vault\existing.hc'
        Set-Content -LiteralPath $existing -Value 'x' -Encoding ASCII
        { & $script:VaultScript -ContainerPath $existing -Size 10 -FormatExe $script:FormatStub -DryRun } | Should -Throw '*already exists*'

        { & $script:VaultScript -ContainerPath $script:VaultPlanPath -Size 10 -FormatExe (Join-Path $TestDrive 'nope.exe') -DryRun } | Should -Throw '*VeraCrypt Format not found*'
    }
}

Describe 'Test-SurvivalOnAStickVault.ps1' {
    BeforeAll {
        $script:VaultCheckScript = Join-Path $script:ScriptsDir 'Test-SurvivalOnAStickVault.ps1'
    }

    It 'throws when the container does not exist' {
        { & $script:VaultCheckScript -ContainerPath (Join-Path $TestDrive 'missing.hc') } | Should -Throw '*Container not found*'
    }

    It 'accepts an empty mounted vault with no documents yet' {
        $empty = Join-Path $TestDrive 'vault-mounted-empty'
        New-Item -ItemType Directory -Path $empty -Force | Out-Null

        $verdict = @(& $script:VaultCheckScript -MountedRoot $empty -PassThru | Where-Object { $_.PSObject.Properties['Decision'] })[0]

        $verdict.Decision | Should -Be 'Pass'
    }

    It 'verifies DOCUMENTS-MANIFEST.sha256 under -MountedRoot and fails on a tampered document' {
        $docs = Join-Path $TestDrive 'docs'
        $mounted = Join-Path $TestDrive 'vault-mounted'
        New-Item -ItemType Directory -Path (Join-Path $docs 'IDs') -Force | Out-Null
        New-Item -ItemType Directory -Path $mounted -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $docs 'IDs\id.txt') -Value 'id-document' -Encoding UTF8
        & (Join-Path $script:ScriptsDir 'Copy-SurvivalOnAStickDocuments.ps1') -Source $docs -Destination $mounted -Apply | Out-Null

        $output = & $script:VaultCheckScript -MountedRoot $mounted
        ($output -join "`n") | Should -Match 'Vault check: Pass'

        Add-Content -LiteralPath (Join-Path $mounted 'docs\IDs\id.txt') -Value 'tampered' -Encoding UTF8
        & pwsh -NoProfile -File $script:VaultCheckScript -MountedRoot $mounted | Out-Null
        $LASTEXITCODE | Should -Not -Be 0 -Because 'a modified document must fail the vault check'
    }
}

Describe 'Recovery vault launchers (content/Recovery)' {
    BeforeAll {
        $script:RecoveryDir = Join-Path (Split-Path -Parent $script:ScriptsDir) 'content\Recovery'
        $script:MountScript = Join-Path $script:RecoveryDir 'Mount-Vault.ps1'
        $script:DismountScript = Join-Path $script:RecoveryDir 'Dismount-Vault.ps1'
        $script:LooseLetter = @('Z', 'Y', 'X', 'W', 'V', 'Q', 'P') | Where-Object { -not (Test-Path -LiteralPath ("{0}:\" -f $_)) } | Select-Object -First 1
    }

    It 'ships the launchers and the header-restore instructions' {
        foreach ($name in @('Mount-Vault.cmd', 'Mount-Vault.ps1', 'Dismount-Vault.cmd', 'Dismount-Vault.ps1', 'Volume-Header-Restore.md')) {
            Test-Path -LiteralPath (Join-Path $script:RecoveryDir $name) | Should -BeTrue -Because "$name must be on the drive in /Recovery"
        }
        $cmd = Get-Content -LiteralPath (Join-Path $script:RecoveryDir 'Mount-Vault.cmd') -Raw
        $cmd | Should -Match 'RunAs'
        $cmd | Should -Match 'Mount-Vault\.ps1'
    }

    It 'plans a mount with -DryRun without touching VeraCrypt' {
        $vaultDir = Join-Path $TestDrive 'vault-dryrun'
        New-Item -ItemType Directory -Path $vaultDir -Force | Out-Null
        $container = Join-Path $vaultDir 'SurvivalOnAStick-Vault.hc'
        Set-Content -LiteralPath $container -Value 'container' -Encoding ASCII
        $stub = Join-Path $TestDrive 'VeraCrypt-x64.exe'
        Set-Content -LiteralPath $stub -Value 'stub' -Encoding ASCII

        $output = & $script:MountScript -ContainerPath $container -Letter $script:LooseLetter -VeraCryptExe $stub -DryRun
        $text = $output -join "`n"
        $text | Should -Match 'DRY RUN - nothing mounted'
        $text | Should -Match ("Drive     : {0}:" -f $script:LooseLetter)
        $text | Should -Match 'VeraCrypt-x64\.exe'
    }

    It 'refuses a container that is not there and a VeraCrypt path that does not exist' {
        $missing = Join-Path $TestDrive 'no-such-vault.hc'
        { & $script:MountScript -ContainerPath $missing -DryRun } | Should -Throw '*Vault container not found*'

        $vaultDir = Join-Path $TestDrive 'vault-dryrun'
        $container = Join-Path $vaultDir 'SurvivalOnAStick-Vault.hc'
        { & $script:MountScript -ContainerPath $container -VeraCryptExe (Join-Path $TestDrive 'nope.exe') -DryRun } | Should -Throw '*VeraCrypt not found at -VeraCryptExe*'
    }

    It 'plans a dismount with -DryRun' {
        $stub = Join-Path $TestDrive 'VeraCrypt-x64.exe'
        $output = & $script:DismountScript -VeraCryptExe $stub -DryRun
        ($output -join "`n") | Should -Match 'DRY RUN - nothing dismounted\. Would try:'
    }

    It 'documents how to restore the volume header' {
        $doc = Get-Content -LiteralPath (Join-Path $script:RecoveryDir 'Volume-Header-Restore.md') -Raw
        $doc | Should -Match 'SurvivalOnAStick-Vault-primary-header\.bin'
        $doc | Should -Match 'SurvivalOnAStick-Vault-tail-header\.bin'
        $doc | Should -Match '/m bk'
        $doc | Should -Match 'Seek\(-'
    }
}

Describe 'Get-SurvivalOnAStickPayload.ps1 (plan mode)' {
    It 'reports a plan without downloading or creating the staging folder' {
        $staging = Join-Path $TestDrive 'staging'
        $output = & (Join-Path $script:ScriptsDir 'Get-SurvivalOnAStickPayload.ps1') -Destination $staging
        ($output -join "`n") | Should -Match 'WouldDownload'
        ($output -join "`n") | Should -Match 'WouldStageRepo'
        ($output -join "`n") | Should -Match 'MissingLocal'
        Test-Path -LiteralPath $staging | Should -BeFalse
    }

    It 'stages repo content into the destination without network access' {
        $staging = Join-Path $TestDrive 'staging-repo'
        & (Join-Path $script:ScriptsDir 'Get-SurvivalOnAStickPayload.ps1') -Destination $staging -ItemId docs-first-aid-cards -Download | Out-Null
        $stagedFile = Join-Path $staging 'Docs\FirstAidCards.html'
        Test-Path -LiteralPath $stagedFile | Should -BeTrue
        $sourceHash = (Get-FileHash -LiteralPath (Join-Path (Split-Path -Parent $script:ScriptsDir) 'content\Docs\FirstAidCards.html') -Algorithm SHA256).Hash.ToLowerInvariant()
        (Get-FileHash -LiteralPath $stagedFile -Algorithm SHA256).Hash.ToLowerInvariant() | Should -Be $sourceHash
    }
}

Describe 'New-SurvivalOnAStickMap.ps1 (plan mode)' {
    It 'prints a plan and creates no map file without -Apply' {
        $exe = Join-Path $TestDrive 'pmtiles.exe'
        Set-Content -LiteralPath $exe -Value 'stub' -Encoding UTF8
        $outDir = Join-Path $TestDrive 'maps-out'
        $output = & (Join-Path $script:ScriptsDir 'New-SurvivalOnAStickMap.ps1') -PmtilesExe $exe -OutputDirectory $outDir -Name demo -MaxZoom 6
        ($output -join "`n") | Should -Match 'Dry run only'
        Test-Path -LiteralPath (Join-Path $outDir 'demo.pmtiles') | Should -BeFalse
    }
}

Describe 'Update-SurvivalOnAStickAll.ps1' {
    BeforeEach {
        $script:updManifest = Join-Path $TestDrive 'update-manifest.json'
        $script:updCache = Join-Path $TestDrive 'update-cache'
        $script:updStaging = Join-Path $TestDrive 'update-staging'
        if (Test-Path -LiteralPath $script:updCache) { Remove-Item -LiteralPath $script:updCache -Recurse -Force }
        if (Test-Path -LiteralPath $script:updStaging) { Remove-Item -LiteralPath $script:updStaging -Recurse -Force }
        $oldHash = '0' * 64
        [PSCustomObject]@{
            schemaVersion = 1
            updated       = '2026-01-01'
            items         = @(
                [PSCustomObject]@{
                    id = 'demo-app'; folder = 'Apps'; fileName = 'demo-1.0.0.zip'; version = '1.0.0'
                    url = 'https://example.invalid/demo-1.0.0.zip'; sha256 = $oldHash; sizeMb = 1; license = 'MIT'; status = 'pinned'
                    installType = 'copy'; targetFolder = 'Demo'; launch = 'demo-1.0.0.zip'
                    updateCheck = [PSCustomObject]@{
                        type = 'urlRegex'; url = 'https://example.invalid/page'
                        pattern = 'demo (?<v>\d+\.\d+\.\d+)'
                        urlTemplate = 'https://example.invalid/demo-{v}.zip'
                    }
                },
                [PSCustomObject]@{
                    id = 'up-to-date'; folder = 'Apps'; fileName = 'same.zip'; version = '1.0.0'
                    url = 'https://example.invalid/same-1.0.0.zip'; sha256 = $oldHash; sizeMb = 1; license = 'MIT'; status = 'pinned'
                    updateCheck = [PSCustomObject]@{
                        type = 'urlRegex'; url = 'https://example.invalid/other'
                        pattern = 'same (?<v>\d+\.\d+\.\d+)'
                        urlTemplate = 'https://example.invalid/same-{v}.zip'
                    }
                }
            )
        } | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $script:updManifest -Encoding UTF8
    }

    It 'reports an available update without writing in -CheckOnly mode' {
        Mock -CommandName Invoke-WebRequest -MockWith {
            param($Uri, $OutFile)
            if ($Uri -like '*other*') {
                return [PSCustomObject]@{ Content = 'latest same 1.0.0'; StatusCode = 200 }
            }
            return [PSCustomObject]@{ Content = 'latest demo 2.0.0'; StatusCode = 200 }
        }
        $output = & (Join-Path $script:ScriptsDir 'Update-SurvivalOnAStickAll.ps1') -ManifestPath $script:updManifest -CacheDirectory $script:updCache -StagingDirectory $script:updStaging -CheckOnly
        $text = $output -join "`n"
        $text | Should -Match 'demo-app\s+1\.0\.0 -> 2\.0\.0'
        $text | Should -Match 'Up to date: 1'
        Test-Path -LiteralPath $script:updCache | Should -BeFalse
        Test-Path -LiteralPath $script:updStaging | Should -BeFalse
    }

    It 'applies a selected urlRegex update and updates the manifest and staging' {
        Mock -CommandName Invoke-WebRequest -MockWith {
            param($Uri, $OutFile)
            if ($OutFile) {
                Set-Content -LiteralPath $OutFile -Value 'new demo 2.0.0' -Encoding UTF8
                return
            }
            if ($Uri -like '*other*') {
                return [PSCustomObject]@{ Content = 'latest same 1.0.0'; StatusCode = 200 }
            }
            return [PSCustomObject]@{ Content = 'latest demo 2.0.0'; StatusCode = 200 }
        }
        $output = & (Join-Path $script:ScriptsDir 'Update-SurvivalOnAStickAll.ps1') -ManifestPath $script:updManifest -CacheDirectory $script:updCache -StagingDirectory $script:updStaging -Select 'demo-app'
        ($output -join "`n") | Should -Match 'demo-app\s+Updated'
        $updated = Get-Content -LiteralPath $script:updManifest -Raw | ConvertFrom-Json
        $item = $updated.items | Where-Object { $_.id -eq 'demo-app' }
        $item.version | Should -Be '2.0.0'
        $item.fileName | Should -Be 'demo-2.0.0.zip'
        $item.url | Should -Be 'https://example.invalid/demo-2.0.0.zip'
        $item.status | Should -Be 'pinned'
        $item.launch | Should -Be 'demo-2.0.0.zip'
        $expectedHash = (Get-FileHash -LiteralPath (Join-Path $script:updCache 'demo-2.0.0.zip') -Algorithm SHA256).Hash.ToLowerInvariant()
        $item.sha256 | Should -Be $expectedHash
        Test-Path -LiteralPath (Join-Path $script:updStaging 'Apps\demo-2.0.0.zip') | Should -BeTrue
        (Get-Content -LiteralPath (Join-Path $script:updStaging 'Apps\demo-2.0.0.zip') -Raw).Trim() | Should -Be 'new demo 2.0.0'
        ($updated.items | Where-Object { $_.id -eq 'up-to-date' }).version | Should -Be '1.0.0'
    }

    It 'rejects an unknown -Select value' {
        Mock -CommandName Invoke-WebRequest -MockWith {
            param($Uri, $OutFile)
            if ($Uri -like '*other*') {
                return [PSCustomObject]@{ Content = 'latest same 1.0.0'; StatusCode = 200 }
            }
            return [PSCustomObject]@{ Content = 'latest demo 2.0.0'; StatusCode = 200 }
        }
        $output = & (Join-Path $script:ScriptsDir 'Update-SurvivalOnAStickAll.ps1') -ManifestPath $script:updManifest -CacheDirectory $script:updCache -StagingDirectory $script:updStaging -Select 'not-a-real-id'
        $LASTEXITCODE | Should -Be 2
        ($output -join "`n") | Should -Match 'Selection error'
        Test-Path -LiteralPath $script:updStaging | Should -BeFalse
    }
}

Describe 'Update-SurvivalOnAStickPortableTools.ps1' {
    It 'reports pinned /Apps items in plan mode without writing' {
        $cache = Join-Path $TestDrive 'tools-cache'
        $destination = Join-Path $TestDrive 'apps-dest'
        $output = & (Join-Path $script:ScriptsDir 'Update-SurvivalOnAStickPortableTools.ps1') -CacheDirectory $cache -Destination $destination
        ($output -join "`n") | Should -Match 'keepassxc-windows\s+WouldDownload'
        Test-Path -LiteralPath $cache | Should -BeFalse
        Test-Path -LiteralPath $destination | Should -BeFalse
    }

    It 'skips pending-pin items and still reports them' {
        $cache = Join-Path $TestDrive 'pending-cache'
        $destination = Join-Path $TestDrive 'pending-dest'
        $manifestPath = Join-Path $TestDrive 'pending-manifest.json'
        [PSCustomObject]@{
            schemaVersion = 1
            items         = @(
                [PSCustomObject]@{ id = 'pending-app'; folder = 'Apps'; fileName = 'none.exe'; version = 'pending'; url = $null; sha256 = $null; license = 'verify'; status = 'pending-pin' }
            )
        } | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $manifestPath -Encoding UTF8

        $output = & (Join-Path $script:ScriptsDir 'Update-SurvivalOnAStickPortableTools.ps1') -ManifestPath $manifestPath -CacheDirectory $cache -Destination $destination
        ($output -join "`n") | Should -Match 'pending-app\s+PendingPin'
        Test-Path -LiteralPath $cache | Should -BeFalse
        Test-Path -LiteralPath $destination | Should -BeFalse
    }

    It 'extracts a verified zip with a single root folder and writes tools-manifest.json' {
        $cache = Join-Path $TestDrive 'zip-cache'
        $destination = Join-Path $TestDrive 'zip-dest'
        $source = Join-Path $TestDrive 'zip-source'
        $root = Join-Path $source 'demo-root'
        New-Item -ItemType Directory -Path (Join-Path $root 'app') -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $root 'app\hello.txt') -Value 'hello' -Encoding UTF8
        New-Item -ItemType Directory -Path $cache -Force | Out-Null
        $zipPath = Join-Path $cache 'demo.zip'
        Compress-Archive -Path $root -DestinationPath $zipPath
        $hash = (Get-FileHash -LiteralPath $zipPath -Algorithm SHA256).Hash.ToLowerInvariant()

        $manifestPath = Join-Path $TestDrive 'zip-manifest.json'
        [PSCustomObject]@{
            schemaVersion = 1
            items         = @(
                [PSCustomObject]@{
                    id = 'demo-zip'; folder = 'Apps'; fileName = 'demo.zip'; version = '1.0'
                    url = 'https://example.invalid/demo.zip'; sha256 = $hash; license = 'MIT'; status = 'pinned'
                    installType = 'zip'; stripRoot = $true; targetFolder = 'Demo'; launch = 'app\hello.txt'
                }
            )
        } | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $manifestPath -Encoding UTF8

        $output = & (Join-Path $script:ScriptsDir 'Update-SurvivalOnAStickPortableTools.ps1') -ManifestPath $manifestPath -CacheDirectory $cache -Destination $destination -Apply
        ($output -join "`n") | Should -Match 'demo-zip\s+Extracted'
        Test-Path -LiteralPath (Join-Path $destination 'Demo\app\hello.txt') | Should -BeTrue
        $toolsManifest = Get-Content -LiteralPath (Join-Path $destination 'tools-manifest.json') -Raw | ConvertFrom-Json
        @($toolsManifest.tools).Count | Should -Be 1
        $toolsManifest.tools[0].installFolder | Should -Be 'Demo'
        $toolsManifest.tools[0].launch | Should -Be 'app\hello.txt'
    }

    It 'copies a single-file tool into its target folder and records it' {
        $cache = Join-Path $TestDrive 'copy-cache'
        $destination = Join-Path $TestDrive 'copy-dest'
        New-Item -ItemType Directory -Path $cache -Force | Out-Null
        $toolPath = Join-Path $cache 'demo-tool.exe'
        Set-Content -LiteralPath $toolPath -Value 'demo-binary' -Encoding UTF8
        $hash = (Get-FileHash -LiteralPath $toolPath -Algorithm SHA256).Hash.ToLowerInvariant()

        $manifestPath = Join-Path $TestDrive 'copy-manifest.json'
        [PSCustomObject]@{
            schemaVersion = 1
            items         = @(
                [PSCustomObject]@{
                    id = 'demo-copy'; folder = 'Apps'; fileName = 'demo-tool.exe'; version = '1.0'
                    url = 'https://example.invalid/demo-tool.exe'; sha256 = $hash; license = 'MIT'; status = 'pinned'
                    installType = 'copy'; targetFolder = 'DemoTool'; launch = 'demo-tool.exe'
                }
            )
        } | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $manifestPath -Encoding UTF8

        $output = & (Join-Path $script:ScriptsDir 'Update-SurvivalOnAStickPortableTools.ps1') -ManifestPath $manifestPath -CacheDirectory $cache -Destination $destination -Apply
        ($output -join "`n") | Should -Match 'demo-copy\s+Extracted'
        $copiedPath = Join-Path $destination 'DemoTool\demo-tool.exe'
        Test-Path -LiteralPath $copiedPath | Should -BeTrue
        (Get-FileHash -LiteralPath $copiedPath -Algorithm SHA256).Hash.ToLowerInvariant() | Should -Be $hash
    }

    It 'creates a launch wrapper and records it in tools-manifest.json' {
        $cache = Join-Path $TestDrive 'wrapper-cache'
        $destination = Join-Path $TestDrive 'wrapper-dest'
        $source = Join-Path $TestDrive 'wrapper-source'
        $root = Join-Path $source 'wrapper-root'
        New-Item -ItemType Directory -Path $root -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $root 'demo.exe') -Value 'demo' -Encoding UTF8
        New-Item -ItemType Directory -Path $cache -Force | Out-Null
        $zipPath = Join-Path $cache 'wrapper.zip'
        Compress-Archive -Path $root -DestinationPath $zipPath
        $hash = (Get-FileHash -LiteralPath $zipPath -Algorithm SHA256).Hash.ToLowerInvariant()

        $manifestPath = Join-Path $TestDrive 'wrapper-manifest.json'
        [PSCustomObject]@{
            schemaVersion = 1
            items         = @(
                [PSCustomObject]@{
                    id = 'demo-wrapper'; folder = 'Apps'; fileName = 'wrapper.zip'; version = '1.0'
                    url = 'https://example.invalid/wrapper.zip'; sha256 = $hash; license = 'MIT'; status = 'pinned'
                    installType = 'zip'; stripRoot = $true; targetFolder = 'WrapperDemo'; launch = 'demo.exe'
                    launchWrapper = 'WrapperDemo.cmd'; launchArgs = '--portable'
                }
            )
        } | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $manifestPath -Encoding UTF8

        $output = & (Join-Path $script:ScriptsDir 'Update-SurvivalOnAStickPortableTools.ps1') -ManifestPath $manifestPath -CacheDirectory $cache -Destination $destination -Apply
        ($output -join "`n") | Should -Match 'demo-wrapper\s+Extracted'
        $wrapperPath = Join-Path $destination 'WrapperDemo\WrapperDemo.cmd'
        Test-Path -LiteralPath $wrapperPath | Should -BeTrue
        $wrapperText = Get-Content -LiteralPath $wrapperPath -Raw
        $wrapperText | Should -Match 'demo\.exe'
        $wrapperText | Should -Match '--portable'
        $toolsManifest = Get-Content -LiteralPath (Join-Path $destination 'tools-manifest.json') -Raw | ConvertFrom-Json
        $toolsManifest.tools[0].launch | Should -Be 'WrapperDemo.cmd'
        $toolsManifest.tools[0].launchTarget | Should -Be 'demo.exe'
        $toolsManifest.tools[0].launchArgs | Should -Be '--portable'
    }

    It 'refuses an unverified cached file when no usable source exists' {
        $cache = Join-Path $TestDrive 'bad-cache'
        $destination = Join-Path $TestDrive 'bad-dest'
        New-Item -ItemType Directory -Path $cache -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $cache 'bad.zip') -Value 'not the expected content' -Encoding UTF8

        $manifestPath = Join-Path $TestDrive 'bad-manifest.json'
        [PSCustomObject]@{
            schemaVersion = 1
            items         = @(
                [PSCustomObject]@{
                    id = 'demo-bad'; folder = 'Apps'; fileName = 'bad.zip'; version = '1.0'
                    url = $null; sha256 = ('0' * 64); license = 'MIT'; status = 'pinned'
                    installType = 'zip'; targetFolder = 'Bad'; launch = 'x.exe'
                }
            )
        } | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $manifestPath -Encoding UTF8

        $output = & (Join-Path $script:ScriptsDir 'Update-SurvivalOnAStickPortableTools.ps1') -ManifestPath $manifestPath -CacheDirectory $cache -Destination $destination -Apply
        ($output -join "`n") | Should -Match 'demo-bad\s+NoSource'
        Test-Path -LiteralPath (Join-Path $destination 'Bad') | Should -BeFalse
    }
}


Describe 'Get-SurvivalOnAStickPayload.ps1 gzip-encoded items' {
    It 'decompresses before verifying SHA-256 and saves the decoded file' {
        $staging = Join-Path $TestDrive 'gzip-staging'
        $manifestPath = Join-Path $TestDrive 'gzip-manifest.json'
        $contentBytes = [System.Text.Encoding]::UTF8.GetBytes('vsix-bytes-2.0.0')
        $expectedFile = Join-Path $TestDrive 'gzip-expected.bin'
        [System.IO.File]::WriteAllBytes($expectedFile, $contentBytes)
        $expectedHash = (Get-FileHash -LiteralPath $expectedFile -Algorithm SHA256).Hash.ToLowerInvariant()
        $stream = New-Object System.IO.MemoryStream
        $gzip = New-Object System.IO.Compression.GZipStream($stream, [System.IO.Compression.CompressionMode]::Compress, $true)
        $gzip.Write($contentBytes, 0, $contentBytes.Length)
        $gzip.Close()
        $stream.Dispose()

        [PSCustomObject]@{
            schemaVersion = 1
            items         = @(
                [PSCustomObject]@{
                    id = 'demo-gzip'; folder = 'Dev/Extensions'; fileName = 'demo.vsix'; version = '2.0.0'
                    url = 'https://example.invalid/publishers/pub/vsextensions/demo/2.0.0/vspackage'
                    sha256 = $expectedHash; sizeMb = 1; license = 'MIT'; status = 'pinned'; encoding = 'gzip'
                }
            )
        } | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $manifestPath -Encoding UTF8

        Mock -CommandName Invoke-WebRequest -MockWith {
            param($Uri, $OutFile)
            if ($OutFile) {
                $bytes = [System.Text.Encoding]::UTF8.GetBytes('vsix-bytes-2.0.0')
                $stream = New-Object System.IO.MemoryStream
                $gzip = New-Object System.IO.Compression.GZipStream($stream, [System.IO.Compression.CompressionMode]::Compress, $true)
                $gzip.Write($bytes, 0, $bytes.Length)
                $gzip.Close()
                [System.IO.File]::WriteAllBytes($OutFile, $stream.ToArray())
                $stream.Dispose()
            }
        }

        $output = & (Join-Path $script:ScriptsDir 'Get-SurvivalOnAStickPayload.ps1') -ManifestPath $manifestPath -Destination $staging -ItemId 'demo-gzip' -Download
        ($output -join "`n") | Should -Match 'demo-gzip\s+Downloaded'
        $staged = Join-Path $staging 'Dev\Extensions\demo.vsix'
        Test-Path -LiteralPath $staged | Should -BeTrue
        (Get-Content -LiteralPath $staged -Raw).Trim() | Should -Be 'vsix-bytes-2.0.0'
    }
}

Describe 'Update-SurvivalOnAStickPortableTools.ps1 -Folder Dev' {
    It 'reports Dev tool items in plan mode and leaves /Apps out' {
        $cache = Join-Path $TestDrive 'dev-plan-cache'
        $destination = Join-Path $TestDrive 'dev-plan-dest'
        $output = & (Join-Path $script:ScriptsDir 'Update-SurvivalOnAStickPortableTools.ps1') -CacheDirectory $cache -Destination $destination -Folder Dev
        $text = $output -join "`n"
        $text | Should -Match 'dev-vscode\s+WouldDownload'
        $text | Should -Match 'dev-ref-tldr\s+WouldDownload'
        $text | Should -Not -Match 'keepassxc-windows'
        $text | Should -Not -Match 'dev-vsix-python'
        Test-Path -LiteralPath $cache | Should -BeFalse
        Test-Path -LiteralPath $destination | Should -BeFalse
    }

    It 'extracts tar include patterns with stripComponents and stripRoot' {
        $cache = Join-Path $TestDrive 'tar-cache'
        $destination = Join-Path $TestDrive 'tar-dest'
        $source = Join-Path $TestDrive 'tar-source'
        $root = Join-Path $source 'cpython-3.15.3'
        New-Item -ItemType Directory -Path (Join-Path $root 'Doc\library') -Force | Out-Null
        New-Item -ItemType Directory -Path (Join-Path $root 'Misc') -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $root 'Doc\library\os.rst') -Value 'os module' -Encoding UTF8
        Set-Content -LiteralPath (Join-Path $root 'Doc\library\logo.png') -Value 'png' -Encoding UTF8
        Set-Content -LiteralPath (Join-Path $root 'Misc\NEWS') -Value 'news' -Encoding UTF8
        New-Item -ItemType Directory -Path $cache -Force | Out-Null
        $archive = Join-Path $cache 'cpython-3.15.3.tar.gz'
        & tar.exe -czf $archive -C $source 'cpython-3.15.3'
        $LASTEXITCODE | Should -Be 0
        $hash = (Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash.ToLowerInvariant()

        $manifestPath = Join-Path $TestDrive 'tar-manifest.json'
        [PSCustomObject]@{
            schemaVersion = 1
            items         = @(
                [PSCustomObject]@{
                    id = 'dev-ref-doc'; folder = 'Dev/Reference'; fileName = 'cpython-3.15.3.tar.gz'; version = '3.15.3'
                    url = 'https://example.invalid/cpython-3.15.3.tar.gz'; sha256 = $hash; license = 'PSF-2.0'; status = 'pinned'
                    installType = 'tar'; targetFolder = 'Reference/Python-Doc'; include = @('*/Doc/*.rst'); stripComponents = 1; stripRoot = $true
                }
            )
        } | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $manifestPath -Encoding UTF8

        $output = & (Join-Path $script:ScriptsDir 'Update-SurvivalOnAStickPortableTools.ps1') -ManifestPath $manifestPath -CacheDirectory $cache -Destination $destination -Folder Dev -Apply
        ($output -join "`n") | Should -Match 'dev-ref-doc\s+Extracted'
        Test-Path -LiteralPath (Join-Path $destination 'Reference\Python-Doc\library\os.rst') | Should -BeTrue
        Test-Path -LiteralPath (Join-Path $destination 'Reference\Python-Doc\library\logo.png') | Should -BeFalse
        Test-Path -LiteralPath (Join-Path $destination 'Reference\Python-Doc\Misc') | Should -BeFalse
    }

    It 'keeps the portable data folder and commit-hash resources across a zip re-extract' {
        $cache = Join-Path $TestDrive 'vscode-cache'
        $destination = Join-Path $TestDrive 'vscode-dest'
        $source = Join-Path $TestDrive 'vscode-source'
        New-Item -ItemType Directory -Path (Join-Path $source 'abc12345\resources\app\out') -Force | Out-Null
        New-Item -ItemType Directory -Path (Join-Path $source 'bin') -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $source 'Code.exe') -Value 'stub' -Encoding UTF8
        Set-Content -LiteralPath (Join-Path $source 'abc12345\resources\app\out\cli.js') -Value '// cli' -Encoding UTF8
        Set-Content -LiteralPath (Join-Path $source 'bin\code.cmd') -Value '@echo off' -Encoding ASCII
        New-Item -ItemType Directory -Path $cache -Force | Out-Null
        $zipPath = Join-Path $cache 'VSCode-win32-x64-1.0.0.zip'
        Compress-Archive -Path (Join-Path $source '*') -DestinationPath $zipPath
        $hash = (Get-FileHash -LiteralPath $zipPath -Algorithm SHA256).Hash.ToLowerInvariant()

        $dataFile = Join-Path $destination 'VSCode\data\user-data\User\settings.json'
        New-Item -ItemType Directory -Path (Split-Path -Parent $dataFile) -Force | Out-Null
        Set-Content -LiteralPath $dataFile -Value '{ }' -Encoding UTF8

        $manifestPath = Join-Path $TestDrive 'vscode-manifest.json'
        [PSCustomObject]@{
            schemaVersion = 1
            items         = @(
                [PSCustomObject]@{
                    id = 'dev-vscode-demo'; folder = 'Dev'; fileName = 'VSCode-win32-x64-1.0.0.zip'; version = '1.0.0'
                    url = 'https://example.invalid/vscode.zip'; sha256 = $hash; license = 'MIT'; status = 'pinned'
                    installType = 'zip'; targetFolder = 'VSCode'; preserve = @('data'); launch = 'Code.exe'; launchWrapper = 'Start-VSCode.cmd'
                }
            )
        } | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $manifestPath -Encoding UTF8

        $output = & (Join-Path $script:ScriptsDir 'Update-SurvivalOnAStickPortableTools.ps1') -ManifestPath $manifestPath -CacheDirectory $cache -Destination $destination -Folder Dev -Apply
        ($output -join "`n") | Should -Match 'dev-vscode-demo\s+Extracted'
        Test-Path -LiteralPath (Join-Path $destination 'VSCode\Code.exe') | Should -BeTrue
        Test-Path -LiteralPath (Join-Path $destination 'VSCode\abc12345\resources\app\out\cli.js') | Should -BeTrue
        Test-Path -LiteralPath $dataFile | Should -BeTrue
        Test-Path -LiteralPath (Join-Path $destination 'VSCode\Start-VSCode.cmd') | Should -BeTrue
    }

    It 'merges shared-target docset archives instead of replacing the folder' {
        $cache = Join-Path $TestDrive 'docset-cache'
        $destination = Join-Path $TestDrive 'docset-dest'
        New-Item -ItemType Directory -Path $cache -Force | Out-Null
        $items = @()
        foreach ($name in @('Alpha', 'Beta')) {
            $base = Join-Path $TestDrive ("docset-src-" + $name)
            New-Item -ItemType Directory -Path (Join-Path $base "$name.docset\Contents") -Force | Out-Null
            Set-Content -LiteralPath (Join-Path $base "$name.docset\Contents\Info.plist") -Value $name -Encoding UTF8
            $archive = Join-Path $cache "$name.tgz"
            & tar.exe -czf $archive -C $base "$name.docset"
            $LASTEXITCODE | Should -Be 0
            $hash = (Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash.ToLowerInvariant()
            $items += [PSCustomObject]@{
                id = "dev-docset-$($name.ToLowerInvariant())"; folder = 'Dev/Docsets'; fileName = "$name.tgz"; version = '2026-12-26'
                url = "https://example.invalid/$name.tgz"; sha256 = $hash; license = 'MIT'; status = 'pinned'
                installType = 'tgz'; targetFolder = 'Zeal/docsets'; sharedTarget = $true
            }
        }

        $manifestPath = Join-Path $TestDrive 'docset-manifest.json'
        [PSCustomObject]@{ schemaVersion = 1; items = $items } | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $manifestPath -Encoding UTF8

        $output = & (Join-Path $script:ScriptsDir 'Update-SurvivalOnAStickPortableTools.ps1') -ManifestPath $manifestPath -CacheDirectory $cache -Destination $destination -Folder Dev -Apply
        ($output -join "`n") | Should -Match 'dev-docset-alpha\s+Extracted'
        Test-Path -LiteralPath (Join-Path $destination 'Zeal\docsets\Alpha.docset\Contents\Info.plist') | Should -BeTrue
        Test-Path -LiteralPath (Join-Path $destination 'Zeal\docsets\Beta.docset\Contents\Info.plist') | Should -BeTrue
    }
}

Describe 'Update-SurvivalOnAStickAll.ps1 dev update sources' {
    BeforeEach {
        $script:devUpdManifest = Join-Path $TestDrive 'dev-update-manifest.json'
        $script:devUpdCache = Join-Path $TestDrive 'dev-update-cache'
        $script:devUpdStaging = Join-Path $TestDrive 'dev-update-staging'
        if (Test-Path -LiteralPath $script:devUpdCache) { Remove-Item -LiteralPath $script:devUpdCache -Recurse -Force }
        if (Test-Path -LiteralPath $script:devUpdStaging) { Remove-Item -LiteralPath $script:devUpdStaging -Recurse -Force }
        $script:devVsixBytes = [System.Text.Encoding]::UTF8.GetBytes('vsix payload 2.0.0')
        $script:devDocsBytes = [System.Text.Encoding]::UTF8.GetBytes('docs tarball 2026-12-20')
        $expected = Join-Path $TestDrive 'dev-expected.bin'
        [System.IO.File]::WriteAllBytes($expected, $script:devVsixBytes)
        $script:devVsixHash = (Get-FileHash -LiteralPath $expected -Algorithm SHA256).Hash.ToLowerInvariant()
        [System.IO.File]::WriteAllBytes($expected, $script:devDocsBytes)
        $script:devDocsHash = (Get-FileHash -LiteralPath $expected -Algorithm SHA256).Hash.ToLowerInvariant()

        [PSCustomObject]@{
            schemaVersion = 1
            items         = @(
                [PSCustomObject]@{
                    id = 'demo-vsix'; folder = 'Dev/Extensions'; fileName = 'pub.demo-1.0.0.vsix'; version = '1.0.0'
                    url = 'https://example.invalid/pub/demo/1.0.0/vspackage'; sha256 = ('0' * 64); sizeMb = 1; license = 'MIT'; status = 'pinned'; encoding = 'gzip'
                    updateCheck = [PSCustomObject]@{ type = 'vscodeMarketplace'; extensionId = 'pub.demo' }
                },
                [PSCustomObject]@{
                    id = 'demo-docs'; folder = 'Dev/Reference'; fileName = 'demo-docs-2026-01-01.tar.gz'; version = '2026-01-01'
                    url = 'https://example.invalid/demo-docs-2026-01-01.tar.gz'; sha256 = ('0' * 64); sizeMb = 1; license = 'CC-BY-4.0'; status = 'pinned'
                    updateCheck = [PSCustomObject]@{ type = 'githubCommit'; repo = 'org/docs'; ref = 'main'; fileNameTemplate = 'demo-docs-{v}.tar.gz' }
                }
            )
        } | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $script:devUpdManifest -Encoding UTF8
    }

    It 'checks marketplace extensions and commit-pinned docs' {
        Mock -CommandName Invoke-RestMethod -MockWith {
            param($Uri)
            if ($Uri -like '*extensionquery*') {
                return [PSCustomObject]@{
                    results = @([PSCustomObject]@{
                            extensions = @([PSCustomObject]@{
                                    publisher     = [PSCustomObject]@{ publisherName = 'pub' }
                                    extensionName = 'demo'
                                    versions      = @([PSCustomObject]@{ version = '2.0.0' })
                                })
                        })
                }
            }
            if ($Uri -like '*api.github.com*') {
                return [PSCustomObject]@{
                    sha    = 'abcdef1234567890abcdef1234567890abcdef12'
                    commit = [PSCustomObject]@{ committer = [PSCustomObject]@{ date = '2026-12-20T12:00:00Z' } }
                }
            }
            throw "unexpected REST call: $Uri"
        }
        $output = & (Join-Path $script:ScriptsDir 'Update-SurvivalOnAStickAll.ps1') -ManifestPath $script:devUpdManifest -CacheDirectory $script:devUpdCache -StagingDirectory $script:devUpdStaging -CheckOnly
        $text = $output -join "`n"
        $text | Should -Match 'demo-vsix\s+1\.0\.0 -> 2\.0\.0'
        $text | Should -Match 'Marketplace pub\.demo'
        $text | Should -Match 'demo-docs\s+2026-01-01 -> 2026-12-20'
        $text | Should -Match 'GitHub org/docs@main commit abcdef12'
        Test-Path -LiteralPath $script:devUpdCache | Should -BeFalse
        Test-Path -LiteralPath $script:devUpdStaging | Should -BeFalse
    }

    It 'applies a gzip-encoded marketplace VSIX update' {
        Mock -CommandName Invoke-RestMethod -MockWith {
            param($Uri)
            if ($Uri -like '*extensionquery*') {
                return [PSCustomObject]@{
                    results = @([PSCustomObject]@{
                            extensions = @([PSCustomObject]@{
                                    publisher     = [PSCustomObject]@{ publisherName = 'pub' }
                                    extensionName = 'demo'
                                    versions      = @([PSCustomObject]@{ version = '2.0.0' })
                                })
                        })
                }
            }
            return [PSCustomObject]@{
                sha    = 'abcdef1234567890abcdef1234567890abcdef12'
                commit = [PSCustomObject]@{ committer = [PSCustomObject]@{ date = '2026-12-20T12:00:00Z' } }
            }
        }
        Mock -CommandName Invoke-WebRequest -MockWith {
            param($Uri, $OutFile)
            if (-not $OutFile) { throw "unexpected body request: $Uri" }
            $bytes = [System.Text.Encoding]::UTF8.GetBytes('vsix payload 2.0.0')
            $stream = New-Object System.IO.MemoryStream
            $gzip = New-Object System.IO.Compression.GZipStream($stream, [System.IO.Compression.CompressionMode]::Compress, $true)
            $gzip.Write($bytes, 0, $bytes.Length)
            $gzip.Close()
            [System.IO.File]::WriteAllBytes($OutFile, $stream.ToArray())
            $stream.Dispose()
        }
        $output = & (Join-Path $script:ScriptsDir 'Update-SurvivalOnAStickAll.ps1') -ManifestPath $script:devUpdManifest -CacheDirectory $script:devUpdCache -StagingDirectory $script:devUpdStaging -Select 'demo-vsix'
        ($output -join "`n") | Should -Match 'demo-vsix\s+Updated'
        $updated = Get-Content -LiteralPath $script:devUpdManifest -Raw | ConvertFrom-Json
        $item = $updated.items | Where-Object { $_.id -eq 'demo-vsix' }
        $item.version | Should -Be '2.0.0'
        $item.fileName | Should -Be 'pub.demo-2.0.0.vsix'
        $item.url | Should -Be 'https://marketplace.visualstudio.com/_apis/public/gallery/publishers/pub/vsextensions/demo/2.0.0/vspackage'
        $item.sha256 | Should -Be $script:devVsixHash
        $staged = Join-Path $script:devUpdStaging 'Dev\Extensions\pub.demo-2.0.0.vsix'
        Test-Path -LiteralPath $staged | Should -BeTrue
        (Get-Content -LiteralPath $staged -Raw).Trim() | Should -Be 'vsix payload 2.0.0'
    }

    It 'applies a commit-pinned docs update using the file name template' {
        Mock -CommandName Invoke-RestMethod -MockWith {
            param($Uri)
            if ($Uri -like '*extensionquery*') {
                return [PSCustomObject]@{ results = @() }
            }
            return [PSCustomObject]@{
                sha    = 'abcdef1234567890abcdef1234567890abcdef12'
                commit = [PSCustomObject]@{ committer = [PSCustomObject]@{ date = '2026-12-20T12:00:00Z' } }
            }
        }
        Mock -CommandName Invoke-WebRequest -MockWith {
            param($Uri, $OutFile)
            if (-not $OutFile) { throw "unexpected body request: $Uri" }
            [System.IO.File]::WriteAllBytes($OutFile, [System.Text.Encoding]::UTF8.GetBytes('docs tarball 2026-12-20'))
        }
        $output = & (Join-Path $script:ScriptsDir 'Update-SurvivalOnAStickAll.ps1') -ManifestPath $script:devUpdManifest -CacheDirectory $script:devUpdCache -StagingDirectory $script:devUpdStaging -Select 'demo-docs'
        ($output -join "`n") | Should -Match 'demo-docs\s+Updated'
        $updated = Get-Content -LiteralPath $script:devUpdManifest -Raw | ConvertFrom-Json
        $item = $updated.items | Where-Object { $_.id -eq 'demo-docs' }
        $item.version | Should -Be '2026-12-20'
        $item.fileName | Should -Be 'demo-docs-2026-12-20.tar.gz'
        $item.url | Should -Be 'https://codeload.github.com/org/docs/tar.gz/abcdef1234567890abcdef1234567890abcdef12'
        $item.sha256 | Should -Be $script:devDocsHash
        Test-Path -LiteralPath (Join-Path $script:devUpdStaging 'Dev\Reference\demo-docs-2026-12-20.tar.gz') | Should -BeTrue
        Test-Path -LiteralPath (Join-Path $script:devUpdStaging 'Dev\Reference\demo-docs-2026-01-01.tar.gz') | Should -BeFalse
    }
}

Describe 'Printing slice manifest rules' {
    BeforeAll {
        $script:PrintManifest = Get-Content -LiteralPath $script:ManifestPath -Raw | ConvertFrom-Json
    }

    It 'pinned Printing items define an install plan' {
        $allowedTypes = @('zip', '7z', 'tar', 'tgz')
        $items = @($script:PrintManifest.items | Where-Object { $_.status -eq 'pinned' -and $_.folder -like 'Printing*' })
        $items.Count | Should -BeGreaterThan 0
        foreach ($item in $items) {
            $item.folder | Should -Be 'Printing'
            $item.installType | Should -BeIn $allowedTypes
            $item.targetFolder | Should -Not -BeNullOrEmpty
        }
    }

    It 'launcher repo items exist next to the preserved app folders' {
        $launchers = @($script:PrintManifest.items | Where-Object { $_.id -like 'printing-launcher-*' })
        $launchers.Count | Should -Be 6
        foreach ($launcher in $launchers) {
            $launcher.status | Should -Be 'repo'
            $folder = ($launcher.folder -split '/')[1]
            $app = @($script:PrintManifest.items | Where-Object { $_.status -eq 'pinned' -and $_.targetFolder -eq $folder })
            $app.Count | Should -Be 1
            $app[0].preserve | Should -Contain $launcher.fileName
        }
    }

    It 'OpenSCAD keeps its libraries (BOSL2) across re-extraction' {
        $openscad = $script:PrintManifest.items | Where-Object { $_.id -eq 'printing-openscad' }
        $openscad.preserve | Should -Contain 'libraries'
        $bosl2 = $script:PrintManifest.items | Where-Object { $_.id -eq 'printing-bosl2' }
        $bosl2.targetFolder | Should -Be 'OpenSCAD/libraries/BOSL2'
        $bosl2.stripComponents | Should -Be 1
    }
}

Describe 'Update-SurvivalOnAStickAll.ps1 tag-archive update source' {
    It 'checks a GitHub release tag that has no release assets' {
        $manifestPath = Join-Path $TestDrive 'tagarchive-manifest.json'
        $cache = Join-Path $TestDrive 'tagarchive-cache'
        $staging = Join-Path $TestDrive 'tagarchive-staging'
        [PSCustomObject]@{
            schemaVersion = 1
            items         = @(
                [PSCustomObject]@{
                    id = 'demo-lib'; folder = 'Printing'; fileName = 'demo-lib-1.0.0.tar.gz'; version = '1.0.0'
                    url = 'https://codeload.github.com/org/lib/tar.gz/refs/tags/v1.0.0'; sha256 = ('0' * 64); sizeMb = 1; license = 'BSD-2-Clause'; status = 'pinned'
                    updateCheck = [PSCustomObject]@{
                        type = 'github'; repo = 'org/lib'; tagArchive = $true; versionStrip = '^v'
                        urlTemplate = 'https://codeload.github.com/org/lib/tar.gz/refs/tags/v{v}'
                        fileNameTemplate = 'demo-lib-{v}.tar.gz'
                    }
                }
            )
        } | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $manifestPath -Encoding UTF8

        Mock -CommandName Invoke-RestMethod -MockWith {
            param($Uri)
            [PSCustomObject]@{ tag_name = 'v1.1.0'; assets = @() }
        }

        $output = & (Join-Path $script:ScriptsDir 'Update-SurvivalOnAStickAll.ps1') -ManifestPath $manifestPath -CacheDirectory $cache -StagingDirectory $staging -CheckOnly
        $text = $output -join "`n"
        $text | Should -Match 'demo-lib\s+1\.0\.0 -> 1\.1\.0'
        $text | Should -Match 'GitHub org/lib tag v1\.1\.0 \(source archive\)'
        Test-Path -LiteralPath $staging | Should -BeFalse
    }

    It 'applies a GitHub release asset update using the file name template' {
        $manifestPath = Join-Path $TestDrive 'gh-template-manifest.json'
        $cache = Join-Path $TestDrive 'gh-template-cache'
        $staging = Join-Path $TestDrive 'gh-template-staging'
        [PSCustomObject]@{
            schemaVersion = 1
            items         = @(
                [PSCustomObject]@{
                    id = 'demo-apk'; folder = 'Mobile'; fileName = 'Demo-1.0.0.apk'; version = '1.0.0'
                    url = 'https://example.invalid/demo-1.0.0.apk'; sha256 = ('0' * 64); sizeMb = 1; license = 'MIT'; status = 'pinned'
                    updateCheck = [PSCustomObject]@{
                        type = 'github'; repo = 'org/app'; assetPattern = '^app-release\.apk$'; versionStrip = '^v'
                        fileNameTemplate = 'Demo-{v}.apk'
                    }
                }
            )
        } | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $manifestPath -Encoding UTF8

        Mock -CommandName Invoke-RestMethod -MockWith {
            param($Uri)
            [PSCustomObject]@{
                tag_name = 'v1.1.0'
                assets   = @([PSCustomObject]@{ name = 'app-release.apk'; size = 17; browser_download_url = 'https://example.invalid/app-release.apk' })
            }
        }
        Mock -CommandName Invoke-WebRequest -MockWith {
            param($Uri, $OutFile)
            if (-not $OutFile) { throw "unexpected body request: $Uri" }
            [System.IO.File]::WriteAllBytes($OutFile, [System.Text.Encoding]::UTF8.GetBytes('apk payload 1.1.0'))
        }

        $output = & (Join-Path $script:ScriptsDir 'Update-SurvivalOnAStickAll.ps1') -ManifestPath $manifestPath -CacheDirectory $cache -StagingDirectory $staging -Select 'demo-apk'
        ($output -join "`n") | Should -Match 'demo-apk\s+Updated'
        $updated = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
        $item = $updated.items | Where-Object { $_.id -eq 'demo-apk' }
        $item.version | Should -Be '1.1.0'
        $item.fileName | Should -Be 'Demo-1.1.0.apk'
        $item.url | Should -Be 'https://example.invalid/app-release.apk'
        Test-Path -LiteralPath (Join-Path $staging 'Mobile\Demo-1.1.0.apk') | Should -BeTrue
        Test-Path -LiteralPath (Join-Path $staging 'Mobile\Demo-1.0.0.apk') | Should -BeFalse
    }
}

Describe 'Domain packs (Comms, Bench, Power, Mobility, FieldOps, Docs/Index)' {
    BeforeAll {
        $script:DomManifest = Get-Content -LiteralPath $script:ManifestPath -Raw | ConvertFrom-Json
    }

    It 'has a README field guide in every new top-level domain folder' {
        foreach ($folder in @('Comms', 'Bench', 'Power', 'Mobility', 'FieldOps')) {
            $found = @($script:DomManifest.items | Where-Object { $_.status -eq 'repo' -and $_.folder -eq $folder -and $_.fileName -eq 'README.html' })
            $found.Count | Should -Be 1
        }
    }

    It 'pins Kiwix ZIM packs with directory-based update checks' {
        $zims = @($script:DomManifest.items | Where-Object { $_.status -eq 'pinned' -and $_.fileName -like '*.zim' })
        $zims.Count | Should -BeGreaterOrEqual 11
        foreach ($zim in $zims) {
            $zim.url | Should -Match 'download\.kiwix\.org'
            $zim.sha256 | Should -Match '^[0-9a-f]{64}$'
            $zim.updateCheck.type | Should -Be 'urlRegex'
            $zim.updateCheck.url | Should -Match '^https://download\.kiwix\.org/zim/'
        }
    }

    It 'pins the Meshtastic firmware set with per-chip github update checks' {
        $firmware = @($script:DomManifest.items | Where-Object { $_.id -like 'comms-meshtastic-firmware-*' })
        $firmware.Count | Should -Be 9
        foreach ($item in $firmware) {
            $item.folder | Should -Be 'Comms/Meshtastic'
            $item.sha256 | Should -Match '^[0-9a-f]{64}$'
            $item.updateCheck.repo | Should -Be 'meshtastic/firmware'
        }
    }

    It 'ships a plain-text RFC corpus under Docs/Index/rfc' {
        $rfcs = @($script:DomManifest.items | Where-Object { $_.folder -eq 'Docs/Index/rfc' })
        $rfcs.Count | Should -BeGreaterOrEqual 26
        foreach ($rfc in $rfcs) {
            $rfc.url | Should -Match '^https://www\.rfc-editor\.org/rfc/'
            $rfc.fileName | Should -Match '^rfc(-index|[\d]+)\.txt$'
        }
    }

    It 'has an operator-supplied vault container entry with no download URL' {
        $vault = @($script:DomManifest.items | Where-Object { $_.folder -eq 'Vault' })
        $vault.Count | Should -Be 1
        $vault[0].status | Should -Be 'operator-supplied'
        $vault[0].url | Should -BeNullOrEmpty
    }

    It 'has recovery continuity runbooks as repo items' {
        foreach ($name in @('Restore-Runbook.md', 'Continuity-Plan.md')) {
            $found = @($script:DomManifest.items | Where-Object { $_.status -eq 'repo' -and $_.folder -eq 'Recovery' -and $_.fileName -eq $name })
            $found.Count | Should -Be 1
        }
    }

    It 'ships the FieldOps/EMP pack with its authored pages and the two official PDFs' {
        foreach ($name in @('README.html', 'EMP-Protection.html', 'EMP-Quick-Cards.html', 'EMP-container-test-log.csv')) {
            $found = @($script:DomManifest.items | Where-Object { $_.status -eq 'repo' -and $_.folder -eq 'FieldOps/EMP' -and $_.fileName -eq $name })
            $found.Count | Should -Be 1
        }
        $pdfs = @($script:DomManifest.items | Where-Object { $_.status -eq 'pinned' -and $_.folder -eq 'FieldOps/EMP' -and $_.fileName -like '*.pdf' })
        $pdfs.Count | Should -Be 2
        foreach ($pdf in $pdfs) {
            $pdf.url | Should -Match '^https://'
            $pdf.sha256 | Should -Match '^[0-9a-f]{64}$'
            $pdf.checksumSource | Should -Be 'computed-at-pin'
        }
        $fieldOpsReadme = Join-Path (Split-Path -Parent $script:ScriptsDir) 'content/FieldOps/README.html'
        (Get-Content -LiteralPath $fieldOpsReadme -Raw) | Should -Match 'EMP/README\.html'
    }
}
Describe 'Torrents pack (Torrents)' {
    BeforeAll {
        $script:TorrentManifest = Get-Content -LiteralPath $script:ManifestPath -Raw | ConvertFrom-Json
        $script:TorrentsRepoDir = Join-Path (Split-Path -Parent $script:ScriptsDir) 'content/Torrents'
    }

    It 'ships the README, catalogue, CSV and launchers as repo items' {
        foreach ($name in @('README.html', 'Legal-Torrents.html', 'legal-torrents.csv', 'Start-Torrents.cmd', 'Get-Torrent.cmd')) {
            $found = @($script:TorrentManifest.items | Where-Object { $_.status -eq 'repo' -and $_.folder -eq 'Torrents' -and $_.fileName -eq $name })
            $found.Count | Should -Be 1
        }
    }

    It 'pins qBittorrent Portable and aria2 with install plans and update checks' {
        $qbt = @($script:TorrentManifest.items | Where-Object { $_.id -eq 'qbittorrent-portable' })
        $qbt.Count | Should -Be 1
        $qbt[0].folder | Should -Be 'Torrents'
        $qbt[0].installType | Should -Be 'paf'
        $qbt[0].targetFolder | Should -Be 'qBittorrent'
        $qbt[0].launch | Should -Be 'qBittorrentPortable.exe'
        $qbt[0].checksumSource | Should -Be 'publisher'
        $qbt[0].updateCheck.type | Should -Be 'urlRegex'
        $qbt[0].updateCheck.urlTemplate | Should -Match 'qBittorrentPortable_\{v\}\.paf\.exe$'

        $aria = @($script:TorrentManifest.items | Where-Object { $_.id -eq 'aria2-windows' })
        $aria.Count | Should -Be 1
        $aria[0].folder | Should -Be 'Torrents'
        $aria[0].installType | Should -Be 'zip'
        $aria[0].stripRoot | Should -BeTrue
        $aria[0].targetFolder | Should -Be 'aria2'
        $aria[0].launch | Should -Be 'aria2c.exe'
        $aria[0].updateCheck.type | Should -Be 'github'
        $aria[0].updateCheck.repo | Should -Be 'aria2/aria2'
    }

    It 'lists verified legal torrents with magnet links and matching infohashes in the CSV' {
        $csvPath = Join-Path $script:TorrentsRepoDir 'legal-torrents.csv'
        $rows = @(Import-Csv -LiteralPath $csvPath)
        $rows.Count | Should -BeGreaterOrEqual 30
        foreach ($row in $rows) {
            $row.infohash | Should -Match '^[0-9a-f]{40}$'
            $row.magnet.StartsWith('magnet:?xt=urn:btih:' + $row.infohash) | Should -BeTrue
            $row.sourcePage | Should -Match '^https://'
            $row.license | Should -Not -BeNullOrEmpty
            if ($row.torrentUrl) { $row.torrentUrl | Should -Match '^https://' }
        }
        $categories = @($rows | Select-Object -ExpandProperty category -Unique)
        $categories | Should -Contain 'Kiwix ZIM'
        $categories | Should -Contain 'Linux / BSD ISOs'
        $categories | Should -Contain 'Internet Archive (public domain / CC)'
    }

    It 'keeps only legal-source hosts in the catalogue' {
        $csvPath = Join-Path $script:TorrentsRepoDir 'legal-torrents.csv'
        $rows = @(Import-Csv -LiteralPath $csvPath)
        $allowedHosts = @(
            'download.kiwix.org', 'linuxmint.com', 'www.linuxmint.com', 'releases.ubuntu.com', 'cdimage.debian.org',
            'fedoraproject.org', 'torrent.fedoraproject.org', 'cdimage.kali.org', 'archlinux.org',
            'planet.openstreetmap.org', 'academictorrents.com', 'archive.org'
        )
        foreach ($row in $rows) {
            $allowedHosts | Should -Contain ([uri]$row.sourcePage).Host
            if ($row.torrentUrl) { $allowedHosts | Should -Contain ([uri]$row.torrentUrl).Host }
        }
    }

    It 'mentions the catalogue and legal-use notice in the README' {
        $readme = Get-Content -LiteralPath (Join-Path $script:TorrentsRepoDir 'README.html') -Raw
        $readme | Should -Match 'Legal-Torrents\.html'
        $readme | Should -Match '(?i)legal use only'
        $readme | Should -Match 'Start-Torrents\.cmd'
        $readme | Should -Match 'Get-Torrent\.cmd'
    }
}

Describe 'Net pack (Net)' {
    BeforeAll {
        $script:NetManifest = Get-Content -LiteralPath $script:ManifestPath -Raw | ConvertFrom-Json
        $script:NetRepoDir = Join-Path (Split-Path -Parent $script:ScriptsDir) 'content/Net'
    }

    It 'ships the README, reference, VPN guide, tools catalogue, launchers and templates as repo items' {
        foreach ($name in @('README.html', 'Net-Reference.html', 'VPN-Guide.html', 'network-tools.csv', 'Net-Check.cmd', 'Serve-Folder.cmd', 'Start-TorBrowser.cmd', 'Start-TorProxy.cmd')) {
            $found = @($script:NetManifest.items | Where-Object { $_.status -eq 'repo' -and $_.folder -eq 'Net' -and $_.fileName -eq $name })
            $found.Count | Should -Be 1
        }
        foreach ($name in @('wireguard-client.conf.example', 'wireguard-server.conf.example', 'openvpn-client.ovpn.example')) {
            $found = @($script:NetManifest.items | Where-Object { $_.status -eq 'repo' -and $_.folder -eq 'Net/templates' -and $_.fileName -eq $name })
            $found.Count | Should -Be 1
        }
    }

    It 'pins the VPN, Tor and privacy tools with install plans and update checks' {
        $expected = @{
            'wireguard-windows'   = @('copy', 'WireGuard', 'wireguard-amd64-1.1.1.msi', 'urlRegex')
            'openvpn-windows'     = @('copy', 'OpenVPN', 'OpenVPN-2.7.10-I001-amd64.msi', 'urlRegex')
            'tor-browser-portable' = @('copy', 'TorBrowser', 'tor-browser-windows-x86_64-portable-16.0.4.exe', 'urlRegex')
            'tor-expert-bundle'   = @('tgz', 'tor-expert', 'tor\tor.exe', 'urlRegex')
            'dnscrypt-proxy'      = @('zip', 'dnscrypt-proxy', 'dnscrypt-proxy.exe', 'github')
        }
        foreach ($id in $expected.Keys) {
            $item = @($script:NetManifest.items | Where-Object { $_.id -eq $id })
            $item.Count | Should -Be 1
            $item[0].folder | Should -Be 'Net'
            $item[0].status | Should -Be 'pinned'
            $item[0].installType | Should -Be $expected[$id][0]
            $item[0].targetFolder | Should -Be $expected[$id][1]
            $item[0].launch | Should -Be $expected[$id][2]
            $item[0].updateCheck.type | Should -Be $expected[$id][3]
        }
    }

    It 'pins the network utilities with install plans and update checks' {
        $expected = @{
            'nmap-windows'       = @('copy', 'Nmap', 'nmap-7.993-setup.exe')
            'angry-ip-scanner'   = @('7z', 'AngryIPScanner', 'ipscan.exe')
            'winmtr'             = @('zip', 'WinMTR', 'WinMTR64.exe')
            'iperf3-windows'     = @('zip', 'iperf3', 'iperf3.exe')
            'caddy-windows'      = @('zip', 'Caddy', 'caddy.exe')
            'localsend-windows'  = @('zip', 'LocalSend', 'localsend_app.exe')
        }
        foreach ($id in $expected.Keys) {
            $item = @($script:NetManifest.items | Where-Object { $_.id -eq $id })
            $item.Count | Should -Be 1
            $item[0].folder | Should -Be 'Net'
            $item[0].status | Should -Be 'pinned'
            $item[0].installType | Should -Be $expected[$id][0]
            $item[0].targetFolder | Should -Be $expected[$id][1]
            $item[0].launch | Should -Be $expected[$id][2]
            $item[0].updateCheck.type | Should -Not -BeNullOrEmpty
        }
    }

    It 'lists every pinned Net tool in network-tools.csv with a licence and category' {
        $rows = @(Import-Csv -LiteralPath (Join-Path $script:NetRepoDir 'network-tools.csv'))
        $rows.Count | Should -BeGreaterOrEqual 10
        $ids = @($rows | ForEach-Object { $_.id })
        foreach ($item in @($script:NetManifest.items | Where-Object { $_.folder -eq 'Net' -and $_.status -eq 'pinned' })) {
            $ids | Should -Contain $item.id
        }
        foreach ($row in $rows) {
            $row.name | Should -Not -BeNullOrEmpty
            $row.category | Should -Not -BeNullOrEmpty
            $row.license | Should -Not -BeNullOrEmpty
        }
    }

    It 'mentions the VPN, Tor and launchers in the README and reference pages' {
        $readme = Get-Content -LiteralPath (Join-Path $script:NetRepoDir 'README.html') -Raw
        $readme | Should -Match 'VPN-Guide\.html'
        $readme | Should -Match 'Net-Reference\.html'
        $readme | Should -Match 'Net-Check\.cmd'
        $readme | Should -Match 'Serve-Folder\.cmd'
        $readme | Should -Match 'Start-TorBrowser\.cmd'
        $readme | Should -Match 'Start-TorProxy\.cmd'
        $readme | Should -Match '(?i)authorised'
        $vpn = Get-Content -LiteralPath (Join-Path $script:NetRepoDir 'VPN-Guide.html') -Raw
        $vpn | Should -Match 'WireGuard'
        $vpn | Should -Match 'OpenVPN'
        $vpn | Should -Match 'Tor'
        $vpn | Should -Match 'dnscrypt-proxy'
    }
}

Describe 'Mobile pack (Mobile)' {
    BeforeAll {
        $script:MobileManifest = Get-Content -LiteralPath $script:ManifestPath -Raw | ConvertFrom-Json
        $script:MobileRepoDir = Join-Path (Split-Path -Parent $script:ScriptsDir) 'content/Mobile'
    }

    It 'ships the README, iPhone/iPad guide and apps CSV as repo items' {
        foreach ($name in @('README.html', 'iPhone-iPad.html', 'mobile-apps.csv')) {
            $found = @($script:MobileManifest.items | Where-Object { $_.status -eq 'repo' -and $_.folder -eq 'Mobile' -and $_.fileName -eq $name })
            $found.Count | Should -Be 1
        }
    }

    It 'pins the Android APKs under Mobile with checksums and update checks' {
        $expected = @('organic-maps-android', 'mobile-kiwix', 'mobile-koreader-arm64', 'mobile-koreader-arm', 'mobile-pdfviewer', 'mobile-mpv', 'mobile-material-files', 'mobile-keepassdx', 'mobile-meshtastic', 'mobile-localsend', 'mobile-pocketpal')
        foreach ($id in $expected) {
            $item = @($script:MobileManifest.items | Where-Object { $_.id -eq $id })
            $item.Count | Should -Be 1
            $item[0].folder | Should -Be 'Mobile'
            $item[0].status | Should -Be 'pinned'
            $item[0].fileName | Should -Match '\.apk$'
            $item[0].url | Should -Match '^https://'
            $item[0].sha256 | Should -Match '^[0-9a-f]{64}$'
            $item[0].updateCheck.type | Should -Not -BeNullOrEmpty
        }
        @($script:MobileManifest.items | Where-Object { $_.folder -like 'Maps/Android*' }).Count | Should -Be 0
    }

    It 'lists every pinned APK in mobile-apps.csv with package, licence and category' {
        $rows = @(Import-Csv -LiteralPath (Join-Path $script:MobileRepoDir 'mobile-apps.csv'))
        $rows.Count | Should -BeGreaterOrEqual 11
        $ids = @($rows | ForEach-Object { $_.id })
        foreach ($item in @($script:MobileManifest.items | Where-Object { $_.folder -eq 'Mobile' -and $_.status -eq 'pinned' })) {
            $ids | Should -Contain $item.id
        }
        foreach ($row in $rows) {
            $row.app | Should -Not -BeNullOrEmpty
            $row.package | Should -Not -BeNullOrEmpty
            $row.category | Should -Not -BeNullOrEmpty
            $row.license | Should -Not -BeNullOrEmpty
            $row.fileName | Should -Match '\.apk$'
        }
    }

    It 'mentions the readers, maps and Apple guidance in the README and iPhone/iPad page' {
        $readme = Get-Content -LiteralPath (Join-Path $script:MobileRepoDir 'README.html') -Raw
        $readme | Should -Match 'Kiwix'
        $readme | Should -Match 'Organic Maps'
        $readme | Should -Match 'KOReader'
        $readme | Should -Match 'iPhone-iPad\.html'
        $apple = Get-Content -LiteralPath (Join-Path $script:MobileRepoDir 'iPhone-iPad.html') -Raw
        $apple | Should -Match 'apps\.apple\.com'
        $apple | Should -Match '(?i)App Store'
        $apple | Should -Match '(?i)Files'
    }
}

Describe 'New-SurvivalOnAStickPagesSite.ps1' {
    BeforeAll {
        $script:PagesScript = Join-Path $script:ScriptsDir 'New-SurvivalOnAStickPagesSite.ps1'
        $script:PagesContentDir = Join-Path (Split-Path -Parent $script:ScriptsDir) 'content'
        $script:PagesSiteDir = Join-Path $TestDrive 'pages-site'
    }

    It 'copies content and links every HTML page from the generated index' {
        & $script:PagesScript -OutputPath $script:PagesSiteDir
        $index = Get-Content -LiteralPath (Join-Path $script:PagesSiteDir 'index.html') -Raw
        $index | Should -Match 'href="Bench/README\.html"'
        Test-Path -LiteralPath (Join-Path $script:PagesSiteDir 'Bench\README.html') | Should -BeTrue
        $pages = Get-ChildItem -LiteralPath $script:PagesContentDir -Recurse -File -Filter '*.html' |
            Where-Object { $_.Name -ne 'index.html' }
        foreach ($page in $pages) {
            $relative = $page.FullName.Substring($script:PagesContentDir.Length).TrimStart('\', '/').Replace('\', '/')
            $encoded = (($relative -split '/') | ForEach-Object { [System.Uri]::EscapeDataString($_) }) -join '/'
            $index | Should -Match ([regex]::Escape("href=""$encoded"""))
        }
    }

    It 'replaces stale files in an existing output folder' {
        New-Item -ItemType Directory -Path $script:PagesSiteDir -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $script:PagesSiteDir 'stale.html') -Value 'old'
        & $script:PagesScript -OutputPath $script:PagesSiteDir
        Test-Path -LiteralPath (Join-Path $script:PagesSiteDir 'stale.html') | Should -BeFalse
    }

    It 'refuses to write inside content/' {
        { & $script:PagesScript -OutputPath (Join-Path $script:PagesContentDir 'siteprobe') } | Should -Throw
        Test-Path -LiteralPath (Join-Path $script:PagesContentDir 'siteprobe') | Should -BeFalse
    }
}