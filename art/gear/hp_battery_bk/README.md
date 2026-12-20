# Black battery box with coiled lead

From the repository root in PowerShell

```powershell
& "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" -b --factory-startup --python-exit-code 1 -P art/gear/hp_battery_bk/build_hp_battery_bk.py
```

| Mesh | Triangles |
| --- | ---: |
| Head_Battery | 1492 |
| Total | 1492 |

Use the Head centre as the Model pivot (rig.pivot is zero).
Place that pivot on `Counterweight` at (0, 0.33, 0.69) studs. The default datum lies inside the existing
mount assembly. The contact face is offset to its exposed surface.
The preview uses the default mount on helmet_ballistic.
Use the four shared maps in pbr.json.
