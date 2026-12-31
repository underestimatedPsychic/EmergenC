// Survival on a Stick parametric barbed hose spigot / adapter
// CC0-1.0 - dimensions are in millimetres.
//
// A barbed push-on spigot with a flange. Common uses: garden hose to bucket,
// siphon hose to container, washing machine / drain hose splice, water filter
// inlet. For water, print in PETG with 4+ perimeters; PLA softens around 55 C.
//
// Measure the hose INNER diameter and set hose_diameter to it. The barb
// outer diameter is hose_diameter + 2 * barb_depth, which stretches the hose
// slightly for a tight friction fit.

hose_diameter   = 16;   // [4:0.5:50]  Hose inner diameter
barb_depth      = 1.0;  // [0.3:0.1:3] Height of each barb ridge
barb_count      = 3;    // [1:1:8]     Number of barb ridges
barb_pitch      = 8;    // [4:0.5:30]  Spacing between barb ridges
spout_length    = 40;   // [10:1:150]  Total spigot length
bore_diameter   = 10;   // [2:0.5:48]  Inner flow bore
flange_diameter = 28;   // [8:1:150]   Flange diameter at the base
flange_thickness= 3;    // [1:0.5:20]  Flange thickness
wall            = 1.8;  // [0.8:0.2:5] Minimum wall of the tube

$fn = 96;

tube_outer_r = bore_diameter / 2 + wall;
barb_outer_r = hose_diameter / 2 + barb_depth;
stem_outer_r = max(tube_outer_r, hose_diameter / 2 - 0.2);
flange_r     = flange_diameter / 2;

assert(bore_diameter > 0, "bore_diameter must be positive");
assert(barb_outer_r > stem_outer_r, "barb_outer_r must exceed the stem radius; check hose_diameter/wall/bore_diameter");
assert(bore_diameter < hose_diameter, "bore_diameter should be smaller than the hose inner diameter");
assert(flange_diameter >= hose_diameter + 4, "flange_diameter must be at least hose_diameter + 4 mm");
assert(barb_count * barb_pitch + flange_thickness <= spout_length, "spout_length is too short for the barbs and flange");
assert(spout_length > flange_thickness + 4, "spout_length must exceed the flange thickness by at least 4 mm");

// Sawtooth barb outline on top of the stem.
function barb_points() = [
    for (i = [0 : barb_count - 1]) each [
        [barb_outer_r, flange_thickness + i * barb_pitch],
        [barb_outer_r, flange_thickness + i * barb_pitch + barb_pitch * 0.55],
        [stem_outer_r, flange_thickness + i * barb_pitch + barb_pitch * 0.85],
    ]
];

module outer_profile() {
    pts = concat(
        [[0.01, 0]],
        [[flange_r, 0], [flange_r, flange_thickness], [stem_outer_r, flange_thickness]],
        barb_points(),
        [[stem_outer_r, spout_length], [0.01, spout_length]]
    );
    polygon(points = pts);
}

difference() {
    rotate_extrude($fn = $fn) outer_profile();
    translate([0, 0, -1])
        cylinder(d = bore_diameter, h = spout_length + 2, $fn = $fn);
}
