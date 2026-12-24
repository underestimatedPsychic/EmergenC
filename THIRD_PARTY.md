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
| Calibre | latest stable | github.com/kovidgoyal/calibre | GPL-3.0 (API) | No — payload only | Include upstream license |
| Thorium Reader | latest stable | github.com/edrlab/thorium-reader | BSD-3-Clause (API) | No — payload only | Include upstream license |
| SumatraPDF | latest stable | sumatrapdfreader.org | GPL-3.0 (API) | No — payload only | Include upstream license |
| LibreOffice | latest stable | libreoffice.org | verify (MPL-2.0 expected) | No — payload only | Include upstream license |
| KeePassXC | latest stable | keepassxc.org | verify (GitHub: NOASSERTION) | No — payload only | Include upstream license |
| 7-Zip | latest stable | 7-zip.org | verify | No — payload only | 7-Zip license has unRAR restriction — keep license text |
| VLC | latest stable | videolan.org | GPL-2.0 (API) | No — payload only | Include upstream license |
| esptool / MicroPython / Arduino or PlatformIO packages | latest at download | upstream projects | verify (esptool GPL, MicroPython MIT expected) | No — payload only | Include upstream licenses |
| CP210x / CH340 drivers | vendor releases | vendor sites | vendor terms — verify | No — payload only | Redistribute only if vendor allows; otherwise link only |

## Rules

- Keep upstream license texts and attribution files on the drive (in the component's folder and/or `/Recovery/licenses`).
- Keep proprietary Windows ISOs and personal-use-only files out of the public repository.
- Record exact version, source URL, and checksum in [docs/payload.md](docs/payload.md) before Stage 8.
- If a license cannot be verified, do not ship it.
