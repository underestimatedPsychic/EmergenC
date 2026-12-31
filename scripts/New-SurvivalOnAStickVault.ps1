<#
.SYNOPSIS
    Survival on a Stick Stage 9 helper - create the VeraCrypt vault container and back up its volume headers.

.DESCRIPTION
    Creates <drive>:\Vault\SurvivalOnAStick-Vault.hc with VeraCrypt Format, then copies the two
    64 KB header areas (primary at offset 0, embedded backup at the end of the container)
    into a dated folder with a README recording the geometry.

    Interactive: the container size and the passphrase are asked for at the prompt, so
    the passphrase is never stored by this script. -DryRun resolves and prints the plan
    and stops before the passphrase prompt.

    A container cannot be shrunk later; it can be grown with VeraCryptExpander-x64.exe
    (elevated, NTFS only) - which rewrites both headers, so the header backup must be
    taken again after an expansion.

    The drive's /Recovery/VeraCrypt/VeraCrypt.Portable.1.26.31.exe is an extractor, not
    a single binary: run it once (interactively) and point -FormatExe at the extracted
    'VeraCrypt Format-x64.exe'.

.PARAMETER DriveLetter
    Drive letter of the mounted Survival on a Stick exFAT volume, for example 'D' or 'D:'.

.PARAMETER ContainerPath
    Full path to the container, overriding -DriveLetter + -FileName.

.PARAMETER FileName
    Container file name inside <drive>:\Vault. Default SurvivalOnAStick-Vault.hc.

.PARAMETER Size
    Container size: 15, 15G, 15000M or 25000000000B (a bare number is GB). Omitted ->
    the script asks. The plan's range is 10-25 GB.

.PARAMETER FormatExe
    Path to 'VeraCrypt Format-x64.exe'. Omitted -> searched in %ProgramFiles%\VeraCrypt
    and on PATH.

.PARAMETER HeaderBackupFolder
    Where the dated header-backup folder is written. Default vault-header-backup\ under
    the repository root (gitignored). Copy it to a different device than the drive.

.PARAMETER AllowOutOfRange
    Accept a size outside the plan's 10-25 GB range without asking.

.PARAMETER DryRun
    Resolve the plan and print it; create nothing.

.PARAMETER PassThru
    Return a result object to the pipeline.

.EXAMPLE
    pwsh -File .\scripts\New-SurvivalOnAStickVault.ps1 -DriveLetter D -DryRun

.EXAMPLE
    pwsh -File .\scripts\New-SurvivalOnAStickVault.ps1 -DriveLetter D -FormatExe C:\veracrypt\VeraCrypt\VeraCrypt Format-x64.exe

.NOTES
    Writes the container and the header-backup folder only. Safety contract: docs/safety.md.
#>
[CmdletBinding()]
param(
    [Parameter()]
    [string]$DriveLetter,

    [Parameter()]
    [string]$ContainerPath,

    [Parameter()]
    [string]$FileName = 'SurvivalOnAStick-Vault.hc',

    [Parameter()]
    [string]$Size,

    [Parameter()]
    [string]$FormatExe,

    [Parameter()]
    [string]$HeaderBackupFolder,

    [Parameter()]
    [switch]$AllowOutOfRange,

    [Parameter()]
    [switch]$DryRun,

    [Parameter()]
    [switch]$PassThru
)

$ErrorActionPreference = 'Stop'

if (-not $ContainerPath) {
    if (-not $DriveLetter) { throw 'Give -DriveLetter (the mounted Survival on a Stick volume) or -ContainerPath.' }
    $letter = $DriveLetter.Trim().TrimEnd(':').ToUpperInvariant()
    if ($letter -notmatch '^[A-Z]$') { throw "Drive letter must be one letter (got '$DriveLetter')." }
    $ContainerPath = "${letter}:\Vault\$FileName"
}

$containerFull = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($ContainerPath)
$vaultDir = Split-Path -Parent $containerFull
if (-not $vaultDir) { throw "Bad container path: $ContainerPath" }
if (-not (Test-Path -LiteralPath $vaultDir -PathType Container)) {
    throw "Vault folder not found: $vaultDir (the drive layout must exist first)."
}
if (Test-Path -LiteralPath $containerFull) { throw "Container already exists, refusing to touch it: $containerFull" }

