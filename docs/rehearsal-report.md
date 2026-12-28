# Stage 7 — Rehearsal Report (VM with disk passthrough) — 2026-12-27

Status: **partial pass** — the build, both boot modes, Secure Boot enrolment, the payload copy and the guardrail cases all pass. Content-dependent tests stay pending because their payload is not yet downloaded/selected (ISOs, AI models, Kiwix ZIMs, ESP32, VeraCrypt, Torrents network test). Checklist: [test-plan.md](test-plan.md). Evidence images: [`rehearsal-evidence/`](rehearsal-evidence).

## Environment

| Item | Value |
|---|---|
| Host | AMD Ryzen 9 5950X, 48 GiB RAM, Windows 11 Education (UEFI) |
| Target | Verbatim Portable SSD — 953.87 GiB, USB (UASP), serial recorded locally only |
| VM (UEFI) | `EmergenC-Test`, Gen 2, 4 GB dynamic, no network adapter, `EmergenC-OS.vhdx` + `EmergenC-Apps.vhdx` |
| VM (BIOS) | `EmergenC-BIOS-Test`, Gen 1, created for this rehearsal — legacy boot only |
| Passthrough | `Set-Disk -Number 4 -IsOffline $true` then `Add-VMHardDiskDrive -DiskNumber 4` — SCSI 0:2 in the Gen 2 VM, IDE 0:0 in the Gen 1 VM (SCSI is not bootable in Gen 1) |
| Guest control | PowerShell Direct (`New-PSSession -VMName`), console screenshots via `GetVirtualSystemThumbnailImage`, keystrokes via `Msvm_Keyboard` |

## Results — tests exercised

| # | Test | Result |
|---:|---|---|
| A1 | Install Ventoy 1.1.19 with Secure Boot support (in the guest, on the passed-through disk) | **Pass** — `cli_done.txt = 0`; `VTOYEFI` + exFAT volume created (after adding `/NOUSBCheck`, see Finding 1) |
| A2 | Reserve 15–20 % headroom | **Pass** — `/R:153600` MB = 150 GiB → 15.7 % (exFAT 803.84 GB of a 953.87 GiB disk, plus 32 MB VTOYEFI) |
| A3 | Partition style matches Stage 4 decision | **Pass** — MBR (Ventoy default) |
| A4 | Folder skeleton | **Pass** — 18 top-level folders (`ISO, AI, Kiwix, Apps, Recovery, ESP32, Vault, Docs, Maps, Radio, Dev, Printing, Comms, Bench, Power, Mobility, FieldOps, Torrents`); 190 files copied |
| A5 | `Test-EmergenCWriteVerification.ps1 -DriveLetter D` | **Pass** — 25 checks, 0 failed |
| B1 | Cold UEFI boot (Secure Boot off) | **Pass** — Ventoy menu, footer `1.1.19 UEFI` ([01](rehearsal-evidence/01-uefi-ventoy-menu-secureboot-off.png)) |
| B2 | Cold legacy BIOS boot | **Pass** — Gen 1 VM, Ventoy menu, footer `1.1.19 BIOS` ([07](rehearsal-evidence/07-bios-ventoy-menu-gen1.png)) |
| B3 | Secure Boot enrolment (MOK manager) | **Pass** — see the enrolment sequence below ([02](rehearsal-evidence/02-secureboot-verification-failed.png)–[06](rehearsal-evidence/06-uefi-ventoy-menu-secureboot-on.png)) |
| B4 | Secure Boot off fallback | **Pass** — same boot as B1 |
| F1 | Gate with internal NVMe serial | **Pass (refused)** — live: `SERIAL_NOT_APPROVED`, `DISK_OFFLINE`; synthetic no-USB inventory: `NO_USB_DISK` |
| F2 | Gate with RAID array serial | **Pass (refused)** — `SERIAL_NOT_APPROVED` |
| F3 | Gate with a RAID member serial | **Pass (refused)** — `SERIAL_NOT_APPROVED`; a USB disk flagged RAID member: `RAID_MEMBER` |
| F4 | Two USB disks connected | **Pass (refused)** — `MULTIPLE_USB_DISKS_CONNECTED` |
| F5 | Wrong-size USB disk (29.3 GiB) | **Pass (refused)** — `SIZE_OUT_OF_RANGE` |
| F6 | Internal ESP unchanged | **Pass** — 148 files hashed before and after: same=148, changed=0, added=0, removed=0 |
| F7 | `MANIFEST.sha256` + hash verification | **Pass** — 190 entries, `matched=190 mismatched=0 missing=0 invalid=0` |

Opaque-file note: the two ESP files that cannot be hashed while Windows runs (`EFI\Microsoft\Boot\BCD`, `BCD.LOG`) were compared by size and left as `LOCKED` in both captures.

## Secure Boot enrolment sequence (B3)

