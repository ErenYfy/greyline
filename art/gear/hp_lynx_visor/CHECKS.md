# Lynx Armoured Visor checks

Raised FBX bounds include both pivot caps. The actual helmet stub spacing determines the overall width. One stud equals 280 mm.

| Measurement | mm | Studs |
|---|---:|---:|
| Width | 462.00 | 1.650 |
| Height | 288.90 | 1.032 |
| Depth | 280.89 | 1.003 |
| Projection beyond forehead | 132.89 | 0.475 |
| Raised head clearance | 52.00 | 0.1857 |
| Raised torso clearance | 174.47 | 0.6231 |
| Lowered head clearance | 37.18–37.23 | 0.1328–0.1330 |
| Lowered torso clearance | 17.50 | 0.0625 |

Triangle supporting planes and closest-point estimates bound clearance to the rounded 336 mm head with 72 mm radius and the 560 × 280 × 448 mm torso with 26 mm radius. Zero body intersections. Triangle BVH tests against the mounted helmet FBX found zero intersections at 0° and -66°. The fixed peak intersects the moving shield between poses. Switch directly between states.

| Mesh | Triangles |
|---|---:|
| Head_Armour | 3,706 |
| Head_Seal | 2,364 |
| Head_Glass | 576 |
| Head_Hardware | 1,680 |
| **Total** | **8,326** |

FBX readback verified identity transforms, vertex positions and one UV set per mesh. Zero UV overlaps by triangle separating-axis tests within four disjoint atlas bands. Four 1024 × 1024 PNG maps. All six previews use the same lights and exposure.
