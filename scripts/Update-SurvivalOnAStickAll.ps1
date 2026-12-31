<#
.SYNOPSIS
    Checks the Survival on a Stick payload manifest for newer upstream versions and applies selected updates.

.DESCRIPTION
    Stage 6 update orchestrator. Default flow:

    1. Check every manifest item that declares an updateCheck recipe:
       - github        : latest GitHub release asset (or first release in the list with a matching
                         asset); with tagArchive true, the tag's source tarball is used instead of a
                         release asset (optional urlTemplate/fileNameTemplate)
       - githubCommit  : latest commit on a GitHub branch (for docs pinned to a commit)
       - urlRegex      : version regex on a directory index or landing page (optional fileNameTemplate)
       - vscodeMarketplace : latest Visual Studio Marketplace extension version (VSIX)
       - npm           : latest npm package version
       - protomaps     : latest Protomaps Basemap daily build
    2. Print the update candidates (Current -> Latest).
    3. Let the operator select which updates to apply: interactive prompt by default,
       or non-interactive with -Select (numbers, ranges, ids, all, none).
    4. For each selected update: download to payload/cache, compute/verify SHA-256,
       update the manifest pin (version/url/fileName/sha256/sizeMb), and stage the
       file into payload/staging for the next install run. Repo-authored vendor files
       are refreshed in content/; PMTiles maps are re-extracted with New-SurvivalOnAStickMap.ps1.

    Use -CheckOnly to report without prompting or writing. Items without an
    updateCheck recipe are listed as manual when -IncludeManual is passed.

    Never writes to a removable drive. Run Install-SurvivalOnAStickPayload.ps1 (and
    Update-SurvivalOnAStickPortableTools.ps1 for /Apps folders) to deploy to the drive.

.PARAMETER ManifestPath
    Payload manifest JSON. Default scripts/SurvivalOnAStick.PayloadManifest.json.

.PARAMETER CacheDirectory
    Gitignored download cache. Default <repo>/payload/cache.

.PARAMETER StagingDirectory
    Gitignored staging folder. Default <repo>/payload/staging.

.PARAMETER CheckOnly
    Only check and report updates; do not prompt or write.

.PARAMETER Select
    Non-interactive selection: 1-based numbers, ranges (1-3), item ids, or all/none.

.PARAMETER IncludeManual
    List pinned items that have neither an update-check recipe nor an update.

.PARAMETER TimeoutSec
    HTTP timeout for update checks (default 40 seconds).

.PARAMETER GitHubToken
    Optional GitHub API token. Defaults to $env:GITHUB_TOKEN, then `gh auth token` when gh is installed.

.PARAMETER AllowLarge
    Allow updates estimated at 5 GB or more (for example a full Wikipedia ZIM).
    Without it, large updates are skipped with a Failed status.

.EXAMPLE
    .\Update-SurvivalOnAStickAll.ps1 -CheckOnly

.EXAMPLE
    .\Update-SurvivalOnAStickAll.ps1

.EXAMPLE
    .\Update-SurvivalOnAStickAll.ps1 -Select all

.NOTES
    Network required for checks and downloads. Never touches a removable drive.
    Map data (c) OpenStreetMap contributors (ODbL). Original content CC0-1.0.
#>
[CmdletBinding()]
param(
    [Parameter()]
    [string]$ManifestPath,

    [Parameter()]
    [string]$CacheDirectory,

    [Parameter()]
    [string]$StagingDirectory,

    [Parameter()]
    [switch]$CheckOnly,

    [Parameter()]
    [string[]]$Select,

    [Parameter()]
    [switch]$IncludeManual,

    [Parameter()]
    [int]$TimeoutSec = 40,

    [Parameter()]
    [string]$GitHubToken = $env:GITHUB_TOKEN,

    [Parameter()]
    [switch]$AllowLarge
)

$ErrorActionPreference = 'Stop'
$scriptRoot = $PSScriptRoot
if ([string]::IsNullOrWhiteSpace($scriptRoot)) { $scriptRoot = Split-Path -Parent $MyInvocation.MyCommand.Path }
$repoRoot = Split-Path -Parent $scriptRoot
if ([string]::IsNullOrWhiteSpace($ManifestPath)) { $ManifestPath = Join-Path $scriptRoot 'SurvivalOnAStick.PayloadManifest.json' }
if ([string]::IsNullOrWhiteSpace($CacheDirectory)) { $CacheDirectory = Join-Path $repoRoot 'payload\cache' }
if ([string]::IsNullOrWhiteSpace($StagingDirectory)) { $StagingDirectory = Join-Path $repoRoot 'payload\staging' }

$resolvedManifest = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($ManifestPath)
$resolvedCache = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($CacheDirectory)
$resolvedStaging = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($StagingDirectory)
$manifest = Get-Content -LiteralPath $resolvedManifest -Raw | ConvertFrom-Json

if ([string]::IsNullOrWhiteSpace($GitHubToken)) {
    try {
        $gh = Get-Command -Name 'gh' -ErrorAction SilentlyContinue
        if ($gh) {
            $ghToken = & $gh.Source auth token 2>$null
            if ($LASTEXITCODE -eq 0 -and -not [string]::IsNullOrWhiteSpace($ghToken)) { $GitHubToken = ([string]$ghToken).Trim() }
        }
    } catch { }
}

$gitHubResponseCache = @{}

