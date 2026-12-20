# Boonie Hat fit and export

Blender 5.3.1 FBX readback in neutral Head space. One stud equals 280 mm. Overall height includes the cord loop.

| Measurement | mm | Studs |
|---|---:|---:|
| Width | 530.196 | 1.894 |
| Height | 391.598 | 1.399 |
| Depth | 528.128 | 1.886 |
| Rise above head | 21.948 | 0.078 |
| Minimum head clearance | 0.526 | 0.00188 |
| Minimum torso clearance | 14.804 | 0.05287 |

Zero body intersections. The head is a 336 mm cube with 72 mm edge radius. The torso is 560 x 448 x 280 mm with 26 mm edge radius, centred 392 mm below Head. The build bounds triangle distances against each rounded box using supporting planes and subdivides near-contact triangles. Measurements apply to the neutral pose only.

| Mesh | Triangles |
|---|---:|
| Head_Canvas | 4992 |
| Head_Webbing | 768 |
| Head_Eyelets | 640 |
| Head_Mesh | 128 |
| Head_Cord | 468 |
| Head_Lock | 160 |
| **Total** | **7156** |

All six exported meshes have identity transforms and one UV set each. Zero UV overlaps across the shared atlas, tested with separating axes for triangle pairs with overlapping bounds. All UV coordinates are inside the unit square. Four 1024 x 1024 PNG maps. All five previews use the same studio lighting and exposure.
