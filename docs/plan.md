# Emergency Offline Flash Drive — Master Plan (Plan-to-Plan)

## 1. Problem and Goal

Build a **bootable, offline emergency drive** that can be used on both:

- the operator's well-specified PC (NVIDIA GPU, more RAM/CPU), and
- simpler machines (CPU-only, limited RAM, mixed UEFI/BIOS firmware).

The drive should provide:

- a **Windows-first Ventoy multi-boot drive** with a single **exFAT** data/boot volume and drop-in rescue/OS ISOs,
- a small **VeraCrypt file container** for personal documents, left unmounted by default, with an off-drive volume-header backup,
- portable offline AI: primary candidate **Unsloth Studio** on Windows, with a lightweight CPU-compatible fallback,
- offline encyclopedia, medical/first-aid/survival references, maps and reference collections,
- document/e-book readers and supporting utilities,
- an optional **ESP32 programmer/offline toolchain** as a clearly separate, non-bootable side kit.

This is a **gated, plan-first project**. No destructive write happens as part of planning. Each stage is discussed, tested, and approved before the next stage begins.

## 2. Non-Negotiable Safety Contract

Overwriting the wrong drive is the primary risk, especially with many disks connected to this PC.

These rules apply to every stage and every script:

1. **Planning mode is read-only.** No partitioning, formatting, wiping, or bootloader writes.
2. **Target must be external USB storage only.** Internal disks, system disks, and non-USB devices are rejected.
3. **Identify by identity, never by drive letter or disk number alone.** The target is matched by serial number, model, capacity, and bus type.
4. **RAID/controller hard exclusion.** Unconditionally exclude any disk participating in RAID, Storage Spaces, dynamic disks, or controller-level arrays (AMD-RAID, Intel RST/VROC, NVMe RAID, hardware RAID). Raw enumerators can expose RAID members as separate disks; check controller and storage-pool metadata, not just USB/bus type.
5. **One eligible target at a time during destructive stages.** All other USB storage devices must be physically unplugged or disconnected. The script refuses to proceed if more than one removable candidate is present.
6. **Dry-run is the default.** All destructive commands must require an explicit destructive flag and a typed confirmation containing the target serial and a fixed approval phrase.
7. **Hard refusals:** wrong bus type, internal/system disk, RAID/Storage Spaces/dynamic/controller member, unexpected size, existing OS marker, missing/duplicate serial, or ambiguous match.
8. **Rehearse before touching the final drive.** Validate in a VM with disk passthrough first; a sacrificial USB is optional.
9. **No unattended destructive commands.** No `yes | ...`, no auto-answer prompts, no blanket "erase all" commands.
10. **Log every destructive action.** Record chosen serial, model, size, timestamps, commands, RAID/controller membership results, and confirmations in a transcript outside the target disk.
11. **Separate approval for the final write.** Entering implementation mode authorizes planning and testing only, not the final overwrite. The final write is a distinct, explicitly confirmed gate.

## 3. Confirmed Decisions

- **Repository:** create a **new standalone repository** with a **public GitHub remote** under CC0-1.0. Created 2026-12-24 as `EmergenC` at `C:\projects\EmergenC`; the repository was renamed to **Survival on a Stick** (GitHub `underestimatedPsychic/survival-on-a-stick`) on 2026-12-31 — the local checkout path kept the old folder name ([scope.md](scope.md)). Do not place emergency-drive scripts, docs, or commits in any existing project repository or worktree. New repo creation is the first executable step and includes a git-isolation check.
- **License and public release:** original repository code/docs are released under **CC0 1.0 Universal** (no attribution requirement, no restrictions). Third-party software/content remains under its own license; do not relicense or redistribute copyrighted material without permission. No proprietary Windows ISOs, commercial ebooks, or restricted model weights in the repo; keep an attribution/license register for payloads.
- **Deliverable:** actually prepare/overwrite the target drive, but only after the staged plan and rehearsals are approved.
- **OS model:** **Windows-first Ventoy multi-boot + single exFAT data/boot volume**; bootable capability is delivered via Ventoy ISOs (rescue/Linux live/Windows repair), not a full persistent Linux install. Optional Linux/WSL compatibility only where it adds no friction.
- **Encryption:** small **VeraCrypt file container** on the exFAT volume, left unmounted by default; no separate encrypted partition and no LUKS2 requirement. Store the volume-header backup off-drive.
- **Final media:** **1 TB USB 3.2 external SSD** (≈931 GiB usable), with one 15–20% headroom pool.
- **Rehearsal:** **VM with disk passthrough** (no sacrificial USB required).
- **Boot compatibility and Secure Boot:** mixed UEFI and legacy BIOS using Ventoy; enroll the Ventoy key per host where possible, with a documented Secure Boot-off fallback.
- **Wikipedia tier:** **with images (~119 GB)**; confirm exact size in Stage 6 before locking layout.
- **GPU:** NVIDIA/CUDA available on the high-spec PC; CPU-only fallback required for simpler machines. Do not install proprietary NVIDIA drivers into portable Linux ISOs.
- **AI runner and scope:** **inference only** — Unsloth Studio on Windows as primary, with `llama.cpp` as minimal fallback. Optional Linux/WSL path is secondary.
- **ESP32:** side kit only, not bootable, stored in `/ESP32` on the exFAT volume; scope is **hardware BoM + software/firmware**.
- **Personal documents:** categories and sources to be defined later; no secrets are to be pasted into this plan or repository.
- **Content/readers:** assistant proposes the stack; operator reviews before download and install.

