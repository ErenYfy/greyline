# Ball Cap fit and export

Blender 5.3.1 FBX readback in neutral pose. One stud equals 280 mm.

| Measurement | mm | Studs |
|---|---:|---:|
| Width | 360.79 | 1.289 |
| Height | 180.00 | 0.643 |
| Depth including visor | 461.00 | 1.646 |
| Crown above head top | 37.00 | 0.132 |
| Minimum head clearance | 0.554 | 0.00198 |
| Vertical gap to torso top plane | 193.00 | 0.689 |

| Mesh | Triangles | Minimum head gap (mm) |
|---|---:|---:|
| Head_Twill | 3,592 | 0.554 |
| Head_Visor | 1,328 | 4.722 |
| Head_Loop | 424 | 2.529 |
| Head_Webbing | 136 | 6.000 |
| Total | 5,480 | 0.554 |

Zero body intersections. Each triangle clears a supporting plane of the 336 mm rounded cube with 72 mm edge radius. Closest-point projection against the inner cube refines the minimum distance. The lowest visor point sits 25 mm above Head centre and the torso top sits 168 mm below it.

Identity transforms and one UV set on each imported mesh. Zero UV overlaps across the shared atlas, tested by triangle separating axes with edge contact allowed. All UVs lie in the unit square. Four 1024 x 1024 PNG maps share the layout. All five renders use the same lights and exposure.


