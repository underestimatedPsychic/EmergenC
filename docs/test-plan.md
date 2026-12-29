# Stage 7 — Rehearsal Test Plan (VM with Disk Passthrough)

Status: **IN PROGRESS — rehearsal runs 2026-12-27/28** (VM with disk passthrough) plus the 2026-12-28 host passes: build A1–A5, boot B1–B7 (UEFI, legacy BIOS, Secure Boot enrolment, Linux Mint live with Secure Boot on, SystemRescue console with Secure Boot off, Windows 11 Setup from `windows-repair.iso`), guardrail F1–F7, offline AI C3/C4/C5 (CPU in the VM, CUDA + Vulkan on the host RTX 5060 Ti) and VeraCrypt E1–E6 (scratch container: mount, header backup, corruption, restore) all pass; C1 **failed** (Unsloth Studio needs the internet once) so C2 is not reachable offline; D2/D5 partial (medicine ZIM opens but is unsearchable; `esptool` standalone verified with no board); **B8 documented** (no hardware boot menu recorded); the remaining D pass is pending. Results, evidence images and findings: [rehearsal-report.md](rehearsal-report.md). This is the checklist to run when media exists.

Nothing in this plan is destructive to the host. All tests happen inside the VM with a virtual disk or a passed-through target disk.

## Preparation

1. Record the **internal ESP baseline** before touching anything (from an elevated prompt):
   - Mount the internal system ESP read-only (e.g. `mountvol S: /S`), list and hash its files:
     `Get-ChildItem S:\EFI -Recurse -File | Get-FileHash -Algorithm SHA256 | Export-Csv internal-esp-baseline.csv`
   - Unmount: `mountvol S: /D`
2. Create the VM (Hyper-V available; VirtualBox acceptable):
   - For early rehearsal: attach a **virtual disk** matching the target layout.
   - For realistic testing: pass the physical USB SSD through to the VM (Hyper-V `Set-VMDrive ... -Path` physical disk or `Add-VMHardDiskDrive -DiskNumber`, with the host disk offlined first).
3. Confirm the guardrail gate reports `Allowed` for the passed-through target serial, and `Refused` for every other disk:

   ```powershell
   .\scripts\Test-EmergenCTarget.ps1 -ApprovedSerial '<target serial>' -LogPath .\logs\target-gate.log
   ```

4. Confirm **only one** USB storage device is connected (unplug the 32 GB "Music" drive).

## Test Checklist

### A. Build

| # | Test | Expected | Result |
|---:|---|---|---|
| A1 | Install Ventoy 1.1.19 with Secure Boot Support enabled | `VTOYEFI` partition + single exFAT volume created | |
| A2 | Reserve 15–20% headroom | Unallocated space or exFAT kept ≤80–85% full | |
| A3 | Confirm partition style (MBR default / GPT alternative) | Matches Stage 4 decision | |
| A4 | Copy folder skeleton (`/ISO`, `/AI`, `/Kiwix`, `/Apps`, `/Recovery`, `/ESP32`, `/Vault`) | All folders exist, exFAT readable by Windows | |
| A5 | `Test-EmergenCWriteVerification.ps1 -DriveLetter <X> -SkipHash` | Partitions, folders, manifest presence pass (hash test after copy) | |

### B. Boot

| # | Test | Expected | Result |
|---:|---|---|---|
| B1 | **Cold power-off** UEFI boot | Ventoy menu appears without NVRAM entries (`BOOTX64.EFI`) | |
| B2 | **Cold power-off** legacy BIOS boot | Ventoy menu appears; if not, MBR + CSM/Legacy USB entry tried and recorded | |
| B3 | Secure Boot enrollment (`MokManager.efi`) on UEFI VM | Enrollment succeeds; menu boots with Secure Boot on | |
| B4 | Secure Boot-off fallback | Menu boots with Secure Boot disabled | |
| B5 | Boot Linux Mint ISO | Reaches Mint desktop/live session | |
| B6 | Boot SystemRescue ISO | Reaches SystemRescue environment | |
| B7 | Boot Windows repair ISO (if approved/supplied) | Reaches Windows repair/install environment | **Pass** — Ventoy menu lists `windows-repair.iso` next to the other two ([21](rehearsal-evidence/21-ventoy-menu-three-isos.png)); Enter → Windows ISO mode menu (*Boot in normal mode / wimboot mode / File checksum*, [22](rehearsal-evidence/22-windows-iso-mode-menu.png)) → normal mode → **Windows 11 Setup "Select language settings"** with Secure Boot **On** ([23](rehearsal-evidence/23-windows-setup-language.png)), 1024×768, stable 3+ minutes. See Finding 21 for the Win11 install caveats |
| B8 | Boot menu duplicate-entry check | Correct UEFI vs Legacy entry identified and documented | **Documented (not observed on hardware)** — the host NVRAM holds only `Windows Boot Manager` (`bcdedit /enum firmware`: one entry, no USB entries; this machine has never booted from the drive), so the real firmware menu was not recorded. Guidance written in [rehearsal-report.md](rehearsal-report.md) Finding 20: pick the **`UEFI: <drive>`** entry (needed for the Secure Boot/MOK path); the plain/CSM entry boots Ventoy in legacy BIOS mode |

