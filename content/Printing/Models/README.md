# Survival on a Stick parametric print models (OpenSCAD)

Five small, self-contained OpenSCAD models for common repairs. All are CC0-1.0.
Dimensions are in millimetres. No external libraries are needed.

| File | Purpose | Key parameters |
|---|---|---|
| `spacer_washer.scad` | Washers, spacers, standoffs | `outer_diameter`, `inner_diameter`, `thickness`, `count` |
| `funnel.scad` | Funnel (auto fluids, filling containers) | `top_diameter`, `spout_diameter`, `spout_length`, `cone_height`, `wall` |
| `replacement_knob.scad` | Appliance / furniture / tool knob replacement | `knob_diameter`, `knob_height`, `shaft_type` (`d` or `round`), `shaft_diameter`, `shaft_depth`, `shaft_flat`, `set_screw_hole` |
| `hose_bottle_adapter.scad` | Barbed hose spigot / adapter with flange | `hose_diameter` (hose ID), `barb_depth`, `barb_count`, `bore_diameter`, `flange_diameter` |
| `tolerance_gauge.scad` | Clearance calibration strip + pin | `base_diameter`, `step`, `hole_count` |

## How to use

1. Open the model in OpenSCAD (`OpenSCAD\Start-OpenSCAD.cmd`, then File > Open, or drag the `.scad` file onto `openscad.exe`).
2. Change the parameters at the top of the file, or open the **Customizer** panel (Window > Customizer) and edit them there.
3. Press **F6** to render, check the preview, then **File > Export > Export as STL** (or 3MF).
4. Open the STL in OrcaSlicer (`OrcaSlicer\Start-OrcaSlicer.cmd`), pick your printer and filament, slice, and save the G-code to the SD card.

## Command line (batch rendering)

`openscad.com` is the console build of OpenSCAD; it renders without opening the GUI:

```powershell
# from a shell in OpenSCAD\, render the defaults to STL
.\openscad.com -o ..\..\out\spacer_washer.stl ..\Models\spacer_washer.scad

# override parameters without editing the file
.\openscad.com -D outer_diameter=22 -D inner_diameter=10.3 -D thickness=3 -o washer.stl ..\Models\spacer_washer.scad

# export a parameter manifest to keep with the print
.\openscad.com -o params.json -p params.json ..\Models\funnel.scad
```

The default `--backend` is Manifold (fast, watertight). The preview (`F5`) is fine for most models; F6 renders the final mesh.

## Design notes

- **Measure with calipers (or a ruler)** and add clearance: 0.2-0.3 mm for a snug slip fit on FDM, 0.4-0.5 mm for a free fit. Use `tolerance_gauge.scad` once to find your number.
- **Minimum wall:** 0.8 mm for decorative, 1.2-1.6 mm for anything holding weight; 3-4 perimeters at 0.4 mm nozzle.
- **Print orientation:** cylinders and holes are most accurate printed vertically; flat bottoms print without supports.
- **Water parts:** print in PETG (not PLA) with 4+ perimeters and check for leaks before relying on it. FDM prints are not food-safe (layer lines harbour bacteria) and are not certified for potable water plumbing.
- **Knobs on D-shafts:** measure the shaft diameter across the round part and the distance across the flat; `shaft_flat` = flat width / diameter (typically 0.75). Start with `shaft_diameter` = measured shaft + 0.2 mm.
- The models avoid `assert()`-triggering parameter combinations; if a value is out of range OpenSCAD reports the assertion with a readable message.

## Provenance

Authored for Survival on a Stick (CC0-1.0). Rendered and checked with OpenSCAD 2026.11-RC1 (Manifold backend).
