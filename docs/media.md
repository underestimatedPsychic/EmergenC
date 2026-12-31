# Stage 3 — Media Acquisition and Labeling

Status: **ACQUIRED — Verbatim Portable SSD connected 2026-12-27, target gate Allowed** (serial and gate log held locally, not committed — see Acquisition below). Stage 7 rehearsal is next and is not yet done.

## Confirmed Media Choice

| Item | Decision |
|---|---|
| Target media | **1 TB USB 3.2 Gen2 external SSD** (≈931 GiB nominal; the drive reports 953.87 GiB) |
| Rehearsal | **VM with disk passthrough** — no sacrificial USB drive required |
| Headroom | One 15–20% unallocated/free pool (~140–186 GiB) |

## Purchase Checklist

Pick an external SSD that satisfies all of these:

- [x] USB 3.2 Gen2 (10 Gbps) or better, with UASP support — reported as `USB Attached SCSI (UAS) Mass Storage Device`, `VID_18A5&PID_0481`
- [x] 1 TB nominal capacity — 953.87 GiB reported by `Get-PhysicalDisk`
- [ ] TLC NAND preferred over QLC; look for stated sustained-write specs — the device does not report NAND type; not verified
- [ ] Metal or thermally reasonable enclosure (large ZIM/model writes heat QLC badly) — not verified
- [x] Reputable brand with a serial number readable by `Get-PhysicalDisk` — serial readable (held locally, not committed)
- [x] Not a "thumb drive" — `MediaType: SSD`, `HealthStatus: Healthy`, firmware `0214`

Avoid: unbranded/generic flash drives, QLC drives with tiny SLC caches, and any drive that cannot report a stable serial number (the safety gate refuses missing/duplicate serials).

## Media Register

Fill this table at purchase time. The **Approved serial** column feeds `Test-SurvivalOnAStickTarget.ps1 -ApprovedSerial`.

| Role | Physical label | Model | Serial number | Nominal | Usable (GiB) | Acquired | Status |
|---|---|---|---|---:|---:|---|---|
| Target | `Survival on a Stick — EMERGENCY DRIVE` | Verbatim Portable SSD | *(recorded locally — `inventory/inventory.txt`; never committed)* | 1 TB | 953.87 | 2026-12-27 | **connected — target gate Allowed**; factory exFAT was replaced by the Stage 7 rehearsal build (Ventoy 1.1.19 MBR, exFAT `Ventoy` 803.81 GB, `VTOYEFI`, 150 GiB headroom, 190 files + `MANIFEST.sha256`) — see [rehearsal-report.md](rehearsal-report.md); Stage 8 has **not** run |
| Rehearsal | VM virtual disk / passed-through target | n/a | n/a | n/a | n/a | n/a | VM with disk passthrough |
| Trial (sacrificial) | Ventoy trial stick (was "Music") | VendorCo ProductCode | *(see local `inventory/inventory.txt`)* | 32 GB | 29.3 | 2026-12-24 | **Trial build complete** — Ventoy 1.1.19, MBR, exFAT, 5 GiB reserved headroom; not the final target; unplug before Stage 8 |

## Trial Build — 2026-12-24 (32 GB Smoke Test)

The operator confirmed the 32 GB "Music" USB stick was expendable (music backed up) and approved erasing it with the typed confirmation `ERASE ...` for its serial.

What was done (operator-confirmed, logged locally in `logs/destructive-actions.log`):

1. Guardrail gate (`Test-SurvivalOnAStickTarget.ps1 -ExpectedSizeGiB 29.3 -SizeToleranceGiB 5`) returned **Allowed** for the stick.
2. Ventoy 1.1.19 (sha256 verified) installed in privileged CLI mode:

   ```
   Ventoy2Disk.exe VTOYCLI /I /Drive:D: /FS:EXFAT /R:5120
   ```

3. Result: `cli_done.txt = 0` (success). Disk is **MBR**, exFAT volume labelled `Ventoy` (24.3 GiB), `VTOYEFI` FAT partition (32 MiB), **5.0 GiB unallocated headroom** (~17%).
4. Created folder skeleton `/ISO`, `/AI`, `/Kiwix`, `/Apps` (initially `/Readers`, renamed 2026-12-24), `/Recovery`, `/ESP32`, `/Vault` and `Recovery/TRIAL-README.txt`; generated `MANIFEST.sha256`.
5. `Test-SurvivalOnAStickWriteVerification.ps1 -DriveLetter D` → **Pass** (14 checks, 0 failed, including `VTOYEFI` partition, folder skeleton, and manifest hash match).

