# Portable Apps — Inventory, Sourcing, and Smoke Tests

Status: **existing `/Apps` items pinned and host pre-checked (2026-12-25); proposed additions await operator selection; VM/Sandbox offline confirmation pending.**

Related: [payload.md](payload.md) · [../THIRD_PARTY.md](../THIRD_PARTY.md) · [../scripts/EmergenC.PayloadManifest.json](../scripts/EmergenC.PayloadManifest.json)

## Sourcing Policy

**Upstream-first.** Use the publisher's own portable/zip build with a published or verified SHA-256.
Use PortableApps.com `.paf.exe` packages only where upstream has no clean portable build.

PortableApps.com assessment (checked 2026-12-25):

- Still actively maintained: Platform 30.6.2, releases dated 2026-12-23/24, 500+ real portable apps, open source, SHA-256 published on download pages.
- Caveats: `.paf.exe` is an NSIS repackage (extra trust hop, versions can lag upstream — its own outdated list showed calibre 9.21 upstream vs 9.13 portable); launchers can leave `HKCU\Software\PortableApps.com\Keys` registry backups; the app store/updater needs internet.
- Modern alternatives: upstream portable builds with checksums (best); `winget download` for acquisition (not itself portable); Portapps (small wrapper catalog); NirLauncher / Sysinternals Suite. Scoop/Chocolatey are unsuitable for an exFAT drive (shims, symlinks, host state). Other launchers (LiberKey, SyMenu, PStart, ASuite, WinPenPack) are less maintained and add nothing over PortableApps.

## Pinned `/Apps` Inventory

All ten existing items are pinned in the manifest and install to `/Apps/<targetFolder>/`.

| id | App | Version | Source | Install type | Download | Installed | License | Checksum provenance | Launch |
|---|---|---|---:|---:|---:|---|---|---|---|
| `calibre-windows` | calibre Portable | 9.21.0 | upstream (kovidgoyal/calibre) | `calibre-portable` | 253 MB | 939 MB | GPL-3.0 | computed at pin | `calibre-portable.exe` |
| `thorium-reader-windows` | Thorium Reader | 3.5.1 | upstream (EDRLab/thorium-reader) | `nested7z` | 118 MB | 393 MB | BSD-3-Clause | computed at pin | `Thorium.exe` |
| `sumatrapdf-windows` | SumatraPDF | 3.6.1 | upstream (sumatrapdfreader.org) | `copy` | 20 MB | 19 MB | GPL-3.0 | computed at pin | `SumatraPDF-3.6.1-64.exe` |
| `libreoffice-windows` | LibreOffice Portable | 26.2.4 | PortableApps.com (hosted by Document Foundation) | `paf` | 213 MB | 884 MB | MPL-2.0 | publisher (PortableApps SHA-256) | `LibreOfficePortable.exe` |
| `keepassxc-windows` | KeePassXC | 2.8.0 | upstream (keepassxreboot/keepassxc) | `zip` | 67 MB | 137 MB | GPL-2.0/3.0 | publisher (`.DIGEST`) | `KeePassXC.exe` |
| `sevenzip-windows` | 7-Zip Portable | 26.06 | PortableApps.com | `paf` | 4 MB | 14 MB | LGPL-2.1+ (unRAR restriction) | publisher (PortableApps SHA-256) | `7-ZipPortable.exe` |
| `vlc-windows` | VLC | 3.0.24 | upstream (videolan.org) | `zip` | 83 MB | 188 MB | GPL-2.0-or-later | publisher (`.sha256`) | `vlc.exe` |
| `putty-windows` | PuTTY | 0.85 | upstream (chiark) | `zip` | 4 MB | 7 MB | MIT | computed at pin | `PUTTY.EXE` |
| `winscp-windows` | WinSCP Portable | 6.7.2 | PortableApps.com | `paf` | 9 MB | 86 MB | GPL-3.0 | publisher (PortableApps SHA-256) | `WinSCPPortable.exe` |
| `sysinternals-suite` | Sysinternals Suite | 2026-12-15 | upstream (download.sysinternals.com) | `zip` | 360 MB | 450 MB | Microsoft Sysinternals EULA | computed at pin | `procexp64.exe` |

Total: ~1.2 GB download, ~3.1 GB installed. Full SHA-256 values live in the manifest.

### Per-item notes

