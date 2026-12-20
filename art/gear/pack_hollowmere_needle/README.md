# Hollowmere Needle

A narrow, rounded multicam-style Cordura pack with paired zipper tracks, coyote cord pulls, three rows of webbing, a bound loop field and a left stretch bottle pocket. The fictional Hollowmere wordmark is baked below the loop field. Two padded shoulder straps taper into adjustable webbing that returns beneath the torso.

All eight mesh groups attach to UpperTorso. The shell follows the spine with the crown 0.009 studs below shoulder height. The harness and pulls extend beyond the shell dimensions. See CHECKS.md for the full assembly bounds and neutral-pose clearances.

The script generates the geometry, atlas, four shared maps, FBX, manifests, fit report and five studio views. The stand-in is preview-only. Rebuild from the repository root with Blender 5.3 in PowerShell.

```powershell
& "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup --python-exit-code 1 -P art/gear/pack_hollowmere_needle/build_pack_hollowmere_needle.py
```
