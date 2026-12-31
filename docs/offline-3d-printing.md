# `/Printing` — Offline 3D Printing

Status: **pinned, staged, extracted, and host smoke-tested (2026-12-27)** — 7 tool/reference archives plus 15 repo-authored files (guide, README, 5 parametric models, 6 per-app launchers, models README). Not yet rehearsed inside a clean offline VM. Register: [payload.md](payload.md). Licenses: [THIRD_PARTY.md](../THIRD_PARTY.md).

## Why

A failure in a power cut or a flood often shows up as one small broken plastic part: a knob, a clip, a hose adapter, a foot. `/Printing` lets the drive measure, model, repair, slice and print that part offline using only free, portable Windows tools, plus a small set of parametric OpenSCAD models for the most common repairs.

## Drive layout

```
/Printing/
  README.html                 index page (folder map, quick tasks, portable settings, caveats)
  Printing-Guide.html         field guide: workflow, modeling tools, materials, slicer settings,
                              troubleshooting, calibration, portable settings, safety
  Start-Here.cmd              opens README.html
  OpenSCAD/                   OpenSCAD 2026.11-RC1 (openscad.exe GUI, openscad.com console)
    Start-OpenSCAD.cmd        launcher (redirects LOCALAPPDATA to data\localappdata)
    libraries/BOSL2/          BOSL2 2.0.794 (threads, gears, rounding, shapes)
  FreeCAD/                    FreeCAD 26.3 (bin\freecad.exe, bin\freecadcmd.exe)
    Start-FreeCAD.cmd         launcher (FREECAD_USER_HOME -> data\)
  OrcaSlicer/                 OrcaSlicer 2.5.5 portable (orca-slicer.exe + profiles/presets)
    Start-OrcaSlicer.cmd      launcher (--datadir data_dir, WebView2 cache in data_dir)
  MeshLab/                    MeshLab 2025.07d (meshlab.exe)
    Start-MeshLab.cmd         launcher
  Blender-4.5/                Blender 4.5.18 LTS (blender.exe)
    Start-Blender-4.5.cmd     launcher (BLENDER_USER_* -> data\)
  Blender-5.3/                Blender 5.3.1 (blender.exe)
    Start-Blender-5.3.cmd     launcher (BLENDER_USER_* -> data\)
  Models/                     spacer_washer, funnel, replacement_knob, hose_bottle_adapter,
                              tolerance_gauge (.scad) + README.md
```

The archives stay on the drive (`/Printing/*.zip|.7z|.tar.gz`) so tools can be re-extracted or re-verified; `Install-SurvivalOnAStickPayload.ps1` copies them and the repo helpers, `Update-SurvivalOnAStickPortableTools.ps1 -Folder Printing -Apply` extracts them into the folders above.

## Inventory (pinned 2026-12-27)

| Item id | Component | Version | Source | Download | Installed | License | Checksum |
|---|---|---|---:|---:|---:|---|---|
| `printing-openscad` | OpenSCAD (Windows x64 zip) | 2026.11-RC1 | `files.openscad.org/rc` (official signed RC) | 67 MB | 231 MB | GPL-2.0 | publisher `.sha256` matched |
| `printing-bosl2` | BOSL2 OpenSCAD library | 2.0.794 | GitHub tag source archive (`codeload`) | 7 MB | (in OpenSCAD) | BSD-2-Clause | computed at pin |
| `printing-freecad` | FreeCAD (Windows x64 7z) | 26.3 | GitHub `FreeCAD/FreeCAD` release asset | 345 MB | 1.79 GB | LGPL-2.1-or-later | GitHub asset digest matched |
| `printing-orcaslicer` | OrcaSlicer portable zip | 2.5.5 | GitHub `OrcaSlicer/OrcaSlicer` release asset | 195 MB | 541 MB | AGPL-3.0 | GitHub asset digest matched |
| `printing-meshlab` | MeshLab (Windows zip) | 2025.07d | GitHub `cnr-isti-vclab/meshlab` release asset | 76 MB | 163 MB | GPL-3.0 | GitHub asset digest matched |
| `printing-blender-4-5` | Blender LTS (Windows zip) | 4.5.18 | `download.blender.org/release/Blender4.5` | 380 MB | 880 MB | GPL-3.0-or-later | publisher `.sha256` matched |
| `printing-blender-5-3` | Blender (Windows zip) | 5.3.1 | `download.blender.org/release/Blender5.3` | 406 MB | 947 MB | GPL-3.0-or-later | publisher `.sha256` matched |
| `printing-*` (repo) | README, guide, 5 models, models README, 6 launchers, Start-Here | 1.0 | `content/Printing/` | ~35 KB | — | CC0-1.0 | SHA-256 in manifest |

