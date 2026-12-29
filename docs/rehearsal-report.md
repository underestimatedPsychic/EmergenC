# Stage 7 — Rehearsal Report (VM with disk passthrough) — 2026-12-27

Status: **partial pass** — the build, both boot modes, Secure Boot enrolment, the payload copy, the two ISO boots, the offline-AI `llama.cpp` run and the guardrail cases all pass. Unsloth Studio's first-run install **failed offline** (C1); content-dependent tests stay pending because their payload is not yet downloaded/selected (Kiwix Wikipedia ZIM, ESP32 functional pass, VeraCrypt container, Torrents network test, the Windows repair ISO). Checklist: [test-plan.md](test-plan.md). Evidence images: [`rehearsal-evidence/`](rehearsal-evidence).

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
| C1 | Launch Unsloth Studio from `/AI` with no network | **Fail (needs the internet)** — `/AI/Unsloth-Desktop-Windows-x64.exe` is an installer; after Get Started and Continue it tried to install its runtime and stopped at *"Setup ran into a problem — Installation failed: uv could not be installed"* ([16](rehearsal-evidence/16-unsloth-offline-install-failed.png)). See Finding 12 for the log |
| C2 | Load a local model in Unsloth Studio, run a prompt | **Not achievable offline** — C1 fails before a model can be loaded; `llama.cpp` (C3) is the offline path |
| C3 | `llama.cpp` CPU build on a small model, no network | **Pass** — `llama-cli.exe` (b13691 CPU build) on `Qwen3.5-4B-Q4_K_M.gguf`: generation **8.1 t/s**, prompt **19.5 t/s**, 76.6 s for 48 tokens, exit 0, 4 vCPU / 8 GB. Needed `/AI/vc_redist.x64.exe` first (Finding 8) |
| C4 | `llama.cpp` CUDA/Vulkan build | **Not run** — the Hyper-V VM has no GPU; the CUDA/Vulkan builds remain host-GPU-only (documented) |
| C5 | Models load from `/AI/models` only | **Pass** — the run read `E:\AI\models\Qwen3.5-4B-Q4_K_M.gguf` from the passed-through drive; no adapter existed in the guest (`Get-NetAdapter` empty, `Test-Connection 1.1.1.1` fails, notice area shows the disconnected globe) |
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

## Offline-AI zero-network tests (C1–C5)

Setup: the Windows test VM was booted from its own `EmergenC-OS.vhdx` (it has **no network adapter at all** — `Get-NetAdapter` returns nothing, `Test-Connection 1.1.1.1` fails, and the notice area shows the disconnected globe) with the target drive passed through as a data disk (`E:`). The Windows disk needs the `MicrosoftWindows` Secure Boot template to boot — see Finding 9.

`llama.cpp` (C3/C5): the CPU build `llama-b13691-bin-win-cpu-x64.zip` was expanded to `C:\ec-ai\llama-cpu` in the guest, and `Qwen3.5-4B-Q4_K_M.gguf` was loaded straight from the drive:

```text
llama-cli.exe -m E:\AI\models\Qwen3.5-4B-Q4_K_M.gguf
              -p "In one sentence, what is a Faraday cage?"
              -n 48 -c 2048 --single-turn --simple-io
exit 0 · 76.6 s · prompt 19.5 t/s · generation 8.1 t/s · 4 vCPU / 8 GB
```

The output was still inside the model's "thinking" block at 48 tokens, so no final sentence was printed — generation itself is verified. The model is read from `/AI/models` on the drive (C5 ✓).

Unsloth Studio (C1/C2) — **fails offline**: `/AI/Unsloth-Desktop-Windows-x64.exe` is an **installer** (`Unsloth Setup`, [14](rehearsal-evidence/14-unsloth-first-run-zero-network.png)), not a portable app. `/S` installs it silently to `%LOCALAPPDATA%\Unsloth Studio (Desktop)\unsloth-studio.exe`. On the zero-network desktop the app opens, **Get Started** leads to *"Windows will ask for permission — Approve Registry Console Tool once to turn on long file paths"* ([15](rehearsal-evidence/15-unsloth-install-permission-prompt.png)); with UAC off and long paths already enabled the consent screen was clicked through, and the install then ran its own bootstrap: *"Installing Python … requesting managed Python 3.13"*, then *"Installing uv package manager"* — winget failed (`0x8a15000f : Data required by the source is missing`), and the fallback downloads of `uv 0.13.5` from `releases.astral.sh` and `github.com` both failed DNS — **`Installation failed: uv could not be installed`** ([16](rehearsal-evidence/16-unsloth-offline-install-failed.png)). So **C1 fails (needs the internet once)** and C2 cannot be reached offline. `llama.cpp` is the offline path; `/AI/README.html` (authored from this finding) tells the operator so.

