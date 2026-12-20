# Fit and export checks

Measured at 280 mm per stud. Dimensions are width, height, depth.

| Check | Result |
| --- | --- |
| Overall size | 417.12 x 206.02 x 436.61 mm |
| Size in studs | 1.490 x 0.736 x 1.559 |
| Fabric thickness | 4 mm (0.0143 stud) nominal |
| Rounded R15 head | 25.41 to 25.47 mm minimum gap, zero intersections |
| Mounted helmet | 0.466 mm minimum gap at raised pads, zero intersections |
| Shell / shroud / rails | 2.64 / 1.11 / 3.35 mm minimum gaps |
| Cordura / loop triangles | 4,184 / 824 |
| Total triangles | 5,008 |
| UV overlaps | 0 across both meshes |
| FBX | Two Head meshes, identity transforms, one UV set each |
| Shared atlas | Four 1024 x 1024 PNG maps |

Each triangle has a separating plane against the 336 mm rounded block with 72 mm corner radius. Helmet checks use triangle BVH intersections against all six imported groups, bidirectional nearest-surface distances and edge tests for nearby parts. UV tests use separating axes on serialized triangle interiors.
