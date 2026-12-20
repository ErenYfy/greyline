# D-31 checks

Head-local bounds in studs, including the receiver.

Pose | Width | Height | Depth | Minimum head gap (mm)
---|---:|---:|---:|---:
Up | 0.6950 | 0.8725 | 0.6707 | 55.94
Down | 0.6950 | 0.6781 | 0.6976 | 50.00

Zero body intersections. The 336 mm rounded head is a 192 mm core plus a 72 mm radius. A supporting plane bounds the gap to within 0.005 mm. The torso ends at head-local height -168 mm, farther away in both poses.

FBX mesh | Triangles
---|---:
Head_Base | 608
Head_Bridge | 1948
Head_Housing | 2056
Head_Link | 596
Head_Optics | 560
Head_Rings | 2176
**Total** | **7944**

Identity FBX transforms and one UV set per mesh. Zero UV overlaps across the atlas (separating-axis test on exported triangles). Each chart has a unique padded rectangle. Mantle strips use successive intervals and planar end caps have separate charts.

Caiman Bump FBX at 406 mm shell width. Receiver to shroud clearance 1.56 mm (vertex to face and edge to edge). Zero helmet triangle intersections in both endpoint poses.
