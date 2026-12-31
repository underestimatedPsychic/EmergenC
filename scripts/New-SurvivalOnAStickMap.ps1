<#
.SYNOPSIS
    Creates a regional PMTiles offline map from a Protomaps Basemap daily build (Stage 6 helper).

.DESCRIPTION
    Runs the pmtiles CLI `extract` command against a remote Protomaps Basemap build
    and writes a smaller .pmtiles archive into the gitignored payload staging folder
    (payload/staging/Maps by default). Network only; never writes to a removable drive.

    Use a bounding box for a region (pick one at https://bboxfinder.com) or a max
    zoom for an overview. Each extra zoom level roughly doubles the file size.

    Requires pmtiles.exe. If -PmtilesExe is not given, the script looks on PATH, in
    payload/cache or payload/staging/Maps/tools, and extracts the go-pmtiles zip
    from payload/cache or the staged payload/staging/Maps/tools zip.

.PARAMETER PmtilesExe
    Path to pmtiles.exe. Optional if the cached/staged go-pmtiles zip or PATH has it.

.PARAMETER RepoPath
    Repository root (default: the parent of scripts/). Mainly for tests.

.PARAMETER SourceUrl
    Remote PMTiles archive (Protomaps Basemap build). Default is the pinned build
    used for the world overview; check https://maps.protomaps.com/builds/ for newer.

.PARAMETER OutputDirectory
    Staging folder. Default <repo>/payload/staging/Maps (gitignored).

.PARAMETER Name
    Output file base name (written as <Name>.pmtiles). Default 'world_z5'.

.PARAMETER MaxZoom
    Highest zoom level to include. Default 5 (world overview). Use 10-14 for local detail.

.PARAMETER BBox
    Optional bounding box 'minLon,minLat,maxLon,maxLat' for a regional extract.

.PARAMETER Apply
    Perform the extract. Without it the script prints the plan and writes nothing.

.EXAMPLE
    .\New-SurvivalOnAStickMap.ps1 -Name world_z5 -MaxZoom 5 -Apply

.EXAMPLE
    .\New-SurvivalOnAStickMap.ps1 -Name home_region -BBox '-123.5,37.5,-121.8,38.5' -MaxZoom 12 -Apply

.NOTES
    Map data (c) OpenStreetMap contributors, ODbL. Protomaps Basemap produced work.
    Network only; never touches a removable drive.
#>
[CmdletBinding()]
param(
    [Parameter()]
    [string]$PmtilesExe,

    [Parameter()]
    [string]$RepoPath,

    [Parameter()]
    [string]$SourceUrl = 'https://build.protomaps.com/20261223.pmtiles',

    [Parameter()]
    [string]$OutputDirectory,

    [Parameter()]
    [string]$Name = 'world_z5',

    [Parameter()]
    [int]$MaxZoom = 5,

    [Parameter()]
    [string]$BBox,

    [Parameter()]
    [switch]$Apply,

    [Parameter()]
    [switch]$PassThru
)

$ErrorActionPreference = 'Stop'
$scriptRoot = $PSScriptRoot
if ([string]::IsNullOrWhiteSpace($scriptRoot)) { $scriptRoot = Split-Path -Parent $MyInvocation.MyCommand.Path }
$repoRoot = Split-Path -Parent $scriptRoot
if (-not [string]::IsNullOrWhiteSpace($RepoPath)) {
    $repoRoot = [System.IO.Path]::GetFullPath($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($RepoPath)).TrimEnd('\', '/')
}
if ([string]::IsNullOrWhiteSpace($OutputDirectory)) { $OutputDirectory = Join-Path $repoRoot 'payload\staging\Maps' }
$resolvedOutputDir = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputDirectory)
$outputFile = Join-Path $resolvedOutputDir ($Name + '.pmtiles')

function Resolve-SurvivalOnAStickPmtilesExe {
    param([string]$Preferred, [string]$RepoRoot)
    if ($Preferred) {
        if (Test-Path -LiteralPath $Preferred -PathType Leaf) { return $Preferred }
        throw "pmtiles.exe not found at: $Preferred"
    }
    $command = Get-Command -Name 'pmtiles.exe' -ErrorAction SilentlyContinue
    if ($command) { return $command.Source }
    $candidates = @(
        (Join-Path $RepoRoot 'payload\cache\pmtiles.exe'),
        (Join-Path $RepoRoot 'payload\cache\pmtiles-extracted\pmtiles.exe'),
        (Join-Path $RepoRoot 'payload\staging\Maps\tools\pmtiles.exe')
    )
    foreach ($candidate in $candidates) {
        if ($candidate -and (Test-Path -LiteralPath $candidate -PathType Leaf)) { return $candidate }
    }
    $zipDirectories = @(
        (Join-Path $RepoRoot 'payload\cache'),
        (Join-Path $RepoRoot 'payload\staging\Maps\tools')
    )
    $extractDir = Join-Path $RepoRoot 'payload\cache\pmtiles-extracted'
    $extracted = Join-Path $extractDir 'pmtiles.exe'
    foreach ($zipDirectory in $zipDirectories) {
        $zip = Get-ChildItem -LiteralPath $zipDirectory -Filter 'go-pmtiles*.zip' -File -ErrorAction SilentlyContinue | Select-Object -First 1
        if (-not $zip) { continue }
        if (-not (Test-Path -LiteralPath $extracted -PathType Leaf)) {
            if (-not (Test-Path -LiteralPath $extractDir)) { New-Item -ItemType Directory -Path $extractDir -Force | Out-Null }
            Expand-Archive -LiteralPath $zip.FullName -DestinationPath $extractDir -Force
        }
        if (Test-Path -LiteralPath $extracted -PathType Leaf) { return $extracted }
    }
    throw 'pmtiles.exe not found. Download go-pmtiles from https://github.com/protomaps/go-pmtiles/releases or pass -PmtilesExe.'
}

try {
    $exe = Resolve-SurvivalOnAStickPmtilesExe -Preferred $PmtilesExe -RepoRoot $repoRoot
} catch {
    if (-not $Apply.IsPresent) { Write-Output ("Plan: pmtiles.exe not found yet — " + $_.Exception.Message); exit 2 }
    throw
}

$extractArgs = @('extract', $SourceUrl, $outputFile, ("--maxzoom=" + $MaxZoom))
if ($BBox) { $extractArgs += ("--bbox=" + $BBox) }

Write-Output ("pmtiles: {0}" -f $exe)
Write-Output ("source:  {0}" -f $SourceUrl)
Write-Output ("output:  {0}" -f $outputFile)
Write-Output ("options: maxzoom={0}{1}" -f $MaxZoom, $(if ($BBox) { " bbox=$BBox" } else { '' }))

if (-not $Apply.IsPresent) {
    Write-Output 'Dry run only. Re-run with -Apply to download/extract the map.'
    exit 0
}

if (-not (Test-Path -LiteralPath $resolvedOutputDir)) {
    New-Item -ItemType Directory -Path $resolvedOutputDir -Force | Out-Null
}
& $exe @extractArgs
if ($LASTEXITCODE -ne 0) { throw "pmtiles extract failed with exit code $LASTEXITCODE." }
if (-not (Test-Path -LiteralPath $outputFile -PathType Leaf)) { throw "pmtiles did not create $outputFile." }

$file = Get-Item -LiteralPath $outputFile
$hash = (Get-FileHash -LiteralPath $outputFile -Algorithm SHA256).Hash.ToLowerInvariant()
Write-Output ("created: {0} ({1} MB) sha256={2}" -f $file.FullName, [math]::Round($file.Length / 1MB, 1), $hash)
$result = [PSCustomObject]@{
    id        = 'map-' + $Name
    folder    = 'Maps'
    fileName  = ($Name + '.pmtiles')
    version   = [System.IO.Path]::GetFileNameWithoutExtension(([uri]$SourceUrl).AbsolutePath)
    url       = $null
    sha256    = $hash
    sizeMb    = [math]::Round($file.Length / 1MB, 1)
    license   = 'ODbL-1.0 (OpenStreetMap contributors) / Protomaps produced work'
    status    = 'local'
    source    = ("Protomaps Basemap $SourceUrl via pmtiles extract --maxzoom=$MaxZoom" + $(if ($BBox) { " --bbox=$BBox" } else { '' }))
}
if ($PassThru.IsPresent) {
    $result
} else {
    $result | ConvertTo-Json -Depth 4 | Write-Output
}
