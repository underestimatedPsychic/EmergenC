<#
.SYNOPSIS
    Survival on a Stick portable tools updater for /Apps, /Dev, /Printing, /Torrents and /Net (dry-run by default).

.DESCRIPTION
    Handles the approved portable tools from the payload manifest for one top-level
    folder (-Folder, default 'Apps'; e.g. 'Dev', 'Printing', 'Torrents' or 'Net').

    For each pinned item in that folder (and, for sub-folders, only items that declare
    an installType or targetFolder):
    - downloads the pinned release asset (direct URL, or `winget download` when the
      item carries a wingetId and -AllowWinget is passed) into a gitignored cache;
    - verifies SHA-256 before anything is copied; items without a manifest SHA-256
      are reported and skipped (no unverified file is copied);
    - with -Apply installs the verified asset into -Destination according to the
      item's installType:
        copy        - copy the file into the target folder (single-file tools)
        zip         - extract a zip archive (optionally stripping a single root folder)
        7z          - extract a .7z archive or an installer 7z can open (e.g. an NSIS setup exe)
        paf         - extract a PortableApps .paf.exe package with 7z (excluding $PLUGINSDIR)
        nested7z    - extract an outer installer with 7z, then extract innerArchive
        tar         - extract a .tar.gz with tar.exe (optional include patterns, stripComponents)
        tgz         - extract a .tgz with tar.exe (Dash/Zeal docsets)
        calibre-portable - run the calibre portable installer with -Destination as
                      its target parent (it creates <Destination>\Calibre Portable)

    Optional manifest flags:
        preserve            - relative paths kept across a re-extract (for example VS Code 'data')
        include             - tar include patterns (bsdtar --include), e.g. '*/Doc/*.rst'
        stripComponents     - tar --strip-components for tar/tgz
        sharedTarget        - do not wipe targetFolder before extracting; replace only
                              matching top-level children (used by Zeal docsets)
    - writes tools-manifest.json in -Destination (id, file name, version, sha256,
      license, source, installType, installFolder, launch).

    Optional per-item launch wrapper: launchWrapper (a .cmd file name) and launchArgs
    create a small batch launcher in the install folder with the given arguments.
    Items with a wrapper use the wrapper as their recorded launch entry.

    Repo-authored and local manifest items (status repo/local) are ignored here; they
    are staged and copied by Get-SurvivalOnAStickPayload.ps1 / Install-SurvivalOnAStickPayload.ps1.

    Deliberately does NOT create a VeraCrypt container, copy personal documents,
    or write anywhere except the cache and -Destination. Never writes to a removable
    drive unless -Destination explicitly points there.

.PARAMETER ManifestPath
    Payload manifest JSON. Default scripts/SurvivalOnAStick.PayloadManifest.json.

.PARAMETER CacheDirectory
    Gitignored cache folder. Default <repo>/payload/cache.

.PARAMETER Destination
    Target folder on the drive (for example 'E:\Apps' or 'E:\Dev'). Required with -Apply.

.PARAMETER Folder
    Manifest top-level folder to install. Default 'Apps'. Use 'Dev', 'Printing',
    'Torrents' or 'Net' for the other tool slices.

.PARAMETER Apply
    Perform the work. Without it the script prints the plan and writes nothing.

.PARAMETER AllowWinget
    Allow `winget download` for items that have a wingetId but no direct URL.

.PARAMETER Force
    Re-download even when a verified cached copy exists.

.PARAMETER SevenZipPath
    Optional path to 7z.exe used for paf/7z/nested7z extraction. Auto-detected when omitted.

.PARAMETER PassThru
    Return result objects to the pipeline.

.EXAMPLE
    .\Update-SurvivalOnAStickPortableTools.ps1 -Destination E:\Apps

.EXAMPLE
    .\Update-SurvivalOnAStickPortableTools.ps1 -Destination E:\Apps -AllowWinget -Apply

.EXAMPLE
    .\Update-SurvivalOnAStickPortableTools.ps1 -Destination E:\Dev -Folder Dev -Apply

