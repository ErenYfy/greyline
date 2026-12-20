# Boonie Hat

Soft multicam-style ripstop crown with a sewn top panel, lining, two screened metal eyelets per side and a floppy bound brim. Tan webbing loops encircle the base. The thin chin cord runs through a moulded toggle and ends in a short loop. The print and folds are procedural interpretations of the screenshot.

All six material groups attach to Head. The shared atlas uses sRGB base colour and linear normal, roughness and metalness maps. See rig.json for Head-relative bounds and pbr.json for texture assignments. The stand-in appears only in the worn previews.

Rebuild from the repository root in PowerShell with Blender 5.3.

```powershell
& "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup --python-exit-code 1 -P art/gear/hat_boonie/build_hat_boonie.py
```
