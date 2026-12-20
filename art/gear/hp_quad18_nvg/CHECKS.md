# Quad-18 checks

Head-local bounds in studs, including the receiver.

Pose | Width | Height | Depth | Minimum head gap (mm)
---|---:|---:|---:|---:
Up | 1.1760 | 0.8115 | 0.7003 | 32.00
Down | 1.1760 | 0.6469 | 0.6769 | 32.00

Zero body intersections. The 336 mm rounded head is a 192 mm core plus a 72 mm radius. A supporting plane bounds the gap to within 0.005 mm. The torso ends at head-local height -168 mm, farther away in both poses.

FBX mesh | Triangles
---|---:
Head_Base | 684
Head_Bridge | 1004
Head_Housing | 6648
Head_Link | 612
Head_Optics | 680
**Total** | **9628**

Identity FBX transforms and one UV set per mesh. Zero UV overlaps across the atlas (separating-axis test on exported triangles). Each chart has a unique padded rectangle. Mantle strips use successive intervals and planar end caps have separate charts.
