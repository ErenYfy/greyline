# Halberg & Ness B-338 Ridge

Run from the repo root on Windows with Blender 5.3. The build uses Windows PowerShell and System.Drawing for the die artwork, then regenerates the maps, FBX, rig, triangle table and previews. The side preview duplicates the right view.

```powershell
& "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" -b --python-exit-code 1 -P art/weapons/b338_ridge/build_b338.py
```

## Assembly

Keep the trigger-area reference origin and relative mesh placement. The 1.252 m rifle points along +X, with +Y left and +Z up. The FBX uses 3.57 studs per metre. The build reimports it at reciprocal scale, checks mesh counts, pivots and one UV set per mesh, and records the full world vertex extrema in both rig key formats.

Stock_Poly groups the stock, riser, rear support and pad under stock. Muzzle groups the brake under muzzleDevice. The slotted forend is integral to Receiver. SightFront and SightRear remain rail stops. RearAperture and FrontPost retain the virtual optic references 40 mm above the rail.

## Animation

Origins below are in assembly millimetres. Drive the two bolt meshes together. No bones or animation clips are included.

| Mesh | Origin (X, Y, Z) | Motion |
| --- | --- | --- |
| Magazine | 87.5, 0, 0 | Translate down along -Z through MagWell to remove the five-round box |
| Bolt | -24, 0, 54 | Rotate around X to unlock, travel along -X to open, reverse to close |
| BoltHandle | -24, 0, 54 | Lift around -X and follow Bolt through the stroke |
| Selector | -41, 0, 30 | Rotate around Y between S and F |
| MagRelease | 33, 0, 8 | Pivot paddle about Y |
| Trigger | 4, 0, 13 | Rotate about Y toward the grip |

Port marks the right-side ejection opening. The bolt handle serves as the charging control.

## Finishes

Keep the textures directory beside the FBX. Five relative 1024 px PNGs supply tiled anodised aluminium, parkerised steel, polymer and stippled rubber plus the inlay sheet for lettering, the ridge emblem and worn bevels. UVs overlap intentionally for tiled finishes. The separate engraving faces share their parent mesh.

## Exported geometry

| FBX mesh | Triangles |
| --- | ---: |
| Stock_Poly | 3,856 |
| MagRelease | 160 |
| Selector | 328 |
| Grip_Poly | 808 |
| Trigger | 128 |
| Barrel | 1,432 |
| Receiver | 5,766 |
| Magazine | 828 |
| Muzzle | 866 |
| SightFront | 244 |
| SightRear | 244 |
| Bolt | 1,196 |
| BoltHandle | 904 |
| **Total** | **16,760** |
