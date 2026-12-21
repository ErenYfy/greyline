# Calder CB Bump Helmet

Measured at 280 mm per stud on a 336 mm cube with 72 mm edge radii. Overall dimensions include the shroud, dial, rails and chin cup.

| Measurement | Studs | mm |
|---|---:|---:|
| Width | 1.5178 | 424.98 |
| Height | 1.3932 | 390.10 |
| Depth | 1.5695 | 439.45 |
| Shell width | 1.3786 | 386.00 |
| Hardware extension per side | 0.0696 | 19.49 |
| Shell crown above head | 0.2393 | 67.00 |
| Crown including loop above head | 0.2575 | 72.10 |
| Centre rear rim below head top | 0.3500 | 98.00 |
| Brim above eyebrow top | 0.0321 | 9.00 |
| Minimum head clearance | 0.0107 | 3.00 |
| Minimum shell clearance | 0.0120 | 3.37 |
| Vertical gap above torso | 0.0643 | 18.00 |

Zero head intersections. For each triangle the builder projects a candidate point onto the 192 mm inner cube and checks separation along the resulting normal against the cube expanded by 72 mm. The minimum lower bound and measured closest point agree at 3.00 mm on the rear harness.

| Mesh | Triangles |
|---|---:|
| Head_Shell | 1756 |
| Head_Trim | 1248 |
| Head_Panels | 944 |
| Head_Rails | 1824 |
| Head_Harness | 1444 |
| Head_Shroud | 1076 |
| **Total** | **8292** |

Export readback confirmed identity local transforms, one UV set per mesh and zero overlaps across the shared atlas. Triangle pairs with overlapping UV bounds were tested on the six edge normals with a tolerance of 0.00001 pixels. All four maps are 1024 x 1024. The five studio views use fixed lights and exposure.