$containerRoot = [System.IO.Path]::GetPathRoot($containerFull)
$driveName = $containerRoot.TrimEnd(':\')
if (-not $driveName) { throw "Cannot determine the drive for $containerFull" }
$freeBytes = (Get-PSDrive -Name $driveName).Free

function Resolve-VaultSizeBytes {
    param([string]$Text)

    $m = [regex]::Match($Text.Trim(), '^(\d+)\s*([KMGT])?([Bb])?$', 'IgnoreCase')
    if (-not $m.Success) {
        throw "Size must be a whole number with an optional unit - 15G, 15000M or 25000000000B; a bare number means GB (got '$Text')."
    }
    $n = [int64]$m.Groups[1].Value
    # bare number = GB (what an operator typing "10" means); bytes need the B suffix
    $unit = if ($m.Groups[2].Success) { $m.Groups[2].Value.ToUpperInvariant() } elseif ($m.Groups[3].Success) { 'B' } else { 'G' }
    switch ($unit) {
        'K' { $n * 1024 }
        'M' { $n * 1024 * 1024 }
        'G' { $n * 1024 * 1024 * 1024 }
        'T' { $n * 1024 * 1024 * 1024 * 1024 }
        default { $n }
    }
}

function Format-VaultSizeLabel {
    param([int64]$Bytes)

    if ($Bytes % 1GB -eq 0) { return ('{0}G' -f [int64]($Bytes / 1GB)) }
    if ($Bytes % 1MB -eq 0) { return ('{0}M' -f [int64]($Bytes / 1MB)) }
    return ('{0}' -f $Bytes)
}

# --- size: -Size, or ask; the plan's range is 10-25 GB ---
Write-Output '=== Sizing the vault container ==='
Write-Output '  The container can be GROWN later (VeraCryptExpander-x64.exe, elevated, NTFS only)'
Write-Output '  but never shrunk, so pick generously.'
Write-Output ("  Drive {0}: has {1} GB free." -f $driveName, [math]::Round($freeBytes / 1GB, 0))
Write-Output '  10-25 GB per the plan; a bare number means GB (10 = 10 GB, 15000M = 15 GB, 25000000000B = bytes).'

$asked = $false
if ($Size) {
    $sizeText = $Size
} else {
    $asked = $true
    $sizeText = Read-Host -Prompt '  Container size [15G]'
    if ([string]::IsNullOrWhiteSpace($sizeText)) { $sizeText = '15G' }
}

$sizeBytes = Resolve-VaultSizeBytes -Text $sizeText
$sizeGb = $sizeBytes / 1GB
if ($sizeBytes -lt 1GB) {
    throw ("{0} bytes is not a usable vault - type the size in GB, e.g. 15 (or 15G)." -f $sizeBytes)
}
if ($sizeBytes -gt ($freeBytes - 1GB)) {
    throw ("{0:n1} GB does not fit: {1}: has {2:n1} GB free and the drive must keep headroom." -f $sizeGb, $driveName, ($freeBytes / 1GB))
}
if ($sizeGb -lt 10 -or $sizeGb -gt 25) {
    Write-Output ("  NOTE: {0:n1} GB is outside the plan's 10-25 GB range (documents + margin)." -f $sizeGb)
    if ($AllowOutOfRange.IsPresent) {
        Write-Output '  -AllowOutOfRange given: continuing.'
    } elseif ($asked) {
        $ok = Read-Host -Prompt '  Continue with this size anyway? [y/N]'
        if ($ok -notmatch '^(y|yes)$') { throw 'Aborted: pick a size between 10G and 25G.' }
    } else {
        throw 'Size is outside the plan 10-25 GB range; pass -AllowOutOfRange to accept it.'
    }
}
$sizeLabel = Format-VaultSizeLabel -Bytes $sizeBytes
Write-Output ("  -> {0} ({1:n1} GB, {2} bytes); creating it writes that much, ~{3:n0} min at ~37 MB/s." -f $sizeLabel, $sizeGb, $sizeBytes, ($sizeGb * 1024 / 37 / 60))

# --- locate VeraCrypt Format ---
if (-not $FormatExe) {
    $candidates = @(
        (Join-Path $env:ProgramFiles 'VeraCrypt\VeraCrypt Format-x64.exe'),
        (Join-Path $env:ProgramFiles 'VeraCrypt\VeraCrypt Format.exe'),
        (Join-Path $env:ProgramFiles 'VeraCrypt\VeraCrypt Format-x86.exe')
    )
    foreach ($candidate in $candidates) {
        if (Test-Path -LiteralPath $candidate -PathType Leaf) { $FormatExe = $candidate; break }
    }
    if (-not $FormatExe) {
        foreach ($commandName in @('VeraCrypt Format-x64.exe', 'VeraCrypt Format.exe')) {
            $cmd = Get-Command -Name $commandName -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($cmd) { $FormatExe = $cmd.Source; break }
        }
    }
}
if (-not $FormatExe) {
    throw 'VeraCrypt Format not found. Extract /Recovery/VeraCrypt/VeraCrypt.Portable.1.26.31.exe once (run it interactively) and pass -FormatExe <path to VeraCrypt Format-x64.exe>.'
}
if (-not (Test-Path -LiteralPath $FormatExe -PathType Leaf)) { throw "VeraCrypt Format not found: $FormatExe" }

if (-not $HeaderBackupFolder) {
    $repoRoot = Split-Path -Parent $PSScriptRoot
    $HeaderBackupFolder = Join-Path $repoRoot 'vault-header-backup'
}

Write-Output ''
Write-Output '=== Create the vault container ==='
Write-Output ("  Container : {0}" -f $containerFull)
Write-Output ("  Size      : {0}  ({1:n1} GB, {2} bytes)" -f $sizeLabel, $sizeGb, $sizeBytes)
Write-Output ("  Parameters: AES / SHA-512 / NTFS (VeraCrypt Format {0})" -f (Split-Path -Leaf $FormatExe))
Write-Output '  Use a long passphrase (a phrase, not a password). Avoid double quotes in it.'
Write-Output '  Write it down off this drive NOW - losing it loses the vault.'

if ($DryRun.IsPresent) {
    Write-Output ''
    Write-Output ("DRY RUN - nothing created. Would create {0} at {1}" -f $sizeLabel, $containerFull)
    return
}

$p1 = Read-Host -Prompt '  Passphrase' -AsSecureString
$p2 = Read-Host -Prompt '  Confirm passphrase' -AsSecureString
$secret = [Runtime.InteropServices.Marshal]::PtrToStringBSTR([Runtime.InteropServices.Marshal]::SecureStringToBSTR($p1))
$confirm = [Runtime.InteropServices.Marshal]::PtrToStringBSTR([Runtime.InteropServices.Marshal]::SecureStringToBSTR($p2))
$p1 = $null; $p2 = $null
if ($secret -ne $confirm) { throw 'Passphrases do not match.' }
if ($secret.Length -lt 16) { throw 'Use at least 16 characters.' }
if ($secret -match '"') { throw 'Remove the double quote character from the passphrase.' }

Write-Output ''
Write-Output ("Creating {0} of container data (writes the whole container; ~{1:n0} min at ~37 MB/s)..." -f $sizeLabel, ($sizeGb * 1024 / 37 / 60))
$stopwatch = [Diagnostics.Stopwatch]::StartNew()
# Everything with a possible space is quoted - an unquoted passphrase with spaces is
# split into extra arguments, VeraCrypt raises a dialog, and when that dialog is
# dismissed it exits 0 having created nothing.
$argString = ('/create "{0}" /size {1} /password "{2}" /hash sha512 /encryption AES /filesystem NTFS /silent /force' -f $containerFull, $sizeLabel, $secret)
$fmtOut = Join-Path $env:TEMP 'survival-on-a-stick-vault-format-out.txt'
$fmtErr = Join-Path $env:TEMP 'survival-on-a-stick-vault-format-err.txt'
Remove-Item -LiteralPath $fmtOut, $fmtErr -ErrorAction SilentlyContinue
$format = Start-Process -FilePath $FormatExe -ArgumentList $argString -PassThru -Wait -NoNewWindow -RedirectStandardOutput $fmtOut -RedirectStandardError $fmtErr
$stopwatch.Stop()
$secret = $null; $confirm = $null
Write-Output ("  Format exit = {0}   elapsed = {1:n1} min" -f $format.ExitCode, $stopwatch.Elapsed.TotalMinutes)
if ($format.ExitCode -ne 0) { throw "VeraCrypt Format failed with exit code $($format.ExitCode)" }
if (-not (Test-Path -LiteralPath $containerFull)) {
    $hint = 'Check the passphrase: double quotes and a trailing backslash cannot be carried on the command line.'
    $text = @(Get-Content -LiteralPath $fmtOut, $fmtErr -ErrorAction SilentlyContinue | Where-Object { $_.Trim() }) -join "`n"
    if ($text) { $hint = "VeraCrypt said:`n$text`n$hint" }
    throw ("Container not found after format: {0}`n{1}" -f $containerFull, $hint)
}

$item = Get-Item -LiteralPath $containerFull
Write-Output ("  Container created: {0} bytes ({1:n2} GiB)" -f $item.Length, ($item.Length / 1GB))
if ($item.Length -lt ($sizeBytes * 0.9)) {
    throw ("Container is only {0} bytes, expected about {1} - remove it and retry (the format did not finish)." -f $item.Length, $sizeBytes)
}

Write-Output ''
Write-Output 'Backing up the two 64 KB header areas...'
$stamp = Get-Date -Format 'yyyy-MM-dd-HHmm'
$backupDir = Join-Path $HeaderBackupFolder ("SurvivalOnAStick-Vault-header-$stamp")
New-Item -ItemType Directory -Path $backupDir -Force | Out-Null
$headerBytes = 65536
$stream = [IO.File]::OpenRead($containerFull)
try {
    $primaryBytes = New-Object byte[] $headerBytes
    [void]$stream.Read($primaryBytes, 0, $headerBytes)
    $stream.Seek(-$headerBytes, [IO.SeekOrigin]::End) | Out-Null
    $tailBytes = New-Object byte[] $headerBytes
    [void]$stream.Read($tailBytes, 0, $headerBytes)
} finally { $stream.Close() }
$primaryPath = Join-Path $backupDir 'SurvivalOnAStick-Vault-primary-header.bin'
$tailPath = Join-Path $backupDir 'SurvivalOnAStick-Vault-tail-header.bin'
[IO.File]::WriteAllBytes($primaryPath, $primaryBytes)
[IO.File]::WriteAllBytes($tailPath, $tailBytes)
Set-Content -LiteralPath (Join-Path $backupDir 'README.txt') -Value @(
    'Survival on a Stick VeraCrypt volume header backup'
    "Container : $containerFull  ($($item.Length) bytes)"
    "Created   : $(Get-Date -Format o)"
    "Size      : $sizeLabel  ($sizeGb GB, $sizeBytes bytes) - the geometry these headers describe"
    ''
    'primary = bytes 0..65535 of the container (the primary volume header)'
    'tail    = the last 65536 bytes (the embedded backup header)'
    ''
    'These files are NOT secret by themselves - they are useless without the passphrase -'
    'but they are the only way to recover the vault if the header is overwritten.'
    'Copy them to a DIFFERENT physical device than the Survival on a Stick drive (small USB stick,'
    'encrypted cloud folder). Paper printing is not practical: 64 KB of binary.'
    ''
    'Restore (only on a damaged container, never to edit a healthy one):'
    '  copy the bytes back - primary to offset 0, tail to the end of the container -'
    '  see docs/rehearsal-report.md findings 18-19 and docs/test-plan.md E3-E5.'
    ''
    'IF YOU EXPAND THE CONTAINER LATER (VeraCryptExpander-x64.exe, elevated, NTFS only):'
    '  expansion rewrites both headers and moves the backup header to the new end of'
    '  the file, so THIS BACKUP BECOMES STALE. Take a fresh pair from the expanded'
    '  container (primary at offset 0, tail at the new end) and keep both, labelled'
    '  with their sizes.'
) -Encoding UTF8

$primaryHash = (Get-FileHash -LiteralPath $primaryPath -Algorithm SHA256).Hash
$tailHash = (Get-FileHash -LiteralPath $tailPath -Algorithm SHA256).Hash
Write-Output ("  {0}  ({1} bytes, sha256 {2})" -f $primaryPath, $headerBytes, $primaryHash)
Write-Output ("  {0}  ({1} bytes, sha256 {2})" -f $tailPath, $headerBytes, $tailHash)

Write-Output ''
Write-Output 'Next:'
Write-Output ("  1. Copy {0} to a DIFFERENT device than the Survival on a Stick drive." -f $backupDir)
Write-Output '     (paper cannot carry 64 KB of binary; paper is for the passphrase only)'
Write-Output '  2. Write the passphrase down somewhere safe, off the drive.'
Write-Output '  3. Mount it elevated, copy documents with Copy-SurvivalOnAStickDocuments.ps1 -Apply, then'
Write-Output '     unmount it again; check it with Test-SurvivalOnAStickVault.ps1.'
Write-Output '  4. The container is left unmounted - the default state.'

if ($PassThru.IsPresent) {
    [PSCustomObject]@{
        Container    = $containerFull
        SizeBytes    = $item.Length
        SizeLabel    = $sizeLabel
        BackupFolder = $backupDir
        PrimarySha256 = $primaryHash
        TailSha256    = $tailHash
    }
}
