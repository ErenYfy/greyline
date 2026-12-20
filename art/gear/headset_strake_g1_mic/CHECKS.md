# Strake G-1 Comms fit and export

Blender 5.3.1, neutral R15 pose, FBX readback at 280 mm per stud.

| Overall including boom | mm | studs |
|---|---:|---:|
| Width | 485.84 | 1.7351 |
| Height | 246.97 | 0.8820 |
| Depth | 268.00 | 0.9571 |

Zero head or torso intersections. Minimum head clearance 0.800 mm.
Each triangle clears a supporting plane of the 336 mm rounded cube
(72 mm radius). The binding reaches the minimum on the flat side.
The lowest point clears the torso top plane by 46.03 mm or 0.1644 studs.
These measurements apply to the neutral stand-in only.

| Mesh | Triangles |
|---|---:|
| Head_Controls | 960 |
| Head_Mic | 1052 |
| Head_Pads | 1440 |
| Head_Shell | 3904 |
| Head_Strap | 1212 |
| **Total** | **8568** |

Identity transforms and positions verified against FBX. One UV set per mesh.
Zero UV overlaps across the shared atlas, tested on exported triangles by
separating axes. Four 1024 x 1024 maps. All views share lighting and exposure.
