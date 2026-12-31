# Domain Packs — `/Comms`, `/Bench`, `/Power`, `/Mobility`, `/FieldOps`, `/Docs/Index`, `/Vault` + `/Recovery`

Status: **pinned, staged, authored, and validated (2026-12-27)** — 11 Kiwix ZIM packs, 9 Meshtastic firmware files, 26 RFC files, 26 repo-authored field-guide/template files (22 domain + 4 EMP), one operator-supplied vault entry, and the `/FieldOps/EMP` sub-pack with two US Government PDFs. Not yet rehearsed on a target drive/VM. Register: [payload.md](payload.md). Licenses: [THIRD_PARTY.md](../THIRD_PARTY.md). EMP detail: [emp-protection.md](emp-protection.md).

## Why

The earlier slices cover booting, offline AI, coding, Kiwix reference, maps, survival references and 3D printing. These six packs add the **operational glue** that keeps them working without the internet: radio/RF guidance and firmware, bench-repair references, power/solar/thermal sizing, vehicle/bike maintenance, water/sanitation/food/medical field operations, and a machine-searchable documentation index plus non-sensitive continuity runbooks.

## What was added

| Folder | ZIM packs (Kiwix) | Authored (CC0) | Other pinned downloads |
|---|---|---|---|
| `/Comms` | Amateur Radio Q&A 73.5 MB | `README.html`, `Comms-Reference.html` (band plans, calling frequencies, APRS/Winlink/Meshtastic cheat sheets, antenna/connector notes, firmware/codeplug backup, RF safety), `Antenna-Calculator.html`, `radio-inventory.csv` | Meshtastic firmware v2.7.26.54e0d8d: 8 per-chip zips + release JSON (~260 MB) in `Comms/Meshtastic/` |
| `/Bench` | Arduino Q&A 247.6 MB, Raspberry Pi Q&A 284.7 MB | `README.html`, `Pinouts-Datasheets.html` (regulators, op-amps/555, transistors/MOSFETs, diodes, marking codes, MCU pin maps, connector pinouts, logic/bus rules), `Bench-HowTo.html` (multimeter & oscilloscope cards, soldering/desoldering, power-rail triage tree, component testing) | — |
| `/Power` | — | `README.html`, `Power-Reference.html` (load table, solar sizing, battery chemistry/charging, inverters/transfer/generators, wire gauge/fusing, thermal/cooling), `Circuit-Calc.html` (voltage-drop, solar/battery sizing, runtime, load inventory calculators), `generator-fuel-log.csv` | — |
| `/Mobility` | Motor Vehicle Mechanics Q&A 325.8 MB, Bicycles Q&A 476.1 MB | `README.html`, `Mobility-Reference.html` (pre-trip checks, torque tables, fluids/capacities, service intervals, roadside procedures, OBD-II overview, GPX/MBTiles route notes), `OBD-II-Codes.html` (~130 common generic codes with search filter), `service-log.csv` | — |
| `/FieldOps` | NHS Medicines A to Z 14.6 MB, Water Treatment Library 20 MB, Food for Preppers 93.3 MB, USDA Guide to Home Canning 18.9 MB, Medical Sciences Q&A 57.8 MB, The Great Outdoors Q&A 135.3 MB | `README.html`, `Water-Treatment.html` (methods, chlorine dosing calculator, container hygiene), `FieldOps-Reference.html` (sanitation/hygiene, food storage/preservation, ration calculator, medical decision aids, medicine notes), `med-list-template.csv` | — |
| `/FieldOps/EMP` | — | `README.html`, `EMP-Protection.html` (threat model E1/E2/E3 + solar storms + lightning, the three rules, Faraday containers, build/test procedures, device-by-device kit guidance, before/during/after checklists, drive verification, NOAA G-scale, myths, limits, sources), `EMP-Quick-Cards.html` (8 printable cards), `EMP-container-test-log.csv` | CISA *EMP Protection and Resilience Guidelines* (2019, 6.7 MB) + EMP Commission *Critical National Infrastructures* (2008, 7.3 MB) — US Government PDFs, public domain; see [emp-protection.md](emp-protection.md) |
| `/Docs/Index` | — | `README.md` (index instructions, corpora, provenance) | 25 plain-text RFCs + `rfc-index.txt` (~5 MB) under `Docs/Index/rfc/` |
| `/Recovery` | — | `Restore-Runbook.md`, `Continuity-Plan.md` (non-sensitive: vault contents checklist, off-drive backup pointers, maintenance routine) | — |
| `/Vault` | — | — | One `operator-supplied` manifest entry (`SurvivalOnAStick-Vault.hc`); the area-encrypted container itself is never stored in the repo |

Totals: ~2.0 GB of new downloads (1.74 GB ZIM packs, ~260 MB Meshtastic firmware, ~5 MB RFCs, ~14 MB EMP PDFs) plus ~265 KB of authored HTML/markdown/CSV.

### Pruning rule compliance

