# ar556_sentry factory finish checks

Blender 5.3.1, factory startup. Run the command in [README](README.md) to rebuild the asset and run the built-in checks.

| Check | Result |
| --- | --- |
| Build and FBX reimport | PASS · 16 meshes, triangle counts and pivots verified |
| UV atlas | PASS · one UV layer per mesh, positive triangle area, in bounds and no overlaps |
| PBR | PASS · all 16 manifest entries reference the four 1024 × 1024 maps, byte-matched to the embedded FBX images |
| Preservation against pre-pass FBX | PASS · model names and transforms, geometry, UVs and global axis settings unchanged |
| Rig | PASS · rig.json matches the pre-pass data including attachment points |
| Renders | PASS · 4 views saved in [previews_pbr_v4](previews_pbr_v4/), including [first person](previews_pbr_v4/fp_view.png) |
