# Grimwald Tri-Day checks

Blender 5.3.1 FBX readback at 0.28 m per stud. Dimensions are width x height x depth in studs.

Full assembly including harness 1.7320 x 2.1080 x 1.9390. Source pack envelope excluding harness 1.4650 x 1.8672 x 0.8250.

| Neutral proxy | Guaranteed minimum clearance (studs) | Intersections |
|---|---:|---:|
| Torso | 0.00506 | 0 |
| Head | 0.00500 | 0 |
| Arms | 0.13439 | 0 |

Clearances use the minimum distance from each triangle's bounding box to the full sharp-cornered proxy boxes. Rounded edges give at least this much clearance. The torso centre is 0.2 studs below UpperTorso. Checks cover the supplied neutral torso, head and arms only.

| Mesh | Triangles |
|---|---:|
| UpperTorso_Acetal | 3504 |
| UpperTorso_Alloy | 368 |
| UpperTorso_Binding | 1778 |
| UpperTorso_Cordura | 1896 |
| UpperTorso_Loop | 92 |
| UpperTorso_Tape | 1080 |
| UpperTorso_Webbing | 2280 |
| UpperTorso_Zip | 1628 |
| Total | 12626 |

Identity transforms and one UV set per mesh. Zero overlaps across the shared atlas by triangle separating-axis test. Four 1024 x 1024 maps.
