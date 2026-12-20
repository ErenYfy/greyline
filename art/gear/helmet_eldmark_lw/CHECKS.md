# Eldmark LW Shell fit and export

Blender 5.3.1 FBX readback in Head space. One stud equals 280 mm. The neutral R15 proxy is a 336 mm cube with 72 mm edge radii. The eyebrow line is the top of the bars, 25 mm above Head centre.

| Measurement | mm | Studs |
|---|---:|---:|
| Overall width including binding | 448 | 1.600 |
| Shell width before binding | 442 | 1.579 |
| Crown above head top | 70 | 0.250 |
| Centre rear rim below head top | 242 | 0.864 |
| Lowest side flare below brow | 112 | 0.400 |
| Lowest brim over brows above Head centre | 33.67 | 0.120 |
| Brim above brow line | 8.67 | 0.031 |
| Minimum guaranteed head clearance | 3.227 | 0.0115 |

Each exported triangle clears a supporting plane of the rounded head. The smallest lower bound occurs at the harness. Shell clearance is at least 10.55 mm. Zero head intersections in neutral pose.

| Mesh | Triangles |
|---|---:|
| Head_Shell | 3020 |
| Head_Trim | 1008 |
| Head_Bolts | 688 |
| Head_Harness | 2244 |
| Total | 6960 |

Zero UV overlaps across the shared atlas by triangle separating-axis test. FBX readback confirmed identity transforms, matching vertex positions and one UV set per mesh. Four 1024 x 1024 PBR maps. All five renders use the same lights and exposure.
