# EmergenC:

**EmergenC** is the emergency offline drive project: a Windows-first, bootable **Ventoy + exFAT** USB drive with a small **VeraCrypt** file container for personal documents, offline AI, encyclopedia/reference content, readers, and an ESP32 side kit.

The repository name is `EmergenC` because GitHub repository names and Windows folder names cannot contain a colon. The title keeps the intended **EmergenC:** wordplay: the drive becomes your `C:` in an emergency.

## Status

**Stage 0 — standalone repository creation and git-isolation check.**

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

## Planned Layout

- `README.md` — project overview and status.
- `docs/safety.md` — non-negotiable safety contract.
- Future stages add planning, guardrail/verification scripts, payload manifests, and recovery documentation.
