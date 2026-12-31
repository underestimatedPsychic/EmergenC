<#
.SYNOPSIS
    Pester tests for the missing-content list and the local-asset builder.

.DESCRIPTION
    Runs inside the Pester TestDrive; no network access and no drive writes.

    Run with:
        Invoke-Pester -Path .\scripts\tests\SurvivalOnAStick.MissingContent.Tests.ps1
#>

BeforeAll {
    $script:ScriptsDir = Split-Path -Parent $PSScriptRoot
    $script:ManifestPath = Join-Path $script:ScriptsDir 'SurvivalOnAStick.PayloadManifest.json'
    $script:SuggestedPath = Join-Path $script:ScriptsDir 'SurvivalOnAStick.SuggestedContent.json'
}

Describe 'SurvivalOnAStick.SuggestedContent.json' {
    BeforeAll {
        $script:Manifest = Get-Content -LiteralPath $script:ManifestPath -Raw | ConvertFrom-Json
        $script:Suggested = Get-Content -LiteralPath $script:SuggestedPath -Raw | ConvertFrom-Json
    }

    It 'has a supplied and an optional list with well-formed entries' {
        $script:Suggested.schemaVersion | Should -Be 1
        @($script:Suggested.supplied).Count | Should -BeGreaterThan 0
        @($script:Suggested.optional).Count | Should -BeGreaterThan 0
        foreach ($entry in @($script:Suggested.supplied)) {
            $entry.id | Should -Not -BeNullOrEmpty
            $entry.title | Should -Not -BeNullOrEmpty
            $entry.why | Should -Not -BeNullOrEmpty
            @($entry.suggested).Count | Should -BeGreaterThan 0
            @($entry.actions).Count | Should -BeGreaterThan 0
        }
        foreach ($entry in @($script:Suggested.optional)) {
            $entry.id | Should -Not -BeNullOrEmpty
            $entry.title | Should -Not -BeNullOrEmpty
            @($entry.suggested).Count | Should -BeGreaterThan 0
            @($entry.actions).Count | Should -BeGreaterThan 0
        }
    }

    It 'covers every operator-supplied manifest item' {
        $covered = @($script:Suggested.supplied | ForEach-Object { @($_.manifestIds) } | Where-Object { $_ })
        foreach ($item in @($script:Manifest.items | Where-Object { $_.status -eq 'operator-supplied' })) {
            $covered | Should -Contain $item.id
        }
    }

    It 'references only manifest ids that exist' {
        $manifestIds = @($script:Manifest.items | ForEach-Object { $_.id })
        foreach ($entry in @($script:Suggested.supplied)) {
            foreach ($id in @($entry.manifestIds | Where-Object { $_ })) {
                $manifestIds | Should -Contain $id
            }
        }
    }

    It 'has unique entry ids across both lists' {
        $ids = @($script:Suggested.supplied.id) + @($script:Suggested.optional.id)
        @($ids | Group-Object | Where-Object { $_.Count -gt 1 }).Count | Should -Be 0
    }
}

Describe 'Get-SurvivalOnAStickMissingContent.ps1' {
    BeforeAll {
        $script:MissingScript = Join-Path $script:ScriptsDir 'Get-SurvivalOnAStickMissingContent.ps1'
    }

    It 'prints the supplied, local, manual-download and optional sections' {
        $output = & $script:MissingScript
        $text = $output -join "`n"
        $text | Should -Match 'Supplied by you'
        $text | Should -Match 'windows-repair-iso'
        $text | Should -Match 'vault-container'
        $text | Should -Match 'ebook-collections'
        $text | Should -Match 'Built locally'
        $text | Should -Match 'map-world-z5'
        $text | Should -Match 'Suggested optional content'
        $text | Should -Match 'docs/operator-supplied\.md'
    }

    It 'returns typed entries with -PassThru' {
        $entries = @(& $script:MissingScript -PassThru)
        @($entries | Where-Object { $_.Kind -eq 'Supplied' -and $_.Id -eq 'windows-repair-iso' }).Count | Should -Be 1
        @($entries | Where-Object { $_.Kind -eq 'Supplied' -and $_.Id -eq 'vault-container' }).Count | Should -Be 1
        @($entries | Where-Object { $_.Kind -eq 'Local' -and $_.Id -eq 'map-world-z5' }).Count | Should -Be 1
        @($entries | Where-Object { $_.Kind -eq 'ManualDownload' -and $_.Id -eq 'chirp-windows' }).Count | Should -Be 1
        @($entries | Where-Object { $_.Kind -eq 'Optional' -and $_.Id -eq 'extra-kiwix-zims' }).Count | Should -Be 1
    }
}

