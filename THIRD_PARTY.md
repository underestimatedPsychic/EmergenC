# Third-Party Components and Licenses

Original repository content is CC0-1.0. This register tracks third-party components intended for the drive. It is not a relicensing of those components.

Do **not** mark a row verified until the component is downloaded, its upstream license is confirmed, its checksum is recorded, and its redistribution status is reviewed.

| Component | Version | Source | License | Redistributable in repo? | Notes |
|---|---|---|---|---|---|
| Ventoy | TBD | Official upstream | Verify at download | No (keep in payload manifest) | Include upstream license/notices |
| VeraCrypt | TBD | Official upstream | Verify at download | No (keep in payload manifest) | Include upstream license/notices |
| Linux Mint XFCE live ISO | TBD | Official upstream | Verify at download | No (payload only) | Open distribution; verify exact terms |
| SystemRescue ISO | TBD | Official upstream | Verify at download | No (payload only) | Verify exact terms |
| Windows repair/install ISO | TBD | Microsoft official | Proprietary | **No** | User-supplied; never commit/redistribute |
| Kiwix Desktop / kiwix-serve | TBD | Official upstream | Verify at download | No (payload only) | Include upstream license |
| Wikipedia ZIM (with images) | TBD | Kiwix/Wikimedia | Verify at download | No (payload only) | Preserve attribution/share-alike |
| WikiMed and reference ZIMs | TBD | Kiwix/Wikimedia | Verify at download | No (payload only) | Preserve attribution/share-alike |
| Unsloth Studio | TBD | Official upstream | Verify at download | No (payload only) | Check runtime/model licenses separately |
| llama.cpp | TBD | Official upstream | Verify at download | No (payload only) | Include upstream license |
| AI models (GGUF/safetensors) | TBD | Upstream model source | Per-model license | Only if license allows | Do not commit restricted weights |
| Calibre | TBD | Official upstream | Verify at download | No (payload only) | Include upstream license |
| Thorium Reader | TBD | Official upstream | Verify at download | No (payload only) | Include upstream license |
| SumatraPDF | TBD | Official upstream | Verify at download | No (payload only) | Include upstream license |
| LibreOffice | TBD | Official upstream | Verify at download | No (payload only) | Include upstream license |
| KeePassXC | TBD | Official upstream | Verify at download | No (payload only) | Include upstream license |
| 7-Zip | TBD | Official upstream | Verify at download | No (payload only) | Include upstream license |
| VLC | TBD | Official upstream | Verify at download | No (payload only) | Include upstream license |
| esptool / MicroPython / Arduino or PlatformIO packages | TBD | Official upstream | Verify at download | No (payload only) | Include upstream licenses |

## Rules

- Keep upstream license texts and attribution files on the drive.
- Keep proprietary Windows ISOs and personal-use-only files out of the public repository.
- Record exact version, source URL, checksum, and license before Stage 8.
