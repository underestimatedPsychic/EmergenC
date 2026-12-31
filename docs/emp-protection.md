# EMP & Solar Storm Protection — `/FieldOps/EMP`

Status: **authored and pinned (2026-12-27)** — three HTML pages, one CSV template and two US Government PDFs. Not yet rehearsed on a target drive/VM. Register: [payload.md](payload.md). Licences: [THIRD_PARTY.md](../THIRD_PARTY.md).

## Why

The drive, the laptop that reads it, the radios, the Arduino/ESP32 spares and the solar electronics are exactly the things a high-altitude electromagnetic pulse (HEMP) or a severe solar storm puts at risk — and the operator needs instructions that work when the internet, the grid and possibly a good deal of the local electronics are gone. The pack is deliberately *operational*: what to store, where, how to test it, what to do before/during/after, and how to verify the drive afterwards.

No EMP-related ZIM exists in the Kiwix catalogue (searched 2026-12-27: 0 results for "electromagnetic pulse", "solar storm", "space weather", "faraday"), so the pack is authored content plus two public-domain references.

## What was added

| Item | Where | Notes |
|---|---|---|
| `README.html` | `content/FieldOps/EMP/` | Folder index: what is here, quick start, container options at a glance, related pages, caveats |
| `EMP-Protection.html` | `content/FieldOps/EMP/` | The full guide (11 sections, 7 tables): threat model (E1/E2/E3, CME/solar storms, lightning); the three rules (shield / disconnect / redundancy); Faraday containers that work and the ones that only look like they do; build checklist (bare metal at seams, desiccant, floating — no ground wire, no cable leaving the box); testing (phone call + weather-radio test + two-radio test) and how to read the results; device-by-device guidance for this kit (drive + backup, laptop, radios and antennas, Arduino/ESP32, solar/power, phones/power banks, printers, vehicles); routine / elevated-threat / during / after checklists; drive verification with `Get-FileHash` against `MANIFEST.sha256`; NOAA G-scale table; myths; limits and standards; sources |
| `EMP-Quick-Cards.html` | `content/FieldOps/EMP/` | 8 printable cards (print-friendly grid, same format as `Docs/FirstAidCards.html`): threats in 30 seconds, the three rules, is my container any good, container test (2 minutes), elevated threat — do now, during and after, what goes in the box, verify the drive. Fill-in lines for container locations and local weather-radio frequency |
| `EMP-container-test-log.csv` | `content/FieldOps/EMP/` | Test log template: date, container id/description, method, station/signal, frequency, open/closed result, pass, notes (3 example rows) |
| `cisa-emp-protection-resilience-guidelines-2019.pdf` | `FieldOps/EMP` (pinned) | CISA (US DHS), *Electromagnetic Pulse (EMP) Protection and Resilience Guidelines for Critical Infrastructure and Equipment*, Feb 2019 — 6.7 MB. Protection levels 1–4, SPDs, shielding, grounding. SHA-256 computed at pin (`6cc16f4c…88ba`) |
| `emp-commission-report-critical-national-infrastructures-2008.pdf` | `FieldOps/EMP` (pinned) | *Report of the Commission to Assess the Threat to the United States from Electromagnetic Pulse (EMP) Attack — Critical National Infrastructures*, 2008 (US GPO) — 7.3 MB. SHA-256 computed at pin (`7a40e119…5d81`) |

`content/FieldOps/README.html` links the new folder (row in the "What is on this drive" table, quick-start entry, caveat).

Totals: ~14 MB of PDFs (pinned, `checksumSource: computed-at-pin`, no update check) and ~45 KB of authored content (CC0-1.0).

## Threat coverage (operator's choice: HEMP + solar storms + everyday surges)

- **E1** (ns–µs): fast field coupling into antennas, cables and traces → damaged semiconductors.
- **E2** (µs–ms): lightning-like; comes in along mains/phone/data cables.
- **E3** (s–min): geomagnetic disturbance driving quasi-DC into long conductors → grid outage for days to weeks.
- **Severe solar storms**: natural E3 plus HF blackouts and GPS degradation; hours-to-days warning.
- **Lightning / ordinary surges**: local and frequent; unplug; surge strips help a little.

The guide is explicit that a nuclear EMP arrives with a nuclear detonation and that **shielding protects equipment, not people**: follow official instructions in a real event.

## Installation and use

Same flow as the rest of the payload:

```powershell
.\scripts\Get-SurvivalOnAStickPayload.ps1 -ItemId fieldops-emp-readme,fieldops-emp-protection,fieldops-emp-quick-cards,fieldops-emp-container-test-log,fieldops-emp-cisa-guidelines,fieldops-emp-commission-report -Download
.\scripts\Install-SurvivalOnAStickPayload.ps1 -DriveLetter E -Apply
.\scripts\New-SurvivalOnAStickManifest.ps1 -Root E:\
.\scripts\Test-SurvivalOnAStickWriteVerification.ps1 -DriveLetter E
```

On the drive: `/FieldOps/EMP/README.html` is the entry point; open the PDFs with SumatraPDF (`/Apps`); print `EMP-Quick-Cards.html` and keep the cards **outside** the shield. The local docs index (`mcp-docs-server.py`, `FieldOps` corpus) indexes the three HTML pages automatically; the PDFs are not indexed (binary).

## Update checks

| Item(s) | `updateCheck` | Notes |
|---|---|---|
| `fieldops-emp-cisa-guidelines`, `fieldops-emp-commission-report` | none | Static US Government PDFs; SHA-256 computed at pin. Listed under "Manual/no update check" in `Update-SurvivalOnAStickAll.ps1` |
| `fieldops-emp-*` repo items | none | Changed by editing `content/FieldOps/EMP/` and re-staging with `Get-SurvivalOnAStickPayload.ps1` |

## Decisions and caveats

- **No Kiwix ZIM** was available for EMP/space weather; the authored guide carries the operator-facing content, the two public-domain PDFs carry the authoritative background.
- **Licences:** both PDFs are US Government publications, public domain in the US per 17 U.S.C. §105 (recorded in `THIRD_PARTY.md`; verify before redistribution outside the US). Authored pages are CC0-1.0.
- **Not certified:** no improvised container meets MIL-STD-188-125-1 or IEC 61000-5-10; the standards are referenced in the guide but not shipped (copyright / procurement).
- **Tests are qualitative:** the phone and weather-radio checks catch obvious leaks (painted seams, uncompressed rubber gaskets, a cable left in) and nothing more; the guide says so explicitly.
- **Grounding:** the guide tells you to leave portable containers floating (no earth wire); a shield room is a professional design job.
- **Sizing:** ~14 MB total, inside the pruning rule (small, high-signal references).
- **Operator actions:** the cards assume the operator has acquired and tested a container; the guide's routine checklist is the part to do *now*.

## Validation

- Manifest: 201 items (4 new repo items + 2 pinned PDFs), `fieldops-readme` hash refreshed; Pester 65 passing.
- Both PDFs downloaded to staging, identified by their title text (not just file name), SHA-256 recorded; see payload register.
- `EMP-Protection.html`, `EMP-Quick-Cards.html`, `EMP/README.html` and the updated `FieldOps/README.html` loaded in a browser over a local http server: headings, tables, print cards and links render; only the expected `favicon.ico` 404 in the console.
