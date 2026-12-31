# Portable Apps — Inventory, Sourcing, and Smoke Tests

Status: **all 27 `/Apps` items pinned, host pre-checked, and verified in a clean offline Windows VM (2026-12-25/26).**

Related: [payload.md](payload.md) · [../THIRD_PARTY.md](../THIRD_PARTY.md) · [../scripts/SurvivalOnAStick.PayloadManifest.json](../scripts/SurvivalOnAStick.PayloadManifest.json)

## Sourcing Policy

**Upstream-first.** Use the publisher's own portable/zip build with a published or verified SHA-256.
Use PortableApps.com `.paf.exe` packages only where upstream has no clean portable build.

PortableApps.com assessment (checked 2026-12-25):

- Still actively maintained: Platform 30.6.2, releases dated 2026-12-23/24, 500+ real portable apps, open source, SHA-256 published on download pages.
- Caveats: `.paf.exe` is an NSIS repackage (extra trust hop, versions can lag upstream — its own outdated list showed calibre 9.21 upstream vs 9.13 portable); launchers can leave `HKCU\Software\PortableApps.com\Keys` registry backups; the app store/updater needs internet.
- Modern alternatives: upstream portable builds with checksums (best); `winget download` for acquisition (not itself portable); Portapps (small wrapper catalog); NirLauncher / Sysinternals Suite. Scoop/Chocolatey are unsuitable for an exFAT drive (shims, symlinks, host state). Other launchers (LiberKey, SyMenu, PStart, ASuite, WinPenPack) are less maintained and add nothing over PortableApps.

## Pinned `/Apps` Inventory

All 27 items are pinned in the manifest and install to `/Apps/<targetFolder>/`. The first 10 were pinned 2026-12-25; 17 additional apps were selected by the operator and pinned 2026-12-26.

