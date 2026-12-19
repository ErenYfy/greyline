# Greyline | AR-556 Sentry

Run from the repository root in PowerShell with Blender 5.3.1. The script resets the active scene, prints triangle counts and updates the table below, writes ar556_sentry.fbx and renders three 1600 × 900 Eevee previews beside the script.

```powershell
& "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" -b --python-exit-code 1 -P art/weapons/ar556_sentry/build_ar556.py
```

## Assembly and scale

The Blender model measures 0.841 m overall with a 0.330 m barrel. The muzzle points along +X and +Z is up. All six meshes share the trigger-area origin. The FBX bakes axis conversion and uses 3.57 studs per meter. Import at 1 unit per stud for a length of approximately 3.001 studs. Keep the shared placement when importing.

The six-position stock is modeled extended and joined to Receiver. Both sights are raised. The asset is static and has no rig or hinge pivots. Receiver combines intersecting hard-surface parts into one mesh.

| FBX mesh | Triangles |
| --- | ---: |
| Receiver | 7,362 |
| Magazine | 1,008 |
| Muzzle | 492 |
| SightFront | 344 |
| SightRear | 376 |
| ChargingHandle | 132 |
| **Total** | **9,714** |

Counts and UV layer presence verified by reimporting the triangulated FBX in Blender. Each mesh has one Smart UV Project map. Smooth by Angle uses 38 degrees.

## Materials

Principled BSDF values use constant colors without image textures. Use these values to match the finishes if the target importer drops shader parameters.

| Material | Finish | Metallic | Roughness |
| --- | --- | ---: | ---: |
| Metal_Black | Black anodized aluminum on receiver, rail and handguard | 0.78 | 0.39 |
| Polymer | Matte dark gray stock, grip and magazine | 0.05 | 0.61 |
| Rubber | Butt pad and dark recesses | 0 | 0.86 |
| Steel | Parkerized barrel, muzzle and hardware | 0.86 | 0.48 |
