# Offline Maps, Radio Programming, First Aid/Planning, and Language Docs

Status: **maps viewer built and browser-tested; repo-authored docs staged via manifest; CHIRP pinned (official download blocked by Cloudflare at pin time); regional map selection, radio hardware testing, and content review remain.**

Related: [architecture.md](architecture.md) · [payload.md](payload.md) · [../THIRD_PARTY.md](../THIRD_PARTY.md) · `content/` in the repository

## 1. Offline Maps

### Decision: MapLibre + PMTiles (with Organic Maps for phones)

| Option | Verdict |
|---|---|
| **MapLibre GL JS + PMTiles / Protomaps Basemap** | **Chosen.** Open-source renderer (BSD-3), single-file vector basemap, works from a plain folder over a tiny local HTTP server, no database or server install. Runs in any modern desktop browser offline. |
| Leaflet + raster tiles | Simpler but raster tiles are bulkier and lose sharpness; no vector styling; weaker choice for offline. |
| Organic Maps (Android/iOS) | **Added for phones** (`/Mobile/OrganicMaps-*.apk`, see [mobile-apps.md](mobile-apps.md)). Fully offline vector maps and search; user downloads regions in-app while online. |
| QGIS / Marble / desktop GIS | Powerful but heavy and overkill for a reference map; not a quick double-click viewer. |
| OSMAnd / Komoot / commercial apps | Android alternatives; Organic Maps is FOSS (Apache-2.0) and focused on offline use. |

MapLibre is **not** "the map data" — it is the renderer. The modern pairing is **MapLibre GL JS + PMTiles**, with basemap tiles from **Protomaps Basemap** (OpenStreetMap-derived, ODbL produced work). That is why this is better than the older "Leaflet + downloaded raster tiles" pattern.

### What is in `/Maps`

| File/folder | Purpose |
|---|---|
| `Start-Maps.cmd` / `Start-Maps.ps1` | Starts a tiny `127.0.0.1` static server with HTTP Range support and opens the viewer. No install or admin rights. |
| `index.html` | Offline MapLibre viewer: pan/zoom, scale bar, cursor lat/lon, zoom level, attribution. |
| `world_z5.pmtiles` | World overview from Protomaps Basemap build `20261223`, `--maxzoom=5` (~14.4 MB, zoom 0–5). |
| `vendor/maplibre/` | MapLibre GL JS 6.23.1 (`maplibre-gl.mjs`, worker, CSS) + BSD-3 license. |
| `vendor/pmtiles/` | PMTiles JS 4.5.0 (`pmtiles.js`) + BSD-3 license. |
| `vendor/basemaps/` | `@protomaps/basemaps` 5.7.2 styles (`basemaps.js`) + BSD-3 license. |
| `tools/go-pmtiles...zip` | pmtiles CLI 1.31.2 for creating regional extracts (in manifest; not required to view maps). |
| `../Mobile/OrganicMaps-*.apk` | Organic Maps Android app for offline phone maps (lives in the `/Mobile` pack). |

### Add a regional (street-detail) map

The world file is intentionally coarse. Before the drive goes offline, create regional extracts while online:

```powershell
# Requires pmtiles.exe (download go-pmtiles from GitHub or use /Maps/tools zip)
.\scripts\New-SurvivalOnAStickMap.ps1 -Name my_city -BBox "minLon,minLat,maxLon,maxLat" -MaxZoom 12 -Apply
# or an overview with more detail:
.\scripts\New-SurvivalOnAStickMap.ps1 -Name region_z8 -BBox "..." -MaxZoom 8 -Apply
```

