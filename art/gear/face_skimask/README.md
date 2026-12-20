# face_skimask

Two 0.25 x 0.24 eye ovals at (+/-0.23, 0.13) and a 0.36 x 0.19 mouth at (0, -0.28) in head-local studs. The collar follows UpperTorso independently.

Run from this directory in PowerShell with all seven fit assets present.

```powershell
& 'C:/Program Files/Blender Foundation/Blender 5.3/blender.exe' -b --factory-startup --python-exit-code 1 -P build_face_skimask.py
```

| Mesh | Triangles |
|---|---:|
| Head_Mask | 2088 |
| UpperTorso_Neck | 280 |
| Total | 2368 |