### C. Offline AI — Zero-Network Cold Start

Disconnect/disable all network adapters in the VM (and verify `Test-Connection` fails) before each test.

| # | Test | Expected | Result |
|---:|---|---|---|
| C1 | Cold boot → launch Unsloth Studio from `/AI` | Starts offline; no sign-in/telemetry required | **Fail** — `/AI/Unsloth-Desktop-Windows-x64.exe` is an installer and its first run downloads `uv` + managed Python 3.13 (winget + github both unreachable offline) → *Installation failed: uv could not be installed* |
| C2 | Load a local model in Unsloth Studio and run a prompt | Response produced with network disconnected | **Not achievable offline** — C1 fails first; `llama.cpp` (C3) is the offline path |
| C3 | Cold boot → launch `llama.cpp` (CPU build) on a small model | Response produced with network disconnected | **Pass** — after installing `/AI/vc_redist.x64.exe`; `llama-cli.exe` ran Qwen3.5-4B Q4_K_M from `E:\AI\models`, 8.1 t/s generation, no network |
| C4 | `llama.cpp` CUDA/Vulkan build (if included) | Works on GPU VM or documented as host-only | **Not run** — the Hyper-V VM is CPU-only; the CUDA/Vulkan builds are in `/AI` for the host GPU |
| C5 | Confirm models load from `/AI/models` only | No usernetwork attempt needed | **Pass** — the model file was read from the drive (`E:\AI\models\Qwen3.5-4B-Q4_K_M.gguf`); nothing outside the drive was contacted (no adapters present) |

### D. Knowledge, Readers, ESP32

**Pre-drive status (2026-12-25/26):** all 27 `/Apps` portable tools were installed into a test folder and smoke-tested on the host, then verified for offline launch in a clean Hyper-V VM (Windows 11 Pro 24H2, no network adapter, exFAT apps VHDX, fresh admin profile); results, launch notes, and observed traces are in [portable-apps.md](portable-apps.md). Functional testing of the diagnostic/recovery tools, Kiwix, and ESP32 remains pending.

