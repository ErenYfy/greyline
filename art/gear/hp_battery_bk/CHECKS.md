# hp_battery_bk

- [x] FBX readback matches rig.json Head entries and bounds (1 total). Identity transforms, triangular faces.
- [x] Front camera at Roblox -Z, left camera at -X. FBX positions verified against Blender vertices within 0.001 mm.
- [x] Entire mesh clears the Head box by at least 0.1643 studs along depth. Above the torso and inside the arm limits.
- [x] No torso roles or armour layers. Torso centre thresholds and helmet shell thickness do not apply.
- [x] 1492/1500 triangles, 1/12 meshes, largest 1492/10000 triangles.
- [x] One shared UV set, range 0.001880 to 0.998131. Zero overlapping pairs. Four 512 x 512 PNGs for every mesh in pbr.json.
- [x] Black battery box with coiled lead. Factory finish, no markings or insignia.
- [x] 6 previews including grey R15 with helmet_ballistic, four directions, isolated finish and fitted detail. No armour class.
- [x] Counterweight pivot (0, 0.33, 0.69) studs relative to Head. FBX size 0.4464 x 0.3477 x 0.1625 studs within 0.4500 x 0.3500 x 0.2000.
- [x] 11 available placements from run 2 tested at default mounts with zero triangle intersections.
- [x] Fitted at default mounts on helmet_ballistic. Seat distance to helmet within 0.1 mm (0 degrees 0.001 mm). No triangle intersections with the helmet or adjacent run 1 parts.
