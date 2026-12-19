# Greyline | Corvel M12 Harrow

Run from the repo root in PowerShell with Blender 5.3. The builder resets the scene, generates the textures, exports the FBX, checks the embedded maps and bounds, writes the rig, renders the previews and updates the counts below.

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

Four embedded 1024 px PNGs in textures/ provide anodised alloy, parkerised steel, polymer and rubber colour with grain and edge wear. The alloy map carries the Corvel chevrons, model, serial, gauge and safety marks. The honed bolt and safety band use solid finishes. One UV set per mesh uses overlapping tiled projections. Preview_side duplicates the right view.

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
