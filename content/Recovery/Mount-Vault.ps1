<#
.SYNOPSIS
    Survival on a Stick - mount the vault container and open it in File Explorer.

.DESCRIPTION
    Unlocks <drive>:\Vault\SurvivalOnAStick-Vault.hc with the passphrase you type, mounts it on a
    free drive letter and opens that drive in File Explorer, so files can be dragged in
    or opened straight from there.

    Run Mount-Vault.cmd next to this script (it asks for administrator rights and then
    starts this script), or run this script from an already elevated PowerShell:
    mounting a VeraCrypt volume needs administrator rights the first time, because
    VeraCrypt installs its driver then.

    VeraCrypt is looked for in this order: -VeraCryptExe, <drive>:\Recovery\VeraCrypt\app,
    %ProgramFiles%\VeraCrypt, PATH.

    The container stays mounted until it is locked again with Dismount-Vault.cmd (or the
    VeraCrypt tray icon). The passphrase is not stored anywhere.

.PARAMETER ContainerPath
    The container file. Default: <drive>:\Vault\SurvivalOnAStick-Vault.hc (the drive this script
    sits on).

.PARAMETER Letter
    Preferred drive letter. Default V. If that letter is in use the next free one from
    V W X Y Z U T S is taken.

.PARAMETER VeraCryptExe
    Full path to VeraCrypt-x64.exe (or VeraCrypt.exe), overriding the search.

.PARAMETER Hash
    Header key-derivation hash used when the container was created. Default sha512.
    The script retries without a hash (VeraCrypt auto-detect) if the first mount fails.

.PARAMETER BackupHeader
    Mount using the backup header embedded at the end of the container (VeraCrypt
    mount option bk). Use this when a normal mount says "Incorrect password or not a
    VeraCrypt volume" and you are sure of the passphrase - see Volume-Header-Restore.md.

.PARAMETER NoExplorer
    Mount but do not open File Explorer.

.PARAMETER DryRun
    Print the plan (container, letter, VeraCrypt path) and stop; mount nothing.

.PARAMETER PassThru
    Return a result object to the pipeline.

.EXAMPLE
    pwsh -File D:\Recovery\Mount-Vault.ps1

.EXAMPLE
    pwsh -File D:\Recovery\Mount-Vault.ps1 -BackupHeader

.NOTES
    Read-only apart from unlocking the container. Safety contract: docs/safety.md.
#>
[CmdletBinding()]
param(
    [Parameter()]
    [string]$ContainerPath,

    [Parameter()]
    [string]$Letter = 'V',

    [Parameter()]
    [string]$VeraCryptExe,

    [Parameter()]
    [string]$Hash = 'sha512',

    [Parameter()]
    [switch]$BackupHeader,

    [Parameter()]
    [switch]$NoExplorer,

    [Parameter()]
    [switch]$DryRun,

    [Parameter()]
    [switch]$PassThru
)

$ErrorActionPreference = 'Stop'

$scriptDir = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
$driveRoot = Split-Path -Parent $scriptDir

function Get-VaultContainer {
    param([string]$Requested)

    if ($Requested) {
        $resolved = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Requested)
        if (-not (Test-Path -LiteralPath $resolved -PathType Leaf)) { throw "Vault container not found: $resolved" }
        return $resolved
    }

    $vaultDir = Join-Path $driveRoot 'Vault'
    $default = Join-Path $vaultDir 'SurvivalOnAStick-Vault.hc'
    if (Test-Path -LiteralPath $default -PathType Leaf) { return $default }

    if (Test-Path -LiteralPath $vaultDir -PathType Container) {
        $others = @(Get-ChildItem -LiteralPath $vaultDir -File -Filter '*.hc' -ErrorAction SilentlyContinue)
        if ($others.Count -eq 1) { return $others[0].FullName }
        if ($others.Count -gt 1) {
            throw ("Several containers in {0} - pass -ContainerPath with one of: {1}" -f $vaultDir, (($others | ForEach-Object { $_.Name }) -join ', '))
        }
    }
    throw ("No vault container at {0}. Create it first (scripts\New-SurvivalOnAStickVault.ps1 in the Survival on a Stick repository)." -f $default)
}

