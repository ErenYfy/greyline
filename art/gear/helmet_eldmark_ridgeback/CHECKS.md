# Eldmark Ridgeback fit and export

Blender 5.3.1 FBX readback in neutral Head space. One stud equals 280 mm. The proxy measures 336 mm on each axis with 72 mm edge and corner radii.

| Measurement | mm | Studs |
|---|---:|---:|
| Overall width including clamps | 420 | 1.500 |
| Shell width | 386 | 1.379 |
| Clamp extension per side | 17 | 0.061 |
| Crown above head top | 69.6 | 0.249 |
| Centre rear rim below head top | 227 | 0.811 |
| Lowest brim over brows above Head centre | 34 | 0.121 |
| Eyebrow top above Head centre | 25 | 0.089 |
| Brim above eyebrow top | 9 | 0.032 |
| Guaranteed minimum head clearance | 2.003 | 0.00715 |

Zero head intersections. Clearance is a conservative lower bound from supporting planes of the rounded cube tested against all three vertices of every exported triangle. The tightest bound occurs at the cheek strap. The shell alone clears by at least 4.17 mm.

| Mesh | Triangles |
|---|---:|
| Head_Shell | 1628 |
| Head_Trim | 576 |
| Head_Shroud | 1520 |
| Head_Panels | 320 |
| Head_Rails | 2728 |
| Head_Harness | 1728 |
| **Total** | **8500** |

All six meshes attach to Head. FBX readback verified identity transforms, vertex positions and one UV set per mesh. The shared atlas passed the triangle separating-axis test with zero UV overlaps and all UVs inside the unit square. Four 1024 x 1024 maps. All five previews use the same studio lights and exposure.