Totals: ~1.5 GB archives, ~4.6 GB extracted.

## Models (all CC0-1.0, OpenSCAD, no external libraries)

| Model | Purpose | Notes |
|---|---|---|
| `spacer_washer.scad` | Washers, spacers | `outer_diameter`, `inner_diameter`, `thickness`, `count`, `gap`, `chamfer` |
| `funnel.scad` | Funnel for fluids/powders | `top_diameter`, `spout_diameter`, `spout_length`, `cone_height`, `wall` |
| `replacement_knob.scad` | Knob replacement | `shaft_type` (`d`/`round`), `shaft_diameter`, `shaft_depth`, `shaft_flat`, optional `set_screw_hole`, `flutes` |
| `hose_bottle_adapter.scad` | Barbed hose spigot with flange | `hose_diameter` (hose ID), `barb_depth`, `barb_count`, `bore_diameter`, `flange_diameter` |
| `tolerance_gauge.scad` | Clearance calibration strip + pin | `base_diameter`, `step` (0.1 mm default), `hole_count` |

All five rendered to binary STL with OpenSCAD 2026.11-RC1 (Manifold backend) with no warnings: 56 KB / 75 KB / 109 KB / 131 KB / 209 KB.

## Installation and use

```powershell
# staging host, with the repo checked out
.\scripts\Get-SurvivalOnAStickPayload.ps1 -ItemId printing-* -Download
.\scripts\Install-SurvivalOnAStickPayload.ps1 -DriveLetter E -Apply          # archives + repo files
.\scripts\Update-SurvivalOnAStickPortableTools.ps1 -Destination E:\Printing -Folder Printing -Apply
```

`Update-SurvivalOnAStickPortableTools.ps1` needs `7z.exe` (FreeCAD `.7z`) and `tar.exe` (BOSL2 `.tar.gz`) on the host doing the extraction.

On the drive: `Start-Here.cmd` opens the index; every app has a `Start-*.cmd` launcher; OpenSCAD models open via OpenSCAD's File > Open or the Customizer. The offline workflow is: measure -> model/adapt -> (MeshLab check) -> OrcaSlicer slice -> export G-code to SD card. Details in `Printing-Guide.html`.

## Portability (verified on host, 2026-12-27)