function Get-SurvivalOnAStickVersionSegments {
    param([string]$Version)
    if ([string]::IsNullOrWhiteSpace($Version)) { return @() }
    $clean = $Version.Trim() -replace '^[vV]', ''
    $clean = $clean -replace '[^0-9A-Za-z]+', '.'
    return @($clean.Split('.', [System.StringSplitOptions]::RemoveEmptyEntries))
}

function Compare-SurvivalOnAStickVersion {
    param([string]$Left, [string]$Right)
    $a = @(Get-SurvivalOnAStickVersionSegments -Version $Left)
    $b = @(Get-SurvivalOnAStickVersionSegments -Version $Right)
    $max = [Math]::Max($a.Count, $b.Count)
    for ($i = 0; $i -lt $max; $i++) {
        if ($i -ge $a.Count) { return -1 }
        if ($i -ge $b.Count) { return 1 }
        $x = [string]$a[$i]
        $y = [string]$b[$i]
        $xn = 0L; $yn = 0L
        $xIsNumber = [long]::TryParse($x, [ref]$xn)
        $yIsNumber = [long]::TryParse($y, [ref]$yn)
        if ($xIsNumber -and $yIsNumber) {
            if ($xn -lt $yn) { return -1 }
            if ($xn -gt $yn) { return 1 }
            continue
        }
        $cmp = [string]::Compare($x, $y, [System.StringComparison]::OrdinalIgnoreCase)
        if ($cmp -lt 0) { return -1 }
        if ($cmp -gt 0) { return 1 }
    }
    return 0
}

function Get-SurvivalOnAStickMaxVersion {
    param([string[]]$Versions)
    $best = $null
    foreach ($v in @($Versions)) {
        if ([string]::IsNullOrWhiteSpace($v)) { continue }
        if ($null -eq $best -or (Compare-SurvivalOnAStickVersion -Left $v -Right $best) -gt 0) { $best = $v }
    }
    return $best
}

function Get-SurvivalOnAStickWebText {
    param([Parameter(Mandatory)][string]$Url)
    $headers = @{ 'User-Agent' = 'SurvivalOnAStick-update-check' }
    $response = Invoke-WebRequest -Uri $Url -UseBasicParsing -Headers $headers -TimeoutSec $TimeoutSec
    if ($response.Content -is [byte[]]) { return [System.Text.Encoding]::UTF8.GetString($response.Content) }
    return [string]$response.Content
}

function Get-SurvivalOnAStickFileNameFromUrl {
    param([Parameter(Mandatory)][string]$Url)
    $uri = [uri]$Url
    return [System.Uri]::UnescapeDataString(($uri.AbsolutePath -split '/')[-1])
}

function Format-SurvivalOnAStickUrlTemplate {
    param([Parameter(Mandatory)][string]$Template, [Parameter(Mandatory)][string]$Version)
    $vUs = $Version -replace '\.', '_'
    return $Template.Replace('{v_us}', $vUs).Replace('{v}', $Version)
}

function Get-SurvivalOnAStickLatestFromGitHub {
    param([Parameter(Mandatory)]$Check)
    $headers = @{ 'User-Agent' = 'SurvivalOnAStick-update-check'; 'Accept' = 'application/vnd.github+json' }
    if (-not [string]::IsNullOrWhiteSpace($GitHubToken)) { $headers['Authorization'] = "Bearer $GitHubToken" }
    if ($Check.releaseList) {
        $apiPath = "/repos/{0}/releases?per_page=30" -f $Check.repo
    } else {
        $apiPath = "/repos/{0}/releases/latest" -f $Check.repo
    }
    if (-not $gitHubResponseCache.ContainsKey($apiPath)) {
        $gitHubResponseCache[$apiPath] = Invoke-RestMethod -Uri ("https://api.github.com" + $apiPath) -Headers $headers -TimeoutSec $TimeoutSec
    }
    $releases = @($gitHubResponseCache[$apiPath])
    foreach ($release in $releases) {
        if ($Check.tagPattern -and ([string]$release.tag_name) -notmatch $Check.tagPattern) { continue }
        $tag = [string]$release.tag_name
        $isTagArchive = [bool]$Check.tagArchive
        $asset = @($release.assets | Where-Object { ([string]$_.name) -match $Check.assetPattern } | Select-Object -First 1)
        if (-not $isTagArchive -and $asset.Count -eq 0) { continue }
        $version = $tag
        if ($Check.versionStrip) { $version = $version -replace ([string]$Check.versionStrip), '' }
        if ($Check.versionRegex) {
            $match = [regex]::Match($tag, [string]$Check.versionRegex)
            if ($match.Success -and $match.Groups['v'].Success) { $version = $match.Groups['v'].Value }
        }
        if ($isTagArchive) {
            $url = if ($Check.urlTemplate) { Format-SurvivalOnAStickUrlTemplate -Template ([string]$Check.urlTemplate) -Version $version } else { "https://codeload.github.com/$($Check.repo)/tar.gz/refs/tags/$tag" }
            $fileName = if ($Check.fileNameTemplate) { Format-SurvivalOnAStickUrlTemplate -Template ([string]$Check.fileNameTemplate) -Version $version } else { "{0}-{1}.tar.gz" -f $Check.repo.Split('/')[-1], $version }
            return [PSCustomObject]@{
                Version  = $version
                Url      = $url
                FileName = $fileName
                Size     = $null
                Detail   = ("GitHub {0} tag {1} (source archive)" -f $Check.repo, $tag)
            }
        }
        $fileName = if ($Check.fileNameTemplate) { Format-SurvivalOnAStickUrlTemplate -Template ([string]$Check.fileNameTemplate) -Version $version } else { [string]$asset[0].name }
        return [PSCustomObject]@{
            Version  = $version
            Url      = [string]$asset[0].browser_download_url
            FileName = $fileName
            Size     = [long]$asset[0].size
            Detail   = ("GitHub {0} release {1}" -f $Check.repo, $tag)
        }
    }
    throw "No matching asset for pattern '$($Check.assetPattern)' in the checked releases."
}

