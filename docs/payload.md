# Stage 6 — Offline Payload Manifest

Status: **`/Apps` portable set (27 items) pinned, verified, and host smoke-tested (2026-12-25/26); `/Maps`, `/Radio`, and `/Docs` content pinned/built (2026-12-26); `/Dev` development platform pinned, extracted, and host smoke-tested (2026-12-26); `/Printing` 3D printing slice pinned, extracted, and host smoke-tested (2026-12-27); `/Comms`, `/Bench`, `/Power`, `/Mobility`, `/FieldOps` domain packs (11 Kiwix ZIMs, 9 Meshtastic firmware files, 25 RFCs + index, 22 authored field guides) and `/Docs/Index` + `/Recovery` continuity docs (22 authored files) pinned and staged (2026-12-27); `/FieldOps/EMP` EMP & solar-storm protection pack (guide, printable cards, test log, 2 US Government PDFs) added 2026-12-27; `/Torrents` BitTorrent pack (qBittorrent Portable 5.3.2, aria2 1.37.0, 36-torrent legal magnet catalogue, guide and launchers) added 2026-12-27; the 1 TB Verbatim Portable SSD is connected and the Stage 7 rehearsal built it (Ventoy 1.1.19, 204 files verified); SystemRescue 13.04, the Linux Mint ISO, two GGUF models (Qwen3.5-4B Q4_K_M for CPU, Gemma 4 12B Q4_K_M for the GPU) and the ESP32 side kit (esptool 5.7.0 + MicroPython 1.29.0) were pinned 2026-12-28; remaining payload (Wikipedia ZIM, big AI runtime downloads, Windows repair ISO) pending** (the 119 GB Wikipedia ZIM and the Windows repair ISO are not downloaded yet). See [portable-apps.md](portable-apps.md), [offline-content.md](offline-content.md), [dev-platform.md](dev-platform.md), [offline-3d-printing.md](offline-3d-printing.md), [domain-packs.md](domain-packs.md), [emp-protection.md](emp-protection.md), [torrents.md](torrents.md) and [rehearsal-report.md](rehearsal-report.md).

The authoritative list is [scripts/EmergenC.PayloadManifest.json](../scripts/EmergenC.PayloadManifest.json). This page is the human summary.

## Tooling (works before the drive arrives)

| Script | Purpose |
|---|---|
| `scripts/EmergenC.PayloadManifest.json` | Approved payload list: folder, file name, version, URL, sha256, license, status |
| `scripts/Get-EmergenCPayload.ps1` | Plan (default) or `-Download`: fetch pinned items to local gitignored `payload/staging/`, verify SHA-256, stage repo content (`status: repo`) from `content/`, verify local assets (`status: local`), write `download-report.json` |
| `scripts/Update-EmergenCAll.ps1` | Plan/check (default) or `-Select ...` apply: check upstream versions for items with an `updateCheck` recipe, let the operator select updates, then download/verify/re-pin/stage the selected items (see [updating.md](updating.md)) |
| `scripts/New-EmergenCMap.ps1` | Plan (default) or `-Apply`: run `pmtiles extract` against a Protomaps Basemap daily build to create a regional/world `.pmtiles` in staging; prints SHA-256 and a manifest JSON snippet |
| `scripts/Install-EmergenCPayload.ps1` | Plan (default) or `-Apply`: copy staged items to a validated Ventoy exFAT USB target, verifying hashes |
| `scripts/Update-EmergenCPortableTools.ps1` | Plan (default) or `-Destination <X> -Apply`: verify `/Apps` assets (`-Folder Dev` or `-Folder Printing` for the development / 3D printing platforms), install per `installType` (`copy`, `zip`, `7z`, `paf`, `nested7z`, `calibre-portable`, `tar`, `tgz`) and optional `launchWrapper`/`launchArgs`/`preserve`/`flattenHashRoot`/`sharedTarget`/`include`/`stripComponents`, write `tools-manifest.json`; optional `-AllowWinget` fallback; `paf`/`7z`/`nested7z` extraction needs `7z.exe`, `tar`/`tgz` extraction needs `tar.exe` (bsdtar) |
| `scripts/New-EmergenCManifest.ps1` | Regenerate `MANIFEST.sha256` at the drive root |
| `scripts/Copy-EmergenCDocuments.ps1` | Plan (default) or `-Apply`: copy personal documents into the mounted vault, verify hashes, write `DOCUMENTS-MANIFEST.sha256` |
| `scripts/Test-EmergenCWriteVerification.ps1` | Verify layout, folders, and `MANIFEST.sha256` after a build |

Typical sequence:

```powershell
.\scripts\Update-EmergenCAll.ps1 -CheckOnly               # check for newer upstream versions
.\scripts\Update-EmergenCAll.ps1                           # check, select, apply selected updates
.\scripts\Get-EmergenCPayload.ps1                          # plan only
.\scripts\Get-EmergenCPayload.ps1 -Download                # fetch pinned items (or -ItemId ...)
.\scripts\Install-EmergenCPayload.ps1 -DriveLetter E       # dry run
.\scripts\Install-EmergenCPayload.ps1 -DriveLetter E -Apply
.\scripts\Update-EmergenCPortableTools.ps1 -Destination E:\Apps -Apply
.\scripts\Update-EmergenCPortableTools.ps1 -Destination E:\Dev -Folder Dev -Apply
.\scripts\Update-EmergenCPortableTools.ps1 -Destination E:\Printing -Folder Printing -Apply
.\scripts\Update-EmergenCPortableTools.ps1 -Destination E:\Torrents -Folder Torrents -Apply
.\scripts\New-EmergenCManifest.ps1 -Root E:\
.\scripts\Test-EmergenCWriteVerification.ps1 -DriveLetter E
```

