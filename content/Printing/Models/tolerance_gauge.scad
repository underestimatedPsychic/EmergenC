// Survival on a Stick clearance / tolerance gauge
// CC0-1.0 - dimensions are in millimetres.
//
// Print the gauge and try the pin in each hole. The first hole the pin slides
// into with light drag shows the clearance your printer+filament needs.
// Use that number when editing the other Survival on a Stick models (for example a shaft
// bore = shaft diameter + clearance).
//
// Holes run left to right, smallest to largest: base_diameter + i * step.

base_diameter   = 8;     // [4:0.5:30]   Pin diameter (and first hole diameter)
step            = 0.1;   // [0.05:0.05:0.5] Added diameter per hole
hole_count      = 7;     // [3:1:12]     Number of test holes
plate_width     = 12;    // [8:0.5:40]   Plate width (Y)
plate_thickness = 4;     // [1:0.5:20]   Plate thickness
hole_gap        = 3;     // [1:0.5:15]   Gap between adjacent holes
pin_length      = 30;    // [10:1:80]    Pin length
pin_chamfer     = 0.5;   // [0:0.1:3]    Chamfer on the pin ends

$fn = 96;

hole_diameters = [for (i = [0 : hole_count - 1]) base_diameter + i * step];
pitch = base_diameter + hole_count * step + hole_gap;
plate_length = hole_count * pitch + hole_gap;

assert(base_diameter > 0, "base_diameter must be positive");
assert(step > 0, "step must be positive");
assert(plate_width >= base_diameter + hole_count * step + 2, "plate_width must exceed the largest hole by at least 2 mm");
assert(pin_length > plate_thickness, "pin_length must be longer than the plate");

module plate() {
    difference() {
        cube([plate_length, plate_width, plate_thickness]);
        for (i = [0 : hole_count - 1]) {
            x = hole_gap + i * pitch + (base_diameter + (hole_count - 1) * step) / 2;
            translate([x, plate_width / 2, -0.5])
                cylinder(d = hole_diameters[i], h = plate_thickness + 1, $fn = $fn);
        }
    }
}

module pin() {
    c = min(pin_chamfer, pin_length / 4 - 0.01, base_diameter / 4 - 0.01);
    rotate_extrude($fn = $fn)
        polygon(points = [
            [0.01, 0],
            [base_diameter / 2 - c, 0],
            [base_diameter / 2, c],
            [base_diameter / 2, pin_length - c],
            [base_diameter / 2 - c, pin_length],
            [0.01, pin_length],
        ]);
}

plate();
// Pin placed beside the plate, lying along Y (print it flat on the bed).
translate([plate_length / 2, plate_width + 8 + pin_length / 2, base_diameter / 2])
    rotate([90, 0, 0])
        pin();
