# T9 Hornet

MP5-type factory finish. Satin black lacquer covers the stamped receiver. The phosphate hardware and molded black nylon have distinct surface textures, with more pronounced grain on the grip.

[Three-quarter view](preview_34.png) | [Left side](preview_left.png) | [Close-up](closeup.png) | [First person](fp_view.png)

## Asset files

[t9_hornet.fbx](t9_hornet.fbx) embeds the four 1024 x 1024 maps in [textures_pbr](textures_pbr/). Use sRGB for BaseColor and non-color data for Normal (OpenGL), Roughness and Metalness. [pbr.json](pbr.json) maps mesh names to textures. [rig.json](rig.json) records the rig data.

## Rebuild

Run from this directory in PowerShell with Blender 5.3. Run each listed part's own build script separately to refresh its maps and export.

```powershell
& "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" -b --factory-startup --python-exit-code 1 -P build_t9_hornet.py
```

See [CHECKS.md](CHECKS.md) for the FBX reimport and UV checks.

## Related parts

[mag_t9_15](../../mags/mag_t9_15/), [mag_t9_30](../../mags/mag_t9_30/), [mag_t9_50](../../mags/mag_t9_50/), [mount_claw_hornet](../../mods/mount_claw_hornet/)