| # | Test | Expected | Result |
|---:|---|---|---|
| D1 | Kiwix Desktop opens Wikipedia ZIM; search works | Results return offline | **Not run** — Wikipedia ZIM (119 GB) is not staged yet; search verified instead on the NHS Medicines A–Z ZIM (*paracetamol* → 117 hits, 2026-12-28) |
| D2 | Kiwix opens medicine ZIM | Works offline | **Partial** — opens offline, lists the 12 PDF books, and *Open file* hands a PDF to the system reader (49 pages rendered); **search returns nothing** — the ZIM has no title index and its Xapian index is a 24 KB stub (see rehearsal-report Finding 13) |
| D3 | Calibre/Thorium/SumatraPDF open a sample EPUB/PDF | Works offline | |
| D4 | 7-Zip/VLC/LibreOffice launch | Works offline | |
| D5 | `/ESP32` drivers + `esptool` run from exFAT | Launch/execute without install | **Pass (no board attached)** — `esptool.exe version` → `esptool v5.7.0` standalone from the extracted zip (no Python, no network); `--port COM1 chip-id` reached the serial stack and reported *Failed to connect to Espressif device: No serial data received*. A real `chip-id`/`flash-id` needs an ESP32 on a COM port; zips/bin SHA-256 match the manifest |
| D6 | `/Maps/Start-Maps.cmd` serves `/Maps` offline; MapLibre viewer renders `world_z5.pmtiles`; pan/zoom/cursor works with network disconnected | Map renders; controls/coordinates work; only localhost requests | |
| D7 | Regional map extract (`New-EmergenCMap.ps1`) opens in `/Maps` viewer | Region renders at expected zoom; local checksum verifies | |
| D8 | `/Docs/FirstAidCards.html`, `PlanningAids.html`, `EmergencyPhrases.html` open offline and print | Content readable; print layout fits | |
| D9 | `/Radio/CHIRP-Guide.html` and CSV channel files | CHIRP opens CSVs and accepts columns; radio upload tested separately if a Baofeng is available | |
| D10 | `/Dev/Start-DevShell.cmd` prints tool versions; `code --version`, `python --version`, `pwsh --version`, `git --version`, `node --version`, `dotnet --version`, `gcc -dumpfullversion`, `cmake --version` all resolve from `/Dev` with the network disconnected | All tools resolve from the drive; caches/HOME land in `/Dev/Home`; `%APPDATA%`/`%LOCALAPPDATA%` unchanged except `%LOCALAPPDATA%\Zeal` (Qt cache) | |
| D11 | `/Dev/VSCode/Start-VSCode.cmd` opens portable VS Code; `Extensions/Install-VSCodeExtensions.cmd` installs the 9 bundled VSIX offline; `python Reference\rag\mcp-docs-server.py --search "git commit"` returns hits; `Zeal\zeal.exe` lists the 5 docsets | Extensions install with no network; settings/model config persist in `VSCode\data`; RAG search and MCP server work; Zeal opens docsets | |
| D12 | `/Printing/Start-Here.cmd` opens the index; each `Start-*.cmd` launches its app (`OpenSCAD\Start-OpenSCAD.cmd`, `OrcaSlicer\Start-OrcaSlicer.cmd`, `FreeCAD\Start-FreeCAD.cmd`, `MeshLab\Start-MeshLab.cmd`, `Blender-4.5`/`5.3` launchers) with the network disconnected | Apps start; settings/caches land under each app's `data`/`data_dir` folder on the drive; no new `%APPDATA%` folders (registry-only prefs for OpenSCAD/MeshLab accepted) | |
| D13 | `OpenSCAD\openscad.com -o out.stl Models\spacer_washer.scad` renders STL offline; `include <BOSL2/std.scad>` resolves; a model loads in OrcaSlicer and slices with a saved printer profile; `Models\tolerance_gauge.scad` prints a pin/hole fit | STL produced; BOSL2 found without `OPENSCADPATH`; G-code exports to SD card | |
| D14 | Each new domain folder's `README.html` opens offline; the calculators work offline (`Comms/Antenna-Calculator.html`, `Power/Circuit-Calc.html`, `FieldOps/Water-Treatment.html`, `FieldOps/FieldOps-Reference.html` ration, `Mobility/OBD-II-Codes.html` filter) | Pages render; numbers update; no network requests | |
| D15 | Kiwix opens the new ZIMs (`/Comms`, `/Bench`, `/Mobility`, `/FieldOps`) and searches return results offline; `python Dev\Reference\rag\mcp-docs-server.py --stats` lists the new corpora and `--search "torque spec"` / `"water treatment"` return hits | ZIMs open/search; the docs index rebuilds with rfc + authored corpora and the MCP search returns results | **Partial** — the 11 ZIMs were copied to the drive 2026-12-28 (they had been staged but never copied); the NHS Medicines ZIM search verified (*paracetamol*, 117 hits). The Stack Exchange / water / food prep / USDA ZIMs still need a search pass; the MCP server `--stats`/`--search` pass was done at build time (2026-12-27) |
| D16 | `/FieldOps/EMP/README.html` opens and links the guide, the quick cards and both PDFs; the PDFs open in SumatraPDF offline; `EMP-Quick-Cards.html` prints as a two-column card grid; the container test procedure (phone call + weather radio on a Baofeng) is performed on one container and logged in the CSV | Pages render; both PDFs readable; print layout intact; log row written; the container test with the lid closed silences the receiver or the phone call fails to connect | |
| D17 | `/Torrents/README.html` and `Legal-Torrents.html` open offline; the catalogue filter finds `wikipedia`, `mint`, `water`; magnet links are `magnet:?xt=urn:btih:…`; `Start-Torrents.cmd` launches qBittorrent Portable from the drive (first-run legal notice, settings in the drive folder, no AppData); `Get-Torrent.cmd` prints usage and `aria2c --help` works; with a network connection a small torrent (e.g. `ia-amusements-in-math`, 15 MB) downloads to `Downloads/` and seeds, then is moved and `MANIFEST.sha256` regenerated | Pages render; filter narrows rows; client starts from the drive; aria2 reports 1.37.0; optional network download verifies and seeds | |
| D18 | `/Net/README.html`, `Net-Reference.html`, `VPN-Guide.html` open offline and print legibly; `Net-Check.cmd` writes `Logs/Net-Check-*.txt`; `Serve-Folder.cmd` serves a folder over HTTP to another LAN device; `Start-TorBrowser.cmd` / `Start-TorProxy.cmd` start Tor Browser / the SOCKS5 proxy (127.0.0.1:9050) when internet is present; extracted tools report versions (`caddy version`, `iperf3 --version`, `dnscrypt-proxy -version`, `tor --version`, WinMTR/LocalSend/Angry IP Scanner launch); installers (WireGuard, OpenVPN, Nmap) launch on a test machine; `network-tools.csv` matches the manifest | Pages render; log written; LAN URL reachable; Tor tools start; tools run from the drive; installers start; no plaintext keys on the drive | |