## 4. Recommended Media and Capacity

### Media recommendation

Use a **USB 3.2 external SSD** rather than a conventional thumb drive for the final build:

- A Ventoy multi-boot drive plus local AI models will be slow and wear-heavy on ordinary flash drives.
- Confirmed final target: **1 TB USB 3.2 Gen2 external SSD** (≈931 GiB usable).
- Minimum practical target: **512 GB** if using Wikipedia without images and a modest model set.
- Confirmed content tier: **Wikipedia with images (~119 GB)**; no-pictures (~49 GB) and introduction-only (~13 GB) remain fallback options if capacity changes. Capacity decisions are fixed before purchase.

### Indicative capacity budget

| Payload | Approx. size | Notes |
|---|---:|---|
| Ventoy boot partition + filesystem overhead | <1 GB | Ventoy-managed |
| Bootable ISOs + rescue tools | 5–20 GB | Linux Mint live / SystemRescue / Windows repair as approved |
| Offline AI runtime + models | 20–150 GB | Scale to VRAM, RAM, and chosen models |
| Wikipedia ZIM | 13 / 49 / 119 GB | Intro-only / no-pictures / with images |
| Medical + first aid + survival + maps | 5–30 GB | License-audited collection |
| Readers, dictionaries, office/archive tools | 5–15 GB | Calibre, Thorium, Okular, LibreOffice, etc. |
| VeraCrypt `VAULT` container (inside exFAT) | 10–25 GB | Sized to personal docs + margin; default unmounted; not a separate partition |
| ESP32 offline toolchain | 1–5 GB | Side kit folder on exFAT; optional |
| Unallocated / free headroom | 15–20% of usable drive | Single headroom pool (~140–186 GiB on 1 TB); do not double-count |
| **NTFS `VHD` partition** (partition 3, added 2026-12-31) | 60 GiB | Holds the Windows portable VHD (`W10Portable.vhd`); VHD boot needs an NTFS parent (rehearsal Finding 24). Carved from the headroom, leaving 90 GiB unallocated (9.4%) — accepted deviation from the 15–20% target |

**Capacity math:** 1 TB nominal ≈ **931 GiB usable**. Reserve **one** 15–20% headroom pool (~140–186 GiB) for SSD over-provisioning, updates, indexing, and temp files. The **single exFAT data/boot volume receives all remaining space** (~745–791 GiB on 1 TB). The VeraCrypt `VAULT` is a **10–25 GiB file container inside that exFAT volume**, sized to actual documents plus margin, not a separate partition and not a reservation of all remaining space. Do not add overlapping "vault" and "free space" percentages. Current TLC/QLC USB SSDs need this headroom to avoid severe write-speed drops during large ZIM/model writes. Confirm exact Kiwix ZIM sizes in Stage 6 before locking sizes.

## 5. Recommended Architecture (To Be Confirmed)

### Windows-first Ventoy + exFAT architecture

