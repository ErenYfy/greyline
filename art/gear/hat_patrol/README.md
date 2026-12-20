# Patrol Cap

Head_Crown combines the flat top, softly creased side panels, stitched lower band and inner facing. Head_Visor is a short, stiffened bill with a curved profile and four rows of topstitching. Both attach to Head and share a 1024 px atlas with a muted woodland camouflage print, woven fabric normals and matte roughness. The print and unseen rear are inferred from the single front-quarter view.

Rebuild from the repository root with Blender 5.3 in PowerShell.

```powershell
& "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup --python-exit-code 1 -P art/gear/hat_patrol/build_hat_patrol.py
```

The build writes the FBX, rig bounds, PBR maps and manifest, fit checks and five studio previews. The mannequin appears only in worn views. See CHECKS.md for neutral fit and mesh counts.
