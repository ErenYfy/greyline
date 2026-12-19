# Greyline | K45 Bramble

Run from the repository root in PowerShell with Blender 5.3.1. The script resets the active scene, prints triangle counts and updates the table below, writes k45_bramble.fbx and renders three 1600 × 900 Eevee previews beside the script.

```powershell
& "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" -b --python-exit-code 1 -P art/weapons/k45_bramble/build_k45.py
```

## Assembly and scale

The Blender model measures 0.600 m overall. The muzzle points along +X and +Z is up. All six meshes share the trigger-area origin. The FBX bakes axis conversion and uses 3.57 studs per meter. Import at 1 unit per stud for a length of approximately 2.142 studs. Keep the shared placement when importing.

The side-folding skeleton stock is modeled extended and joined to Receiver. Both sights are raised. The asset is static and has no rig or hinge pivots. Receiver combines intersecting hard-surface parts into one mesh.

| FBX mesh | Triangles |
| --- | ---: |
| Receiver | 7,110 |
| Magazine | 588 |
| Muzzle | 864 |
| SightFront | 344 |
| SightRear | 376 |
| ChargingHandle | 136 |
| **Total** | **9,418** |

Counts and UV layer presence verified by reimporting the triangulated FBX in Blender. Each mesh has one Smart UV Project map. Smooth by Angle uses 38 degrees.

## Rig points

The build prints 12 reference points and writes them to `rig.json` with the evaluated world-space bounds of all six meshes. Coordinates are rounded to four decimal places in Blender meters before FBX conversion. +X points toward the muzzle, +Z up and +Y left. Multiply distances by `fbx_studs_per_meter` (3.57) for studs.

The raised sights use the aperture center and post tip. Muzzle marks the crown and Mount_muzzle marks the barrel end. PistolGrip uses the center of the paired scales and Trigger uses the straight face of the trigger shoe.

Handguard and Mount_grip sit on the fifth and seventh bottom rail teeth counting from the rear. Mount_tactical sits on the fifth right rail tooth (−Y). Mount_optic uses the top tooth nearest the trigger origin. Mount_stock is the hinge pin center and Mount_handguard is the center of the shroud nose. All mounts have physical references.

## Known limits

The straight 25-round .45 ACP magazine, left charging handle, muzzle protector and raised sights are separate static meshes with a common origin. Animation needs pivots in the target engine. The model represents the exterior only. The stock stays extended as part of Receiver.

## Materials

Principled BSDF values use constant colors without image textures. Use these values to match the finishes if the target importer drops shader parameters.

| Material | Finish | Metallic | Roughness |
| --- | --- | ---: | ---: |
| Metal_Black | Black anodized aluminum on receiver, rail and handguard | 0.78 | 0.39 |
| Polymer | Matte dark gray stock, grip, lower chassis and magazine base | 0.05 | 0.61 |
| Rubber | Butt pad and dark recesses | 0 | 0.86 |
| Steel | Parkerized barrel, magazine body, muzzle and hardware | 0.86 | 0.48 |
