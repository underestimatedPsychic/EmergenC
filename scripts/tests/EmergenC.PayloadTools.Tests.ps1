<#
.SYNOPSIS
    Pester tests for the payload manifest and the Stage 6/9 file tools.

.DESCRIPTION
    Runs entirely inside the Pester TestDrive; never touches real drives.

    Run with:
        Invoke-Pester -Path .\scripts\tests\EmergenC.PayloadTools.Tests.ps1
#>

BeforeAll {
    $script:ScriptsDir = Split-Path -Parent $PSScriptRoot
    $script:ManifestPath = Join-Path $script:ScriptsDir 'EmergenC.PayloadManifest.json'
}

Describe 'EmergenC.PayloadManifest.json' {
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
        $allowedTop = @('ISO', 'AI', 'Kiwix', 'Apps', 'Recovery', 'ESP32', 'Docs', 'Maps', 'Radio')
        foreach ($item in $script:Manifest.items) {
            $top = ($item.folder -split '/')[0]
            $allowedTop | Should -Contain $top
        }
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
}

Describe 'New-EmergenCManifest.ps1' {
    It 'hashes all files under the root and writes MANIFEST.sha256' {
        $root = Join-Path $TestDrive 'manifest-root'
        New-Item -ItemType Directory -Path (Join-Path $root 'sub') -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $root 'a.txt') -Value 'alpha' -Encoding UTF8
        Set-Content -LiteralPath (Join-Path $root 'sub\b.txt') -Value 'beta' -Encoding UTF8

        & (Join-Path $script:ScriptsDir 'New-EmergenCManifest.ps1') -Root $root | Out-Null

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
}

Describe 'Copy-EmergenCDocuments.ps1' {
    It 'does not copy on dry run and copies with -Apply' {
        $sourceFolder = Join-Path $TestDrive 'Docs'
        $destination = Join-Path $TestDrive 'dest'
        New-Item -ItemType Directory -Path (Join-Path $sourceFolder 'IDs') -Force | Out-Null
        New-Item -ItemType Directory -Path $destination -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $sourceFolder 'IDs\id.txt') -Value 'id-doc' -Encoding UTF8
        Set-Content -LiteralPath (Join-Path $sourceFolder 'note.txt') -Value 'note' -Encoding UTF8

        $dryRunOutput = & (Join-Path $script:ScriptsDir 'Copy-EmergenCDocuments.ps1') -Source $sourceFolder -Destination $destination
        ($dryRunOutput -join "`n") | Should -Match 'Planned files: 2'
        Test-Path -LiteralPath (Join-Path $destination 'Docs') | Should -BeFalse

        & (Join-Path $script:ScriptsDir 'Copy-EmergenCDocuments.ps1') -Source $sourceFolder -Destination $destination -Apply | Out-Null

        Test-Path -LiteralPath (Join-Path $destination 'Docs\IDs\id.txt') | Should -BeTrue
        Test-Path -LiteralPath (Join-Path $destination 'Docs\note.txt') | Should -BeTrue
        $docManifest = Join-Path $destination 'DOCUMENTS-MANIFEST.sha256'
        Test-Path -LiteralPath $docManifest | Should -BeTrue
        @(Get-Content -LiteralPath $docManifest | Where-Object { $_.Trim() -ne '' }).Count | Should -Be 2
    }
}

Describe 'Get-EmergenCPayload.ps1 (plan mode)' {
    It 'reports a plan without downloading or creating the staging folder' {
        $staging = Join-Path $TestDrive 'staging'
        $output = & (Join-Path $script:ScriptsDir 'Get-EmergenCPayload.ps1') -Destination $staging
        ($output -join "`n") | Should -Match 'WouldDownload'
        ($output -join "`n") | Should -Match 'WouldStageRepo'
        ($output -join "`n") | Should -Match 'MissingLocal'
        Test-Path -LiteralPath $staging | Should -BeFalse
    }

    It 'stages repo content into the destination without network access' {
        $staging = Join-Path $TestDrive 'staging-repo'
        & (Join-Path $script:ScriptsDir 'Get-EmergenCPayload.ps1') -Destination $staging -ItemId docs-first-aid-cards -Download | Out-Null
        $stagedFile = Join-Path $staging 'Docs\FirstAidCards.html'
        Test-Path -LiteralPath $stagedFile | Should -BeTrue
        $sourceHash = (Get-FileHash -LiteralPath (Join-Path (Split-Path -Parent $script:ScriptsDir) 'content\Docs\FirstAidCards.html') -Algorithm SHA256).Hash.ToLowerInvariant()
        (Get-FileHash -LiteralPath $stagedFile -Algorithm SHA256).Hash.ToLowerInvariant() | Should -Be $sourceHash
    }
}

Describe 'New-EmergenCMap.ps1 (plan mode)' {
    It 'prints a plan and creates no map file without -Apply' {
        $exe = Join-Path $TestDrive 'pmtiles.exe'
        Set-Content -LiteralPath $exe -Value 'stub' -Encoding UTF8
        $outDir = Join-Path $TestDrive 'maps-out'
        $output = & (Join-Path $script:ScriptsDir 'New-EmergenCMap.ps1') -PmtilesExe $exe -OutputDirectory $outDir -Name demo -MaxZoom 6
        ($output -join "`n") | Should -Match 'Dry run only'
        Test-Path -LiteralPath (Join-Path $outDir 'demo.pmtiles') | Should -BeFalse
    }
}

Describe 'Update-EmergenCPortableTools.ps1' {
    It 'reports pinned /Apps items in plan mode without writing' {
        $cache = Join-Path $TestDrive 'tools-cache'
        $destination = Join-Path $TestDrive 'apps-dest'
        $output = & (Join-Path $script:ScriptsDir 'Update-EmergenCPortableTools.ps1') -CacheDirectory $cache -Destination $destination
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

        $output = & (Join-Path $script:ScriptsDir 'Update-EmergenCPortableTools.ps1') -ManifestPath $manifestPath -CacheDirectory $cache -Destination $destination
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

        $output = & (Join-Path $script:ScriptsDir 'Update-EmergenCPortableTools.ps1') -ManifestPath $manifestPath -CacheDirectory $cache -Destination $destination -Apply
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

        $output = & (Join-Path $script:ScriptsDir 'Update-EmergenCPortableTools.ps1') -ManifestPath $manifestPath -CacheDirectory $cache -Destination $destination -Apply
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

        $output = & (Join-Path $script:ScriptsDir 'Update-EmergenCPortableTools.ps1') -ManifestPath $manifestPath -CacheDirectory $cache -Destination $destination -Apply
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

        $output = & (Join-Path $script:ScriptsDir 'Update-EmergenCPortableTools.ps1') -ManifestPath $manifestPath -CacheDirectory $cache -Destination $destination -Apply
        ($output -join "`n") | Should -Match 'demo-bad\s+NoSource'
        Test-Path -LiteralPath (Join-Path $destination 'Bad') | Should -BeFalse
    }
}
