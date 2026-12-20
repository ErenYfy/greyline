# Grimwald OT-2 fit checks

FBX readback in studs at 0.28 m per stud. The UpperTorso origin sits 0.20 above the combined torso centre.

| Measurement | Studs |
|---|---:|
| Width including keepers | 2.122 |
| Height | 2.266 |
| Depth including rear loop | 1.388 |
| Front projection beyond torso | 0.196 |
| Hem below torso | 0.190 |
| Minimum torso clearance | 0.008 |
| Head clearance lower bound | 0.0078 |
| Hanging arm clearance per side | 0.009 |

Zero intersections in neutral pose. Every triangle clears a supporting plane of each rounded box. Torso 2 x 1 x 2, radius 0.075. Head 1.2 cube, radius 0.19. Arms 1 x 1 x 2, radius 0.085, centres at X +/-1.570. Flush arms at +/-1.500 would clip the side wraps.

| Mesh | Triangles |
|---|---:|
| UpperTorso_Shell | 4040 |
| UpperTorso_Webbing | 6120 |
| UpperTorso_Hardware | 448 |
| UpperTorso_Closure | 404 |
| Total | 11012 |

Identity transforms and one UV set per mesh verified in FBX. Zero UV overlaps across the atlas. All 318 charts use monotone rectangular grids with disjoint pixel bounds and six pixels between adjacent charts. Four shared 1024 x 1024 maps.