function Get-VeraCryptBinary {
    param([string]$Preferred, [string]$RecoveryDir)

    if ($Preferred) {
        $resolvedPreferred = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Preferred)
        if (-not (Test-Path -LiteralPath $resolvedPreferred -PathType Leaf)) { throw "VeraCrypt not found at -VeraCryptExe: $resolvedPreferred" }
        return $resolvedPreferred
    }

    $candidates = @(
        (Join-Path $RecoveryDir 'VeraCrypt\app\VeraCrypt-x64.exe'),
        (Join-Path $RecoveryDir 'VeraCrypt\app\VeraCrypt.exe')
    )
    if ($env:ProgramFiles) {
        $candidates += (Join-Path $env:ProgramFiles 'VeraCrypt\VeraCrypt-x64.exe')
        $candidates += (Join-Path $env:ProgramFiles 'VeraCrypt\VeraCrypt.exe')
    }
    foreach ($candidate in $candidates) {
        if (Test-Path -LiteralPath $candidate -PathType Leaf) { return $candidate }
    }

    $vcFolder = Join-Path $RecoveryDir 'VeraCrypt'
    if (Test-Path -LiteralPath $vcFolder -PathType Container) {
        foreach ($name in @('VeraCrypt-x64.exe', 'VeraCrypt.exe')) {
            $found = Get-ChildItem -LiteralPath $vcFolder -Recurse -File -Filter $name -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($found) { return $found.FullName }
        }
    }

    foreach ($name in @('VeraCrypt-x64.exe', 'VeraCrypt.exe')) {
        $command = Get-Command -Name $name -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($command) { return $command.Source }
    }
    return $null
}

