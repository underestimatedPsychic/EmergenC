<#
.SYNOPSIS
    Builds the Survival on a Stick 'local' payload assets from staged downloads (plan by default).

.DESCRIPTION
    The payload manifest marks some assets 'local': they are not downloaded as-is
    and not committed to the repository, they are prepared locally from what
    Get-SurvivalOnAStickPayload.ps1 staged:

      - ventoy-vhdboot-img (ventoy/ventoy_vhdboot.img): the Win10Based image extracted
        from the staged Recovery/Ventoy/ventoy_vhdboot.zip (manifest item ventoy-vhdboot);
      - any local item with a protomaps updateCheck (map-world-z5, Maps/world_z5.pmtiles):
        built with New-SurvivalOnAStickMap.ps1 from the Protomaps Basemap daily build
        (needs network access and pmtiles.exe).

    Without -Apply the script prints the plan and writes nothing. With -Apply it
    builds each selected local asset (unless a verified copy is already in staging),
    verifies the result against the manifest SHA-256 when one is recorded, and
    reports the status per item. Only the staging folder is written.

.PARAMETER ManifestPath
    Payload manifest JSON. Defaults to scripts/SurvivalOnAStick.PayloadManifest.json.

.PARAMETER StagingPath
    Staging folder created by Get-SurvivalOnAStickPayload.ps1. Defaults to <repo>/payload/staging.

.PARAMETER ItemId
    Optional manifest item ids (local items only) to build. Default: all local items.

.PARAMETER Apply
    Build the assets. Without it the script only prints the plan.

.PARAMETER PassThru
    Return result objects to the pipeline.

.EXAMPLE
    .\New-SurvivalOnAStickLocalAsset.ps1

.EXAMPLE
    .\New-SurvivalOnAStickLocalAsset.ps1 -ItemId ventoy-vhdboot-img -Apply

.NOTES
    Writes only under -StagingPath. No network access except the map build.
#>
[CmdletBinding()]
param(
    [Parameter()]
    [string]$ManifestPath,

    [Parameter()]
    [string]$StagingPath,

    [Parameter()]
    [string[]]$ItemId,

    [Parameter()]
    [switch]$Apply,

    [Parameter()]
    [switch]$PassThru
)

$ErrorActionPreference = 'Stop'

$scriptRoot = $PSScriptRoot
if ([string]::IsNullOrWhiteSpace($scriptRoot)) { $scriptRoot = Split-Path -Parent $MyInvocation.MyCommand.Path }
$repoRoot = Split-Path -Parent $scriptRoot
if ([string]::IsNullOrWhiteSpace($ManifestPath)) { $ManifestPath = Join-Path $scriptRoot 'SurvivalOnAStick.PayloadManifest.json' }
if ([string]::IsNullOrWhiteSpace($StagingPath)) { $StagingPath = Join-Path $repoRoot 'payload\staging' }

$resolvedManifest = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($ManifestPath)
if (-not (Test-Path -LiteralPath $resolvedManifest -PathType Leaf)) { throw "Manifest not found: $resolvedManifest" }
$manifest = Get-Content -LiteralPath $resolvedManifest -Raw | ConvertFrom-Json
$stagingRoot = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($StagingPath)

