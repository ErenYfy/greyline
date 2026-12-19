# Greyline | Brannoch K45 Bramble

Run from the repository root with Blender 5.3 in PowerShell.

```powershell
& "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" -b --python-exit-code 1 -P art/weapons/k45_bramble/build_k45.py
```

The build regenerates the embedded 1024 x 1024 atlas in `textures/bramble.png`, the FBX, rig, triangle table and five previews. The side view duplicates the right view. The four Blender materials share one UV channel with repeated finish regions for anodised aluminium, parkerised steel, polymer and rubber. The atlas also carries grip stippling, edge wear, the Brannoch roll mark, serial, calibre and selector legends.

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

MagWell marks the centre of the flared opening. Port marks the centre of the right ejection opening. The script reads exported FBX vertices and model translations, converts to Blender metres and verifies the exact bounds saved under both naming conventions in `rig.json`. It also checks the pivots, UV layers, embedded image and triangle counts.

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
