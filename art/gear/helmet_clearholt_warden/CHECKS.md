# Clearholt Warden fit and export

Blender 5.3.1 FBX readback in Head space, 280 mm per stud. The neutral R15 proxy measures 336 mm on each axis with a 72 mm edge radius.

| Measurement | mm | Studs |
|---|---:|---:|
| Overall width including bolts | 424.21 | 1.5150 |
| Shell width | 416.00 | 1.4857 |
| Crown above head top | 69.50 | 0.2482 |
| Centre rear rim below head top | 98.00 | 0.3500 |
| Lowest brim over brows above Head centre | 34.83 | 0.1244 |
| Eyebrow top above Head centre | 25.00 | 0.0893 |
| Brim above eyebrow top | 9.83 | 0.0351 |
| Minimum guaranteed head clearance | 2.39 | 0.0085 |
| Shell clearance lower bound | 5.32 | 0.0190 |

Every triangle clears a supporting plane of the rounded head. The tightest bound occurs at the chin buckle. Zero head intersections in neutral pose. The rear measurement uses the centre of the nape, with lower skirts behind the ears.

| Mesh | Triangles |
|---|---:|
| Head_Shell | 4,028 |
| Head_Trim | 1,008 |
| Head_Liner | 184 |
| Head_Hardware | 720 |
| Head_Shroud | 864 |
| Head_Harness | 1,460 |
| **Total** | **8,264** |

Zero UV overlaps across the final shared atlas. All triangles passed the separating-axis test after repacking. UVs are within the unit square. FBX readback confirmed identity transforms, matching vertex positions and one UV set per mesh. All previews use the same studio lights and exposure.
