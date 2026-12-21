# K-63 Armoured Visor checks

Pose | Width (mm) | Height (mm) | Depth (mm)
---|---:|---:|---:
Up | 518.40 | 268.17 | 296.98
Down | 518.40 | 227.00 | 270.80

Mesh | Triangles
---|---:
Head_Frame | 2000
Head_Glass | 460
Head_Hardware | 1824
Head_Plate | 1928
Head_Seal | 976
**Total** | **7188**

Identity transforms and one UV set per mesh. Zero UV overlaps across the atlas, tested by separating axes on exported triangles.

No helmet crossings at one-degree intervals between stops.

Up head clearance at least 8.30 mm, torso clearance at least 147.18 mm. Zero body intersections.

Up helmet clearance 0.700 mm. 0 crossing triangle pairs.

Down head clearance at least 57.20 mm, torso clearance at least 17.00 mm. Zero body intersections.

Down helmet clearance 0.700 mm. 0 crossing triangle pairs.

Head bounds use each triangle box against a 192 mm cube with a 72 mm round offset. Torso top is 168 mm below head centre. Helmet tested by triangle intersection and bidirectional vertex-to-surface distance. The limiting interface is the flat hinge seat at 225.2 mm against the stub end at 224.5 mm.
