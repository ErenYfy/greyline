# Varrow HC Helmet

Blender 5.3.1 FBX readback in neutral Head space, 280 mm per stud. The fit proxy is a 336 mm cube with 72 mm edge and corner radii.

| Measurement | Studs | mm |
|---|---:|---:|
| Overall width across clamps | 1.500 | 420 |
| Shell width | 1.380 | 386.4 |
| Rail hardware beyond shell per side | 0.060 | 16.8 |
| Crown above head | 0.220 | 61.6 |
| Centre rear rim below head top | 0.350 | 98 |
| Lowest brim over brows above Head centre | 0.12143 | 34 |
| Eyebrow top above Head centre | 0.08929 | 25 |
| Brim above eyebrow top | 0.03214 | 9 |
| Minimum head clearance at harness | 0.00734 | 2.056 |
| Minimum shell clearance | 0.02407 | 6.739 |

Zero head intersections. The builder checks a separating plane for every triangle, giving a conservative 0.713 mm lower bound. A second check on the imported FBX minimized triangle distance to the 192 mm inner cube and subtracted the 72 mm rounding radius to obtain the clearances above.

| Mesh | Triangles |
|---|---:|
| Head_Shell | 1,724 |
| Head_Trim | 920 |
| Head_Shroud | 812 |
| Head_Panels | 976 |
| Head_Rails | 2,816 |
| Head_Harness | 1,712 |
| **Total** | **8,960** |

Identity transforms and one UV set per mesh verified in the FBX. Zero UV overlaps across the shared atlas after repacking and testing triangle pairs on all six separating axes. Four 1024 x 1024 PNGs verified. All five renders use the same studio lighting and exposure.
