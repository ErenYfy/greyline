# Ostrin Diffract

Full-rim wraparound glasses for a neutral R15 Head. The front follows the screenshot. The unseen temple ends are inferred and taper gently along the rounded sides.

- Head_Frame forms the matte grey-brown moulded rims, heavier brow, short bridge and swept hinge shoulders.
- Head_Temple carries both flat arms with a satin silver-grey Ostrin split lozenge baked into the shared atlas.
- Head_Lens contains two single-surface clear shields. Enable double-sided rendering and set transparency in game (start around 0.96). The RGB maps do not set opacity.

The FBX is in metres with the head centre at 0.392 m above the origin. Use rig.json for Head-relative bounds and pbr.json for the four shared 1024 px maps. Only BaseColor uses sRGB.

Run Blender 5.3 in background mode with -P build_eyes_ostrin_diffract.py to rebuild the FBX, check its readback, generate maps and render the five views. The studio and mannequin are preview-only.
