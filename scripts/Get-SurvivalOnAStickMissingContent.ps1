<#
.SYNOPSIS
    Lists the Survival on a Stick content the scripts cannot fetch or redistribute.

.DESCRIPTION
    Read-only report for anyone building their own drive from this repository.
    Combines the payload manifest with scripts/SurvivalOnAStick.SuggestedContent.json and
    prints, per section:

      - Supplied by you    : manifest items with status 'operator-supplied' plus
                             content with no manifest item (ebooks) - why it is not
                             in the repository, suggested content and actions;
      - Built locally      : manifest items with status 'local' (New-SurvivalOnAStickLocalAsset.ps1);
      - Download could need a browser : items with status 'pinned-no-checksum' or pending;
      - Suggested additions: optional content and actions.

    Nothing is downloaded or written. See docs/operator-supplied.md for the same
    information with links and the rebuild sequence.

.PARAMETER ManifestPath
    Payload manifest JSON. Defaults to scripts/SurvivalOnAStick.PayloadManifest.json.

.PARAMETER SuggestedContentPath
    Suggested content JSON. Defaults to scripts/SurvivalOnAStick.SuggestedContent.json.

.PARAMETER PassThru
    Return the report entries to the pipeline instead of text.

.EXAMPLE
    .\Get-SurvivalOnAStickMissingContent.ps1

.NOTES
    Read-only. Writes nothing and touches no drive.
#>
[CmdletBinding()]
param(
    [Parameter()]
    [string]$ManifestPath,

    [Parameter()]
    [string]$SuggestedContentPath,

    [Parameter()]
    [switch]$PassThru
)

$ErrorActionPreference = 'Stop'

$scriptRoot = $PSScriptRoot
if ([string]::IsNullOrWhiteSpace($scriptRoot)) { $scriptRoot = Split-Path -Parent $MyInvocation.MyCommand.Path }
if ([string]::IsNullOrWhiteSpace($ManifestPath)) { $ManifestPath = Join-Path $scriptRoot 'SurvivalOnAStick.PayloadManifest.json' }
if ([string]::IsNullOrWhiteSpace($SuggestedContentPath)) { $SuggestedContentPath = Join-Path $scriptRoot 'SurvivalOnAStick.SuggestedContent.json' }

$resolvedManifest = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($ManifestPath)
$resolvedSuggested = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($SuggestedContentPath)
if (-not (Test-Path -LiteralPath $resolvedManifest -PathType Leaf)) { throw "Manifest not found: $resolvedManifest" }
if (-not (Test-Path -LiteralPath $resolvedSuggested -PathType Leaf)) { throw "Suggested content list not found: $resolvedSuggested" }

$manifest = Get-Content -LiteralPath $resolvedManifest -Raw | ConvertFrom-Json
$suggested = Get-Content -LiteralPath $resolvedSuggested -Raw | ConvertFrom-Json

$operatorItems = @($manifest.items | Where-Object { [string]$_.status -eq 'operator-supplied' })
$localItems = @($manifest.items | Where-Object { [string]$_.status -eq 'local' })
$manualItems = @($manifest.items | Where-Object { [string]$_.status -in @('pinned-no-checksum', 'pending-pin', 'pending-selection') })

$entries = [System.Collections.Generic.List[object]]::new()
$coveredIds = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)

foreach ($entry in @($suggested.supplied)) {
    $manifestIds = @($entry.manifestIds | Where-Object { $_ })
    foreach ($manifestId in $manifestIds) { [void]$coveredIds.Add([string]$manifestId) }
    $drivePath = [string]$entry.drivePath
    if ([string]::IsNullOrWhiteSpace($drivePath)) {
        $matched = @($operatorItems | Where-Object { $manifestIds -contains [string]$_.id }) | Select-Object -First 1
        if ($matched) { $drivePath = ([string]$matched.folder) + '/' + ([string]$matched.fileName) }
    }
    $entries.Add([PSCustomObject]@{
        Kind      = 'Supplied'
        Id        = [string]$entry.id
        Title     = [string]$entry.title
        Path      = $drivePath
        Why       = [string]$entry.why
        Suggested = @($entry.suggested)
        Actions   = @($entry.actions)
    })
}

