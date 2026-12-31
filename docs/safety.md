# Survival on a Stick Safety Contract

Overwriting the wrong drive is the primary risk, especially with many disks connected to the PC. These rules apply to every stage and every script.

## Hard Rules

1. **Planning mode is read-only.** No partitioning, formatting, wiping, or bootloader writes.
2. **Target must be external USB storage only.** Internal disks, system disks, and non-USB devices are rejected.
3. **Identify by identity, never by drive letter or disk number alone.** Match serial number, model, capacity, and bus type.
4. **RAID/controller hard exclusion.** Unconditionally exclude any disk participating in RAID, Storage Spaces, dynamic disks, or controller-level arrays (AMD-RAID, Intel RST/VROC, NVMe RAID, hardware RAID). Raw enumerators can expose RAID members as separate disks; check controller and storage-pool metadata, not just USB/bus type.
5. **One eligible target at a time during destructive stages.** All other USB storage devices must be physically unplugged or disconnected. The script refuses to proceed if more than one removable candidate is present.
6. **Dry-run is the default.** Destructive commands require an explicit destructive flag and a typed confirmation containing the target serial and a fixed approval phrase.
7. **Hard refusals:** wrong bus type, internal/system disk, RAID/Storage Spaces/dynamic/controller member, unexpected size, existing OS marker, missing/duplicate serial, or ambiguous match.
8. **Rehearse before touching the final drive.** Validate in a VM with disk passthrough first; a sacrificial USB is optional.
9. **No unattended destructive commands.** No `yes | ...`, no auto-answer prompts, no blanket "erase all" commands.
10. **Log every destructive action.** Record chosen serial, model, size, timestamps, commands, RAID/controller membership results, and confirmations in a transcript outside the target disk.
11. **Separate approval for the final write.** Entering implementation mode authorizes planning and testing only, not the final overwrite. The final write is a distinct, explicitly confirmed gate.

## Stage 0 Git Isolation

The repository is created as a standalone repository at `C:\projects\EmergenC` with a private GitHub remote and no connection to any existing project repository or worktree. Stage 0 checks local/global git config, included configs, credential helpers, remotes, and submodules to confirm nothing points back to an existing repository.

## Secrets and Personal Data

- No secrets, credentials, passphrases, recovery keys, or personal documents belong in this repository.
- Personal documents go in the VeraCrypt container on the exFAT volume.
- Store the VeraCrypt volume-header backup and passphrase/recovery material off the drive.
