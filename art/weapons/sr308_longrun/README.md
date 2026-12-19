# Vostrel Arms SR308 Longrun

Rebuild from the repository root on Windows with Blender 5.3. The script resets the scene and uses Windows PowerShell, System.Drawing and Arial for the atlas lettering.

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

The twelve original contacts and mounts retain their coordinates. MagWell marks the centre of the flared opening and Port marks the centre of the right-side cut. The builder reads the binary FBX, checks object names, triangle counts, UV layers and embedded image content, then converts the stored vertices and translations back to rifle axes and metres. It compares the bounds with Blender and checks exact equality of the serialized bboxMin and bboxMax against a second FBX read. Legacy bbox_min and bbox_max mirror those values.

## Surface treatment

The four Principled materials share one embedded 1024 × 1024 sRGB atlas, also saved as textures/Longrun.png. One UV layer reuses grain and wear regions. Dedicated regions carry the Vostrel insignia, roll mark, serial, calibre and selector lettering.

| Finish | Metallic | Roughness |
| --- | ---: | ---: |
| Anodised aluminium | 0.78 | 0.39 |
| Parkerised steel | 0.86 | 0.48 |
| Polymer | 0.05 | 0.61 |
| Rubber | 0 | 0.86 |

The build renders left, right, top and three-quarter views. preview_side.png duplicates the right view for existing tooling.
