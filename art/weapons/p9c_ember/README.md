# P9C Ember

Glock 19-type factory finish. The neutral black nitride slide has a satin sheen. The matte polymer frame carries a raised grip pattern. The bronze barrel hood, sight dots and engraved lettering retain their contrasting finishes.

[Three-quarter view](preview_34.png) | [Left side](preview_left.png) | [Close-up](closeup.png) | [First person](fp_view.png)

## Asset files

[p9c_ember.fbx](p9c_ember.fbx) embeds the four 1024 x 1024 maps in [textures_pbr](textures_pbr/). Use sRGB for BaseColor and non-color data for Normal (OpenGL), Roughness and Metalness. [pbr.json](pbr.json) maps mesh names to textures. [rig.json](rig.json) records the rig data.

## Rebuild

Run from this directory in PowerShell with Blender 5.3. Run each listed part's own build script separately to refresh its maps and export.

```powershell
& "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" -b --factory-startup --python-exit-code 1 -P build_p9c_ember.py
```

See [CHECKS.md](CHECKS.md) for the FBX reimport and UV checks.

## Related parts

[mag_p9_12](../../mags/mag_p9_12/), [mag_p9_33](../../mags/mag_p9_33/), [barrel_p9c_thread](../../mods/barrel_p9c_thread/), [optic_dot_closed](../../mods/optic_dot_closed/)
