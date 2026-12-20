# Lynx Armoured Visor

The swept black armour carries a recessed grey ballistic window, rubber binding, two pivot arms and socket hardware. The glass uses an opaque grey PBR finish. All four meshes attach to Head. The exported pose is raised.

Use the Head-local X axis through (0, 0.049, -0.045) metres in Roblox coordinates. Rotate the four meshes together by -66 degrees for the lowered pose. Use discrete pose changes because the Kordava Lynx fixed peak obstructs intermediate angles.

Rebuild from the repository root with Blender 5.3. The script constructs the visor independently and imports the neighbouring helmet FBX after export for fit verification and mounted previews.

```powershell
& "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup --python-exit-code 1 -P art/gear/hp_lynx_visor/build_hp_lynx_visor.py
```
