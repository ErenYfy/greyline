# VK-47 Bastion

AKM-type factory finish. Black enamel covers the stamped steel. Phosphate hardware has a softer sheen than the bright carrier. Dark red-brown varnish shows the birch grain and alternating plies on the stock and lower handguard.

[Three-quarter view](preview_34.png) | [Left side](preview_left.png) | [Close-up](closeup.png) | [First person](fp_view.png)

## Asset files

[vk47_bastion.fbx](vk47_bastion.fbx) embeds the four 1024 x 1024 maps in [textures_pbr](textures_pbr/). Use sRGB for BaseColor and non-color data for Normal (OpenGL), Roughness and Metalness. [pbr.json](pbr.json) maps mesh names to textures. [rig.json](rig.json) records the rig data.

## Rebuild

Run from this directory in PowerShell with Blender 5.3. This script also builds the listed parts.

```powershell
& "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" -b --factory-startup --python-exit-code 1 -P build_vk47_bastion.py
```

See [CHECKS.md](CHECKS.md) for the FBX reimport and UV checks.

## Related parts

[mag_vk47_30](../../mags/mag_vk47_30/), [mag_vk47_40](../../mags/mag_vk47_40/), [hg_vk_wood](../../mods/hg_vk_wood/), [stock_vk_wood](../../mods/stock_vk_wood/)
