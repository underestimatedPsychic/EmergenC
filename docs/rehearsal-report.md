# Stage 7 — Rehearsal Report (VM with disk passthrough) — 2026-12-27

Status: **partial pass** — the build, both boot modes, Secure Boot enrolment, the payload copy, the first ISO boot and the guardrail cases all pass. Content-dependent tests stay pending because their payload is not yet downloaded/selected (AI models, Kiwix ZIMs, ESP32, VeraCrypt, Torrents network test, the other ISOs). Checklist: [test-plan.md](test-plan.md). Evidence images: [`rehearsal-evidence/`](rehearsal-evidence).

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
| B5 | Boot the Linux Mint ISO | **Pass** — Mint 22.3 XFCE live desktop reached with Secure Boot **On** — Ventoy menu listed `linuxmint-22.3-xfce-64bit.iso` ([08](rehearsal-evidence/08-ventoy-menu-with-mint-iso.png)); Enter → Ventoy mode menu (*Boot in normal mode / grub2 / checksum*) → the ISO's GNU GRUB 2.12 menu ([09](rehearsal-evidence/09-mint-iso-grub-menu.png)) → desktop ([10](rehearsal-evidence/10-mint-xfce-live-desktop.png)) |
| B6 | Boot the SystemRescue ISO | **Pass with Secure Boot Off** — Ventoy menu lists both ISOs ([11](rehearsal-evidence/11-ventoy-menu-two-isos.png)); `systemrescue-13.04-amd64.iso` → mode menu → **Secure Boot On**: normal mode drops to a `grub>` prompt ([12](rehearsal-evidence/12-systemrescue-grub-prompt-sb-on.png)), grub2 mode returns to the Ventoy menu; **Secure Boot Off**: boots to the SystemRescue 13.04 console, `root` auto-login ([13](rehearsal-evidence/13-systemrescue-console-sb-off.png)). Use the Secure Boot-off fallback for this ISO. |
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
4. **Nothing in `/ISO` yet.** The Ventoy menu correctly reported `No ISO or supported IMG files found` — B5–B7 could not run (payload not staged). Later the same night the Linux Mint ISO was downloaded and **B5 passed** (191 files on the drive, `MANIFEST.sha256` 191/191; Mint 22.3 XFCE live desktop with Secure Boot On — [08](rehearsal-evidence/08-ventoy-menu-with-mint-iso.png)–[10](rehearsal-evidence/10-mint-xfce-live-desktop.png)).
5. **`Stop-VM -Force` does not power off a guest that ignores the shutdown request.** `-Force` only suppresses confirmation; Hyper-V still asks the guest to shut down and the Mint live session never answers — after ~10 minutes the call returned and the VM was still `Running`. `Stop-VM -TurnOff -Force` stops it in 0.6 s. Use `-TurnOff` for Linux guests (the Windows test VM answers the graceful request, which is why earlier stops looked fine). A hot-remove of the SCSI pass-through disk from the running VM did work.
6. **SystemRescue 13.04 needs Secure Boot Off (B6).** With Secure Boot On and the enrolled Ventoy MOK key, `systemrescue-13.04-amd64.iso` in Ventoy *normal mode* dropped to a GNU GRUB 2.2.16-1 `grub>` shell ([12](rehearsal-evidence/12-systemrescue-grub-prompt-sb-on.png)) and *grub2 mode* returned to the Ventoy menu. With `Set-VMFirmware -EnableSecureBoot Off` the same ISO boots straight to the SystemRescue console (root auto-login, [13](rehearsal-evidence/13-systemrescue-console-sb-off.png)); Mint booted fine with Secure Boot On. This is the plan's documented Secure Boot-off fallback — record it for the operator card: **if SystemRescue is needed on a Secure Boot machine, disable Secure Boot (or use the legacy BIOS path)**. Secure Boot was restored to On after the test.
7. **Trial stiction.** During the drive-swap troubleshooting the 32 GB trial stick logged a `disk` event 51 paging error on removal (2026-12-27 21:04) — unrelated to this rehearsal, noted in [media.md](media.md).

## State after the rehearsal

| Item | State |
|---|---|
| Target disk | MBR; exFAT `Ventoy` 803.81 GB (782.3 GB free); `VTOYEFI` 32 MB; 150 GiB unallocated headroom; **204 files** + `MANIFEST.sha256` (204/204 verified, 25-check verification Pass) |
| Not staged (2) | `wikipedia-en-all-maxi` (119 GB — left for the Stage 8 write), `chirp-windows` (Cloudflare 403 — needs a browser download) |
| Pending pin/selection | **none** — SystemRescue 13.04, esptool 5.7.0, MicroPython 1.29.0, Qwen3.5-4B Q4_K_M and Gemma 4 12B Q4_K_M pinned 2026-12-28 and copied to the drive |
| Operator-supplied (2) | `windows-repair-iso`, `vault-container` |
| VMs | `EmergenC-Test` — off, boot order restored to OS + Apps disks, Secure Boot On (`MicrosoftUEFICertificateAuthority`); `EmergenC-BIOS-Test` — off, no disk attached |
| Host disk | back online as `D:` (Ventoy exFAT) |

## Still pending for a full Stage 7 pass

- **B6–B8** — B6 SystemRescue: **passed (Secure Boot Off)**. B7 Windows repair ISO (operator-supplied, not staged) and B8 duplicate-entry check remain.
- **C1–C5** — offline-AI zero-network cold start: `llama.cpp` (4 builds), Unsloth Studio and both GGUF models are now on the drive — needs a VM session with the network disconnected.
- **D1–D2, D5–D17** — Kiwix ZIMs (Wikipedia 119 GB still not staged; the medicine ZIM and Kiwix Desktop are now on the drive), ESP32 tools (esptool + MicroPython now on the drive), and the functional pass over the apps/docs/maps/Dev/Printing/domain packs/Torrents present on the drive.
- **E1–E6** — VeraCrypt container (VeraCrypt is now on the drive; container creation belongs to Stage 9; scratch-container header test).

## Gate

Stage 8 was **not** started. The build/boot/Secure Boot/guardrail half of the rehearsal passed; the operator decides whether to (a) finish the pending tests first (needs the remaining payload), or (b) treat this as the go-ahead for the Stage 8 final write on the host.