- Everything added beyond Wikipedia/WikiMed, core models and ISOs is small, high-signal text/PDF/ZIM: each ZIM is 15&ndash;476 MB; nothing here approaches the multi-GB items (Wikipedia 119 GB, ISOs, models).
- **Static vs mutable:** pinned archives (ZIMs, firmware, RFCs) and authored field guides live in read-only folders covered by `MANIFEST.sha256`; operator scratch data (GPX tracks, logs, inventory CSVs, med lists) live in isolated subfolders / their own CSV files so verification of fixed files stays deterministic. The ZIMs' update checks are explicit (`updateCheck` urlRegex), so refreshes are deliberate (via `Update-SurvivalOnAStickAll.ps1`), not churn.
- The electronics Stack Exchange ZIM (4.0 GB) was **intentionally excluded**; Arduino/Raspberry Pi Q&A cover bench questions at ~0.5 GB total.

## Inventory (pinned 2026-12-27)

### Kiwix ZIM packs (all `pinned`, checksumSource `publisher` — SHA-256 matched the published `.sha256` sidecar)

| id | Folder | File | Version | Size |
|---|---|---|---|---:|
| `comms-ham-radio-se` | Comms | `ham.stackexchange.com_en_all_2026-10.zim` | 2026-10 | 73.5 MB |
| `mobility-mechanics-se` | Mobility | `mechanics.stackexchange.com_en_all_2026-10.zim` | 2026-10 | 325.8 MB |
| `mobility-bicycles-se` | Mobility | `bicycles.stackexchange.com_en_all_2026-10.zim` | 2026-10 | 476.1 MB |
| `bench-arduino-se` | Bench | `arduino.stackexchange.com_en_all_2026-10.zim` | 2026-10 | 247.6 MB |
| `bench-raspberrypi-se` | Bench | `raspberrypi.stackexchange.com_en_all_2026-10.zim` | 2026-10 | 284.7 MB |
| `fieldops-nhs-medicines` | FieldOps | `nhs.uk_en_medicines_2026-09b.zim` | 2026-09b | 14.6 MB |
| `fieldops-water-zim` | FieldOps | `zimgit-water_en_2024-08.zim` | 2024-08 | 20.0 MB |
| `fieldops-food-prep-zim` | FieldOps | `zimgit-food-preparation_en_2025-04.zim` | 2025-04 | 93.3 MB |
| `fieldops-usda-canning` | FieldOps | `usda-2015_en_2025-04.zim` | 2025-04 | 18.9 MB |
| `fieldops-medicalsciences-se` | FieldOps | `medicalsciences.stackexchange.com_en_all_2026-10.zim` | 2026-10 | 57.8 MB |
| `fieldops-outdoors-se` | FieldOps | `outdoors.stackexchange.com_en_all_2026-10.zim` | 2026-10 | 135.3 MB |

Each carries a directory-listing `urlRegex` update check against `https://download.kiwix.org/zim/<dir>/` (so newer ZIM dates surface in `Update-SurvivalOnAStickAll.ps1 -CheckOnly`). Open any of them in Kiwix Desktop (`/Kiwix`).

### Meshtastic firmware (`Comms/Meshtastic/`, `pinned`, checksumSource `computed-at-pin`)

`comms-meshtastic-firmware-{esp32,esp32c3,esp32c6,esp32s3,nrf52840,rp2040,rp2350,stm32}` and `comms-meshtastic-firmware-manifest` — official release `v2.7.26.54e0d8d` assets from `meshtastic/firmware` (GPL-3.0), each with a per-chip GitHub `updateCheck`. Radio-specific config backups remain operator-supplied (see `Comms-Reference.html` §7).

### RFC corpus (`Docs/Index/rfc/`, `pinned`, checksumSource `computed-at-pin`)

`docs-rfc-index` (`rfc-index.txt`) plus `docs-rfc-{768,791,792,793,826,854,1034,1035,1180,1918,2131,2132,2460,3339,3550,3986,4122,5321,5322,7252,8446,9110,9111,9112,9293}` — core Internet/network RFCs: UDP, IPv4, ICMP, TCP (793 + 9293), ARP, Telnet, DNS, TCP/IP tutorial, private addresses, DHCP, IPv6, date/time, RTP, URI, UUID, SMTP, message format, CoAP, TLS 1.3, HTTP semantics/caching/1.1. Text from https://www.rfc-editor.org/rfc/.

### Authored field guides (repo items, CC0-1.0)

22 files: `Comms/` (README, Comms-Reference, Antenna-Calculator, radio-inventory.csv), `Bench/` (README, Pinouts-Datasheets, Bench-HowTo), `Power/` (README, Power-Reference, Circuit-Calc, generator-fuel-log.csv), `Mobility/` (README, Mobility-Reference, OBD-II-Codes, service-log.csv), `FieldOps/` (README, Water-Treatment, FieldOps-Reference, med-list-template.csv), `Docs/Index/README.md`, `Recovery/Restore-Runbook.md`, `Recovery/Continuity-Plan.md`.

### EMP sub-pack (`/FieldOps/EMP`) — added 2026-12-27

