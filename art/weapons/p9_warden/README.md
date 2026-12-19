# Greyline | Tesk P9 Warden

Run from the repository root with Blender 5.3 in PowerShell.

```powershell
& "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" -b --python-exit-code 1 -P art/weapons/p9_warden/build_p9.py
```

The build resets the scene, generates the maps and manifest, exports and checks the FBX against the existing rig, then renders four 1600 × 1100 Cycles views. The original previews and `textures/tesk.png` are retained for comparison.

[Three-quarter](previews_pbr/preview_34.png) · [Left](previews_pbr/preview_left.png) · [Slide detail](previews_pbr/closeup.png) · [First person](previews_pbr/fp_view.png)

## Assembly

Overall length is 0.194 m (0.693 studs at 3.57 studs per metre). Import at one unit per stud. Preserve the trigger-area assembly origin and the individual mesh offsets. In Blender, +X points toward the muzzle, +Y left and +Z up. The bore lies at Y = 0, Z = 0.034 m.

| FBX mesh | Triangles |
| --- | ---: |
| Receiver | 1,642 |
| Grip_Rubber | 3,608 |
| Guard_Poly | 720 |
| Trigger | 316 |
| Hardware | 2,016 |
| Selector | 1,128 |
| SlideStop | 296 |
| MagRelease | 508 |
| Barrel | 948 |
| Magazine | 1,012 |
| Muzzle | 288 |
| Slide | 3,138 |
| SightFront | 100 |
| SightRear | 232 |
| **Total** | **15,952** |

## Animation

Origins below are in millimetres in the assembled Blender frame. Keep each offset when constructing joints.

| Mesh | Origin (X, Y, Z) | Motion |
| --- | --- | --- |
| Slide | 0, 0, 34 | Translate along -X for recoil and +X for return. Carry SightFront and SightRear with it. |
| SlideStop | -10, 0, 13 | Rotate about Y to raise or lower the rear paddles. |
| Selector | -47, 0, 12 | Rotate about Y between safety and fire. |
| MagRelease | -19, 0, -1 | Translate along Y across the frame. |
| Magazine | -50.5, 0, -79 | Withdraw the complete magazine along (-0.245, 0, -1). Reverse to seat. |
| Trigger | -1, 0, 11 | Rotate about Y to swing the shoe rearward. |

Keep Barrel and Muzzle fixed to Receiver. The slide carries the breech face. The exposed steel through the right-hand port is the chamber hood. This is an exterior model in battery with intersecting shells. Internal action, barrel tilt, ammunition and animation clips are omitted.

## Rig and finish

The build reimports the triangulated FBX, checks mesh and triangle counts, pivots and texture nodes, then compares world-space vertex extrema in metres exactly against both pairs of bounds in `rig.json`. MagWell marks the opening above the floorplate. Port marks the centre of the right-side ejection opening. The integral frame, grip, rail and barrel have no swappable factory groups. The game groups both sights automatically under irons.

All 14 meshes share one embedded 1024 × 1024 Warden PBR set. Each mesh has one UV layer. The build checks every reimported triangle for positive signed UV area, coordinates in the unit square and no overlap across the assembly. The outward faces of the Tesk stamps get 10 pixels per millimetre. The original die paths drive the engraved normals and worn grey fill.

The cool black nitride slide shows holster wear at the nose, top edges and raked cuts. Carbon darkens the muzzle and bronze-toned chamber hood. The matte black frame has grey scuffs around the guard and dust cover. Stipple and hand polish vary across the grip panels. Three white dots sit in black steel sights.

In Roblox Studio, upload the four PNGs in `textures_pbr/` once. Match MeshParts by name in `pbr.json`. Paths are relative to this folder. Assign BaseColor to SurfaceAppearance.ColorMap, Normal to NormalMap, Roughness to RoughnessMap and Metalness to MetalnessMap. BaseColor is sRGB. The other maps are linear data with tangent-space OpenGL (+Y) normals.
