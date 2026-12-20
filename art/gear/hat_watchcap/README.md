# Watch Cap

A coyote brown (#6e5c3e) rib-knit cap with a turned-up cuff, rounded lower fold and a soft crown with four shallow shaping seams. The cuff arches over the brows and slopes down around the sides. The return and fitted interior belong to the same continuous Head_Knit mesh. The back and inside were inferred from the single front-quarter reference.

Use rig.json for Head-relative bounds and pbr.json for the four shared maps. BaseColor uses sRGB. Read Normal, Roughness and Metalness as data. The preview head, face and torso are excluded from the FBX.

Rebuild from the repository root with Blender 5.3 in PowerShell.

```powershell
& 'C:/Program Files/Blender Foundation/Blender 5.3/blender.exe' -b --factory-startup --python-exit-code 1 -P art/gear/hat_watchcap/build_hat_watchcap.py
```

The standalone script exports and reimports the FBX, checks fit and UVs, generates the knit maps and renders five studio previews. See CHECKS.md for the measured fit.
