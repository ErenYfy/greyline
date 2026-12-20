# hp_nvg_dual_bk

- [x] FBX readback matches rig.json Head entries and bounds (3 total). Identity transforms, triangular faces.
- [x] Front camera at Roblox -Z, left camera at -X. FBX positions verified against Blender vertices within 0.001 mm.
- [x] Entire mesh clears the Head box by at least 0.1843 studs along depth. Above the torso and inside the arm limits.
- [x] No torso roles or armour layers. Torso centre thresholds and helmet shell thickness do not apply.
- [x] 2818/3000 triangles, 3/12 meshes, largest 2214/10000 triangles.
- [x] One shared UV set, range 0.001798 to 0.998201. Zero overlapping pairs. Four 1024 x 1024 PNGs for every mesh in pbr.json.
- [x] Black binocular goggles with twin articulation pivots. Factory finish, no markings or insignia.
- [x] 7 previews including grey R15 with helmet_ballistic, four directions, isolated finish and fitted detail. No armour class.
- [x] NVG pivot (0, 0.57, -0.75) studs relative to Head. FBX size 0.4000 x 0.3429 x 0.3264 studs within 0.6000 x 0.3500 x 0.4500.
- [x] 11 available placements from run 2 tested at default mounts with zero triangle intersections.
- [x] Fitted at default mounts on helmet_ballistic. Seat distance to shroud within 0.1 mm (0 degrees 0.001 mm, 80 degrees 0.002 mm). No triangle intersections with the helmet or adjacent run 1 parts.
- [x] Both eye positions covered in front projection. Grey dummy eye targets assumed at +/-32 mm across and 65 mm above Head centre. Down pose seated on the receiver. At 80 degrees, zero triangle intersections with helmet or shroud.
