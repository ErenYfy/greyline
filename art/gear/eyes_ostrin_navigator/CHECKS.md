# Ostrin Navigator

FBX readback in Head space at 280 mm per stud. Overall width 1.2540, height 0.3214, depth 1.0848 studs.

| Mesh | Triangles | Minimum guaranteed head gap (mm) |
|---|---:|---:|
| Head_Frame | 2232 | 1.575 |
| Head_Lens | 312 | 12.657 |
| Head_Pads | 376 | 2.800 |
| Head_Tips | 248 | 2.422 |
| Total | 3168 | 1.575 |

Zero head intersections. Each triangle clears a supporting plane of the 336 mm cube rounded by 72 mm, using the direction from the inner cube to the triangle centroid. All parts lie above the torso in neutral pose. Identity transforms, one UV set per mesh, zero UV overlaps across the atlas by triangle separation test.
