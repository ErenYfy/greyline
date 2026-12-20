# Eldmark LB Shell | FBX checks

Head space at 280 mm per stud. Measurements use the exported mesh in neutral pose.

| Measurement | mm | studs |
|---|---:|---:|
| Overall width | 443.510 | 1.5840 |
| Shell width | 406.000 | 1.4500 |
| Hardware beyond shell per side | 18.755 | 0.0670 |
| Crown above head | 69.800 | 0.2493 |
| Centre rear rim below head top | 99.000 | 0.3536 |
| Lowest front brim above centre | 33.000 | 0.1179 |
| Eyebrow top above centre | 25.000 | 0.0893 |
| Brim above brows | 8.000 | 0.0286 |
| Minimum guaranteed head clearance | 3.310 | 0.0118 |

The proxy is a 336 mm cube with 72 mm edge radii. Each triangle lies outside a supporting plane of the rounded cube. Zero intersections. The clearance is a conservative lower bound.

| Head mesh | Triangles |
|---|---:|
| Head_Shell | 1628 |
| Head_Trim | 576 |
| Head_Shroud | 1284 |
| Head_Panels | 1280 |
| Head_Rails | 2160 |
| Head_Harness | 1388 |
| **Total** | **8316** |

Identity transforms and one UV set per mesh. Zero UV overlaps across the shared atlas by triangle separation test. Four 1024 x 1024 maps.

