# Third-Party Components and Licenses

Original repository content is CC0-1.0 (see [LICENSE](LICENSE)). This register tracks third-party components intended for the drive; it does not relicense any of them.

License column notes:

- **(API)** = license metadata read from the upstream GitHub repository via `gh api` on 2026-12-23.
- **verify** = confirm from the downloaded package before Stage 8.
- No component is marked verified until downloaded, license confirmed, checksum recorded, and redistribution status reviewed.

| Component | Version / pin | Source | License | Redistributable in repo? | Notes |
|---|---|---|---|---|---|
| Ventoy | 1.1.19 | github.com/ventoy/ventoy/releases | GPL-3.0 (API) | No — payload only | Include upstream license; keep `sha256.txt` with payload |
| VeraCrypt | 1.26.31 | github.com/veracrypt/VeraCrypt/releases | verify (GitHub: NOASSERTION) | No — payload only | Include upstream license; use published `*-sha256sum.txt` |
| Linux Mint XFCE ISO | 22.3 "Zena" amd64 | linuxmint.com | verify (mostly GPL components) | No — payload only | Verify sha256sum + GPG; include ISO license files |
| SystemRescue ISO | latest at download | systemrescue.com | verify | No — payload only | Verify sha256 from official site |
| Windows repair/install ISO | operator-supplied | Microsoft official | **Proprietary** | **Never** | Never commit/redistribute |
| Kiwix Desktop | 2.5.1 | github.com/kiwix/kiwix-desktop/releases | GPL-3.0 (API) | No — payload only | Include upstream license |
| Kiwix tools (if used) | latest | github.com/kiwix/kiwix-tools/releases | GPL-3.0 (API) | No — payload only | Include upstream license |
| Wikipedia ZIM (with images) | `wikipedia_en_all_maxi_2026-08.zim` | download.kiwix.org | Wikimedia CC BY-SA 4.0 / GFDL | No — payload only | Preserve attribution and share-alike notices |
| Medicine ZIM | `zimgit-medicine_en_2024-08.zim` | download.kiwix.org/zim/other/ | verify | No — payload only | Preserve notices |
| Other ZIMs (Wiktionary, Wikivoyage, Wikibooks, Stack Exchange, Gutenberg) | from Kiwix index | download.kiwix.org | per-ZIM | No — payload only | Record each license/attribution file |
| Unsloth (repo) | v0.1.940-beta | github.com/unslothai/unsloth/releases | Apache-2.0 (API) | No — payload only | Verify installer/Studio component license separately |
| llama.cpp | latest at download | github.com/ggml-org/llama.cpp/releases | MIT (API) | No — payload only | Include upstream license |
| AI models (GGUF/safetensors) | TBD | model publisher | per-model — verify | Only if license allows | Do not commit restricted weights |
| Calibre (calibre Portable) | 9.21.0 | github.com/kovidgoyal/calibre/releases | GPL-3.0 | No — payload only | Upstream portable installer; sha256 computed at pin; include upstream license |
| Thorium Reader | 3.5.1 | github.com/edrlab/thorium-reader/releases | BSD-3-Clause | No — payload only | Upstream NSIS installer payload (`$PLUGINSDIR/app-64.7z`); manifest generates `ThoriumPortable.cmd` (`--user-data-dir` on the drive); include `LICENSE.electron.txt`, `LICENSES.chromium.html` |
| SumatraPDF | 3.6.1 | sumatrapdfreader.org | GPL-3.0 | No — payload only | Single portable exe; publisher states no registry writes; sha256 computed at pin |
| LibreOffice Portable (PortableApps.com) | 26.2.4 | download.documentfoundation.org/libreoffice/portable/26.2.4 | MPL-2.0 | No — payload only | PortableApps `.paf.exe` repack; publisher SHA-256; include upstream license/notices |
| KeePassXC | 2.8.0 | github.com/keepassxreboot/keepassxc/releases | GPL-2.0/3.0 | No — payload only | Official x64 zip with `.portable` marker; publisher `.DIGEST`; include upstream license |
| 7-Zip Portable (PortableApps.com) | 26.06 | 7-zip.org via PortableApps.com | LGPL-2.1+ with unRAR restriction | No — payload only | PortableApps `.paf.exe` repack; publisher SHA-256; keep license text (unRAR restriction) |
| VLC | 3.0.24 | videolan.org | GPL-2.0-or-later | No — payload only | Official win64 zip; publisher `.sha256`; include upstream license |
| PuTTY | 0.85 | chiark.greenend.org.uk/~sgtatham/putty | MIT | No — payload only | Official `putty.zip`; sha256 computed at pin (GPG signature available upstream); include license |
| WinSCP Portable (PortableApps.com) | 6.7.2 | winscp.net via PortableApps.com | GPL-3.0 | No — payload only | PortableApps `.paf.exe` repack; publisher SHA-256; include upstream license |
| Sysinternals Suite | 2026-12-15 | download.sysinternals.com | Microsoft Sysinternals EULA | No — payload only | Official suite zip; sha256 computed at pin; Process Explorer writes `HKCU\Software\Sysinternals`; include EULA text |
| TestDisk & PhotoRec | 7.2 | cgsecurity.org | GPL-2.0 | No — payload only | Official win64 zip; include `COPYING.txt`, `AUTHORS.txt`; partition repair/file recovery; destructive features require care |
| CrystalDiskInfo | 9.9.6 | crystalmark.info / SourceForge | MIT | No — payload only | Official zip; SourceForge download may require browser path; include `License\COPYRIGHT.txt`; writes `DiskInfo.ini` in folder |
| HxD Portable | 2.5.0.0 | PortableApps dev package (XJDHDR / SourceForge) | Freeware (HxD, Maël Hörz) | No — payload only | Official mh-nexus.de returned 502 at pin; PortableApps-format package MD5 verified against listing; replace with upstream package when available |
| Rufus | 4.16 | github.com/pbatard/rufus/releases | GPL-3.0 | No — payload only | 64-bit portable exe; writing drives requires elevation; include upstream license |
| Notepad++ | 8.9.9.1 | github.com/notepad-plus-plus/notepad-plus-plus/releases | GPL-3.0-or-later | No — payload only | Official portable x64 zip; hash matched release `.checksums.sha256`; include upstream license |
| HWiNFO | 8.70 | hwinfo.com (SAC publisher mirror) | Freeware (non-commercial; HWiNFO 64/ARM64) | No — payload only | Portable ZIP from publisher-listed mirror; writes `HKCU\Software\HWiNFO64`; freeware non-commercial terms |
| Everything | 1.4.1.1032 | voidtools.com | Freeware | No — payload only | Official portable x64 zip; manifest wrapper uses `-instance EmergenC -config` to stay drive-local |
| Wireshark Portable | 4.6.11 | Wireshark win64 PortableApps package | GPL-2.0-or-later | No — payload only | Official Wireshark package with PortableApps launcher; no Npcap bundled — live capture needs separate Npcap install |
| OCCT | 18.0.3 | ocbase.com | Freeware (personal/non-commercial; OCCT EULA) | No — payload only | Publisher checksum matched; single exe; personal edition restricted to non-commercial use |
| WizTree | 4.35 | diskanalyzer.com | Freeware | No — payload only | Official portable zip; writes `WizTree3.ini` in folder; NTFS MFT scan may need elevation |
| System Informer | 4.0.26241.138 | github.com/winsiderss/systeminformer/releases | MIT | No — payload only | Official `bin.zip`; launch `amd64\SystemInformer.exe`; include license/COPYRIGHT files |
| NirSoft BlueScreenView | 1.55 | nirsoft.net | Freeware (NirSoft EULA) | No — payload only | Official x64 zip; reads minidumps read-only; keep NirSoft EULA/readme |
| Display Driver Uninstaller (DDU) | 18.1.6.4 | download.wagnardsoft.com | Freeware (Wagnardsoft) | No — payload only | Official self-extracting 7z exe; sha256 matched; requires .NET Framework 4.8; Safe Mode driver cleanup; not for routine updates |
| Snappy Driver Installer Origin (SDIO) | 2.0.10.898 | glenn.delahoy.com | GPL-3.0 | No — payload only | Official zip; app only, multi-GB driver packs separate; include GPL license |
| Emsisoft Emergency Kit | 2025.7.0.12683 | dl.emsisoft.com | Freeware (personal use; Emsisoft EULA) | No — payload only | Official self-extracting kit; EULA acceptance on first launch; definitions included at download time |
| Malwarebytes AdwCleaner | 8.8.2.649 | downloads.malwarebytes.com | Freeware (Malwarebytes EULA) | No — payload only | Standalone portable exe; include Malwarebytes EULA |
| Windows Repair Toolbox | 3.0.4.9 | windows-repair-toolbox.com | Freeware | No — payload only | Portable launcher; downloads its tools on demand; offline use needs pre-download preparation |
| esptool / MicroPython / Arduino or PlatformIO packages | latest at download | upstream projects | verify (esptool GPL, MicroPython MIT expected) | No — payload only | Include upstream licenses |
| CP210x / CH340 drivers | vendor releases | vendor sites | vendor terms — verify | No — payload only | Redistribute only if vendor allows; otherwise link only |
| MapLibre GL JS | 6.23.1 | github.com/maplibre/maplibre-gl-js | BSD-3-Clause | Yes — license retained in `content/Maps/vendor/maplibre/LICENSE.txt` | Offline map viewer renderer; vendored files tracked in repo |
| PMTiles JS | 4.5.0 | npmjs.com/package/pmtiles | BSD-3-Clause | Yes — license retained in `content/Maps/vendor/pmtiles/LICENSE.txt` | PMTiles browser protocol for MapLibre |
| @protomaps/basemaps | 5.7.2 | github.com/protomaps/basemaps | BSD-3-Clause | Yes — license retained in `content/Maps/vendor/basemaps/LICENSE.md` | Map style layers (unlabelled style used) |
| Protomaps Basemap (`world_z5.pmtiles` + regional extracts) | build 20261223, maxzoom 5 | build.protomaps.com | ODbL-1.0 Produced Work (OpenStreetMap attribution) | No — payload only | Keep OpenStreetMap/Protomaps attribution; map data from OSM contributors |
| go-pmtiles CLI | 1.31.2 | github.com/protomaps/go-pmtiles/releases | BSD-3-Clause | No — payload only | Used to create regional `.pmtiles` extracts; include license |
| Organic Maps (Android APK) | 2026.12.26-2-android | github.com/organicmaps/organicmaps/releases | Apache-2.0 (verify at download; map data ODbL) | No — payload only | Optional phone offline maps; install before emergency, download regions in-app |
| CHIRP-next | 20261225 | chirpmyradio.com / archive.chirpmyradio.com | GPL-3.0 | No — payload only | Baofeng/radio programmer; official archive blocked automated download (pinned-no-checksum) |
| EmergenC docs (`FirstAidCards.html`, `PlanningAids.html`, `EmergencyPhrases.html`, `CHIRP-Guide.html`, radio CSVs) | 1.0 | this repository (`content/`) | CC0-1.0 | Yes — original content | Quick-reference summaries/phrasebook/checklists; medical review recommended |

## Rules

- Keep upstream license texts and attribution files on the drive (in the component's folder and/or `/Recovery/licenses`).
- Keep proprietary Windows ISOs and personal-use-only files out of the public repository.
- Record exact version, source URL, and checksum in [docs/payload.md](docs/payload.md) before Stage 8.
- If a license cannot be verified, do not ship it.