## Pre-Stage 8 verification passes (2026-12-28, host workstation)

Run on the host (Ryzen 9 5950X, 48 GB RAM, **RTX 5060 Ti 16 GB**, driver 610.88, Windows 11 Education) with the target drive as `D:`. The host was used because the GPU builds need a real GPU; `llama.cpp` never opens a socket, so the network being present does not affect the result.

| Gate | Result |
|---|---|
| **`llama.cpp` CUDA 12.4 + Gemma 12B** | **Pass** — `llama-b13691-bin-win-cuda-12.4-x64.zip` + `cudart-…zip` extracted into one folder (`C:\ec-ai\llama-cuda`), `vc_redist.x64.exe` already installed. `llama-cli.exe -m D:\AI\models\gemma-4-12b-it-Q4_K_M.gguf -p "…" -ngl 99 -n 160 --single-turn --simple-io` → **exit 0**, no `0xC0000135`, GPU in use (14.8 GB VRAM, 99 % util), **prompt 82.7 t/s, generation 49.3 t/s**, 30.1 s with the GPU idle (12.0 t/s while a background server held 15 GB — Finding 15). Answers by thinking first, then the sentence |
| **`llama.cpp` Vulkan + Qwen 4B** | **Pass** — Vulkan build extracted to `C:\ec-ai\llama-vk`; same invocation against `Qwen3.5-4B-Q4_K_M.gguf` → **exit 0**, GPU in use, **prompt 87.8 t/s, generation 104.0 t/s**, 25.1 s with the GPU idle (1.1 t/s while contended). CPU build remains the fallback |
| **Kiwix medicine ZIM** | **Partial** — Kiwix Desktop 2.5.1 opens `zimgit-medicine_en_2024-08.zim` offline and lists all 12 documents ([17](rehearsal-evidence/17-kiwix-medicine-home-documents.png)); opening one hands the PDF to the system reader, and the extracted book renders in **SumatraPDF from the drive** — bookmarks, page text and photo ([19](rehearsal-evidence/19-zim-pdf-sumatrapdf.png); `pypdf` counts 49 pages). **Search returns nothing** — see Finding 13 ([18](rehearsal-evidence/18-kiwix-medicine-search-no-results.png)). SHA-256 matches `MANIFEST.sha256` |
| **Kiwix NHS Medicines ZIM (added this pass)** | **Pass** — the searchable ZIM (`nhs.uk_en_medicines_2026-09b.zim`, now in `/FieldOps`) searches offline: *paracetamol* → **117 results** with titles and word counts ([20](rehearsal-evidence/20-kiwix-nhs-medicines-search.png)) |
| **`esptool` 5.7.0 + MicroPython 1.29.0** | **Pass (no board attached)** — `esptool-v5.7.0-windows-amd64.zip` is a standalone binary (no Python, no network): `esptool.exe version` → `esptool v5.7.0`; `--help` lists the full command set; `esptool.exe --port COM1 chip-id` reached the serial stack and reported *Failed to connect to Espressif device: No serial data received* (COM1 is the motherboard port; no ESP32 wired). `espsecure`/`espefuse`/`esp_rfc2217_server` present. SHA-256 of the zip and of `ESP32_GENERIC-20260824-v1.29.0.bin` match the manifest |
| **VeraCrypt scratch-container E1–E6** | **Pass** (2026-12-28, elevated) — VeraCrypt Portable 1.26.31 extracted from `/Recovery/VeraCrypt` to `C:\ec-ai\veracrypt`; a 10 MB scratch container `C:\ec-ai\vc\scratch.hc` (AES / SHA-512 / FAT, `/create … /quick /silent`) made and tested: **E1** no drive letter until mounted · **E2** mount → `X:` → two files written → unmount → remount: both SHA-256 hashes unchanged · **E3** the two 64 KB header areas (primary at offset 0, embedded backup at the end of the volume) copied to `header-primary-backup.bin` / `header-tail-backup.bin` off-container · **E4** on a copy, primary header overwritten with random bytes → VeraCrypt **exit 1, no drive letter**; embedded backup header overwritten too → **exit 1** again · **E5** headers written back → copy SHA-256 equals the original, mount exit 0, both files present with the recorded hashes (`header-test.txt` 94 B, `second-file.bin` 4096 B) · **E6** the original container's SHA-256 unchanged, and **no real vault exists yet** (`vault-container` is operator-supplied — creation is Stage 9) |