| id | App | Version | Source | Install type | Download | Installed | License | Checksum provenance | Launch |
|---|---|---|---:|---:|---:|---|---|---|---|
| `calibre-windows` | calibre Portable | 9.21.0 | upstream (kovidgoyal/calibre) | `calibre-portable` | 253 MB | 939 MB | GPL-3.0 | computed at pin | `calibre-portable.exe` |
| `thorium-reader-windows` | Thorium Reader | 3.5.1 | upstream (EDRLab/thorium-reader) | `nested7z` | 118 MB | 393 MB | BSD-3-Clause | computed at pin | `ThoriumPortable.cmd` (wrapper -> `Thorium.exe`) |
| `sumatrapdf-windows` | SumatraPDF | 3.6.1 | upstream (sumatrapdfreader.org) | `copy` | 20 MB | 19 MB | GPL-3.0 | computed at pin | `SumatraPDF-3.6.1-64.exe` |
| `libreoffice-windows` | LibreOffice Portable | 26.2.4 | PortableApps.com (hosted by Document Foundation) | `paf` | 213 MB | 884 MB | MPL-2.0 | publisher (PortableApps SHA-256) | `LibreOfficePortable.exe` |
| `keepassxc-windows` | KeePassXC | 2.8.0 | upstream (keepassxreboot/keepassxc) | `zip` | 67 MB | 137 MB | GPL-2.0/3.0 | publisher (`.DIGEST`) | `KeePassXC.exe` |
| `sevenzip-windows` | 7-Zip Portable | 26.06 | PortableApps.com | `paf` | 4 MB | 14 MB | LGPL-2.1+ (unRAR restriction) | publisher (PortableApps SHA-256) | `7-ZipPortable.exe` |
| `vlc-windows` | VLC | 3.0.24 | upstream (videolan.org) | `zip` | 83 MB | 188 MB | GPL-2.0-or-later | publisher (`.sha256`) | `vlc.exe` |
| `putty-windows` | PuTTY | 0.85 | upstream (chiark) | `zip` | 4 MB | 7 MB | MIT | computed at pin | `PUTTY.EXE` |
| `winscp-windows` | WinSCP Portable | 6.7.2 | PortableApps.com | `paf` | 9 MB | 86 MB | GPL-3.0 | publisher (PortableApps SHA-256) | `WinSCPPortable.exe` |
| `sysinternals-suite` | Sysinternals Suite | 2026-12-15 | upstream (download.sysinternals.com) | `zip` | 360 MB | 450 MB | Microsoft Sysinternals EULA | computed at pin | `procexp64.exe` |
| `testdisk-photorec` | TestDisk & PhotoRec | 7.2 | upstream (cgsecurity.org) | `zip` | 26 MB | 76 MB | GPL-2.0 | computed at pin | `testdisk_win.exe` (also `photorec_win.exe`, `qphotorec_win.exe`, `fidentify_win.exe`) |
| `crystaldiskinfo` | CrystalDiskInfo | 9.9.6 | upstream (CrystalMark/SourceForge) | `zip` | 9 MB | 19 MB | MIT | computed at pin | `DiskInfo64.exe` |
| `hxd` | HxD Portable | 2.5.0.0 | PortableApps dev package (XJDHDR / SourceForge) | `paf` | 3 MB | 13 MB | Freeware (HxD, Maël Hörz) | computed at pin | `HxDPortable.exe` |
| `rufus` | Rufus | 4.16 | upstream (pbatard/rufus) | `copy` | 2 MB | 2 MB | GPL-3.0 | computed at pin | `rufus-4.16.exe` |
| `notepadpp` | Notepad++ | 8.9.9.1 | upstream (notepad-plus-plus) | `zip` | 8 MB | 26 MB | GPL-3.0-or-later | publisher (`.checksums.sha256`) | `notepad++.exe` |
| `hwinfo` | HWiNFO | 8.70 | upstream (SAC publisher mirror) | `zip` | 21 MB | 22 MB | Freeware (non-commercial; HWiNFO 64/ARM64) | computed at pin | `HWiNFO64.exe` |
| `everything` | Everything | 1.4.1.1032 | upstream (voidtools.com) | `zip` | 2 MB | 3 MB | Freeware | computed at pin | `EverythingPortable.cmd` (wrapper -> `everything.exe`) |
| `wireshark-portable` | Wireshark Portable | 4.6.11 | upstream (Wireshark win64 PortableApps package) | `paf` | 95 MB | 336 MB | GPL-2.0-or-later | computed at pin | `WiresharkPortable64.exe` |
| `occt` | OCCT | 18.0.3 | upstream (ocbase.com) | `copy` | 177 MB | 177 MB | Freeware (personal/non-commercial; OCCT EULA) | publisher | `OCCT18.0.3.exe` |
| `wiztree` | WizTree | 4.35 | upstream (diskanalyzer.com) | `zip` | 8 MB | 20 MB | Freeware | computed at pin | `WizTree64.exe` |
| `systeminformer` | System Informer | 4.0.26241.138 | upstream (winsiderss/systeminformer) | `zip` | 21 MB | 51 MB | MIT | computed at pin | `amd64\SystemInformer.exe` |
| `bluescreenview` | NirSoft BlueScreenView | 1.55 | upstream (nirsoft.net) | `zip` | 1 MB | 0.2 MB | Freeware (NirSoft EULA) | computed at pin | `BlueScreenView.exe` |
| `ddu` | Display Driver Uninstaller | 18.1.6.4 | upstream (Wagnardsoft) | `7z` | 2 MB | 3.4 MB | Freeware (Wagnardsoft) | computed at pin | `Display Driver Uninstaller.exe` |
| `sdio` | Snappy Driver Installer Origin | 2.0.10.898 | upstream (glenn.delahoy.com) | `zip` | 11 MB | 30 MB | GPL-3.0 | computed at pin | `SDIO_x64_R898.exe` |
| `emsisoft-emergency-kit` | Emsisoft Emergency Kit | 2025.7.0.12683 | upstream (dl.emsisoft.com) | `7z` | 350 MB | 765 MB | Freeware (personal use; Emsisoft EULA) | computed at pin | `Start Scanner.exe` |
| `adwcleaner` | Malwarebytes AdwCleaner | 8.8.2.649 | upstream (downloads.malwarebytes.com) | `copy` | 9 MB | 9.3 MB | Freeware (Malwarebytes EULA) | computed at pin | `adwcleaner.exe` |
| `windows-repair-toolbox` | Windows Repair Toolbox | 3.0.4.9 | upstream (windows-repair-toolbox.com) | `zip` | 3 MB | 4.3 MB | Freeware | computed at pin | `Windows_Repair_Toolbox.exe` |

