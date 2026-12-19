# Halberg & Ness B-338 Ridge

Run from the repo root with Blender 5.3. The build reads the original fictional die artwork from `textures/Inlay.png` and regenerates the PBR maps, embedded FBX, `pbr.json` and four Cycles renders in `previews_pbr/`. It leaves the original previews and `rig.json` intact.

```powershell
& "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" -b --python-exit-code 1 -P art/weapons/b338_ridge/build_b338.py
```

## Assembly

Keep the trigger-area reference origin and relative mesh placement. The 1.252 m rifle points along +X, with +Y left and +Z up. The FBX uses 3.57 studs per metre. The build reimports it at reciprocal scale with Blender's native FBX importer, checks mesh counts, pivots and one UV set per mesh, and requires exact world bounds in both rig key formats.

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

All 13 meshes share one 1024 × 1024 Ridge atlas. Each inscription and ridge emblem has its own UV space at 5.6 pixels per millimetre. Reimport checks every triangle for positive signed UV area, containment in the unit square and overlap across all meshes.

The satin green-grey chassis and cheek riser show chipped aluminium at exposed edges. The black nitride action surrounds a bright steel bolt with longitudinal cycling wear. The brake carries heavy carbon, with lighter deposits around the port. Dust collects in the forend slots and around hardware. The grip and knob have polished contact patches. The original marking faces carry recessed normals and grey-white fill. This assembly has virtual optic references only.

For Roblox Studio, upload the four PNGs in `textures_pbr/` once. Match mesh names using `pbr.json` with paths relative to this folder. Assign BaseColor to SurfaceAppearance.ColorMap, Normal to NormalMap, Roughness to RoughnessMap and Metalness to MetalnessMap. BaseColor is sRGB. The other maps are linear data with OpenGL (+Y) tangent-space normals.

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
