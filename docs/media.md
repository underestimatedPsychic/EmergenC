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
| Target | `EmergenC — EMERGENCY DRIVE` | *(pending)* | *(pending)* | 1 TB | *(≈931)* | *(pending)* | **not purchased** |
| Rehearsal | VM virtual disk / passed-through target | n/a | n/a | n/a | n/a | n/a | VM with disk passthrough |
| Non-target (recorded) | "Music" USB flash drive | VendorCo ProductCode | *(see local `inventory/inventory.txt`)* | 32 GB | 29.3 | in use | **PROTECTED — must be unplugged for Stage 8** |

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
