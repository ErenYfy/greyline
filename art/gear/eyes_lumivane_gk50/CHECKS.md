# GK-50 export checks

FBX readback in Head space, 280 mm/stud. Overall width 1.2688, height 0.5000, depth 1.3393 studs.
The rim spans 316 mm. Shield centre sits 27 mm off the face.

| Mesh | Triangles | Minimum clearance (mm) |
|---|---:|---:|
| Head_Bar | 176 | 7.9442 |
| Head_Fold | 88 | 10.5180 |
| Head_Frame | 1456 | 2.2976 |
| Head_Lens | 384 | 21.0730 |
| Head_Seal | 728 | 1.1662 |
| Head_Slider | 440 | 5.5165 |
| Head_Strap | 1032 | 1.9024 |

Total 4304 triangles. Minimum clearance 1.1662 mm.
Each triangle clears a supporting plane of the 336 mm rounded cube (72 mm radius).
All triangles lie within the vertical straight section. Minimum distances use projected
triangle edges and vertices against the 192 mm inner square, less the rounding radius.
Zero head intersections. All vertices above the torso. Neutral pose only.

Identity transforms, one UV set per mesh. Zero positive-area UV overlaps across the shared atlas
by triangle separating-axis tests. Four 1024 x 1024 PNGs.