function Get-SurvivalOnAStickLatestFromUrlRegex {
    param([Parameter(Mandatory)]$Check)
    $text = Get-SurvivalOnAStickWebText -Url ([string]$Check.url)
    $versions = @()
    foreach ($match in [regex]::Matches($text, [string]$Check.pattern)) {
        if (-not $match.Groups['v'].Success) { continue }
        $v = $match.Groups['v'].Value
        if ($Check.versionTransform -eq 'underscoreToDot') { $v = $v -replace '_', '.' }
        if ($Check.versionFilter -and $v -notmatch [string]$Check.versionFilter) { continue }
        $versions += $v
    }
    $latest = Get-SurvivalOnAStickMaxVersion -Versions $versions
    if ([string]::IsNullOrWhiteSpace($latest)) { throw "Pattern did not match a version at $($Check.url)" }
    $url = Format-SurvivalOnAStickUrlTemplate -Template ([string]$Check.urlTemplate) -Version $latest
    $fileName = if ($Check.fileNameTemplate) { Format-SurvivalOnAStickUrlTemplate -Template ([string]$Check.fileNameTemplate) -Version $latest } else { Get-SurvivalOnAStickFileNameFromUrl -Url $url }
    return [PSCustomObject]@{
        Version  = $latest
        Url      = $url
        FileName = $fileName
        Size     = $null
        Detail   = ("page {0}" -f $Check.url)
    }
}

function Get-SurvivalOnAStickLatestFromGitHubCommit {
    param([Parameter(Mandatory)]$Check)
    $headers = @{ 'User-Agent' = 'SurvivalOnAStick-update-check'; 'Accept' = 'application/vnd.github+json' }
    if (-not [string]::IsNullOrWhiteSpace($GitHubToken)) { $headers['Authorization'] = "Bearer $GitHubToken" }
    $ref = if ($Check.ref) { [string]$Check.ref } else { 'main' }
    $apiPath = "/repos/{0}/commits/{1}" -f $Check.repo, $ref
    if (-not $gitHubResponseCache.ContainsKey($apiPath)) {
        $gitHubResponseCache[$apiPath] = Invoke-RestMethod -Uri ("https://api.github.com" + $apiPath) -Headers $headers -TimeoutSec $TimeoutSec
    }
    $commit = $gitHubResponseCache[$apiPath]
    $sha = [string]$commit.sha
    if ([string]::IsNullOrWhiteSpace($sha)) { throw "No commit returned for $($Check.repo)@$ref" }
    $version = ([datetime]$commit.commit.committer.date).ToUniversalTime().ToString('yyyy-MM-dd')
    $url = "https://codeload.github.com/$($Check.repo)/tar.gz/$sha"
    $fileName = if ($Check.fileNameTemplate) { Format-SurvivalOnAStickUrlTemplate -Template ([string]$Check.fileNameTemplate) -Version $version } else { "{0}-{1}.tar.gz" -f $Check.repo.Split('/')[-1], $sha.Substring(0, 8) }
    return [PSCustomObject]@{
        Version  = $version
        Url      = $url
        FileName = $fileName
        Size     = $null
        Detail   = ("GitHub {0}@{1} commit {2}" -f $Check.repo, $ref, $sha.Substring(0, 8))
    }
}

function Get-SurvivalOnAStickLatestFromVSCodeMarketplace {
    param([Parameter(Mandatory)]$Check)
    $extensionId = [string]$Check.extensionId
    if ([string]::IsNullOrWhiteSpace($extensionId) -or $extensionId -notmatch '^[^.]+\.') { throw "vscodeMarketplace requires extensionId like 'publisher.name'." }
    $body = @{
        filters     = @(@{ criteria = @(@{ filterType = 7; value = $extensionId }); pageSize = 1; pageNumber = 1 })
        assetTypes  = @()
        flags       = 914
    } | ConvertTo-Json -Depth 6
    $headers = @{ 'User-Agent' = 'SurvivalOnAStick-update-check'; 'Accept' = 'application/json;api-version=7.2-preview.1' }
    $response = Invoke-RestMethod -Uri 'https://marketplace.visualstudio.com/_apis/public/gallery/extensionquery' -Method Post -Headers $headers -ContentType 'application/json' -Body $body -TimeoutSec $TimeoutSec
    $results = @($response.results)
    if ($results.Count -eq 0) { throw "Marketplace returned no results for $extensionId." }
    $extensions = @($results[0].extensions)
    if ($extensions.Count -eq 0) { throw "Extension $extensionId was not found on the Marketplace." }
    $versions = @($extensions[0].versions)
    if ($versions.Count -eq 0) { throw "Extension $extensionId has no published versions." }
    $version = [string]$versions[0].version
    $publisher = [string]$extensions[0].publisher.publisherName
    $name = [string]$extensions[0].extensionName
    if ([string]::IsNullOrWhiteSpace($publisher) -or [string]::IsNullOrWhiteSpace($name)) {
        $publisher = ($extensionId -split '\.')[0]
        $name = $extensionId.Substring($publisher.Length + 1)
    }
    $url = "https://marketplace.visualstudio.com/_apis/public/gallery/publishers/$publisher/vsextensions/$name/$version/vspackage"
    return [PSCustomObject]@{
        Version  = $version
        Url      = $url
        FileName = "$publisher.$name-$version.vsix"
        Size     = $null
        Detail   = ("Marketplace {0}" -f $extensionId)
    }
}