.NOTES
    Requires a manifest SHA-256 for every copied item.
#>
[CmdletBinding()]
param(
    [Parameter()]
    [string]$ManifestPath,

    [Parameter()]
    [string]$CacheDirectory,

    [Parameter()]
    [string]$Destination,

    [Parameter()]
    [string]$Folder = 'Apps',

    [Parameter()]
    [switch]$Apply,

    [Parameter()]
    [switch]$AllowWinget,

    [Parameter()]
    [switch]$Force,

    [Parameter()]
    [string]$SevenZipPath,

    [Parameter()]
    [switch]$PassThru
)

$ErrorActionPreference = 'Stop'

$scriptRoot = $PSScriptRoot
if ([string]::IsNullOrWhiteSpace($scriptRoot)) { $scriptRoot = Split-Path -Parent $MyInvocation.MyCommand.Path }
if ([string]::IsNullOrWhiteSpace($ManifestPath)) { $ManifestPath = Join-Path $scriptRoot 'SurvivalOnAStick.PayloadManifest.json' }
if ([string]::IsNullOrWhiteSpace($CacheDirectory)) { $CacheDirectory = Join-Path (Split-Path -Parent $scriptRoot) 'payload\cache' }

function Get-SurvivalOnAStickToolSha256 {
    param([Parameter(Mandatory)][string]$Path)
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

function Get-SurvivalOnAStickSevenZip {
    param([string]$PreferredPath)
    if ($PreferredPath -and (Test-Path -LiteralPath $PreferredPath -PathType Leaf)) { return $PreferredPath }
    $command = Get-Command -Name '7z' -ErrorAction SilentlyContinue
    if ($command) { return $command.Source }
    $candidates = @()
    if ($env:ProgramFiles) { $candidates += (Join-Path $env:ProgramFiles '7-Zip\7z.exe') }
    if (${env:ProgramFiles(x86)}) { $candidates += (Join-Path ${env:ProgramFiles(x86)} '7-Zip\7z.exe') }
    if ($env:ProgramData) { $candidates += (Join-Path $env:ProgramData 'chocolatey\bin\7z.exe') }
    foreach ($candidate in $candidates) {
        if ($candidate -and (Test-Path -LiteralPath $candidate -PathType Leaf)) { return $candidate }
    }
    return $null
}

function Move-SurvivalOnAStickExtractedChildren {
    param(
        [Parameter(Mandatory)][string]$SourceDirectory,
        [Parameter(Mandatory)][string]$TargetDirectory,
        [switch]$StripSingleRoot,
        [switch]$Merge
    )
    if (-not (Test-Path -LiteralPath $TargetDirectory)) {
        New-Item -ItemType Directory -Path $TargetDirectory -Force | Out-Null
    }
    $children = @(Get-ChildItem -LiteralPath $SourceDirectory -Force)
    $source = if ($StripSingleRoot.IsPresent -and $children.Count -eq 1 -and $children[0].PSIsContainer) { $children[0].FullName } else { $SourceDirectory }
    foreach ($child in @(Get-ChildItem -LiteralPath $source -Force)) {
        $destination = Join-Path $TargetDirectory $child.Name
        if ($Merge.IsPresent -and (Test-Path -LiteralPath $destination)) {
            Remove-Item -LiteralPath $destination -Recurse -Force
        }
        Move-Item -LiteralPath $child.FullName -Destination $destination -Force
    }
}

function Expand-SurvivalOnAStickPortablePackage {
    param(
        [Parameter(Mandatory)][string]$ArchivePath,
        [Parameter(Mandatory)][string]$ExtractDirectory,
        [Parameter(Mandatory)][string]$InstallType,
        [string]$InnerArchive = '',
        [string]$SevenZipPath,
        [string[]]$Include = @(),
        [int]$StripComponents = 0,
        [switch]$StripSingleRoot,
        [switch]$Merge
    )
    $tempRoot = Join-Path ([System.IO.Path]::GetTempPath()) ('survival-on-a-stick-tool-' + [guid]::NewGuid().ToString('N'))
    $tempExtract = Join-Path $tempRoot 'extract'
    $innerExtract = Join-Path $tempRoot 'inner'
    try {
        New-Item -ItemType Directory -Path $tempExtract -Force | Out-Null
        $extractSource = $tempExtract

        if ($InstallType -eq 'zip') {
            Expand-Archive -LiteralPath $ArchivePath -DestinationPath $tempExtract -Force
        } elseif ($InstallType -in @('tar', 'tgz')) {
            $tar = Get-Command -Name 'tar.exe' -ErrorAction SilentlyContinue
            if (-not $tar) { throw "tar.exe (bsdtar) is required to unpack a '$InstallType' package." }
            $tarArgs = @('-xzf', $ArchivePath, '-C', $tempExtract)
            if ($StripComponents -gt 0) { $tarArgs += "--strip-components=$StripComponents" }
            foreach ($pattern in @($Include)) {
                if (-not [string]::IsNullOrWhiteSpace($pattern)) { $tarArgs += '--include'; $tarArgs += [string]$pattern }
            }
            & $tar.Source @tarArgs 2>$null | Out-Null
            if ($LASTEXITCODE -ne 0) { throw "tar.exe could not extract '$ArchivePath'." }
        } else {
            $sevenZip = Get-SurvivalOnAStickSevenZip -PreferredPath $SevenZipPath
            if (-not $sevenZip) {
                throw "7-Zip (7z.exe) is required to unpack a '$InstallType' package."
            }
            switch ($InstallType) {
                'paf' {
                    & $sevenZip x -y ("-o" + $tempExtract) $ArchivePath '-xr!$PLUGINSDIR' | Out-Null
                }
                '7z' {
                    & $sevenZip x -y ("-o" + $tempExtract) $ArchivePath | Out-Null
                }
                'nested7z' {
                    if ([string]::IsNullOrWhiteSpace($InnerArchive)) { throw "innerArchive is required for installType 'nested7z'." }
                    & $sevenZip x -y ("-o" + $tempExtract) $ArchivePath | Out-Null
                    if ($LASTEXITCODE -ne 0) { throw "7-Zip could not extract '$ArchivePath'." }
                    $innerPath = Join-Path $tempExtract (($InnerArchive -replace '/', '\').TrimStart('\'))
                    if (-not (Test-Path -LiteralPath $innerPath -PathType Leaf)) { throw "Inner archive not found: $InnerArchive" }
                    New-Item -ItemType Directory -Path $innerExtract -Force | Out-Null
                    & $sevenZip x -y ("-o" + $innerExtract) $innerPath | Out-Null
                    if ($LASTEXITCODE -ne 0) { throw "7-Zip could not extract inner archive '$InnerArchive'." }
                    $extractSource = $innerExtract
                }
                default { throw "Unknown installType '$InstallType'." }
            }
            if ($InstallType -ne 'nested7z' -and $LASTEXITCODE -ne 0) {
                throw "7-Zip could not extract '$ArchivePath'."
            }
        }

        if (-not (Test-Path -LiteralPath $ExtractDirectory)) {
            New-Item -ItemType Directory -Path $ExtractDirectory -Force | Out-Null
        }
        Move-SurvivalOnAStickExtractedChildren -SourceDirectory $extractSource -TargetDirectory $ExtractDirectory -StripSingleRoot:$StripSingleRoot -Merge:$Merge
    } finally {
        Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}

function Get-SurvivalOnAStickInstallPlan {
    param(
        [Parameter(Mandatory)]$Item,
        [string]$DestinationRoot
    )
    $installType = if ($Item.installType) { ([string]$Item.installType).ToLowerInvariant() } else { 'copy' }
    $targetFolder = if ($Item.targetFolder) { ([string]$Item.targetFolder) -replace '/', '\' } else { '' }
    $launch = if ($Item.launch) { [string]$Item.launch } else { '' }
    $launchWrapper = if ($Item.launchWrapper) { [string]$Item.launchWrapper } else { '' }
    $launchArgs = if ($Item.launchArgs) { [string]$Item.launchArgs } else { '' }
    $innerArchive = if ($Item.innerArchive) { [string]$Item.innerArchive } else { '' }
    $stripRoot = [bool]$Item.stripRoot
    $sharedTarget = [bool]$Item.sharedTarget
    $stripComponents = if ($null -ne $Item.stripComponents) { [int]$Item.stripComponents } else { 0 }
    $include = @()
    if ($Item.include) { $include = @($Item.include | ForEach-Object { [string]$_ }) }
    $preserve = @()
    if ($Item.preserve) { $preserve = @($Item.preserve | ForEach-Object { [string]$_ }) }

    if ($installType -eq 'calibre-portable') {
        $installFolder = 'Calibre Portable'
        $installRoot = if ($DestinationRoot) { Join-Path $DestinationRoot $installFolder } else { $installFolder }
    } elseif ($targetFolder) {
        $installFolder = $targetFolder
        $installRoot = if ($DestinationRoot) { Join-Path $DestinationRoot $targetFolder } else { $targetFolder }
    } else {
        $installFolder = ''
        $installRoot = $DestinationRoot
    }

    [PSCustomObject]@{
        InstallType      = $installType
        TargetFolder     = $targetFolder
        InstallFolder    = $installFolder
        InstallRoot      = $installRoot
        Launch           = $launch
        LaunchWrapper    = $launchWrapper
        LaunchArgs       = $launchArgs
        InnerArchive     = $innerArchive
        StripRoot        = $stripRoot
        SharedTarget     = $sharedTarget
        StripComponents  = $stripComponents
        Include          = $include
        Preserve         = $preserve
    }
}

function Write-SurvivalOnAStickLaunchWrapper {
    param(
        [Parameter(Mandatory)]$InstallPlan,
        [Parameter(Mandatory)][string]$InstallRoot
    )
    if ([string]::IsNullOrWhiteSpace($InstallPlan.LaunchWrapper)) { return }
    if ([string]::IsNullOrWhiteSpace($InstallPlan.Launch)) {
        throw 'launch is required when launchWrapper is set.'
    }
    $argsText = if ($InstallPlan.LaunchArgs) { ' ' + $InstallPlan.LaunchArgs } else { '' }
    $script = "@echo off`r`nstart `"`" `"%~dp0$($InstallPlan.Launch)`"$argsText %*`r`n"
    $wrapperPath = Join-Path $InstallRoot $InstallPlan.LaunchWrapper
    Set-Content -LiteralPath $wrapperPath -Value $script -Encoding ASCII
}

if ($Apply.IsPresent -and [string]::IsNullOrWhiteSpace($Destination)) {
    throw '-Destination is required with -Apply (for example E:\Apps).'
}

$resolvedManifest = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($ManifestPath)
$manifest = Get-Content -LiteralPath $resolvedManifest -Raw | ConvertFrom-Json
$cacheRoot = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($CacheDirectory)
$destinationRoot = if ($Destination) { $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Destination) } else { '' }

$appsItems = @($manifest.items | Where-Object {
    $itemFolder = [string]$_.folder
    if ($itemFolder -eq $Folder) { return $true }
    if ($itemFolder -like "$Folder/*" -and ($_.installType -or $_.targetFolder)) { return $true }
    return $false
})
$results = [System.Collections.Generic.List[object]]::new()

foreach ($item in $appsItems) {
    $id = [string]$item.id
    $fileName = [string]$item.fileName
    $status = [string]$item.status
    $expectedHash = if ($item.sha256) { ([string]$item.sha256).ToLowerInvariant() } else { '' }
    $url = if ($item.url) { [string]$item.url } else { '' }
    $wingetId = if ($item.wingetId) { [string]$item.wingetId } else { '' }
    $cachePath = Join-Path $cacheRoot $fileName

    if ($status -in @('repo', 'local')) { continue }

    if ($status -notin @('pinned', 'pinned-no-checksum')) {
        $results.Add([PSCustomObject]@{ Id = $id; Status = 'PendingPin'; Detail = 'Not pinned in the manifest yet.' })
        continue
    }

    if ([string]::IsNullOrWhiteSpace($expectedHash)) {
        $results.Add([PSCustomObject]@{ Id = $id; Status = 'NoChecksum'; Detail = 'Manifest has no SHA-256; refusing to copy an unverified file.' })
        continue
    }

    $cachedValid = $false
    if ((Test-Path -LiteralPath $cachePath -PathType Leaf) -and -not $Force.IsPresent) {
        $cachedValid = ((Get-SurvivalOnAStickToolSha256 -Path $cachePath) -eq $expectedHash)
    }

    if (-not $Apply.IsPresent) {
        $planStatus = if ($cachedValid) { 'WouldCopyFromCache' } elseif ($url) { 'WouldDownload' } elseif ($wingetId -and $AllowWinget.IsPresent) { 'WouldDownloadWinget' } else { 'NoSource' }
        $installPlan = Get-SurvivalOnAStickInstallPlan -Item $item -DestinationRoot $destinationRoot
        $targetDetail = if ($destinationRoot) {
            if ($installPlan.InstallFolder) { 'target=' + $installPlan.InstallRoot } else { 'target=' + (Join-Path $destinationRoot $fileName) }
        } elseif ($installPlan.InstallFolder) {
            $installPlan.InstallFolder
        } else {
            $fileName
        }
        $results.Add([PSCustomObject]@{ Id = $id; Status = $planStatus; Detail = $targetDetail })
        continue
    }

    try {
        if (-not $cachedValid) {
            if (-not (Test-Path -LiteralPath $cacheRoot)) {
                New-Item -ItemType Directory -Path $cacheRoot -Force | Out-Null
            }

            if ($url) {
                $partPath = "$cachePath.part"
                if (Test-Path -LiteralPath $partPath) { Remove-Item -LiteralPath $partPath -Force }
                Invoke-WebRequest -Uri $url -OutFile $partPath -UseBasicParsing -TimeoutSec 3600
                $actualHash = Get-SurvivalOnAStickToolSha256 -Path $partPath
                if ($actualHash -ne $expectedHash) {
                    Remove-Item -LiteralPath $partPath -Force -ErrorAction SilentlyContinue
                    $results.Add([PSCustomObject]@{ Id = $id; Status = 'DownloadHashMismatch'; Detail = ("expected $expectedHash got $actualHash") })
                    continue
                }
                Move-Item -LiteralPath $partPath -Destination $cachePath -Force
                $cachedValid = $true
            } elseif ($wingetId -and $AllowWinget.IsPresent) {
                $winget = Get-Command -Name 'winget' -ErrorAction SilentlyContinue
                if (-not $winget) {
                    $results.Add([PSCustomObject]@{ Id = $id; Status = 'WingetUnavailable'; Detail = 'winget is not on PATH.' })
                    continue
                }

                $wingetDir = Join-Path $cacheRoot ("winget-" + $id)
                if (-not (Test-Path -LiteralPath $wingetDir)) { New-Item -ItemType Directory -Path $wingetDir -Force | Out-Null }
                & $winget.Source download --id $wingetId --download-directory $wingetDir --accept-package-agreements --accept-source-agreements | Out-Null
                if ($LASTEXITCODE -ne 0) {
                    $results.Add([PSCustomObject]@{ Id = $id; Status = 'WingetFailed'; Detail = ("winget download exit code $LASTEXITCODE") })
                    continue
                }

                $downloaded = @(Get-ChildItem -LiteralPath $wingetDir -Recurse -File -ErrorAction SilentlyContinue | Where-Object { (Get-SurvivalOnAStickToolSha256 -Path $_.FullName) -eq $expectedHash } | Select-Object -First 1)
                if ($downloaded.Count -eq 0) {
                    $results.Add([PSCustomObject]@{ Id = $id; Status = 'WingetNoMatchingHash'; Detail = 'No winget-downloaded file matched the manifest SHA-256.' })
                    continue
                }
                Copy-Item -LiteralPath $downloaded[0].FullName -Destination $cachePath -Force
                $cachedValid = $true
            } else {
                $results.Add([PSCustomObject]@{ Id = $id; Status = 'NoSource'; Detail = 'No direct URL and winget is not allowed for this item.' })
                continue
            }
        }

        if (-not (Test-Path -LiteralPath $destinationRoot)) {
            New-Item -ItemType Directory -Path $destinationRoot -Force | Out-Null
        }
        $installPlan = Get-SurvivalOnAStickInstallPlan -Item $item -DestinationRoot $destinationRoot

        if ($installPlan.InstallType -eq 'copy' -and -not $installPlan.TargetFolder) {
            $targetPath = Join-Path $destinationRoot $fileName
            Copy-Item -LiteralPath $cachePath -Destination $targetPath -Force
            $targetHash = Get-SurvivalOnAStickToolSha256 -Path $targetPath
            if ($targetHash -eq $expectedHash) {
                $results.Add([PSCustomObject]@{ Id = $id; Status = 'Copied'; Detail = "sha256 verified; $fileName" })
            } else {
                $results.Add([PSCustomObject]@{ Id = $id; Status = 'CopyHashMismatch'; Detail = 'Destination hash does not match manifest SHA-256.' })
            }
            continue
        }

        if ($installPlan.InstallType -eq 'calibre-portable') {
            if ($installPlan.InstallRoot.Length -ge 59) {
                throw "Calibre Portable path is too long (must be under 59 characters): $($installPlan.InstallRoot)"
            }
            if (Test-Path -LiteralPath $installPlan.InstallRoot) {
                Remove-Item -LiteralPath $installPlan.InstallRoot -Recurse -Force
            }
            $installer = Start-Process -FilePath $cachePath -ArgumentList ("`"" + $destinationRoot + "`"") -Wait -PassThru
            if ($installer.ExitCode -ne 0) {
                throw "calibre portable installer exited with code $($installer.ExitCode)."
            }
        } else {
            if (-not $installPlan.TargetFolder) {
                throw "targetFolder is required for installType '$($installPlan.InstallType)'."
            }
            $preserveTemp = $null
            if ($installPlan.Preserve.Count -gt 0 -and (Test-Path -LiteralPath $installPlan.InstallRoot)) {
                $preserveTemp = Join-Path ([System.IO.Path]::GetTempPath()) ('survival-on-a-stick-preserve-' + [guid]::NewGuid().ToString('N'))
                New-Item -ItemType Directory -Path $preserveTemp -Force | Out-Null
                foreach ($rel in $installPlan.Preserve) {
                    $sourcePreserved = Join-Path $installPlan.InstallRoot $rel
                    if (Test-Path -LiteralPath $sourcePreserved) {
                        $preservedCopy = Join-Path $preserveTemp $rel
                        $preservedParent = Split-Path -Parent $preservedCopy
                        if (-not (Test-Path -LiteralPath $preservedParent)) { New-Item -ItemType Directory -Path $preservedParent -Force | Out-Null }
                        Move-Item -LiteralPath $sourcePreserved -Destination $preservedCopy -Force
                    }
                }
            }
            try {
                if (-not $installPlan.SharedTarget -and (Test-Path -LiteralPath $installPlan.InstallRoot)) {
                    Remove-Item -LiteralPath $installPlan.InstallRoot -Recurse -Force
                }
                New-Item -ItemType Directory -Path $installPlan.InstallRoot -Force | Out-Null

                switch ($installPlan.InstallType) {
                    'copy' {
                        Copy-Item -LiteralPath $cachePath -Destination (Join-Path $installPlan.InstallRoot $fileName) -Force
                    }
                    'zip' {
                        Expand-SurvivalOnAStickPortablePackage -ArchivePath $cachePath -ExtractDirectory $installPlan.InstallRoot -InstallType 'zip' -SevenZipPath $SevenZipPath -StripSingleRoot:$installPlan.StripRoot
                    }
                    'paf' {
                        Expand-SurvivalOnAStickPortablePackage -ArchivePath $cachePath -ExtractDirectory $installPlan.InstallRoot -InstallType 'paf' -SevenZipPath $SevenZipPath
                    }
                    '7z' {
                        Expand-SurvivalOnAStickPortablePackage -ArchivePath $cachePath -ExtractDirectory $installPlan.InstallRoot -InstallType '7z' -SevenZipPath $SevenZipPath -StripSingleRoot:$installPlan.StripRoot
                    }
                    'nested7z' {
                        Expand-SurvivalOnAStickPortablePackage -ArchivePath $cachePath -ExtractDirectory $installPlan.InstallRoot -InstallType 'nested7z' -InnerArchive $installPlan.InnerArchive -SevenZipPath $SevenZipPath
                    }
                    'tar' {
                        Expand-SurvivalOnAStickPortablePackage -ArchivePath $cachePath -ExtractDirectory $installPlan.InstallRoot -InstallType 'tar' -Include $installPlan.Include -StripComponents $installPlan.StripComponents -StripSingleRoot:$installPlan.StripRoot -Merge:$installPlan.SharedTarget
                    }
                    'tgz' {
                        Expand-SurvivalOnAStickPortablePackage -ArchivePath $cachePath -ExtractDirectory $installPlan.InstallRoot -InstallType 'tgz' -Include $installPlan.Include -StripComponents $installPlan.StripComponents -StripSingleRoot:$installPlan.StripRoot -Merge:$installPlan.SharedTarget
                    }
                    default {
                        throw "Unsupported installType '$($installPlan.InstallType)'."
                    }
                }
            } finally {
                if ($preserveTemp -and (Test-Path -LiteralPath $preserveTemp)) {
                    foreach ($rel in $installPlan.Preserve) {
                        $preservedCopy = Join-Path $preserveTemp $rel
                        if (Test-Path -LiteralPath $preservedCopy) {
                            $restorePath = Join-Path $installPlan.InstallRoot $rel
                            $restoreParent = Split-Path -Parent $restorePath
                            if (-not (Test-Path -LiteralPath $restoreParent)) { New-Item -ItemType Directory -Path $restoreParent -Force | Out-Null }
                            if (Test-Path -LiteralPath $restorePath) { Remove-Item -LiteralPath $restorePath -Recurse -Force }
                            Move-Item -LiteralPath $preservedCopy -Destination $restorePath -Force
                        }
                    }
                    Remove-Item -LiteralPath $preserveTemp -Recurse -Force -ErrorAction SilentlyContinue
                }
            }
        }

        if ($installPlan.InstallType -eq 'copy') {
            $copiedFile = Join-Path $installPlan.InstallRoot $fileName
            $copiedHash = Get-SurvivalOnAStickToolSha256 -Path $copiedFile
            if ($copiedHash -ne $expectedHash) {
                throw 'Destination hash does not match manifest SHA-256.'
            }
        }
        if ($installPlan.Launch) {
            $launchPath = Join-Path $installPlan.InstallRoot $installPlan.Launch
            if (-not (Test-Path -LiteralPath $launchPath -PathType Leaf)) {
                throw "Launcher not found after install: $($installPlan.Launch)"
            }
        }
        Write-SurvivalOnAStickLaunchWrapper -InstallPlan $installPlan -InstallRoot $installPlan.InstallRoot
        if ($installPlan.LaunchWrapper -and -not (Test-Path -LiteralPath (Join-Path $installPlan.InstallRoot $installPlan.LaunchWrapper) -PathType Leaf)) {
            throw "Launch wrapper not created: $($installPlan.LaunchWrapper)"
        }
        $results.Add([PSCustomObject]@{ Id = $id; Status = 'Extracted'; Detail = "$($installPlan.InstallFolder); $fileName" })
    } catch {
        $results.Add([PSCustomObject]@{ Id = $id; Status = 'Failed'; Detail = $_.Exception.Message })
    }
}

if ($Apply.IsPresent -and (Test-Path -LiteralPath $destinationRoot -PathType Container)) {
    $toolEntries = [System.Collections.Generic.List[object]]::new()
    foreach ($item in $appsItems) {
        $expectedHash = if ($item.sha256) { ([string]$item.sha256).ToLowerInvariant() } else { '' }
        if (-not $expectedHash) { continue }
        if (([string]$item.status) -in @('repo', 'local')) { continue }
        $installPlan = Get-SurvivalOnAStickInstallPlan -Item $item -DestinationRoot $destinationRoot
        $isInstalled = $false
        if ($installPlan.InstallType -eq 'copy' -and -not $installPlan.TargetFolder) {
            $targetPath = Join-Path $destinationRoot ([string]$item.fileName)
            $isInstalled = (Test-Path -LiteralPath $targetPath -PathType Leaf) -and ((Get-SurvivalOnAStickToolSha256 -Path $targetPath) -eq $expectedHash)
        } elseif (Test-Path -LiteralPath $installPlan.InstallRoot -PathType Container) {
            $isInstalled = $true
            if ($installPlan.Launch) {
                $isInstalled = Test-Path -LiteralPath (Join-Path $installPlan.InstallRoot $installPlan.Launch) -PathType Leaf
            }
            if ($isInstalled -and $installPlan.LaunchWrapper) {
                $isInstalled = Test-Path -LiteralPath (Join-Path $installPlan.InstallRoot $installPlan.LaunchWrapper) -PathType Leaf
            }
            if ($isInstalled -and $installPlan.InstallType -eq 'copy') {
                $copiedFile = Join-Path $installPlan.InstallRoot ([string]$item.fileName)
                $isInstalled = (Test-Path -LiteralPath $copiedFile -PathType Leaf) -and ((Get-SurvivalOnAStickToolSha256 -Path $copiedFile) -eq $expectedHash)
            }
        }
        if ($isInstalled) {
            $source = if ($item.url) { [string]$item.url } elseif ($item.wingetId) { 'winget:' + [string]$item.wingetId } else { '' }
            $recordedLaunch = if ($installPlan.LaunchWrapper) { $installPlan.LaunchWrapper } else { $installPlan.Launch }
            $toolEntries.Add([PSCustomObject]@{
                id            = [string]$item.id
                file          = [string]$item.fileName
                version       = [string]$item.version
                sha256        = $expectedHash
                license       = [string]$item.license
                source        = $source
                installType   = $installPlan.InstallType
                installFolder = $installPlan.InstallFolder
                launch        = $recordedLaunch
                launchTarget  = if ($installPlan.LaunchWrapper) { $installPlan.Launch } else { $null }
                launchArgs    = if ($installPlan.LaunchWrapper) { $installPlan.LaunchArgs } else { $null }
            })
        }
    }
    $toolsManifestPath = Join-Path $destinationRoot 'tools-manifest.json'
    [PSCustomObject]@{
        schemaVersion = 1
        generatedUtc  = (Get-Date).ToUniversalTime().ToString('o')
        tools         = @($toolEntries)
    } | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $toolsManifestPath -Encoding UTF8
    Write-Output ("Wrote {0} entries to {1}" -f $toolEntries.Count, $toolsManifestPath)
}

$results | Format-Table Id, Status, Detail -AutoSize | Out-String | Write-Output

if ($PassThru.IsPresent) {
    $results
}

$failedStatuses = @('DownloadHashMismatch', 'WingetFailed', 'WingetNoMatchingHash', 'CopyHashMismatch', 'Failed')
if (@($results | Where-Object { $failedStatuses -contains $_.Status }).Count -gt 0) {
    exit 1
}
