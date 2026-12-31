# Stage 4 — Architecture Specification

Status: **complete for all decisions that can be made before media exists**; exact payload versions/sizes are confirmed in Stage 6 at download time.

## 1. Boot and Partition Model

- **Tool:** Ventoy (pinned **1.1.19** as of 2026-12-23; `Ventoy2Disk` Windows GUI/tool). Ventoy creates its own `VTOYEFI` boot partition plus one **exFAT** data volume. There is **no persistent Linux install**, **no LUKS2 partition**, and **no separate vault partition**.
- **Partition style:** start with **MBR** (best broad compatibility for mixed legacy BIOS + UEFI, and Ventoy's documented option for older machines). Keep a **GPT** build documented as the alternative for UEFI-only machines. The Stage 7 rehearsal validates whichever is chosen on both boot modes; if a UEFI-only target rejects the MBR layout, switch to GPT and re-validate.
- **Secure Boot:** enable **Secure Boot Support** in Ventoy2Disk. On each host, enroll the Ventoy key via the MokManager prompt triggered by Ventoy's own EFI files on the `VTOYEFI` partition (the 1.1.19 Windows package ships no standalone `MokManager.efi`; it is bundled in the Ventoy EFI image). If firmware blocks enrollment, use the documented **Secure Boot-off** fallback.
- **ISOs:** drop-in ISO files under `/ISO`:
  - **Linux Mint 22.3 "Zena" XFCE (amd64)** — local rescue/desktop ISO (verify sha256 + GPG from linuxmint.com).
  - **SystemRescue** (latest at download; verify sha256 from systemrescue.com).
  - **Windows repair/install ISO** — **operator-supplied, never committed or redistributed**; documented in the register as proprietary.
- **Bootable Windows VHD/VHDX (optional):** Ventoy's Windows VHD boot plugin — `ventoy_vhdboot.img` in the `ventoy` folder at the data-volume root (`/ventoy/ventoy_vhdboot.img`, **not** inside `VTOYEFI`). Windows 7+ VHD/VHDX, fixed or dynamic; UEFI needs 64-bit Windows; the VHD may sit on exFAT for Windows 10 v1809+ (older Windows needs NTFS). The plugin image bundles Microsoft `BOOTMGR`/`BCD`, so it is payload-only and never committed. Linux vdisks need the separate `vtoyboot` plugin (not shipped). **In practice the parent volume must be NTFS on this drive:** a Windows 10 1903 VHD on the exFAT volume BSODs `VHD_BOOT_INITIALIZATION_FAILED` (reproduced in the VM, not USB; file not fragmented), and the same VHD boots to the login screen from an NTFS volume — see rehearsal Finding 24 / test-plan B9. Since 2026-12-31 the drive has a dedicated 60 GiB NTFS `VHD` partition (partition 3) holding `W10Portable.vhd`; boot it from the Ventoy **F6** ExMenu (`/ventoy/ventoy_grub.cfg`) — rehearsal Finding 25.
- **Ventoy failure contingencies** (from the master plan): Secure Boot violation → enroll/disable; legacy black screen/GRUB shell → MBR + CSM/Legacy USB entry; ISO boot loop → checksum + alternate modes (GRUB2/WIMBOOT/memdisk) and `vtdebug on`; drive twice in boot menu → pick correct UEFI/Legacy entry; VTOYEFI damaged → reinstall same pinned Ventoy and verify manifest; exFAT corruption → safe eject + `chkdsk`; Windows 11 TPM/Secure Boot checks → document firmware settings.

## 2. Space Layout (1 TB ≈ 931 GiB)

| Region | Size | Notes |
|---|---:|---|
| Ventoy `VTOYEFI` boot partition | ~32 MB | Created by Ventoy; FAT; label `VTOYEFI` |
| Single exFAT data/boot volume | remainder after headroom | Native Windows/macOS/Linux access |
| **NTFS `VHD` partition** (partition 3, added 2026-12-31) | 60 GiB | Label `VHD`; holds `W10Portable.vhd` (fixed 50 GiB, Windows 10 1903). VHD boot fails from exFAT (`VHD_BOOT_INITIALIZATION_FAILED`) and needs an NTFS parent ([Finding 24](rehearsal-report.md)); boot via Ventoy's **F6** ExMenu (`/ventoy/ventoy_grub.cfg`) |
| Unallocated / free headroom | 15–20% (~140–186 GiB) target | SSD over-provisioning + updates + temp/indexing. Single pool; do not fill exFAT past ~80–85%. Since 2026-12-31 the tail is 60 GiB NTFS `VHD` + 90 GiB unallocated (9.4%) — below target, accepted deviation |

When installing Ventoy, reserve the headroom either with Ventoy's partition configuration option (reserve space at end of disk) or, if unavailable on the pinned version, leave 15–20% free inside the exFAT volume and never fill it. Validate the chosen method in the Stage 7 VM before Stage 8.

### Folder layout on the exFAT volume

| Folder | Contents |
|---|---|
| `/ISO` | Bootable ISOs (plus any approved vendor EFI tools) |
| `/ventoy` | Ventoy plugin folder at the volume root: `ventoy_vhdboot.img` (Windows VHD/VHDX boot plugin; source zip at `/Recovery/Ventoy/ventoy_vhdboot.zip`) and `ventoy_grub.cfg` (F6 ExMenu entry "Boot Windows 10 (W10Portable.vhd)" → the NTFS `VHD` partition) |
| `/AI` | Unsloth Studio installer, models (GGUF/safetensors), `llama.cpp` builds |
| `/Kiwix` | Kiwix Desktop + ZIM files |
| `/Apps` | 27 portable utilities, readers, diagnostics and recovery tools (see [portable-apps.md](portable-apps.md)) |
| `/Recovery` | Ventoy installer, VeraCrypt portable, checksum/recovery helpers, off-drive backup instructions |
| `/ESP32` | ESP32 software/firmware + hardware BoM |
| `/Maps` | Offline map viewer (MapLibre GL JS + PMTiles), world/regional `.pmtiles` basemaps |
| `/Mobile` | Android apps (Kiwix, Organic Maps, KOReader, PdfViewer, mpv-android, Material Files, KeePassDX, Meshtastic, LocalSend, PocketPal AI), phone/tablet guide, apps CSV and the iPhone/iPad App Store guide (see [mobile-apps.md](mobile-apps.md)) |
| `/Radio` | CHIRP radio programmer, Baofeng/CHIRP channel CSV load files, programming guide |
| `/Docs` | First aid cards, planning aids, emergency phrasebook/translation document |
| `/Dev` | Offline development platform: portable VS Code, PowerShell, Python, Git, Node.js, .NET SDK, w64devkit + CMake, Zeal docsets, offline docs, offline VSIX bundle, local docs-search MCP server (see [dev-platform.md](dev-platform.md)) |
| `/Printing` | Offline 3D printing: OpenSCAD + BOSL2, FreeCAD, OrcaSlicer, MeshLab, Blender 4.5 LTS + 5.3, parametric OpenSCAD models, printing field guide (see [offline-3d-printing.md](offline-3d-printing.md)) |
| `/Comms` | RF/comms field pack: band plans, calling frequencies, APRS/Winlink/Meshtastic cheat sheets, antenna calculator, firmware/codeplug backup notes, connector pinouts, Amateur Radio Q&A ZIM, Meshtastic firmware zips (see [domain-packs.md](domain-packs.md)) |
| `/Bench` | Electronics bench pack: common pinouts/datasheets notes, multimeter & oscilloscope cards, soldering guide, power-rail triage tree, component testing, Arduino & Raspberry Pi Q&A ZIMs |
| `/Power` | Power/solar/thermal pack: load table, solar/battery/inverter/generator notes, wire gauge & fusing, thermal/cooling, calculators, generator-fuel log template |
| `/Mobility` | Vehicle/bike pack: pre-trip checks, torque/fluids/service intervals, OBD-II code lookup, roadside procedures, route-file notes, Motor Vehicle Mechanics & Bicycles Q&A ZIMs |
| `/FieldOps` | Medical/water/sanitation/food pack: water treatment + dosing calculator, sanitation & food storage, ration calculator, medical decision aids, NHS Medicines/Water/Food/Canning/Medical Sciences/Outdoors ZIMs; `/FieldOps/EMP` adds EMP & solar-storm protection (guide, printable quick cards, container test log, CISA guidelines + EMP Commission report PDFs) (see [emp-protection.md](emp-protection.md)) |
| `/Docs/Index` | Offline knowledge index: RFC corpus + instructions for the local FTS5 docs search / MCP server |
| `/Torrents` | BitTorrent client slice: qBittorrent Portable + aria2, catalogue of 36 verified legal torrents with magnets, guide and launchers (see [torrents.md](torrents.md)) |
| `/Net` | Network utilities & VPN slice: WireGuard, OpenVPN, Tor Browser + Tor expert bundle, Nmap/Zenmap, Angry IP Scanner, WinMTR, iperf3, dnscrypt-proxy, Caddy, LocalSend; diagnostic collector, LAN file-server launcher, field reference, VPN guide and config templates (see [net-utilities.md](net-utilities.md)) |
| `/Vault` | VeraCrypt container (default unmounted/locked); manifest entry is operator-supplied (see [domain-packs.md](domain-packs.md)) |
| root | `MANIFEST.sha256` (static payload hashes) + `MANIFEST.scope.txt` (what the manifest covers and what it deliberately skips) |

## 3. Encryption (VeraCrypt)

- Single **VeraCrypt file container** inside the exFAT volume: `/Vault/SurvivalOnAStick-Vault.hc`, **10–25 GB** sized to personal documents + margin (documents to be listed before Stage 9).
- Default state: **unmounted/locked**; mount only when needed.
- Tools: `VeraCrypt.Portable.1.26.31.exe` in `/Recovery/VeraCrypt/` (Windows primary). Optional Linux/WSL use only where friction-free; no LUKS2 tooling.
- KDF: standard VeraCrypt defaults. If unlocking stalls or runs out of memory on low-RAM machines, choose a lower memory/iteration setting in the volume creation wizard — no custom tuning.
- **Mandatory:** immediately after creating the container, export the **volume header backup** and store it **off the drive** (separate encrypted USB, encrypted cloud copy, or printed recovery material). Test restoring the header on a **scratch container** whose header was deliberately corrupted — never on the real vault.

## 4. Offline AI (Inference Only)

- **Primary:** Unsloth Studio on Windows — `Unsloth-Desktop-Windows-x64.exe` from `unslothai/unsloth` (v0.1.940-beta as of 2026-12-23; pin at download). Install/run from `/AI`.
- **Fallback:** `llama.cpp` Windows binaries (CPU build + CUDA/Vulkan build if available) from `ggml-org/llama.cpp` releases, small GGUF models in `/AI/models`.
- **Scope:** inference only (no fine-tuning) unless later expanded.
- **Model sizing guidance** (final models chosen in Stage 6 after license checks):

  | Target hardware | Model class | Rough file size (Q4) |
  |---|---|---|
  | CPU-only / low RAM | ≤4B parameters | ~2–3 GB |
  | CPU-only / 16 GB RAM | ~7–8B parameters | ~4–5 GB |
  | RTX 5060 Ti 16 GB VRAM | ~12–14B parameters | ~8–10 GB |

- **Zero-network cold-start test (Stage 7 and Stage 10):** disconnect network, cold boot, load local models, confirm inference works in both Unsloth Studio and `llama.cpp` with no outbound access.
- Model/runtime licenses tracked per item in [THIRD_PARTY.md](../THIRD_PARTY.md); restricted weights never committed to the repo.

## 5. Offline Knowledge and First Aid/Survival

Exact files confirmed in Stage 6 from the Kiwix index (sizes observed 2026-12-23):

| Content | File | Size | License |
|---|---|---:|---|
| Wikipedia with images (confirmed tier) | `wikipedia_en_all_maxi_2026-08.zim` | 119 G | Wikimedia CC BY-SA 4.0 / GFDL — keep attribution |
| Wikipedia no-pictures (fallback) | `wikipedia_en_all_nopic_2026-06.zim` | 49 G | same |
| Wikipedia intro-only (fallback) | `wikipedia_en_all_mini_2026-09.zim` | 13 G | same |
| Medical Library (zimgit — 12 PDF books, no search index; not WikiMed) | `zimgit-medicine_en_2024-08.zim` | 67 M | verify at download |
| Wiktionary / Wikivoyage / Wikibooks / Stack Exchange / Gutenberg | from Kiwix library index | varies | per-ZIM, preserve notices |

- **First aid / survival:** Kiwix medical content plus public-domain/open-licensed government reference documents (e.g. FEMA/CDC). Do not assume Red Cross or commercial publisher material is redistributable — verify each item and record source/license.
- **Repo-authored quick-reference docs (`/Docs`, CC0-1.0):** `FirstAidCards.html` (printable first aid cards), `PlanningAids.html` (household emergency plan, 72-hour kit, evacuation/shelter checklists), `EmergencyPhrases.html` (English-Spanish-Portuguese-French-German phrasebook with a local-language write-in column). Details and caveats: [offline-content.md](offline-content.md).
- **Offline maps (`/Maps`):** **MapLibre GL JS + PMTiles** local web viewer (`Start-Maps.cmd` starts a 127.0.0.1 static server with Range support). Basemap is a Protomaps Basemap (OpenStreetMap-derived, ODbL) `.pmtiles` archive; the staged world overview is `world_z5.pmtiles` (zoom 0–5, ~14 MB). Add regional detail with `scripts/New-SurvivalOnAStickMap.ps1 -BBox ... -MaxZoom ... -Apply`. Phone use: Organic Maps APK in `/Mobile` (download regions in-app before an emergency; see [mobile-apps.md](mobile-apps.md)). MapLibre was chosen because it is open-source (BSD-3), offline-first and renders vector tiles from a single PMTiles file without a database; PMTiles + Protomaps is the modern replacement for tile servers and database-backed stacks.
- **Radio (`/Radio`):** CHIRP-next Windows standalone zip (GPL-3.0) as the Baofeng programmer, a programming guide, and CHIRP-compatible CSV load files (`chirp-channels-monitor.csv` receive-only, `chirp-channels-frs-murs.csv` simplex FRS/MURS). Regulatory note: transmit only where licensed/authorised; weather and monitored frequencies are receive-only. See [offline-content.md](offline-content.md).

## 6. Portable Apps and Recovery Utilities (Windows-first)

`/Apps` holds standalone portable utilities; `/Recovery` holds tools needed for the drive itself.

| Utility | Folder | Purpose | License (verify at download) |
|---|---|---|---|
| Kiwix Desktop 2.5.1 | `/Kiwix` | Read ZIM files | GPL-3.0 |
| Calibre | `/Apps` | E-book library/reader | GPL-3.0 |
| Thorium Reader | `/Apps` | EPUB/PDF/DAISY, accessibility | BSD-3-Clause |
| SumatraPDF | `/Apps` | Lightweight PDF/EPUB reader | GPL-3.0 |
| LibreOffice | `/Apps` | Documents/spreadsheets | MPL-2.0 (verify) |
| KeePassXC (optional) | `/Apps` | Offline password DB (DB stored inside `/Vault`, never in repo) | verify (GPL-2.0/3.0) |
| 7-Zip | `/Apps` | Archives (unRAR terms recorded in `THIRD_PARTY.md`) | verify (LGPL + unRAR restriction) |
| VLC | `/Apps` | Media player | GPL-2.0+ |
| PuTTY | `/Apps` | Serial/SSH console | verify (MIT) |
| WinSCP | `/Apps` | SCP/SFTP client | verify (GPL-3.0) |
| Sysinternals (Procexp/Autoruns) | `/Apps` | Host triage | Microsoft Sysinternals EULA |
| Ventoy installer/CLI | `/Recovery/Ventoy` | Media repair / re-pinning | GPL-3.0 |
| VeraCrypt Portable | `/Recovery/VeraCrypt` | Mount `/Vault` | verify at download |
| Hash helper | `/Recovery` | `Get-FileHash` / manifest verification | n/a |

**Packaging rule — no winget-only population:** `winget` installs into host machine state and most manifests use system installers, so it is not a portable-drive updater. Use direct pinned release assets (`.zip`/portable builds) from the payload manifest via `scripts/Update-SurvivalOnAStickPortableTools.ps1`. `winget download` is an optional cache fallback (`-AllowWinget`) only for items that declare a `wingetId` and only when a manifest SHA-256 can still verify the result. Never install packages onto the host to build the drive.

Keep upstream licenses/notices on the drive. Prefer portable builds where they exist; fall back to cached installers only with a manifest SHA-256.

## 7. ESP32 Side Kit (`/ESP32`)

Scope confirmed: **hardware BoM + software/firmware**.

- Software: `esptool`, MicroPython firmware, Arduino IDE or PlatformIO offline board packages, pinout/datasheet PDFs, recovery notes.
- Proposed hardware BoM (final models confirmed at purchase):
  - 2 × ESP32 development board (e.g. ESP32-DevKitC / ESP32-WROOM-32)
  - USB-UART adapter / programmer (CP2102 or CH340 based; e.g. ESP-Prog optional)
  - 2 × USB data cables (USB-A/C to micro-USB or USB-C matching boards)
  - Jumper wires and a small breadboard
- CP210x/CH340 drivers for Windows duplicated in `/ESP32/drivers` and usable directly from Windows.

## 8. Test Matrix (Stage 7 Rehearsal in VM with Disk Passthrough)

| # | Test | Pass criteria |
|---:|---|---|
| 1 | Ventoy install in VM, chosen partition style | `VTOYEFI` + exFAT volume present; headroom reserved |
| 2 | UEFI cold boot | Ventoy menu appears from `BOOTX64.EFI` |
| 3 | Legacy BIOS cold boot | Ventoy menu appears; if not, MBR/CSM adjustment validated |
| 4 | Secure Boot key enrollment | `MokManager.efi` enrollment succeeds on test VM |
| 5 | Secure Boot-off fallback | Menu boots with Secure Boot disabled |
| 6 | ISO boot (Linux Mint / SystemRescue) | ISO reaches its own boot menu |
| 7 | Zero-network cold start — Unsloth Studio | Local model loads and answers with network disconnected |
| 8 | Zero-network cold start — llama.cpp | CPU build answers with network disconnected |
| 9 | Kiwix + readers | ZIM opens and searches; EPUB/PDF opens offline |
| 9a | Offline map viewer | `Start-Maps.cmd` serves `/Maps` locally; MapLibre renders the PMTiles basemap and pan/zoom/cursor coordinates work offline |
| 9b | CHIRP and radio load files | `CHIRP-Guide.html` opens; channel CSV files are valid in CHIRP on a Windows test machine (upload tested on radio if available) |
| 9c | First aid, planning, phrases docs | `FirstAidCards.html`, `PlanningAids.html`, `EmergencyPhrases.html` open offline and print legibly |
| 9d | Torrents pack and client | `/Torrents/README.html` and `Legal-Torrents.html` open offline (filter works, magnet/`.torrent` links present); `Start-Torrents.cmd` starts qBittorrent Portable; `Get-Torrent.cmd` prints usage / runs `aria2c --help`; `Downloads/` is operator scratch outside `MANIFEST.sha256` |
| 9e | Net pack and clients | `/Net/README.html`, `Net-Reference.html` and `VPN-Guide.html` open offline; `Net-Check.cmd` writes a diagnostic log; `Serve-Folder.cmd` serves a LAN folder over HTTP; `Start-TorProxy.cmd` opens SOCKS5 127.0.0.1:9050 (needs internet); WireGuard/OpenVPN/Tor Browser/Nmap install or start from `/Net` on a test machine; `network-tools.csv` matches the manifest |
| 9f | Mobile pack (`/Mobile`) | `README.html`, `iPhone-iPad.html` and `mobile-apps.csv` open offline; APKs install from the drive on an Android phone/tablet (USB-OTG); Kiwix opens a drive ZIM, PdfViewer/KOReader a drive PDF, Organic Maps downloads a region online and works offline; `Test-SurvivalOnAStickWriteVerification` includes `Mobile` |
| 10 | VeraCrypt default state | Container is locked until mounted |
| 11 | Scratch-container header corruption + restore | Corrupted header restored from off-drive backup; data readable |
| 12 | Target gate refusal cases | Internal/RAID/Storage Spaces/dynamic/multiple-USB refused |
| 13 | No internal EFI writes | Internal ESP baseline unchanged after rehearsal |
| 14 | Manifest verification | Every file listed in `MANIFEST.sha256` matches; the manifest covers the static payload only (see [payload.md](payload.md#drive-manifest-scope)) |

## 9. Deferred Confirmations (needed before their stage)

- Approved ISO list contents (finalize in Stage 6).
- Personal-document categories and size (before Stage 9).
- Exact ZIM version/size (Stage 6, at download).
- Exact ESP32 board/adapter/cable models (at purchase).
