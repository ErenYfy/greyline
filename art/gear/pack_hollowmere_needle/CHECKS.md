# Hollowmere Needle fit and export

Blender 5.3 FBX readback in studs at 0.28 m per stud. The torso centre is 0.2 studs below the UpperTorso origin.

| Measurement | Studs |
|---|---:|
| Shell width | 1.324 |
| Shell height | 2.091 |
| Shell depth | 0.694 |
| With harness and fittings width | 1.802 |
| With harness and fittings height | 2.169 |
| With harness and fittings depth | 1.929 |
| Shell below torso bottom | 0.100 |
| Torso clearance | 0.0144 |
| Head clearance | 0.1062 |
| Left arm clearance | 0.1274 |
| Right arm clearance | 0.1274 |

Zero body intersections in the neutral pose. Triangle bounds clear even the unrounded boxes. Minimum distances use adaptive triangle subdivision to 0.000001 stud tolerance against rounded boxes with torso, arm and head radii of 0.065, 0.075 and 0.22 studs respectively. The torso is 2 × 2 × 1, each arm 1 × 2 × 1 and the head a 1.2 cube.

| Mesh | Triangles |
|---|---:|
| UpperTorso_Buckles | 364 |
| UpperTorso_Hardware | 204 |
| UpperTorso_Harness | 944 |
| UpperTorso_Loop | 104 |
| UpperTorso_Shell | 1084 |
| UpperTorso_Stretch | 380 |
| UpperTorso_Webbing | 2156 |
| UpperTorso_Zip | 3584 |
| Total | 8820 |

Identity transforms, one UV set per mesh. Zero positive-area UV overlaps across the shared atlas, tested on exported triangles using separating axes. All four PBR maps are 1024 × 1024.