- Base: **official Ventoy install** on the target external SSD. Ventoy manages its small boot partition and a **single exFAT data/boot volume**; there is no full persistent Linux install, no LUKS2 partition, and no separate `VAULT` partition.
- Bootable OS: drop-in rescue/OS ISOs under `/ISO` — for example Linux Mint XFCE live, SystemRescue, and Windows repair media — only as approved. Bootable Linux is optional and secondary to Windows; do not install proprietary NVIDIA drivers into portable ISOs. Optional Windows VHDX or persistent Linux slot only if later approved (the Ventoy VHD boot plugin was added 2026-12-30 for drop-in `.vhd`/`.vhdx` files — `/ventoy/ventoy_vhdboot.img`, see [architecture.md](architecture.md); no persistent Linux slot).
- Space layout: Ventoy boot partition plus a single exFAT volume occupying the **remaining usable space after the single 15–20% headroom pool**. Suggested folder layout: `/ISO`, `/AI`, `/Kiwix`, `/Apps`, `/Recovery`, `/ESP32`, `/Vault`. Since 2026-12-31 the tail of the drive also carries a 60 GiB NTFS `VHD` partition for the Windows portable VHD (booted via the Ventoy F6 ExMenu; Finding 25).
- Cross-platform access: exFAT is natively readable by Windows, macOS, and Linux; this removes the ext4-driver friction for the ESP32 kit, readers, and recovery documents. VeraCrypt is available for Windows and optionally Linux/WSL; no LUKS2 tooling is required.
- Secure Boot (confirmed policy): enroll the Ventoy key per host where possible, with a documented Secure Boot-off fallback. Test both paths on the oldest target UEFI/legacy machine; document per-host enrollment/disable steps. Do not assume one boot configuration works on every PC.
- Offline AI on Windows: Unsloth Studio is the primary candidate; keep its offline installer and models on the exFAT volume, with `llama.cpp` as a CPU-only fallback. Scope is **inference only** unless later expanded. NVIDIA/CUDA is used on the high-spec Windows host; simpler machines use CPU or Vulkan where available. Optional Linux/WSL support is secondary and must add no friction.
- VeraCrypt vault: a **single VeraCrypt file container** on exFAT (typical 10–25 GB, sized to actual documents plus margin), default unmounted/locked. Use standard VeraCrypt defaults; if unlocking stalls or runs out of memory on low-RAM machines, choose an explicit lower memory/iteration setting rather than custom tuning. Store the volume-header backup off-drive and test restoring it on a test image.
- Installer safety: disable or physically disconnect internal drives where practical; verify Ventoy and any ISO boot writes only to the target; hard-refuse RAID, Storage Spaces, dynamic-disk, and controller-array members; test cold boots on UEFI and legacy BIOS.

### Ventoy failure contingencies

| Common problem | Prepared mitigation |
|---|---|
| Secure Boot violation / key not trusted | Enable Secure Boot Support in Ventoy2Disk; enroll the Ventoy key via the MokManager prompt triggered by Ventoy's own EFI files on the `VTOYEFI` partition; if firmware blocks enrollment, document the per-host Secure Boot-off fallback. |
| Legacy BIOS black screen, GRUB shell, or no USB entry | Use Ventoy **MBR** partition style for the 1TB drive if legacy BIOS is required; enable CSM/Legacy USB in firmware and select the Legacy USB Hard Disk entry. If a UEFI-only target rejects MBR, validate the GPT alternative in Stage 7 before Stage 8. |
| ISO fails, hangs, or shows a boot loop | Verify the ISO checksum; retry Ventoy alternate modes (GRUB2 mode, WIMBOOT for Windows, memdisk/compatibility mode); use `vtdebug on` for diagnostics; keep ISOs in `/ISO` with simple filenames. |
| USB not detected or old firmware access-range failure | Try a USB 2.0 port/different port, disable Fast Boot, update firmware where practical, and verify Legacy USB support. |
| Drive appears twice in boot menu | Choose the correct UEFI vs Legacy entry in the one-time boot menu; document both labels. |
| VTOYEFI boot partition damaged | Keep the pinned Ventoy release and checksum; reinstall/repair Ventoy with the same version, then verify the exFAT volume and `MANIFEST.sha256`. |
| exFAT corruption or unsafe removal | Always eject safely; keep the single 15–20% headroom pool; run `chkdsk` from Windows; verify `MANIFEST.sha256`; avoid power loss during large ZIM/model writes. |
| Ventoy update changes layout | Pin the Ventoy version; never update the final drive without a backup and revalidation; rehearse updates in the VM first. |
| Windows 11 ISO TPM/Secure Boot checks | Document firmware settings and any approved Ventoy bypass options rather than assuming the ISO boots unchanged. |
| Headroom/partition layout conflict with Ventoy defaults | Prove the approved 15–20% headroom layout in the Stage 7 VM before touching the final target; do not improvise layout changes during Stage 8. |

