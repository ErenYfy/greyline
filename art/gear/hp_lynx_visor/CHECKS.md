# Lynx Armoured Visor checks

One stud equals 280 mm. The front span between the side fasteners is approximately 365 mm. The wraparound edges extend beyond the helmet's 440 mm pivot span. The nominal centre profile runs from -154 to +84 mm when lowered, with a 23 mm frame.

| Measurement | mm | Studs |
|---|---:|---:|
| Raised overall width | 462.93 | 1.653 |
| Raised height | 234.08 | 0.836 |
| Raised depth | 272.10 | 0.972 |
| Projection beyond 168 mm forehead | 124.07 | 0.443 |
| Raised head clearance | 36.22–36.28 | 0.129–0.130 |
| Raised torso clearance | 192.82 | 0.689 |
| Lowered head clearance | 27.67–27.68 | 0.099 |
| Lowered torso clearance | 22.93 | 0.082 |

Triangle supporting planes and closest-point estimates bound clearance to a rounded 336 mm head with 72 mm radius and a 560 × 280 × 448 mm torso with 26 mm radius. The mounted helmet FBX had zero triangle intersections at all 15 sampled poses from 0° to -70° in 5° increments.

| Mesh | Triangles |
|---|---:|
| Head_Armour | 4,070 |
| Head_Seal | 2,568 |
| Head_Glass | 468 |
| Head_Hardware | 1,680 |
| **Total** | **8,786** |

FBX readback verified identity transforms, vertex positions and one UV set per mesh. Triangle separating-axis tests found zero UV overlaps within the four disjoint atlas bands. All four PNG maps are 1024 × 1024. The six mounted previews are 800 × 800 and show one visor each. Only preview_down.png shows the lowered pose.
