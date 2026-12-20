# Grimwald Jump Carrier

Five UpperTorso meshes share one atlas. Camouflage plate bags support a zippered admin pocket, three tan MOLLE rows and an integrated kangaroo pocket with split loop faces and cross stitching. Open tan shoulder yokes lead to padded sleeves. Three elastic bands per side wrap to a rear assembly with a grab handle, patch field, webbing, zip tracks and crossed retention cord. The rear layout is inferred. Small woven Grimwald labels are baked into the chest and shoulder textures.

The rig origin is the centre of UpperTorso, 0.2 studs above the centre of the combined torso. See CHECKS.md for clearances. The nearest arm is hidden in the left and three-quarter views to show the side bands. The face is above the torso crop.

Rebuild from the repository root with Blender 5.3 on Windows. The script uses Arial Bold and a Python installation with Pillow for the label and comparison strip. Set PIL_PYTHON to the executable if the bundled runtime is unavailable.

```powershell
& "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup --python-exit-code 1 -P art/gear/carrier_grimwald_jump/build_carrier_grimwald_jump.py
```

With the source screenshot in Documents/gear-refs/queue/refs/vests the build also writes the comparison strip into Documents/gear-refs.
