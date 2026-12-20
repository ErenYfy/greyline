# Ball Cap

Forward-facing Head accessory in ranger green-grey (#5e6658). Six soft twill panels meet at the crown. The shared atlas carries the weave, topstitching and embroidered eyelet detail. A curved, fabric-covered visor sits below a blank rectangular loop field. The rear arch and woven adjustment strap are inferred from the build notes.

The loop field measures 0.464 studs across and 0.246 studs vertically, sized to match the screenshot. The visor projects about 0.36 studs beyond the centre of the crown rim. The rounded head, simple face and torso appear only in the worn previews.

Rebuild from the repository root with Blender 5.3 in PowerShell.

```powershell
& "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup --python-exit-code 1 -P art/gear/hat_ballcap/build_hat_ballcap.py
```

See rig.json for Head-relative bounds in metres and pbr.json for texture paths.
