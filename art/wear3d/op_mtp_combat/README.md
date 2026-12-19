# op_mtp_combat · rigid R15 uniform

Rebuild from the repository root in PowerShell with Blender 5.3.

```powershell
& 'C:\Program Files\Blender Foundation\Blender 5.3\blender.exe' -b --factory-startup --python-exit-code 1 -P art/wear3d/build_outfit.py -- op_mtp_combat
```

The batch-4 combat shirt uses black fabric (RGB 35, 37, 39) with a stand collar, topstitched yoke and front zip. Omitting the pilot's chest pockets removes 264 triangles. Sleeves and trousers sample `op_mtp_combat_sleeve.png` at 256 source pixels per stud. Each hand is a full closed shell with a 29% darker MTP base.

Keep the 14 separate 512 × 512 maps in `textures/` beside the FBX. The five previews include a grey fit dummy that is excluded from the delivered meshes.

## Import

Preserve the named meshes and body-centred source pivots. JSON sizes describe the underlying body boxes in studs. Blender +X points left, +Y forward and +Z up. The FBX maps (x, y, z) to (x, z, −y) with forward −Z, up Y, both space transforms enabled, unit scaling off and global scale 0.01. The export uses triangles, relative paths and no animation.

The build checks body clearance and verifies FBX vertices and transforms. Animated joint clearance in Roblox Studio remains untested.

| R15 part | Triangles per mesh |
| --- | ---: |
| UpperTorso | 996 |
| LowerTorso | 692 |
| LeftUpperArm, RightUpperArm | 780 |
| LeftLowerArm, RightLowerArm | 620 |
| LeftHand, RightHand | 444 |
| LeftUpperLeg, RightUpperLeg | 604 |
| LeftLowerLeg, RightLowerLeg | 1,084 |
| LeftFoot, RightFoot | 568 |
| **Total across 14 meshes** | **9,888** |
