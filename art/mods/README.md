# Greyline attachments

Run each build from the repository root with Blender 5.3. For example,

```powershell
& "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" -b -P art/mods/optic_rd_pip/build_optic_rd_pip.py
```

Each script uses the adjacent parent module `common.py` and writes its FBX, `preview_34.png` and `rig.json` in the part directory. The scripts model in millimetres and convert to metres before the Greyline FBX export scale of 3.57 studs per metre. The preview uses Cycles with the weapon studio lighting and AgX contrast.

## Mesh budgets

Counts are triangles in the exported meshes. Select a part to open its preview.

| Part | Total | By mesh |
| --- | ---: | --- |
| [comp_556](comp_556/preview_34.png) | 2,312 | Baffles 1,152, Bridge 88, Collar 672, Core 160, Crown 240 |
| [grip_angle_fin](grip_angle_fin/preview_34.png) | 1,988 | Body 116, Clamp 132, Hardware 1,120, Heel 80, Inlay 88, Stop 188, Tread 264 |
| [grip_vert_post](grip_vert_post/preview_34.png) | 2,708 | Body 476, Clamp 132, Hardware 560, Heel 448, Tread 1,092 |
| [optic_2x_prism](optic_2x_prism/preview_34.png) | 3,596 | Body 560, Clamp 132, Dial 848, Focus 560, Hardware 840, Housing 44, Lens 184, Retainer 384, Saddle 44 |
| [optic_4x_tube](optic_4x_tube/preview_34.png) | 3,940 | Body 952, Clamp 88, Feet 136, Focus 560, Hardware 280, Lens 184, Retainer 384, Rings 544, Saddle 44, Turrets 768 |
| [optic_8x_long](optic_8x_long/preview_34.png) | 3,964 | Body 952, Clamp 88, Feet 136, Focus 392, Hardware 280, Lens 184, Retainer 384, Rings 544, Saddle 44, Shade 192, Turrets 768 |
| [optic_holo_box](optic_holo_box/preview_34.png) | 2,556 | Battery 56, Cap 116, Clamp 132, Controls 88, Deck 44, Hardware 1,120, Hood 96, Lens 20, Panel 576, Skirt 88, Tread 220 |
| [optic_rd_pip](optic_rd_pip/preview_34.png) | 1,368 | Brace 88, Clamp 132, Deck 44, Dial 104, Emitter 44, Hardware 840, Hood 96, Lens 20 |
| [optic_ridge_6x](optic_ridge_6x/preview_34.png) | 3,840 | Body 952, Clamp 88, Feet 204, Focus 392, Hardware 280, Lens 184, Retainer 384, Rings 544, Saddle 44, Turrets 768 |
| [supp_308](supp_308/preview_34.png) | 3,376 | Body 576, Cap 736, Coupler 944, Splines 1,120 |
| [supp_556](supp_556/preview_34.png) | 3,360 | Bands 768, Body 576, Cap 736, Coupler 832, Splines 448 |
| [supp_9_45](supp_9_45/preview_34.png) | 3,760 | Bands 1,728, Body 576, Cap 736, Coupler 720 |
| [tac_laser](tac_laser/preview_34.png) | 2,440 | Body 44, Clamp 132, Cover 44, Dial 444, Emitter 336, Hardware 840, Lens 92, Panel 244, Switch 44, Tread 220 |
| [tac_light](tac_light/preview_34.png) | 2,984 | Bezel 384, Body 768, Clamp 132, Fins 448, Hardware 560, Lens 124, Saddle 44, Switch 524 |
| **All parts** | **42,192** | |

## Rig points

Coordinates are (X, Y, Z) in metres with +X forward, +Y left and +Z up. Mount is the centre of the clamp underside for sights and rail accessories, the top of the clamp for grips and the rear thread face for muzzle devices. Paired rings share a mount midway between the feet. Light and Laser point along +X. Each rig also stores the mesh bounds in `bboxMin` and `bboxMax`.

| Rig | Origin | Point | Second point |
| --- | --- | --- | --- |
| [comp_556](comp_556/rig.json) | Mount (0, 0, 0) | Muzzle (0.06, 0, 0) | — |
| [grip_angle_fin](grip_angle_fin/rig.json) | Mount (0, 0, 0) | LeftGrip (-0.015, 0, -0.04) | — |
| [grip_vert_post](grip_vert_post/rig.json) | Mount (0, 0, 0) | LeftGrip (0, 0, -0.055) | — |
| [optic_2x_prism](optic_2x_prism/rig.json) | Mount (0, 0, 0) | EyeRear (-0.047, 0, 0.034) | EyeFront (0.047, 0, 0.034) |
| [optic_4x_tube](optic_4x_tube/rig.json) | Mount (0, 0, 0) | EyeRear (-0.1376, 0, 0.037) | EyeFront (0.1376, 0, 0.037) |
| [optic_8x_long](optic_8x_long/rig.json) | Mount (0, 0, 0) | EyeRear (-0.1876, 0, 0.043) | EyeFront (0.1876, 0, 0.043) |
| [optic_holo_box](optic_holo_box/rig.json) | Mount (0, 0, 0) | EyeRear (-0.01, 0, 0.037) | EyeFront (-0.008, 0, 0.037) |
| [optic_rd_pip](optic_rd_pip/rig.json) | Mount (0, 0, 0) | EyeRear (0.011, 0, 0.022) | EyeFront (0.013, 0, 0.022) |
| [optic_ridge_6x](optic_ridge_6x/rig.json) | Mount (0, 0, 0) | EyeRear (-0.1626, 0, 0.04) | EyeFront (0.1626, 0, 0.04) |
| [supp_308](supp_308/rig.json) | Mount (0, 0, 0) | Muzzle (0.19, 0, 0) | — |
| [supp_556](supp_556/rig.json) | Mount (0, 0, 0) | Muzzle (0.16, 0, 0) | — |
| [supp_9_45](supp_9_45/rig.json) | Mount (0, 0, 0) | Muzzle (0.17, 0, 0) | — |
| [tac_laser](tac_laser/rig.json) | Mount (0, 0, 0) | Laser (0.034, -0.007, 0.018) | — |
| [tac_light](tac_light/rig.json) | Mount (0, 0, 0) | Light (0.051, 0, 0.022) | — |
