# Lynx Armoured Visor

The FBX contains one raised visor in four Head meshes. The curved armour wraps around the revised Kordava Lynx shell to the two temple pivots. A black seal surrounds the recessed grey window. Its reflective PBR finish is opaque. The finish has no branding or wear.

Rotate all four meshes together about the Head-local X axis through (0, 0.049, -0.045) metres in Roblox coordinates. The exported angle is 0° and the lowered angle is -70°. The preview scene rotates the same assembly for the down view and restores it for the other views.

Rebuild from the repository root with Blender 5.3. The script reads the neighbouring helmet rig for pivot placement and imports the helmet FBX after visor export for clearance checks and mounted renders.

```powershell
& "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup --python-exit-code 1 -P art/gear/hp_lynx_visor/build_hp_lynx_visor.py
```
