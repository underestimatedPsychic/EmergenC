# Torrents — `/Torrents` BitTorrent Client, Legal Magnets and Guide

Status: **pinned, authored, and validated (2026-12-27)** — two portable torrent clients (qBittorrent Portable 5.3.2, aria2 1.37.0), five repo-authored files, and a catalogue of 36 verified legal torrents with magnets computed from the publishers' own `.torrent` files. Not yet rehearsed on a target drive/VM. Register: [payload.md](payload.md). Licences: [THIRD_PARTY.md](../THIRD_PARTY.md).

## Why

Offline-first content still has to be *obtained* while there is some connectivity. BitTorrent is the cheapest way to fetch very large public-domain and openly licensed datasets (Kiwix ZIMs, Linux ISOs, OpenStreetMap planet, Wikipedia dumps, Internet Archive items) and to help seed them to others when bandwidth is scarce. The pack gives the drive a working, portable BitTorrent client and a curated, legally clean list of starting points — not a search engine for copyrighted material.

## What was added

| Item | Where | Notes |
|---|---|---|
| `README.html` | `content/Torrents/` | Folder index: what is on the drive, quick start (GUI and CLI), mapping downloaded file types to drive folders, seeding/bandwidth/space rules, legal-source pointers, security notes, snapshot details |
| `Legal-Torrents.html` | `content/Torrents/` | Filterable catalogue of 36 legal torrents in five sections (Kiwix ZIMs, Linux/BSD ISOs, OpenStreetMap, Wikipedia data dumps, Internet Archive); each row has name, version, size, licence, magnet link, `.torrent` link, source page, infohash and notes |
| `legal-torrents.csv` | `content/Torrents/` | Machine-readable copy: `id, category, name, version, size, sizeBytes, license, sourcePage, torrentUrl, infohash, magnet, notes` |
| `Start-Torrents.cmd` | `content/Torrents/` | Launches `qBittorrent\qBittorrentPortable.exe` (passes an optional magnet/`.torrent` argument through) |
| `Get-Torrent.cmd` | `content/Torrents/` | aria2 wrapper: `Get-Torrent.cmd "<magnet-or-url>" [aria2 options]`, saves into `/Torrents/Downloads`, seeds to ratio 1.0 by default |
| `qBittorrent\` | `Torrents` (pinned) | qBittorrent Portable 5.3.2 from PortableApps.com, 19 MB download / 49 MB installed. Install types: `paf`; launch `qBittorrentPortable.exe`; profile stays on the drive |
| `aria2\` | `Torrents` (pinned) | aria2 1.37.0 Windows x64 build, 2.4 MB download. Install types: `zip` (`stripRoot`); launch `aria2c.exe` |

Totals: ~21 MB of client downloads (~52 MB installed) and ~76 KB of authored content (CC0-1.0). The catalogue itself bundles no torrent files or copyrighted content.

## Catalogue (36 verified legal torrents)

| Section | Count | Examples | Licence notes |
|---|---:|---|---|
| Kiwix ZIM | 20 | Wikipedia EN maxi/nopic/mini (2026-12 / 2026-06 / 2026-09), Wikivoyage, Wiktionary, Wikibooks, Gutenberg, WikiMed, water/food/USDA/NHS, seven Stack Exchange ZIMs | Wikimedia CC BY-SA 4.0 / GFDL; Stack Exchange CC BY-SA 4.0; USDA public domain; zimgit/NHS entries "verify at download" |
| Linux / BSD ISOs | 7 | Linux Mint 22.3 XFCE, Ubuntu 24.04.5.1 Desktop, Debian 13.8.0 netinst + DVD-1, Fedora 45 Workstation, Kali 2026.4 installer, Arch 2026.12.01 | Free-software licences; verify publisher checksums/GPG after download |
| Maps & geodata | 1 | OpenStreetMap planet PBF (`planet-latest`) | ODbL 1.0 (OpenStreetMap contributors) |
| Wikipedia data dumps | 2 | enwiki 2026-10-01 multistream XML dump (26.9 GB) + multistream index (285 MB) via Academic Torrents | CC BY-SA 4.0 / GFDL; unofficial torrents — verify SHA-1 against dumps.wikimedia.org |
| Internet Archive | 6 | Prelinger films (*About Bananas*, *Duck and Cover*), LibriVox audiobooks (*The Art of War*, *Alice in Wonderland*, *Sherlock Holmes*), *Amusements in Mathematics* (Gutenberg) | Public domain (verify per item page) |

**How the magnets were verified:** for every entry with a `.torrent` URL, the script fetched the publisher's `.torrent` file, parsed the bencoded `info` dictionary, computed `infohash = SHA-1(raw info dict)` and built the magnet with `xt=urn:btih:<infohash>`, the torrent's `name` and its announce trackers. The Arch Linux entry uses the magnet published on `archlinux.org/releng/releases/` (the torrent page carries no direct `.torrent` link). Sizes are the sum of file lengths in the torrent metadata (binary units), so the maxi Wikipedia row shows 121.1 GB while Wikimedia's decimal listing for the dump shows 26.90 GB; both describe the same bytes.

## Installation and use

Same flow as the rest of the payload:

```powershell
.\scripts\Get-SurvivalOnAStickPayload.ps1 -ItemId torrents-readme,torrents-legal-catalogue,torrents-legal-catalogue-csv,torrents-start-launcher,torrents-get-helper -Download
.\scripts\Update-SurvivalOnAStickPortableTools.ps1 -Destination E:\Torrents -Folder Torrents -Apply
.\scripts\Install-SurvivalOnAStickPayload.ps1 -DriveLetter E -Apply
.\scripts\New-SurvivalOnAStickManifest.ps1 -Root E:\
.\scripts\Test-SurvivalOnAStickWriteVerification.ps1 -DriveLetter E   # expects the Torrents folder too
```

On the drive: `/Torrents/README.html` is the entry point; `/Torrents/Legal-Torrents.html` is the catalogue. qBittorrent Portable starts from `Start-Torrents.cmd`; `Get-Torrent.cmd "magnet:..."` drives aria2 from a terminal and saves to `/Torrents/Downloads`. Downloads are operator scratch: move verified files to their destination folder (ZIM → `/Kiwix`/domain folder, ISO → `/ISO`) and regenerate `MANIFEST.sha256` afterwards.

## Update checks

| Item(s) | `updateCheck` | Notes |
|---|---|---|
| `qbittorrent-portable` | `urlRegex` on `https://portableapps.com/apps/internet/qbittorrent_portable`, template `qBittorrentPortable_{v}.paf.exe` on `download2.portableapps.com` | PortableApps repackage of qBittorrent; publisher SHA-256 recorded at pin |
| `aria2-windows` | `github` `aria2/aria2`, asset pattern `^aria2-[\d.]+-win-64bit-build1\.zip$`, version strip `^release-` | SHA-256 computed at pin |
| `torrents-*` repo items | none | Changed by editing `content/Torrents/` and re-staging with `Get-SurvivalOnAStickPayload.ps1` |
| catalogue versions (inside the CSV/HTML) | none | Dated publisher content; refresh the list by re-fetching the publisher's `.torrent` (the source pages link the current files) |