- **calibre Portable**: the installer appends `Calibre Portable` to the argument and requires the final path to be **under 59 characters**. `/Apps` on a drive root (`E:\Apps`) is fine; the tooling enforces the check. It creates `Calibre Library` and `Calibre Settings` inside its own folder.
- **Thorium Reader**: extracted from the NSIS payload `$PLUGINSDIR/app-64.7z`. Not a true portable build: see smoke-test findings.
- **SumatraPDF**: single portable `.exe`; publisher states no registry writes.
- **LibreOffice Portable**: publisher-hosted PortableApps package; includes `LibreOfficePortable.exe` plus per-module launchers.
- **KeePassXC**: official x64 zip contains the `.portable` marker; configuration stays in the app folder.
- **7-Zip Portable / WinSCP Portable / LibreOffice Portable**: PortableApps `.paf.exe` extracted with 7-Zip, excluding `$PLUGINSDIR`; their launchers use PortableApps registry backup behaviour.
- **VLC**: official win64 zip (`vlc-3.0.24/`), stripped to the app folder.
- **PuTTY**: official `putty.zip` (flat files: `PUTTY.EXE`, `PLINK.EXE`, etc.).
- **Sysinternals Suite**: official suite zip; 360 MB, flat set of tools.

## Host Pre-check Results (2026-12-25)

**Limitation:** Windows Sandbox is not available (`Containers-DisposableClientVM` disabled) and Hyper-V management requires elevation, so this run is a **host pre-check**, not the isolated offline VM test from the plan. Before Stage 8, repeat in an offline VM/snapshot.

Method: verified packages were installed into a short test path (`C:\ec-apps`) with `Update-EmergenCPortableTools.ps1 -Apply`, launched from that folder, checked for process/window, then stopped. `%APPDATA%`/`%LOCALAPPDATA%` top-level folders were compared before/after; targeted `HKCU:\Software` keys were inspected (full registry export diff was noisy because other host software writes continuously).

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

Notes:

- PortableApps launchers (`7-ZipPortable.exe`, `WinSCPPortable.exe`, `LibreOfficePortable.exe`) record host-key backups under `HKCU\Software\PortableApps.com\Keys`; this is expected launcher behaviour, not an error.
- Thorium needs a wrapper or documented flag to keep its data on the drive: `Thorium.exe --user-data-dir=<folder>\portable-data`. Without it, Electron user data goes to `%APPDATA%\EDRLab.ThoriumReader`.
- Sysinternals Process Explorer stores UI settings in `HKCU\Software\Sysinternals\Process Explorer`.
- `%TEMP%` folders from 7-Zip Portable and calibre were left behind only because the test killed the apps rather than closing them; confirm cleanup with normal exit in the VM pass.
- These traces should be cleaned on exit or accepted/documented. **VM confirmation is still required before Stage 8.**

## Proposed `/Apps` Shortlist (awaiting operator approval — not pinned)

| Candidate | Category | Expected source | Expected license | Approx size | Recommendation |
|---|---|---|---:|---:|---|
| TestDisk & PhotoRec | Partition repair / file recovery | upstream CGSecurity zip | GPL-2.0 | ~15 MB | Recommended |
| CrystalDiskInfo | Disk/SMART health | upstream portable zip | Freeware | ~10 MB | Recommended |
| HxD | Hex editor | upstream portable zip | Freeware | ~2 MB | Recommended (or Frhed if strict open source is preferred; Frhed is GPL) |
| Rufus | Bootable USB creation | upstream portable exe | GPL-3.0 | ~2 MB | Recommended |
| Notepad++ | Text/script editing | upstream zip or PortableApps | GPL-3.0 | ~5 MB | Optional |
| HWiNFO | Hardware diagnostics | upstream portable zip | Freeware | ~10 MB | Optional |
| Everything | Fast file search | upstream portable zip | Freeware | ~2 MB | Optional — verify index/config stays on the drive |
| Wireshark Portable | Network diagnostics | PortableApps package | GPL-2.0 | ~50–100 MB | Optional — only if Npcap does not require an admin install; otherwise skip |

Sizes are approximate until pinned. Freeware distribution terms must be recorded per item; none of these should be committed to the repository.

## Pending Decisions / Next Steps

1. Operator selects additions from the shortlist above.
2. Thorium Reader: choose a launcher wrapper (`--user-data-dir` to keep data on the drive) or accept `%APPDATA%` writes; the shortlist evaluation should decide.
3. Run the isolated offline VM/Sandbox pass (network disabled) to confirm launch, basic function, and host cleanliness; needs elevation to enable Windows Sandbox or Hyper-V access.
4. Confirm `%TEMP%` cleanup on normal exit for 7-Zip Portable and calibre.
5. Pin the remaining non-app payload (SystemRescue ISO, runtime checksums, Kiwix zip, medicine ZIM, GGUF model choices, ESP32 tools).
