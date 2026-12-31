<#
.SYNOPSIS
    Survival on a Stick Stage 9 helper - unlock the vault, check its contents, lock it again.

.DESCRIPTION
    Proof-of-restore check for the real vault: unlocks <drive>:\Vault\SurvivalOnAStick-Vault.hc
    with the passphrase you type, lists what is inside, verifies
    DOCUMENTS-MANIFEST.sha256 when Copy-SurvivalOnAStickDocuments.ps1 has written one, and
    unmounts the container again. Never writes into the vault and never stores the
    passphrase.

    -MountedRoot skips mount/unmount and inspects a folder you mounted yourself (in the
    VeraCrypt window): no elevation and no passphrase needed, so the document check can
    be run on its own.

    Mounting needs an elevated PowerShell: VeraCrypt installs its driver on the first
    mount. VeraCrypt's Windows CLI has no stdin password option, so the passphrase is
    passed with /p - the only scripting path VeraCrypt offers on Windows.

.PARAMETER DriveLetter
    Drive letter of the mounted Survival on a Stick exFAT volume, for example 'D' or 'D:'.

.PARAMETER ContainerPath
    Full path to the container, overriding -DriveLetter + -FileName.

.PARAMETER FileName
    Container file name inside <drive>:\Vault. Default SurvivalOnAStick-Vault.hc.

.PARAMETER MountLetter
    Letter to mount the container on. Default V.

.PARAMETER VeraCryptExe
    Path to 'VeraCrypt-x64.exe'. Omitted -> searched in %ProgramFiles%\VeraCrypt and PATH.

.PARAMETER MountedRoot
    An already-mounted vault root (for example 'V:\'). Skips mount/unmount, elevation
    and the passphrase prompt.

.PARAMETER SkipHash
    Check that the document files exist but do not compute SHA-256 (fast).

.PARAMETER PassThru
    Returns the verdict object to the pipeline.

.EXAMPLE
    pwsh -File .\scripts\Test-SurvivalOnAStickVault.ps1 -DriveLetter D

.EXAMPLE
    pwsh -File .\scripts\Test-SurvivalOnAStickVault.ps1 -MountedRoot V:\

.NOTES
    Read-only: it unlocks the container, reads, and locks it again. Safety contract: docs/safety.md.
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
    [string]$MountLetter = 'V',

    [Parameter()]
    [string]$VeraCryptExe,

    [Parameter()]
    [string]$MountedRoot,

    [Parameter()]
    [switch]$SkipHash,

    [Parameter()]
    [switch]$PassThru
)

$ErrorActionPreference = 'Stop'

$checks = [System.Collections.Generic.List[object]]::new()
function Add-Check {
    param([string]$Name, [bool]$Passed, [string]$Detail)
    $checks.Add([PSCustomObject]@{ Name = $Name; Passed = $Passed; Detail = $Detail })
}

function Test-VaultDocuments {
    param([string]$Root, [switch]$NoHash)

    $manifestFile = Join-Path $Root 'DOCUMENTS-MANIFEST.sha256'
    if (-not (Test-Path -LiteralPath $manifestFile -PathType Leaf)) {
        return [PSCustomObject]@{ ManifestPresent = $false; Matched = 0; Mismatched = 0; Missing = 0; Invalid = 0; Findings = @() }
    }

    $matched = 0; $mismatched = 0; $missing = 0; $invalid = 0
    $findings = [System.Collections.Generic.List[string]]::new()
    foreach ($line in @(Get-Content -LiteralPath $manifestFile | Where-Object { $_.Trim() -ne '' })) {
        if ($line -notmatch '^([0-9a-fA-F]{64})\s+\*?(.+)$') { $invalid++; continue }
        $expected = $Matches[1].ToLowerInvariant()
        $relative = $Matches[2].Trim() -replace '/', '\'
        $path = Join-Path $Root $relative
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
            $missing++
            $findings.Add("MISSING  $relative")
            continue
        }
        if ($NoHash.IsPresent) { $matched++; continue }
        $actual = (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLowerInvariant()
        if ($actual -eq $expected) { $matched++ } else { $mismatched++; $findings.Add("MISMATCH $relative") }
    }

    [PSCustomObject]@{
        ManifestPresent = $true
        Matched         = $matched
        Mismatched      = $mismatched
        Missing         = $missing
        Invalid         = $invalid
        Findings        = @($findings)
    }
}

