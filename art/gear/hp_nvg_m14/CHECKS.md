# Lumivane M-14 checks

Head-local bounds in studs, including the receiver.

Pose | Width | Height | Depth | Minimum head gap (mm)
---|---:|---:|---:|---:
Up | 0.5018 | 0.9279 | 0.7922 | 53.82
Down | 0.5018 | 0.8311 | 0.7643 | 14.00

Zero body intersections. The 336 mm rounded head is a 192 mm core plus a 72 mm radius. A supporting plane bounds the gap to within 0.005 mm. The torso ends at head-local height -168 mm, farther away in both poses.

FBX mesh | Triangles
---|---:
Head_Base | 724
Head_Eyecup | 624
Head_Focus | 1604
Head_Housing | 1040
Head_JArm | 620
Head_Link | 1104
Head_Optics | 328
Head_Power | 1700
**Total** | **7744**

Identity FBX transforms and one UV set per mesh. Zero UV overlaps across the atlas (separating-axis test on exported triangles). Each chart has a unique padded rectangle. Mantle strips use successive intervals and planar end caps have separate charts.

Wrenfold Caiman clearance in mm from triangulated surfaces, including edge pairs. No helmet intersections in either pose.

Pose | Fixed receiver | Moving assembly
---|---:|---:
Up | 0.024 | 23.023
Down | 0.024 | 2.967
