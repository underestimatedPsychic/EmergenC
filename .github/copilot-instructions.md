# Survival on a Stick — Copilot agent instructions

Survival on a Stick is an emergency offline USB drive project: this public repository holds
CC0-1.0 original content and the scripts that assemble a Ventoy drive from a
pinned payload manifest. Read [README.md](../README.md) and
[docs/payload.md](../docs/payload.md) before changing the manifest, scripts or
`content/`.

## Keep the documentation up to date (required)

Everything here is documented and stale docs count as bugs. When you change one
of the things below, update the matching document **in the same change**:

| When you change… | Also update |
|---|---|
| `scripts/SurvivalOnAStick.PayloadManifest.json` — add/remove/re-pin an item, or change its status, licence, folder, sha256 or size | `docs/payload.md` (Payload Register + tooling), `THIRD_PARTY.md` (licence register), and the pack doc that describes it (`docs/offline-content.md`, `docs/dev-platform.md`, `docs/offline-3d-printing.md`, `docs/domain-packs.md`, `docs/emp-protection.md`, `docs/torrents.md`, `docs/net-utilities.md`, `docs/mobile-apps.md`, …) |
| Anything with status `operator-supplied`, or other content that cannot be redistributed (Windows ISO, the `/Vault` personal-documents container, ebook collections, App Store apps) | `scripts/SurvivalOnAStick.SuggestedContent.json` (why / suggested content / actions) **and** `docs/operator-supplied.md` (the readable list). `scripts/tests/SurvivalOnAStick.MissingContent.Tests.ps1` fails when an `operator-supplied` item has no entry in the list |
| A script: add one, rename options, change behaviour | `README.md` (Scripts table), `docs/payload.md` (Tooling table and typical sequence), `docs/updating.md` when it touches the update flow, and Pester tests under `scripts/tests/` |
| A file under `content/` (repo-authored guide, launcher, template) | the `sha256`/`sizeMb` of its `status: repo` manifest item (`sourcePath`), and the docs page that describes the pack |
| Drive layout, folders, or a payload slice | `docs/architecture.md` (folder layout), the slice doc, and `docs/test-plan.md` / `docs/rehearsal-report.md` when a rehearsal outcome changes |
| Licensing or redistribution rules | `docs/licensing.md`, `THIRD_PARTY.md`, `docs/operator-supplied.md` |
| Add a new document | link it from the Documents list in `README.md` |
| A decision, root-cause finding or rehearsal result | record it (date + evidence) in the matching doc as well as the commit message |

Keep `scripts/SurvivalOnAStick.PayloadManifest.json`, the docs and the Pester tests
consistent. The manifest is the authoritative list; `docs/payload.md` is the
human summary and must not drift from it.

## Rules that are easy to get wrong

- `status: repo` manifest items hash the `sourcePath` file under `content/`;
  after editing a repo-authored file, refresh its `sha256` (and `sizeMb`) in the
  manifest — a Pester test compares each repo item's hash with the file.
- `status: operator-supplied` items are never downloaded by the scripts and must
  never be committed; they are documented in `docs/operator-supplied.md`.
- `status: local` items are built from staging by `scripts/New-SurvivalOnAStickLocalAsset.ps1`
  and are never committed (for example `ventoy/ventoy_vhdboot.img`, `Maps/world_z5.pmtiles`).
- Never commit anything under `payload/`, `downloads/`, `inventory/`, `logs/`,
  `*.kdbx`, `*.hc`, vault headers, or disk serials. `scripts/Test-SurvivalOnAStickRepoPrivacy.ps1`
  blocks them and runs in `.githooks/pre-commit`.
- Scripts are dry-run by default; drive writes need `-Apply` and follow the
  safety contract in `docs/safety.md`. Never automate Ventoy installation or
  un-gated destructive writes.
- Run `Invoke-Pester -Path .\scripts\tests` before committing. It covers the
  manifest, repo content hashes, the payload scripts, the Pages site builder and
  the missing-content list.
- The authored HTML guides under `content/` are also published by GitHub Pages
  (`.github/workflows/pages.yml`); `content/` files are the source of truth for
  both the drive and the site.
- Use relative links in docs, and keep `content/` pages free of personal data,
  secrets and operator-specific values.
