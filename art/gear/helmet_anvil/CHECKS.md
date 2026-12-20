# Grimwald Anvil fit and export

- [x] FBX readback matches all 3 rig entries. Head prefix and centre (0, 0.392, 0) m verified. Bounds from FBX vertices.
- [x] Front camera looks along Roblox +Z from -Z. Left is -X. Both sides span X -245.00 to 245.00 mm. Frontmost Z -276.00 mm.
- [x] 0 penetrating triangles. Supporting planes against the rounded head give at least 23.88 mm (0.0853 studs) clearance, minimum 0.08 studs. Torso gap 10.48 mm. Crown rise 65.9 mm.
- [x] 0 torso meshes. Torso layer, width and front/back offsets inapplicable.
- [x] 7700 triangles in 6000-8000, 3/12 meshes, largest 3528/10000.
- [x] One UV set, range 0.001820 to 0.998180, 0 overlapping triangle pairs across all meshes. Four 1024 x 1024 maps shared by 3 entries in pbr.json.
- [x] 0 logos, trademarks or named prints. Procedural finishes only.
- [x] 4 grey R15 fit views and 1 isolated close-up. Class 6 reads through a bolted steel slit plate and padded nape.

## Modular slots

- [x] 7 mounts on Head_Shell in rig.json. Head-relative metres, identity rotation. Shroud, NVG, LightLeft, LightRight, Strobe, Counterweight, PatchSide.
- [x] FBX unchanged. Rechecked 7700 triangles, 3 mesh bounds, UV range, 23.884 mm head clearance, map and preview inventory.
