# Ostrin Navigator

Thin grey-brown metal spectacles with rounded trapezoidal rims, a straight brow bar, an arched lower bridge and bent pad wires. Pivot barrels connect the flared end pieces to straight temples with slim graphite sleeves. The optical blanks are clear. No exterior maker mark could be identified in the reference.

Attach all four meshes to Head using rig.json. Assign the shared 1024 px maps from pbr.json. Set Head_Lens transparency separately in Roblox (start at 0.96). The RGB atlas carries the lens tint and the Blender preview uses a transparent shader. Head_Frame uses #6e6460 with fine satin grain. Head_Pads and Head_Tips use nonmetallic finishes.

The lens outlines measure approximately 0.354 by 0.304 studs. The screenshot informed the taller lens shape. The arms widen around the 1.2 stud head to keep the pivots and sleeves clear. The stand-in and studio lights are preview only.

Rebuild from the repository root with Blender 5.3 and PowerShell.

```powershell
& "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup --python-exit-code 1 -P art/gear/eyes_ostrin_navigator/build_eyes_ostrin_navigator.py
```