### Public release and licensing

- **Original repo content:** CC0 1.0 Universal (public-domain dedication); no attribution or usage requirement for our original scripts/docs.
- **Third-party components:** keep their upstream licenses and notices. Ventoy, VeraCrypt, Kiwix, reader apps, AI runtimes, ZIM content, model files, and rescue ISOs are not relicensed by this repository.
- **No ripping off:** never commit proprietary Windows ISOs, commercial ebooks, restricted model weights, or third-party files without a clear redistribution-compatible license. For content that is only for personal offline use, keep it out of the public repo and document the download source and license.
- **Payload register:** every downloaded ISO, ZIM, model, installer, and reference document gets a source URL, version, checksum, and license entry in the payload manifest/`THIRD_PARTY.md` before Stage 8.
- **Attribution-sensitive content:** Wikipedia/Wikimedia ZIMs and similar share-alike content keep their attribution and share-alike notices; include the upstream license/attribution files on the drive.
- **Public release gate:** repository may be switched from private to public only after `LICENSE`, `docs/licensing.md`, and the third-party policy are committed and reviewed. No secrets, personal documents, or recovery material are ever committed.

### Local AI

- Primary candidate: **Unsloth Studio** — local no-code UI for running/training GGUF and safetensors models; current documentation states it can run 100% offline and supports Windows, Linux, WSL, NVIDIA, AMD, Intel, Vulkan, and CPU paths.
- Windows-first layout: keep the Unsloth Studio offline installer, runtime assets, and GGUF/safetensors models on the exFAT volume; verify portable/offline startup in Stage 7.
- Fallback: minimal `llama.cpp` CPU-capable runtime with small GGUF models so the drive remains useful on low-spec machines.
- Model selection will depend on Stage 2 hardware inventory (VRAM, RAM, CPU) and drive capacity.
- Include a small CPU-friendly model set and a larger GPU-oriented model set only if capacity and VRAM justify it.
- Verify offline operation and disable/avoid telemetry and network-dependent features. Explicitly test a **zero-network cold start** for both Unsloth Studio and `llama.cpp` in Stage 7 and Stage 10.
- Include model license notes and keep redistribution terms separate from personal use.

### Offline knowledge and readers

Proposed stack, to be reviewed before downloading:

- **Kiwix Desktop / kiwix-serve** for ZIM files:
  - Wikipedia English: intro-only, no-pictures, or with-images tier depending on final capacity.
  - WikiMed / medical reference.
  - Wikibooks/Wikivoyage/Wiktionary, iFixit, Stack Exchange, Project Gutenberg, Khan Academy and similar open collections as capacity allows.
- **First aid / survival:** Kiwix medical content plus public-domain/open-licensed government and reference documents. Every item gets a license and source note before inclusion.
- **Offline maps:** optional region maps for a phone/tablet app; not required for the bootable drive.
- **Readers and utilities (Windows-first, cross-platform where practical):**
  - Calibre (e-book library management and viewing),
  - Thorium Reader (EPUB/PDF/DAISY accessibility),
  - SumatraPDF (Windows) and optional Okular (Linux),
  - Kiwix Desktop (ZIM reader),
  - LibreOffice,
  - 7-Zip/archive tools, VLC, image viewer, PDF utilities,
  - KeePassXC for the password database if desired.
- **Dictionary/reference:** Wiktionary ZIM and/or a local dictionary package.
- **Books:** user-owned EPUB/PDF library, copied only after the VeraCrypt vault is ready.

### Personal documents

- Use a single **VeraCrypt file container** on the exFAT volume; do not create a separate encrypted partition.
- Suggested categories:
  - identity and civil documents,
  - insurance and financial records,
  - medical records and emergency contacts,
  - legal/property documents,
  - password database,
  - family photos and important project files.
