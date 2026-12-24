# Stage 6 — Offline Payload Manifest

Status: **manifest prepared — actual downloads pending** (the 1 TB target SSD is not yet purchased; large payloads such as the 119 GB Wikipedia ZIM and ISOs are not downloaded to the workstation). Stage 6 execution = download these items into the local gitignored `payload/` staging folder, verify checksums, record the checksum + license per row, then copy to the target in Stage 8.

Sources/versions checked 2026-12-23 against upstream release APIs. Re-check and pin exact versions at download time.

## Payload Register

| Folder | Component | Pin (2026-12-23) | Source | Expected size | License | Commit to repo? | Status |
|---|---|---|---:|---:|---|---|---|
| `/ISO` | Ventoy Windows | **1.1.19** (`ventoy-1.1.19-windows.zip`) | github.com/ventoy/ventoy/releases | ~20 MB | GPL-3.0 | No — payload only | pending |
| `/ISO` | Linux Mint XFCE ISO | 22.3 "Zena" XFCE amd64 | linuxmint.com (verify sha256sum.txt + GPG) | ~3 GB | verify at download | No | pending |
| `/ISO` | SystemRescue ISO | latest at download | systemrescue.com (verify sha256) | ~800 MB | verify at download | No | pending |
| `/ISO` | Windows repair/install ISO | operator-supplied | Microsoft official | ~5–7 GB | Proprietary | **Never** | operator-supplied |
| (bundled) | Secure Boot enrollment (`MokManager.efi`) | bundled inside Ventoy `VTOYEFI` image | Ventoy release | bundled | GPL-3.0 | No | n/a — no standalone file in the 1.1.19 Windows package |
| `/Recovery` | VeraCrypt Portable (Windows) | **1.26.31** (`VeraCrypt.Portable.1.26.31.exe`) | github.com/veracrypt/VeraCrypt/releases | ~35 MB | verify at download | No | pending |
| `/Recovery` | VeraCrypt Setup x64 (optional) | 1.26.31 | same | ~40 MB | verify at download | No | pending |
| `/AI` | Unsloth Studio (Windows x64) | **v0.1.940-beta** (`Unsloth-Desktop-Windows-x64.exe`) | github.com/unslothai/unsloth/releases | verify at download | Apache-2.0 (repo) — verify installer | No | pending |
| `/AI` | llama.cpp Windows binaries | latest release at download | github.com/ggml-org/llama.cpp/releases | ~100–300 MB | MIT | No | pending |
| `/AI/models` | CPU-safe GGUF model(s) | choose at download (≤4B class) | model publisher | ~2–3 GB | per-model — verify | Only if license allows | pending |
| `/AI/models` | GPU-oriented GGUF model(s) | choose at download (~12–14B class) | model publisher | ~8–10 GB | per-model — verify | Only if license allows | pending |
| `/Kiwix` | Kiwix Desktop | **2.5.1** | github.com/kiwix/kiwix-desktop/releases | ~100 MB | GPL-3.0 | No | pending |
| `/Kiwix` | Wikipedia (with images) | `wikipedia_en_all_maxi_2026-08.zim` | download.kiwix.org/zim/wikipedia/ | **119 G** | Wikimedia CC BY-SA 4.0 / GFDL | No | pending |
| `/Kiwix` | Medicine (WikiMed) | `zimgit-medicine_en_2024-08.zim` | download.kiwix.org/zim/other/ | 67 M | verify at download | No | pending |
| `/Kiwix` | Wiktionary / Wikivoyage / Wikibooks / Stack Exchange / Gutenberg | from Kiwix library index | download.kiwix.org/zim/ | varies | per-ZIM; preserve notices | No | pending |
| `/Readers` | Calibre | latest stable | calibre-ebook.com / github.com/kovidgoyal/calibre | ~200 MB | GPL-3.0 | No | pending |
| `/Readers` | Thorium Reader | latest stable | github.com/edrlab/thorium-reader | ~100 MB | BSD-3-Clause | No | pending |
| `/Readers` | SumatraPDF | latest stable | sumatrapdfreader.org | ~15 MB | GPL-3.0 | No | pending |
| `/Readers` | LibreOffice | latest stable | libreoffice.org | ~350 MB | MPL-2.0 (verify) | No | pending |
| `/Readers` | KeePassXC (optional) | latest stable | keepassxc.org | ~50 MB | verify at download | No | pending |
| `/Readers` | 7-Zip | latest stable | 7-zip.org | ~2 MB | verify at download | No | pending |
| `/Readers` | VLC | latest stable | videolan.org | ~60 MB | GPL-2.0+ | No | pending |
| `/ESP32` | `esptool`, MicroPython firmware, Arduino/PlatformIO offline packages | latest at download | upstream projects | ~1–2 GB | per-project — verify | No | pending |
| `/ESP32` | Drivers (CP210x, CH340) | vendor releases | vendor sites | <50 MB | vendor terms — verify | No | pending |

Fallback ZIMs if layout must shrink: `wikipedia_en_all_nopic_2026-06.zim` (49 G) or `wikipedia_en_all_mini_2026-09.zim` (13 G).

## Verified Checksum at Time of Manifest

Ventoy 1.1.19 release `sha256.txt` (fetched from the upstream release):

```
08c5b2ffabcb81da89eb24fc3607842cb58ada3ee67579f16682208aef685b00  ventoy-1.1.19-windows.zip
7eaa775fc5ecaef75ee81b5f0e98c976560db8e1d4032190ea8d70144da1e4a9  ventoy-1.1.19-linux.tar.gz
3ef9d79c62c266f1eaadcd992b7c60fd77f2ec317e47a1fe1ad5359eb8685cc3  ventoy-1.1.19-livecd.iso
```

All other checksums are to be captured at download time.

## Size Budget vs 1 TB (931 GiB)

| Bucket | Approx. |
|---|---:|
| Wikipedia with images | 119 G |
| ISOs (Mint + SystemRescue + Windows) | ~9–11 GB |
| AI runtime + models | ~12–20 GB |
| Kiwix app + other ZIMs | ~5–20 GB |
| Readers/utilities | ~1–2 GB |
| VeraCrypt + ESP32 kit | ~2–3 GB |
| Recovery docs/attribution | <1 GB |
| **Estimated used** | **~150–175 GB** |
| Headroom 15–20% (~140–186 GiB) | ~140–186 GiB |
| Remaining space for documents/vault + growth | ~570–640 GiB |

Comfortably within the single exFAT volume (~745–791 GiB after headroom).

## Download Procedure (when media exists)

1. Create local gitignored `payload/` staging folder.
2. Download each approved item from the official source; prefer verified HTTPS + publisher checksum/signature.
3. Verify: Ventoy `sha256.txt`; Linux Mint `sha256sum.txt` + GPG; SystemRescue sha256; VeraCrypt `veracrypt-1.26.31-sha256sum.txt`; others per publisher.
4. Record the actual version, checksum, and license in this file and in [THIRD_PARTY.md](../THIRD_PARTY.md).
5. Generate the drive manifest after copying (`MANIFEST.sha256` at volume root), covering `/ISO`, `/AI`, `/Kiwix`, `/Readers`, `/Recovery`, `/ESP32` static files.
6. Never download/copy proprietary Windows media or restricted model weights into this repository.

## Stage Gate

Operator approves this content list, licenses, and total size before downloads proceed or Stage 8 writes are attempted.
