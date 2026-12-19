# Greyline | B338 Ridge

Run from the repository root in PowerShell with Blender 5.3.1. The script resets the active scene, prints triangle counts and updates the table below, writes b338_ridge.fbx and renders three 1600 × 900 Eevee previews beside the script.

```powershell
& "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" -b --python-exit-code 1 -P art/weapons/b338_ridge/build_b338.py
```

## Assembly and scale

The Blender model measures 1.252 m overall with the brake fitted. The muzzle points along +X and +Z is up. All six meshes share the trigger-area origin. The FBX bakes axis conversion and uses 3.57 studs per meter. Import at 1 unit per stud for a length of approximately 4.469 studs. Keep the shared placement when importing.

The extended folding stock, cheek riser, rear support, grip, fluted barrel and slotted forend are joined to Receiver. Magazine is a detachable five-round box. Muzzle contains the brake. Bolt contains the right-side handle and knob. SightFront and SightRear are low rail stops.

| FBX mesh | Triangles |
| --- | ---: |
| Receiver | 7,310 |
| Magazine | 568 |
| Muzzle | 706 |
| SightFront | 100 |
| SightRear | 100 |
| Bolt | 904 |
| **Total** | **9,688** |

Counts and UV layer presence verified by reimporting the triangulated FBX in Blender. Each mesh has one Smart UV Project map. Smooth by Angle uses 38 degrees.

## Rig points

The build prints 12 reference points and writes them to `rig.json` with the evaluated world-space bounds of all six meshes. Coordinates are rounded to four decimal places in Blender meters before FBX conversion. +X points toward the muzzle, +Z up and +Y left. Multiply distances by `fbx_studs_per_meter` (3.57) for studs.

RearAperture and FrontPost sit 40 mm above the first and last rail teeth. Mount_optic uses the tooth closest to the trigger origin. Muzzle marks the brake exit and Mount_muzzle the barrel end. PistolGrip centers on the palm panels and Trigger on the finger contact. Handguard and Mount_grip use solid bridges between underside slots. Mount_tactical uses the right side bridge. Mount_stock marks the hinge interface. Mount_handguard uses the integral forend tip.

## Materials

Principled BSDF values use constant colors without image textures. Use these values to match the finishes if the target importer drops shader parameters.

| Material | Finish | Metallic | Roughness |
| --- | --- | ---: | ---: |
| Metal_Black | Black anodized aluminum on receiver, rail and handguard | 0.78 | 0.39 |
| Polymer | Matte dark gray stock, grip and magazine | 0.05 | 0.61 |
| Rubber | Butt pad and dark recesses | 0 | 0.86 |
| Steel | Parkerized barrel, muzzle and hardware | 0.86 | 0.48 |

## Known limits

The chassis combines intersecting solids. The stock hinge is static. The bolt handle and magazine share the assembly origin and need animation pivots in the game. There are no bones, animations, iron sights or scope.

