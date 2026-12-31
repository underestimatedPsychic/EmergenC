# Survival on a Stick

> **Declaration:** This repository is the product of **agentic engineering / vibe coding** — an AI coding agent planned, wrote, and tested these files under little human direction and less review. Review the scripts yourself before running anything that touches a disk.

**Survival on a Stick** turns a USB drive into a portable offline data hub: a bootable **Ventoy + exFAT** volume you can open from Windows, Linux, macOS or Android, or boot into a live Windows or Linux environment on a machine that has no working system of its own. It arrives already carrying the reference library, software, tooling and field guides you would otherwise go online to find — the encyclopedia, the applications, the AI model, the compilers and the maps are all there, and every one of them works without a network connection.

Third-party software and content keep their own licences and are not re-hosted here: the scripts fetch each licensed item from its publisher as a separate, version-pinned, checksum-verified download, wherever redistribution is allowed. Anything the scripts cannot fetch — a Windows install ISO, the ebook collections, App Store apps — is listed in [docs/operator-supplied.md](docs/operator-supplied.md) with a suggested source and the steps to add it.

It is built for the day the network is not there — a power cut, a storm, a cell tower down, an air-gapped site, a week off the grid — and for machines that never had the internet in the first place. The drive also carries a **VeraCrypt** vault to secure personal and sensitive documents: encrypted, unmounted by default, and opened only with your passphrase.

## What's on the drive

| Area | What it gives you |
|---|---|
| **Reference library** | Wikipedia (21.6 M articles), iFixit repair guides, medicine, outdoors and water/food ZIM archives, RFCs, an ebook collection, first-aid cards, planning aids and a phrasebook |
| **Portable software** | 27 apps: LibreOffice, Calibre, Thorium, SumatraPDF, VLC, 7-Zip, KeePassXC, PuTTY, WinSCP, Sysinternals, Wireshark, TestDisk, Rufus, Everything and more |
| **AI** | `llama.cpp` with GGUF models — a small CPU model that runs on almost any machine, and a larger GPU model for a PC with a graphics card |
| **Coding** | VS Code, PowerShell, Python, Node.js, .NET, C/C++ (w64devkit + CMake), Git, Zeal docsets, an offline VSIX bundle and a local docs-search MCP server |
| **3D printing** | OpenSCAD + BOSL2, FreeCAD, OrcaSlicer, MeshLab, Blender, parametric OpenSCAD models and a printing field guide |
| **Microcontrollers** | ESP32 kit: `esptool`, MicroPython, Meshtastic firmware and a hardware BoM |
| **Radio** | Baofeng/CHIRP programming guide, ready-made channel lists, radio reference material and Meshtastic |
| **Maps** | Offline vector maps (MapLibre + PMTiles) served from the drive to any local browser |
| **Field packs** | Comms, electronics bench, power/solar, vehicle & bike, water treatment, EMP & solar-storm protection |
| **Networking** | WireGuard, OpenVPN, Tor, Nmap/Zenmap, Angry IP Scanner, WinMTR, iperf3, dnscrypt-proxy, Caddy, LocalSend |
| **Phones** | 11 Android APKs (Kiwix, Organic Maps, KOReader, KeePassDX, Meshtastic, LocalSend, PocketPal AI, …) and an iPhone/iPad guide |
| **Recovery** | Linux Mint and SystemRescue ISOs, a Windows repair/install ISO you supply yourself, VeraCrypt, and continuity runbooks |

The GitHub repository is `survival-on-a-stick` (GitHub repository names and Windows folder names cannot contain spaces or a colon). The local working copy may still sit at `C:\projects\EmergenC`: the repository was renamed from `EmergenC` to **Survival on a Stick** on 2026-12-31, and the old local folder name is only a checkout path.

## Status