Total: ~1.9 GB download, ~4.6 GB installed. Full SHA-256 values live in the manifest.

### Per-item notes

- **calibre Portable**: the installer appends `Calibre Portable` to the argument and requires the final path to be **under 59 characters**. `/Apps` on a drive root (`E:\Apps`) is fine; the tooling enforces the check. It creates `Calibre Library` and `Calibre Settings` inside its own folder.
- **Thorium Reader**: extracted from the NSIS payload `$PLUGINSDIR/app-64.7z`. Not a true portable build; the manifest now generates `ThoriumPortable.cmd`, which passes `--user-data-dir="%~dp0portable-data"` and keeps Electron data on the drive.
- **SumatraPDF**: single portable `.exe`; publisher states no registry writes.
- **LibreOffice Portable**: publisher-hosted PortableApps package; includes `LibreOfficePortable.exe` plus per-module launchers.
- **KeePassXC**: official x64 zip contains the `.portable` marker; configuration stays in the app folder.
- **7-Zip Portable / WinSCP Portable / LibreOffice Portable / HxD Portable / Wireshark Portable**: PortableApps `.paf.exe` extracted with 7-Zip, excluding `$PLUGINSDIR`; their launchers write PortableApps data/registry backup state.
- **VLC**: official win64 zip (`vlc-3.0.24/`), stripped to the app folder.
- **PuTTY**: official `putty.zip` (flat files: `PUTTY.EXE`, `PLINK.EXE`, etc.).
- **Sysinternals Suite**: official suite zip; 360 MB, flat set of tools.
- **TestDisk & PhotoRec**: zip root is `testdisk-7.2/`, stripped to `/Apps/TestDisk`; includes partition repair (TestDisk) and file recovery (PhotoRec/QPhotoRec).
- **CrystalDiskInfo**: official version 9.9.6 zip from CrystalMark/SourceForge; creates `DiskInfo.ini` in its own folder. SourceForge's Cloudflare download endpoint blocked automated `curl` in this session; pins use the canonical SourceForge download URL and the cached copy was obtained through the browser path. If the cache is cleared, download via a browser or a direct SourceForge link.
- **HxD Portable**: the official `mh-nexus.de` site returned HTTP 502 on 2026-12-26, so the PortableApps-format HxD package from XJDHDR Random Code (SourceForge) was pinned. Its MD5 matches the PortableApps forum listing (`7a05bda386184848a71dd2a8e447af29`). Replace with an upstream package when the publisher site is available.
- **Rufus**: single portable exe; first-run shows the update-policy dialog. Writing drives requires elevation.
- **Notepad++**: official x64 portable zip; downloaded hash matches the release `.checksums.sha256`. `%APPDATA%\Notepad++` was present after host testing (may pre-exist on this host; verify in VM).
- **HWiNFO**: portable ZIP from the publisher's listed SAC mirror (hwinfo.com direct was Cloudflare-blocked in this session). HWiNFO 64/ARM64 are freeware for non-commercial use only; writes `HKCU\Software\HWiNFO64`. Sensor monitoring may request elevation.
- **Everything**: wrapper `EverythingPortable.cmd` uses `-instance SurvivalOnAStick -config "%~dp0Everything.ini"`. In testing this created `Everything.ini` and `Everything-SurvivalOnAStick.db` in the app folder; the host already had Everything installed, so a plain launch collided with the host single-instance service. VM verification on a clean host is required.
- **Wireshark Portable**: launches `Wireshark.exe`; no Npcap/WinPcap files were present in the extracted package, so live capture on a host without Npcap likely requires a separate Npcap install (admin). Opening/reading existing capture files offline is unaffected.
- **OCCT**: single self-contained exe (`OCCT18.0.3.exe`, publisher checksum matched) launches `OCCTGUI`; personal edition is free for non-commercial use only. Do not run stress tests during dry validation.
- **WizTree**: creates `WizTree3.ini` in its own folder; NTFS MFT scanning may request elevation.
- **System Informer**: official `bin.zip`; launch `amd64\SystemInformer.exe`. Full kernel/process features may require elevation.
- **NirSoft BlueScreenView**: 32-bit x64 zip included; reads existing minidumps (`C:\Windows\Minidump`) read-only.
- **DDU**: self-extracting 7z package; extracted to `/Apps/DDU`; requires .NET Framework 4.8 and is intended for Safe Mode driver cleanup, not routine updates. Do not run cleanup during validation.
- **SDIO**: application package only; the multi-GB driver packs are separate downloads and are needed for true offline driver installation.
- **Emsisoft Emergency Kit**: self-extracting archive extracted to `/Apps/EmsisoftEmergencyKit`; first launch shows the EULA (`Start Scanner.exe`), then the scanner. Writes `a2settings.ini` in its folder. Free for personal use; definitions included at download time.
- **AdwCleaner**: single portable exe; standalone adware scanner.
- **Windows Repair Toolbox**: portable launcher; its tools are downloaded on demand from the internet. For offline use, use its built-in "download all tools" preparation while online before taking the drive offline.

