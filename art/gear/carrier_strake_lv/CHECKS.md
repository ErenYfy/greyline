# Strake LV Carrier fit

Measured in studs from the exported FBX, with 0.28 m per stud and the origin at UpperTorso.

| Measurement | Studs |
|---|---:|
| Overall width | 2.0168 |
| Overall height | 1.9060 |
| Overall depth | 1.5995 |
| Front sleeve width × height | 1.114 × 1.582 |
| Side band height | 0.401 |
| Side band centre below shoulder | 1.323 |
| Minimum torso clearance | 0.0012 |
| Minimum arm clearance | 0.0026 |
| Head clearance lower bound | 0.0151 |

Zero intersections with the tested blocks. Each exported triangle's bounding box was tested against rounded blocks. Positive lower bounds certify separation. The straight side webbing sets the minimum gap. Torso and arm dimensions are 2 × 2 × 1 and 1 × 2 × 1 respectively with 0.055 edge radii. The head is a 1.2 cube with 0.19 radius.

Arms hang at X = ±1.511, leaving 0.011 stud per side. Fully flush arms at ±1.500 would overlap the side webbing by 0.0084 stud. The band follows the lower placement visible in the screenshot.

| Mesh | Triangles |
|---|---:|
| UpperTorso_Cordura | 2080 |
| UpperTorso_Webbing | 3076 |
| UpperTorso_Loop | 656 |
| UpperTorso_Acetal | 1172 |
| UpperTorso_Binding | 1060 |
| Total | 8044 |

One UV set per mesh. The shared exported atlas has zero positive-area triangle overlaps by separating-axis test, with coordinates inside the unit square. FBX model transforms are identity within 0.000001.