**Payload gap closed in this pass:** 11 pinned Kiwix ZIMs (1.71 GB — Stack Exchange ×7, NHS Medicines, water, food prep, USDA canning) were staged but had **never been copied to the drive**. `Install-EmergenCPayload.ps1 -DriveLetter D -Apply` copied them (204 items; the only failure was `ai-model-gpu`, because `llama-cli` had the model memory-mapped while the copy ran — re-hashed afterwards, unchanged and correct). Drive manifest regenerated: **206 files, 206/206 verified**, 25-check verification **Pass**, 782.3 GB free.

## Findings and deviations

1. **Ventoy CLI refuses a non-USB disk.** Inside the guest the passed-through disk reports `BusType: SAS`, so `VTOYCLI /I` aborts with `[ERROR] PhyDrive 2 is NOT USB type` and `cli_done.txt = 1`. Adding **`/NOUSBCheck`** makes it succeed. This is a rehearsal-only flag — on the host the same drive is `BusType: USB` and the check passes.
2. **The payload install script cannot run inside the guest.** `Install-EmergenCPayload.ps1` (via `Get-EmergenCDriveLayoutCheck`) requires `BusType -eq 'USB'` and refuses the SAS inside the VM. Deviation: the *build* (Ventoy install) ran in the guest with the disk passed through, then the disk was returned to the host and `Install-EmergenCPayload.ps1 -DriveLetter D -Apply` ran there — **190 copied, 0 failures**; `New-EmergenCManifest.ps1` + `Test-EmergenCWriteVerification.ps1` on the host both passed.
3. **Hyper-V "Restart now" needs focus.** Enter does not activate it; a cold `Stop-VM -Force` / `Start-VM` was used instead (and is the honest interpretation of "cold power-off" anyway).
4. **Nothing in `/ISO` yet.** The Ventoy menu correctly reported `No ISO or supported IMG files found` — B5–B7 could not run (payload not staged). Later the same night the Linux Mint ISO was downloaded and **B5 passed** (191 files on the drive, `MANIFEST.sha256` 191/191; Mint 22.3 XFCE live desktop with Secure Boot On — [08](rehearsal-evidence/08-ventoy-menu-with-mint-iso.png)–[10](rehearsal-evidence/10-mint-xfce-live-desktop.png)).
5. **`Stop-VM -Force` does not power off a guest that ignores the shutdown request.** `-Force` only suppresses confirmation; Hyper-V still asks the guest to shut down and the Mint live session never answers — after ~10 minutes the call returned and the VM was still `Running`. `Stop-VM -TurnOff -Force` stops it in 0.6 s. Use `-TurnOff` for Linux guests (the Windows test VM answers the graceful request, which is why earlier stops looked fine). A hot-remove of the SCSI pass-through disk from the running VM did work.
6. **SystemRescue 13.04 needs Secure Boot Off (B6).** With Secure Boot On and the enrolled Ventoy MOK key, `systemrescue-13.04-amd64.iso` in Ventoy *normal mode* dropped to a GNU GRUB 2.2.16-1 `grub>` shell ([12](rehearsal-evidence/12-systemrescue-grub-prompt-sb-on.png)) and *grub2 mode* returned to the Ventoy menu. With `Set-VMFirmware -EnableSecureBoot Off` the same ISO boots straight to the SystemRescue console (root auto-login, [13](rehearsal-evidence/13-systemrescue-console-sb-off.png)); Mint booted fine with Secure Boot On. This is the plan's documented Secure Boot-off fallback — record it for the operator card: **if SystemRescue is needed on a Secure Boot machine, disable Secure Boot (or use the legacy BIOS path)**. Secure Boot was restored to On after the test.
7. **Trial stiction.** During the drive-swap troubleshooting the 32 GB trial stick logged a `disk` event 51 paging error on removal (2026-12-27 21:04) — unrelated to this rehearsal, noted in [media.md](media.md).
8. **`llama.cpp` needs the VC++ x64 runtime (payload gap — fixed).** On a clean Windows install `llama-cli.exe` exits `-1073741515` (`0xC0000135`, DLL not found) because `msvcp140.dll` / `vcruntime140*.dll` are absent. Fix: **`/AI/vc_redist.x64.exe`** (Microsoft Visual C++ v14 Redistributable 14.52.37025, 18 MB) — install it before running `llama.cpp` (`/install /quiet /norestart`, exit 0, no reboot needed). The file is now on the drive **and in the manifest** (`vc-redist-x64`), and [payload.md](payload.md) / [THIRD_PARTY.md](../THIRD_PARTY.md) list it. Operator card: *on a fresh Windows, run `/AI/vc_redist.x64.exe` first*.
9. **The Windows OS disk needs a different Secure Boot template than Ventoy.** With `EnableSecureBoot On` and template `MicrosoftUEFICertificateAuthority` the OS vhdx did not boot; the firmware fell through to the passed-through Ventoy disk. `Set-VMFirmware -SecureBootTemplate MicrosoftWindows` boots Windows normally (PSDirect works). Rehearsal-only detail, but worth knowing: a real machine boots its own Windows with the Microsoft keys, not the Ventoy MOK.
10. **Attaching the pass-through disk changes the boot order.** `Add-VMHardDiskDrive` puts the new disk first, so the VM booted Ventoy instead of its OS. Re-run `Set-VMFirmware -BootOrder $os, $apps, $target` after attaching (and remember that `Get-VMFirmware` without arguments leaves `BootOrder` as-is only when the list is complete).
11. **`llama.cpp` b13691 flags.** `-no-cnv` does not exist in this build; use `--single-turn` (alias `-st`) and `--simple-io`. Model "thinking" output counts against `-n`, so a short `-n` shows only the reasoning block.
12. **Unsloth Studio cannot be installed offline (C1 fail).** Its bootstrap needs the network: it asks for a managed **Python 3.13**, then installs **`uv`** — via winget (fails offline with `0x8a15000f : Data required by the source is missing`) and then by downloading `uv 0.13.5` from `releases.astral.sh` / `github.com` (both fail with `The remote name could not be resolved`), ending in *Installation failed: uv could not be installed*. It is also a **two-stage installer** (`/S` installs the shell; the runtime is downloaded on first launch). Consequence: Unsloth Studio stays on the drive as an optional "you have internet once" tool, but the **offline** AI path is `llama.cpp`. New `/AI/README.html` documents that, the `vc_redist` prerequisite, the exact `llama-cli` command and the GPU builds. Rehearsal-only tweaks used to get that far: guest `EnableLUA = 0` (no UAC prompt) and `LongPathsEnabled = 1`.
13. **The medicine ZIM is not WikiMed and cannot be searched.** `zimgit-medicine_en_2024-08.zim` ("Medical Library", built by `nautiluszim 1.1.1`) holds **12 PDF books** (`files/*.pdf` — Emergency War Surgery, Where There is No Doctor/Dentist, A Book for Midwives, First Aid, Wound Closure Manual, Survival and Austere Medicine, Wilderness Medicine Course, Personal Wilderness Medical Kit, Tongue Diagnosis in Chinese Medicine, HHS Pandemic Influenza Plan, Encyclopedia of Knots) plus a static viewer. `libzim` reports `article_count = 1`, **no title index**, and a 24 KB `fulltext/xapian` stub — full-text queries return **0 results** for *cholera*, *dehydration*, *shock*, *patient*, *pain*, so Kiwix's search box answers *No results were found*. Documentation called it "WikiMed" (a different product) and told the operator to "search the medicine ZIM for drug information" — both wrong and now corrected in `/FieldOps/README.html`. **Use the NHS Medicines A to Z ZIM (`/FieldOps/nhs.uk_en_medicines_2026-09b.zim`) for searchable drug reference** (117 hits for *paracetamol*), and browse the Medical Library's documents from its home page.
14. **Kiwix does not render PDFs in-app.** Clicking a Medical Library card raises *"Save or Open file — What should Kiwix do with this file?"*; **Open file** hands the PDF to the system reader (Nitro PDF Pro on the host rendered its bookmark tree and pages; `pypdf` counted 49 pages with text). Keep a PDF reader available offline — **SumatraPDF is on the drive (`/Apps/SumatraPDF-3.6.1-64.exe`)** and renders a Medical Library book correctly ([19](rehearsal-evidence/19-zim-pdf-sumatrapdf.png)).
15. **GPU tests need the VRAM to themselves.** An `unsloth` install on the host keeps a `llama-server.exe` holding ~15 of the 16 GB, and the app *restarts it within a minute* of being stopped. Contended numbers: Gemma 12B + CUDA **12.0 t/s** (vs **49.3 t/s** idle) and Qwen 4B + Vulkan **1.1 t/s** (vs **104.0 t/s** idle); a `-c 2048` run on Gemma 12B under contention stalled for >20 minutes and was killed. Operator card: close other model servers before running `llama.cpp`, and note that Gemma 12B at a large context can exhaust 16 GB.
16. **`Install-EmergenCPayload.ps1` fails on a mapped model file** — `ai-model-gpu` reported `CopyFailed: The requested operation cannot be performed on a file with a user-mapped section open` because `llama-cli` still had the GGUF open on the drive. Nothing was corrupted (destination re-hashed, still correct); re-run the copy after closing the reader.
17. **Running an app straight from the drive writes to the drive.** Launching `/Apps/SumatraPDF-3.6.1-64.exe` on a PDF left `Apps\SumatraPDF-settings.txt` and `Apps\sumatrapdfcache\*.png` behind (the manifest grew 206 → 208). Both were removed and the manifest regenerated before the gate; but the operator should expect read/write churn in app folders — verify `MANIFEST.sha256` after a session that used apps from the drive.
18. **VeraCrypt Portable 1.26.31 ships as a 42 MB extractor, not a single exe.** `/Recovery/VeraCrypt/VeraCrypt.Portable.1.26.31.exe` is a VeraCrypt Setup Wizard (`/S` did not extract silently; run interactively, accept the licence, and it extracts 787 files — `VeraCrypt-x64.exe`, `VeraCrypt Format-x64.exe`, `VeraCryptExpander-x64.exe`, `veracrypt-x64.sys`, docs, languages). Extract it **off the drive** (default path is under the drive folder it sits in); on first mount from an elevated prompt the `veracrypt` driver service installs itself silently and is removed again when the last volume unmounts (`sc query veracrypt` → not installed afterwards). CLI switches that worked: `/create <file> /size 10M /password … /hash sha512 /encryption AES /filesystem FAT /quick /silent /force`, then `/v <file> /l X /p … /hash sha512 /q /silent` to mount and `/u X /q /silent` to unmount (note `/quick`, not `/q`, for the Format wizard).
19. **Rehearsal tooling only: `Mount` is a PowerShell alias.** In this repo's scratch scripts a helper named `Mount` was shadowed by the built-in alias `mount` → `New-PSDrive`, so the script sat at an interactive `Root:` prompt instead of running and the helper looked dead. Alias-safe names (`VcMount`) fixed it — nothing to do with the product, but worth knowing if similar helper functions are ever written in the repo's scripts.

