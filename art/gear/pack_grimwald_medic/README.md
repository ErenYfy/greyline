# Grimwald Medic Assault Pack

The rounded clamshell has a bound zipper track, twin pulls, four tan MOLLE rows, side loops and a blank loop field. Two webbing straps with moulded release buckles secure the separate lower pouch. Camouflage shoulder pads feed into chest adjusters and narrow returns under the torso.

The original procedural print, weave, stitching and loop pile share a 1024 px PBR atlas. The base webbing colour is #a09068. The screenshot did not establish a maker mark and the exact commercial model could not be verified, so the pack carries no branding.

Run Blender 5.3 from the repository root to regenerate the FBX, manifests, textures and five previews.

~~~powershell
& "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup --python-exit-code 1 -P art/gear/pack_grimwald_medic/build_pack_grimwald_medic.py
~~~

Attach all four meshes to UpperTorso using rig.json. Use pbr.json for texture paths. Only BaseColor uses sRGB. The stand-in is preview-only.
