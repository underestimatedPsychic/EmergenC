# Stage 2 — Read-Only Inventory Summary

Date: 2026-12-23 (local). Collected with `scripts/Get-SurvivalOnAStickInventory.ps1` (read-only).

Raw output with serial numbers is stored locally in `inventory/` and is gitignored. This page is the **redacted** record (no serial numbers, no machine/user names).

## Host Hardware

| Item | Value |
|---|---|
| CPU | AMD Ryzen 9 5950X, 16 cores / 32 threads |
| RAM | 48 GiB DDR4-3600 |
| GPU | NVIDIA GeForce RTX 5060 Ti, 16 GB VRAM (driver 610.88) |
| OS | Windows 11 Education, build 26300, x64 |
| Firmware | UEFI |
| Hypervisor | Present (Windows reports `HypervisorPresent = True`) |
| PowerShell | 7.6.11 (Pester 6.1.0 available) |

## Disk Inventory

| Disk | Role | Bus | Capacity (GiB) | Volumes / partitions | Disposition |
|---:|---|---|---:|---|---|
| 0 | Internal system/boot NVMe | NVMe | 465.76 | Recovery, System (ESP), Reserved, `C:` OS (NTFS) | **PROTECTED** — boot/system |
| 1 | AMD-RAID Array 1 | RAID | 7,451.49 | Reserved, `Z:` RAID (NTFS) | **PROTECTED** — controller RAID array |
| 2 | RAID member SSD (offline) | RAID | 111.79 | Reserved, Basic (no drive letter) | **PROTECTED** — RAID member, offline |
| 3 | RAID member SSD | RAID | 465.76 | Reserved, `O:` New Volume (NTFS) | **PROTECTED** — RAID member |
| 4 | Connected USB flash drive ("Music") | USB | 29.3 | `D:` Music (exFAT) | **PROTECTED — NOT the target**; must be unplugged before any destructive stage |

## Storage Spaces / Virtual Disks

- Storage pools: `Primordial` only (`IsPrimordial = True`).
- Virtual disks: **0**.
- Storage subsystem: healthy.

## Free Space at Inventory Time

| Volume | Used (GiB) | Free (GiB) |
|---|---:|---:|
| `C:` OS | 241.9 | 222.6 |
| `O:` New Volume | 283.2 | 182.5 |
| `Z:` RAID | 5,598.3 | 1,853.2 |
| `D:` Music (USB) | 0.5 | 28.8 |

## Key Findings

1. **No approved target is present.** The planned 1 TB external SSD is not yet purchased/connected. The only connected USB device is a 32 GB exFAT "Music" drive.
2. **The AMD-RAID array exposes raw member disks** (disk 2 and disk 3) alongside the array disk (disk 1), all with `BusType = RAID`. This confirms the need for the explicit RAID-member refusal rule in `scripts/SurvivalOnAStick.Guardrail.psm1`; any script that only filtered by bus type or drive letter would be unsafe.
3. **The safety gate refuses the connected USB drive** for two reasons: serial not approved and size 29.3 GiB outside 931 ± 60 GiB. Verified with `scripts/Test-SurvivalOnAStickTarget.ps1` (see below).

## Guardrail Verification (Read-Only)

```
.\scripts\Test-SurvivalOnAStickTarget.ps1 -ApprovedSerial ''
Decision: Refused
Target:   [4] VendorCo ProductCode | bus USB | 29.3 GiB
REFUSED  NO_APPROVED_SERIAL: No approved target serial was supplied.
REFUSED  SIZE_OUT_OF_RANGE: Disk 'VendorCo ProductCode' is 29.3 GiB; expected 931 +/- 60 GiB.

.\scripts\Test-SurvivalOnAStickTarget.ps1 -ApprovedSerial '<serial of the 32 GB Music stick>'
Decision: Refused
REFUSED  SIZE_OUT_OF_RANGE: Disk ... is 29.3 GiB; expected 931 +/- 60 GiB.
```

Pester guardrail suite: `Invoke-Pester -Path .\scripts\tests\SurvivalOnAStick.Guardrail.Tests.ps1` → **17 passed, 0 failed**.

## Stage 8 Preconditions Implied by This Inventory

- The 32 GB USB "Music" drive must be unplugged before Stage 8.
- The target 1 TB SSD must be the **only** USB storage device connected during Stage 8.
- The target serial recorded in [media.md](media.md) is the only allowed serial.
- No writes were performed during Stage 2.
