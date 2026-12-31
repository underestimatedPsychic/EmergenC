// Survival on a Stick parametric washer / spacer
// CC0-1.0 - measure before printing; dimensions are in millimetres.
//
// Open in OpenSCAD and edit the parameters (or use the Customizer panel),
// then press F6 to render and export STL (File > Export > Export as STL).

outer_diameter = 16;   // [2:0.1:100] Outer diameter
inner_diameter = 8.2;  // [1:0.05:80]  Bore (clearance) diameter
thickness      = 2;    // [0.4:0.1:40] Thickness
count          = 1;    // [1:1:20]     How many to print (laid out in a row)
gap            = 3;    // [1:0.5:20]   Gap between parts along X
chamfer        = 0.4;  // [0:0.05:2]   Edge chamfer, 0 = sharp edges

$fn = 96;

assert(inner_diameter > 0, "inner_diameter must be positive");
assert(outer_diameter > inner_diameter + 0.4, "outer_diameter must exceed inner_diameter by at least 0.4 mm");
assert(thickness > 0, "thickness must be positive");

// Keep the chamfer small enough to fit in the ring and the thickness.
chamfer_safe = min(chamfer, thickness / 2 - 0.01, (outer_diameter - inner_diameter) / 4 - 0.01);

module washer_profile() {
    c = max(chamfer_safe, 0);
    ro = outer_diameter / 2;
    ri = inner_diameter / 2;
    polygon(points = [
        [ri, 0],
        [ro - c, 0],
        [ro, c],
        [ro, thickness - c],
        [ro - c, thickness],
        [ri, thickness],
    ]);
}

module washer() {
    rotate_extrude($fn = $fn) washer_profile();
}

for (i = [0 : count - 1]) {
    translate([i * (outer_diameter + gap), 0, 0]) washer();
}
