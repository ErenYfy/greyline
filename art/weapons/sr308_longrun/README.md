# Greyline | SR308 Longrun

Run from the repository root in PowerShell with Blender 5.3.1. The script resets the active scene, prints triangle counts and updates the table below, writes sr308_longrun.fbx and renders three 1600 × 900 Eevee previews beside the script.

```powershell
& "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" -b --python-exit-code 1 -P art/weapons/sr308_longrun/build_sr308.py
```

## Assembly and scale

The Blender model measures 1.0335 m overall with a 0.4572 m (18-inch) barrel. The muzzle points along +X and +Z is up. All six meshes share the trigger-area origin. The FBX bakes axis conversion and uses 3.57 studs per meter. Import at 1 unit per stud for a length of approximately 3.690 studs. Keep the shared placement when importing.

The precision stock is modeled with the cheek riser raised and the butt pad extended. Both adjustments are static and joined to Receiver. The curved 20-round magazine, three-port brake and charging handle are separate meshes. Both sights are raised. The asset is static and has no rig or hinge pivots. Receiver combines intersecting hard-surface parts into one mesh.

| FBX mesh | Triangles |
| --- | ---: |
| Receiver | 7,776 |
| Magazine | 688 |
| Muzzle | 612 |
| SightFront | 344 |
| SightRear | 376 |
| ChargingHandle | 132 |
| **Total** | **9,928** |

Counts and UV layer presence verified by reimporting the triangulated FBX in Blender. Each mesh has one Smart UV Project map. Smooth by Angle uses 38 degrees.

## Rig points

The build prints 12 reference points and writes them to `rig.json` with the evaluated world-space bounds of all six meshes. Coordinates are rounded to four decimal places in Blender meters before FBX conversion. +X points toward the muzzle, +Z up and +Y left. Multiply distances by `fbx_studs_per_meter` (3.57) for studs.

The handguard contacts use the nearest solid bridges between vents. Measured from the rear of the shell, `Handguard` sits at 64%, `Mount_grip` at 75% and `Mount_tactical` at 75% on the right (−Y). `Mount_stock` marks the rear of the buffer tube inside the extended stock. Mount_handguard marks the front face center of the shell. Mount_optic uses the nearest rail tooth to the origin and Mount_muzzle marks the barrel end. RearAperture and FrontPost share a height of 0.1104 m. Muzzle marks the brake exit, PistolGrip the center between the grip panels and Trigger the center of the finger contact edge.

## Materials

Principled BSDF values use constant colors without image textures. Use these values to match the finishes if the target importer drops shader parameters.

| Material | Finish | Metallic | Roughness |
| --- | --- | ---: | ---: |
| Metal_Black | Black anodized aluminum on receiver, rail and handguard | 0.78 | 0.39 |
| Polymer | Matte dark gray stock, grip and magazine | 0.05 | 0.61 |
| Rubber | Butt pad and dark recesses | 0 | 0.86 |
| Steel | Parkerized barrel, muzzle and hardware | 0.86 | 0.48 |
