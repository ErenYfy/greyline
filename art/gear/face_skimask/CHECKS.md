# face_skimask fit report

- [x] FBX readback matches both rig entries, R15 prefixes and vertex positions at 0.28 m/stud.
- [x] Front view from Roblox -Z, left at -X. Centred cover with no handed hardware.
- [x] Head clearance at least 0.02000 studs, largest gap 0.03560 studs. Supporting planes bound whole triangles against the 0.15-radius head. Maximum distance measured at vertices.
- [x] Head dimensions 1.2712 x 1.2250 x 1.2710 studs. Collar within X +/-0.393, forward of torso and at or below its top. No Front, Back or harness roles.
- [x] 2368/2500 triangles across 2/12 meshes, largest 2088/10000.
- [x] One UV set, range 0.001912 to 0.998090, zero overlapping triangle pairs. Both meshes use all four 1024 px PBR maps.
- [x] New fabric, no markings or real patterns. Helmet mount, slot envelope, NVG and armour class checks do not apply.
- [x] Grey dummy front, left, back and three-quarter views plus isolated close-up.

## Section 12

Two 0.25 x 0.24 eye ovals at (+/-0.23, 0.13) and a 0.36 x 0.19 mouth at (0, -0.28). Both classic eyes visible on the bare dummy (318/318 clear samples across two ellipses centred at X +/-0.23 and Y 0.13). Each pairing uses the same fixed gap. Triangle intersections include both cloth meshes. Forward rays test opaque obstruction and clear lens coverage separately.

| Pairing | Intersections | Clear samples | Through lens |
|---|---:|---:|---:|
| [helmet_ballistic](previews/fit_helmet_ballistic.png) | 0 | 318/318 | - |
| [helmet_ridge6](previews/fit_helmet_ridge6.png) | 0 | 318/318 | - |
| [helmet_beanie](previews/fit_helmet_beanie.png) | 0 | 318/318 | - |
| [headset_relay](previews/fit_headset_relay.png) | 0 | 318/318 | - |
| [headset_sentinel](previews/fit_headset_sentinel.png) | 0 | 318/318 | - |
| [eyes_rimline](previews/fit_eyes_rimline.png) | 0 | 318/318 | 318/318 |
| [eyes_gale](previews/fit_eyes_gale.png) | 0 | 318/318 | 318/318 |
