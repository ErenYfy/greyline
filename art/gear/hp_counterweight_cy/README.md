# Coyote hook-and-loop counterweight pouch

From the repository root in PowerShell

```powershell
& "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" -b --factory-startup --python-exit-code 1 -P art/gear/hp_counterweight_cy/build_hp_counterweight_cy.py
```

| Mesh | Triangles |
| --- | ---: |
| Head_Pouch | 816 |
| Total | 816 |

Use the Head centre as the Model pivot (rig.pivot is zero).
Place that pivot on `Counterweight` at (0, 0.33, 0.69) studs. The default datum lies inside the existing
mount assembly. The contact face is offset to its exposed surface.
The preview uses the default mount on helmet_ballistic.
Use the four shared maps in pbr.json.
