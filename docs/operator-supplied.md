# Operator-Supplied Content: What Is Not in the Repository

Status: **current (2026-12-31)** — the repository publishes only CC0-licensed original work plus the scripts and manifest that fetch third-party files from their official sources. A few items cannot be redistributed at all and must be supplied by whoever builds the drive.

Related: [payload.md](payload.md) · [licensing.md](licensing.md) · [updating.md](updating.md) · [../THIRD_PARTY.md](../THIRD_PARTY.md) · machine-readable list `scripts/SurvivalOnAStick.SuggestedContent.json` (prints as a report with `.\scripts\Get-SurvivalOnAStickMissingContent.ps1`)

Anyone can clone this repository and build their own Survival on a Stick drive. This page lists **what you do not get from the repository** — the parts that cannot be redistributed — what the scripts do for you instead, and the suggested content and actions for everything that is left to you.

## How content reaches the drive

| Tier | Manifest status | Who does it | Examples |
|---|---|---|---|
| In the repository | `repo` | `Get-SurvivalOnAStickPayload.ps1` copies `content/` | authored HTML guides, field cards, launchers, templates |
| Downloaded from upstream | `pinned`, `pinned-no-checksum` | `Get-SurvivalOnAStickPayload.ps1 -Download` (SHA-256 verified where pinned) | portable apps, ZIMs, ISOs, GGUF models, dev toolchains |
| Built locally from staging | `local` | `New-SurvivalOnAStickLocalAsset.ps1 -Apply` | `Maps\world_z5.pmtiles`, `ventoy\ventoy_vhdboot.img` |
| **Yours to supply** | `operator-supplied` (and content with no manifest item) | **you** | Windows repair ISO, personal-documents vault, ebook collections |

The scripts never download `operator-supplied` items and never commit personal content: none of it is in the repository.

## What you must supply yourself

### Windows repair/install ISO — `ISO/windows-repair.iso`

