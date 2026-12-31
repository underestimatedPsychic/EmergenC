# Survival on a Stick Licensing and Public-Release Policy

## Original Repository Content

Original code, scripts, and documentation in this repository are released under **CC0 1.0 Universal** (public-domain dedication). The full legal text is in [`LICENSE`](../LICENSE). You can copy, modify, distribute, and use the original work without attribution or permission.

CC0 does **not**:

- waive trademark or patent rights,
- relicense third-party software or content,
- cover personal documents, credentials, or recovery material, or
- grant rights to material that the project does not own.

## Third-Party Material

Third-party components keep their own licenses and notices. Never replace an upstream license with CC0 or remove required attribution/license files.

At download time, record for every ISO, ZIM, model, installer, and reference document:

- component name and version,
- source URL,
- license name and license-text location,
- checksum,
- whether it may be redistributed publicly,
- attribution or share-alike requirements.

Use `THIRD_PARTY.md` and the payload manifest for this register before Stage 8.

### Common Categories

- **Boot/rescue software (Ventoy, Linux ISOs, SystemRescue, etc.):** verify the exact upstream license and include the upstream license text; do not relicense.
- **VeraCrypt:** retain its upstream license and notices; distribute the installer/portable package as provided.
- **Kiwix and ZIM content (Wikipedia, WikiMed, Wikibooks, etc.):** retain attribution and share-alike notices (for example Wikimedia CC BY-SA); include the upstream license/attribution files on the drive.
- **AI runtimes and models:** check each runtime and model license separately. Do not redistribute restricted model weights; keep personal-use-only files out of the public repository.
- **Reader/utility software (Calibre, Thorium, SumatraPDF, LibreOffice, KeePassXC, 7-Zip, VLC, etc.):** keep upstream licenses and notices with any copied packages.
- **ESP32 tools/firmware:** retain upstream licenses for `esptool`, Arduino/PlatformIO packages, MicroPython, and board support packages.
- **Reference documents:** include only public-domain, open-licensed, or explicitly permitted material; record source and license.

## Prohibited in the Public Repository

- Proprietary Windows installation ISOs or other copyrighted rescue media.
- Commercial ebooks, paid manuals, or other copyrighted reference works.
- Restricted model weights or datasets whose license forbids redistribution.
- Personal documents, secrets, credentials, recovery keys, or VeraCrypt volume headers.
- Any third-party file whose license cannot be verified or whose redistribution is not permitted.

Personal-use-only content may still be placed on the operator's drive, but it must not be committed to the public repository; document where the operator obtained it and its license terms.

Anyone building their own drive from this repository: the items that fall under this rule — and the suggested content and actions for each — are listed in [operator-supplied.md](operator-supplied.md) (or run `scripts/Get-SurvivalOnAStickMissingContent.ps1`).

## Public-Release Gate

**Status: satisfied — repository is public at <https://github.com/underestimatedPsychic/survival-on-a-stick>.**

The GitHub repository may be switched from private to public only after:

1. `LICENSE` (CC0-1.0) is committed.
2. This licensing policy and the scope document are committed.
3. The repository is audited for secrets, personal data, and unlicensed third-party files.
4. The third-party register and attribution policy are reviewed.
5. The operator explicitly approves the visibility change.

No license in this repository is intended to misappropriate someone else's work: our work is CC0, while other people's work stays under their own terms.
