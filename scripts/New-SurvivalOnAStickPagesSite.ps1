<#
.SYNOPSIS
    Builds the GitHub Pages browser view of the offline content (content/).

.DESCRIPTION
    Copies content/ into an output folder and writes an index.html that links every
    HTML page (except index.html) grouped by folder, using each page's <title>.
    content/, the payload manifest and the drive layout are not changed; the drive
    keeps its README.html files.

    Used by .github/workflows/pages.yml. The output folder is replaced on each run.

.PARAMETER RepoPath
    Repository root. Default: the parent folder of scripts/.

.PARAMETER OutputPath
    Folder to write the site into. Default: <repo>/payload/pages-site (gitignored).
    Must not be content/ or contain the repository.

.EXAMPLE
    .\New-SurvivalOnAStickPagesSite.ps1 -OutputPath .\_site

.NOTES
    Read-only for content/; writes only under OutputPath.
#>
[CmdletBinding()]
param(
    [Parameter()]
    [string]$RepoPath = (Split-Path -Parent $PSScriptRoot),

    [Parameter()]
    [string]$OutputPath
)

$ErrorActionPreference = 'Stop'

$repoRoot = [System.IO.Path]::GetFullPath($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($RepoPath)).TrimEnd('\', '/')
$contentDirectory = [System.IO.Path]::GetFullPath((Join-Path $repoRoot 'content')).TrimEnd('\', '/')
if ([string]::IsNullOrWhiteSpace($OutputPath)) { $OutputPath = Join-Path (Join-Path $repoRoot 'payload') 'pages-site' }
$siteDirectory = [System.IO.Path]::GetFullPath($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputPath)).TrimEnd('\', '/')

if (-not (Test-Path -LiteralPath $contentDirectory -PathType Container)) {
    throw "content folder not found: $contentDirectory"
}

$separator = [System.IO.Path]::DirectorySeparatorChar
if ($siteDirectory.Length -le 3 -or
    $siteDirectory -eq $repoRoot -or
    $siteDirectory -eq $contentDirectory -or
    $siteDirectory.StartsWith($contentDirectory + $separator, [System.StringComparison]::OrdinalIgnoreCase) -or
    $contentDirectory.StartsWith($siteDirectory + $separator, [System.StringComparison]::OrdinalIgnoreCase) -or
    $repoRoot.StartsWith($siteDirectory + $separator, [System.StringComparison]::OrdinalIgnoreCase)) {
    throw "OutputPath must be a dedicated folder outside content/ and must not contain the repository: $siteDirectory"
}

if (Test-Path -LiteralPath $siteDirectory) {
    Remove-Item -LiteralPath $siteDirectory -Recurse -Force
}
New-Item -ItemType Directory -Path $siteDirectory -Force | Out-Null

foreach ($entry in Get-ChildItem -LiteralPath $contentDirectory -Force) {
    if ($entry.Name.StartsWith('.')) { continue }
    Copy-Item -LiteralPath $entry.FullName -Destination $siteDirectory -Recurse -Force
}

$pages = @(
    Get-ChildItem -LiteralPath $siteDirectory -Recurse -File -Filter '*.html' |
        Where-Object { $_.Name -ne 'index.html' } |
        ForEach-Object {
            $relativePath = $_.FullName.Substring($siteDirectory.Length).TrimStart('\', '/')
            $relativePosix = $relativePath.Replace('\', '/')
            $directory = [System.IO.Path]::GetDirectoryName($relativePath)
            if ([string]::IsNullOrEmpty($directory)) { $directory = '.' }
            $title = $null
            $raw = Get-Content -LiteralPath $_.FullName -Raw
            if ($raw -match '(?is)<title>\s*(.*?)\s*</title>') {
                $title = [System.Net.WebUtility]::HtmlDecode($Matches[1]).Trim()
            }
            if ([string]::IsNullOrWhiteSpace($title)) { $title = $_.Name }
            [PSCustomObject]@{
                Directory    = $directory.Replace('\', '/')
                RelativePath = $relativePosix
                FileName     = $_.Name
                Title        = $title
                IsReadme     = ($_.Name -ieq 'README.html')
            }
        }
)

$html = [System.Text.StringBuilder]::new()
[void]$html.AppendLine('<!doctype html>')
[void]$html.AppendLine('<html lang="en">')
[void]$html.AppendLine('<head>')
[void]$html.AppendLine('  <meta charset="utf-8" />')
[void]$html.AppendLine('  <meta name="viewport" content="width=device-width, initial-scale=1" />')
[void]$html.AppendLine('  <title>Survival on a Stick — offline content</title>')
[void]$html.AppendLine('  <style>')
[void]$html.AppendLine('    :root { color-scheme: light; }')
[void]$html.AppendLine('    body { font-family: Segoe UI, Arial, sans-serif; margin: 20px auto; max-width: 1100px; color: #1b1b1b; background: #fff; line-height: 1.4; }')
[void]$html.AppendLine('    h1 { margin: 0 0 4px; }')
[void]$html.AppendLine('    h2 { margin: 22px 0 6px; border-bottom: 1px solid #aaa; padding-bottom: 3px; }')
[void]$html.AppendLine('    .sub { color: #444; margin: 0 0 12px; }')
[void]$html.AppendLine('    .notice { border: 2px solid #06c; border-radius: 6px; padding: 8px 10px; margin: 10px 0 16px; background: #f4f8ff; }')
[void]$html.AppendLine('    ul { padding-left: 20px; }')
[void]$html.AppendLine('    li { margin: 5px 0; }')
[void]$html.AppendLine('    code { font-family: Consolas, "Courier New", monospace; font-size: 13px; background: #f4f4f4; padding: 0 3px; border-radius: 3px; }')
[void]$html.AppendLine('    .file { color: #555; margin-left: 8px; }')
[void]$html.AppendLine('  </style>')
[void]$html.AppendLine('</head>')
[void]$html.AppendLine('<body>')
[void]$html.AppendLine('  <h1>Survival on a Stick — offline content</h1>')
[void]$html.AppendLine('  <p class="sub">Browser view of the HTML guides authored in the repository''s <code>content/</code> folder. The same files are copied to the drive, where they open locally from <code>README.html</code>.</p>')
[void]$html.AppendLine('  <div class="notice">')
[void]$html.AppendLine('    <strong>Note.</strong> This site is a convenience mirror generated from <code>content/</code> by GitHub Actions. Some guides describe files that live on the drive only (ZIM archives, apps, models, maps); those links are shown as text in the guides. The drive itself needs no network access.')
[void]$html.AppendLine('  </div>')

foreach ($group in ($pages | Group-Object Directory | Sort-Object Name)) {
    $folderLabel = if ($group.Name -eq '.') { 'Top level' } else { $group.Name }
    [void]$html.AppendLine(('  <h2>{0}</h2>' -f [System.Net.WebUtility]::HtmlEncode($folderLabel)))
    [void]$html.AppendLine('  <ul>')
    foreach ($page in ($group.Group | Sort-Object @{ Expression = 'IsReadme'; Descending = $true }, Title)) {
        $href = (($page.RelativePath -split '/') | ForEach-Object { [System.Uri]::EscapeDataString($_) }) -join '/'
        $escapedHref = [System.Net.WebUtility]::HtmlEncode($href)
        $escapedTitle = [System.Net.WebUtility]::HtmlEncode($page.Title)
        $escapedPath = [System.Net.WebUtility]::HtmlEncode($page.RelativePath)
        [void]$html.AppendLine(('    <li><a href="{0}">{1}</a><span class="file"><code>{2}</code></span></li>' -f $escapedHref, $escapedTitle, $escapedPath))
    }
    [void]$html.AppendLine('  </ul>')
}

[void]$html.AppendLine('  <p class="sub">Source: <a href="https://github.com/underestimatedPsychic/survival-on-a-stick/tree/main/content">content/ in the Survival on a Stick repository</a>. Original Survival on a Stick content is CC0-1.0.</p>')
[void]$html.AppendLine('</body>')
[void]$html.AppendLine('</html>')

Set-Content -LiteralPath (Join-Path $siteDirectory 'index.html') -Value $html.ToString() -Encoding UTF8
Write-Verbose ("Built GitHub Pages site with {0} page(s) in {1}" -f $pages.Count, $siteDirectory)
