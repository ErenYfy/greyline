# Strake Bump Helmet (Tan)

Head attachment for the rounded 1.2 stud R15 head. The three front fasteners accept a separate shroud visually. The helmet ships bare.

Rebuild from the repository root in PowerShell with Blender 5.3.

```powershell
& "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup --python-exit-code 1 -P art/gear/helmet_bump_tn/build_helmet_bump_tn.py
```

All five meshes attach to Head. Use rig.json for bounds and pbr.json for the shared texture set. The mannequin appears only in the worn renders.