function Get-VaultMountLetter {
    param([string]$Preferred)

    $order = [System.Collections.Generic.List[string]]::new()
    if ($Preferred) { $order.Add($Preferred.Trim().TrimEnd(':').ToUpperInvariant()) }
    foreach ($fallbackLetter in @('V', 'W', 'X', 'Y', 'Z', 'U', 'T', 'S')) { $order.Add($fallbackLetter) }
    $seen = @{}
    foreach ($candidate in $order) {
        if ($candidate -notmatch '^[A-Z]$') { continue }
        if ($seen.ContainsKey($candidate)) { continue }
        $seen[$candidate] = $true
        if (-not (Test-Path -LiteralPath ("{0}:\" -f $candidate))) { return $candidate }
    }
    return $null
}

$container = Get-VaultContainer -Requested $ContainerPath
$recoveryDir = $scriptDir
$vcBinary = Get-VeraCryptBinary -Preferred $VeraCryptExe -RecoveryDir $recoveryDir
$mountLetter = Get-VaultMountLetter -Preferred $Letter

Write-Output 'Survival on a Stick - mount the vault'
Write-Output ("  Container : {0}  ({1:n2} GiB)" -f $container, ((Get-Item -LiteralPath $container).Length / 1GB))
Write-Output ("  Drive     : {0}:" -f $mountLetter)
Write-Output ("  VeraCrypt : {0}" -f $(if ($vcBinary) { $vcBinary } else { '(not found)' }))
if ($BackupHeader.IsPresent) { Write-Output '  Mode      : mount with the embedded backup header (mount option bk)' }

if (-not $vcBinary) {
    throw ("VeraCrypt not found. Expected the extracted app in {0}\VeraCrypt\app (from VeraCrypt.Portable.*.exe) or an installed VeraCrypt." -f $recoveryDir)
}
if (-not $mountLetter) {
    throw 'No free drive letter from V W X Y Z U T S - free one or pass -Letter.'
}

if ($DryRun.IsPresent) {
    Write-Output ''
    Write-Output ("DRY RUN - nothing mounted. Would unlock {0} on {1}: with {2}" -f $container, $mountLetter, $vcBinary)
    if ($PassThru.IsPresent) {
        [PSCustomObject]@{ Container = $container; Letter = $mountLetter; VeraCryptExe = $vcBinary; Mounted = $false }
    }
    return
}

$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw 'Mounting needs administrator rights (VeraCrypt installs its driver on the first mount). Run Mount-Vault.cmd, or right-click this script and run it as administrator.'
}

$secure = Read-Host -Prompt '  Vault passphrase' -AsSecureString
$secret = [Runtime.InteropServices.Marshal]::PtrToStringBSTR([Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure))
$secure = $null
if (-not $secret) { throw 'No passphrase entered.' }

$mountOption = if ($BackupHeader.IsPresent) { ' /m bk' } else { '' }
$attempts = @()
if ($BackupHeader.IsPresent) {
    $attempts += [PSCustomObject]@{ Label = 'backup header'; Args = ('/v "{0}" /l {1} /p "{2}" /hash {3}{4} /q /silent' -f $container, $mountLetter, $secret, $Hash, $mountOption) }
    $attempts += [PSCustomObject]@{ Label = 'backup header, auto hash'; Args = ('/v "{0}" /l {1} /p "{2}"{3} /q /silent' -f $container, $mountLetter, $secret, $mountOption) }
} else {
    $attempts += [PSCustomObject]@{ Label = 'normal mount'; Args = ('/v "{0}" /l {1} /p "{2}" /hash {3} /q /silent' -f $container, $mountLetter, $secret, $Hash) }
    $attempts += [PSCustomObject]@{ Label = 'normal mount, auto hash'; Args = ('/v "{0}" /l {1} /p "{2}" /q /silent' -f $container, $mountLetter, $secret) }
    $attempts += [PSCustomObject]@{ Label = 'embedded backup header'; Args = ('/v "{0}" /l {1} /p "{2}" /hash {3} /m bk /q /silent' -f $container, $mountLetter, $secret, $Hash) }
    $attempts += [PSCustomObject]@{ Label = 'embedded backup header, auto hash'; Args = ('/v "{0}" /l {1} /p "{2}" /m bk /q /silent' -f $container, $mountLetter, $secret) }
}

$mounted = $false
$usedBackupHeader = $false
$lastExit = 1
foreach ($attempt in $attempts) {
    $started = Start-Process -FilePath $vcBinary -ArgumentList $attempt.Args -PassThru -Wait -NoNewWindow
    $lastExit = $started.ExitCode
    $appeared = Test-Path -LiteralPath ("{0}:\" -f $mountLetter)
    if ($appeared -or $lastExit -eq 0) {
        if ($appeared) {
            $mounted = $true
            if ($attempt.Label -like '*backup header*') { $usedBackupHeader = $true }
            break
        }
    }
    Write-Output ("  [{0}] did not mount (exit {1}); trying the next option..." -f $attempt.Label, $lastExit)
}
$secret = $null

if (-not $mounted) {
    Write-Output ''
    Write-Output ("Could not unlock the container (VeraCrypt exit {0}), including with the embedded" -f $lastExit)
    Write-Output 'backup header at the end of the file.'
    Write-Output '  - Check the passphrase (and that CAPS LOCK is off).'
    Write-Output '  - If the passphrase is right, the volume header is damaged in both places:'
    Write-Output '    restore it from the off-drive backup pair - see Volume-Header-Restore.md in this folder.'
    Write-Output '  - Nothing was changed: the container is a single file and stays locked.'
    exit 1
}

if ($usedBackupHeader) {
    Write-Output ''
    Write-Output 'NOTE: the vault opened from the EMBEDDED BACKUP HEADER - the primary header (the first'
    Write-Output '64 KB of the container) is damaged. Copy your files out, then repair it from the'
    Write-Output 'off-drive backup pair: see Volume-Header-Restore.md in this folder.'
}

$stateDir = Join-Path $env:LOCALAPPDATA 'SurvivalOnAStick'
if (-not (Test-Path -LiteralPath $stateDir)) { New-Item -ItemType Directory -Path $stateDir -Force | Out-Null }
Set-Content -LiteralPath (Join-Path $stateDir 'vault-mount.txt') -Value $mountLetter -Encoding ASCII

$entries = @(Get-ChildItem -LiteralPath ("{0}:\" -f $mountLetter) -Force -ErrorAction SilentlyContinue)
Write-Output ''
Write-Output ("Unlocked: {0}: is the vault ({1} items at the top level)." -f $mountLetter, $entries.Count)
if ($entries.Count -gt 0) {
    Write-Output ("  {0}" -f (($entries | Select-Object -First 12 | ForEach-Object { $_.Name }) -join ', '))
} else {
    Write-Output '  The vault is empty - copy documents into it now.'
}

if (-not $NoExplorer.IsPresent) {
    Start-Process -FilePath 'explorer.exe' -ArgumentList ("{0}:\" -f $mountLetter)
    Write-Output ("  File Explorer opened at {0}:\ - open a file or drag new documents in." -f $mountLetter)
}

Write-Output ''
Write-Output 'Lock it again when you are done (before unplugging the drive):'
Write-Output '  - run Dismount-Vault.cmd in this folder, or'
Write-Output '  - right-click the VeraCrypt tray icon and choose Dismount.'
Write-Output 'Close any file you opened from the vault before dismounting.'

if ($PassThru.IsPresent) {
    [PSCustomObject]@{ Container = $container; Letter = $mountLetter; VeraCryptExe = $vcBinary; Mounted = $true }
}
