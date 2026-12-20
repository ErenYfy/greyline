# Kordava Lynx

The bare full-cut shell has a factory-new black (#26282c) finish, a plain brow, a thin lower rim and rounded ear sections. A small crown button sits above the dome. The right ear carries the comms housing. Twin black straps join a moulded chin cup.

The armoured visor belongs to the separate item `hp_lynx_visor`. Only the two round temple pivots remain on the helmet, under the existing mesh name `Head_Rails`. The five meshes attach to Head using rig.json and share the four maps in pbr.json. The preview mannequin stays out of the FBX.

Rebuild from the repository root with Blender 5.3 and the adjacent gearkit modules.

```powershell
& "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup --python-exit-code 1 -P art/gear/helmet_kordava_lynx/build_helmet_kordava_lynx.py
```
