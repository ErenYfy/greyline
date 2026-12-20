# Black binocular goggles with twin articulation pivots

From the repository root in PowerShell

```powershell
& "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" -b --factory-startup --python-exit-code 1 -P art/gear/hp_nvg_dual_bk/build_hp_nvg_dual_bk.py
```

| Mesh | Triangles |
| --- | ---: |
| Head_Lens | 184 |
| Head_Mount | 420 |
| Head_Tubes | 2214 |
| Total | 2818 |

Use the Head centre as the Model pivot (rig.pivot is zero).
Place that pivot on `NVG` at (0, 0.57, -0.75) studs. The default datum lies inside the existing
mount assembly. The contact face is offset to its exposed surface.
The preview uses the default mount on helmet_ballistic.
Use the four shared maps in pbr.json. Set Head_Lens to Transparency (alpha 0.57). Exported down. Rotate 80 degrees about local X to stow.
