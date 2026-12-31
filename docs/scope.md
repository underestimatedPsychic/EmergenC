# Survival on a Stick Scope

## Purpose

Build a bootable, offline emergency drive that works on both a well-specified Windows PC (NVIDIA GPU) and simpler machines, with:

- Windows-first **Ventoy multi-boot** and a single **exFAT** data/boot volume,
- a small **VeraCrypt file container** for personal documents, unmounted by default,
- portable offline AI: **Unsloth Studio** primary, `llama.cpp` CPU fallback, inference only,
- offline encyclopedia, medical/first-aid/survival references, maps and reference collections,
- document/e-book readers and supporting utilities,
- an optional **ESP32 hardware BoM + software/firmware** side kit.

## Confirmed Decisions

| Decision | Choice |
|---|---|
| Repository | `survival-on-a-stick` on disk at `C:\projects\EmergenC`, GitHub `underestimatedPsychic/survival-on-a-stick` (renamed from `EmergenC` on 2026-12-31) |
| Visibility | **Public** — `underestimatedPsychic/survival-on-a-stick` |
| Original repo license | CC0 1.0 Universal — no attribution or usage requirement |
| Final media | 1 TB USB 3.2 external SSD (≈931 GiB usable) |
| Headroom | One 15–20% unallocated/free pool |
| Boot model | Ventoy multi-boot; bootable ISOs under `/ISO`; no full persistent Linux install |
| Secure Boot | Ventoy key enrollment per host where possible; documented Secure Boot-off fallback |
| Personal vault | Single VeraCrypt file container on exFAT (10–25 GB, docs + margin), default unmounted |
| Rehearsal | VM with disk passthrough |
| Wikipedia tier | With images (~119 GB); confirm exact ZIM size in Stage 6 |
| AI | Inference-only; Unsloth Studio on Windows, `llama.cpp` fallback |
| ESP32 | Hardware BoM + software/firmware in `/ESP32` |
| Safety | RAID/Storage Spaces/dynamic/controller hard exclusion; serial/model/capacity/bus allowlist |
| Host hardware (Stage 2) | AMD Ryzen 9 5950X, 48 GiB RAM, NVIDIA RTX 5060 Ti 16 GB, Windows 11 Education, UEFI |
| Connected disks (Stage 2) | NVMe boot system; AMD-RAID array + two RAID member SSDs; one 32 GB USB "Music" stick (protected, not target) |

## In Scope

- Repo scaffolding, planning docs, guardrail and verification scripts.
- Windows-first Ventoy installation and exFAT layout.
- VeraCrypt file container, off-drive volume-header backup, scratch-container corruption restore test.
- Offline AI runtime assets and models, subject to license checks.
- Kiwix ZIMs and licensed reference content, readers, recovery docs.
- ESP32 BoM and offline toolchain folder.
- Full verification on UEFI, legacy BIOS, Secure Boot enrollment/off, NVIDIA/CUDA, and CPU-only machines.

## Out of Scope / Prohibited

- Any drive write before the explicitly confirmed Stage 8 gate.
- Committing secrets, personal documents, recovery keys, or volume headers to the repository.
- Committing proprietary Windows ISOs, commercial ebooks, restricted model weights, or other third-party material without redistribution-compatible rights.
- Automating destructive Ventoy installation or payload copy from Stage 5 scripts.
- Replacing third-party licenses with CC0.

## Deferred Confirmations

- Approved ISO list (Stage 4).
- Personal-document categories and approximate size (before Stage 9).
- Exact ZIM version/size (Stage 6).
- Exact ESP32 board, USB-UART adapter, and cable models (Stage 4).

## Stage Gate Note

Each stage ends with a report and a stop. The next stage starts only after explicit approval. Stage 1 completes after this scope, `LICENSE`, and `docs/licensing.md` are committed.
