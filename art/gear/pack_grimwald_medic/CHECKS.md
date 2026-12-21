# Grimwald Medic Assault Pack checks

FBX readback in Blender 5.3.1 at 0.28 m per stud. Dimensions are width x height x depth in studs.

| Assembly | Dimensions |
|---|---|
| Cordura shell including lower pod and binding | 1.201 x 1.900 x 0.550 |
| Full asset including harness and buckles | 1.702 x 2.1095 x 1.7135 |

The shell is centred laterally and starts 0.014 studs behind the torso. Its upper edge is 0.011 studs below the shoulder line. The torso centre is 0.2 studs below the UpperTorso origin.

| Collision proxy | Minimum gap in studs | Intersections |
|---|---:|---:|
| Torso 2 x 2 x 1 | 0.01233 | 0 |
| Head 1.2 cube | 0.02341 | 0 |
| Hanging arms 1 x 2 x 1, mirrored at x = +/-1.5 | 0.15268 | 0 |

Clearances are conservative for the rounded mannequin. The readback test subdivided triangles near sharp proxy boxes until the lower bound from triangle bounds and the upper bound from vertex distances agreed within 0.000001 stud. The build script prints a coarser lower bound without subdivision. Static fit only.

| FBX mesh | Triangles |
|---|---:|
| UpperTorso_Cordura | 2844 |
| UpperTorso_Webbing | 4440 |
| UpperTorso_Loop | 280 |
| UpperTorso_Buckles | 5040 |
| Total | 12604 |

One UV set per mesh, all coordinates inside the unit square. Zero positive-area UV overlaps in a combined separating-axis test of triangulated faces across the four groups. Identity object transforms within 0.000001 on FBX reimport.
