<#
.SYNOPSIS
    Survival on a Stick - lock the vault again (dismount the VeraCrypt volume).

.DESCRIPTION
    Dismounts the vault volume that Mount-Vault.ps1 mounted. Run Dismount-Vault.cmd
    next to this script (it asks for administrator rights), or run this script from an
    already elevated PowerShell.

    The drive letter is taken from -Letter, then from the note Mount-Vault.ps1 leaves in
    %LOCALAPPDATA%\SurvivalOnAStick\vault-mount.txt, then by trying V W X Y Z U T S.

    Close files you opened from the vault first: VeraCrypt refuses to dismount a volume
    with open files unless -Force is used.

.PARAMETER Letter
    Drive letter to dismount. Omit to use the recorded letter or try the candidates.

.PARAMETER VeraCryptExe
    Full path to VeraCrypt-x64.exe (or VeraCrypt.exe), overriding the search.

.PARAMETER Force
    Pass VeraCrypt's /force: dismount even if files are open (unsaved data in an open
    file can be lost).

.PARAMETER DryRun
    Print the plan and stop; dismount nothing.

.EXAMPLE
    pwsh -File D:\Recovery\Dismount-Vault.ps1

.NOTES
    Read-only apart from dismounting. Safety contract: docs/safety.md.
#>
[CmdletBinding()]
param(
    [Parameter()]
    [string]$Letter,

    [Parameter()]
    [string]$VeraCryptExe,

    [Parameter()]
    [switch]$Force,

    [Parameter()]
    [switch]$DryRun
)

$ErrorActionPreference = 'Stop'

$scriptDir = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }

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

$vcBinary = Get-VeraCryptBinary -Preferred $VeraCryptExe -RecoveryDir $scriptDir
if (-not $vcBinary) {
    throw ("VeraCrypt not found. Expected the extracted app in {0}\VeraCrypt\app (from VeraCrypt.Portable.*.exe) or an installed VeraCrypt." -f $scriptDir)
}

# Letters to try, most likely first: -Letter, the letter Mount-Vault.ps1 recorded, then V..S
$candidates = [System.Collections.Generic.List[string]]::new()
if ($Letter) { $candidates.Add($Letter.Trim().TrimEnd(':').ToUpperInvariant()) }
$record = Join-Path $env:LOCALAPPDATA 'SurvivalOnAStick\vault-mount.txt'
if (Test-Path -LiteralPath $record -PathType Leaf) {
    $recorded = (Get-Content -LiteralPath $record -TotalCount 1).Trim().TrimEnd(':').ToUpperInvariant()
    if ($recorded) { $candidates.Add($recorded) }
}
foreach ($fallbackLetter in @('V', 'W', 'X', 'Y', 'Z', 'U', 'T', 'S')) { $candidates.Add($fallbackLetter) }

$order = [System.Collections.Generic.List[string]]::new()
$seen = @{}
foreach ($candidate in $candidates) {
    if ($candidate -notmatch '^[A-Z]$') { continue }
    if ($seen.ContainsKey($candidate)) { continue }
    $seen[$candidate] = $true
    $order.Add($candidate)
}

Write-Output 'Survival on a Stick - lock the vault'
Write-Output ("  VeraCrypt : {0}" -f $vcBinary)
if ($Letter) { Write-Output ("  Letter    : {0}:" -f $order[0]) }

if ($DryRun.IsPresent) {
    Write-Output ("DRY RUN - nothing dismounted. Would try: {0}" -f (($order | ForEach-Object { "$_`:" }) -join ' '))
    return
}

$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw 'Dismounting needs administrator rights (the VeraCrypt driver runs as administrator). Run Dismount-Vault.cmd, or right-click this script and run it as administrator.'
}

$forceSwitch = if ($Force.IsPresent) { ' /f' } else { '' }
$locked = $null
$lastExit = 1
foreach ($candidate in $order) {
    if (-not (Test-Path -LiteralPath ("{0}:\" -f $candidate))) { continue }
    $attempt = Start-Process -FilePath $vcBinary -ArgumentList ('/u {0}{1} /q /silent' -f $candidate, $forceSwitch) -PassThru -Wait -NoNewWindow
    $lastExit = $attempt.ExitCode
    if ($lastExit -eq 0 -and -not (Test-Path -LiteralPath ("{0}:\" -f $candidate))) { $locked = $candidate; break }
    if (-not (Test-Path -LiteralPath ("{0}:\" -f $candidate))) { $locked = $candidate; break }
}

if (-not $locked) {
    Write-Output ''
    Write-Output ("No vault volume could be dismounted (last VeraCrypt exit {0})." -f $lastExit)
    Write-Output '  - Nothing is mounted under the letters tried, or the volume is still locked by an open file:'
    Write-Output '    close Explorer windows and open files, then run Dismount-Vault.cmd again.'
    Write-Output '  - Still stuck? Run  Dismount-Vault.cmd -Force  (or use the VeraCrypt tray icon -> Dismount).'
    Write-Output '  - Mounted on another letter? Run Dismount-Vault.cmd -Letter <letter>.'
    exit 1
}

if (Test-Path -LiteralPath $record -PathType Leaf) { Remove-Item -LiteralPath $record -Force -ErrorAction SilentlyContinue }

Write-Output ''
Write-Output ("Locked: {0}: was dismounted. The container is a single file again." -f $locked)
Write-Output 'It is safe to unplug the drive now (use Windows "Safely Remove Hardware" first).'