## State after the rehearsal

| Item | State |
|---|---|
| Target disk | MBR; exFAT `Ventoy` 803.81 GB (782.3 GB free, 21.5 GB payload); `VTOYEFI` 32 MB; 150 GiB unallocated headroom; **206 files** + `MANIFEST.sha256` (206/206 verified, 25-check verification Pass) — includes the 11 domain-pack ZIMs (1.71 GB) copied 2026-12-28 |
| Not staged (2) | `wikipedia-en-all-maxi` (119 GB — left for the Stage 8 write), `chirp-windows` (Cloudflare 403 — needs a browser download) |
| Pending pin/selection | **none** — SystemRescue 13.04, esptool 5.7.0, MicroPython 1.29.0, Qwen3.5-4B Q4_K_M, Gemma 4 12B Q4_K_M and the VC++ redistributable 14.52.37025 pinned 2026-12-28 and copied to the drive |
| Operator-supplied (2) | `windows-repair-iso`, `vault-container` |
| VMs | `EmergenC-Test` — off, boot order restored to OS + Apps disks, Secure Boot On (`MicrosoftUEFICertificateAuthority`), memory back to 4 GB dynamic (2–6 GB); `EmergenC-BIOS-Test` — off, no disk attached |
| Host disk | back online as `D:` (Ventoy exFAT) |