## Decisions and caveats

- **Legal boundaries:** every catalogue entry points at a publisher's own torrent or an openly licensed/public-domain item. No copyrighted media/software/books are linked; the README states "legal use only" and tells the operator to verify licences and checksums. The list is a convenience snapshot, not legal advice.
- **Why qBittorrent Portable + aria2:** qBittorrent is the standard open-source GUI client and has a maintained PortableApps package (profile on the drive). aria2 is a tiny CLI downloader that also handles magnets/torrents and is useful for scripted fetching and the `Get-Torrent.cmd` wrapper. Transmission's Windows builds are MSI installers only; Tixati is freeware closed-source. Upstream qBittorrent publishes only Windows installers, so the PortableApps `.paf.exe` (publisher SHA-256) was used — the same pattern as LibreOffice/WinSCP/Wireshark in `/Apps`.
- **Magnet vs `.torrent`:** magnets rely on peers/trackers for metadata; `.torrent` links are included wherever the publisher offers them. Arch's official page publishes only a magnet (plus a ticketed torrent page); the magnet is listed.
- **Sizes:** the catalogue flags the very large entries (Wikipedia maxi 121 GB, Gutenberg ZIM 206 GB, OSM planet 90 GB, Wikipedia XML dump 25 GB) so the operator checks free space first. The drive should stay at ≤80–85 % full.
- **Offline behaviour:** BitTorrent needs a network connection to download or seed; the catalogue, README, client binaries and launchers all work offline, and the files already on the drive (ZIMs, ISOs, maps) are unaffected.
- **Security:** only curated publisher sources are listed; the README instructs verifying checksums and scanning downloads with the on-drive scanners before running anything.
- **Maintenance:** dated items (ZIMs, ISOs, dumps) change over time. Refresh by appending `.torrent` to a Kiwix ZIM URL, reading the distro torrent pages, or using the Internet Archive `_archive.torrent` convention — each new publisher `.torrent` gives the new infohash/magnet.
- **Pruning rule:** clients (~21 MB) and authored files (~76 KB) are small; the catalogue adds no payload bytes.

## Validation

- Manifest: 208 items (5 new repo items + 2 pinned clients); manifest Pester suite 70 passing (5 new Torrents tests).
- Both clients downloaded to gitignored `payload/cache`, SHA-256 computed; qBittorrent Portable SHA-256 `54110731…ebd68a4` matched the publisher's published value, aria2 `67d01530…28d9b288` computed at pin.
- `Update-SurvivalOnAStickPortableTools.ps1 -Folder Torrents -Destination <temp> -Apply` extracted both packages (`qBittorrent\qBittorrentPortable.exe` and `App\qBittorrent\qbittorrent.exe`; `aria2\aria2c.exe` reports 1.37.0), wrote `tools-manifest.json`; qBittorrent Portable launched from the temp install and was stopped; `Get-Torrent.cmd` printed usage and `--help`, `Start-Torrents.cmd` resolves the launcher path.
- `Get-SurvivalOnAStickPayload.ps1 -ItemId torrents-*` plan reports all five repo items `WouldStageRepo`; `Test-SurvivalOnAStickRepoPrivacy.ps1` passed.
- Every catalogue `.torrent` URL returned HTTP 200 and parsed during pinning (2026-12-27); all 36 infohashes/magnets were computed from those files.
- `Legal-Torrents.html` filter JS is self-contained (same pattern as `OBD-II-Codes.html`); offline browser rendering is pending the Stage 7 rehearsal (see [test-plan.md](test-plan.md) D17).