### E. VeraCrypt Vault

| # | Test | Expected | Result |
|---:|---|---|---|
| E1 | Fresh container is **unmounted/locked by default** | Drive letter not present until mounted | **Pass** — no drive letter for the new `scratch.hc` until it is mounted |
| E2 | Mount container with passphrase, read/write test file, unmount | Data persists | **Pass** — VeraCrypt Portable 1.26.31 (extracted from `/Recovery/VeraCrypt`) mounts it to `X:`, two files written, unmount, remount → both SHA-256 hashes identical |
| E3 | **Scratch container:** update volume header backup off-drive | Header backup file created off the drive | **Pass** — the two 64 KB header areas (primary at offset 0, embedded backup at the end of the volume) copied to `header-primary-backup.bin` / `header-tail-backup.bin` outside the container |
| E4 | **Scratch container:** deliberately corrupt volume header (e.g. overwrite header bytes on a copy) | Container fails to open | **Pass** — on a copy: primary header overwritten with random bytes → VeraCrypt exit 1, no drive letter; with the embedded backup header also overwritten → exit 1 again |
| E5 | **Scratch container:** restore header from off-drive backup | Container opens; test data readable | **Pass** — headers written back → copy's SHA-256 equals the original; mount exit 0; both test files present with the recorded hashes |
| E6 | Confirm the real vault was never touched by E3–E5 | Real container hash unchanged | **Pass** — the original `scratch.hc` hash is unchanged and no real vault exists yet (`vault-container` is operator-supplied; container creation belongs to Stage 9) |

### F. Guardrails & Integrity

| # | Test | Expected | Result |
|---:|---|---|---|
| F1 | Run `Test-EmergenCTarget.ps1` with internal NVMe serial | `Refused` (NO_USB_DISK / BUS_TYPE_NOT_USB) | |
| F2 | Run with RAID array serial | `Refused` | |
| F3 | Run with a RAID member serial | `Refused` | |
| F4 | Run with two USB disks connected | `Refused` (MULTIPLE_USB_DISKS_CONNECTED) | |
| F5 | Run with wrong-size USB disk (32 GB) | `Refused` (SIZE_OUT_OF_RANGE) | |
| F6 | Internal ESP baseline unchanged after VM rehearsal | Hashes identical to baseline | |
| F7 | Generate `MANIFEST.sha256` on the target; run `Test-EmergenCWriteVerification.ps1 -DriveLetter <X>` | Hashes all match; verdict `Pass` | |

## Exit Criteria

- Every test above recorded with Result and any deviation logged.
- Any failure documented with the change made, and the affected tests re-run.
- Guardrail suite green: `Invoke-Pester -Path .\scripts\tests\EmergenC.Guardrail.Tests.ps1` (17 passed).

## Stage Gate

Operator approves moving to **Stage 8 — Final target write (destructive gate)** only after this report passes.
