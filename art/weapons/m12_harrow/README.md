# Greyline | Corvel M12 Harrow

Run from the repo root in PowerShell with Blender 5.3. The builder resets the scene, generates the PBR set and manifest, exports the FBX, checks the embedded maps and bounds against the existing rig, reimports the mesh for UV checks and renders four previews.

```powershell
& "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" -b --python-exit-code 1 -P art/weapons/m12_harrow/build_m12.py
```

## Assembly

The 12-gauge pump shotgun is 0.992 m long with a 0.4699 m barrel. The origin remains at the trigger area. +X points forward, +Z up and +Y left. The bore lies at Y = 0, Z = 0.052 m. Scale distances by 3.57 for studs. The builder reads FBX vertices and translations back in metres and verifies both rig bounds exactly after JSON serialization. The legacy snake_case bounds carry the same values.

## Animation

Each pivot below is the object's local origin. Directions use the rig axes in the rest pose.

| Mesh | Motion |
| --- | --- |
| Pump | Slide along -X to open and +X to close. Both action bars and the handguard contacts travel with it. |
| Bolt | Slide along X with the pump behind the right ejection port. |
| LoadingPort | Rotate around the rear Y pin toward -Y rotation to lift the fork into the receiver. |
| Selector | Slide the cross-bolt safety along Y. The red band is on the right. |
| ActionRelease | Rotate around the upper Y pin to raise the rear paddle. |
| Trigger | Rotate around the upper Y pin to draw the shoe rearward. |

Magazine includes the fixed tube, cap and swivel. Its origin is at MagWell, the rear feed mouth on the tube axis. It stays installed during loading. Port marks the centre of the right ejection opening. There is no detachable magazine release or independent charging handle. The FBX supplies external moving meshes without keyframes or internal mechanics.

Stock components use the stock group, Pump uses handguard and the barrel assembly and crown use barrel. The sights use automatic irons grouping. The rail slot floor retains Mount_optic. The original crown, clamp, wrist, trigger, sight and pump contacts are unchanged.

## Finishes and views

The Harrow has the finish of a police trade-in. Carry has worn the bluing to a grey-brown patina on the receiver. The bolt, loading gate, action bars, muzzle and pump travel show exposed steel. Carbon darkens the muzzle and ejection port. The black synthetic furniture has fine grain, polished hand contact areas and dust between the ribs. The Corvel chevrons, model, serial, gauge and safety marks use recessed strokes with a light grey fill.

All 18 meshes share one embedded 1024 x 1024 Harrow atlas. Both marked receiver flats get 3.95 pixels per millimetre. The build checks positive signed UV area, 0 to 1 bounds and absence of overlap across all reimported triangles. The serialized FBX bounds must match rig.json exactly.

For Roblox, upload the four PNGs in `textures_pbr/` once. Match MeshParts by name in `pbr.json`. Use BaseColor for SurfaceAppearance.ColorMap, Normal for NormalMap, Roughness for RoughnessMap and Metalness for MetalnessMap. BaseColor is sRGB. The other maps use linear data with OpenGL (+Y) tangent-space normals.

[First person](previews_pbr/fp_view.png) · [Three-quarter](previews_pbr/preview_34.png) · [Left profile](previews_pbr/preview_left.png) · [Receiver](previews_pbr/closeup.png)

The original previews and `textures/` remain available for comparison.

## Geometry

| FBX mesh | Triangles |
| --- | ---: |
| Buttpad_Rubber | 140 |
| StockPlate | 68 |
| Stock_Poly | 916 |
| Grip_Rubber | 492 |
| StockHardware | 1,544 |
| Receiver | 672 |
| Bolt | 240 |
| LoadingPort | 164 |
| TriggerHousing | 2,984 |
| Selector | 468 |
| ActionRelease | 232 |
| Trigger | 92 |
| Barrel | 3,208 |
| Magazine | 1,796 |
| Muzzle | 336 |
| SightFront | 252 |
| SightRear | 132 |
| Pump | 3,784 |
| **Total** | **17,520** |