function Get-SurvivalOnAStickLatestFromNpm {
    param([Parameter(Mandatory)]$Check)
    $escaped = [uri]::EscapeDataString([string]$Check.package)
    $headers = @{ 'User-Agent' = 'SurvivalOnAStick-update-check' }
    $meta = Invoke-RestMethod -Uri ("https://registry.npmjs.org/{0}/latest" -f $escaped) -Headers $headers -TimeoutSec $TimeoutSec
    $tarball = [string]$meta.dist.tarball
    return [PSCustomObject]@{
        Version  = [string]$meta.version
        Url      = $tarball
        FileName = Get-SurvivalOnAStickFileNameFromUrl -Url $tarball
        Size     = $null
        Detail   = ("npm {0}" -f $Check.package)
    }
}

function Get-SurvivalOnAStickLatestFromProtomaps {
    param([Parameter(Mandatory)]$Check)
    $headers = @{ 'User-Agent' = 'SurvivalOnAStick-update-check' }
    $builds = Invoke-RestMethod -Uri 'https://build-metadata.protomaps.dev/builds.json' -Headers $headers -TimeoutSec $TimeoutSec
    $keys = @($builds | ForEach-Object { [string]$_.key } | Where-Object { $_ -match '^\d{8}\.pmtiles$' })
    $latestKey = Get-SurvivalOnAStickMaxVersion -Versions @($keys | ForEach-Object { $_ -replace '\.pmtiles$', '' })
    if ([string]::IsNullOrWhiteSpace($latestKey)) { throw 'Protomaps build metadata had no dated builds.' }
    $sourceUrl = "https://build.protomaps.com/$latestKey.pmtiles"
    return [PSCustomObject]@{
        Version  = $latestKey
        Url      = $sourceUrl
        FileName = "$($latestKey).pmtiles"
        Size     = $null
        Detail   = ("Protomaps Basemap {0}" -f $latestKey)
    }
}

function Get-SurvivalOnAStickUpdateInfo {
    param([Parameter(Mandatory)]$Item)
    $check = $Item.updateCheck
    if (-not $check) {
        if ($Item.status -in @('pinned', 'pinned-no-checksum')) {
            return [PSCustomObject]@{ Id = [string]$Item.id; Current = [string]$Item.version; Latest = ''; Status = 'Manual'; Detail = 'No updateCheck recipe'; Type = ''; Url = ''; FileName = ''; Size = $null }
        }
        return $null
    }
    $current = [string]$Item.version
    try {
        switch ([string]$check.type) {
            'github'            { $latest = Get-SurvivalOnAStickLatestFromGitHub -Check $check }
            'githubCommit'      { $latest = Get-SurvivalOnAStickLatestFromGitHubCommit -Check $check }
            'urlRegex'          { $latest = Get-SurvivalOnAStickLatestFromUrlRegex -Check $check }
            'vscodeMarketplace' { $latest = Get-SurvivalOnAStickLatestFromVSCodeMarketplace -Check $check }
            'npm'               { $latest = Get-SurvivalOnAStickLatestFromNpm -Check $check }
            'protomaps'         { $latest = Get-SurvivalOnAStickLatestFromProtomaps -Check $check }
            default             { throw "Unknown updateCheck type '$($check.type)'." }
        }
        $status = if ((Compare-SurvivalOnAStickVersion -Left $latest.Version -Right $current) -gt 0) { 'UpdateAvailable' } else { 'UpToDate' }
        return [PSCustomObject]@{ Id = [string]$Item.id; Current = $current; Latest = [string]$latest.Version; Status = $status; Detail = [string]$latest.Detail; Type = [string]$check.type; Url = [string]$latest.Url; FileName = [string]$latest.FileName; Size = $latest.Size }
    } catch {
        return [PSCustomObject]@{ Id = [string]$Item.id; Current = $current; Latest = ''; Status = 'Error'; Detail = $_.Exception.Message; Type = [string]$check.type; Url = ''; FileName = ''; Size = $null }
    }
}

function Save-SurvivalOnAStickDownload {
    param([Parameter(Mandatory)][string]$Url, [Parameter(Mandatory)][string]$Destination)
    $dir = Split-Path -Parent $Destination
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    $part = "$Destination.part"
    if (Test-Path -LiteralPath $part) { Remove-Item -LiteralPath $part -Force }
    Invoke-WebRequest -Uri $Url -OutFile $part -UseBasicParsing -TimeoutSec 7200
    Move-Item -LiteralPath $part -Destination $Destination -Force
}

