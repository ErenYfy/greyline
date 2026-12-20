# VK-74 Stray

AK-74-type factory finish. Satin black enamel contrasts with matte plum polymer furniture and a black magazine. The phosphate barrel and brake scatter highlights more broadly than the carrier.

[Three-quarter view](preview_34.png) | [Left side](preview_left.png) | [Close-up](closeup.png) | [First person](fp_view.png)

## Asset files

[vk74_stray.fbx](vk74_stray.fbx) embeds the four 1024 x 1024 maps in [textures_pbr](textures_pbr/). Use sRGB for BaseColor and non-color data for Normal (OpenGL), Roughness and Metalness. [pbr.json](pbr.json) maps mesh names to textures. [rig.json](rig.json) records the rig data.

## Rebuild

Run from this directory in PowerShell with Blender 5.3. This script also builds the listed parts.

```powershell
& "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" -b --factory-startup --python-exit-code 1 -P build_vk74_stray.py
```

See [CHECKS.md](CHECKS.md) for the FBX reimport and UV checks.

## Related parts

[mag_vk74_30](../../mags/mag_vk74_30/), [mag_vk74_45](../../mags/mag_vk74_45/), [hg_vk_poly](../../mods/hg_vk_poly/), [stock_vk_poly](../../mods/stock_vk_poly/)