Manifest status values: `pinned` (URL + sha256), `pinned-no-checksum` (URL known, publisher checksum not recorded yet), `pending-pin` (source/version unresolved), `pending-selection` (model choice pending), `operator-supplied` (never downloaded), `repo` (repo-authored content staged from `content/<sourcePath>`), `local` (pre-generated local asset already in staging, e.g. a map `.pmtiles`).

## Payload Register

Sources/versions checked 2026-12-23/24. Re-check at download and record checksum + license.

| Folder | Component | Pin | Source | Size | License | Status |
|---|---|---|---:|---|---:|---|
| `/Recovery/Ventoy` | Ventoy Windows | 1.1.19 | github.com/ventoy/ventoy/releases | ~20 MB | GPL-3.0 | **pinned** — sha256 `08c5b2ff…685b00` |
| `/Recovery/VeraCrypt` | VeraCrypt Portable | 1.26.31 | github.com/veracrypt/VeraCrypt/releases | ~35 MB | verify at download | **pinned** — sha256 `05712c10…4252b` |
| `/ISO` | Linux Mint XFCE ISO | 22.3 "Zena" amd64 | pub.linuxmint.io (mirrors.kernel.org checksum) | ~2.8 GB | verify at download | **pinned** — sha256 `45a835b5…7df776` |
| `/ISO` | Windows repair/install ISO — `windows-repair.iso` | Windows 11 24H2 (English, x64) — operator-supplied | Microsoft official | 5.42 GB | Proprietary | **operator-supplied** — copied to the drive by the operator 2026-12-28 (sha256 `b56b911b…bf190b11`, 5,819,484,160 bytes); **never** downloaded by the scripts |
| `/ISO` | SystemRescue ISO | 13.04 (2026-12-19) | fastly-cdn.system-rescue.org (system-rescue.org) | ~1.4 GB | GPL-2.0 (ISO bundles third-party packages) | **pinned** — publisher `.sha256` matched; sha256 `0bceef17…a68938`; `urlRegex` update check |
| `/AI` | Unsloth Studio (Windows x64) | v0.1.940-beta | github.com/unslothai/unsloth/releases | verify | Apache-2.0 (verify installer) | pinned-no-checksum — **installer, and its first run downloads `uv` + Python: needs the internet once** (C1 fail 2026-12-28); `llama.cpp` is the offline path |
| `/AI` | AI quick-start readme (`README.html`) | 1.0 | repo-authored | 7 KB | CC0-1.0 | `repo` — offline path, `vc_redist` prerequisite, `llama-cli` command, GPU builds |
| `/AI/llama.cpp` | llama.cpp Windows: CPU, Vulkan, CUDA 12.4, cudart | b13691 | github.com/ggml-org/llama.cpp/releases | ~100–300 MB | MIT | pinned-no-checksum (4 files) |
| `/AI/models` | CPU-safe GGUF model — `Qwen3.5-4B-Q4_K_M.gguf` (unsloth) | Qwen3.5-4B Q4_K_M | huggingface.co/unsloth/Qwen3.5-4B-GGUF | 2.6 GB | Apache-2.0 (model card) | **pinned** — sha256 = HF LFS oid `00fe7986…9ef11a4` |
| `/AI` | Microsoft Visual C++ v14 Redistributable (x64) — `vc_redist.x64.exe` | 14.52.37025 | aka.ms/vc14/vc_redist.x64.exe | 18 MB | Microsoft (redistributable) | **pinned** — sha256 `7aca0477…8ddc29835` (computed at pin, `vc-redist-x64`); **required** by the `llama.cpp` Windows builds on a clean Windows (otherwise `0xC0000135`); install before running `llama.cpp` |
| `/AI/models` | GPU-oriented GGUF model — `gemma-4-12b-it-Q4_K_M.gguf` (unsloth) | Gemma 4 12B Q4_K_M | huggingface.co/unsloth/gemma-4-12b-it-GGUF | 6.8 GB | Apache-2.0 (model card) | **pinned** — sha256 = HF LFS oid `0a270ec9…c457e4c42`; multimodal (image/text), sized for the RTX 5060 Ti 16 GB |
| `/Kiwix` | Kiwix Desktop Windows zip | 2.5.1 | download.kiwix.org/release/kiwix-desktop/ | 150 MB | GPL-3.0 | pinned-no-checksum (publisher md5) |
| `/Kiwix` | Wikipedia (with images) | `wikipedia_en_all_maxi_2026-08.zim` | download.kiwix.org/zim/wikipedia/ | **119 G** | Wikimedia CC BY-SA 4.0 / GFDL | pinned-no-checksum (`.sha256` sibling) |
| `/Kiwix` | Medical Library (zimgit) — **not WikiMed**: 12 PDF books, **no search index** | `zimgit-medicine_en_2024-08.zim` | download.kiwix.org/zim/other/ | 67 M | verify at download | pinned-no-checksum — opens in Kiwix but every search returns nothing (rehearsal Finding 13); use the `/FieldOps` NHS Medicines ZIM for searchable drug reference |
| `/Kiwix` | Wiktionary / Wikivoyage / Wikibooks / Stack Exchange / Gutenberg | from Kiwix index | download.kiwix.org/zim/ | varies | per-ZIM | not yet added |
| `/Apps/Calibre Portable` | calibre Portable | 9.21.0 | github.com/kovidgoyal/calibre/releases | 253 MB dl / 939 MB installed | GPL-3.0 | **pinned** — `calibre-portable`; sha256 `460a2a71734c…` (computed at pin) |
| `/Apps/ThoriumReader` | Thorium Reader | 3.5.1 | github.com/edrlab/thorium-reader/releases | 118 MB dl / 393 MB installed | BSD-3-Clause | **pinned** — `nested7z` (`$PLUGINSDIR/app-64.7z`); sha256 `ad33003c0648…` (computed at pin) |
| `/Apps/SumatraPDF` | SumatraPDF | 3.6.1 | sumatrapdfreader.org | 20 MB dl / 19 MB installed | GPL-3.0 | **pinned** — `copy`; sha256 `719f689b34f4…` (computed at pin) |
| `/Apps/LibreOffice Portable` | LibreOffice Portable | 26.2.4 | PortableApps.com (hosted by Document Foundation) | 213 MB dl / 884 MB installed | MPL-2.0 | **pinned** — `paf`; sha256 `4bde93374aef…` (publisher) |
| `/Apps/KeePassXC` | KeePassXC | 2.8.0 | github.com/keepassxreboot/keepassxc/releases | 67 MB dl / 137 MB installed | GPL-2.0/3.0 | **pinned** — `zip` (strip root); sha256 `48ff4f088e9c…` (publisher `.DIGEST`) |
| `/Apps/7-Zip Portable` | 7-Zip Portable | 26.06 | PortableApps.com | 4 MB dl / 14 MB installed | LGPL-2.1+ (unRAR restriction) | **pinned** — `paf`; sha256 `633cd61492f3…` (publisher) |
| `/Apps/VLC` | VLC | 3.0.24 | get.videolan.org | 83 MB dl / 188 MB installed | GPL-2.0-or-later | **pinned** — `zip` (strip root); sha256 `fcf30850371a…` (publisher `.sha256`) |
| `/Apps/PuTTY` | PuTTY | 0.85 | chiark.greenend.org.uk | 4 MB dl / 7 MB installed | MIT | **pinned** — `zip`; sha256 `e0b36e5381ec…` (computed at pin) |
| `/Apps/WinSCP Portable` | WinSCP Portable | 6.7.2 | PortableApps.com | 9 MB dl / 86 MB installed | GPL-3.0 | **pinned** — `paf`; sha256 `75bab8ae38fb…` (publisher) |
| `/Apps/SysinternalsSuite` | Sysinternals Suite | 2026-12-15 | download.sysinternals.com | 360 MB dl / 450 MB installed | Microsoft Sysinternals EULA | **pinned** — `zip`; sha256 `a5efcaa6bed3…` (computed at pin) |
| `/Apps/TestDisk` | TestDisk & PhotoRec | 7.2 | cgsecurity.org | 26 MB dl / 76 MB installed | GPL-2.0 | **pinned** — `zip`; sha256 `e97e203ce77b…` (computed at pin) |
| `/Apps/CrystalDiskInfo` | CrystalDiskInfo | 9.9.6 | crystalmark.info / SourceForge | 9 MB dl / 19 MB installed | MIT | **pinned** — `zip`; sha256 `48c4a7335d5c…` (computed at pin; browser path needed for SourceForge) |
| `/Apps/HxDPortable` | HxD Portable | 2.5.0.0 | PortableApps dev package (XJDHDR / SourceForge) | 3 MB dl / 13 MB installed | Freeware (HxD, Maël Hörz) | **pinned** — `paf`; sha256 `9617417a4c89…` (computed at pin; official mh-nexus.de returned 502) |
| `/Apps/Rufus` | Rufus | 4.16 | github.com/pbatard/rufus/releases | 2 MB dl / 2 MB installed | GPL-3.0 | **pinned** — `copy`; sha256 `8351a56c134a…` (computed at pin) |
| `/Apps/Notepad++` | Notepad++ | 8.9.9.1 | github.com/notepad-plus-plus/notepad-plus-plus/releases | 8 MB dl / 26 MB installed | GPL-3.0-or-later | **pinned** — `zip`; sha256 `cbcefa34677e…` (publisher `.checksums.sha256`) |
| `/Apps/HWiNFO` | HWiNFO | 8.70 | hwinfo.com (SAC publisher mirror) | 21 MB dl / 22 MB installed | Freeware (non-commercial; HWiNFO 64/ARM64) | **pinned** — `zip`; sha256 `e5cd0db494aa…` (computed at pin) |
| `/Apps/Everything` | Everything | 1.4.1.1032 | voidtools.com | 2 MB dl / 3 MB installed | Freeware | **pinned** — `zip` + `EverythingPortable.cmd` wrapper; sha256 `698df475ec44…` (computed at pin) |
| `/Apps/WiresharkPortable` | Wireshark Portable | 4.6.11 | Wireshark win64 PortableApps package | 95 MB dl / 336 MB installed | GPL-2.0-or-later | **pinned** — `paf`; sha256 `985440791c72…` (computed at pin; no Npcap bundled) |
| `/Apps/OCCT` | OCCT | 18.0.3 | ocbase.com | 177 MB dl / 177 MB installed | Freeware (personal/non-commercial; OCCT EULA) | **pinned** — `copy`; sha256 `3ea3c720628b…` (publisher checksum) |
| `/Apps/WizTree` | WizTree | 4.35 | diskanalyzer.com | 8 MB dl / 20 MB installed | Freeware | **pinned** — `zip`; sha256 `b3bcbc0b3027…` (computed at pin) |
| `/Apps/SystemInformer` | System Informer | 4.0.26241.138 | github.com/winsiderss/systeminformer/releases | 21 MB dl / 51 MB installed | MIT | **pinned** — `zip`; sha256 `3e12cc4f1ffa…` (computed at pin) |
| `/Apps/BlueScreenView` | NirSoft BlueScreenView | 1.55 | nirsoft.net | 1 MB dl / 0.2 MB installed | Freeware (NirSoft EULA) | **pinned** — `zip`; sha256 `df57d4c9418d…` (computed at pin) |
| `/Apps/DDU` | Display Driver Uninstaller | 18.1.6.4 | download.wagnardsoft.com | 2 MB dl / 3.4 MB installed | Freeware (Wagnardsoft) | **pinned** — `7z`; sha256 `2d59f9564c9c…` (computed at pin) |
| `/Apps/SDIO` | Snappy Driver Installer Origin | 2.0.10.898 | glenn.delahoy.com | 11 MB dl / 30 MB installed | GPL-3.0 | **pinned** — `zip`; sha256 `a1b8a52c453b…` (computed at pin; driver packs separate) |
| `/Apps/EmsisoftEmergencyKit` | Emsisoft Emergency Kit | 2025.7.0.12683 | dl.emsisoft.com | 350 MB dl / 765 MB installed | Freeware (personal use; Emsisoft EULA) | **pinned** — `7z`; sha256 `3309d0ffd7af…` (computed at pin) |
| `/Apps/AdwCleaner` | Malwarebytes AdwCleaner | 8.8.2.649 | downloads.malwarebytes.com | 9 MB dl / 9.3 MB installed | Freeware (Malwarebytes EULA) | **pinned** — `copy`; sha256 `899e3adf70c0…` (computed at pin) |
| `/Apps/WindowsRepairToolbox` | Windows Repair Toolbox | 3.0.4.9 | windows-repair-toolbox.com | 3 MB dl / 4.3 MB installed | Freeware | **pinned** — `zip`; sha256 `ad4d0461bcf9…` (computed at pin; tools downloaded on demand) |
| `/ESP32` | `esptool` v5.7.0 standalone Windows x64 zip (flashing tool) + MicroPython `ESP32_GENERIC` v1.29.0 firmware (`ESP32_GENERIC-20260824-v1.29.0.bin`) | 5.7.0 / 1.29.0 | github.com/espressif/esptool/releases, micropython.org | ~62 MB + 1.7 MB | GPL-2.0-or-later / MIT | **pinned** — 2 items, sha256 computed at pin (esptool has a `github` update check); Arduino board packages and CP210x/CH340 drivers not included (scope choice 2026-12-28) |
| `/Docs` | First aid cards, planning aids, emergency phrasebook | 1.0 | repo-authored HTML (`content/Docs`) | ~32 KB | CC0-1.0 | **repo** — staged from `content/Docs`, SHA-256 in manifest |
| `/Maps` | Map viewer (`index.html`, `Start-Maps.ps1/.cmd`, README) + MapLibre 6.23.1, PMTiles JS 4.5.0, Protomaps basemaps 5.7.2 vendor files | 1.0 / libs above | repo-authored viewer + vendored BSD-3 libraries (`content/Maps`) | ~2.8 MB | CC0-1.0 / BSD-3-Clause | **repo** — staged from `content/Maps`, SHA-256 in manifest |
| `/Maps` | World overview basemap `world_z5.pmtiles` | Protomaps build 20261223, maxzoom 5 | build.protomaps.com via `pmtiles extract` | 14.4 MB | ODbL-1.0 (OSM) / Protomaps produced work | **local** — in staging; sha256 `f8cec9581d6f…` |
| `/Maps/tools` | go-pmtiles Windows CLI | 1.31.2 | github.com/protomaps/go-pmtiles/releases | 17 MB | BSD-3-Clause | **pinned** — sha256 `a658baa4d7e5…` (computed at pin) |
| `/Maps/Android` | Organic Maps Android APK | 2026.12.26-2-android | github.com/organicmaps/organicmaps/releases | 63 MB | Apache-2.0 | **pinned** — sha256 `716060e2e0b3…` (computed at pin) |
| `/Radio` | CHIRP programming guide + `chirp-channels-monitor.csv` + `chirp-channels-frs-murs.csv` | 1.0 | repo-authored (`content/Radio`) | ~17 KB | CC0-1.0 | **repo** — staged from `content/Radio`, SHA-256 in manifest |
| `/Radio/CHIRP` | CHIRP-next Windows standalone zip | 20261225 | archive.chirpmyradio.com (official download page) | 29 MB | GPL-3.0 | pinned-no-checksum — Cloudflare blocked automated download; fetch via browser and record SHA-256 |
| `/Dev` | VS Code portable (zip build) | 1.151.1 | update.code.visualstudio.com (`win32-x64-archive`) | 348 MB dl / 966 MB installed | MIT (source) / Microsoft Software License Terms (binaries) | **pinned** — `zip` (`flattenHashRoot`, `preserve` `data`, `Start-VSCode.cmd` wrapper); sha256 `4e6ab3d7…5e46d75a` |
| `/Dev` | PowerShell | 7.7.1 | github.com/PowerShell/PowerShell/releases | 110 MB dl / 256 MB installed | MIT | **pinned** — `zip`; sha256 `8f4c3878…4ca132a48` |
| `/Dev` | Python (relocatable amd64 zip) | 3.15.3 | python.org | 34 MB dl / 122 MB installed | PSF-2.0 | **pinned** — `zip` (pip, tkinter, bundled `Doc`); sha256 `dbc2e800…9a8ac284307` |
| `/Dev` | Git for Windows PortableGit | 2.56.1.2 | github.com/git-for-windows/git/releases | 66 MB dl / 420 MB installed | GPL-2.0 | **pinned** — `7z`; sha256 `61c3b282…8f6f326f391` |
| `/Dev` | Node.js LTS | 26.15.1 | nodejs.org/dist | 39 MB dl / 108 MB installed | MIT | **pinned** — `zip` (strip root); sha256 `d2547f11…5e0c37de1e` |
| `/Dev` | .NET SDK | 10.0.405 | builds.dotnet.microsoft.com | 290 MB dl / 775 MB installed | MIT | **pinned** — `zip`; sha256 `d88229e8…00def9c794` |
| `/Dev` | w64devkit (MinGW-w64 GCC/G++, make, BusyBox) | 2.12.1 | github.com/skeeto/w64devkit/releases | 66 MB dl / 727 MB installed | Unlicense (toolchain components keep own licenses) | **pinned** — `7z` (strip root, `Start-W64Devkit.cmd` wrapper); sha256 `4b83a2d9…2e3333a` |
| `/Dev` | CMake | 4.5.2 | github.com/Kitware/CMake/releases | 54 MB dl / 143 MB installed | BSD-3-Clause | **pinned** — `zip` (strip root); sha256 `146cb180…534d96d01d` |
| `/Dev` | Zeal offline docs browser | 0.9.2 | github.com/zealdocs/zeal/releases | 121 MB dl / 520 MB installed | GPL-3.0 | **pinned** — `zip` (strip root); portable build (config/cache/docsets next to exe); sha256 `8a3a7575…0ab611475c` |
| `/Dev/Docsets` | Dash/Zeal docsets: Python, NodeJS, Bash, CMake, SQLite | 2026-12-26 snapshot | kapeli.com/feeds | 51 MB | upstream docs licenses (PSF-2.0, MIT, GPL-3.0, BSD-3-Clause, Public Domain) | **pinned** — `tgz` into `Zeal\docsets` (`sharedTarget`); rolling feeds re-pinned manually |
| `/Dev/Reference` | tldr-pages (en) | 2.3 | github.com/tldr-pages/tldr/releases | 3.3 MB | CC-BY-4.0 | **pinned** — `zip` into `Reference\tldr`; 7788 pages |
| `/Dev/Reference` | CPython Doc sources (`.rst`) | 3.15.3 | github.com/python/cpython tag archive | 33 MB dl / 9 MB extracted | PSF-2.0 | **pinned** — `tar` include `*/Doc/*.rst`; 557 files |
| `/Dev/Reference` | PowerShell 7.7 docs (markdown) | commit `7fc681d` (2026-12-17) | github.com/MicrosoftDocs/PowerShell-Docs | 28 MB dl / 5 MB extracted | CC-BY-4.0 | **pinned** — `tar` include `reference/7.7` + `reference/includes`; 483 files |
| `/Dev/Extensions` | VSIX bundle: Copilot Chat 0.48.1; Python 2026.15.2026121701 + Pylance 2026.4.103 + Debugger 2026.7.13511011 + Python Environments 1.47.2026121601; PowerShell 2026.1.2; C/C++ 1.36.0; C# 11.17.17 + .NET Install Tool 3.2.0; llama-vscode 0.0.82 | as listed | marketplace.visualstudio.com (`vspackage`, gzip-encoded) | ~396 MB | MIT / Microsoft Software License Terms / GitHub extension terms | **pinned** — `encoding: gzip`; installed offline by `Install-VSCodeExtensions.cmd` |
| `/Dev` | Dev helper content: `README.html`, `Start-DevShell.ps1/.cmd`, VS Code portable settings (`settings.json`, `chatLanguageModels.json`), extension installer, RAG MCP server + configs | 1.0 | repo-authored (`content/Dev`) | ~35 KB | CC0-1.0 | **repo** — staged from `content/Dev`, SHA-256 in manifest |
| `/Printing` | OpenSCAD (parametric CAD; GUI + `openscad.com` console) | 2026.11-RC1 | files.openscad.org/rc (signed official RC) | 67 MB dl / 231 MB installed | GPL-2.0 | **pinned** — `zip` (strip root, preserves `libraries`, `data`, launcher); publisher `.sha256` matched; sha256 `539ef876…5f39ac1` |
| `/Printing/OpenSCAD/libraries` | BOSL2 OpenSCAD library (threads, gears, shapes) | 2.0.794 | codeload.github.com/BelfrySCAD/BOSL2 tag archive | 7 MB dl | BSD-2-Clause | **pinned** — `tar` (strip 1) into `OpenSCAD/libraries/BOSL2`; sha256 `419d1115…9c6b1550` |
| `/Printing` | FreeCAD (parametric CAD, mesh workbench, TechDraw) | 26.3 | github.com/FreeCAD/FreeCAD/releases | 345 MB dl / 1.79 GB installed | LGPL-2.1-or-later | **pinned** — `7z` (strip root, preserves `data`, launcher); GitHub digest matched; sha256 `097f7bb0…413a5a` |
| `/Printing` | OrcaSlicer portable (slicer + profiles) | 2.5.5 | github.com/OrcaSlicer/OrcaSlicer/releases | 195 MB dl / 541 MB installed | AGPL-3.0 | **pinned** — `zip` (preserves `data_dir`, launcher); GitHub digest matched; sha256 `19c4abb7…e58a4a3e` |
| `/Printing` | MeshLab (mesh inspection/repair) | 2025.07d | github.com/cnr-isti-vclab/meshlab/releases | 76 MB dl / 163 MB installed | GPL-3.0 | **pinned** — `zip`; GitHub digest matched; sha256 `c577e405…f5bd21` |
| `/Printing` | Blender LTS (mesh modeling/sculpting) | 4.5.18 | download.blender.org/release/Blender4.5 | 380 MB dl / 880 MB installed | GPL-3.0-or-later | **pinned** — `zip` (strip root, preserves `data`, launcher); publisher `.sha256` matched; sha256 `a3071355…572a6c34` |
| `/Printing` | Blender (current release line) | 5.3.1 | download.blender.org/release/Blender5.3 | 406 MB dl / 947 MB installed | GPL-3.0-or-later | **pinned** — `zip` (strip root, preserves `data`, launcher); publisher `.sha256` matched; sha256 `7545c1e6…34b8005` |
| `/Printing` | Printing helper content: `README.html`, `Printing-Guide.html`, `Start-Here.cmd`, 5 OpenSCAD models, `Models/README.md`, 6 per-app `Start-*.cmd` launchers | 1.0 | repo-authored (`content/Printing`) | ~35 KB | CC0-1.0 | **repo** — staged from `content/Printing`, SHA-256 in manifest |
| `/Comms` | Amateur Radio Q&A ZIM (`ham.stackexchange.com_en_all_2026-10.zim`) | 2026-10 | download.kiwix.org/zim/stack_exchange | 73.5 MB | CC-BY-SA-4.0 (Stack Exchange) | **pinned** — publisher `.sha256` matched; `urlRegex` update check |
| `/Comms/Meshtastic` | Meshtastic firmware v2.7.26.54e0d8d: `firmware-{esp32,esp32c3,esp32c6,esp32s3,nrf52840,rp2040,rp2350,stm32}-*.zip` + `firmware-*.json` | 2.7.26.54e0d8d | github.com/meshtastic/firmware/releases | ~260 MB | GPL-3.0 | **pinned** — 9 items, sha256 computed at pin, per-chip `github` update checks |
| `/Comms`, `/Bench`, `/Power`, `/Mobility`, `/FieldOps` | Authored field guides and templates: READMEs, Comms-Reference, Antenna-Calculator, Pinouts-Datasheets, Bench-HowTo, Power-Reference, Circuit-Calc, Mobility-Reference, OBD-II-Codes, Water-Treatment, FieldOps-Reference, CSVs | 1.0 | repo-authored (`content/`) | ~220 KB | CC0-1.0 | **repo** — 22 items, staged from `content/`, SHA-256 in manifest |
| `/Bench` | Arduino Q&A ZIM (`arduino.stackexchange.com_en_all_2026-10.zim`), Raspberry Pi Q&A ZIM (`raspberrypi.stackexchange.com_en_all_2026-10.zim`) | 2026-10 | download.kiwix.org/zim/stack_exchange | 247.6 MB + 284.7 MB | CC-BY-SA-4.0 | **pinned** — publisher `.sha256` matched |
| `/Mobility` | Motor Vehicle Mechanics Q&A ZIM, Bicycles Q&A ZIM | 2026-10 | download.kiwix.org/zim/stack_exchange | 325.8 MB + 476.1 MB | CC-BY-SA-4.0 | **pinned** — publisher `.sha256` matched |
| `/FieldOps` | NHS Medicines A to Z (14.6 MB), Water Treatment Library (20 MB), Food for Preppers (93.3 MB), USDA Guide to Home Canning (18.9 MB), Medical Sciences Q&A (57.8 MB), The Great Outdoors Q&A (135.3 MB) | 2026-09b / 2024-08 / 2025-04 / 2025-04 / 2026-10 / 2026-10 | download.kiwix.org/zim (`zimit`, `other`, `stack_exchange`) | ~340 MB | OGL-3.0 (NHS) / USDA public domain / CC-BY-SA-4.0 / verify (zimgit) | **pinned** — publisher `.sha256` matched; `urlRegex` update checks |
| `/FieldOps/EMP` | EMP & solar-storm protection pack: `README.html`, `EMP-Protection.html`, `EMP-Quick-Cards.html`, `EMP-container-test-log.csv` | 1.0 | repo-authored (`content/FieldOps/EMP`) | ~45 KB | CC0-1.0 | **repo** — 4 items, staged from `content/`, SHA-256 in manifest; `FieldOps/README.html` updated to link it |
| `/FieldOps/EMP` | CISA, *EMP Protection and Resilience Guidelines for Critical Infrastructure and Equipment* (2019, 6.7 MB); *Report of the Commission to Assess the Threat to the United States from EMP Attack — Critical National Infrastructures* (2008, 7.3 MB) | 2019 / 2008 | cisa.gov, loc.gov | ~14 MB | US Government works (public domain in the US per 17 U.S.C. 105) | **pinned** — 2 items, sha256 computed at pin, no update check; open with SumatraPDF |
| `/Torrents` | qBittorrent Portable 5.3.2 (GUI BitTorrent client) | 5.3.2 | portableapps.com (`download2.portableapps.com`) | 19 MB dl / 49 MB installed | GPL-2.0-or-later source / GPL-3.0-or-later binary (qBittorrent, OpenSSL exception); PortableApps launcher GPL-3.0 | **pinned** — `paf`; publisher SHA-256 matched `54110731…ebd68a4`; `urlRegex` update check |
| `/Torrents` | aria2 1.37.0 (command-line downloader with BitTorrent/magnet support) | 1.37.0 | github.com/aria2/aria2/releases | 2.4 MB dl | GPL-2.0 (with OpenSSL exception) | **pinned** — `zip` (strip root); sha256 `67d01530…28d9b288` (computed at pin); `github` update check |
| `/Torrents` | Torrents pack: `README.html`, `Legal-Torrents.html` (36 verified legal torrents), `legal-torrents.csv`, `Start-Torrents.cmd`, `Get-Torrent.cmd` | 1.0 | repo-authored (`content/Torrents`) | ~76 KB | CC0-1.0 | **repo** — 5 items, staged from `content/`, SHA-256 in manifest; magnets computed from publisher `.torrent` files |
| `/Docs/Index/rfc` | RFC index + 25 core RFCs (`rfc-index.txt`, `rfc{768,791,792,793,826,854,1034,1035,1180,1918,2131,2132,2460,3339,3550,3986,4122,5321,5322,7252,8446,9110,9111,9112,9293}.txt`) | 2026-12-27 snapshot | rfc-editor.org/rfc | ~5 MB | IETF Trust / RFC Editor | **pinned** — 26 items, sha256 computed at pin |
| `/Docs/Index` | `README.md` — offline index instructions, corpora, provenance | 1.0 | repo-authored (`content/Docs/Index`) | ~3 KB | CC0-1.0 | **repo** |
| `/Recovery` | `Restore-Runbook.md`, `Continuity-Plan.md` (non-sensitive restore/continuity runbooks; vault checklist) | 1.0 | repo-authored (`content/Recovery`) | ~11 KB | CC0-1.0 | **repo** |
| `/Vault` | `EmergenC-Vault.hc` (encrypted container) | operator | operator-supplied | — | — | **operator-supplied** — never downloaded or committed |

