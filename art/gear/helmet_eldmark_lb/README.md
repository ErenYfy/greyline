# Eldmark LB Shell

A high-cut R15 helmet with a desert digital print (#d8d4cc, #b09070 and #7a5a3e), narrow bound rim, black skeleton shroud, three tan fasteners and twin tan bungees. Slotted tan rails with recessed channels and dark clamps sit below the pierced loop panels. The panels have stitched edges and fibre detail in the normal and roughness maps. Adjustable cheek straps connect the chin band to a rear cradle.

All six meshes attach to Head. See rig.json for bounds and pbr.json for the shared texture paths. The rounded head, face and torso appear only in worn previews. The hidden side mirrors the visible hardware. The rear cradle follows the bump helmet fit.

Rebuild from the repository root with Blender 5.3 in PowerShell.

```powershell
& "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup --python-exit-code 1 -P art/gear/helmet_eldmark_lb/build_helmet_eldmark_lb.py
```
