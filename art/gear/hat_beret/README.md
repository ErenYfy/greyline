# Beret

Head_Wool forms the maroon felt crown, the fold pulled down over the wearer's right temple and the inner return. Head_Leather forms the black rolled brow band with a recessed stitched edge. Both attach to Head and share a 1024 px atlas. The felt nap and leather grain vary in colour, roughness and normal response. Both materials are dielectric.

The underside and rear were inferred from the single front oblique view. The shape fits the rounded R15 proxy described in CHECKS.md. Only the worn previews include the mannequin.

Rebuild from the repository root with Blender 5.3 in PowerShell.

    & "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup --python-exit-code 1 -P art/gear/hat_beret/build_hat_beret.py

The script generates the FBX, textures, rig and material manifests, verifies the exported geometry and renders five views with shared studio lighting.