Not covered by this smoke test (still requires the 1 TB target and the VM rehearsal): real payload copy, VeraCrypt container, boot testing on UEFI/legacy BIOS, Secure Boot enrollment, AI cold-start.

Note: the Ventoy 1.1.19 Windows package has no standalone `MokManager.efi`; Secure Boot key enrollment is triggered from Ventoy's own EFI files on the `VTOYEFI` partition.

## Acquisition — 2026-12-27 (1 TB Verbatim Portable SSD)

The target drive is connected. Read-only checks only; nothing was written.

| Property | Value |
|---|---|
| Model | Verbatim Portable SSD (`VID_18A5&PID_0481`) |
| Driver | USB Attached SCSI (UAS) Mass Storage Device |
| Reported size | 953.87 GiB (`Get-PhysicalDisk`), bytes 1,024,209,543,168 |
| Media / health | `SSD` / `Healthy`, firmware `0214`, bus `USB` |
| Factory layout | single MBR partition, exFAT volume label `VERBATIM SD` on `D:`, 953.86 GB; Verbatim autorun files (`Start PC.exe`, `autorun.inf`, `MAC/`, `PC/`, `.DS_Store`) |
| Serial | recorded locally in `inventory/inventory.txt` — never committed (privacy guard greps tracked files for connected serials) |
| Gate | `Test-SurvivalOnAStickTarget.ps1 -ApprovedSerial '<local serial>'` → **Allowed** (SingleUsbDisk, UniqueSerials, TargetIsUsb, TargetSerialApproved all pass); logged in `logs/target-gate.log` |

Cabling note: the drive did not enumerate at all on the first two cables (no device, no error-state entry, no Kernel-PnP attach event, and `Enum\USB` had never seen `VID_18A5`). A third cable brought it up immediately. USB-C charge-only cables are the trap here — if the drive disappears again, suspect the cable before the drive.

The trial stick was unplugged before this scan (it showed a `disk` event 51 error on 2026-12-27 21:04 while being removed); the gate requires exactly one USB storage device and the trial stick is not the target.

**Later the same evening the Stage 7 rehearsal build ran on this drive** (VM with disk passthrough): Ventoy 1.1.19 installed MBR with a 150 GiB headroom, exFAT `Ventoy` 803.81 GB + `VTOYEFI`, 190 payload files copied and verified, 18 top-level folders. The factory exFAT layout above is therefore no longer on the disk; Stage 8 has not run. Details: [rehearsal-report.md](rehearsal-report.md).

## Labeling Procedure

1. Wait until the drive is physically labelled and its serial is recorded before it is ever plugged in for writing.
2. Apply a physical label to the enclosure: `Survival on a Stick — EMERGENCY DRIVE` plus the serial's last 6 characters.
3. Run the read-only inventory to capture the exact serial:

   ```powershell
   .\scripts\Get-SurvivalOnAStickInventory.ps1 -OutputDirectory .\inventory
   ```

4. Copy the new drive's serial, model, and `SizeGiB` into the register above.
5. Run the read-only gate with that serial (it must return `Allowed` before Stage 8 is even considered):

   ```powershell
   .\scripts\Test-SurvivalOnAStickTarget.ps1 -ApprovedSerial '<serial>' -LogPath .\logs\target-gate.log
   ```

6. Commit only this `docs/media.md` update (never the raw `inventory/` files — they contain serials).

## Stage Gate

- Gate: operator confirms the purchased 1 TB drive, its serial recorded in this register, and the VM-with-passthrough rehearsal environment.
- No drive writes happen in Stage 3.

**Stage 3 status: complete (2026-12-27)** — drive acquired, read-only inventory captured, gate **Allowed**, drive still in its factory exFAT state. The serial is recorded locally only.
**Next: Stage 7 rehearsal** (VM with disk passthrough) before any Stage 8 write.
