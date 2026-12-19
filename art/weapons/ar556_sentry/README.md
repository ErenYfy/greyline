# Vostrel Arms | AR-556 Sentry

Run from the repository root with Blender 5.3 on Windows. The build reads the original lettering from `textures/sentry.png`, generates the PBR maps and manifest, exports and reimports the FBX, then renders the five standard views. The three review images in `previews_pbr/` are separate from those standard views.

```powershell
& "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" -b --python-exit-code 1 -P art/weapons/ar556_sentry/build_ar556.py
```

## Assembly

The extended rifle is 0.841 m long (about 3.001 studs). The static frame origin is near the trigger. Keep object translations on import. The bore lies at Y = 0, Z = 0.054 m. +X points forward, +Y left and +Z up. The FBX uses 3.57 studs per metre with baked axis conversion.

The build checks triangulated mesh counts, UV layers and pivots on FBX reimport at reciprocal scale. Both sets of bounding keys in `rig.json` store the same full-precision world extrema from that import, in metres. The twelve original points retain their previous precision. `Port` marks the right-side opening and `MagWell` the centre of the sloping inner lip. The stock shell and rubber pad swap together. The buffer stays with the receiver. The handguard includes the forward rail. Sights use the automatic irons group.

## Animation

Origins below are in millimetres in the assembled frame. Apply the indicated motion relative to the rest pose. The dust cover is fixed open.

| Mesh | Origin (X, Y, Z) | Motion |
| --- | --- | --- |
| Magazine | 72, 0, 0 | Withdraw down −Z, insert up +Z |
| ChargingHandle | −90, 0, 70 | Pull along −X, return along +X |
| Bolt | 45, 0, 54 | Reciprocate along X behind the port |
| BoltCatch | 19, 18, 30 | Rock around X |
| MagRelease | 26, 0, 17 | Press along +Y, return along −Y |
| Selector | −32, 0, 21 | Rotate around Y |
| Trigger | 3, 0, 11 | Rotate around Y toward the grip |

## Geometry

| FBX mesh | Triangles |
| --- | ---: |
| Receiver | 4,304 |
| Barrel | 524 |
| Handguard | 4,522 |
| Stock_Poly | 820 |
| Pad_Rubber | 152 |
| Grip_Poly | 704 |
| Muzzle | 492 |
| SightFront | 560 |
| SightRear | 592 |
| Magazine | 1,092 |
| ChargingHandle | 240 |
| Bolt | 268 |
| BoltCatch | 192 |
| MagRelease | 180 |
| Selector | 284 |
| Trigger | 92 |
| **Total** | **15,018** |

## Finishes

The FBX embeds two 1024 × 1024 PBR sets. The bolt visible through the port and the muzzle use `Carbon`. All other meshes use `Sentry`. The original UVs share finish strips across many faces, so some wear repeats. The receiver has dedicated regions for the engraved markings and oily handling marks.

For Roblox Studio, upload the PNGs in `textures_pbr/` once. Match each MeshPart by name in `pbr.json`. Paths are relative to this folder. Assign BaseColor to SurfaceAppearance.ColorMap, Normal to NormalMap, Roughness to RoughnessMap and Metalness to MetalnessMap. BaseColor is sRGB. The remaining maps are linear data, with tangent-space OpenGL (+Y) normals.
