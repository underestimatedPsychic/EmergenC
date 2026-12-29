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
| Microsoft Visual C++ v14 Redistributable (x64) | 14.52.37025 | aka.ms/vc14/vc_redist.x64.exe | Microsoft Software License Terms (redistributable) | No — payload only | Required by the `llama.cpp` Windows builds on a clean Windows install; sha256 computed at pin |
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
| EmergenC dev helpers (`content/Dev`: `README.html`, `Start-DevShell.ps1/.cmd`, VS Code settings/model config, `Install-VSCodeExtensions.ps1`, RAG MCP server + configs) | 1.0 | this repository (`content/Dev/`) | CC0-1.0 | Yes — original content | Dev shell launcher, portable VS Code seed config, offline VSIX installer, offline docs search/MCP server |
| VS Code (Windows x64 archive) | 1.151.1 | update.code.visualstudio.com | MIT (source) / Microsoft Software License Terms (binaries) | No — payload only | Portable zip, `data/` mode; seeded settings disable telemetry, update checks and extension auto-update; Copilot Chat is built in |
| PowerShell | 7.7.1 | github.com/PowerShell/PowerShell/releases | MIT | No — payload only | Portable `win-x64` zip |
| CPython (relocatable amd64 zip) | 3.15.3 | python.org | PSF-2.0 | No — payload only | Includes pip (ensurepip), tkinter and bundled Doc; no installer |
| Git for Windows PortableGit | 2.56.1.2 | github.com/git-for-windows/git/releases | GPL-2.0 | No — payload only | `.7z.exe` self-extracting archive; Git Bash included |
| Node.js | 26.15.1 LTS | nodejs.org/dist | MIT | No — payload only | Official `win-x64` zip |
| .NET SDK | 10.0.405 | builds.dotnet.microsoft.com | MIT | No — payload only | Relocatable SDK zip (LTS). .NET 8 support ended Nov 2026 |
| w64devkit | 2.12.1 | github.com/skeeto/w64devkit/releases | Unlicense (bundled GCC/GNU make/BusyBox keep their own licenses) | No — payload only | MinGW-w64 GCC/G++, GNU Make, BusyBox |
| CMake | 4.5.2 | github.com/Kitware/CMake/releases | BSD-3-Clause | No — payload only | Official `windows-x86_64` zip |
| Zeal | 0.9.2 | github.com/zealdocs/zeal/releases | GPL-3.0 | No — payload only | Portable build: `zeal.ini`/`session.toml`/`docsets` next to the exe; Qt WebEngine cache goes to `%LOCALAPPDATA%\Zeal` |
| Dash/Zeal docsets (Python, NodeJS, Bash, CMake, SQLite) | feeds pinned 2026-12-26 | kapeli.com/feeds | upstream doc licenses (PSF-2.0, MIT, GPL-3.0, BSD-3-Clause, public domain) | No — payload only | Rolling feeds; SHA-256 re-pin needed after upstream rebuilds |
| tldr-pages (English) | 2.3 | github.com/tldr-pages/tldr/releases | CC-BY-4.0 | No — payload only | Markdown command cheat sheets (7788 pages) |
| MicrosoftDocs PowerShell-Docs | commit `7fc681d` (2026-12-17) | github.com/MicrosoftDocs/PowerShell-Docs | CC-BY-4.0 | No — payload only | Markdown subset: `reference/7.7` + `reference/includes` |
| CPython Doc sources | 3.15.3 | github.com/python/cpython (tag archive) | PSF-2.0 | No — payload only | `Doc/**/*.rst` only, extracted from the v3.15.3 tag tarball |
| Python extension (VSIX) + Python Debugger + Python Environments | 2026.15.2026121701 / 2026.7.13511011 / 1.47.2026121601 | marketplace.visualstudio.com | MIT | No — payload only | Installed offline from bundled VSIX into `VSCode\data\extensions` |
| Pylance (VSIX) | 2026.4.103 | marketplace.visualstudio.com | Microsoft Software License Terms (proprietary) | No — payload only | Language server for Python; license separate from the Python extension |
| PowerShell extension (VSIX) | 2026.1.2 | marketplace.visualstudio.com | MIT | No — payload only | Declares legacy dependency id `vscode.powershell` |
| C/C++ extension (VSIX) | 1.36.0 | marketplace.visualstudio.com | Microsoft Software License Terms (proprietary); VS Marketplace Terms of Use | No — payload only | Use with w64devkit on `/Dev` |
| C# extension (VSIX) + .NET Install Tool (VSIX) | 11.17.17 / 3.2.0 | marketplace.visualstudio.com | MIT (.NET Foundation) | No — payload only | Needs a local .NET runtime; point at `/Dev/dotnet` |
| llama-vscode (VSIX) | 0.0.82 | marketplace.visualstudio.com | MIT | No — payload only | Local fill-in-the-middle autocomplete client for llama.cpp |
| OpenSCAD | 2026.11-RC1 | files.openscad.org/rc | GPL-2.0 | No — payload only | Official signed release candidate (last GitHub stable is 2021.01); includes `openscad.com`; prefers the registry key `HKCU\Software\OpenSCAD` (no portable mode) |
| BOSL2 (OpenSCAD library) | 2.0.794 | github.com/BelfrySCAD/BOSL2 | BSD-2-Clause | No — payload only | Extracted under `OpenSCAD\libraries\BOSL2`; includes examples/tutorials/tests |
| FreeCAD | 26.3 | github.com/FreeCAD/FreeCAD | LGPL-2.1-or-later | No — payload only | Windows x64 `.7z`; includes `bin\freecadcmd.exe`; `FREECAD_USER_HOME` keeps user data on the drive |
| OrcaSlicer | 2.5.5 | github.com/OrcaSlicer/OrcaSlicer | AGPL-3.0 | No — payload only | Windows x64 portable zip; `data_dir` next to the exe or `--datadir` keeps profiles/config portable; repo moved from SoftFever/OrcaSlicer |
| MeshLab | 2025.07d | github.com/cnr-isti-vclab/meshlab | GPL-3.0 | No — payload only | Windows x64 zip; preferences in `HKCU\Software\VCG`; no `meshlabserver` since 2020.12 |
| Blender | 4.5.18 LTS / 5.3.1 | download.blender.org/release | GPL-3.0-or-later | No — payload only | Windows x64 portable zip; `BLENDER_USER_*` env vars keep config/scripts/extensions on the drive; 3D Print Toolbox is an extension in 4.2+ (not bundled) |
| EmergenC printing content (`content/Printing`: README, guide, 5 OpenSCAD models, launchers) | 1.0 | this repository (`content/Printing/`) | CC0-1.0 | Yes — original content | Parametric washer/funnel/knob/hose-adapter/tolerance gauge models; launchers keep app data on the drive |
| Stack Exchange ZIM packs via Kiwix: Amateur Radio, Motor Vehicle Mechanics, Bicycles, Arduino, Raspberry Pi, Medical Sciences, The Great Outdoors | 2026-10 archives | download.kiwix.org/zim/stack_exchange (Kiwix) | CC-BY-SA-4.0 (Stack Exchange contributors) | No — payload only | Attribution and share-alike required; Kiwix ZIM packaging; open in Kiwix Desktop |
| NHS Medicines A to Z ZIM | 2026-09b archive | download.kiwix.org/zim/zimit | OGL-3.0 / NHS copyright (verify at download) | No — payload only | Reference only, not medical advice; confirm licence terms |
| Water Treatment Library ZIM (zimgit) | 2024-08 | download.kiwix.org/zim/other | verify at download (zimgit aggregate) | No — payload only | Aggregated public-health material; confirm component licences |
| Food for Preppers ZIM (zimgit) | 2025-04 | download.kiwix.org/zim/other | verify at download (zimgit aggregate) | No — payload only | Aggregated food-storage material; confirm component licences |
| USDA Complete Guide to Home Canning ZIM | 2025-04 archive of 2015 edition | download.kiwix.org/zim/other (USDA) | Public domain (US government work) | No — payload only | Authoritative canning reference; check current USDA edition |
| Meshtastic firmware (per-chip zips + release JSON) | v2.7.26.54e0d8d | github.com/meshtastic/firmware/releases | GPL-3.0 | No — payload only | Firmware images for LoRa boards; flash per board docs; radio config backups are operator-supplied |
| RFC corpus (25 RFCs + rfc-index.txt) | 2026-12-27 snapshot | rfc-editor.org/rfc | IETF Trust / RFC Editor (see each document notice) | No — payload only | Plain-text standards; indexed locally |
| EmergenC domain field guides (`content/Comms`, `content/Bench`, `content/Power`, `content/Mobility`, `content/FieldOps`, `content/Docs/Index`, `content/Recovery`) | 1.0 | this repository | CC0-1.0 | Yes — original content | Reference cards, calculators and checklists; medical/frequency/safety content carries disclaimers; verify locally |
| CISA, *Electromagnetic Pulse (EMP) Protection and Resilience Guidelines for Critical Infrastructure and Equipment* | 2019 (Feb) | cisa.gov (US DHS) | US Government work — public domain in the US (17 U.S.C. §105) | No — payload only | PDF; open with SumatraPDF; read with the `/FieldOps/EMP` guide. Verify terms before redistribution outside the US |
| *Report of the Commission to Assess the Threat to the United States from Electromagnetic Pulse (EMP) Attack — Critical National Infrastructures* | 2008 | loc.gov / US Government Printing Office | US Government work — public domain in the US (17 U.S.C. §105) | No — payload only | PDF; background on infrastructure effects; not a how-to. Verify terms before redistribution outside the US |
| qBittorrent Portable (PortableApps.com) | 5.3.2 | portableapps.com / download2.portableapps.com | GPL-2.0-or-later source / GPL-3.0-or-later binaries (qBittorrent, OpenSSL exception); PortableApps.com launcher GPL-3.0 | No — payload only | `.paf.exe` repack; publisher SHA-256 matched; profile/settings stay on the drive; include upstream licences |
| aria2 | 1.37.0 (win-64bit-build1) | github.com/aria2/aria2/releases | GPL-2.0 (with OpenSSL exception) | No — payload only | Official Windows x64 zip; sha256 computed at pin; include `COPYING` and `LICENSE.OpenSSL`; CLI downloader with BitTorrent/magnet support |
| EmergenC Torrents pack (`content/Torrents`: `README.html`, `Legal-Torrents.html`, `legal-torrents.csv`, `Start-Torrents.cmd`, `Get-Torrent.cmd`) | 1.0 | this repository | CC0-1.0 | Yes — original content | Curated legal torrent catalogue; magnets/infohashes computed from publisher `.torrent` files; no torrent content bundled; legal-use-only notice |
| Torrent content linked by the catalogue (Kiwix ZIMs, Linux distro ISOs, OpenStreetMap planet, Wikipedia dumps, Internet Archive items) | as listed in `content/Torrents/legal-torrents.csv` | download.kiwix.org, linuxmint.com, releases.ubuntu.com, cdimage.debian.org, official Fedora/Kali/Arch hosts, planet.openstreetmap.org, academictorrents.com, archive.org | per entry: Wikimedia CC BY-SA 4.0 / GFDL, Stack Exchange CC BY-SA 4.0, ODbL 1.0, free-software licences, public domain (US Government / Prelinger / LibriVox / Gutenberg) — verify at source | No — not bundled (links/magnets only) | Check each source page and preserve attribution notices; several entries are "verify at download" |
| SystemRescue | 13.04 (2026-12-19) | system-rescue.org (fastly-cdn.system-rescue.org) | GPL-2.0 (project; ISO bundles packages under their own licences) | No — payload only | ISO; published `.sha256` matched; booted via Ventoy; disk/partition repair toolkit |
| esptool | 5.7.0 | github.com/espressif/esptool/releases | GPL-2.0-or-later | No — payload only | Standalone Windows x64 zip; sha256 computed at pin; flashes ESP32/ESP8266 over USB-UART |
| MicroPython firmware (`ESP32_GENERIC`) | v1.29.0 (2026-08-24) | micropython.org | MIT | No — payload only | `.bin` firmware; sha256 computed at pin; flash at 0x1000 with esptool |
| Qwen3.5 4B GGUF (`Qwen3.5-4B-Q4_K_M.gguf`, unsloth) | Qwen3.5-4B | huggingface.co/unsloth/Qwen3.5-4B-GGUF | Apache-2.0 (model card) | No — payload only | CPU-tier model, 2.6 GB; sha256 = HuggingFace LFS oid |
| Gemma 4 12B GGUF (`gemma-4-12b-it-Q4_K_M.gguf`, unsloth) | Gemma 4 12B | huggingface.co/unsloth/gemma-4-12b-it-GGUF | Apache-2.0 (model card) | No — payload only | GPU-tier multimodal (image/text) model, 6.8 GB; sha256 = HuggingFace LFS oid |
| WireGuard for Windows | 1.1.1 (amd64) | download.wireguard.com/windows-client | MIT (`wireguard-windows` COPYING; bundled WireGuardNT driver and components keep their own licences) | No — payload only | Official MSI, Authenticode-signed by WireGuard LLC; contains `wireguard.exe` + `wg.exe`; install needs admin (tunnel service + driver); sha256 computed at pin; include upstream notices |
| OpenVPN Community (OpenVPN GUI) | 2.7.10-I001 (amd64) | swupdate.openvpn.org/community/releases | GPL-2.0 | No — payload only | Official MSI, Authenticode-signed by OpenVPN Inc.; includes OpenVPN GUI + TAP driver; admin install; sha256 computed at pin; include upstream notices |
| Tor Browser | 16.0.4 (Windows x86_64 portable installer) | dist.torproject.org/torbrowser/16.0.4 | MPL-2.0 (Firefox) / BSD-3-Clause (Tor) / third-party notices in the bundle | No — payload only | Official installer, Authenticode-signed by The Tor Project; install into `/Net/TorBrowser`; sha256 computed at pin; needs internet to reach the Tor network |
| Tor expert bundle | 16.0.4 (Tor 0.4.9.18) | dist.torproject.org/torbrowser/16.0.4 | BSD-3-Clause (Tor) / GPL-3.0 binary notice / third-party notices in `docs\` | No — payload only | `tar.gz` with `tor.exe`, `geoip`/`geoip6` and pluggable transports; sha256 computed at pin; command-line SOCKS5 proxy only |
| Nmap + Zenmap | 7.993 | nmap.org/dist | Nmap Public Source License (NPSL; GPL-2.0-based) | No — payload only | Official Windows self-installer, Authenticode-signed by Nmap Software LLC; includes Nmap, Zenmap, Ncat, Nping, Ndiff; sha256 computed at pin; scan only authorised networks |
| Angry IP Scanner | 3.12.2 | github.com/angryip/ipscan/releases | GPL-2.0 | No — payload only | Windows NSIS installer with bundled JRE, extracted with 7z (no install / no system Java); not Authenticode-signed; sha256 computed at pin; authorised networks only |
| WinMTR | 1.0 (White-Tiger static build) | github.com/White-Tiger/WinMTR/releases | GPL-2.0 | No — payload only | Static zip (`WinMTR64.exe`); sha256 computed at pin; includes upstream LICENSE/README |
| iperf3 (Windows build) | 3.22.2 | github.com/ar51an/iperf3-win-builds/releases | BSD-3-Clause (iperf3); community Windows build by ar51an | No — payload only | Build of ESnet iperf3 3.22.2 with `cygwin1.dll`; sha256 computed at pin; throughput test |
| dnscrypt-proxy | 2.1.22 (win64) | github.com/DNSCrypt/dnscrypt-proxy/releases | ISC | No — payload only | Official win64 zip with example configs, licence and service batch files; sha256 computed at pin; requires internet |
| Caddy | 2.11.9 (windows amd64) | github.com/caddyserver/caddy/releases | Apache-2.0 | No — payload only | Official zip (`caddy.exe` + LICENSE/README); publisher SHA-512 checksum matched; used by `Serve-Folder.cmd` |
| LocalSend | 1.19.1 (windows x86-64) | github.com/localsend/localsend/releases | Apache-2.0 | No — payload only | Official Flutter zip (`localsend_app.exe`); sha256 computed at pin; local LAN transfer only |
| EmergenC Net pack (`content/Net`: `README.html`, `Net-Reference.html`, `VPN-Guide.html`, `network-tools.csv`, `Net-Check.cmd`, `Serve-Folder.cmd`, `Start-TorBrowser.cmd`, `Start-TorProxy.cmd`, 3 `templates\*.example` files) | 1.0 | this repository | CC0-1.0 | Yes — original content | Diagnostics/VPN/LAN-sharing field pack; templates contain placeholders only (real keys/configs belong in `/Vault`); authorised-use and emergency-call notices |

- Keep upstream license texts and attribution files on the drive (in the component's folder and/or `/Recovery/licenses`).
- Keep proprietary Windows ISOs and personal-use-only files out of the public repository.
- Record exact version, source URL, and checksum in [docs/payload.md](docs/payload.md) before Stage 8.
- If a license cannot be verified, do not ship it.