- Default state: vault container stays unmounted/locked; mount only when needed.
- Mandatory off-drive backup: after creating the VeraCrypt container, export/back up its volume header and store it **off the drive** (separate encrypted USB, encrypted cloud copy, or printed recovery material). Test header restore on a test image.
- Use a manifest and checksum verification; test a restore/read-back from the vault.
- Store the vault passphrase/recovery key separately from the drive; losing it means losing the vault.
- Generate a `MANIFEST.sha256` for static ZIMs, maps, models, and recovery files so silent corruption can be detected later; periodic verification is optional but recommended before relying on the drive long-term.

### ESP32 side kit (non-bootable)

Store in the **`/ESP32` folder on the exFAT volume**, separately from boot files, so Windows/macOS/Linux machines can read it without ext4 drivers. Confirmed scope: **hardware bill of materials + software/firmware**:

- `esptool` and ESP32 firmware files,
- CP210x/CH340 USB-UART drivers for Windows/macOS/Linux,
- Arduino IDE or PlatformIO offline board packages, if desired,
- MicroPython firmware and sample scripts,
- pinout/datasheet PDFs and plain-text recovery notes,
- hardware BoM: ESP32 board(s), USB-UART adapter/ESP-Prog, data cables, and any required headers/jumpers.

## 6. Stage-Gated Execution Plan

Each stage ends with a report and a stop. The next stage starts only after explicit approval.

