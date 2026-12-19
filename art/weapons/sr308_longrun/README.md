# Vostrel Arms SR308 Longrun

Rebuild from the repository root on Windows with Blender 5.3. The script resets the scene and reads the original Vostrel artwork from `textures/Longrun.png`. Keep that file as a build input.

```powershell
& "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" -b --python-exit-code 1 -P art/weapons/sr308_longrun/build_sr308.py
```

## Assembly

The rifle is 1.0335 m long with an 18-inch barrel. Coordinates use metres with +X forward, +Y left and +Z up. The static origin remains near the trigger. Keep the individual object transforms on import. The FBX uses 3.57 studs per metre.

| Mesh | Triangles |
| --- | ---: |
| Stock_Poly | 3,100 |
| Grip_Poly | 2,080 |
| Trigger | 268 |
| Bolt | 516 |
| BoltCatch | 264 |
| MagRelease | 308 |
| Selector | 492 |
| Receiver | 3,140 |
| Handguard | 3,728 |
| Magazine | 1,236 |
| Muzzle | 996 |
| SightFront | 536 |
| SightRear | 568 |
| ChargingHandle | 228 |
| **Total** | **17,460** |

## Animation

Each motion starts at the exported rest pose. Axes below are in the rifle frame.

| Mesh | Motion |
| --- | --- |
| Magazine | Withdraw along −Z from the well, insert along +Z. The origin is at MagWell. |
| ChargingHandle | Pull rearward along −X and return along +X. |
| Bolt | Reciprocate along X on the bore axis, visible through the right port. |
| BoltCatch | Rotate around X through the left paddle hinge. |
| MagRelease | Press the right button along +Y. The catch on the opposite side travels with it. |
| Selector | Rotate both levers together around the transverse Y shaft. |
| Trigger | Rotate around Y at the upper pin to sweep the shoe rearward. |

The cheek riser and butt pad are static. Hide Stock_Poly for stock, Handguard for handguard and Muzzle for muzzleDevice. SightFront and SightRear use the automatic irons group.

## Rig and export checks

MagWell marks the centre of the flared opening and Port marks the centre of the right-side cut. The builder reads `rig.json` without rewriting it. It checks contacts and mounts, verifies four embedded images and compares the serialized FBX bounds in metres exactly against both pairs of bounding keys. A separate Blender reimport checks pivots, mesh counts and the single UV layer. All 17,460 UV triangles must have positive signed area, remain within the unit square and share no interior area across the entire assembly.

## Surface treatment

All 14 meshes share one 1024 × 1024 Longrun PBR set. The marked faces use 5.1 pixels/mm for the magwell, 4.45 for the selector and 4 for the calibre. The normal map recesses the grey-filled Vostrel insignia, model, serial, calibre and selector marks.

The satin FDE coating wears through to black anodising, with smaller spots of exposed metal on contact edges. The black nitride barrel uses normal-mapped fluting. The phosphate brake carries heavier carbon than the port. Dust collects around pins and vents. The black nylon furniture has lighter scuffs and the grip has a hand-polished finish.

Replace the FBX and maps together because the UV layout changed. For Roblox Studio, upload the four PNGs in `textures_pbr/` once. Match each MeshPart by name in [pbr.json](pbr.json). Assign BaseColor to SurfaceAppearance.ColorMap, Normal to NormalMap, Roughness to RoughnessMap and Metalness to MetalnessMap. BaseColor uses sRGB. The other maps use linear data with OpenGL (+Y) tangent-space normals.

The build renders a [first-person view](previews_pbr/fp_view.png), [three-quarter view](previews_pbr/preview_34.png), [left profile](previews_pbr/preview_left.png) and [receiver detail](previews_pbr/closeup.png). The original previews remain in this folder.
