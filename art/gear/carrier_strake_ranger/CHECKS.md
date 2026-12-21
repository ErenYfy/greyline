# Strake Ranger Carrier checks

FBX readback in Blender 5.3.1 at 0.28 m per stud. Overall width 2.144, height 2.042 and depth 1.483 studs. UpperTorso origin 0.2 studs above the combined torso centre.

| Mesh | Triangles |
|---|---:|
| UpperTorso_Cordura | 1192 |
| UpperTorso_Elastic | 1080 |
| UpperTorso_Loop | 484 |
| UpperTorso_Webbing | 1352 |
| Total | 4108 |

Identity transforms and one UV set per mesh. Zero UV overlaps across the atlas. The export check pairs the triangles into 2054 rectangular cells and tests all cell bounds for overlap. Four 1024 x 1024 maps share the layout.

## Neutral fit

Every exported triangle clears a supporting plane of each rounded box. Minimum clearances below are conservative, rounded to four decimals in studs. Zero intersections in this pose.

| Proxy | Width x height x depth | Radius | Clearance |
|---|---|---:|---:|
| Combined torso | 2 x 2 x 1 | 0.065 | 0.0105 |
| Head | 1.2 x 1.2 x 1.2 | 0.14 | 0.0162 |
| Each arm | 1 x 2 x 1 | 0.075 | 0.0080 |

Side sleeves extend 0.072 studs beyond each torso side. Arms hang vertically at x = +/-1.58. Flush arms at +/-1.50 would clip the sleeves. The FBX does not change the character pose. No animation sweep was tested.
