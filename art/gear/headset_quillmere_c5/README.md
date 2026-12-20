# Quillmere Comline V (black)

Bare-head communications headset for the 1.2 stud rounded R15 head. The tapered black ear shells carry lower battery covers, shallow rim rings and soft annular seals. Twin spring loops, sliding wire yokes and a padded fabric band support the cups. A flexible boom extends from the left pivot to a foam windscreen. The raised upper left badge carries a fictional Q baked into the shared atlas.

All six meshes attach to Head. The FBX uses studs and rig.json gives Head-relative bounds in metres. Apply the four shared 1024 px maps from pbr.json with sRGB base colour and non-colour data for the remaining maps.

Rebuild from the repository root with Blender 5.3 in PowerShell.

```powershell
& "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup --python-exit-code 1 -P art/gear/headset_quillmere_c5/build_headset_quillmere_c5.py
```

The script generates geometry, materials and UVs, checks the exported FBX and renders five views. Only previews contain the mannequin.
