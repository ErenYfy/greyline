# Varrow MT fit and export

Blender 5.3, neutral R15 Head. Dimensions from FBX readback at 280 mm per stud.

| Measurement | mm | Studs |
|---|---:|---:|
| Overall width including hardware | 447.6 | 1.599 |
| Shell width | 414 | 1.479 |
| Hardware beyond shell per side | 16.8 | 0.060 |
| Crown above head including loop | 69.8 | 0.249 |
| Centre rear rim below head top | 211 | 0.754 |
| Lowest brim over brows above Head centre | 34 | 0.121 |
| Brim above eyebrow top (25 mm) | 9 | 0.032 |
| Minimum guaranteed clearance | 3.309 | 0.0118 |

The rear skirt follows the low return behind the ear in the reference. Its hidden centre profile and rear harness are inferred. The shell alone rises 66.6 mm above the head.

Each triangle clears a supporting plane of the 336 mm rounded cube (72 mm radius). Zero intersections. The smallest conservative bound occurs on the harness. Shell clearance is at least 4.80 mm. This test covers the neutral proxy only.

| Head mesh | Triangles |
|---|---:|
| Head_Shell | 1,724 |
| Head_Trim | 976 |
| Head_Shroud | 784 |
| Head_Panels | 1,244 |
| Head_Rails | 1,744 |
| Head_Harness | 1,536 |
| **Total** | **8,008** |

Zero UV overlaps across the shared atlas. All UVs in the unit square. FBX readback verified identity transforms, vertex positions and one UV set per mesh. Four 1024 x 1024 PBR maps. All five previews use the same studio lighting and exposure.
