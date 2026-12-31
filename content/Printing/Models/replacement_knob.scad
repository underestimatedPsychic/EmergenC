// Survival on a Stick parametric replacement knob (appliance, tool, furniture)
// CC0-1.0 - dimensions are in millimetres. Measure the old knob's shaft:
// most appliance knobs use a D-shaft; tool and furniture knobs often use a
// round shaft with a set screw.
//
// shaft_type: "d" = D-shaft (round bore with one flat), "round" = plain round bore.

knob_diameter   = 32;   // [10:0.5:120] Body diameter
knob_height     = 20;   // [6:0.5:80]   Body height
flutes          = 0;    // [0:1:24]     0 = smooth round, >= 6 = fluted grip (6..12 typical)
top_chamfer     = 1.2;  // [0:0.1:5]    Chamfer on the top edge
skirt_diameter  = 36;   // [0:0.5:120]  Base skirt diameter (0 = no skirt)
skirt_height    = 2;    // [0:0.1:20]   Base skirt height

shaft_type      = "d";  // ["d", "round", ""] Shaft bore style
shaft_diameter  = 6;    // [2:0.1:30]   Shaft diameter (bore diameter)
shaft_depth     = 14;   // [4:0.5:60]   Bore depth from the bottom
shaft_flat      = 0.75; // [0.5:0.05:1]  D-shaft: fraction of the diameter kept on the flat side (0.75 = typical)

set_screw_hole  = true; // [false, true] Add a radial set-screw hole
set_screw_d      = 3.2; // [1:0.1:10]   Set-screw hole diameter (3.2 for M3, 4.2 for M4)
set_screw_z      = 8;   // [1:0.5:60]   Set-screw height above the base
set_screw_angle  = 0;   // [0:15:345]   Set-screw angle in degrees (0 = +X side)

$fn = 96;

assert(knob_height > 4, "knob_height must be more than 4 mm");
assert(knob_diameter > shaft_diameter + 4, "knob_diameter must exceed shaft_diameter by at least 4 mm");
assert(shaft_depth < knob_height - 1.5, "shaft_depth leaves less than 1.5 mm of solid top");
assert(skirt_diameter == 0 || skirt_diameter >= knob_diameter, "skirt_diameter must be 0 or at least knob_diameter");
assert(set_screw_z > 1 && set_screw_z < shaft_depth + 2, "set_screw_z should sit inside the bore depth");
assert(flutes == 0 || flutes >= 6, "flutes must be 0 or at least 6");

body_segments = flutes > 0 ? flutes * 2 : $fn;

module body_outline() {
    polygon(points = [
        [0.01, 0],
        [knob_diameter / 2, 0],
        [knob_diameter / 2, knob_height - top_chamfer],
        [knob_diameter / 2 - top_chamfer, knob_height],
        [0.01, knob_height],
    ]);
}

module knob_body() {
    rotate_extrude($fn = body_segments) body_outline();
}

module skirt() {
    if (skirt_diameter > 0 && skirt_height > 0) {
        cylinder(d = skirt_diameter, h = skirt_height, $fn = $fn);
    }
}

module shaft_bore() {
    translate([0, 0, -0.5])
        cylinder(d = shaft_diameter, h = shaft_depth + 0.5, $fn = $fn);
    if (shaft_type == "d") {
        // Cut a flat on the +X side of the bore.
        flat_x = shaft_diameter / 2 * shaft_flat;
        translate([flat_x, -shaft_diameter, -0.5])
            cube([shaft_diameter, shaft_diameter * 2, shaft_depth + 0.5]);
    }
}

module set_screw() {
    if (set_screw_hole) {
        rotate([0, 0, set_screw_angle])
            translate([0, 0, set_screw_z])
                rotate([0, 90, 0])
                    cylinder(d = set_screw_d, h = knob_diameter + 2, center = false, $fn = 32);
    }
}

difference() {
    union() {
        skirt();
        knob_body();
    }
    shaft_bore();
    set_screw();
}
