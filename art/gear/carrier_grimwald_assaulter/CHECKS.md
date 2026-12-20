# Grimwald Assaulter Carrier checks

All dimensions in studs. The UpperTorso origin sits 0.30 above the torso midpoint. The rig manifest uses metres at 0.28 m/stud.

| Measurement | Result |
|---|---:|
| Width | 2.058 |
| Height including tabs | 2.083 |
| Depth | 1.477 |
| Front projection beyond chest | 0.266 |
| Plate width x height | 1.188 x 1.710 |
| Cummerbund height | 0.902 |
| Lowest point above waist | 0.026 |
| Minimum torso gap | 0.004 |
| Minimum head gap, conservative | 0.009 |
| Torso / head intersections | 0 / 0 |

Triangle bounding boxes were checked against the full 2 x 1 x 2 torso and 1.2 cube head before rounding. The side fabric achieves the minimum gap on the flat torso walls. The 1 x 1 x 2 arms touch those walls, leaving no space for an external wrap. The wrap occupies up to 0.029 studs of each resting arm envelope. No rigid hardware enters that space.

| Mesh | Triangles |
|---|---:|
| UpperTorso_Cordura | 1,524 |
| UpperTorso_Webbing | 6,480 |
| UpperTorso_Hardware | 752 |
| UpperTorso_Loop | 680 |
| Total | 9,436 |

Identity object transforms. One UV layer per mesh. Shared 1024 square atlas with four maps. The separating-axis test across all 9,436 UV triangles found zero positive-area overlaps. Shared edges are permitted.