$letter = $MountLetter.Trim().TrimEnd(':').ToUpperInvariant()

if ($MountedRoot) {
    $root = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($MountedRoot)
    if (-not (Test-Path -LiteralPath $root -PathType Container)) { throw "Mounted vault root not found: $root" }
    $containerFull = if ($ContainerPath) { $ContainerPath } elseif ($DriveLetter) { "{0}:\Vault\{1}" -f $DriveLetter.Trim().TrimEnd(':').ToUpperInvariant(), $FileName } else { '(already mounted)' }
} else {
    if (-not $ContainerPath) {
        if (-not $DriveLetter) { throw 'Give -DriveLetter (the mounted Survival on a Stick volume), -ContainerPath, or -MountedRoot.' }
        $driveLetterUp = $DriveLetter.Trim().TrimEnd(':').ToUpperInvariant()
        if ($driveLetterUp -notmatch '^[A-Z]$') { throw "Drive letter must be one letter (got '$DriveLetter')." }
        $ContainerPath = "${driveLetterUp}:\Vault\$FileName"
    }
    $containerFull = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($ContainerPath)
    if (-not (Test-Path -LiteralPath $containerFull -PathType Leaf)) { throw "Container not found: $containerFull" }

    $principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
    if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        throw 'Mounting needs an elevated PowerShell (VeraCrypt installs its driver on the first mount). Run PowerShell as administrator, or mount the container in the VeraCrypt window and re-run with -MountedRoot V:\.'
    }
    if (-not $VeraCryptExe) {
        $candidates = @(
            (Join-Path $env:ProgramFiles 'VeraCrypt\VeraCrypt-x64.exe'),
            (Join-Path $env:ProgramFiles 'VeraCrypt\VeraCrypt.exe')
        )
        foreach ($candidate in $candidates) {
            if (Test-Path -LiteralPath $candidate -PathType Leaf) { $VeraCryptExe = $candidate; break }
        }
        if (-not $VeraCryptExe) {
            foreach ($commandName in @('VeraCrypt-x64.exe', 'VeraCrypt.exe')) {
                $cmd = Get-Command -Name $commandName -ErrorAction SilentlyContinue | Select-Object -First 1
                if ($cmd) { $VeraCryptExe = $cmd.Source; break }
            }
        }
    }
    if (-not $VeraCryptExe -or -not (Test-Path -LiteralPath $VeraCryptExe -PathType Leaf)) {
        throw 'VeraCrypt not found. Extract /Recovery/VeraCrypt/VeraCrypt.Portable.1.26.31.exe once (run it interactively) and pass -VeraCryptExe <path to VeraCrypt-x64.exe>.'
    }
    if (Test-Path -LiteralPath "${letter}:\") { throw "Drive ${letter}: is already in use - unmount it or pick another -MountLetter." }
}

Add-Check -Name 'ContainerPresent' -Passed ($containerFull -like '(*mounted*)' -or (Test-Path -LiteralPath $containerFull -PathType Leaf)) -Detail "Container $containerFull."

