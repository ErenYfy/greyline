# Strake Bump Helmet (Tan)

Head attachment for the rounded 1.2 stud R15 head. The domed matte tan shell has two open crown vents, a low brow, high ear cuts and a three-fastener backing plate. The NVG mount is omitted. Five lighter loop panels, slotted rails, a Y harness, chin buckle and rear cradle are included.

Rebuild from the repository root in PowerShell with Blender 5.3.

```powershell
& "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup --python-exit-code 1 -P art/gear/helmet_bump_tn/build_helmet_bump_tn.py
```

All five meshes attach to Head. Use rig.json for bounds and pbr.json for the shared texture set. The build checks the exported triangles against a 1.2 stud head rounded on all edges. See CHECKS.md for the proxy dimensions and measured fit. The head, face and torso appear only in the four worn renders. preview_closeup.png shows the isolated asset.
