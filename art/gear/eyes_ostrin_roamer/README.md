# Ostrin Roamer

Full-rim spectacles for the rounded R15 Head. Head_Frame combines a matte brown-grey moulded brow, tapered rectangular rims, straight bridge and wide swept temples with downturned tips. Head_Hardware contains the paired satin hinge pins.

Each outer temple carries a small satin silver-grey Ostrin emblem just behind the hinge. The open, faceted O is baked into all four maps on separate UV islands. The finish is factory-new with no wear.

Head_Lens holds the two clear, warm-tinted inserts. Set Roblox Transparency to 0.85 for this group. The preview uses 0.078 opacity per surface to approximate 15% opacity through both walls. The shared atlas includes fine mould grain with smoother lens and pin regions.

Attach all three meshes to Head using rig.json. The FBX uses metres and pbr.json lists the shared maps. The temple length and curvature around the hidden side are inferred from the visible arm. Only the previews include the mannequin.

Rebuild from the repository root with Blender 5.3 in PowerShell.

```powershell
& 'C:/Program Files/Blender Foundation/Blender 5.3/blender.exe' -b --factory-startup --python-exit-code 1 -P art/gear/eyes_ostrin_roamer/build_eyes_ostrin_roamer.py
```