## Still pending for a full Stage 7 pass

- **B7–B8** — B7 Windows repair ISO (operator-supplied, not staged) and B8 duplicate-entry check remain.
- **C1–C2** — Unsloth Studio needs the internet once (Finding 12), so C1 fails and C2 is not reachable offline; **C3/C4/C5 pass** (CPU in the VM, CUDA + Vulkan on the host GPU).
- **D** — Kiwix (D1–D2: the medicine ZIM opens but has no search index — Finding 13; the NHS ZIM searches — §Pre-Stage 8), ESP32 (`esptool` runs standalone; a real `chip-id`/flash needs a board on the serial port), and the functional pass over the apps/docs/maps/Dev/Printing/domain packs/Torrents present on the drive.
- ~~**E** — VeraCrypt~~ **E1–E6 pass** (2026-12-28, scratch container); the real vault is created in Stage 9.

## Gate

Stage 8 was **not** started. The build/boot/Secure Boot/guardrail half of the rehearsal, the offline-AI `llama.cpp` runs (CPU in the VM; CUDA and Vulkan on the host GPU) and the VeraCrypt scratch-container header tests (E1–E6) passed; the operator decides whether to (a) finish the remaining tests first (B7 Windows repair ISO, B8 duplicate-entry check, D Wikipedia ZIM / ESP32 with a board / app functional pass), or (b) treat this as the go-ahead for the Stage 8 final write on the host.
