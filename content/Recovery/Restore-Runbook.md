# Survival on a Stick Restore Runbook (non-sensitive)

How to use this drive when you need it, and how to verify/restore its contents.
Keep a printed copy with the drive. **Never store passwords, keys, serials or
personal data in this file** &mdash; those belong in the encrypted vault
(`/Vault`) and the off-drive notes described in [Continuity-Plan.md](Continuity-Plan.md).

## 1. What this drive is

A bootable Ventoy USB drive with an exFAT data volume:

| Folder | Contents |
|---|---|
| `/ISO`, `/Recovery` | Bootable ISOs, Ventoy, VeraCrypt, recovery tools |
| `/AI` | Offline AI: llama.cpp builds, models, Unsloth Studio |
| `/Kiwix` | Kiwix Desktop + Wikipedia/medical/reference ZIM archives |
| `/Apps` | Portable Windows tools (readers, diagnostics, recovery, password manager) |
| `/Dev` | Portable development platform (VS Code, PowerShell, Python, Git, Node, .NET, gcc/CMake, Zeal docs) |
| `/Printing` | 3D printing: OpenSCAD, FreeCAD, OrcaSlicer, MeshLab, Blender, models |
| `/Maps` | Offline map viewer + PMTiles basemaps; regional extracts |
| `/Radio` | CHIRP programmer, Baofeng guide and channel CSVs |
| `/Comms`, `/Bench`, `/Power`, `/Mobility`, `/FieldOps`, `/Docs` | Field references and Q&A ZIMs (see each folder's README) |
| `/Vault` | VeraCrypt file container for personal documents (locked by default) |
| `/Docs/Index` | RFC corpus + local documentation index instructions |
| root | `MANIFEST.sha256` checksums of every file |

## 2. First 15 minutes with the drive

1. **Plug in** to a Windows PC (or boot it &mdash; see section 3). Wait for the exFAT volume to mount.
2. **Verify integrity** (optional but quick if you have PowerShell):
   ```powershell
   # from the drive root (E: is the example drive letter)
   Get-FileHash -Algorithm SHA256 -Path .\Docs\FirstAidCards.html
   # or compare all files against MANIFEST.sha256 with Get-FileHash in a small script
   ```
3. **Open the index pages first**: `/Docs/PlanningAids.html` (checklists), `/Docs/FirstAidCards.html`,
   `/FieldOps/README.html`, `/Comms/README.html`, `/Power/README.html`, `/Mobility/README.html`,
   `/Bench/README.html`, `/Printing/README.html`, `/Dev/README.html`, `/Maps/README.txt`.
4. **Need internet-free reference?** Start Kiwix (`/Kiwix`), open a ZIM (Wikipedia, medicine, ham radio, mechanics, etc.).
5. **Need a tool?** Portable apps in `/Apps` and tool platforms in `/Dev`, `/Printing` need no install; launch scripts keep their data on the drive.

## 3. Booting from the drive

- **UEFI**: plug in, press the boot-menu key (F12/F8/Esc/F10 depending on the machine), choose the
  **`UEFI:`** USB entry (a plain entry with no `UEFI:` prefix is the legacy/CSM path). Ventoy shows a
  menu of ISOs in `/ISO` (and `/Recovery`).
- **First boot on a Secure Boot machine**: `Verification failed: (0x1A) Security violation` is
  expected &mdash; the Ventoy signing key is enrolled per machine. Press `Enter` on the error, press a
  key inside the 8-second countdown, then **Enroll key from disk** &rarr; **`VTOYEFI`** &rarr;
  **`ENROLL_THIS_KEY_IN_MOKMANAGER.cer`** &rarr; **[Enroll MOK]** &rarr; **Continue** &rarr; **Yes**
  &rarr; **Reboot**. Later boots need no extra step. If the MOK menu never appears, disable Secure Boot
  in firmware for this boot or use the legacy BIOS entry below.
- **Legacy BIOS**: enable USB boot/CSM; choose the USB device. The drive is MBR, so legacy boot needs no
  Secure Boot enrolment.
- **Ventoy menu**: pick an ISO and boot. `F1`/`F2` toggles the Ventoy mode; files in `/ISO` appear automatically.
- **Boot a rescue ISO** (SystemRescue/Linux Mint) to repair a system disk, then reboot to the installed OS.
  SystemRescue 13.04 needs Secure Boot **off**; Linux Mint boots with it on.
- **Boot the Windows VHD**: the VHD lives on the **NTFS `VHD` partition** at the end of the drive (not on the
  exFAT volume — VHD boot fails from exFAT). In the Ventoy menu press `F6` and choose
  **Boot Windows 10 (W10Portable.vhd)**. The plugin is `/ventoy/ventoy_vhdboot.img`; the zip with the
  Win7/Win10 variants is `/Recovery/Ventoy/ventoy_vhdboot.zip`.
- The data volume itself is readable from any Windows PC without booting.

## 4. Unlocking the vault (`/Vault`)

**One click:** double-click `Recovery\Mount-Vault.cmd`. It asks Windows for administrator rights
(VeraCrypt installs its driver on the first mount), prompts for the passphrase, mounts
`Vault\SurvivalOnAStick-Vault.hc` on the first free letter from `V:` and **opens the vault in File
Explorer** so documents can be opened or dragged in. It never stores the passphrase.

- **Lock it again** with `Recovery\Dismount-Vault.cmd` (or the VeraCrypt tray icon &rarr; Dismount)
  before unplugging the drive. Close any file you opened from the vault first.
- **Manual route:** run `Recovery\VeraCrypt\app\VeraCrypt-x64.exe`, **Select File** &rarr;
  `Vault\SurvivalOnAStick-Vault.hc`, enter the passphrase, **Mount**, then open the drive letter in
  Explorer.
- `Recovery\VeraCrypt\VeraCrypt.Portable.1.26.31.exe` is the installer/extractor, not the app; the
  working copy is the extracted `Recovery\VeraCrypt\app\` folder.
- **Passphrase rejected although you are sure of it** &mdash; the volume header may be damaged.
  `Mount-Vault.cmd` also tries the embedded backup header for you; the full procedure is in
  `Volume-Header-Restore.md` in this folder.

If the passphrase is lost: there is no recovery &mdash; the container, the off-drive header backup
and the passphrase are all needed. See `Continuity-Plan.md`.

## 5. Restoring the drive contents (if files are damaged or missing)

1. **Identify lost files**: run the checksum comparison against `MANIFEST.sha256`; any missing or
   mismatched file needs restoring.
2. **Restore from the repo/build machine**: the drive is built from the Survival on a Stick repository with
   `Install-SurvivalOnAStickPayload.ps1 -DriveLetter <X> -Apply` and
   `Update-SurvivalOnAStickPortableTools.ps1 -Destination <X>:\Apps -Apply` (repeat for Dev/Printing).
   Re-run `Test-SurvivalOnAStickWriteVerification.ps1 -DriveLetter <X>` and `New-SurvivalOnAStickManifest.ps1 -Root <X>:\`.
3. **Restore a single lost file**: download it again with the repository tooling (pins and SHA-256
   are in `scripts/SurvivalOnAStick.PayloadManifest.json`) &mdash; do not trust random copies.
4. **Bootloader/Ventoy partition lost**: re-run Ventoy2Disk (`/Recovery/Ventoy`) on the drive;
   it creates a new VTOYEFI partition but the exFAT data may be preserved only if you do not let it
   reformat &mdash; back up data first when possible.

## 6. After an emergency (putting it back)

- Replace used items (first aid supplies consumed, water filters, batteries, fuel).
- Re-check drives and files: `MANIFEST.sha256` verification, note any damaged sectors (badblocks/CHKDSK).
- Re-run `Update-SurvivalOnAStickAll.ps1 -CheckOnly` while online; update what changed (see `docs/updating.md` in the repo).
- Update the vault with new documents, then re-verify the off-drive backup.

## 7. What this drive is NOT

- It is not a backup of the only copy of anything &mdash; keep critical personal documents in at least
  two other places (the vault + off-drive backup).
- It cannot replace professional medical, legal, electrical or vehicle safety advice.
- Booting/repairing computers and mains voltage work require appropriate skills and safety precautions.
- Maps, ZIMs and reference pages are snapshots with dates; verify critical information while online.

*Original Survival on a Stick content, CC0-1.0. Non-sensitive: no keys, passwords or personal data in this file.*