$externalMount = [bool]$MountedRoot
$mounted = $false
if (-not $externalMount) {
    $sizeGiB = [math]::Round((Get-Item -LiteralPath $containerFull).Length / 1GB, 2)
    Write-Output ("Vault     : {0}  ({1:n2} GiB)" -f $containerFull, $sizeGiB)
    Write-Output ("Mount to  : {0}:" -f $letter)
    $secure = Read-Host -Prompt '  Vault passphrase' -AsSecureString
    $secret = [Runtime.InteropServices.Marshal]::PtrToStringBSTR([Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure))
    $secure = $null
    try {
        $mount = Start-Process -FilePath $VeraCryptExe -ArgumentList ('/v "{0}" /l {1} /p "{2}" /hash sha512 /q /silent' -f $containerFull, $letter, $secret) -PassThru -Wait -NoNewWindow
        $mounted = (Test-Path -LiteralPath "${letter}:\")
        Add-Check -Name 'MountOk' -Passed ($mount.ExitCode -eq 0 -and $mounted) -Detail ("mount exit={0} drive={1}:" -f $mount.ExitCode, $letter)
        $root = "${letter}:\"
    } finally {
        $secret = $null
    }
}

if ($mounted -or $externalMount) {
    $files = @(Get-ChildItem -LiteralPath $root -Recurse -File -Force -ErrorAction SilentlyContinue)
    $totalBytes = ($files | Measure-Object Length -Sum).Sum
    if (-not $totalBytes) { $totalBytes = 0 }
    $rootPrefix = if ($root.EndsWith('\')) { $root } else { $root + '\' }
    Write-Output ("  {0} files in the vault, {1:n1} MB" -f $files.Count, ($totalBytes / 1MB))
    $files | Select-Object -First 20 | ForEach-Object { '    ' + ($_.FullName.Substring($rootPrefix.Length)) }

    $docs = Test-VaultDocuments -Root $root -NoHash:$SkipHash.IsPresent
    if ($docs.ManifestPresent) {
        foreach ($finding in $docs.Findings) { Write-Output ("  {0}" -f $finding) }
        if ($SkipHash.IsPresent) {
            Add-Check -Name 'DocumentsPresent' -Passed (($docs.Missing -eq 0) -and ($docs.Invalid -eq 0) -and ($docs.Matched -gt 0)) -Detail ("present={0} missing={1} invalid={2} (hashes skipped)" -f $docs.Matched, $docs.Missing, $docs.Invalid)
        } else {
            Add-Check -Name 'DocumentsAllHashesMatch' -Passed (($docs.Mismatched -eq 0) -and ($docs.Missing -eq 0) -and ($docs.Invalid -eq 0) -and ($docs.Matched -gt 0)) -Detail ("matched={0} mismatched={1} missing={2} invalid={3}" -f $docs.Matched, $docs.Mismatched, $docs.Missing, $docs.Invalid)
        }
    } else {
        Write-Output '  No DOCUMENTS-MANIFEST.sha256 yet - no documents have been copied into the vault.'
        Add-Check -Name 'DocumentsPresent' -Passed $true -Detail 'No documents copied yet (empty vault).'
    }
}

if ($mounted) {
    $unmount = Start-Process -FilePath $VeraCryptExe -ArgumentList ('/u {0} /q /silent' -f $letter) -PassThru -Wait -NoNewWindow
    $lockedAgain = -not (Test-Path -LiteralPath "${letter}:\")
    Add-Check -Name 'LockedAfterCheck' -Passed ($unmount.ExitCode -eq 0 -and $lockedAgain) -Detail ("unmount exit={0} {1}: exists={2}" -f $unmount.ExitCode, $letter, (-not $lockedAgain))
}

$failed = @($checks | Where-Object { -not $_.Passed })
$verdict = [PSCustomObject]@{
    Decision = if ($failed.Count -eq 0) { 'Pass' } else { 'Fail' }
    Checks   = @($checks)
    Failed   = @($failed)
}

Write-Output ("Vault check: {0} ({1} checks, {2} failed)" -f $verdict.Decision, $checks.Count, $failed.Count)
foreach ($check in $verdict.Failed) {
    Write-Output ("FAIL  {0}: {1}" -f $check.Name, $check.Detail)
}
if ($mounted) {
    Write-Output 'The vault is locked again (unmounted) - its default state.'
}

if ($PassThru.IsPresent) {
    $verdict
}

if ($verdict.Decision -ne 'Pass') {
    exit 1
}