Stage-number mapping for the technical review: payload assembly is **Stage 6** (review's old Stage 5), rehearsal is **Stage 7** (old Stage 6), final write is **Stage 8** (old Stage 7), and post-install/personal data is **Stage 9** (old Stage 8). This shift exists only because standalone repo creation is now Stage 0.

### Stage 0 — Create standalone repository (first executable step)

- **Status:** **completed**. Repository created at `C:\projects\EmergenC` with public GitHub remote `underestimatedPsychic/survival-on-a-stick`; initial commit `ced3970`; git-isolation check passed; existing project worktree left untouched. Next gate: Stage 1.
- **Actions:**
  - Confirm repository name, remote, and visibility. Local path: `C:\projects\EmergenC`; public GitHub remote `survival-on-a-stick`; no remote from any existing project repository.
  - Create a new repository outside any existing project checkout or worktree.
  - **Git-isolation check:** inspect local/global git config, included config files, credential helpers, `.gitmodules`, submodules, and remotes. Confirm no config, credential, remote, or submodule points back to an existing repository. Default to no submodules.
  - Add only initial scaffolding: `README.md`, `.gitignore`, and `docs/safety.md`.
  - Verify `git remote -v`, branch, repository root, git config origins, and submodule status; confirm no unrelated project files or commits are included.
  - Commit the initial scaffolding in the new repository.
- **Artifacts:** new standalone repository identity record, git-isolation report, and initial scaffolding.
- **Gate:** operator confirms repository path/name/remote and complete git isolation from existing repositories. No drive writes.

### Stage 1 — Safety contract and scope

- **Status:** **completed**. `LICENSE` (CC0-1.0), `docs/plan.md`, `docs/scope.md`, `docs/licensing.md`, and `THIRD_PARTY.md` added to `survival-on-a-stick`; Stage 1 committed and pushed. Repository is public under CC0-1.0 with third-party license policy.
- **Actions:** finalize and approve this plan, safety rules (including RAID/controller hard exclusion), public-release licensing policy, and remaining details in the new repository: add `LICENSE` (CC0-1.0), `docs/plan.md`, `docs/scope.md`, and `docs/licensing.md`; confirm deferred items. Confirmed: 1 TB media, VM with disk passthrough rehearsal, Wikipedia with images, Ventoy Secure Boot enrollment with Secure Boot-off fallback, inference-only AI, ESP32 hardware BoM + software/firmware, and public release under CC0-1.0 with third-party license compliance. Remaining deferred items: exact ISO list, personal-document categories/size, exact ZIM version/size, and ESP32 exact models.
- **Artifact:** approved project plan, safety contract, scope, and licensing policy in the new repository.
- **Gate:** operator approves the safety contract, scope, licensing policy, and overall roadmap.

### Stage 2 — Read-only environment inventory

- **Status:** **completed**. `scripts/Get-SurvivalOnAStickInventory.ps1` implemented; raw report in local gitignored `inventory/`; redacted summary in `docs/inventory-summary.md`. Host: Ryzen 9 5950X, 48 GiB RAM, RTX 5060 Ti 16 GB, Win11 Education, UEFI. Disks: NVMe system (protected); AMD-RAID Array 1 + two RAID member SSDs (protected); 32 GB USB "Music" stick connected (protected, NOT target — must be unplugged for Stage 8). Gate refuses the connected USB (wrong size / serial not approved).
- **Actions:**
  - Inventory every connected disk and USB device with model, serial, capacity, bus type, and partition state.
  - Explicitly enumerate and list **RAID/array members, Storage Spaces pools/virtual disks, dynamic disks, and controller IDs** (AMD-RAID, Intel RST/VROC, NVMe RAID, hardware RAID) using `Get-PhysicalDisk`, `Get-Disk`, `Get-Partition`, `Get-Volume`, `Get-StoragePool`, `Get-VirtualDisk`, and controller/vendor metadata. Do not rely only on raw USB/bus filters.
  - Hard-block any disk participating in RAID, Storage Spaces, a dynamic disk, or a controller-level array before any drive is touched.
  - Identify which disks must be protected.
  - Record OS/firmware details, CPU, RAM, and GPU/VRAM for AI sizing.
  - Do not connect or write to the final target yet unless needed for identification.
- **Artifact:** read-only inventory report with RAID/Storage Spaces/controller membership list, protected-disk list, and target-identity record.
- **Gate:** operator reviews inventory and confirms every RAID/controller/storage-pool member is blocked.

### Stage 3 — Media acquisition and labeling

- **Status:** **blocked — 1 TB external SSD not yet purchased.** Register template, purchase checklist, and labeling procedure prepared in `docs/media.md`.
- **Actions:**
  - Purchase or select the final 1 TB external SSD; record nominal capacity and usable GiB (1 TB ≈ 931 GiB).
  - Prepare the confirmed rehearsal environment: **VM with disk passthrough** (no sacrificial USB drive required).
  - Label media physically and record serial/capacity.
- **Artifact:** media record and purchase/selection decision.
- **Gate:** operator confirms final media and VM rehearsal environment.

### Stage 4 — Architecture specification

- **Status:** **completed**. `docs/architecture.md` written: Ventoy 1.1.19 MBR-first + GPT alternative, Secure Boot enrollment/off, 931 GiB layout and headroom, folder layout, VeraCrypt container, inference-only Unsloth Studio + llama.cpp, Kiwix ZIMs, readers, ESP32 BoM, 14-test matrix.
- **Actions:**
  - Choose Ventoy version/install options, single exFAT data/boot volume size after the 15–20% headroom pool, VeraCrypt container size (10–25 GB, or documents + margin), approved ISO list, Windows-first AI stack, content tier, reader set, Secure Boot enrollment/disable plan, and legacy BIOS test plan.
  - Define test matrix: UEFI, legacy BIOS cold boot, Secure Boot enrollment/off, NVIDIA/CUDA and CPU-only AI, offline Kiwix/readers, VeraCrypt mount/unmount + header backup restore, default locked state, RAID/controller exclusion, and no-internal-EFI-write checks.
- **Artifact:** approved build specification and test checklist.
- **Gate:** operator approves architecture before any scripts or payload downloads are built.

### Stage 5 — Safe-write guardrails and verification harness

- **Status:** **completed**. `scripts/SurvivalOnAStick.Guardrail.psm1`, `scripts/Get-SurvivalOnAStickInventory.ps1`, `scripts/Test-SurvivalOnAStickTarget.ps1`, `scripts/Test-SurvivalOnAStickWriteVerification.ps1`; Pester suite `scripts/tests/SurvivalOnAStick.Guardrail.Tests.ps1` — **17 passed, 0 failed**. Live read-only gate run refused the connected 32 GB USB stick. No Ventoy install or payload copy is automated.
- **Actions:**
  - Build **read-only inventory and refusal scripts**: serial/model/capacity/bus allowlist; hard-refuse internal/system disks and RAID/Storage Spaces/dynamic/controller-array members.
  - Provide dry-run logging and a clear refusal report for ambiguous or unsafe targets.
  - Provide **post-write verification scripts** for Stage 8: target identity, partition layout, expected files/checksums, and confirmation that no internal EFI partition was written.
  - Do **not** wrap or automate Ventoy installation or payload copy; Stage 8 uses official Ventoy tooling and manual copy with the guardrail/verification scripts.
  - Test refusal paths against mock/loopback data; no final target writes.
- **Artifact:** reviewed guardrail/verification scripts, refusal-case report, and dry-run output.
- **Gate:** operator reviews refusal cases and approves the verification design.

### Stage 6 — Offline payload assembly

- **Status:** **manifest + tooling ready — downloads pending.** `docs/payload.md` + `scripts/SurvivalOnAStick.PayloadManifest.json` pin sources/versions/checksums (Ventoy 1.1.19, VeraCrypt 1.26.31, Linux Mint 22.3 sha256 verified; Unsloth v0.1.940-beta; llama.cpp b13691; Wikipedia maxi 2026-08 = 119 G). Tooling: Get-SurvivalOnAStickPayload.ps1, Install-SurvivalOnAStickPayload.ps1, New-SurvivalOnAStickManifest.ps1; end-to-end copy of Ventoy zip + manifest regen verified on the 32 GB trial drive. Large downloads deferred.
- **Actions:**
  - Download Ventoy, approved ISOs, Unsloth Studio offline installer/portable assets, models, `llama.cpp` fallback, Kiwix ZIMs, readers, VeraCrypt, ESP32 tools, ESP32 hardware BoM document, and recovery documents.
  - Confirm exact current Kiwix ZIM sizes before locking sizes; do not rely on ballpark figures.
  - Verify checksums and record licenses/sources.
  - Produce a payload manifest and size report using 1 TB ≈ 931 GiB usable and one 15–20% headroom pool; keep the VeraCrypt container sized to documents plus margin.
- **Artifact:** staged payload directory and manifest.
- **Gate:** operator approves content list, licenses, and total size.

### Stage 7 — Rehearsal in VM with disk passthrough

- **Status:** **blocked — needs target media (Stage 3) and payload staging (Stage 6).** 36-test rehearsal checklist prepared in `docs/test-plan.md`. Hypervisor is present on the host.
- **Actions:**
  - Perform the full build in the confirmed **VM with disk passthrough**.
  - Disable or physically disconnect internal drives where possible, and verify Ventoy/ISO operations write only to the target, never to an internal EFI partition.
  - Test **cold power-off** boots on UEFI and legacy BIOS; test Secure Boot key enrollment and Secure-Boot-off fallback; boot approved ISOs.
  - Test **zero-network cold start** for Unsloth Studio and `llama.cpp` on NVIDIA/CUDA and CPU-only: disconnect network, cold boot, load local models, and confirm inference works without outbound access.
  - Test Kiwix, readers, ESP32 kit, and no-network operation.
  - Test VeraCrypt container mount/unmount and confirm it stays locked by default; on a **scratch container**, deliberately corrupt the volume header, restore from the off-drive header backup, and verify data. Never run the corruption test on the real vault.
  - Test RAID/Storage Spaces/controller-member refusal cases and checksum verification.
- **Artifact:** rehearsal report with failures, fixes, boot/test evidence, and Secure Boot/legacy decisions.
- **Gate:** operator approves moving to the final target.

### Stage 8 — Final target write (destructive gate)

- **Status:** **blocked — no approved target media is connected or purchased; never runs unattended.** Requires the 1 TB SSD serial recorded in `docs/media.md`, the 32 GB "Music" USB stick unplugged, Stage 7 passed, and the operator's explicit confirmation.
- **Preconditions:**
  - All other USB storage devices physically unplugged.
  - Internal disks recorded and excluded; disable or physically disconnect internal drives where practical.
  - RAID/Storage Spaces/dynamic/controller membership check passes for the target and blocks every array member.
  - Final target serial/capacity confirmed by script.
  - Stage 7 demonstrated that Ventoy/ISO operations do not write to an internal EFI partition.
  - Operator types the target serial and approval phrase.
- **Actions:**
  - Install Ventoy on the confirmed target only using official Ventoy tooling.
  - Create the single exFAT data/boot volume with the approved 15–20% headroom.
  - Copy the approved payload (scripted via Install-SurvivalOnAStickPayload.ps1 or manual). Do NOT create the VeraCrypt container here — vault creation belongs solely to Stage 9.
  - Run Stage 5 post-write verification: target identity, partition layout, files/checksums, and no internal EFI writes.
  - Verify only the target was written; log the full operation.
- **Gate:** post-write partition, target-only writes, verification-script pass, and cold-boot verification before continuing.

### Stage 9 — Post-install configuration and personal data

- **Status:** **in progress (2026-12-30) — container created ahead of the Stage 8 sign-off pass**, which the operator keeps last so the drive is hashed once. Helper scripts: Install-SurvivalOnAStickPayload.ps1, Update-SurvivalOnAStickPortableTools.ps1, New-SurvivalOnAStickManifest.ps1, Copy-SurvivalOnAStickDocuments.ps1, Test-SurvivalOnAStickWriteVerification.ps1. VeraCrypt container creation is owned solely by Stage 9 (manual step: portable VeraCrypt + off-drive header backup); Stage 8 does not touch `/Vault`. Done: `/Vault/SurvivalOnAStick-Vault.hc` created 2026-12-30 (10 GiB, AES/SHA-512/NTFS), both 64 KB headers backed up off the container, container left unmounted. Pending: off-drive copy of the header backup, documents copied in, the final `MANIFEST.sha256` pass. See the Stage 9 section of [test-plan.md](test-plan.md).
- **Actions:**
  - Configure `/ISO`, `/AI`, `/Kiwix`, `/Apps`, `/Recovery`, `/ESP32` (software/firmware plus hardware BoM), and `/Vault` on the exFAT volume.
  - Create the VeraCrypt container (sole owner of `/Vault` creation); immediately back up its volume header off-drive; confirm it stays unmounted/locked by default.
  - Copy approved personal documents; verify manifest and checksums; test restore/read-back.
  - On a **scratch container**, repeat the volume-header-corruption restore test from the off-drive header backup and verify data; keep the real vault untouched.
  - Generate `MANIFEST.sha256` for static Kiwix ZIMs, maps, models, and recovery files; confirm offline operation.
- **Artifact:** configured drive and verification report.
- **Gate:** operator reviews acceptance checklist.

### Stage 10 — Final verification and handover

- **Status:** **blocked — follows Stage 9.**
- **Actions:**
  - Cold-boot on the high-spec PC and at least one simpler machine.
  - Verify UEFI/legacy boot, Secure Boot enrollment/off, approved ISO boot, Kiwix, readers, VeraCrypt locked-by-default + unlock, ESP32 kit, and no-network operation.
  - Explicitly verify **zero-network cold start** of Unsloth Studio and `llama.cpp` on both NVIDIA/CUDA and CPU-only targets.
  - Record recovery instructions, passphrase handling, off-drive VeraCrypt header backup location, checksum manifest, and drive label `SurvivalOnAStick`.
- **Artifact:** handover checklist and recovery guide.
- **Gate:** final sign-off.

## 7. Remaining Open Decisions / Confirmations

Confirmed decisions: repository name `survival-on-a-stick` (renamed from `EmergenC` on 2026-12-31) at `C:\projects\EmergenC` with public GitHub remote under CC0-1.0 (GitHub/Windows names allow no spaces or colon), 1 TB external SSD, VM with disk passthrough rehearsal, Wikipedia with images, Ventoy Secure Boot enrollment with Secure Boot-off fallback, inference-only AI, and ESP32 hardware BoM + software/firmware.

1. **Repository visibility:** repository is **public** at `https://github.com/underestimatedPsychic/survival-on-a-stick`; CC0-1.0 and third-party licensing policy are committed. Git isolation checks still apply.
2. **ISO list:** finalize approved bootable ISOs in Stage 4 (for example Linux Mint XFCE live, SystemRescue, Windows repair media; no proprietary ISOs committed to the repo).
3. **Personal documents:** provide categories and approximate total size when ready; default VeraCrypt container is 10–25 GB, sized to docs + margin; no secrets in the plan.
4. **Exact ZIM version/size:** confirm in Stage 6 before locking layout; confirmed tier is Wikipedia with images (~119 GB), which fluctuates by release.
5. **ESP32 exact hardware models:** scope is confirmed as hardware BoM + software/firmware; finalize board/USB-UART adapter/cable models in Stage 4. The kit lives in `/ESP32` on the exFAT volume.