## Host Pre-check Results (2026-12-25 and 2026-12-26)

**Limitation:** Windows Sandbox is not available (`Containers-DisposableClientVM` disabled) and Hyper-V management requires elevation, so this run is a **host pre-check**; it was later supplemented by the clean offline VM verification below.

Method: verified packages were installed into a short test path (`C:\ec-apps` on 2026-12-25, `C:\ec-apps2` on 2026-12-26) with `Update-SurvivalOnAStickPortableTools.ps1 -Apply`, launched from that folder, checked for process/window, then stopped. `%APPDATA%`/`%LOCALAPPDATA%` top-level folders were compared before/after; targeted `HKCU:\Software` keys were inspected (full registry export diff was noisy because other host software writes continuously).

| App | CLI/version check | GUI launch | Observed host traces |
|---|---|---|---|
| 7-Zip Portable | `7z.exe`: 7-Zip 26.06 (x86) | `7-Zip` window | `%TEMP%\7-ZipPortableTemp*` while running; PortableApps registry backup under `HKCU\Software\PortableApps.com\Keys` |
| calibre Portable | `calibre-debug.exe --version`: calibre 9.21 | `calibre Welcome wizard` window | `%TEMP%\calibre-*` while running; library/settings created inside its own folder |
| Thorium Reader | GUI only | `Thorium` window | **with** `--user-data-dir` no AppData dir; **without** it created `%APPDATA%\EDRLab.ThoriumReader`; registers `HKCU\Software\Classes\thorium` and `com.thoriumreader*` on launch |
| SumatraPDF | n/a (GUI) | process started | none observed |
| LibreOffice Portable | `soffice.com --version`: LibreOffice 26.2.4.2 | launcher window | none observed |
| KeePassXC | `KeePassXC.exe --version`: 2.8.0; `keepassxc-cli --version`: 2.8.0 | `KeePassXC` window (launcher process exits; app process stays) | none observed |
| VLC | `vlc.exe --version` stayed open (no CLI exit) | `VLC media player` window | none observed |
| PuTTY | `plink.exe -V`: Release 0.85 | `PuTTY Configuration` window | none observed |
| WinSCP Portable | `WinSCP.com /help`: 6.7.2 (Build 17955) | `Documents – WinSCP` window | none observed |
| Sysinternals Suite | n/a | `Process Explorer` window | writes settings under `HKCU\Software\Sysinternals\Process Explorer` |

