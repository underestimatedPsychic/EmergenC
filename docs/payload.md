# Stage 6 — Offline Payload Manifest

Status: **`/Apps` portable set pinned, verified, and host smoke-tested (2026-12-25); remaining payload (ISOs, ZIMs, models, ESP32) pending** (the 1 TB target SSD is on order; the 119 GB Wikipedia ZIM and full ISOs are not downloaded yet). See [portable-apps.md](portable-apps.md).

The authoritative list is [scripts/EmergenC.PayloadManifest.json](../scripts/EmergenC.PayloadManifest.json). This page is the human summary.

## Tooling (works before the drive arrives)

| Script | Purpose |
|---|---|
| `scripts/EmergenC.PayloadManifest.json` | Approved payload list: folder, file name, version, URL, sha256, license, status |
| `scripts/Get-EmergenCPayload.ps1` | Plan (default) or `-Download`: fetch pinned items to local gitignored `payload/staging/`, verify SHA-256, write `download-report.json` |
| `scripts/Install-EmergenCPayload.ps1` | Plan (default) or `-Apply`: copy staged items to a validated Ventoy exFAT USB target, verifying hashes |
| `scripts/Update-EmergenCPortableTools.ps1` | Plan (default) or `-Destination <X> -Apply`: verify `/Apps` assets, install per `installType` (`copy`, `zip`, `7z`, `paf`, `nested7z`, `calibre-portable`), write `tools-manifest.json`; optional `-AllowWinget` fallback; `paf`/`7z`/`nested7z` extraction needs `7z.exe` |
| `scripts/New-EmergenCManifest.ps1` | Regenerate `MANIFEST.sha256` at the drive root |
| `scripts/Copy-EmergenCDocuments.ps1` | Plan (default) or `-Apply`: copy personal documents into the mounted vault, verify hashes, write `DOCUMENTS-MANIFEST.sha256` |
| `scripts/Test-EmergenCWriteVerification.ps1` | Verify layout, folders, and `MANIFEST.sha256` after a build |

Typical sequence:

```powershell
.\scripts\Get-EmergenCPayload.ps1                          # plan only
.\scripts\Get-EmergenCPayload.ps1 -Download                # fetch pinned items (or -ItemId ...)
.\scripts\Install-EmergenCPayload.ps1 -DriveLetter E       # dry run
.\scripts\Install-EmergenCPayload.ps1 -DriveLetter E -Apply
.\scripts\New-EmergenCManifest.ps1 -Root E:\
.\scripts\Test-EmergenCWriteVerification.ps1 -DriveLetter E
```

Manifest status values: `pinned` (URL + sha256), `pinned-no-checksum` (URL known, publisher checksum not recorded yet), `pending-pin` (source/version unresolved), `pending-selection` (model choice pending), `operator-supplied` (never downloaded).

## Payload Register

Sources/versions checked 2026-12-23/24. Re-check at download and record checksum + license.

| Folder | Component | Pin | Source | Size | License | Status |
|---|---|---|---:|---|---:|---|
| `/Recovery/Ventoy` | Ventoy Windows | 1.1.19 | github.com/ventoy/ventoy/releases | ~20 MB | GPL-3.0 | **pinned** — sha256 `08c5b2ff…685b00` |
| `/Recovery/VeraCrypt` | VeraCrypt Portable | 1.26.31 | github.com/veracrypt/VeraCrypt/releases | ~35 MB | verify at download | **pinned** — sha256 `05712c10…4252b` |
| `/ISO` | Linux Mint XFCE ISO | 22.3 "Zena" amd64 | pub.linuxmint.io (mirrors.kernel.org checksum) | ~2.8 GB | verify at download | **pinned** — sha256 `45a835b5…7df776` |
| `/ISO` | Windows repair/install ISO | operator-supplied | Microsoft official | ~5–7 GB | Proprietary | operator-supplied — **never** downloaded |
| `/ISO` | SystemRescue ISO | latest at download | systemrescue.com | ~800 MB | verify at download | pending-pin |
| `/AI` | Unsloth Studio (Windows x64) | v0.1.940-beta | github.com/unslothai/unsloth/releases | verify | Apache-2.0 (verify installer) | pinned-no-checksum |
| `/AI/llama.cpp` | llama.cpp Windows: CPU, Vulkan, CUDA 12.4, cudart | b13691 | github.com/ggml-org/llama.cpp/releases | ~100–300 MB | MIT | pinned-no-checksum (4 files) |
| `/AI/models` | CPU-safe GGUF model(s) | ≤4B class | model publisher | ~2–3 GB | per-model | pending-selection |
| `/AI/models` | GPU-oriented GGUF model(s) | ~12–14B class | model publisher | ~8–10 GB | per-model | pending-selection |
| `/Kiwix` | Kiwix Desktop Windows zip | 2.5.1 | download.kiwix.org/release/kiwix-desktop/ | 150 MB | GPL-3.0 | pinned-no-checksum (publisher md5) |
| `/Kiwix` | Wikipedia (with images) | `wikipedia_en_all_maxi_2026-08.zim` | download.kiwix.org/zim/wikipedia/ | **119 G** | Wikimedia CC BY-SA 4.0 / GFDL | pinned-no-checksum (`.sha256` sibling) |
| `/Kiwix` | Medicine (WikiMed) | `zimgit-medicine_en_2024-08.zim` | download.kiwix.org/zim/other/ | 67 M | verify at download | pinned-no-checksum |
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
| `/ESP32` | `esptool`, MicroPython firmware, Arduino/PlatformIO offline packages, drivers | pending | upstream | ~1–2 GB | per-project — verify | pending-pin |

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
| Apps/utilities (readers, 7-Zip, VLC, PuTTY, WinSCP, Sysinternals) | ~1.2 GB download / ~3.1 GB installed |
| VeraCrypt + ESP32 kit | ~2–3 GB |
| **Estimated used** | **~152–177 GB** |
| Headroom 15–20% (~140–186 GiB) | ~140–186 GiB |
| Remaining for documents/vault + growth | ~568–638 GiB |

## Validation So Far

On 2026-12-24 the staged, checksum-verified Ventoy 1.1.19 zip was copied to the 32 GB trial drive with `Install-EmergenCPayload.ps1 -DriveLetter D -Apply`; `New-EmergenCManifest.ps1 -Root D:\` regenerated the manifest (2 entries); `Test-EmergenCWriteVerification.ps1 -DriveLetter D` returned **Pass** (14 checks, 0 failed).

On 2026-12-25 all ten `/Apps` items were downloaded to gitignored `payload/cache`, SHA-256 verified, installed into a test folder with `Update-EmergenCPortableTools.ps1 -Apply`, and smoke-tested on the host (CLI version checks and GUI launch). See [portable-apps.md](portable-apps.md) for results and observed traces. Windows Sandbox/Hyper-V was unavailable without elevation, so isolated offline VM confirmation remains pending before Stage 8. Pester payload-tool tests: 17 passed.

## Stage Gate

Operator approves content list, licenses, and total size before downloading the large items and before Stage 8 writes.
