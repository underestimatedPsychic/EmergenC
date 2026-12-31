# Survival on a Stick — agent instructions

Read [.github/copilot-instructions.md](.github/copilot-instructions.md) before
changing anything in this repository. It holds the full guidance; the short
version:

- **Keep the documentation up to date in the same change as the code.** When a
  manifest item (add/remove/re-pin/status/licence), a script, a `content/` file,
  the drive layout, or a rehearsal result changes, update the matching doc:
  `docs/payload.md`, `THIRD_PARTY.md`, `README.md`, `docs/architecture.md`,
  `docs/updating.md`, the pack docs, and `docs/test-plan.md` /
  `docs/rehearsal-report.md`.
- **Anything that cannot be redistributed** (`operator-supplied` manifest items
  such as the Windows ISO and the `/Vault` container, the ebook collections,
  App Store apps) must be kept in sync in **both**
  `scripts/SurvivalOnAStick.SuggestedContent.json` and `docs/operator-supplied.md`
  (why / suggested content / actions). A Pester test fails if an
  `operator-supplied` item is missing from the list.
- **A change to a repo item under `content/`** requires refreshing its
  `sha256`/`sizeMb` in `scripts/SurvivalOnAStick.PayloadManifest.json`.
- Never commit `payload/`, `downloads/`, `inventory/`, `logs/`, vault material,
  `*.hc`, `*.kdbx` or disk serials (`scripts/Test-SurvivalOnAStickRepoPrivacy.ps1`).
- Scripts are dry-run by default; drive writes need `-Apply` and `docs/safety.md`.
- Run `Invoke-Pester -Path .\scripts\tests` before committing.
