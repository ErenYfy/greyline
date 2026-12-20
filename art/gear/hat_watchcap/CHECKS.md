# Watch Cap checks

Blender 5.3.1, neutral Head space, 280 mm per stud. Bounds measured on the reimported FBX.

| Dimension | mm | studs |
|---|---:|---:|
| Width | 386.19 | 1.3793 |
| Height | 255.88 | 0.9138 |
| Depth | 386.10 | 1.3789 |
| Rise above head | 56.31 | 0.2011 |
| Minimum head clearance | 1.11 | 0.0040 |
| Torso clearance, vertical | 136.43 | 0.4873 |

Zero head intersections. Each triangle clears a supporting plane of the 336 mm rounded cube (72 mm radius). The closest surface sample and supporting planes bracket the minimum between 1.108466 and 1.108638 mm. Torso top at Head-relative -168 mm.

| Mesh | Triangles | UV sets | UV overlaps | Transform |
|---|---:|---:|---:|---|
| Head_Knit | 7040 | 1 | 0 | Identity |
| Total | 7040 | | | |

Checked UV triangle interiors by separating axes in the unit tile. No non-adjacent triangle crossings in the source mesh. All four PBR maps are 1024 x 1024.