### Expanded-set host pre-check (2026-12-26)

| App | CLI/version check | GUI launch | Observed host traces |
|---|---|---|---|
| TestDisk & PhotoRec | `VERSION.txt`: 7.2; `testdisk_win.exe`, `photorec_win.exe`, `qphotorec_win.exe`, `fidentify_win.exe` present | not launched interactively (rescue/CLI tool) | none observed |
| CrystalDiskInfo | executable `DiskInfo64.exe` | `CrystalDiskInfo 9.9.6 x64` window | `DiskInfo.ini` written in app folder; no AppData dirs observed |
| HxD Portable | `HxDPortable.exe` (PortableApps) | `HxD` window | `Data` folder in app folder; no AppData dirs observed |
| Rufus | `rufus-4.16.exe` (4.16) | `Rufus update policy` window (first-run dialog) | no AppData dirs observed; did not write a drive |
| Notepad++ | `notepad++.exe` | `new 1 - Notepad++` window | `%APPDATA%\Notepad++` present (may pre-exist; verify in VM) |
| HWiNFO | `HWiNFO64.exe` | `HWiNFO® 64` window | `HKCU\Software\HWiNFO64` written; no new AppData dirs observed |
| Everything | `everything.exe` 1.4.1.1032 | plain launch collided with host `C:\Program Files\Everything`; `-instance SurvivalOnAStick-Test` opened `Everything (SurvivalOnAStick-Test)` | with `-instance ... -config ...`: `Everything.ini` and `Everything-SurvivalOnAStick.db` created in app folder; host has pre-existing Everything AppData |
| Wireshark Portable | `WiresharkPortable64.exe` | `The Wireshark Network Analyzer` window | no AppData dirs observed; **no Npcap/WinPcap files in package** |
| OCCT | `OCCT18.0.3.exe` (publisher checksum matched) | `OCCT - Stability Testing since 2003` (OCCTGUI) | no new AppData dirs observed |
| WizTree | `WizTree64.exe` | `[C:] - WizTree` window | `WizTree3.ini` written in app folder; no AppData dirs observed |
| System Informer | `amd64\SystemInformer.exe` 4.0.26241.138 | process started; window title blank at 5 s | no AppData dirs observed; verify elevated in VM |
| BlueScreenView | `BlueScreenView.exe` | `BlueScreenView - C:\WINDOWS\Minidump` window | none observed |
| DDU | `Display Driver Uninstaller.exe` 18.1.6.4 | `Display Driver Uninstaller (DDU)` window; spawned `androiddump` child | no AppData dirs observed; .NET 4.8 required; no cleanup run |
| SDIO | `SDIO_x64_R898.exe` (v2.0.10) | `Snappy Driver Installer Origin v2.0.10` window | no AppData dirs observed; driver packs not bundled |
| Emsisoft Emergency Kit | `Start Scanner.exe` / `a2emergencykit.exe` (2025.7.0.12683) | `End-user license agreement` dialog | `a2settings.ini` in app folder; no AppData dirs observed; EULA must be accepted before scanning |
| AdwCleaner | `adwcleaner.exe` 8.8.2.649 | `Malwarebytes AdwCleaner 8.8.2` window | no AppData dirs observed |
| Windows Repair Toolbox | `Windows_Repair_Toolbox.exe` 3.0.4.9 | `Windows Repair Toolbox (Free Edition)` window | no AppData dirs observed; tools download on demand |
| Thorium wrapper | `ThoriumPortable.cmd` | `Thorium` window | `portable-data` created in app folder; no new AppData dirs observed |

Notes:

- PortableApps launchers (`7-ZipPortable.exe`, `WinSCPPortable.exe`, `LibreOfficePortable.exe`, `HxDPortable.exe`, `WiresharkPortable64.exe`) record host-key backups/state under `HKCU\Software\PortableApps.com\Keys`; this is expected launcher behaviour, not an error.
- Thorium needs the wrapper/flag to keep its data on the drive: `ThoriumPortable.cmd` runs `Thorium.exe --user-data-dir="%~dp0portable-data"`. Without it, Electron user data goes to `%APPDATA%\EDRLab.ThoriumReader`.
- Sysinternals Process Explorer stores UI settings in `HKCU\Software\Sysinternals\Process Explorer`.
- HWiNFO writes `HKCU\Software\HWiNFO64`; this is documented as a host trace.
- Everything needs its wrapper (`-instance SurvivalOnAStick -config ...`) to avoid attaching to a host-installed Everything; the host used for testing already had Everything installed in `C:\Program Files\Everything`.
- DDU requires .NET Framework 4.8; Emsisoft must be run once to accept its EULA; Windows Repair Toolbox downloads tools on demand and is not self-contained offline; SDIO needs separate driver packs; Wireshark needs Npcap for live capture.
- Launching the Wireshark GUI left several `extcap` helpers (`ciscodump`, `etwdump`, `udpdump`, `randpktdump`, `wifidump`) running after the main window was closed; they held files open and caused the re-apply extraction to fail until killed. Close Wireshark cleanly and verify no helpers remain before updating the drive.
- `%TEMP%` folders from 7-Zip Portable and calibre were left behind only because the test killed the apps rather than closing them; confirm cleanup with normal exit in the VM pass.
- These traces should be cleaned on exit or accepted/documented. **VM confirmation is still required before Stage 8.**

## Offline VM Verification (2026-12-26)

Isolated offline confirmation was completed in a clean Hyper-V VM:

- **Guest:** Windows 11 Pro 24H2 (fresh install from `Win11_24H2_English_x64.iso`, index 6), generation 2, Secure Boot off, 4 vCPU, 4 GB RAM (dynamic 2–6 GB).
- **Network:** no virtual network adapter; guest reported `NetworkAdapters=[]` and `DefaultRoutes=[]`.
- **Apps volume:** separate 12 GB exFAT VHDX labelled `Survival on a Stick`, attached as the VM's second disk; all 27 `/Apps` items installed on the host with `Update-SurvivalOnAStickPortableTools.ps1 -Apply` before attaching.
- **Account:** fresh local admin `ecadmin`; UAC disabled (`EnableLUA=0`) for unattended testing, so all launches ran elevated.
- **Method:** guest script launched every app's manifest entry point (`targetFolder` + `launch`/`launchWrapper`) from `D:\Apps`, waited 5 s, recorded running processes/window titles, measured new `%APPDATA%`/`%LOCALAPPDATA%` folders and `HKCU\Software` top-level keys against the clean baseline, then stopped the app tree.

### Result: 27 / 27 launched offline on exFAT

