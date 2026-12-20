# Kordava K-28 fit checks

Measurements from the exported FBX relative to Head at 280 mm per stud.
The fit proxy is a 336 mm cube with 72 mm edge radii.

| Measure | mm | studs |
|---|---:|---:|
| Overall width | 434.00 | 1.55000 |
| Shell width | 434.00 | 1.55000 |
| Crown above head | 70.00 | 0.25000 |
| Rear rim below head top | 207.00 | 0.73929 |
| Brim above Head centre across brows | 31.72 | 0.11329 |
| Brim above eyebrow line (+25 mm) | 6.72 | 0.02401 |
| Minimum head clearance | 3.24 | 0.01158 |

Triangle support planes and the closest surface sample agree on minimum clearance within 0.001 mm. No head intersections.

| Mesh | Triangles |
|---|---:|
| Head_Shell | 3198 |
| Head_Trim | 1280 |
| Head_Fasteners | 1440 |
| Head_Harness | 1296 |
| Total | 7214 |

Zero overlapping UV triangle pairs across the shared atlas (six-axis separation test).
All UVs within 0-1. One UV set and identity transforms per mesh verified in FBX.