- **Why not in the repo:** Windows is proprietary under Microsoft's licence; a Windows ISO cannot be redistributed from here.
- **Suggested content:** your own licensed Windows 11 or Windows 10 ISO (Microsoft's download page or the Media Creation Tool). Optional: a Windows `.vhd`/`.vhdx` for the Ventoy VHD boot plugin — put it on the **NTFS `VHD` partition** at the end of the drive (60 GiB, partition 3), not on the exFAT data volume (VHD boot fails from exFAT, rehearsal Finding 24); boot it from the Ventoy **F6** ExMenu (*Boot Windows 10 (W10Portable.vhd)*).
- **Actions:**
  1. Download the ISO with your own licence (or use a copy you already have).
  2. Copy it to `<drive>:\ISO\windows-repair.iso` (any simple file name works).
  3. Optional: put your file's SHA-256 and size into the `windows-repair-iso` manifest item, then regenerate `MANIFEST.sha256` (`New-SurvivalOnAStickManifest.ps1 -Root <drive>:\`).
  4. The drive still boots and repairs without it: the Linux Mint and SystemRescue ISOs are pinned and downloaded by `Get-SurvivalOnAStickPayload.ps1`.

### Personal documents vault — `Vault/SurvivalOnAStick-Vault.hc`

- **Why not in the repo:** the VeraCrypt container holds your personal documents. It is yours to create and fill and must never be committed to a public repository.
- **A container made before the 2026-12-31 rename** is named `Vault/EmergenC-Vault.hc` on the drive, with header copies named `EmergenC-Vault-*`. Rename the container to `SurvivalOnAStick-Vault.hc` (or pass `-FileName EmergenC-Vault.hc` to `New-SurvivalOnAStickVault.ps1` / `Test-SurvivalOnAStickVault.ps1` and `-ContainerPath` to `/Recovery/Mount-Vault.ps1`); the container contents and the passphrase do not change.
- **Suggested content:** your own documents — the checklist in `content/Recovery/Continuity-Plan.md` has the suggested categories: identity, property, insurance, medical, finance, estate, vehicle, photos/scans, and digital-continuity records (password database, 2FA recovery codes).
- **Actions:**
  1. Create the container: `.\scripts\New-SurvivalOnAStickVault.ps1 -DriveLetter <X>` (asks for size and passphrase).
  2. Copy the volume-header-backup folder **off the drive** and keep the passphrase separate.
  3. Mount the container (`/Recovery/Mount-Vault.cmd` on the drive) and copy documents in: `.\scripts\Copy-SurvivalOnAStickDocuments.ps1 -Source <folder> -Destination <mounted vault> -Apply`.
  4. Verify: `.\scripts\Test-SurvivalOnAStickVault.ps1 -DriveLetter <X>`.

### Ebook collections — `Docs/Books`

- **Why not in the repo:** the operator's ebook collections are commercial/personal copies and not redistributable. The books have no manifest item of their own — only the `Books.html` index page is a repo item, and the drive's `MANIFEST.sha256` is the record of the files.
- **Suggested content:** your own EPUB/MOBI/PDF library, and/or free public-domain sources — Project Gutenberg (<https://www.gutenberg.org>), Standard Ebooks (<https://standardebooks.org>), Internet Archive (<https://archive.org>), OpenStax (<https://openstax.org>), LibriVox audio (<https://librivox.org>). The Kiwix Gutenberg ZIM (`gutenberg_en_all_*.zim`, <https://download.kiwix.org/zim/gutenberg/>) is a ready-made offline public-domain library; `content/Torrents/legal-torrents.csv` lists legal torrents, including public-domain media.
- **Actions:**
  1. Copy your `.epub`/`.mobi`/`.pdf` files into `<drive>:\Docs\Books\<collection>\`.
  2. Read them with Calibre Portable, Thorium or SumatraPDF from `/Apps`.
  3. Optional: update `content/Docs/Books.html` to describe your collections, then re-stage it (`Get-SurvivalOnAStickPayload.ps1 -ItemId docs-books -Download`).
  4. Regenerate the drive manifest so the new files are covered: `.\scripts\New-SurvivalOnAStickManifest.ps1 -Root <drive>:\`.

## Built locally by the scripts

These are `local` manifest items — not downloaded as-is and never committed, but prepared from what is already staged:

| Item | File on the drive | How it is built |
|---|---|---|
| `ventoy-vhdboot-img` | `/ventoy/ventoy_vhdboot.img` | extracted from the staged `Recovery/Ventoy/ventoy_vhdboot.zip` by `.\scripts\New-SurvivalOnAStickLocalAsset.ps1 -Apply` (no manual unzip needed) |
| `map-world-z5` | `/Maps/world_z5.pmtiles` | built from the Protomaps Basemap daily build by `.\scripts\New-SurvivalOnAStickLocalAsset.ps1 -Apply` (needs network and `pmtiles.exe`; the staged `go-pmtiles` zip is used automatically) |

`.\scripts\New-SurvivalOnAStickLocalAsset.ps1` prints a plan by default; add `-Apply` to build, `-ItemId <id>` to build only one item, and `-PassThru` for result objects. It verifies the result against the manifest SHA-256; a different map hash means a newer Protomaps build or `pmtiles` version (update the manifest `sha256`/`sizeMb` if you accept the new file).

## Downloads that may need a browser or a manual step

Items with status `pinned-no-checksum` (or pending) are still fetched by `Get-SurvivalOnAStickPayload.ps1 -Download`, but some upstream sites block scripted requests. The manifest `notes` say which:

- `chirp-windows` — the CHIRP archive returned Cloudflare 403 at pin time. Fetch `chirp-20261225-win64.zip` from <https://www.chirpmyradio.com/projects/chirp/wiki/Download> in a browser, save it to `payload\staging\Radio\CHIRP\`, then run `Install-SurvivalOnAStickPayload.ps1 -Apply`.
- `unsloth-studio-windows`, `kiwix-desktop-windows`, `medicine-zim` — no publisher checksum was recorded when they were pinned; the script downloads them and reports them as `Present` without a hash check. Verify them against the publisher's page if you want the extra assurance.

One pinned download is an interactive extractor rather than an archive:

- `veracrypt-portable` (`VeraCrypt.Portable.1.26.31.exe`) — run it once and accept the licence to extract `VeraCrypt-x64.exe`, `VeraCrypt Format-x64.exe` and friends into `/Recovery/VeraCrypt/app/` (787 files; `/S` does not extract silently — rehearsal Finding 18). `New-SurvivalOnAStickVault.ps1` needs the extracted `VeraCrypt Format-x64.exe` via `-FormatExe`; `Mount-Vault.cmd` needs the extracted `VeraCrypt-x64.exe`.

`.\scripts\Get-SurvivalOnAStickMissingContent.ps1` prints the current list with each item's URL and note.

## Rebuild sequence for a fresh clone

The short version (details and safety rules: [safety.md](safety.md), [payload.md](payload.md), [updating.md](updating.md)):

```powershell
# 1. Fetch everything the manifest can fetch: pinned + pinned-no-checksum
#    downloads (SHA-256 verified) and the repo-authored content/
.\scripts\Get-SurvivalOnAStickPayload.ps1 -Download
#    ...or a subset with -ItemId <id>,<id> (the full set includes the 119 GB Wikipedia ZIM)

# 2. Build the local assets from what was staged (ventoy_vhdboot.img, world_z5.pmtiles)
.\scripts\New-SurvivalOnAStickLocalAsset.ps1 -Apply

# 3. Install Ventoy 1.1.19 on the external drive (manual, official Ventoy tooling - see architecture.md)

# 4. Copy the staged payload to the drive, then extract the portable app slices
.\scripts\Install-SurvivalOnAStickPayload.ps1 -DriveLetter <X> -Apply
.\scripts\Update-SurvivalOnAStickPortableTools.ps1 -Destination <X>:\Apps -Apply
.\scripts\Update-SurvivalOnAStickPortableTools.ps1 -Destination <X>:\Dev -Folder Dev -Apply
.\scripts\Update-SurvivalOnAStickPortableTools.ps1 -Destination <X>:\Printing -Folder Printing -Apply
.\scripts\Update-SurvivalOnAStickPortableTools.ps1 -Destination <X>:\Torrents -Folder Torrents -Apply
.\scripts\Update-SurvivalOnAStickPortableTools.ps1 -Destination <X>:\Net -Folder Net -Apply

# 5. Supply your own content (this page): Windows ISO, vault + documents, ebooks

# 6. Record and verify
.\scripts\New-SurvivalOnAStickManifest.ps1 -Root <X>:\
.\scripts\Test-SurvivalOnAStickWriteVerification.ps1 -DriveLetter <X>
```

`.\scripts\Get-SurvivalOnAStickMissingContent.ps1` lists everything in steps 2 and 5 with its suggested content and actions.

## Suggested content and actions (optional additions)

Nothing here is required for a working drive — it is what a new operator may want to add. The same list is in `scripts/SurvivalOnAStick.SuggestedContent.json`.

| Addition | Suggested content | Action |
|---|---|---|
| Extra Kiwix ZIMs | Wiktionary, Wikivoyage, Wikibooks, other Stack Exchange sites, Gutenberg, WikiMed, the ~4 GB Electronics Q&A ZIM noted in `/Bench/README.html`; fallback Wikipedia tiers (`nopic` ~49 GB, `mini` ~13 GB) | browse <https://library.kiwix.org>, download the `.zim` + `.sha256` from <https://download.kiwix.org/zim/>, add a manifest item (`status: pinned`, `url`, `sha256`, `license`, `updateCheck` `urlRegex`), then stage + install; or drop the `.zim` into `/Kiwix` and regenerate `MANIFEST.sha256` |
| Regional map extracts | Protomaps Basemap daily builds (OSM data, ODbL): <https://maps.protomaps.com/builds/>; a region at zoom 10–12 is tens to hundreds of MB | `.\scripts\New-SurvivalOnAStickMap.ps1 -Name home_region -BBox 'minLon,minLat,maxLon,maxLat' -MaxZoom 12 -Apply`, copy the `.pmtiles` into `/Maps`, point `/Maps/index.html` at it, regenerate `MANIFEST.sha256` |
| Additional GGUF models | any GGUF that fits your hardware (CPU/Vulkan/CUDA) from <https://huggingface.co/models> — check each model card licence | download the `.gguf`, record its SHA-256 and size, add a manifest item (`folder: AI/models`), stage + install; never commit restricted weights |
| Legal torrent catalogue | 36 legal magnets in `content/Torrents/legal-torrents.csv`: Kiwix ZIMs, Linux distro ISOs, OpenStreetMap planet, Wikipedia dumps via Academic Torrents, Internet Archive public-domain items | use qBittorrent Portable / aria2 from `/Torrents` (`Start-Torrents.cmd`, `Get-Torrent.cmd`) while online; verify against the publisher and add to `MANIFEST.sha256` |
| iPhone / iPad apps | free App Store apps listed in `content/Mobile/iPhone-iPad.html`: Kiwix, Organic Maps, Apple Books / Files, VLC for Mobile, LocalSend, Meshtastic, KeePassium, PocketPal AI | install from the App Store on the device while online, download Organic Maps regions in-app; copy any ZIM/PDF/EPUB/GGUF the device needs. App Store binaries cannot be redistributed on the drive |

## Licence obligations when you build or share a drive

- Keep upstream licence texts and attribution files on the drive for every third-party component (`THIRD_PARTY.md` is the register).
- Wikipedia and Stack Exchange ZIMs are CC BY-SA: keep attribution and share-alike notices when you redistribute a drive that includes them.
- iFixit guides are CC BY-NC-SA 3.0; the Gutenberg ZIM is public domain; the others are per-file — check before sharing.
- Never publish the personal documents vault or your ebook collections with the drive.
- A drive you built yourself is not a CC0 work: only the repository's original code and content are CC0-1.0.

## Machine-readable list

| File | Purpose |
|---|---|
| `scripts/SurvivalOnAStick.SuggestedContent.json` | the supplied + optional entries (id, manifest ids, why, suggested content, actions) |
| `scripts/Get-SurvivalOnAStickMissingContent.ps1` | read-only report: joins the manifest with the list above and prints every section of this page with the current paths and items |