Fallback ZIMs if layout must shrink: `wikipedia_en_all_nopic_2026-06.zim` (49 G) or `wikipedia_en_all_mini_2026-09.zim` (13 G).

## Verified Checksums at Time of Pinning

- Ventoy 1.1.19 release `sha256.txt`: `08c5b2ffabcb81da89eb24fc3607842cb58ada3ee67579f16682208aef685b00  ventoy-1.1.19-windows.zip` (also `7eaa775f…e4a9` linux.tar.gz, `3ef9d79c…5cc3` livecd.iso).
- VeraCrypt 1.26.31 `veracrypt-1.26.31-sha256sum.txt`: `05712c10d0e27b88a2e16ae62b807a77afd2d11c48847fccb2e51d004bd4252b  VeraCrypt Portable 1.26.31.exe`.
- Linux Mint 22.3 `sha256sum.txt`: `45a835b5dddaf40e84d776549e0b19b3fbd49673b6cc6434ebddbfcd217df776 *linuxmint-22.3-xfce-64bit.iso`.

Others: record the publisher checksum at download and update the manifest.

## Size Budget vs 1 TB (931 GiB)

| Bucket | Approx. |
|---|---:|
| Wikipedia with images | 119 G |
| ISOs (Mint + SystemRescue + Windows) | ~9–11 GB |
| AI runtime + models | ~12–20 GB |
| Kiwix app + other ZIMs | ~5–20 GB |
| Apps/utilities (27 portable items incl. diagnostics/recovery) | ~1.9 GB download / ~4.6 GB installed |
| Dev platform (9 toolchains + 5 docsets + 3 reference sets + 10 VSIX) | ~1.6 GB download / ~4.0 GB installed |
| 3D printing (OpenSCAD + BOSL2, FreeCAD, OrcaSlicer, MeshLab, Blender 4.5 + 5.3) | ~1.5 GB download / ~4.6 GB installed |
| Domain packs (11 ZIMs ~1.74 GB + Meshtastic firmware ~0.26 GB + RFCs ~0.005 GB + authored ~0.2 MB) | ~2.0 GB download (ZIMs/firmware stored as-is) |
| EMP pack (2 US Government PDFs ~14 MB + 4 authored files ~45 KB) | ~14 MB |
| Torrents pack (qBittorrent Portable + aria2 ~21 MB download / ~52 MB installed + 5 authored files ~76 KB) | ~21 MB |
| Maps (viewer + world z5 + tools + Organic Maps APK; before regional extracts) | ~95 MB |
| Docs + Radio (cards/planning/phrases, CHIRP guide/CSVs, CHIRP zip when downloaded) | ~30 MB |
| VeraCrypt + ESP32 kit | ~2–3 GB |
| **Estimated used** | **~167–193 GB** (plus regional map extracts) |
| Headroom 15–20% (~140–186 GiB) | ~140–186 GiB |
| Remaining for documents/vault + growth | ~565–635 GiB |

