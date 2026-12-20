# B-7 checks

Head-local bounds in studs, including the receiver.

Pose | Width | Height | Depth | Guaranteed head gap lower bound (mm)
---|---:|---:|---:|---:
Up | 0.8143 | 1.1510 | 0.9248 | 62.03
Down | 0.8143 | 0.8250 | 0.9234 | 53.00

Zero body intersections. The 336 mm rounded head is a 192 mm core plus a 72 mm radius. A supporting plane gives a conservative lower bound on the gap. The torso ends at head-local height -168 mm, farther away in both poses.

FBX mesh | Triangles
---|---:
Head_Base | 652
Head_Housing | 2016
Head_Link | 1516
Head_Objective | 1040
Head_Oculars | 1952
Head_Optics | 420
**Total** | **7596**

Identity FBX transforms and one UV set per mesh. Zero UV overlaps across the atlas (separating-axis test on exported triangles). Each chart has a unique padded rectangle. Mantle strips use successive intervals and planar end caps have separate charts.
Up helmet check against the imported Caiman Bump FBX yielded 0 crossing triangle pairs. Closest sampled vertex to opposing surface in either direction was 0.937 mm.

Down helmet check against the imported Caiman Bump FBX yielded 0 crossing triangle pairs. Closest sampled vertex to opposing surface in either direction was 0.937 mm.