4 authored files (`README.html`, `EMP-Protection.html`, `EMP-Quick-Cards.html`, `EMP-container-test-log.csv`) plus two pinned public-domain US Government PDFs (CISA 2019 guidelines; EMP Commission 2008 report). Full write-up: [emp-protection.md](emp-protection.md).

## Installation and use

Same flow as the rest of the payload:

```powershell
.\scripts\Get-SurvivalOnAStickPayload.ps1 -Download                 # all pinned items, or pass exact -ItemId values (no wildcards)
.\scripts\Install-SurvivalOnAStickPayload.ps1 -DriveLetter E -Apply  # copies archives, ZIMs, RFCs, and repo-authored files
.\scripts\New-SurvivalOnAStickManifest.ps1 -Root E:\
.\scripts\Test-SurvivalOnAStickWriteVerification.ps1 -DriveLetter E   # now expects Comms, Bench, Power, Mobility, FieldOps too
```

On the drive, each new domain folder has a `README.html` index that links to its reference pages and describes what's included. The interactive tools (`Antenna-Calculator.html`, `Circuit-Calc.html`, `Water-Treatment.html` dosing, `FieldOps-Reference.html` ration calculator, `OBD-II-Codes.html` filter) run fully in the browser with no network.

## Local index (RAG / MCP)

`content/Dev/Reference/rag/mcp-docs-server.py` (v1.1.0) now indexes:

- the existing `/Dev/Reference` corpora (`tldr`, `PowerShell-docs`, `Python-Doc`);
- `Docs/Index/rfc` (corpus `rfc`);
- the authored folders `Docs`, `Comms`, `Bench`, `Power`, `Mobility`, `FieldOps`, `Recovery`, `Printing` (HTML is converted to text with h1&ndash;h3 headings preserved, scripts/styles stripped).

The SQLite FTS5 index (`docs-index.sqlite`) stores an index version; when missing or outdated it is rebuilt automatically, or run `python mcp-docs-server.py --rebuild-index`. Nothing is downloaded; no embeddings required (bm25 ranking).

## Update checks

| Item(s) | `updateCheck` | Notes |
|---|---|---|
| `comms-ham-radio-se`, `mobility-*-se`, `bench-*-se`, `fieldops-*-se`, `fieldops-nhs-medicines`, `fieldops-*-zim`, `fieldops-usda-canning` | `urlRegex` on `https://download.kiwix.org/zim/<dir>/` | The pattern captures the date from the plain dated file name (same style as the Wikipedia check), e.g. `ham\.stackexchange\.com_en_all_(?<v>\d{4}-\d{2}[a-z]?)\.zim`; the latest date wins and the URL is rebuilt from `urlTemplate`. |
| `comms-meshtastic-firmware-*` | `github` `meshtastic/firmware`, `tagPattern` `^v[\w.]+$`, per-chip `assetPattern` `^firmware-<chip>-[\w.]+\.zip$` | Patterns allow the tag's build-hash suffix, which is kept in `version` (e.g. `2.7.26.54e0d8d`). A same-base new nightly can sort before the current hash and be missed until a later release — check the GitHub releases page if you want the very latest nightly. |
| `docs-rfc-*` | none | Static documents; the corpus only grows on demand. |
| repo-authored guides | none | Changed by editing `content/` and re-running `Get-SurvivalOnAStickPayload.ps1` (`repo` items re-staged with verified hashes). |

## Decisions and caveats

- **Why the Stack Exchange ZIMs?** They are the highest-signal, compact Q&A corpora on Kiwix for ham radio, vehicles, bicycles, Arduino, Raspberry Pi, outdoors and medical sciences (CC-BY-SA-4.0 with attribution).
- **Excluded:** Electronics Q&A (4.0 GB — exceeds the pruning rule; can be added later by a single manifest entry), TED talk ZIMs and other multi-GB media packs.
- **Licensing:** Stack Exchange content is CC-BY-SA-4.0; NHS content is under OGL-3.0/crown copyright (verify before redistribution); zimgit aggregates carry mixed underlying licenses (marked "verify at download"); USDA is public domain; RFCs are IETF Trust/RFC Editor. Authored guides are CC0-1.0. Records are in `THIRD_PARTY.md`.
- **Medical content is dated reference only** — the `/FieldOps` pages carry a disclaimer and point to clinical care / local emergency numbers; the NHS Medicines ZIM is a snapshot and may not match local formularies. Do not rely on it for dosing decisions without checking the product label/clinician.
- **Frequencies and legal rules** differ by country/licence; the Comms pages state US values for orientation and tell the reader to verify locally.
- **Voltage drop / torque / fluid / interval tables** are planning ranges; the vehicle/power-equipment manual and local electrical codes override them.
- **Water dosing** depends on the chlorine percentage printed on the bleach bottle; the calculator asks for it and warns about plain bleach only.
- **Vault:** the encrypted container is `operator-supplied`; the drive repo contains only a manifest placeholder plus *non-sensitive* runbooks/checklists. Never commit vault contents, passphrases, serials or personal data (the privacy guard enforces some of this).
- **Size:** ~2.0 GB download adds to the ~165–191 GB used estimate → ~167–193 GB; still well within the 1 TB drive with 15–20 % headroom.