## Validation So Far

On 2026-12-24 the staged, checksum-verified Ventoy 1.1.19 zip was copied to the 32 GB trial drive with `Install-EmergenCPayload.ps1 -DriveLetter D -Apply`; `New-EmergenCManifest.ps1 -Root D:\` regenerated the manifest (2 entries); `Test-EmergenCWriteVerification.ps1 -DriveLetter D` returned **Pass** (14 checks, 0 failed).

On 2026-12-25 all ten original `/Apps` items were downloaded to gitignored `payload/cache`, SHA-256 verified, installed into a test folder with `Update-EmergenCPortableTools.ps1 -Apply`, and smoke-tested on the host (CLI version checks and GUI launch). On 2026-12-26 the 17 additional apps selected by the operator were pinned, downloaded, verified, installed into `C:\ec-apps2`, and host smoke-tested; the installed set totals ~4.6 GB. See [portable-apps.md](portable-apps.md) for results and observed traces. On 2026-12-26 all 27 apps were then verified for offline launch inside a clean Hyper-V Windows 11 Pro 24H2 VM with no network adapter, the exFAT apps volume attached, and a fresh admin profile: 27/27 launched with no AppData/LocalAppData creation.

On 2026-12-26 the `/Maps` viewer was built (MapLibre GL JS 6.23.1 + PMTiles JS 4.5.0 + Protomaps Basemap style 5.7.2) and tested in a Chromium browser against `world_z5.pmtiles` over the bundled `Start-Maps.ps1` local server: the world basemap rendered offline with controls, scale, cursor coordinates and zoom display. Content staging for repo-authored `/Docs`, `/Radio`, and `/Maps` files was verified via `Get-EmergenCPayload.ps1` (18 repo items); go-pmtiles and Organic Maps APK were downloaded to staging; CHIRP-next remains pinned-no-checksum pending browser download. Pester payload-tool tests: 22 passed (41 total across both suites).

On 2026-12-26 the `/Dev` development platform (39 manifest items: 9 toolchains, 5 Zeal docsets, 3 reference sets, 10 VSIX, 12 repo-authored helpers) was pinned with SHA-256, staged with `Get-EmergenCPayload.ps1 -Download`, extracted with `Update-EmergenCPortableTools.ps1 -Destination C:\ec-dev-test -Folder Dev -Apply` (17 tool/reference items extracted, `tools-manifest.json` written), and host smoke-tested. See [dev-platform.md](dev-platform.md).

On 2026-12-27 the `/Printing` 3D printing slice (7 archives: OpenSCAD 2026.11-RC1, BOSL2 2.0.794, FreeCAD 26.3, OrcaSlicer 2.5.5, MeshLab 2025.07d, Blender 4.5.18 and 5.3.1; plus 15 repo-authored guide/model/launcher files) was pinned with SHA-256 (publisher/GitHub digests matched for the six downloadable archives), staged with `Get-EmergenCPayload.ps1 -ItemId printing-* -Download`, extracted with `Update-EmergenCPortableTools.ps1 -Destination C:\ec-print-test -Folder Printing -Apply`, and host smoke-tested (OpenSCAD rendered all five models plus a BOSL2 include; FreeCAD/Blender CLI versions verified with user dirs redirected to the drive; OrcaSlicer and MeshLab launched with no app config in AppData; launchers and data dirs survived re-extraction). See [offline-3d-printing.md](offline-3d-printing.md).

On 2026-12-27 the six operational domain packs were added: 11 Kiwix ZIMs (amateur radio, mechanics, bicycles, Arduino, Raspberry Pi, NHS Medicines, water treatment, food preparation, USDA canning, medical sciences, outdoors — publisher `.sha256` matched for all), 9 Meshtastic firmware assets (v2.7.26.54e0d8d, sha256 computed at pin), 25 core RFCs + `rfc-index.txt` (sha256 computed at pin), 22 repo-authored field-guide/template files (guides, calculators, CSVs) and an `operator-supplied` `/Vault` entry; `Recovery/Restore-Runbook.md` + `Recovery/Continuity-Plan.md` added. The local docs index (`mcp-docs-server.py` v1.1.0) now indexes the RFC corpus and all authored domain folders (HTML converted to text with headings preserved) alongside `/Dev/Reference`. Validation: manifest/Pester suite, docs index build with the new corpora, and repo content staging via `Get-EmergenCPayload.ps1 -Download`. See [domain-packs.md](domain-packs.md).

On 2026-12-27 the `/FieldOps/EMP` pack was added after a Kiwix catalogue check found no EMP-related ZIM: `EMP-Protection.html` (threat model E1/E2/E3 + solar storms + lightning, the three rules, Faraday-container options, build/test procedures, device-by-device kit guidance, before/during/after checklists, drive verification, space-weather scales, myths, limits and sources), `EMP-Quick-Cards.html` (8 printable cards), `EMP-container-test-log.csv`, `README.html`, and two pinned public-domain US Government PDFs (CISA 2019 guidelines 6.7 MB; EMP Commission 2008 report 7.3 MB, SHA-256 computed at pin from cisa.gov and loc.gov). Validation: manifest/Pester suite (65 tests), repo staging via `Get-EmergenCPayload.ps1`, both PDFs downloaded and identified by title text before pinning, pages rendered in a browser over a local http server. See [emp-protection.md](emp-protection.md).

On 2026-12-27 the `/Torrents` BitTorrent pack was added: qBittorrent Portable 5.3.2 (`paf`, publisher SHA-256 matched) and aria2 1.37.0 (`zip`, sha256 computed at pin), plus five authored files — `README.html`, a filterable `Legal-Torrents.html`, `legal-torrents.csv` with 36 legal torrents (Kiwix ZIMs, Linux Mint/Ubuntu/Debian/Fedora/Kali/Arch ISOs, OpenStreetMap planet, Wikipedia dump via Academic Torrents, Internet Archive public-domain items), `Start-Torrents.cmd` and `Get-Torrent.cmd`. Every `.torrent` URL was fetched and parsed; infohashes (SHA-1 of the bencoded `info` dict) and magnets were computed from the publisher files. Validation: Pester suite (70 tests), `Get-EmergenCPayload.ps1` repo plan, `Update-EmergenCPortableTools.ps1 -Folder Torrents -Apply` into a temp folder, qBittorrent launch smoke test, `Get-Torrent.cmd` usage/`--help`, privacy check. See [torrents.md](torrents.md).

On 2026-12-28 the remaining pending items were pinned after operator selection: **SystemRescue 13.04** (`systemrescue-13.04-amd64.iso`, 1,383.8 MiB, publisher `.sha256` matched, `urlRegex` update check), **esptool 5.7.0** (`esptool-v5.7.0-windows-amd64.zip`, 61.9 MB, sha256 computed at pin, `github` update check), **MicroPython `ESP32_GENERIC` v1.29.0** (`ESP32_GENERIC-20260824-v1.29.0.bin`, 1.7 MB), and the two GGUF models — **Qwen3.5-4B Q4_K_M** (2,614 MiB, CPU tier) and **Gemma 4 12B it Q4_K_M** (6,791.9 MiB, GPU tier for the RTX 5060 Ti 16 GB, multimodal). All five were downloaded to staging with `Get-EmergenCPayload.ps1 -Download` and verified (SHA-256). Pester 70 passing.

On 2026-12-28 the Stage 7 offline-AI rehearsal added two `/AI` items. **`vc-redist-x64`** (Microsoft Visual C++ v14 Redistributable 14.52.37025, 18 MB, sha256 `7aca0477…8ddc29835` computed at pin) — a real payload gap: on a clean Windows `llama-cli.exe` exits `0xC0000135` without it, and installing it made `llama.cpp` run (Qwen3.5-4B Q4_K_M, 8.1 t/s generation on 4 vCPU, no network). **`ai-readme`** (`content/AI/README.html`, CC0) — operator quick-start for `/AI`, written because the rehearsal showed Unsloth Studio's first run downloads `uv` + Python 3.13 and fails offline, while `llama.cpp` works. Drive manifest regenerated: **206 files, 206/206 verified**.

Also on 2026-12-28: the **11 pinned domain-pack ZIMs** (Stack Exchange ×7, NHS Medicines A to Z, water treatment, food preparation, USDA canning — 1.71 GB) were **staged but had never been copied to the drive**; `Install-EmergenCPayload.ps1 -DriveLetter D -Apply` copied them and the drive manifest was regenerated (**206 files, 25-check verification Pass**). `/FieldOps/README.html` was corrected at the same time — the medicine ZIM it described as "WikiMed" is zimgit's *Medical Library* (12 PDF books, no search index), so the readme now points drug lookups at the NHS Medicines ZIM. Host verification: `llama.cpp` CUDA 12.4 + Gemma 12B Q4_K_M (`-ngl 99`) 12.0 t/s generation; Vulkan + Qwen3.5-4B works; `esptool` 5.7.0 runs standalone; Kiwix opens the medicine ZIM and searches the NHS ZIM.

## Stage Gate

Operator approves content list, licenses, and total size before downloading the large items and before Stage 8 writes.