- Source: `https://build.protomaps.com/20261223.pmtiles` (check <https://maps.protomaps.com/builds/> for newer builds).
- Bounding box helper: <https://bboxfinder.com>.
- Each extra zoom level roughly doubles size. A city at `--maxzoom=12` can be tens to hundreds of MB; a state/country at z8–10 is larger still.
- Copy the resulting `.pmtiles` into `/Maps` and change the `pmtiles://` URL in `index.html` (or replace `world_z5.pmtiles`).
- `New-SurvivalOnAStickMap.ps1` prints a manifest entry JSON snippet (`status: local`) so the file is checksum-tracked and copied by `Install-SurvivalOnAStickPayload.ps1`.

### Viewer limitations / notes

- The current style uses the **unlabelled** Protomaps layers to keep the drive self-contained (no font/glyph assets). To add place labels, download Protomaps `basemaps-assets` fonts/sprites and use `basemaps.layers('protomaps', flavor, { lang: 'en' })` with local `glyphs`/`sprite` URLs.
- MapLibre GL JS needs WebGL2 (modern desktop browser). The local server binds to `127.0.0.1` only; it does not expose the machine to the network.
- Tested in a Chromium browser: world map renders, attribution and controls present, cursor/zoom displays update, no network dependency.
- Optional phone use: install Organic Maps APK before an emergency and download regions inside the app. The APK and the other Android apps live in `/Mobile` (see [mobile-apps.md](mobile-apps.md)).

## 2. Baofeng Programmer and Radio Load Files (`/Radio`)

### Software

- **CHIRP-next** — free/open-source (GPL-3.0) radio programmer supporting Baofeng UV-5R family and many others.
- Manifest item: `chirp-windows` → `/Radio/CHIRP/chirp-20261225-win64.zip` (Windows standalone, ~29 MB).
- Official download page: <https://www.chirpmyradio.com/projects/chirp/wiki/Download>. At pin time the archive host returned Cloudflare 403 to automated requests, so the manifest entry is `pinned-no-checksum`; download it through a browser and record the SHA-256 (or use a newer dated build).
- Windows may need the Microsoft Visual C++ Redistributable if a DLL error appears.
- Cable drivers: CH340 or CP210x USB-serial drivers (may already be in `/ESP32/drivers`); use a **data** cable, not a charge-only cable.

### Load files (`content/Radio` → `/Radio`)

| File | Contents | Transmit? |
|---|---|---|
| `chirp-channels-monitor.csv` | NOAA/Weatheradio 1–7 (162.400–162.550), MURS 1–5, FRS/GMRS frequency list, 2 m calling (146.520), 70 cm calling (446.000) | **No** — every memory has `Duplex=off` (receive only) |
| `chirp-channels-frs-murs.csv` | MURS 1–5 and FRS 1–22 simplex memories | Simplex TX — only where FRS/MURS rules apply (US licence-free, power/antenna rules; verify local law) |
| `CHIRP-Guide.html` | Step-by-step CHIRP workflow, backup, upload, cable/radio notes | — |

CSV header matches CHIRP's `CSV_FORMAT` (`Location,Name,Frequency,Duplex,Offset,Tone,rToneFreq,cToneFreq,DtcsCode,DtcsPolarity,RxDtcsCode,CrossMode,Mode,TStep,Skip,Power,Comment,URCALL,RPT1CALL,RPT2CALL,DVCODE`).

### Legal/safety boundaries

- NOAA/weather channels are **receive-only**; do not transmit on them.
- Do not transmit on public-safety, business, or other frequencies without authorisation.
- In the US: FRS and MURS are licence-free with rules; GMRS requires an FCC licence; amateur radio requires an amateur licence. Other countries have different rules — check your national regulator.
- Add local frequencies only when authorised, or keep them receive-only (`Duplex=off`).
- No radio hardware was programmed during validation; test CHIRP CSV import and a real upload to a radio before relying on it.

## 3. First Aid Cards, Planning Aids, Language Translation Document (`/Docs`)

All three are repo-authored, printable HTML (CC0-1.0), staged via manifest `status: repo`, and copied to `/Docs`:

| File | What it is |
|---|---|
| `FirstAidCards.html` | 15 quick-reference cards (emergency basics, adult CPR/AED, choking, severe bleeding, shock, burns, fractures/sprains, head/spinal injury, heat illness, hypothermia/frostbite, poisoning, anaphylaxis, seizure, drowning, treating water). Includes disclaimers, local emergency-number blanks, and a note that it is not a substitute for training or professional care. |
| `PlanningAids.html` | Household plan worksheet (contacts, out-of-area contact, meeting places, school/childcare), household needs table, 72-hour kit checklist, evacuation readiness, shelter-in-place/power-outage checklist, important-documents register, review log. |
| `EmergencyPhrases.html` | Emergency phrase table in English, Spanish, Portuguese, French, and German, plus a blank local-language column and a line for personal details; includes phrases for rescuers and people needing help. |

### Important caveats

- **First aid content** is original concise summaries of widely taught public guidance and must be reviewed/validated against current local protocols and official sources (WHO, IFRC, AHA, Red Cross, Stop the Bleed) before relying on it. It is not medical advice.
- **Translations** are common everyday forms and may vary by region; have a fluent speaker review before use. For medical/emergency communication, use professional interpreters or local services when available.
- The Kiwix library `/Kiwix` (Wiktionary, Wikivoyage, Wikipedia, Medical Library) complements these docs for deeper reference. Note that the Medical Library ZIM is a set of PDF books with no search index — use the NHS Medicines ZIM in `/FieldOps` for searchable drug reference.
- **What is actually on the drive (2026-12-29):** `wikipedia_en_all_maxi_2026-08.zim` (118.7 GiB, 21.6 million articles, searchable — the whole of Wikipedia), `zimgit-medicine_en_2024-08.zim` (Medical Library, 12 PDFs, browse only), `ifixit_en_all_2025-12.zim` in `/Bench` (103,480 repair guides, searchable), the NHS Medicines ZIM and seven Stack Exchange ZIMs (searchable), and the operator's own ebook collections under `/Docs/Books` (675 .mobi/.epub files — see `/Docs/Books.html`; personal copies, not redistributable). The full ZIM index table is in [payload.md](payload.md).
- Printing: each HTML has print CSS; print on A4/Letter and keep a paper copy in the go-bag.

## 4. Payload Pipeline Support

- `scripts/Get-SurvivalOnAStickPayload.ps1` now handles:
  - `status: repo` — copies repo-authored files from `content/` into `payload/staging/<folder>/<fileName>`, verifying manifest SHA-256.
  - `status: local` — verifies pre-generated local assets already in staging (e.g. `world_z5.pmtiles`); never downloads.
- `scripts/Install-SurvivalOnAStickPayload.ps1` copies `pinned`, `pinned-no-checksum`, `repo`, and `local` items to the drive.
- `scripts/Test-SurvivalOnAStickWriteVerification.ps1` expects the new top-level folders `Docs`, `Maps`, and `Radio` in addition to the original folders.
- `scripts/New-SurvivalOnAStickMap.ps1` creates regional PMTiles extracts into staging (dry-run by default; `-Apply` to fetch).
- Manifest validation tests cover repo source existence/hashes, local items, and the new folder list.

## 5. Remaining Work

1. Operator chooses regional map bounding boxes / zoom levels and runs `New-SurvivalOnAStickMap.ps1`; copy the resulting `.pmtiles` and add the printed manifest entry.
2. Download CHIRP-next through a browser (official archive blocked automated download), record SHA-256, and test CHIRP import + a real Baofeng upload.
3. Review first aid cards and translations with a qualified/fluent reviewer; adjust to local practice/languages.
4. Optional: add Protomaps fonts/sprites for place labels in the viewer.
5. Optional: add local emergency frequencies to the monitor list (receive-only unless authorised).
6. Rehearse the new `/Docs`, `/Maps`, `/Radio` folders in the Stage 7 VM and verify `Test-SurvivalOnAStickWriteVerification` passes with the new expected folders.
7. Rehearse `/Mobile` on a real Android phone/tablet via USB-OTG (install the APKs, open a ZIM and a PDF, download an Organic Maps region) — see [mobile-apps.md](mobile-apps.md).
