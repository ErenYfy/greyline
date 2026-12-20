# Calder Railback fit and export

Blender 5.3.1 FBX readback in neutral Head space, 280 mm per stud.

| Measurement | mm | Studs |
|---|---:|---:|
| Overall width including bolts | 450.2 | 1.608 |
| Shell width | 408 | 1.457 |
| Rail lip beyond shell per side | 15 | 0.054 |
| Bolt tip beyond shell per side | 21.1 | 0.075 |
| Crown above head top | 70 | 0.250 |
| Centre rear rim below head top | 98 | 0.350 |
| Lowest brim over brows above Head centre | 34 | 0.121 |
| Brim above eyebrow top (25 mm) | 9 | 0.032 |
| Minimum guaranteed clearance | 1 | 0.00357 |

Every exported triangle clears a supporting plane of the 336 mm rounded cube with 72 mm edge radii. Zero head intersections. The harness sets the minimum clearance. The shell clears by at least 7.45 mm.

| Mesh | Triangles |
|---|---:|
| Head_Shell | 1724 |
| Head_Trim | 576 |
| Head_Shroud | 1044 |
| Head_Panels | 272 |
| Head_Rails | 2952 |
| Head_Harness | 1492 |
| Total | 8060 |

Zero UV overlaps across the shared atlas by triangle separating-axis test before export. All UVs within 0-1. FBX readback verified identity transforms, vertex positions and one UV set per mesh. Four 1024 x 1024 maps. All five views share lighting and exposure.
