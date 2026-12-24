# EmergenC:

**EmergenC** is the emergency offline drive project: a Windows-first, bootable **Ventoy + exFAT** USB drive with a small **VeraCrypt** file container for personal documents, offline AI, encyclopedia/reference content, readers, and an ESP32 side kit.

The repository name is `EmergenC` because GitHub repository names and Windows folder names cannot contain a colon. The title keeps the intended **EmergenC:** wordplay: the drive becomes your `C:` in an emergency.

## Status

**Stage 1 — safety contract, scope, and public-release readiness complete.**

Repository is **public** at <https://github.com/underestimatedPsychic/EmergenC>. Original repository content is released under **CC0 1.0 Universal**; third-party software and content keep their own licenses.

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

## Documents

- [docs/plan.md](docs/plan.md) — approved stage-gated master plan.
- [docs/scope.md](docs/scope.md) — confirmed decisions, scope, and deferred confirmations.
- [docs/safety.md](docs/safety.md) — non-negotiable safety contract.
- [docs/licensing.md](docs/licensing.md) — CC0 policy and third-party license rules.
- [THIRD_PARTY.md](THIRD_PARTY.md) — third-party component/license register.

## License

Original content in this repository is released under CC0 1.0 Universal — see [LICENSE](LICENSE). Third-party components are not relicensed; see [docs/licensing.md](docs/licensing.md).
