# Hollowmere fit and export checks

Blender 5.3.1 FBX readback, 280 mm per stud. Dimensions are in studs.

| Measurement | Value |
|---|---:|
| Overall width | 2.1990 |
| Overall height | 2.0403 |
| Overall depth with pulls | 1.4986 |
| Plate bag width x height x thickness | 1.248 x 1.8865 x 0.150 |
| Side panel height | 0.820 |
| Projection per flank | 0.0995 |
| Minimum torso clearance | 0.0135 |
| Head clearance lower bound | 0.0122 |
| Arm clearance at centres +/-1.61 | 0.0105 |

Every exported triangle lies beyond at least one face of the solid 2 x 2 x 1 torso box. Zero torso intersections even before rounding. The same test clears the 1.2 cube head and 1 x 2 x 1 hanging arms at the stated centres. At flush arm centres of +/-1.50 the side panels occupy the inner 0.0995 studs of each arm envelope, within the specified flare. Static fit only.

| FBX mesh | Triangles |
|---|---:|
| UpperTorso_Bags | 872 |
| UpperTorso_Cummerbund | 616 |
| UpperTorso_Details | 952 |
| UpperTorso_Hardware | 1672 |
| UpperTorso_Shoulders | 1288 |
| Total | 5400 |

Identity transforms and one UV set per mesh. Zero UV overlaps across the atlas. The 444 charts use disjoint padded rectangles, convex cap fans and monotonically ordered strip rows. All UV triangles have positive signed area. FBX positions and per-corner UVs were checked against the build meshes. Four shared 1024 x 1024 PNGs. Five 900 x 900 renders share one lighting setup and exposure.
