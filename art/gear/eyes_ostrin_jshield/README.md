# Ostrin J-Shield

A single rose polycarbonate shield with angular cheek edges and a central notch hangs from a brown-grey moulded brow bar. A centre clip, inverted V nose pads, hinge pins, straight temples and soft end grips complete the assembly. The raised temple plates carry an original split chevron baked into the shared atlas. Rear temple length and curvature were inferred from the rounded head fit.

Attach all five meshes to Head using rig.json. Apply the four shared maps in pbr.json and set Head_Lens transparency to 0.70 in game. The studio renders simulate the rose filter across both lens surfaces. The centre inner surface sits 25.95 mm (0.093 studs) ahead of the flat face. See CHECKS.md for exported dimensions and clearance.

Rebuild from the repository root with Blender 5.3 in PowerShell.

```powershell
& "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup --python-exit-code 1 -P art/gear/eyes_ostrin_jshield/build_eyes_ostrin_jshield.py
```
