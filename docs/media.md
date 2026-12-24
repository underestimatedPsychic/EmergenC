# Stage 3 — Media Acquisition and Labeling

Status: **BLOCKED — waiting on the 1 TB external SSD purchase.** Everything else in this stage is prepared below.

## Confirmed Media Choice

| Item | Decision |
|---|---|
| Target media | **1 TB USB 3.2 Gen2 external SSD** (≈931 GiB usable) |
| Rehearsal | **VM with disk passthrough** — no sacrificial USB drive required |
| Headroom | One 15–20% unallocated/free pool (~140–186 GiB) |

## Purchase Checklist

Pick an external SSD that satisfies all of these:

- [ ] USB 3.2 Gen2 (10 Gbps) or better, with UASP support
- [ ] 1 TB nominal capacity (≈931 GiB in Windows)
- [ ] TLC NAND preferred over QLC; look for stated sustained-write specs
- [ ] Metal or thermally reasonable enclosure (large ZIM/model writes heat QLC badly)
- [ ] Reputable brand with a serial number readable by `Get-PhysicalDisk`
- [ ] Not a "thumb drive" — plain flash drives are too slow and wear-heavy for this workload

Avoid: unbranded/generic flash drives, QLC drives with tiny SLC caches, and any drive that cannot report a stable serial number (the safety gate refuses missing/duplicate serials).

## Media Register

Fill this table at purchase time. The **Approved serial** column feeds `Test-EmergenCTarget.ps1 -ApprovedSerial`.

| Role | Physical label | Model | Serial number | Nominal | Usable (GiB) | Acquired | Status |
|---|---|---|---|---:|---:|---|---|
| Target | `EmergenC — EMERGENCY DRIVE` | Verbatim Pocket (ordered) | *(pending delivery)* | 1 TB | *(≈931)* | *(pending)* | **on order — not yet connected** |
| Rehearsal | VM virtual disk / passed-through target | n/a | n/a | n/a | n/a | n/a | VM with disk passthrough |
| Trial (sacrificial) | Ventoy trial stick (was "Music") | VendorCo ProductCode | *(see local `inventory/inventory.txt`)* | 32 GB | 29.3 | 2026-12-24 | **Trial build complete** — Ventoy 1.1.19, MBR, exFAT, 5 GiB reserved headroom; not the final target; unplug before Stage 8 |

## Trial Build — 2026-12-24 (32 GB Smoke Test)

The operator confirmed the 32 GB "Music" USB stick was expendable (music backed up) and approved erasing it with the typed confirmation `ERASE ...` for its serial.

What was done (operator-confirmed, logged locally in `logs/destructive-actions.log`):

1. Guardrail gate (`Test-EmergenCTarget.ps1 -ExpectedSizeGiB 29.3 -SizeToleranceGiB 5`) returned **Allowed** for the stick.
2. Ventoy 1.1.19 (sha256 verified) installed in privileged CLI mode:

   ```
   Ventoy2Disk.exe VTOYCLI /I /Drive:D: /FS:EXFAT /R:5120
   ```

3. Result: `cli_done.txt = 0` (success). Disk is **MBR**, exFAT volume labelled `Ventoy` (24.3 GiB), `VTOYEFI` FAT partition (32 MiB), **5.0 GiB unallocated headroom** (~17%).
4. Created folder skeleton `/ISO`, `/AI`, `/Kiwix`, `/Apps` (initially `/Readers`, renamed 2026-12-24), `/Recovery`, `/ESP32`, `/Vault` and `Recovery/TRIAL-README.txt`; generated `MANIFEST.sha256`.
5. `Test-EmergenCWriteVerification.ps1 -DriveLetter D` → **Pass** (14 checks, 0 failed, including `VTOYEFI` partition, folder skeleton, and manifest hash match).

Not covered by this smoke test (still requires the 1 TB target and the VM rehearsal): real payload copy, VeraCrypt container, boot testing on UEFI/legacy BIOS, Secure Boot enrollment, AI cold-start.

Note: the Ventoy 1.1.19 Windows package has no standalone `MokManager.efi`; Secure Boot key enrollment is triggered from Ventoy's own EFI files on the `VTOYEFI` partition.

## Labeling Procedure

1. Wait until the drive is physically labelled and its serial is recorded before it is ever plugged in for writing.
2. Apply a physical label to the enclosure: `EmergenC — EMERGENCY DRIVE` plus the serial's last 6 characters.
3. Run the read-only inventory to capture the exact serial:

   ```powershell
   .\scripts\Get-EmergenCInventory.ps1 -OutputDirectory .\inventory
   ```

4. Copy the new drive's serial, model, and `SizeGiB` into the register above.
5. Run the read-only gate with that serial (it must return `Allowed` before Stage 8 is even considered):

   ```powershell
   .\scripts\Test-EmergenCTarget.ps1 -ApprovedSerial '<serial>' -LogPath .\logs\target-gate.log
   ```

6. Commit only this `docs/media.md` update (never the raw `inventory/` files — they contain serials).

## Stage Gate

- Gate: operator confirms the purchased 1 TB drive, its serial recorded in this register, and the VM-with-passthrough rehearsal environment.
- No drive writes happen in Stage 3.
