# Survival on a Stick Vault Header Backup and Restore (non-sensitive)

What the two 64 KB volume-header files are for, and how to use them if the vault
(`/Vault/SurvivalOnAStick-Vault.hc`) stops opening.
**No passphrase, key or personal detail is in this file** &mdash; the passphrase lives in your
off-drive notes.

## 1. How a VeraCrypt container stores its header

A VeraCrypt file container has **two** copies of its volume header (the 64 KB block that holds
the master keys and the volume geometry):

| Copy | Where in the file |
|---|---|
| Primary header | bytes `0` to `65535` (the first 64 KB) |
| Embedded backup header | the last 65,536 bytes of the file |

VeraCrypt tries the primary header first and can fall back to the embedded backup header. That is
why a single damaged area is usually recoverable **without any external file steps 2 and 3 below**.

The **external backup pair** (taken when the container was created, stored **off this drive**) is
what you need when the header is damaged in **both** places, or when you want to put the container
back exactly as it was.

## 2. Backup files to keep off the drive

Created 2026-12-30 for `D:\Vault\SurvivalOnAStick-Vault.hc` (10 GiB):

| File | Contents |
|---|---|
| `SurvivalOnAStick-Vault-primary-header.bin` | 65,536 bytes &mdash; the primary volume header |
| `SurvivalOnAStick-Vault-tail-header.bin` | 65,536 bytes &mdash; the embedded backup header |
| `README.txt` | container path, creation time and the container size the headers describe |

- Copy the whole folder to a **different** physical device than this drive (a small USB stick, an
  encrypted cloud folder). Do not keep the only copy here.
- The files are not secret by themselves (they are useless without the passphrase) and they
  cannot be printed &mdash; 64 KB of binary. **Paper is for the passphrase only.**
- The backup describes **one** container size, passphrase and header settings. After any change
  to the volume &mdash; a passphrase change (VeraCrypt rewrites the header), or growing the
  container with `VeraCryptExpander-x64.exe` (it rewrites both headers and moves the embedded one
  to the new end) &mdash; take a fresh pair and keep both, labelled with their sizes.

## 3. Symptom: the vault will not open

`Mount-Vault.cmd` reports *Could not unlock the container* and you are **certain** the passphrase
is right (check CAPS LOCK, keyboard layout). Work down these steps in order.

### Step 1 &mdash; let VeraCrypt use the embedded backup header

`Mount-Vault.cmd` already tries this automatically after a normal mount fails. The manual route
(elevated PowerShell; the drive letter example is `D:`):

```powershell
D:\Recovery\VeraCrypt\app\VeraCrypt-x64.exe /v "D:\Vault\SurvivalOnAStick-Vault.hc" /l V /p "<passphrase>" /hash sha512 /m bk /q /silent
```

`/m bk` is VeraCrypt's *mount using the embedded backup header* option. In the VeraCrypt window the
same setting is the checkbox **"Use backup header embedded in volume if available"** under
*Mount Options*.

- **It opens.** The data is fine &mdash; only the primary header is damaged. Copy your documents
  out first, then repair the primary header with step 3 so a normal mount works again.
- **It still fails.** Both header copies are damaged (or the container file was truncated or
  resized). Go to step 2.

### Step 2 &mdash; check the backup pair belongs to this container

```powershell
(Get-Item D:\Vault\SurvivalOnAStick-Vault.hc).Length
```

Compare with the size recorded in the backup's `README.txt` (and in the item's note in the repo
manifest). If they differ, the pair is from another size (an older or expanded container) and must
not be restored &mdash; restore only a pair matching the current size.

### Step 3 &mdash; restore the header bytes from the backup pair

Elevated PowerShell. **The container must be dismounted.** `E:` below is wherever the off-drive
backup folder is (`E:\SurvivalOnAStick-Vault-header-2026-12-30-1441\` in this example).

```powershell
$container = 'D:\Vault\SurvivalOnAStick-Vault.hc'
$backupDir = 'E:\SurvivalOnAStick-Vault-header-2026-12-30-1441'
$hdr = 65536

Copy-Item $container "$container.before-restore" -Force    # keep the damaged file, in case

$fs = [IO.File]::Open($container, [IO.FileMode]::Open, [IO.FileAccess]::ReadWrite)
try {
    $primary = [IO.File]::ReadAllBytes((Join-Path $backupDir 'SurvivalOnAStick-Vault-primary-header.bin'))
    $fs.Write($primary, 0, $hdr)                                  # bytes 0..65535
    $fs.Seek(-$hdr, [IO.SeekOrigin]::End) | Out-Null
    $tail = [IO.File]::ReadAllBytes((Join-Path $backupDir 'SurvivalOnAStick-Vault-tail-header.bin'))
    $fs.Write($tail, 0, $hdr)                                     # last 65536 bytes
} finally { $fs.Close() }
```

Then unlock normally with `Mount-Vault.cmd`.

- The passphrase that works after this restore is the one the container had **when the backup was
  taken**. If you have changed the passphrase since, the old passphrase has to be used, then change
  it again (VeraCrypt &rarr; *Volumes &rarr; Change Volume Password*).
- If the container was restored from a backup pair to a file of a different size, the mount will
  fail &mdash; the geometry inside the header must match the file (see step 2).

## 4. Check that the vault is healthy afterwards

Open the vault with `Mount-Vault.cmd`, then verify the documents against the manifest written when
they were copied (`DOCUMENTS-MANIFEST.sha256` at the root of the mounted vault):

```powershell
# elevated PowerShell, vault mounted on V:
$bad = 0
foreach ($line in Get-Content 'V:\DOCUMENTS-MANIFEST.sha256') {
    if ($line -notmatch '^([0-9a-f]{64})\s+(.+)$') { continue }
    $path = Join-Path 'V:\' ($Matches[2] -replace '/', '\')
    if (-not (Test-Path -LiteralPath $path) -or
        (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLower() -ne $Matches[1]) {
        $bad++; Write-Output "MISMATCH $($Matches[2])"
    }
}
"bad files: $bad"
```

On the build machine `scripts/Test-SurvivalOnAStickVault.ps1 -DriveLetter <X>` does this whole check
(mount, list, hashes, lock) in one step.

## 5. Do not

- Do not write a header pair into a container that mounts fine &mdash; it can roll the volume back
  to an older passphrase/geometry state.
- Do not restore a pair whose recorded container size differs from the current file.
- Do not keep the only copy of the backup pair on this drive, and do not write the passphrase
  anywhere on it.
- Do not delete `*.before-restore` until the vault has been opened and checked.

*Original Survival on a Stick content, CC0-1.0. Non-sensitive: no keys, passwords or personal data in this file.*
