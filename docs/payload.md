# Stage 6 — Offline Payload Manifest

Status: **machine-readable manifest and download/copy tooling ready — payload downloads pending** (the 1 TB target SSD is on order; the 119 GB Wikipedia ZIM and ISOs are not downloaded yet).

The authoritative list is [scripts/EmergenC.PayloadManifest.json](../scripts/EmergenC.PayloadManifest.json). This page is the human summary.

## Tooling (works before the drive arrives)

| Script | Purpose |
|---|---|
| `scripts/EmergenC.PayloadManifest.json` | Approved payload list: folder, file name, version, URL, sha256, license, status |
| `scripts/Get-EmergenCPayload.ps1` | Plan (default) or `-Download`: fetch pinned items to local gitignored `payload/staging/`, verify SHA-256, write `download-report.json` |
| `scripts/Install-EmergenCPayload.ps1` | Plan (default) or `-Apply`: copy staged items to a validated Ventoy exFAT USB target, verifying hashes |
| `scripts/Update-EmergenCPortableTools.ps1` | Plan (default) or `-Destination <X> -Apply`: pin/verify `/Apps` tools, cache downloads, write `tools-manifest.json`; optional `-AllowWinget` fallback |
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
| `/Apps` | Calibre, Thorium Reader, SumatraPDF, LibreOffice, KeePassXC, 7-Zip, VLC | pending | upstream releases (wingetId recorded as cache fallback only) | ~1–2 GB | GPL-3.0 / BSD-3-Clause / MPL-2.0 / verify | pending-pin |
| `/Apps` | PuTTY, WinSCP, Sysinternals (Procexp/Autoruns) | pending | upstream | ~50 MB | MIT / GPL-3.0 / Sysinternals EULA | pending-pin |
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
| Apps/utilities (readers, 7-Zip, VLC, PuTTY, WinSCP, Sysinternals) | ~1–2 GB |
| VeraCrypt + ESP32 kit | ~2–3 GB |
| **Estimated used** | **~150–175 GB** |
| Headroom 15–20% (~140–186 GiB) | ~140–186 GiB |
| Remaining for documents/vault + growth | ~570–640 GiB |

## Validation So Far

On 2026-12-24 the staged, checksum-verified Ventoy 1.1.19 zip was copied to the 32 GB trial drive with `Install-EmergenCPayload.ps1 -DriveLetter D -Apply`; `New-EmergenCManifest.ps1 -Root D:\` regenerated the manifest (2 entries); `Test-EmergenCWriteVerification.ps1 -DriveLetter D` returned **Pass** (14 checks, 0 failed).

## Stage Gate

Operator approves content list, licenses, and total size before downloading the large items and before Stage 8 writes.