| App | What the launcher does | Verified behaviour |
|---|---|---|
| OpenSCAD | sets `LOCALAPPDATA=<app>\data\localappdata` | Qt caches land in the redirected folder; no new files in the real `%LOCALAPPDATA%\OpenSCAD`; **preferences still go to `HKCU\Software\OpenSCAD\OpenSCAD`** (no portable mode upstream, issue openscad/openscad#5870) |
| OrcaSlicer | `--datadir data_dir`, `WEBVIEW2_USER_DATA_FOLDER=data_dir\EBWebView`, creates `data_dir` | With `--datadir`: wrote `OrcaSlicer.conf`, `user\`, `cache\`, `log\`, `printers\` into `data_dir`, no `%APPDATA%\OrcaSlicer`. Without `--datadir` but with `data_dir` present: same result (auto-detected). With `WEBVIEW2_USER_DATA_FOLDER`: WebView2 `EBWebView` stayed in `data_dir`, `%LOCALAPPDATA%\OrcaSlicer` not created. |
| FreeCAD | `FREECAD_USER_HOME=<app>\data` | `freecadcmd -c` reported `getUserAppDataDir()` and `getUserConfigDir()` = `C:\ec-print-test\FreeCAD\data\`, wrote `user.cfg`/`system.cfg`/`Mod`/`temp` there, `%APPDATA%\FreeCAD` not created |
| Blender 4.5 / 5.3 | `BLENDER_USER_CONFIG`, `BLENDER_USER_SCRIPTS`, `BLENDER_USER_DATAFILES`, `BLENDER_USER_EXTENSIONS` under `data\` | `blender --background --factory-startup --python-expr` printed `4.5.18 LTS` and `bpy.utils.user_resource('CONFIG'|'SCRIPTS'|'EXTENSIONS')` under `C:\ec-print-test\Blender-4.5\data\...`; `%APPDATA%\Blender Foundation` not created |
| MeshLab | none | Launched; no files written next to the exe; preferences stored in `HKCU\Software\VCG` |

## Smoke tests (host, `C:\ec-print-test`)

- `Update-SurvivalOnAStickPortableTools.ps1 -Destination C:\ec-print-test -Folder Printing -Apply` extracted all 7 items and wrote `tools-manifest.json` with 7 entries.
- `openscad.com --version` -> `OpenSCAD version 2026.11-RC1`; all five models rendered to binary STL, exit 0; `include <BOSL2/std.scad>` resolved from `OpenSCAD\libraries` without `OPENSCADPATH` (test cuboid rendered, 204 KB).
- `FreeCADCmd.exe -c` -> `FreeCAD.Version()` = `['26', '3', '0']`.
- `blender.exe --background --factory-startup` -> `4.5.18 LTS` (5.3.1 extracted; same layout).
- `orca-slicer.exe --datadir ...` GUI started, wrote profile/config into `data_dir` (log shows `OrcaSlicer Version 2.5.5 build 3c88cf76`), no AppData config.
- `meshlab.exe` GUI started and closed cleanly.
- Re-extraction (`-Apply -Force`) preserves `data`, `data_dir`, OpenSCAD `libraries` (BOSL2) and the `Start-*.cmd` launchers.

## Update checks

| Item(s) | `updateCheck` | Notes |
|---|---|---|
| `printing-openscad` | `urlRegex` on `https://files.openscad.org/rc/` | Version like `2026.11-RC1`; when the final release replaces the RC, bump the manifest version manually (RC sorts above the plain version in the comparator) |
| `printing-orcaslicer` | `github` `OrcaSlicer/OrcaSlicer` (`_x64_portable.zip`, tag `v*`) | Repo moved from `SoftFever/OrcaSlicer`; the new owner is used |
| `printing-freecad` | `github` `FreeCAD/FreeCAD` (`FreeCAD_*-Windows-x86_64.7z`) | Tag has no `v` prefix |
| `printing-meshlab` | `github` `cnr-isti-vclab/meshlab` (`MeshLab*d?-windows_x86_64.zip`, version from `MeshLab-<v>` tag) | Pinned `2025.07d` (patch build inside the `MeshLab-2025.07` release) |
| `printing-blender-4-5`, `printing-blender-5-3` | `urlRegex` on the release directory | `blender-<v>-windows-x64.zip`; each line is tracked separately |
| `printing-bosl2` | `github` with `tagArchive: true` | No release assets; uses the tag source tarball (`codeload`) and `fileNameTemplate` |

`Update-SurvivalOnAStickAll.ps1 -CheckOnly` reports all seven as up to date with no errors (2026-12-27 run: 9 unrelated updates elsewhere, 59 up to date, 12 manual).

## Decisions and caveats

- **PrusaSlicer was considered and left out**: OrcaSlicer is a PrusaSlicer fork with a superset of printer profiles (including Prusa), so one slicer covers the drive and saves ~100 MB. PrusaSlicer can be added later (`prusa3d/PrusaSlicer` zip asset).
- **Cura is not included**: Windows builds are installer-only (`.exe`/`.msi`), not a portable zip.
- **OpenSCAD version**: GitHub's latest release is 2021.01; the official release candidate `2026.11-RC1` (signed, sha256 published) is used instead for the Manifold backend and modern UI.
- **Blender 4.5.18 vs 5.3.1**: both included on the user's request; 4.5 is LTS.
- **Blender 3D Print Toolbox** is an extension in 4.2+ and not bundled; MeshLab + Blender's own mesh checks cover repair offline.
- **BOSL2** is extracted whole (includes `examples`, `tutorials`, `tests`, `.github`); `libraries` is in OpenSCAD's `preserve` list.
- **No STL library**: model licensing varies; copy your own curated STL folder onto the drive.
- **No resin/SLA, firmware flashing, or printer electronics**.
- Font/text: models avoid `text()` so no system font is required.
- OrcaSlicer's online services (model sharing, update checks) fail offline; that is expected. Slice one model for your printer while online so its presets exist in `data_dir`.