function Expand-SurvivalOnAStickGzipFile {
    param([Parameter(Mandatory)][string]$Source, [Parameter(Mandatory)][string]$Destination)
    $input = [System.IO.File]::OpenRead($Source)
    try {
        $gzip = New-Object System.IO.Compression.GZipStream($input, [System.IO.Compression.CompressionMode]::Decompress)
        try {
            $output = [System.IO.File]::Create($Destination)
            try { $gzip.CopyTo($output) } finally { $output.Close() }
        } finally { $gzip.Close() }
    } finally { $input.Close() }
}

function Get-SurvivalOnAStickDecodedDownload {
    param([Parameter(Mandatory)][string]$Url, [Parameter(Mandatory)][string]$FileName, [switch]$Gzip)
    $cached = Join-Path $resolvedCache $FileName
    Save-SurvivalOnAStickDownload -Url $Url -Destination $cached
    if ($Gzip.IsPresent) {
        $unpacked = "$cached.unpacked"
        Expand-SurvivalOnAStickGzipFile -Source $cached -Destination $unpacked
        Move-Item -LiteralPath $unpacked -Destination $cached -Force
    }
    $fileInfo = Get-Item -LiteralPath $cached
    $hash = (Get-FileHash -LiteralPath $cached -Algorithm SHA256).Hash.ToLowerInvariant()
    return [PSCustomObject]@{ Path = $cached; SizeMb = [math]::Round($fileInfo.Length / 1MB, 1); Hash = $hash }
}

