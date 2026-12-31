// Survival on a Stick parametric funnel
// CC0-1.0 - dimensions are in millimetres. Print spout-down or mouth-down
// with supports only if your printer needs them; a 1.2 mm wall prints fine
// with 0.4 mm nozzle and 3 perimeters.

top_diameter     = 100;  // [20:1:250] Mouth (outer) diameter
spout_diameter   = 16;   // [4:0.5:60] Spout bore (inner) diameter
spout_length     = 25;   // [5:1:120]  Straight spout length
cone_height      = 55;   // [10:1:200] Funnel cone height
wall             = 1.6;  // [0.8:0.2:6] Wall thickness

$fn = 128;

assert(top_diameter > spout_diameter + 2 * wall + 2, "top_diameter is too small for the spout plus wall thickness");
assert(spout_length > 0 && cone_height > 0, "spout_length and cone_height must be positive");
assert(wall >= 0.8, "wall below 0.8 mm is fragile and hard to print");

spout_outer_r = spout_diameter / 2 + wall;
top_outer_r   = top_diameter / 2;
top_inner_r   = top_outer_r - wall;
spout_inner_r = spout_diameter / 2;

module funnel_profile() {
    polygon(points = [
        [spout_outer_r, 0],
        [spout_outer_r, spout_length],
        [top_outer_r, spout_length + cone_height],
        [top_inner_r, spout_length + cone_height],
        [spout_inner_r, spout_length],
        [spout_inner_r, 0],
    ]);
}

rotate_extrude($fn = $fn) funnel_profile();
