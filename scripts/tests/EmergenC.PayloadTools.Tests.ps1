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
        $allowed = @('pinned', 'pinned-no-checksum', 'pending-pin', 'pending-selection', 'operator-supplied')
        foreach ($item in $script:Manifest.items) {
            $allowed | Should -Contain $item.status
        }
    }

    It 'targets only approved top-level folders' {
        $allowedTop = @('ISO', 'AI', 'Kiwix', 'Apps', 'Recovery', 'ESP32')
        foreach ($item in $script:Manifest.items) {
            $top = ($item.folder -split '/')[0]
            $allowedTop | Should -Contain $top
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
        Test-Path -LiteralPath $staging | Should -BeFalse
    }
}

Describe 'Update-EmergenCPortableTools.ps1 (plan mode)' {
    It 'lists pending /Apps items without downloading or writing' {
        $cache = Join-Path $TestDrive 'tools-cache'
        $destination = Join-Path $TestDrive 'apps-dest'
        $output = & (Join-Path $script:ScriptsDir 'Update-EmergenCPortableTools.ps1') -CacheDirectory $cache -Destination $destination
        ($output -join "`n") | Should -Match 'sevenzip-windows\s+PendingPin'
        Test-Path -LiteralPath $cache | Should -BeFalse
        Test-Path -LiteralPath $destination | Should -BeFalse
    }
}
