# Greyline | Brannoch K45 Bramble

Run from the repository root with Blender 5.3 in PowerShell.

```powershell
& "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" -b --python-exit-code 1 -P art/weapons/k45_bramble/build_k45.py
```

The build regenerates the FBX, one embedded 1024 x 1024 Bramble set in `textures_pbr/`, the mesh assignments in `pbr.json` and four Cycles renders in `previews_pbr/`. The original previews and `textures/bramble.png` are retained for comparison. The old atlas uses a different UV layout.

## Finish and import

All 16 meshes share a single UV atlas. The Brannoch emblem, model, serial, calibre and selector legends use 9 pixels/mm on the original label faces. A tangent-space normal map gives them raised, unfilled relief. The matte black molded body has fine grain, grey scuffs and smoother contact areas on the grip and cheek rest. The rails have silver wear on anodised tooth tops. The phosphate steel has rubbed edges, with carbon around the ejection port and muzzle. Dust collects in the vents, rail slots and seams.

For Roblox Studio, upload the four PNGs once. Match each MeshPart by name in `pbr.json` and assign BaseColor to SurfaceAppearance.ColorMap, Normal to NormalMap, Roughness to RoughnessMap and Metalness to MetalnessMap. BaseColor uses sRGB. The data maps are linear and normals use OpenGL (+Y).

## Assembly

Length is 0.600 m (2.142 studs at 3.57 studs/m). Keep the assembled transforms. The static origin is near the trigger. +X points toward the muzzle, +Y left and +Z up. The bore is at Y = 0. The stock stays extended. The stock and rubber pad hide together, leaving the hinge on the frame. The handguard includes the side and lower rails.

## Animation

Origins below are in metres in the assembled frame. Apply movement relative to the imported rest pose.

| Mesh | Origin (X, Y, Z) | Motion |
| --- | --- | --- |
| Magazine | (0.059, 0, 0.008) | Withdraw along -Z through MagWell and insert along +Z. Includes feed lips and floor plate. |
| ChargingHandle | (0.075, 0.021, 0.051) | Pull along -X in the left track and return along +X. |
| Bolt | (0.052, -0.016, 0.051) | Recoil along -X behind the right port and return along +X. |
| MagRelease | (0.023, 0, 0.018) | Translate along Y. Press the right button toward +Y. |
| Selector | (-0.042, 0, 0.019) | Rotate both paddles together about Y. |
| Trigger | (0.001, 0, 0.012) | Rotate about +Y to pull the shoe rearward. |

MagWell marks the centre of the flared opening. Port marks the centre of the right ejection opening. The script reads exported FBX vertices and model translations, converts to Blender metres and verifies the exact bounds saved under both naming conventions in `rig.json`. It reads rig.json without modifying it, checks pivots and four embedded images, then reimports the FBX to verify triangle counts and positive, non-overlapping UV triangles inside the unit square across all meshes.

## Mesh budget

| FBX mesh | Triangles |
| --- | ---: |
| ReceiverJoint | 644 |
| Buttpad_Rubber | 188 |
| Stock_Poly | 2,316 |
| Lower_Poly | 4,216 |
| Barrel | 236 |
| Receiver | 3,206 |
| Handguard | 2,908 |
| Bolt | 512 |
| Selector | 528 |
| MagRelease | 252 |
| Trigger | 136 |
| Magazine | 808 |
| Muzzle | 864 |
| SightFront | 344 |
| SightRear | 376 |
| ChargingHandle | 160 |
| **Total** | **17,694** |
