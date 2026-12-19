# Greyline | M12 Harrow

Run from the repository root in PowerShell with Blender 5.3.1. The builder resets the scene, updates the triangle table, writes the FBX and rig.json, and renders three 1600 × 900 Eevee previews beside the script.

```powershell
& "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" -b --python-exit-code 1 -P art/weapons/m12_harrow/build_m12.py
```

## Assembly and scale

This 12-gauge pump shotgun measures 0.992 m overall. The barrel spans 0.4699 m (18.5 inches) from the breech to the crown. +X points forward, +Z up and +Y left. Preserve the shared trigger-area origin. The FBX bakes axis conversion and uses 3.57 studs per meter. Import at 1 unit per stud for a length of 3.541 studs.

Receiver includes the stock, wrist, trigger group, barrel, fixed magazine tube and clamp. Magazine is the short tube cap. Muzzle is the crown. Pump includes the ribbed forend and both action bars. Translate Pump along −X for the rearward stroke.

| FBX mesh | Triangles |
| --- | ---: |
| Receiver | 5,884 |
| Magazine | 524 |
| Muzzle | 336 |
| SightFront | 252 |
| SightRear | 132 |
| Pump | 2,088 |
| **Total** | **9,216** |

FBX reimport confirmed the triangle counts and one Smart UV Project map per mesh. Smooth by Angle uses 38 degrees.

## Rig points

`rig.json` records evaluated bounds and 12 contacts in Blender meters rounded to four decimal places. Multiply distances by 3.57 for studs.

- RearAperture sits at the floor of the rear notch. FrontPost marks the bead center on the same sight line. Muzzle marks the bore center at the crown face.
- PistolGrip is centered between the wrist panels. Trigger is on the straight finger contact. Handguard sits under the middle pump rib.
- Mount_stock marks the stock joint and Mount_handguard the pump shell’s front face on the tube axis.
- Mount_optic, Mount_muzzle, Mount_grip and Mount_tactical use the sighting strip, crown seat, forward pump rib and right clamp screw respectively. These substitute points are listed in `notes`. Move the pump contacts with Pump during animation.

## Materials

Constant Principled BSDF colors match the Sentry. No image textures are required.

| Material | Finish | Metallic | Roughness |
| --- | --- | ---: | ---: |
| Metal_Black | Blackened receiver, tube and clamp | 0.78 | 0.39 |
| Polymer | Stock, wrist and forend | 0.05 | 0.61 |
| Rubber | Recoil pad, grip inserts and recesses | 0 | 0.86 |
| Steel | Barrel, crown, bolt and hardware | 0.86 | 0.48 |

## Known limits

Static game asset with intersecting hard-surface components. The bolt, loading gate and trigger stay fixed. No armature, animation, internal cycling mechanism, accessory rails or exposed muzzle threads are included.