function Invoke-SurvivalOnAStickFilePinUpdate {
    param([Parameter(Mandatory)]$Update, [Parameter(Mandatory)]$Item, [switch]$Gzip)
    $oldFileName = [string]$Item.fileName
    $download = Get-SurvivalOnAStickDecodedDownload -Url $Update.Url -FileName $Update.FileName -Gzip:$Gzip
    Set-SurvivalOnAStickManifestValue -Item $Item -Name 'fileName' -Value $Update.FileName
    Set-SurvivalOnAStickManifestValue -Item $Item -Name 'version' -Value $Update.Latest
    Set-SurvivalOnAStickManifestValue -Item $Item -Name 'url' -Value $Update.Url
    Set-SurvivalOnAStickManifestValue -Item $Item -Name 'sha256' -Value $download.Hash
    Set-SurvivalOnAStickManifestValue -Item $Item -Name 'sizeMb' -Value $download.SizeMb
    Set-SurvivalOnAStickManifestValue -Item $Item -Name 'status' -Value 'pinned'
    Set-SurvivalOnAStickManifestValue -Item $Item -Name 'checksumSource' -Value 'computed-at-pin'
    if ($Item.launch -and ([string]$Item.launch -eq $oldFileName)) { Set-SurvivalOnAStickManifestValue -Item $Item -Name 'launch' -Value $Update.FileName }
    Copy-SurvivalOnAStickStagedFile -Item $Item -SourceFile $download.Path | Out-Null
    if ($oldFileName -and $oldFileName -ne $Update.FileName) {
        $stale = Join-Path (Join-Path $resolvedStaging (([string]$Item.folder) -replace '/', '\')) $oldFileName
        if (Test-Path -LiteralPath $stale -PathType Leaf) { Remove-Item -LiteralPath $stale -Force -ErrorAction SilentlyContinue }
    }
    return ("downloaded {0} ({1} MB)" -f $Update.FileName, $download.SizeMb)
}

function Get-SurvivalOnAStick7zPath {
    $command = Get-Command -Name '7z' -ErrorAction SilentlyContinue
    if ($command) { return $command.Source }
    $candidates = @()
    if ($env:ProgramFiles) { $candidates += (Join-Path $env:ProgramFiles '7-Zip\7z.exe') }
    if (${env:ProgramFiles(x86)}) { $candidates += (Join-Path ${env:ProgramFiles(x86)} '7-Zip\7z.exe') }
    if ($env:ProgramData) { $candidates += (Join-Path $env:ProgramData 'chocolatey\bin\7z.exe') }
    foreach ($candidate in $candidates) { if ($candidate -and (Test-Path -LiteralPath $candidate -PathType Leaf)) { return $candidate } }
    return $null
}

function Expand-SurvivalOnAStickTarGz {
    param([Parameter(Mandatory)][string]$Archive, [Parameter(Mandatory)][string]$Destination)
    if (-not (Test-Path -LiteralPath $Destination)) { New-Item -ItemType Directory -Path $Destination -Force | Out-Null }
    $seven = Get-SurvivalOnAStick7zPath
    if ($seven) {
        & $seven x -y ("-o" + $Destination) $Archive | Out-Null
        $tar = Get-ChildItem -LiteralPath $Destination -Filter '*.tar' -File | Select-Object -First 1
        if (-not $tar) { throw "Could not find inner .tar after extracting $Archive" }
        & $seven x -y ("-o" + $Destination) $tar.FullName | Out-Null
        Remove-Item -LiteralPath $tar.FullName -Force -ErrorAction SilentlyContinue
        return
    }
    & tar.exe -xzf $Archive -C $Destination
    if ($LASTEXITCODE -ne 0) { throw "tar.exe failed extracting $Archive" }
}

function Set-SurvivalOnAStickManifestValue {
    param([Parameter(Mandatory)]$Item, [Parameter(Mandatory)][string]$Name, $Value)
    if ($Item.PSObject.Properties[$Name]) { $Item.$Name = $Value }
    else { $Item | Add-Member -NotePropertyName $Name -NotePropertyValue $Value -Force }
}

function Copy-SurvivalOnAStickStagedFile {
    param([Parameter(Mandatory)]$Item, [Parameter(Mandatory)][string]$SourceFile)
    $relativeFolder = ([string]$Item.folder) -replace '/', '\'
    $targetDir = Join-Path $resolvedStaging $relativeFolder
    if (-not (Test-Path -LiteralPath $targetDir)) { New-Item -ItemType Directory -Path $targetDir -Force | Out-Null }
    $targetFile = Join-Path $targetDir ([string]$Item.fileName)
    Copy-Item -LiteralPath $SourceFile -Destination $targetFile -Force
    $sourceHash = (Get-FileHash -LiteralPath $SourceFile -Algorithm SHA256).Hash.ToLowerInvariant()
    $targetHash = (Get-FileHash -LiteralPath $targetFile -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($sourceHash -ne $targetHash) { throw "Staged copy hash mismatch for $($Item.id)." }
    return $targetFile
}

function Invoke-SurvivalOnAStickUpdateItem {
    param([Parameter(Mandatory)]$Update, [Parameter(Mandatory)]$Item)
    $check = $Item.updateCheck
    $oldVersion = [string]$Item.version
    $oldFileName = [string]$Item.fileName
    $detail = ''
    switch ([string]$check.type) {
        'github' {
            if ($check.zipEntry) {
                $zipPath = Join-Path $resolvedCache $Update.FileName
                Save-SurvivalOnAStickDownload -Url $Update.Url -Destination $zipPath
                $tempDir = Join-Path ([System.IO.Path]::GetTempPath()) ('survival-on-a-stick-zip-' + [guid]::NewGuid().ToString('N'))
                try {
                    New-Item -ItemType Directory -Path $tempDir -Force | Out-Null
                    Expand-Archive -LiteralPath $zipPath -DestinationPath $tempDir -Force
                    $entryPath = Join-Path $tempDir (([string]$check.zipEntry) -replace '/', '\')
                    if (-not (Test-Path -LiteralPath $entryPath -PathType Leaf)) { throw "zip entry not found: $($check.zipEntry)" }
                    $contentPath = Join-Path $repoRoot (([string]$Item.sourcePath) -replace '/', '\')
                    $contentDir = Split-Path -Parent $contentPath
                    if (-not (Test-Path -LiteralPath $contentDir)) { New-Item -ItemType Directory -Path $contentDir -Force | Out-Null }
                    Copy-Item -LiteralPath $entryPath -Destination $contentPath -Force
                } finally {
                    Remove-Item -LiteralPath $tempDir -Recurse -Force -ErrorAction SilentlyContinue
                }
                $fileInfo = Get-Item -LiteralPath $contentPath
                $hash = (Get-FileHash -LiteralPath $contentPath -Algorithm SHA256).Hash.ToLowerInvariant()
                Set-SurvivalOnAStickManifestValue -Item $Item -Name 'version' -Value $Update.Latest
                Set-SurvivalOnAStickManifestValue -Item $Item -Name 'sha256' -Value $hash
                Set-SurvivalOnAStickManifestValue -Item $Item -Name 'sizeMb' -Value ([math]::Round($fileInfo.Length / 1MB, 2))
                Copy-SurvivalOnAStickStagedFile -Item $Item -SourceFile $contentPath | Out-Null
                $detail = "updated content $($Item.sourcePath) from $(Split-Path -Leaf $zipPath)"
            } else {
                $detail = Invoke-SurvivalOnAStickFilePinUpdate -Update $Update -Item $Item -Gzip:([string]$Item.encoding -eq 'gzip')
            }
        }
        'npm' {
            $tgz = Join-Path $resolvedCache $Update.FileName
            Save-SurvivalOnAStickDownload -Url $Update.Url -Destination $tgz
            $tempDir = Join-Path ([System.IO.Path]::GetTempPath()) ('survival-on-a-stick-npm-' + [guid]::NewGuid().ToString('N'))
            try {
                Expand-SurvivalOnAStickTarGz -Archive $tgz -Destination $tempDir
                $entryPath = Join-Path (Join-Path $tempDir 'package') (([string]$check.entry) -replace '/', '\')
                if (-not (Test-Path -LiteralPath $entryPath -PathType Leaf)) { throw "npm entry not found: $($check.entry)" }
                $contentPath = Join-Path $repoRoot (([string]$Item.sourcePath) -replace '/', '\')
                $contentDir = Split-Path -Parent $contentPath
                if (-not (Test-Path -LiteralPath $contentDir)) { New-Item -ItemType Directory -Path $contentDir -Force | Out-Null }
                Copy-Item -LiteralPath $entryPath -Destination $contentPath -Force
            } finally {
                Remove-Item -LiteralPath $tempDir -Recurse -Force -ErrorAction SilentlyContinue
            }
            $fileInfo = Get-Item -LiteralPath $contentPath
            $hash = (Get-FileHash -LiteralPath $contentPath -Algorithm SHA256).Hash.ToLowerInvariant()
            Set-SurvivalOnAStickManifestValue -Item $Item -Name 'version' -Value $Update.Latest
            Set-SurvivalOnAStickManifestValue -Item $Item -Name 'sha256' -Value $hash
            Set-SurvivalOnAStickManifestValue -Item $Item -Name 'sizeMb' -Value ([math]::Round($fileInfo.Length / 1MB, 2))
            Copy-SurvivalOnAStickStagedFile -Item $Item -SourceFile $contentPath | Out-Null
            $detail = "updated content $($Item.sourcePath) from npm $($check.package)"
        }
        'urlRegex' {
            $detail = Invoke-SurvivalOnAStickFilePinUpdate -Update $Update -Item $Item -Gzip:([string]$Item.encoding -eq 'gzip')
        }
        'githubCommit' {
            $detail = Invoke-SurvivalOnAStickFilePinUpdate -Update $Update -Item $Item -Gzip:([string]$Item.encoding -eq 'gzip')
        }
        'vscodeMarketplace' {
            $detail = Invoke-SurvivalOnAStickFilePinUpdate -Update $Update -Item $Item -Gzip:([string]$Item.encoding -eq 'gzip')
        }
        'protomaps' {
            $mapName = [System.IO.Path]::GetFileNameWithoutExtension([string]$Item.fileName)
            $mapFolder = Join-Path $resolvedStaging (([string]$Item.folder) -replace '/', '\')
            $callArgs = @{
                SourceUrl       = $Update.Url
                OutputDirectory = $mapFolder
                Name            = $mapName
                MaxZoom         = [int]$check.maxZoom
                Apply           = $true
                PassThru        = $true
            }
            if ($check.bbox) { $callArgs['BBox'] = [string]$check.bbox }
            $out = & (Join-Path $scriptRoot 'New-SurvivalOnAStickMap.ps1') @callArgs
            $mapResult = @($out | Where-Object { $_ -is [System.Management.Automation.PSCustomObject] } | Select-Object -Last 1)
            if ($mapResult.Count -eq 0) { throw 'New-SurvivalOnAStickMap.ps1 did not return a result object.' }
            $result = $mapResult[0]
            Set-SurvivalOnAStickManifestValue -Item $Item -Name 'version' -Value ([string]$result.version)
            Set-SurvivalOnAStickManifestValue -Item $Item -Name 'sha256' -Value ([string]$result.sha256)
            Set-SurvivalOnAStickManifestValue -Item $Item -Name 'sizeMb' -Value $result.sizeMb
            Set-SurvivalOnAStickManifestValue -Item $Item -Name 'source' -Value ([string]$result.source)
            Set-SurvivalOnAStickManifestValue -Item $Item -Name 'status' -Value 'local'
            Set-SurvivalOnAStickManifestValue -Item $Item -Name 'url' -Value $null
            $detail = "re-extracted $($Item.fileName) from $($Update.Url)"
        }
        default { throw "Unsupported updateCheck type '$($check.type)'." }
    }
    return [PSCustomObject]@{ Id = [string]$Item.id; From = $oldVersion; To = $Update.Latest; Status = 'Updated'; Detail = $detail }
}

function Resolve-SurvivalOnAStickSelection {
    param([string[]]$Tokens, [object[]]$Updates)
    $ids = New-Object System.Collections.Generic.List[string]
    foreach ($token in @($Tokens)) {
        foreach ($part in ([string]$token -split ',')) {
            $p = $part.Trim()
            if ([string]::IsNullOrWhiteSpace($p)) { continue }
            $lower = $p.ToLowerInvariant()
            if ($lower -in @('all', 'a', '*')) {
                foreach ($u in $Updates) { $ids.Add([string]$u.Id) }
                continue
            }
            if ($lower -in @('none', 'n', 'cancel')) { continue }
            if ($p -match '^(\d+)\s*-\s*(\d+)$') {
                $start = [int]$Matches[1]; $end = [int]$Matches[2]
                if ($start -lt 1 -or $end -lt $start -or $end -gt $Updates.Count) { throw "Invalid selection range: $p" }
                for ($i = $start; $i -le $end; $i++) { $ids.Add([string]$Updates[$i - 1].Id) }
                continue
            }
            if ($p -match '^\d+$') {
                $index = [int]$p
                if ($index -lt 1 -or $index -gt $Updates.Count) { throw "Selection number out of range: $p" }
                $ids.Add([string]$Updates[$index - 1].Id)
                continue
            }
            $match = @($Updates | Where-Object { ([string]$_.Id) -ieq $p })
            if ($match.Count -eq 0) { throw "Unknown selection: $p" }
            $ids.Add([string]$match[0].Id)
        }
    }
    return @($ids | Select-Object -Unique)
}

function Read-SurvivalOnAStickSelection {
    param([object[]]$Updates)
    for ($attempt = 0; $attempt -lt 5; $attempt++) {
        $answer = Read-Host ("Select updates to apply (numbers or ranges e.g. 1,3 or 2-4; 'a' = all; Enter = cancel)")
        if ([string]::IsNullOrWhiteSpace($answer)) { return @() }
        try {
            return @(Resolve-SurvivalOnAStickSelection -Tokens @($answer) -Updates $Updates)
        } catch {
            Write-Output ("  " + $_.Exception.Message)
        }
    }
    throw 'Too many invalid selections.'
}

# ---------------------------------------------------------------------------
# Phase 1: check
# ---------------------------------------------------------------------------
Write-Output 'Checking Survival on a Stick payload for updates...'
$checked = New-Object System.Collections.Generic.List[object]
$manual = New-Object System.Collections.Generic.List[object]
foreach ($item in @($manifest.items)) {
    $info = Get-SurvivalOnAStickUpdateInfo -Item $item
    if ($null -eq $info) { continue }
    if ($info.Status -eq 'Manual') { $manual.Add($info) }
    else { $checked.Add($info) }
}

$updates = @($checked | Where-Object { $_.Status -eq 'UpdateAvailable' } | Sort-Object Id)
$errors = @($checked | Where-Object { $_.Status -eq 'Error' })
$upToDate = @($checked | Where-Object { $_.Status -eq 'UpToDate' })

if ($updates.Count -gt 0) {
    Write-Output ''
    Write-Output ("Updates available ({0}):" -f $updates.Count)
    for ($i = 0; $i -lt $updates.Count; $i++) {
        $u = $updates[$i]
        Write-Output ("  {0,2}. {1,-28} {2} -> {3}  [{4}]" -f ($i + 1), $u.Id, $u.Current, $u.Latest, $u.Detail)
    }
} else {
    Write-Output 'No updates available.'
}

if ($upToDate.Count -gt 0) {
    Write-Output ("Up to date: {0} checked item(s)." -f $upToDate.Count)
}
if ($errors.Count -gt 0) {
    Write-Output ("Errors while checking ({0}):" -f $errors.Count)
    foreach ($e in $errors) { Write-Output ("  {0}: {1}" -f $e.Id, $e.Detail) }
    if (@($errors | Where-Object { $_.Detail -match 'rate limit' }).Count -gt 0) {
        Write-Output '  Hint: GitHub API rate limit reached. Run "gh auth login" (the script uses gh auth token automatically) or pass -GitHubToken.'
    }
}
if ($IncludeManual.IsPresent -and $manual.Count -gt 0) {
    Write-Output ("Manual/no update check ({0}):" -f $manual.Count)
    foreach ($m in ($manual | Sort-Object Id)) { Write-Output ("  {0,-28} {1}" -f $m.Id, $m.Current) }
}

if ($CheckOnly.IsPresent) {
    Write-Output 'Check-only mode: nothing was changed.'
    exit 0
}
if ($updates.Count -eq 0) { exit 0 }

# ---------------------------------------------------------------------------
# Phase 2: selection
# ---------------------------------------------------------------------------
$selectedIds = @()
if ($Select -and @($Select).Count -gt 0) {
    try {
        $selectedIds = @(Resolve-SurvivalOnAStickSelection -Tokens $Select -Updates $updates)
    } catch {
        Write-Output ("Selection error: " + $_.Exception.Message)
        exit 2
    }
} else {
    $selectedIds = @(Read-SurvivalOnAStickSelection -Updates $updates)
}

if ($selectedIds.Count -eq 0) {
    Write-Output 'No updates selected. Nothing changed.'
    exit 0
}

# ---------------------------------------------------------------------------
# Phase 3: apply selected updates
# ---------------------------------------------------------------------------
Write-Output ("Applying {0} selected update(s)..." -f $selectedIds.Count)
$results = New-Object System.Collections.Generic.List[object]
foreach ($id in $selectedIds) {
    $update = $updates | Where-Object { $_.Id -eq $id } | Select-Object -First 1
    $item = $manifest.items | Where-Object { $_.id -eq $id } | Select-Object -First 1
    if (-not $update -or -not $item) { $results.Add([PSCustomObject]@{ Id = $id; From = ''; To = ''; Status = 'Failed'; Detail = 'item not found' }); continue }
    $estimatedMb = 0
    if ($update.Size) { $estimatedMb = [math]::Round(([double]$update.Size) / 1MB, 1) }
    elseif ($item.sizeMb) { $estimatedMb = [double]$item.sizeMb }
    if ($estimatedMb -ge 5000 -and -not $AllowLarge.IsPresent) {
        $results.Add([PSCustomObject]@{ Id = $id; From = [string]$item.version; To = [string]$update.Latest; Status = 'Failed'; Detail = ("large update (~{0} MB); pass -AllowLarge to apply" -f $estimatedMb) })
        continue
    }
    try {
        $results.Add((Invoke-SurvivalOnAStickUpdateItem -Update $update -Item $item))
    } catch {
        $results.Add([PSCustomObject]@{ Id = $id; From = [string]$item.version; To = [string]$update.Latest; Status = 'Failed'; Detail = $_.Exception.Message })
    }
}

$results | Format-Table Id, Status, From, To, Detail -AutoSize | Out-String | Write-Output

if (@($results | Where-Object { $_.Status -eq 'Updated' }).Count -gt 0) {
    Set-SurvivalOnAStickManifestValue -Item $manifest -Name 'updated' -Value ((Get-Date).ToString('yyyy-MM-dd'))
    $tempManifest = "$resolvedManifest.tmp"
    $manifest | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath $tempManifest -Encoding UTF8
    Move-Item -LiteralPath $tempManifest -Destination $resolvedManifest -Force
    Write-Output ("Manifest updated: {0}" -f $resolvedManifest)
    Write-Output 'Next: verify/stage with Get-SurvivalOnAStickPayload.ps1, then install to the drive with Install-SurvivalOnAStickPayload.ps1 (and Update-SurvivalOnAStickPortableTools.ps1 for /Apps folders).'
}

if (@($results | Where-Object { $_.Status -eq 'Failed' }).Count -gt 0) { exit 1 }
exit 0