| App | Offline launch result |
|---|---|
| calibre Portable | process `calibre` alive; no AppData/HKCU change |
| Thorium Reader | slow start: not visible at 5 s, `Thorium` process alive in the following check; no AppData change; `portable-data` not created within the 5 s window |
| SumatraPDF | process alive (alongside late-starting Thorium); no AppData/HKCU change |
| LibreOffice Portable | `LibreOfficePortable` launcher window; no AppData/HKCU change |
| KeePassXC | `KeePassXC` alive; no AppData/HKCU change |
| 7-Zip Portable | `7zFM`/`7-ZipPortable` with `7-Zip` window; `HKCU\Software\7-zip` |
| VLC | `vlc` alive; no AppData/HKCU change |
| PuTTY | `PuTTY Configuration` window; no AppData/HKCU change |
| WinSCP Portable | `Documents – WinSCP` window; no AppData/HKCU change |
| Sysinternals Suite | `procexp64` — `Process Explorer License Agreement` dialog first; no AppData/HKCU change |
| TestDisk & PhotoRec | `testdisk_win` alive; no AppData/HKCU change |
| CrystalDiskInfo | `CrystalDiskInfo 9.9.6 x64` window; no AppData/HKCU change |
| HxD Portable | `HxD64`/`HxDPortable` with `HxD` window; no AppData/HKCU change |
| Rufus | `Rufus update policy` window; `HKCU\Software\Akeo Consulting` |
| Notepad++ | `new 1 - Notepad++ [Administrator]` window; no AppData/HKCU change |
| HWiNFO | `HWiNFO® 64` window; `HKCU\Software\HWiNFO64` |
| Everything | `Everything (Survival on a Stick)` window via wrapper instance; `Everything.ini` not present at 5 s; no AppData/HKCU change |
| Wireshark Portable | `The Wireshark Network Analyzer` window; no AppData/HKCU change |
| OCCT | `OCCT18.0.3` alive; no AppData/HKCU change |
| WizTree | `[C:] - WizTree` window; no AppData/HKCU change |
| System Informer | `SystemInformer` alive; no AppData/HKCU change |
| BlueScreenView | `BlueScreenView - C:\Windows\minidump` window; no AppData/HKCU change |
| DDU | `Display Driver Uninstaller (DDU)` window; no AppData/HKCU change |
| SDIO | `Snappy Driver Installer Origin v2.0.10` window; no AppData/HKCU change (Windows created `%LOCALAPPDATA%\PeerDistRepub` during the run — Delivery Optimization, not SDIO) |
| Emsisoft Emergency Kit | `a2emergencykit` alive (EULA/scanner start); no AppData/HKCU change |
| AdwCleaner | `adwcleaner` window; no AppData/HKCU change |
| Windows Repair Toolbox | `Windows_Repair_Toolbox` — `End user licence agreement` dialog first; no AppData/HKCU change |

Notes from this run:

- All launches were elevated (UAC off in the test guest), so first-run UAC prompts were not exercised; behavior under standard-user UAC is not yet measured.
- Only launch/cleanliness was tested; no scans, driver cleanup, disk writes, or stress tests were run.
- Thorium's late start means its `--user-data-dir` behavior (`ThoriumPortable.cmd`) still needs a longer-window check; `portable-data` had not appeared at 5 s.
- Everything's wrapper opened the `Everything (Survival on a Stick)` instance; the config file had not been written at 5 s.
- PortableApps launchers' `HKCU\Software\PortableApps.com` backup state was not present in this run's HKCU diff (the launchers may not have shut down cleanly in 700 ms).

## Shortlist Additions Pinned (2026-12-26)

The operator selected the recommended recovery/triage set plus extra diagnostics and malware tools. All are pinned above: TestDisk & PhotoRec, CrystalDiskInfo, HxD, Rufus, Notepad++, HWiNFO, Everything, Wireshark Portable, OCCT, WizTree, System Informer, NirSoft BlueScreenView, DDU, SDIO, Emsisoft Emergency Kit, AdwCleaner, and Windows Repair Toolbox. The previously pinned Sysinternals Suite already covers Process Explorer/Autoruns, so no duplicate entry was added.

Freeware distribution terms are recorded per item in [THIRD_PARTY.md](../THIRD_PARTY.md); none of these binaries are committed to the repository.

## Pending Decisions / Next Steps

1. Follow-up in the offline VM with a longer observation window: Thorium `portable-data`, Everything `Everything.ini`/DB creation, clean shutdown traces, `%TEMP%` cleanup for 7-Zip/calibre, and behavior under normal UAC prompts (test guest had UAC off).
2. Exercise functional paths separately in a disposable VM: Emsisoft EULA acceptance and scan, Windows Repair Toolbox tool downloads, DDU/SDIO dry behaviour, WizTree/System Informer/Rufus elevated dialogs, HWiNFO sensors.
3. Decide Wireshark/Npcap handling: document read-only capture-file use on hosts without Npcap, or add a separate Npcap install note.
4. Decide whether to pre-download Windows Repair Toolbox's tools and SDIO's driver packs while online for true offline use (large, separate downloads; verify size and licenses).
5. Pin the remaining non-app payload (SystemRescue ISO, runtime checksums, Kiwix zip, medicine ZIM, GGUF model choices, ESP32 tools).
