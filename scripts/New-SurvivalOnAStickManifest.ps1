<#
.SYNOPSIS
    Generates a MANIFEST.sha256 for a Survival on a Stick drive or folder.

.DESCRIPTION
    Recursively hashes files under -Root and writes a sha256sum-style manifest
    (lowercase sha256, two spaces, relative path with forward slashes). Used to
    refresh the drive manifest after payload or documents change and consumed by
    Test-SurvivalOnAStickWriteVerification.ps1.

    By default the manifest covers the **static payload only**: files that ship on
    the drive and are not rewritten while an app runs from it. Paths the drive
    writes about itself (Python byte-code caches, the rebuilt RAG index, launcher
    logs, torrent downloads, app settings/caches) are left out, so a later
    verification is not broken by ordinary use. -Full hashes the whole drive.

    Writes a plain-text scope note next to the manifest (MANIFEST.scope.txt)
    recording the mode used, the excluded patterns and what was skipped.

.PARAMETER Root
    Folder or mounted drive root to hash (for example 'E:\').

.PARAMETER OutputFileName
    Manifest file name written at -Root. Default MANIFEST.sha256.

.PARAMETER ExcludePattern
    Wildcard patterns matched against the relative path and the file name to skip.
    Overrides the built-in list in both modes — the caller then owns the scope.

.PARAMETER Full
    Hash the whole drive: only Windows volume metadata and partial files are
    skipped. Use for an archive record, not for a manifest you intend to
    re-verify after the drive has been used.

.PARAMETER PassThru
    Return the manifest entry objects to the pipeline.

.EXAMPLE
    .\New-SurvivalOnAStickManifest.ps1 -Root E:\

.EXAMPLE
    .\New-SurvivalOnAStickManifest.ps1 -Root E:\ -Full

.NOTES
    Writes the manifest and its scope note. Everything else is read-only.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string]$Root,

    [Parameter()]
    [string]$OutputFileName = 'MANIFEST.sha256',

    [Parameter()]
    [string[]]$ExcludePattern,

    [Parameter()]
    [switch]$Full,

    [Parameter()]
    [switch]$PassThru
)

$ErrorActionPreference = 'Stop'

$resolvedRoot = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Root)
if (-not (Test-Path -LiteralPath $resolvedRoot -PathType Container)) {
    throw "Root folder not found: $resolvedRoot"
}

# Always skipped: Windows volume metadata and in-flight downloads.
$alwaysExcluded = @(
    @{ Pattern = '*System Volume Information*'; Reason = 'Windows volume metadata' }
    @{ Pattern = '*$RECYCLE.BIN*'; Reason = 'Windows Recycle Bin' }
    @{ Pattern = '*.part'; Reason = 'partial download' }
    @{ Pattern = '*.tmp'; Reason = 'temporary file' }
)

# Skipped in the default (static payload) scope: files the drive writes about itself.
$staticScopeExcluded = @(
    @{ Pattern = '*/__pycache__/*'; Reason = 'Python byte-code cache, rewritten whenever Python runs from the drive' }
    @{ Pattern = '*.pyc'; Reason = 'Python byte-code cache' }
    @{ Pattern = '*.pyo'; Reason = 'Python byte-code cache' }
    @{ Pattern = '*.log'; Reason = 'log file written at run time' }
    @{ Pattern = 'Logs/*'; Reason = 'launcher and diagnostic-collector output' }
    @{ Pattern = 'Torrents/Downloads/*'; Reason = 'operator scratch for downloaded torrent content' }
    @{ Pattern = 'Dev/Reference/rag/docs-index.*'; Reason = 'rebuilt RAG search index and its lock file' }
    @{ Pattern = 'Apps/sumatrapdfcache/*'; Reason = 'cache written by running SumatraPDF from /Apps' }
    @{ Pattern = 'Apps/SumatraPDF-settings.txt'; Reason = 'settings written by running SumatraPDF from /Apps' }
    @{ Pattern = 'Vault/*'; Reason = 'VeraCrypt container, rewritten whenever documents are added; integrity inside via DOCUMENTS-MANIFEST.sha256' }
    @{ Pattern = 'Thumbs.db'; Reason = 'Windows Explorer metadata' }
    @{ Pattern = 'desktop.ini'; Reason = 'Windows Explorer metadata' }
    @{ Pattern = '.DS_Store'; Reason = 'macOS Finder metadata' }
)

