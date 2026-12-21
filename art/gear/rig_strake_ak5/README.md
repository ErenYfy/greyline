# Strake AK-5 Rig

Ranger green chest rig with a bound carrier, three ribbed magazine inserts under narrow retention flaps, twin cord wraps and two utility bags with loop fields and pull tabs. The wider right lid and slim left lid follow the screenshot. Paired chest releases connect the H harness to the bib. The rear panel, webbing rows and twin adjustable side belts are inferred from the visible front. No exterior maker mark was identifiable.

Six material meshes share one 1024 px texture set. The normal map uses tangent space. All surfaces are dielectric. Attach to UpperTorso using rig.json. The combined torso extends from 0.8 above the attachment to 1.2 below. Allow 0.03 studs on either side for the belts. The left view omits the camera-side arm to show both straps. The stand-in is excluded from the FBX.

Rebuild from the repository root in PowerShell with Blender 5.3.

```powershell
& "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup --python-exit-code 1 -P art/gear/rig_strake_ak5/build_rig_strake_ak5.py
```