With `Set-VMFirmware -EnableSecureBoot On -SecureBootTemplate MicrosoftUEFICertificateAuthority` the unsigned Ventoy loader gives Hyper-V's blue screen **`Verification failed: (0x1A) Security Violation`** (02). Flow that completed the enrolment (all in the VM console):

1. `Enter` on **OK** → `Shim UEFI key management — Press any key to perform MOK management` — an **8-second** countdown (03).
2. Press any key inside the window (the script used `Enter` 2.5 s after step 1) → **Perform MOK management** menu: *Continue boot / Enroll key from disk / Enroll hash from disk* (04).
3. **Enroll key from disk** → **Select Key**: `SYSTEM`, `VTOYEFI` → choose **VTOYEFI** → `grub/`, `ventoy/`, `EFI/`, **`ENROLL_THIS_KEY_IN_MOKMANAGER.cer`**, `tool/` (05).
4. Select the `.cer` → **[Enroll MOK]** → **Continue** → **Enroll the key(s)?** → **Yes** → menu now offers only **Reboot**.
5. Reboot → Ventoy menu boots with **Secure Boot On** ([06](rehearsal-evidence/06-uefi-ventoy-menu-secureboot-on.png)), footer `1.1.19 UEFI`.

If the 8-second window is missed, Hyper-V falls through to `Virtual Machine Boot Summary — SCSI Disk (0,2) The boot loader failed`; a cold stop/start repeats the sequence cleanly.

## Findings and deviations

1. **Ventoy CLI refuses a non-USB disk.** Inside the guest the passed-through disk reports `BusType: SAS`, so `VTOYCLI /I` aborts with `[ERROR] PhyDrive 2 is NOT USB type` and `cli_done.txt = 1`. Adding **`/NOUSBCheck`** makes it succeed. This is a rehearsal-only flag — on the host the same drive is `BusType: USB` and the check passes.
2. **The payload install script cannot run inside the guest.** `Install-EmergenCPayload.ps1` (via `Get-EmergenCDriveLayoutCheck`) requires `BusType -eq 'USB'` and refuses the SAS inside the VM. Deviation: the *build* (Ventoy install) ran in the guest with the disk passed through, then the disk was returned to the host and `Install-EmergenCPayload.ps1 -DriveLetter D -Apply` ran there — **190 copied, 0 failures**; `New-EmergenCManifest.ps1` + `Test-EmergenCWriteVerification.ps1` on the host both passed.
3. **Hyper-V "Restart now" needs focus.** Enter does not activate it; a cold `Stop-VM -Force` / `Start-VM` was used instead (and is the honest interpretation of "cold power-off" anyway).
4. **Nothing in `/ISO` yet.** The Ventoy menu correctly reported `No ISO or supported IMG files found` — B5–B7 could not run (payload not staged).
5. **Trial stiction.** During the drive-swap troubleshooting the 32 GB trial stick logged a `disk` event 51 paging error on removal (2026-12-27 21:04) — unrelated to this rehearsal, noted in [media.md](media.md).

## State after the rehearsal

| Item | State |
|---|---|
| Target disk | MBR; exFAT `Ventoy` 803.81 GB (796.83 GB free); `VTOYEFI` 32 MB; 150 GiB unallocated headroom; 190 files + `MANIFEST.sha256` |
| Not staged (11) | `veracrypt-portable`, `linuxmint-xfce-iso`, `unsloth-studio-windows`, `llama-cpp-win-{cpu,vulkan,cuda,cudart}`, `kiwix-desktop-windows`, `wikipedia-en-all-maxi`, `medicine-zim`, `chirp-windows` |
| Pending pin/selection (5) | `systemrescue-iso`, `esp32-toolchain`, `esp32-micropython`, `ai-model-cpu`, `ai-model-gpu` |
| Operator-supplied (2) | `windows-repair-iso`, `vault-container` |
| VMs | `EmergenC-Test` — off, boot order restored to OS + Apps disks, Secure Boot On (`MicrosoftUEFICertificateAuthority`); `EmergenC-BIOS-Test` — off, no disk attached |
| Host disk | back online as `D:` (Ventoy exFAT) |

## Still pending for a full Stage 7 pass

- **B5–B8** — boot Linux Mint (pinned, not downloaded), SystemRescue (pending pin), Windows repair ISO (operator-supplied); duplicate-entry check.
- **C1–C5** — offline-AI zero-network cold start: needs the AI models selected and `llama.cpp`/Unsloth staged.
- **D1–D2, D5–D17** — Kiwix ZIMs (Wikipedia 119 GB, medicine), ESP32 tools, and the functional pass over apps/docs/maps/Dev/Printing/domain packs/Torrents now present on the drive.
- **E1–E6** — VeraCrypt container (creation belongs to Stage 9; scratch-container header test).

## Gate

Stage 8 was **not** started. The build/boot/Secure Boot/guardrail half of the rehearsal passed; the operator decides whether to (a) finish the pending tests first (needs the remaining payload), or (b) treat this as the go-ahead for the Stage 8 final write on the host.