foreach ($item in $operatorItems) {
    if ($coveredIds.Contains([string]$item.id)) { continue }
    $entries.Add([PSCustomObject]@{
        Kind      = 'Supplied'
        Id        = [string]$item.id
        Title     = [string]$item.id
        Path      = (([string]$item.folder) + '/' + ([string]$item.fileName))
        Why       = [string]$item.notes
        Suggested = @()
        Actions   = @('Add an entry for this item to scripts/SurvivalOnAStick.SuggestedContent.json and docs/operator-supplied.md.')
    })
}

foreach ($item in $localItems) {
    $entries.Add([PSCustomObject]@{
        Kind      = 'Local'
        Id        = [string]$item.id
        Title     = [string]$item.fileName
        Path      = (([string]$item.folder) + '/' + ([string]$item.fileName))
        Why       = 'Status local - not downloaded as-is and never committed; built from the staged downloads.'
        Suggested = @()
        Actions   = @('.\scripts\New-SurvivalOnAStickLocalAsset.ps1 -ItemId ' + [string]$item.id + ' -Apply')
    })
}

foreach ($item in $manualItems) {
    $detail = if ($item.notes) { [string]$item.notes } else { 'No recorded checksum; verify the download against the publisher yourself.' }
    $suggestedLines = @()
    if ($item.url) { $suggestedLines += ('Download from: ' + [string]$item.url) }
    $entries.Add([PSCustomObject]@{
        Kind      = 'ManualDownload'
        Id        = [string]$item.id
        Title     = [string]$item.fileName
        Path      = (([string]$item.folder) + '/' + ([string]$item.fileName))
        Why       = $detail
        Suggested = $suggestedLines
        Actions   = @()
    })
}

foreach ($entry in @($suggested.optional)) {
    $entries.Add([PSCustomObject]@{
        Kind      = 'Optional'
        Id        = [string]$entry.id
        Title     = [string]$entry.title
        Path      = ''
        Why       = ''
        Suggested = @($entry.suggested)
        Actions   = @($entry.actions)
    })
}

function Write-SurvivalOnAStickReportSection {
    param(
        [Parameter(Mandatory)][string]$Heading,
        [Parameter(Mandatory)][string]$Kind
    )
    $sectionEntries = @($entries | Where-Object { $_.Kind -eq $Kind })
    if ($sectionEntries.Count -eq 0) { return }
    Write-Output ('=== ' + $Heading + ' ===')
    foreach ($entry in $sectionEntries) {
        Write-Output ("{0}  ->  {1}" -f $entry.Id, $entry.Path)
        if ($entry.Title -and $entry.Title -ne $entry.Id) { Write-Output ("  " + $entry.Title) }
        if ($entry.Why) { Write-Output ("  Why: " + $entry.Why) }
        if ($entry.Suggested.Count -gt 0) {
            Write-Output '  Suggested content:'
            foreach ($line in $entry.Suggested) { Write-Output ("    - " + $line) }
        }
        if ($entry.Actions.Count -gt 0) {
            Write-Output '  Actions:'
            foreach ($line in $entry.Actions) { Write-Output ("    - " + $line) }
        }
    }
    Write-Output ''
}

if (-not $PassThru.IsPresent) {
    Write-Output 'Survival on a Stick - content the scripts cannot fetch or redistribute'
    Write-Output ''
    Write-SurvivalOnAStickReportSection -Heading 'Supplied by you (cannot be redistributed)' -Kind 'Supplied'
    Write-SurvivalOnAStickReportSection -Heading 'Built locally by the scripts (status: local)' -Kind 'Local'
    Write-SurvivalOnAStickReportSection -Heading 'Download with no recorded checksum (a browser may be needed)' -Kind 'ManualDownload'
    Write-SurvivalOnAStickReportSection -Heading 'Suggested optional content and actions' -Kind 'Optional'
    Write-Output 'See docs/operator-supplied.md for links, context and the rebuild sequence.'
}

if ($PassThru.IsPresent) {
    $entries
}
