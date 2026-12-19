# op_digital_flora · rigid R15 uniform

Run from this directory in PowerShell with Blender 5.3.1.

```powershell
& 'C:\Program Files\Blender Foundation\Blender 5.3\blender.exe' -b --factory-startup --python-exit-code 1 -P ..\build_outfit.py -- op_digital_flora
```

The build regenerates the blend, FBX, manifest, 14 PNGs and five Cycles previews including preview_hand.png. Keep the textures folder beside the FBX. The grey fit dummy and lights exist only during rendering. The presentation pose allows extra lateral room for the sleeves and trousers.

## Pivots and axes

Each object's local zero is the centre of its matching body box. Object translation places the part in the display pose. All rotations are identity and scales are one. The JSON size gives the **body** width, height and depth in studs. Keep the clothing's additional thickness when importing.

Blender +X is character left, +Y faces forward and +Z points up. The FBX conversion is a −90° rotation about X. It sends (x, y, z) to (x, z, −y), so the jacket front faces Roblox −Z and the head points toward +Y.

Export uses `axis_forward='-Z'`, `axis_up='Y'`, `use_space_transform=True`, `bake_space_transform=True`, `apply_unit_scale=False`, `global_scale=0.01`, `use_triangles=True`, `bake_anim=False` and relative texture paths. The 0.01 cancels Blender's 100× FBX conversion. One Blender unit becomes one raw FBX coordinate unit. The script parses the binary file to check local vertices, translations, identity rotations and scales for every named mesh. It also checks each source triangle lies entirely outside at least one plane of its own body box.

Import as separate meshes with source pivots preserved and one file unit per stud. Check the two-stud torso body span and the hand shell alignment before welding. Recentring on mesh bounds would shift asymmetric pieces. With source pivots preserved, use `shell:PivotTo(bodyPart.CFrame)` and weld to the matching part. Studio import and animated joint clearance have not been tested.

## Fabric and geometry

Each 512 × 512 RGB map samples the existing op_digital_flora_sleeve.png at 256 source pixels per stud, matching the 4× tile scale in _camo4.py and the classic 64 px/stud layout. The jacket, sleeves and trousers use the same four-colour Digital Flora pixel print. The chest and cargo pockets use dedicated fabric regions with stitched centre pleats and paired snaps on the flaps. A dark brown belt, olive straps, charcoal knee pads with chevron tread and recessed fasteners and dark brown boots follow the classic outfit. Fold shading, stitching, edge occlusion and projected contact shadows are baked procedurally. Trim reuses UV regions. Raised details are closed components of the same mesh. Garment faces stand roughly 0.03–0.08 studs proud, with closer inner returns and extensions at the collar and cuffs.

Each hand is a single closed shell with a 29% darker camo base, a stitched hem and a gathered fold. The top narrows to 0.006 studs of side clearance inside the 0.009-stud inner wall of the forearm.

| Part | Triangles per mesh |
| --- | ---: |
| UpperTorso | 1,260 |
| LowerTorso | 692 |
| LeftUpperArm, RightUpperArm | 780 |
| LeftLowerArm, RightLowerArm | 620 |
| LeftHand, RightHand | 444 |
| LeftUpperLeg, RightUpperLeg | 604 |
| LeftLowerLeg, RightLowerLeg | 1,084 |
| LeftFoot, RightFoot | 568 |
| **Total across 14 meshes** | **10,152** |