$exclusions = [System.Collections.Generic.List[object]]::new()
if ($PSBoundParameters.ContainsKey('ExcludePattern')) {
    $scopeDescription = 'custom exclude list (-ExcludePattern)'
    foreach ($pattern in $ExcludePattern) {
        $exclusions.Add(@{ Pattern = $pattern; Reason = 'supplied by the caller' })
    }
} else {
    foreach ($entry in $alwaysExcluded) { $exclusions.Add($entry) }
    if ($Full.IsPresent) {
        $scopeDescription = 'whole drive (-Full)'
    } else {
        $scopeDescription = 'static payload (default)'
        foreach ($entry in $staticScopeExcluded) { $exclusions.Add($entry) }
    }
}

$rootPrefix = if ($resolvedRoot.EndsWith('\')) { $resolvedRoot } else { $resolvedRoot + '\' }
$scopeFileName = [System.IO.Path]::GetFileNameWithoutExtension($OutputFileName) + '.scope.txt'
$entries = [System.Collections.Generic.List[object]]::new()
$skipped = [System.Collections.Generic.List[object]]::new()

$files = @(Get-ChildItem -LiteralPath $resolvedRoot -Recurse -File -Force -ErrorAction SilentlyContinue)
foreach ($file in $files) {
    $relative = ($file.FullName.Substring($rootPrefix.Length)) -replace '\\', '/'
    if ($relative -eq $OutputFileName -or $relative -eq $scopeFileName) {
        continue
    }

    $matched = $null
    foreach ($exclusion in $exclusions) {
        if ($relative -like $exclusion.Pattern -or $file.Name -like $exclusion.Pattern) {
            $matched = $exclusion
            break
        }
    }
    if ($null -ne $matched) {
        $skipped.Add([PSCustomObject]@{ Pattern = $matched.Pattern; RelativePath = $relative })
        continue
    }

    $hash = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
    $entries.Add([PSCustomObject]@{
        Sha256       = $hash
        RelativePath = $relative
        SizeBytes    = [int64]$file.Length
    })
}

$sortedEntries = @($entries | Sort-Object -Property RelativePath)
$lines = @($sortedEntries | ForEach-Object { "$($_.Sha256)  $($_.RelativePath)" })
$manifestPath = Join-Path $resolvedRoot $OutputFileName

if ($lines.Count -gt 0) {
    $lines | Set-Content -LiteralPath $manifestPath -Encoding UTF8
} else {
    Set-Content -LiteralPath $manifestPath -Value '' -Encoding UTF8
}

$scopePath = Join-Path $resolvedRoot $scopeFileName
$scopeLines = [System.Collections.Generic.List[string]]::new()
$scopeLines.Add('Survival on a Stick manifest scope')
$scopeLines.Add('')
$scopeLines.Add("Root        : $resolvedRoot")
$scopeLines.Add("Manifest    : $OutputFileName")
$scopeLines.Add("Scope       : $scopeDescription")
$scopeLines.Add("Generated   : $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') local")
$scopeLines.Add("Entries     : $($sortedEntries.Count) hashed, $($skipped.Count) files skipped by the exclude patterns")
$scopeLines.Add('')
$scopeLines.Add('Excluded (deliberately not hashed):')
foreach ($exclusion in $exclusions) {
    $scopeLines.Add(("  {0,-34} {1}" -f $exclusion.Pattern, $exclusion.Reason))
}
$skippedGroups = @($skipped | Group-Object -Property Pattern | Sort-Object -Property Name)
if ($skippedGroups.Count -gt 0) {
    $scopeLines.Add('')
    $scopeLines.Add('Files skipped in this run:')
    foreach ($group in $skippedGroups) {
        $scopeLines.Add(("  {0,-34} {1}" -f $group.Name, $group.Count))
    }
}
$scopeLines.Add('')
$scopeLines.Add('Verify:')
$scopeLines.Add('  Test-SurvivalOnAStickWriteVerification.ps1 -DriveLetter <X>            hash every listed file (slow: reads the whole payload)')
$scopeLines.Add('  Test-SurvivalOnAStickWriteVerification.ps1 -DriveLetter <X> -SkipHash  presence only (fast)')
$scopeLines.Add('  any sha256sum reader: sha256sum -c MANIFEST.sha256')
$scopeLines.Add('')
$scopeLines.Add('Files added or changed outside the manifest (app settings, caches, logs, downloads)')
$scopeLines.Add('are expected on a used drive and do not fail verification. A listed file that is')
$scopeLines.Add('missing or hashes differently is real damage: restore it from the source.')
$scopeLines | Set-Content -LiteralPath $scopePath -Encoding UTF8

Write-Output ("Wrote {0} entries to {1} (scope: {2}; {3} files skipped — see {4})" -f $sortedEntries.Count, $manifestPath, $scopeDescription, $skipped.Count, $scopeFileName)

if ($PassThru.IsPresent) {
    $sortedEntries
}