function Get-SurvivalOnAStickLocalSha256 {
    param([Parameter(Mandatory)][string]$Path)
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

$items = @($manifest.items)
$localItems = @($items | Where-Object { [string]$_.status -eq 'local' })
if ($ItemId) {
    $localItems = @($localItems | Where-Object { $ItemId -contains [string]$_.id })
}

$results = [System.Collections.Generic.List[object]]::new()

foreach ($item in $localItems) {
    $id = [string]$item.id
    $targetDir = Join-Path $stagingRoot (([string]$item.folder) -replace '/', '\')
    $targetPath = Join-Path $targetDir ([string]$item.fileName)
    $expectedHash = if ($item.sha256) { ([string]$item.sha256).ToLowerInvariant() } else { '' }
    $fileExists = Test-Path -LiteralPath $targetPath -PathType Leaf

    if ($fileExists) {
        if ($expectedHash) {
            $actualHash = Get-SurvivalOnAStickLocalSha256 -Path $targetPath
            if ($actualHash -eq $expectedHash) {
                $results.Add([PSCustomObject]@{ Id = $id; Status = 'Verified'; Action = 'skip'; Path = $targetPath; Detail = 'SHA-256 matches manifest.' })
                continue
            }
            if (-not $Apply.IsPresent) {
                $results.Add([PSCustomObject]@{ Id = $id; Status = 'HashMismatch'; Action = 'would-rebuild'; Path = $targetPath; Detail = 'Staged local asset does not match manifest SHA-256; re-run with -Apply to rebuild it.' })
                continue
            }
        } else {
            $results.Add([PSCustomObject]@{ Id = $id; Status = 'Present'; Action = 'skip'; Path = $targetPath; Detail = 'Staged local asset exists; manifest has no SHA-256 to verify it.' })
            continue
        }
    }

    $recipe = $null
    if ($id -eq 'ventoy-vhdboot-img') {
        $recipe = 'zipEntry'
    } elseif ($item.updateCheck -and [string]$item.updateCheck.type -eq 'protomaps') {
        $recipe = 'protomaps'
    }

    if (-not $recipe) {
        $results.Add([PSCustomObject]@{ Id = $id; Status = 'NoRecipe'; Action = 'skip'; Path = $targetPath; Detail = 'No local build recipe for this item; see its manifest notes/source.' })
        continue
    }

    if ($recipe -eq 'zipEntry') {
        $sourceItem = @($items | Where-Object { [string]$_.id -eq 'ventoy-vhdboot' }) | Select-Object -First 1
        $zipPath = ''
        if ($sourceItem) {
            $zipPath = Join-Path (Join-Path $stagingRoot (([string]$sourceItem.folder) -replace '/', '\')) ([string]$sourceItem.fileName)
        }
        if (-not $zipPath -or -not (Test-Path -LiteralPath $zipPath -PathType Leaf)) {
            $results.Add([PSCustomObject]@{ Id = $id; Status = 'SourceNotStaged'; Action = 'skip'; Path = $targetPath; Detail = 'Stage the zip first: .\scripts\Get-SurvivalOnAStickPayload.ps1 -ItemId ventoy-vhdboot -Download' })
            continue
        }
        if (-not $Apply.IsPresent) {
            $results.Add([PSCustomObject]@{ Id = $id; Status = 'WouldBuild'; Action = 'plan'; Path = $targetPath; Detail = 'extract ventoy_vhdboot/Win10Based/ventoy_vhdboot.img from ' + $zipPath })
            continue
        }
        try {
            Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction SilentlyContinue
            $zip = [System.IO.Compression.ZipFile]::OpenRead($zipPath)
            try {
                $entry = $zip.Entries | Where-Object { $_.FullName -ieq 'ventoy_vhdboot/Win10Based/ventoy_vhdboot.img' } | Select-Object -First 1
                if (-not $entry) { $entry = $zip.Entries | Where-Object { $_.Name -ieq 'ventoy_vhdboot.img' -and $_.FullName -match 'Win10Based' } | Select-Object -First 1 }
                if (-not $entry) { $entry = $zip.Entries | Where-Object { $_.Name -ieq 'ventoy_vhdboot.img' } | Select-Object -First 1 }
                if (-not $entry) { throw "ventoy_vhdboot.img not found in $zipPath" }
                if (-not (Test-Path -LiteralPath $targetDir)) { New-Item -ItemType Directory -Path $targetDir -Force | Out-Null }
                [System.IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $targetPath, $true)
            } finally {
                $zip.Dispose()
            }
            $actualHash = Get-SurvivalOnAStickLocalSha256 -Path $targetPath
            if ($expectedHash -and $actualHash -ne $expectedHash) {
                $results.Add([PSCustomObject]@{ Id = $id; Status = 'HashMismatch'; Action = 'failed'; Path = $targetPath; Detail = ("built sha256 $actualHash does not match manifest $expectedHash") })
            } else {
                $results.Add([PSCustomObject]@{ Id = $id; Status = 'Built'; Action = 'built'; Path = $targetPath; Detail = ('extracted ' + $entry.FullName) })
            }
        } catch {
            $results.Add([PSCustomObject]@{ Id = $id; Status = 'BuildFailed'; Action = 'failed'; Path = $targetPath; Detail = $_.Exception.Message })
        }
        continue
    }

    if ($recipe -eq 'protomaps') {
        $mapName = [System.IO.Path]::GetFileNameWithoutExtension([string]$item.fileName)
        $maxZoom = 5
        if ($item.updateCheck.maxZoom) { $maxZoom = [int]$item.updateCheck.maxZoom }
        $sourceUrl = 'https://build.protomaps.com/20261223.pmtiles'
        if ([string]$item.version -match '^\d{8}$') { $sourceUrl = 'https://build.protomaps.com/' + [string]$item.version + '.pmtiles' }
        if (-not $Apply.IsPresent) {
            $results.Add([PSCustomObject]@{ Id = $id; Status = 'WouldBuild'; Action = 'plan'; Path = $targetPath; Detail = ("build $mapName maxzoom=$maxZoom from $sourceUrl with New-SurvivalOnAStickMap.ps1 (needs network + pmtiles.exe)") })
            continue
        }
        try {
            $mapScript = Join-Path $scriptRoot 'New-SurvivalOnAStickMap.ps1'
            & $mapScript -SourceUrl $sourceUrl -OutputDirectory $targetDir -Name $mapName -MaxZoom $maxZoom -Apply -PassThru | Out-Null
            if (-not (Test-Path -LiteralPath $targetPath -PathType Leaf)) { throw 'New-SurvivalOnAStickMap.ps1 did not create the map file.' }
            $actualHash = Get-SurvivalOnAStickLocalSha256 -Path $targetPath
            if ($expectedHash -and $actualHash -ne $expectedHash) {
                $results.Add([PSCustomObject]@{ Id = $id; Status = 'HashMismatch'; Action = 'failed'; Path = $targetPath; Detail = ("built sha256 $actualHash differs from manifest $expectedHash - a newer Protomaps build or pmtiles version changes the bytes; update the manifest sha256/sizeMb if you accept the new file") })
            } else {
                $results.Add([PSCustomObject]@{ Id = $id; Status = 'Built'; Action = 'built'; Path = $targetPath; Detail = "sha256=$actualHash" })
            }
        } catch {
            $results.Add([PSCustomObject]@{ Id = $id; Status = 'BuildFailed'; Action = 'failed'; Path = $targetPath; Detail = $_.Exception.Message })
        }
        continue
    }
}

$results | Format-Table Id, Status, Action, Detail -AutoSize | Out-String -Width 300 | Write-Output

if ($Apply.IsPresent) {
    Write-Output ("Built: {0} | Failures: {1}" -f (@($results | Where-Object { $_.Status -eq 'Built' }).Count, @($results | Where-Object { $_.Action -eq 'failed' }).Count))
} else {
    Write-Output 'Dry run only. Re-run with -Apply to build the local assets.'
}

if ($PassThru.IsPresent) {
    $results
}

if (@($results | Where-Object { $_.Action -eq 'failed' }).Count -gt 0) {
    exit 1
}
