# Kordava Lynx fit and export

Blender 5.3.1 FBX readback in Head space at 280 mm per stud. The neutral proxy is a 336 mm cube with 72 mm edge and corner radii.

| Measurement | mm | Studs |
|---|---:|---:|
| Overall width including hardware | 448 | 1.600 |
| Shell width | 410 | 1.464 |
| Crown button above head top | 70 | 0.250 |
| Bare dome above head top | 64.5 | 0.230 |
| Centre rear rim below head top | 244 | 0.871 |
| Lowest ear rim below brow centre | 126 | 0.450 |
| Brow centre above Head centre | 22 | 0.079 |
| Lowest front rim over brows above Head centre | 32 | 0.114 |
| Front rim above brow top | 7 | 0.025 |
| Minimum guaranteed head clearance | 1.00 | 0.00357 |
| Minimum guaranteed shell clearance | 4.09 | 0.0146 |

Every exported triangle clears a supporting plane of the rounded proxy. Zero head intersections in neutral pose. The harness is closest. The chin cup clears the torso by 3 mm.

| Head mesh | Triangles |
|---|---:|
| Head_Shell | 2,012 |
| Head_Trim | 856 |
| Head_Rails | 1,120 |
| Head_Comms | 292 |
| Head_Harness | 916 |
| **Total** | **5,196** |

Head_Rails contains just the two pivots. Their centres are 45 mm forward and 49 mm above Head centre. The bare shell extends 209.61 mm forward.

Zero UV overlaps across the shared atlas by triangle separating-axis test. One UV set per mesh and identity transforms verified in the FBX. Four 1024 × 1024 PNG maps. All five renders use the same studio lighting and exposure.
