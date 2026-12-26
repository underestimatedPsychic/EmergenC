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
| Thorium Reader | 3.5.1 | github.com/edrlab/thorium-reader/releases | BSD-3-Clause | No — payload only | Upstream NSIS installer payload (`$PLUGINSDIR/app-64.7z`); registers `HKCU\Software\Classes\thorium`; needs `--user-data-dir` for drive-local data; include `LICENSE.electron.txt`, `LICENSES.chromium.html` |
| SumatraPDF | 3.6.1 | sumatrapdfreader.org | GPL-3.0 | No — payload only | Single portable exe; publisher states no registry writes; sha256 computed at pin |
| LibreOffice Portable (PortableApps.com) | 26.2.4 | download.documentfoundation.org/libreoffice/portable/26.2.4 | MPL-2.0 | No — payload only | PortableApps `.paf.exe` repack; publisher SHA-256; include upstream license/notices |
| KeePassXC | 2.8.0 | github.com/keepassxreboot/keepassxc/releases | GPL-2.0/3.0 | No — payload only | Official x64 zip with `.portable` marker; publisher `.DIGEST`; include upstream license |
| 7-Zip Portable (PortableApps.com) | 26.06 | 7-zip.org via PortableApps.com | LGPL-2.1+ with unRAR restriction | No — payload only | PortableApps `.paf.exe` repack; publisher SHA-256; keep license text (unRAR restriction) |
| VLC | 3.0.24 | videolan.org | GPL-2.0-or-later | No — payload only | Official win64 zip; publisher `.sha256`; include upstream license |
| PuTTY | 0.85 | chiark.greenend.org.uk/~sgtatham/putty | MIT | No — payload only | Official `putty.zip`; sha256 computed at pin (GPG signature available upstream); include license |
| WinSCP Portable (PortableApps.com) | 6.7.2 | winscp.net via PortableApps.com | GPL-3.0 | No — payload only | PortableApps `.paf.exe` repack; publisher SHA-256; include upstream license |
| Sysinternals Suite | 2026-12-15 | download.sysinternals.com | Microsoft Sysinternals EULA | No — payload only | Official suite zip; sha256 computed at pin; Process Explorer writes `HKCU\Software\Sysinternals`; include EULA text |
| esptool / MicroPython / Arduino or PlatformIO packages | latest at download | upstream projects | verify (esptool GPL, MicroPython MIT expected) | No — payload only | Include upstream licenses |
| CP210x / CH340 drivers | vendor releases | vendor sites | vendor terms — verify | No — payload only | Redistribute only if vendor allows; otherwise link only |

## Rules

- Keep upstream license texts and attribution files on the drive (in the component's folder and/or `/Recovery/licenses`).
- Keep proprietary Windows ISOs and personal-use-only files out of the public repository.
- Record exact version, source URL, and checksum in [docs/payload.md](docs/payload.md) before Stage 8.
- If a license cannot be verified, do not ship it.
