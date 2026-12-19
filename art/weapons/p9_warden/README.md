# Greyline | Tesk P9 Warden

Run from the repository root with Blender 5.3 in PowerShell.

```powershell
& "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" -b --python-exit-code 1 -P art/weapons/p9_warden/build_p9.py
```

The build resets the scene, generates the atlas, exports and checks the FBX, writes the rig, renders five 1600 x 900 Cycles views and updates the counts below. The side view is the right profile.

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

The build reimports the triangulated FBX, checks object counts, pivots, UV sets and texture nodes, then records world-space vertex extrema in metres without rounding. The snake_case bounds mirror bboxMin and bboxMax for compatibility. MagWell marks the opening above the floorplate. Port marks the centre of the right-side ejection opening. The integral frame, grip, rail and barrel have no swappable factory groups. The game groups both sights automatically under irons.

Each mesh has one UV set. The shared 1024 x 1024 base colour atlas in `textures/tesk.png` is embedded in the FBX. Repeated finish swatches share UV space. Dedicated strips carry the Tesk monogram, model, serial, safety and chamber stamps. Principled materials distinguish parkerised slide steel, burnished edges, anodised controls, barrel steel, polymer and rubber. In-game material overrides can change the appearance.
