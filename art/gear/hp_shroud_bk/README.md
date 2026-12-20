# Black anodised three-point receiver

From the repository root in PowerShell

```powershell
& "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" -b --factory-startup --python-exit-code 1 -P art/gear/hp_shroud_bk/build_hp_shroud_bk.py
```

| Mesh | Triangles |
| --- | ---: |
| Head_Shroud | 1400 |
| Total | 1400 |

Use the Head centre as the Model pivot (rig.pivot is zero).
Place that pivot on `Shroud` at (0, 0.432, -0.672) studs. The default datum lies inside the existing
mount assembly. The contact face is offset to its exposed surface.
The preview uses the default mount on helmet_ballistic.
Use the four shared maps in pbr.json.
