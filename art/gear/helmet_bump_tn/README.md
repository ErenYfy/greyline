# Strake Bump Helmet (Tan)

Head attachment for the rounded 1.2 stud R15 head. The domed matte tan shell has two recessed crown vents with dark walls and closed floors, a low brow, high ear cuts and a tapered tan shroud with three mounting screws. Two side cut-outs flank a central slot, each backed by a dark recessed liner. The shroud spans 108 x 90 mm with a 17 mm raised bevelled frame. The NVG arm is omitted. Four stitched loop panels cover the front crown, sides and rear. The fibre pattern varies base colour, tangent-space normals and roughness. Slotted rails, a Y harness, chin buckle and rear cradle complete the assembly.

Rebuild from the repository root in PowerShell with Blender 5.3.

```powershell
& "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup --python-exit-code 1 -P art/gear/helmet_bump_tn/build_helmet_bump_tn.py
```

All five meshes attach to Head. Use rig.json for bounds and pbr.json for the shared texture set. The build checks the exported triangles against a 1.2 stud head rounded on all edges. See CHECKS.md for the proxy dimensions and measured fit. The rounded head, face with bar eyebrows and torso appear only in the four worn renders. preview_closeup.png shows the isolated asset.
