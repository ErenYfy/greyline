# Grimwald K-45 Armour

Rounded front and back plate bags carry seven olive webbing rows each. Narrow side wings carry three rows and connect to the lower front strap through paired moulded buckles. The padded collar dips at the chin. Shoulder rolls wrap over the yoke. The inferred back includes a short lifting handle.

Eight UpperTorso meshes share four 1024-square maps. The digital pattern, woven ribs and bar tacks are generated locally. No exterior maker mark was identifiable. The preview figure is excluded from the FBX. The near arm is raised in the left and three-quarter views to show the side webbing.

Fit assumes the UpperTorso pivot is 0.2 studs above the combined torso centre and hanging arms have 0.025 studs of room per side for the wings. See CHECKS.md for clearances and limitations.

Rebuild from the repository root in PowerShell with Blender 5.3.

```powershell
& "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup --python-exit-code 1 -P art/gear/armor_grimwald_k45/build_armor_grimwald_k45.py
```
