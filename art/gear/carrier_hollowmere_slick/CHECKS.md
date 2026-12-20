# Hollowmere Slick Carrier fit and export

FBX readback in Blender 5.3.1. One stud equals 280 mm. The UpperTorso origin sits 0.2 studs above the centre of the combined torso, with 1.6 studs of UpperTorso and 0.4 of LowerTorso.

| Measurement | Studs |
|---|---:|
| Overall width | 2.0480 |
| Overall height | 1.9105 |
| Overall depth | 1.3335 |
| Minimum torso gap | 0.00578 |
| Minimum head gap | 0.05366 |
| Minimum hanging arm gap per side | 0.00600 |
| Band projection beyond each side | 0.02400 |

Zero intersections in the tested neutral pose. The rounded torso measures 2 × 2 × 1 studs and the arms measure 1 × 2 × 1 each, with 0.065 edge radii. The 1.2 cube head has a 0.255 radius. Each triangle clears a supporting plane of each proxy. The smallest certified torso bound is 0.00338 studs. Constrained minimization over candidate triangles gives the minimum distances above.

Hanging arms are centred at X ±1.53, allowing 0.030 studs between arm and torso. Flush arms at ±1.50 would overlap the bands by 0.024 studs. The studio views raise the arms to expose the bands and hide them for the side elevation. All five renders share the same lights and exposure.

| Mesh | Triangles |
|---|---:|
| UpperTorso_Binding | 984 |
| UpperTorso_Cordura | 1,412 |
| UpperTorso_Elastic | 1,608 |
| UpperTorso_Hardware | 3,280 |
| UpperTorso_Label | 44 |
| UpperTorso_Loop | 236 |
| UpperTorso_Pull | 280 |
| UpperTorso_Webbing | 572 |
| **Total** | **8,416** |

FBX vertex positions and identity transforms verified. One UV set per mesh. Separating-axis tests across the shared atlas found zero overlapping triangle interiors and zero collapsed UV triangles. Four 1024 × 1024 PNG maps.