Describe 'New-SurvivalOnAStickLocalAsset.ps1' {
    BeforeAll {
        $script:LocalScript = Join-Path $script:ScriptsDir 'New-SurvivalOnAStickLocalAsset.ps1'
        $script:LocalStaging = Join-Path $TestDrive 'local-staging'
        $script:LocalManifest = Join-Path $TestDrive 'local-manifest.json'
        $script:VhdSourceDir = Join-Path $TestDrive 'zip-src\ventoy_vhdboot\Win10Based'
        New-Item -ItemType Directory -Path (Join-Path $script:LocalStaging 'Recovery\Ventoy') -Force | Out-Null
        New-Item -ItemType Directory -Path $script:VhdSourceDir -Force | Out-Null
        $script:VhdSource = Join-Path $script:VhdSourceDir 'ventoy_vhdboot.img'
        Set-Content -LiteralPath $script:VhdSource -Value 'fake-vhdboot-image' -Encoding ASCII
        $script:VhdSha = (Get-FileHash -LiteralPath $script:VhdSource -Algorithm SHA256).Hash.ToLowerInvariant()
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $zipPath = Join-Path $script:LocalStaging 'Recovery\Ventoy\ventoy_vhdboot.zip'
        $zip = [System.IO.Compression.ZipFile]::Open($zipPath, 'Create')
        try {
            [void][System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $script:VhdSource, 'ventoy_vhdboot/Win10Based/ventoy_vhdboot.img')
        } finally {
            $zip.Dispose()
        }
        $manifestObject = [PSCustomObject]@{
            schemaVersion = 1
            items         = @(
                [PSCustomObject]@{ id = 'ventoy-vhdboot'; folder = 'Recovery/Ventoy'; fileName = 'ventoy_vhdboot.zip'; status = 'pinned'; url = 'https://example.invalid/ventoy_vhdboot.zip'; sha256 = ('a' * 64) }
                [PSCustomObject]@{ id = 'ventoy-vhdboot-img'; folder = 'ventoy'; fileName = 'ventoy_vhdboot.img'; status = 'local'; sha256 = $script:VhdSha }
                [PSCustomObject]@{ id = 'map-world-z5'; folder = 'Maps'; fileName = 'world_z5.pmtiles'; status = 'local'; version = '20261223'; sha256 = ('b' * 64); updateCheck = [PSCustomObject]@{ type = 'protomaps'; maxZoom = 5 } }
            )
        }
        $manifestObject | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $script:LocalManifest -Encoding UTF8
    }

    It 'prints a plan and writes nothing without -Apply' {
        $output = & $script:LocalScript -ManifestPath $script:LocalManifest -StagingPath $script:LocalStaging
        $text = $output -join "`n"
        $text | Should -Match 'ventoy-vhdboot-img\s+WouldBuild'
        $text | Should -Match 'map-world-z5\s+WouldBuild'
        $text | Should -Match 'Dry run only'
        Test-Path -LiteralPath (Join-Path $script:LocalStaging 'ventoy\ventoy_vhdboot.img') | Should -BeFalse
    }

    It 'extracts the staged ventoy image and verifies the manifest SHA-256' {
        $output = & $script:LocalScript -ManifestPath $script:LocalManifest -StagingPath $script:LocalStaging -ItemId ventoy-vhdboot-img -Apply -PassThru
        $result = @($output | Where-Object { $_ -is [System.Management.Automation.PSCustomObject] } | Where-Object { $_.Id -eq 'ventoy-vhdboot-img' })
        $result.Count | Should -Be 1
        $result[0].Status | Should -Be 'Built'
        $target = Join-Path $script:LocalStaging 'ventoy\ventoy_vhdboot.img'
        Test-Path -LiteralPath $target | Should -BeTrue
        (Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash.ToLowerInvariant() | Should -Be $script:VhdSha
    }

    It 'reports a verified staged asset on a second run' {
        $output = & $script:LocalScript -ManifestPath $script:LocalManifest -StagingPath $script:LocalStaging -ItemId ventoy-vhdboot-img -Apply
        ($output -join "`n") | Should -Match 'ventoy-vhdboot-img\s+Verified'
    }

    It 'reports a missing source zip instead of failing' {
        $emptyStaging = Join-Path $TestDrive 'local-staging-empty'
        $output = & $script:LocalScript -ManifestPath $script:LocalManifest -StagingPath $emptyStaging -ItemId ventoy-vhdboot-img -Apply
        ($output -join "`n") | Should -Match 'ventoy-vhdboot-img\s+SourceNotStaged'
    }
}

Describe 'New-SurvivalOnAStickMap.ps1 pmtiles resolution' {
    It 'finds and extracts pmtiles.exe from the staged go-pmtiles zip' {
        $repo = Join-Path $TestDrive 'map-repo'
        $tools = Join-Path $repo 'payload\staging\Maps\tools'
        $source = Join-Path $TestDrive 'pmtiles-src'
        New-Item -ItemType Directory -Path $tools -Force | Out-Null
        New-Item -ItemType Directory -Path $source -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $source 'pmtiles.exe') -Value 'stub' -Encoding ASCII
        $zipPath = Join-Path $tools 'go-pmtiles_9.9.9_Windows_x86_64.zip'
        [System.IO.Compression.ZipFile]::CreateFromDirectory($source, $zipPath)
        $outDir = Join-Path $TestDrive 'map-out'
        $output = & (Join-Path $script:ScriptsDir 'New-SurvivalOnAStickMap.ps1') -RepoPath $repo -OutputDirectory $outDir -Name demo -MaxZoom 6
        $text = $output -join "`n"
        $text | Should -Match 'pmtiles: .*pmtiles\.exe'
        $text | Should -Match 'Dry run only'
        Test-Path -LiteralPath (Join-Path $outDir 'demo.pmtiles') | Should -BeFalse
    }
}
