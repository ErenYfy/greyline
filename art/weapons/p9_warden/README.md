# Greyline | P9 Warden

Run from the repository root in PowerShell with Blender 5.3.1. The build resets the scene, prints counts and rig points, exports `p9_warden.fbx`, writes `rig.json`, renders three 1600 × 900 Eevee previews and updates the table below.

```powershell
& "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" -b --python-exit-code 1 -P art/weapons/p9_warden/build_p9.py
```

## Assembly and scale

The pistol measures 0.194 m overall from magazine heel to crown, approximately 0.693 studs at 3.57 studs per meter. Import at 1 unit per stud. The FBX bakes axis conversion. Preserve the shared trigger-area origin and placement of all six meshes. In Blender, +X points forward, +Z up and +Y left.

Receiver includes the polymer frame, grip, dust cover, rail, trigger, controls and barrel. Magazine represents a seated 15-round double-stack magazine with a flush floorplate. Muzzle is the barrel crown. Parent both sights to Slide for animation and keep Muzzle with Receiver.

| FBX mesh | Triangles |
| --- | ---: |
| Receiver | 6,494 |
| Magazine | 396 |
| Muzzle | 288 |
| Slide | 1,752 |
| SightFront | 100 |
| SightRear | 232 |
| **Total** | **9,262** |

Reimporting the triangulated FBX in Blender confirmed the counts and one Smart UV Project map per mesh. Smooth by Angle uses 38 degrees.

## Rig points

`rig.json` records evaluated world bounds and 12 points in Blender meters rounded to four decimal places before FBX conversion. Multiply distances by 3.57 for studs.

- RearAperture and FrontPost mark the top of the rear notch and front blade. Muzzle marks the bore center at the crown face.
- PistolGrip centers the two palm panels. Handguard sits on the front bow of the guard and Trigger on the finger contact face.
- Mount_grip and Mount_tactical sit under separate dust-cover rail teeth. Mount_optic sits on the roof behind the chamber. Mount_muzzle marks the barrel shoulder.
- Mount_stock marks the rear tang and Mount_handguard the dust-cover nose. The notes in the JSON identify substitute locations.

## Materials

Constant Principled BSDF colors match the Sentry. No image textures are required.

| Material | Finish | Metallic | Roughness |
| --- | --- | ---: | ---: |
| Metal_Black | Slide, sights and controls | 0.78 | 0.39 |
| Polymer | Frame, grip, rail and floorplate | 0.05 | 0.61 |
| Rubber | Grip tread and recesses | 0 | 0.86 |
| Steel | Barrel, magazine body, pins and sight dots | 0.86 | 0.48 |

## Known limits

This is an exterior game asset with intersecting hard-surface shells. The slide is modeled in battery. Internal action, ammunition, barrel tilt and animation rig are omitted. The three dots use steel inlays within the four-material palette and do not glow.
