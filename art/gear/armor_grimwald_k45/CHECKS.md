# Grimwald K-45 checks

Overall width 2.2379, height 2.4606, depth 1.6752 studs including hardware and collar.
Each plate bag is 0.218 deep. UpperTorso origin is 0.2 above the torso midpoint.

All triangles tested against full sharp boxes. Minimum separating distances in studs
(conservative lower bounds for rounded proxies) are 0.00517 torso, 0.01400 head and 0.00457 arms.
Zero intersections in this pose. Torso 2 x 2 x 1, head 1.2 cube, arms 1 x 2 x 1
at X +/-1.525. Flush arms at +/-1.5 would intersect the side panels.

One UV set per mesh. Triangle separating-axis test across all meshes found zero overlaps.
Identity transforms. Shared atlas at 125 pixels per stud.

| Mesh | Triangles |
|---|---:|
| UpperTorso_Panels | 440 |
| UpperTorso_Binding | 2176 |
| UpperTorso_Webbing | 1484 |
| UpperTorso_Wings | 632 |
| UpperTorso_Yoke | 504 |
| UpperTorso_Rolls | 1112 |
| UpperTorso_Clips | 1320 |
| UpperTorso_Collar | 2240 |
| Total | 9908 |

FBX reimport verified vertex coordinates in studs, triangle counts, identity transforms within 1e-6 and one UV set per mesh.