| Stage | State |
|---|---|
| 0 — Standalone repository | done |
| 1 — Safety contract, scope, licensing | done |
| 2 — Read-only inventory | done — [docs/inventory-summary.md](docs/inventory-summary.md) |
| 3 — Media acquisition | **done** — 1 TB Verbatim Portable SSD connected 2026-12-27 (953.87 GiB, UASP), target gate **Allowed**; 32 GB trial smoke test done 2026-12-24 — [docs/media.md](docs/media.md) |
| 4 — Architecture specification | done — [docs/architecture.md](docs/architecture.md) |
| 5 — Guardrail and verification harness | done — `scripts/` + 19 passing Pester tests |
| 6 — Payload assembly | **`/Apps` portable set expanded to 27 items — pinned, verified, host pre-checked and offline-VM confirmed 2026-12-25/26; `/Maps`, `/Radio`, `/Docs`, and `/Dev` (VS Code + toolchains + offline reference) content added 2026-12-26; `/Printing` 3D printing tools and models added 2026-12-27; `/Comms`, `/Bench`, `/Power`, `/Mobility`, `/FieldOps`, `/Docs/Index` and `/Recovery` domain packs (11 ZIMs, Meshtastic firmware, RFC corpus, 22 authored guides) added 2026-12-27; `/FieldOps/EMP` EMP & solar-storm protection pack (guide, printable quick cards, container test log, CISA guidelines + EMP Commission report) added 2026-12-27; `/Torrents` BitTorrent pack (qBittorrent Portable + aria2, 36-torrent legal magnet catalogue, guide and launchers) added 2026-12-27; `/Net` network utilities & VPN pack (WireGuard, OpenVPN, Tor Browser + Tor expert bundle, Nmap/Zenmap, Angry IP Scanner, WinMTR, iperf3, dnscrypt-proxy, Caddy, LocalSend, diagnostic collector, LAN file-server launcher, reference, VPN guide, templates) added 2026-12-28; `/Mobile` phone/tablet pack (11 Android APKs — Kiwix, Organic Maps, KOReader arm64 + arm, GrapheneOS PdfViewer, mpv-android, Material Files, KeePassDX, Meshtastic, LocalSend, PocketPal AI — plus the phone guide, apps CSV and iPhone/iPad App Store guide) added 2026-12-29; the operator archive added Wikipedia (118.7 GiB), iFixit and the `/Docs/Books` ebook collections 2026-12-29 — **payload assembled: 265 manifest items (158 pinned, 100 repo-authored, 4 pinned-no-checksum, 2 operator-supplied, 1 local), nothing left pending-pin.** On the drive only `chirp-windows` is missing (Cloudflare 403 — manual browser drop) and `/Vault` (Stage 9). Stage 6 closed 2026-12-29 — [docs/payload.md](docs/payload.md) · [docs/portable-apps.md](docs/portable-apps.md) · [docs/offline-content.md](docs/offline-content.md) · [docs/dev-platform.md](docs/dev-platform.md) · [docs/offline-3d-printing.md](docs/offline-3d-printing.md) · [docs/domain-packs.md](docs/domain-packs.md) · [docs/emp-protection.md](docs/emp-protection.md) · [docs/torrents.md](docs/torrents.md) · [docs/net-utilities.md](docs/net-utilities.md) · [docs/mobile-apps.md](docs/mobile-apps.md) |
| 7 — Rehearsal (VM, disk passthrough) | **in progress** — runs 2026-12-27/28 passed build (Ventoy 1.1.19, MBR, 150 GiB headroom, 229 files verified), UEFI + legacy BIOS boot, Secure Boot MOK enrolment, Linux Mint live boot (Secure Boot on), SystemRescue console (Secure Boot off needed), offline-AI `llama.cpp` on CPU (VM, no network) and on the host GPU (CUDA 12.4 + Gemma 12B `-ngl 99`, Vulkan + Qwen 4B), `esptool` standalone, Kiwix (medicine ZIM opens but is unsearchable — the NHS Medicines ZIM searches), VeraCrypt E1–E6 (scratch container: mount, backup, corrupt header → mount fails, restore → hashes match), guardrail cases and ESP baseline; Unsloth Studio **fails offline** (installs `uv`/Python from the internet — `llama.cpp` is the offline path, new `/AI/README.html` says so); Windows 11 Setup booted from `/ISO/windows-repair.iso` (Secure Boot on); D functional pass (21 pages + calculators, Maps viewer over localhost, Docs print layout, 12 ZIMs indexed, OpenSCAD 3 models, SumatraPDF, RAG docs server 53 docs) passed; 2026-12-29: Wikipedia 118.7 GiB ZIM (21.6 M articles, searchable) and the iFixit ZIM (searchable) added from the operator's archive, plus the operator's 675-file ebook collections under `/Docs/Books`; the four zimgit ZIMs have **no search index** (browse, don't search); remaining: ESP32 with a board, the EMP container test, the app-launch pass — [docs/test-plan.md](docs/test-plan.md) · [docs/rehearsal-report.md](docs/rehearsal-report.md) |
| 8 — Final target write | **blocked** — destructive gate, requires Stage 7 + explicit approval |
| 9–10 — Post-install and handover | **in progress (2026-12-30)** — `/Vault/SurvivalOnAStick-Vault.hc` created (10 GiB, AES/SHA-512/NTFS, unmounted) with both volume headers backed up off the container; `/Recovery/Mount-Vault.cmd` + `Dismount-Vault.cmd` unlock it in one click and open it in File Explorer, and `/Recovery/Volume-Header-Restore.md` is the header-restore procedure (the extracted VeraCrypt app now ships at `/Recovery/VeraCrypt/app/`); documents and the off-drive header copy are the operator's next steps; the final `MANIFEST.sha256` pass is kept **last** |

Repository is **public** at <https://github.com/underestimatedPsychic/survival-on-a-stick>. The authored HTML guides under `content/` are also published as rendered web pages at <https://underestimatedpsychic.github.io/survival-on-a-stick/> (GitHub Pages; the drive still gets the same `README.html` files). Original repository content is released under **CC0 1.0 Universal**; third-party software and content keep their own licenses.

Building your own drive from this repository? The scripts download, extract and prepare everything that can be redistributed; what cannot be redistributed (the Windows ISO, the personal-documents vault, the ebook collections) is listed with suggested content and actions in [docs/operator-supplied.md](docs/operator-supplied.md) — or run `.\scripts\Get-SurvivalOnAStickMissingContent.ps1`.

No drive is written by this repository's planning or scaffolding. Every destructive step is gated and requires separate explicit approval.

## Safety

Read [docs/safety.md](docs/safety.md) before running any drive-related script.

Key rules:

- Target must be **external USB storage only**.
- Internal, system, RAID, Storage Spaces, dynamic-disk, and controller-array member disks are hard-refused.
- Target identity is matched by serial, model, capacity, and bus type — never by drive letter or disk number alone.
- Dry-run is the default; destructive actions require typed confirmation and logging.
- The final target write is a separate, explicitly confirmed gate.
- Personal documents go in a **VeraCrypt file container**, unmounted by default, with an off-drive volume-header backup.

## Scripts

| Script | Writes? | Purpose |
|---|---|---|
| `scripts/Get-SurvivalOnAStickInventory.ps1` | No | Read-only disk/RAID/Storage Spaces/hardware inventory |
| `scripts/Test-SurvivalOnAStickTarget.ps1` | No | Allow/refuse verdict for the approved target serial |
| `scripts/Test-SurvivalOnAStickWriteVerification.ps1` | No | Post-write layout, folder, and `MANIFEST.sha256` verification |
| `scripts/SurvivalOnAStick.Guardrail.psm1` | No | Shared safety-evaluation module |
| `scripts/Get-SurvivalOnAStickPayload.ps1` | Staging only (`-Download`) | Download pinned payload items, stage repo content, verify local assets, and verify SHA-256 |
| `scripts/Update-SurvivalOnAStickAll.ps1` | Cache + staging + manifest only (`-Select`) | Check upstream versions, let the operator select updates, then download/verify/re-pin/stage selected items (dry-run check by default) |
| `scripts/New-SurvivalOnAStickMap.ps1` | Staging only (`-Apply`) | Extract a regional/world `.pmtiles` basemap from a Protomaps daily build using `pmtiles` |
| `scripts/New-SurvivalOnAStickLocalAsset.ps1` | Staging only (`-Apply`) | Build the `local` manifest assets from staged downloads: extract `ventoy\ventoy_vhdboot.img` from the staged `ventoy_vhdboot.zip` and build `Maps\world_z5.pmtiles`, verifying SHA-256 |
| `scripts/Get-SurvivalOnAStickMissingContent.ps1` | No | List what the scripts cannot fetch or redistribute (operator-supplied items, local assets, downloads without a checksum, suggested optional content) with suggested content and actions |
| `scripts/Install-SurvivalOnAStickPayload.ps1` | Target drive only with `-Apply` | Copy staged payload to a validated Ventoy exFAT USB target |
| `scripts/Update-SurvivalOnAStickPortableTools.ps1` | Cache + `/Apps`, `/Dev`, `/Printing`, `/Torrents` or `/Net` only with `-Apply` | Pin, SHA-256 verify, install portable tools (`-Folder Apps` default; `-Folder Dev` / `-Folder Printing` / `-Folder Torrents` / `-Folder Net` for the development, 3D printing, torrent and network slices; install types copy/zip/paf/7z/nested7z/calibre-portable/tar/tgz, optional launch wrappers, `preserve`, `sharedTarget`, `include`/`stripComponents`); writes `tools-manifest.json` |
| `scripts/New-SurvivalOnAStickManifest.ps1` | Manifest + scope note only | Generate `MANIFEST.sha256` for a drive or folder (static payload by default; `-Full` for the whole drive) and the `MANIFEST.scope.txt` record |
| `scripts/New-SurvivalOnAStickPagesSite.ps1` | Output folder only | Build the GitHub Pages browser view of `content/` (copies `content/` and generates an index; used by the `pages` workflow) |
| `scripts/Copy-SurvivalOnAStickDocuments.ps1` | Vault only with `-Apply` | Copy personal documents into a mounted vault and verify |
| `scripts/New-SurvivalOnAStickVault.ps1` | Container + header backup only | Create the VeraCrypt vault container (size asked at the prompt; `-DryRun` plans) and back up its two 64 KB volume headers |
| `scripts/Test-SurvivalOnAStickVault.ps1` | No (unlocks and re-locks) | Unlock the vault, list its contents, verify `DOCUMENTS-MANIFEST.sha256`, lock it again; `-MountedRoot` checks a folder you mounted yourself |
| `scripts/Test-SurvivalOnAStickRepoPrivacy.ps1` | No | Blocks tracked inventory/logs/payload paths, vault material, and disk serials |
| `scripts/SurvivalOnAStick.PayloadManifest.json` | — | Approved payload list (URLs, checksums, licenses) |

Tests: `Invoke-Pester -Path .\scripts\tests` (108 passing). Privacy guard runs via the local pre-commit hook (`.githooks/pre-commit`, enabled with `git config core.hooksPath .githooks`) and the `privacy-check` GitHub workflow.

## Documents

- [docs/plan.md](docs/plan.md) — approved stage-gated master plan.
- [docs/scope.md](docs/scope.md) — confirmed decisions, scope, and deferred confirmations.
- [docs/safety.md](docs/safety.md) — non-negotiable safety contract.
- [docs/licensing.md](docs/licensing.md) — CC0 policy and third-party license rules.
- [docs/operator-supplied.md](docs/operator-supplied.md) — what is NOT in the repository (cannot be redistributed), what the scripts prepare for you, and the suggested content and actions for everything you supply yourself.
- [docs/inventory-summary.md](docs/inventory-summary.md) — redacted Stage 2 inventory.
- [docs/media.md](docs/media.md) — Stage 3 media register and labeling procedure.
- [docs/architecture.md](docs/architecture.md) — Stage 4 boot, layout, AI, content, ESP32 spec.
- [docs/payload.md](docs/payload.md) — Stage 6 payload manifest and checksums.
- [docs/offline-content.md](docs/offline-content.md) — offline maps (MapLibre + PMTiles), Baofeng/CHIRP radio files, first aid cards, planning aids, emergency phrases.
- [docs/dev-platform.md](docs/dev-platform.md) — `/Dev` development platform: portable VS Code, PowerShell, Python, Git, Node.js, .NET SDK, w64devkit + CMake, Zeal docsets, offline docs, offline VSIX bundle, and the local docs-search MCP server.
- [docs/offline-3d-printing.md](docs/offline-3d-printing.md) — `/Printing` 3D printing slice: OpenSCAD + BOSL2, FreeCAD, OrcaSlicer, MeshLab, Blender 4.5 LTS + 5.3, parametric OpenSCAD models, printing field guide, portable launchers.
- [docs/domain-packs.md](docs/domain-packs.md) — `/Comms` (RF/radio/telemetry), `/Bench` (electronics repair), `/Power` (solar/battery/thermal), `/Mobility` (vehicle/bike), `/FieldOps` (water/sanitation/food/medical), `/Docs/Index` (RFC + local search index), `/Recovery` continuity runbooks and the `operator-supplied` `/Vault`.
- [docs/emp-protection.md](docs/emp-protection.md) — `/FieldOps/EMP`: EMP & solar-storm protection guide, printable quick cards, Faraday container build/test log, CISA guidelines and EMP Commission report PDFs.
- [docs/torrents.md](docs/torrents.md) — `/Torrents` BitTorrent pack: qBittorrent Portable + aria2, filterable catalogue of 36 verified legal torrents (Kiwix ZIMs, Linux ISOs, OpenStreetMap, Wikipedia dumps, Internet Archive) and the magnet/seed guide.
- [docs/net-utilities.md](docs/net-utilities.md) — `/Net` network utilities and VPN pack: WireGuard, OpenVPN, Tor Browser + Tor expert bundle, Nmap/Zenmap, Angry IP Scanner, WinMTR, iperf3, dnscrypt-proxy, Caddy, LocalSend; diagnostic collector, LAN file server, field reference, VPN guide and config templates.
- [docs/mobile-apps.md](docs/mobile-apps.md) — `/Mobile` phone/tablet pack: Android APKs (Kiwix, Organic Maps, KOReader, PdfViewer, mpv-android, Material Files, KeePassDX, Meshtastic, LocalSend, PocketPal AI), phone guide, apps catalogue and the iPhone/iPad App Store guide.
- [docs/updating.md](docs/updating.md) — update orchestrator: check upstream versions, select updates, re-pin and stage.
- [docs/portable-apps.md](docs/portable-apps.md) — `/Apps` inventory, sourcing policy, proposed shortlist, smoke-test results.
- [docs/test-plan.md](docs/test-plan.md) — Stage 7 rehearsal checklist.
- [docs/rehearsal-report.md](docs/rehearsal-report.md) — Stage 7 rehearsal run 2026-12-27: results, Secure Boot enrolment sequence, findings, evidence images.
- [THIRD_PARTY.md](THIRD_PARTY.md) — third-party component/license register.

## License

Original content in this repository is released under CC0 1.0 Universal — see [LICENSE](LICENSE). Third-party components are not relicensed; see [docs/licensing.md](docs/licensing.md).
