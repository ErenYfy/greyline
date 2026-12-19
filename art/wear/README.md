# Greyline classic R15 clothing

Each folder contains a Pillow generator, two 585 × 559 RGBA upload textures and a preview. The preview shows the assembled front and back above the shirt and pants maps. Only the shirt and pants files are for upload.

| Folder | Generator | Shirt | Pants | Preview |
| --- | --- | --- | --- | --- |
| op_olive | [make_op_olive.py](op_olive/make_op_olive.py) | [op_olive_shirt.png](op_olive/op_olive_shirt.png) | [op_olive_pants.png](op_olive/op_olive_pants.png) | [op_olive_preview.png](op_olive/op_olive_preview.png) |
| op_grey | [make_op_grey.py](op_grey/make_op_grey.py) | [op_grey_shirt.png](op_grey/op_grey_shirt.png) | [op_grey_pants.png](op_grey/op_grey_pants.png) | [op_grey_preview.png](op_grey/op_grey_preview.png) |
| op_tan | [make_op_tan.py](op_tan/make_op_tan.py) | [op_tan_shirt.png](op_tan/op_tan_shirt.png) | [op_tan_pants.png](op_tan/op_tan_pants.png) | [op_tan_preview.png](op_tan/op_tan_preview.png) |
| op_combat | [make_op_combat.py](op_combat/make_op_combat.py) | [op_combat_shirt.png](op_combat/op_combat_shirt.png) | [op_combat_pants.png](op_combat/op_combat_pants.png) | [op_combat_preview.png](op_combat/op_combat_preview.png) |
| op_softshell | [make_op_softshell.py](op_softshell/make_op_softshell.py) | [op_softshell_shirt.png](op_softshell/op_softshell_shirt.png) | [op_softshell_pants.png](op_softshell/op_softshell_pants.png) | [op_softshell_preview.png](op_softshell/op_softshell_preview.png) |
| op_rolled | [make_op_rolled.py](op_rolled/make_op_rolled.py) | [op_rolled_shirt.png](op_rolled/op_rolled_shirt.png) | [op_rolled_pants.png](op_rolled/op_rolled_pants.png) | [op_rolled_preview.png](op_rolled/op_rolled_preview.png) |
| drifter_hoodie | [make_drifter_hoodie.py](drifter_hoodie/make_drifter_hoodie.py) | [drifter_hoodie_shirt.png](drifter_hoodie/drifter_hoodie_shirt.png) | [drifter_hoodie_pants.png](drifter_hoodie/drifter_hoodie_pants.png) | [drifter_hoodie_preview.png](drifter_hoodie/drifter_hoodie_preview.png) |
| drifter_tracksuit | [make_drifter_tracksuit.py](drifter_tracksuit/make_drifter_tracksuit.py) | [drifter_tracksuit_shirt.png](drifter_tracksuit/drifter_tracksuit_shirt.png) | [drifter_tracksuit_pants.png](drifter_tracksuit/drifter_tracksuit_pants.png) | [drifter_tracksuit_preview.png](drifter_tracksuit/drifter_tracksuit_preview.png) |
| drifter_workwear | [make_drifter_workwear.py](drifter_workwear/make_drifter_workwear.py) | [drifter_workwear_shirt.png](drifter_workwear/drifter_workwear_shirt.png) | [drifter_workwear_pants.png](drifter_workwear/drifter_workwear_pants.png) | [drifter_workwear_preview.png](drifter_workwear/drifter_workwear_preview.png) |

## First-person sleeves

Each `<id>/<id>_sleeve.png` is a seamless 512 × 512 RGB tile for arm parts. Set both `StudsPerTileU` and `StudsPerTileV` to 2 for 256 pixels per stud. [Inspect the labelled 2 × 2 repeats](sleeves-sheet.jpg) across the centre of each panel.

Run `python -B art/wear/make_sleeves.py` from the repository root with NumPy and Pillow 10.1 or newer. This reads the existing shirts and writes only the sleeve tiles, sheet and [sleeves.json](sleeves.json). Each outfit's glove RGB is the per-channel median of rows 106–127 on the eight vertical arm faces. Cuff RGB is 65% of the finished tile's mean RGB, rounded to integers.

[The sleeve generator](make_sleeves.py) uses the shirt palettes and the shared renderer's periodic noise and weave. Combat shares olive's woodland pattern. Rolled uses navy cloth above the exposed forearm and tracksuit uses the navy base under the trim.

## First-person gloves

Use the same opaque 512 × 512 RGB texture on each face of a cube hand. [Compare the three gloves](gloves/gloves-sheet.jpg) or open [coyote tan](gloves/glove_tan.png), [charcoal black](gloves/glove_black.png) and [olive drab](gloves/glove_olive.png).

Run `python -B art/wear/make_gloves.py` after rebuilding sleeves, or on its own with an existing [sleeves.json](sleeves.json). It renders the tiles and labelled sheet, then sets each outfit's `gloveId` to the filename without `.png` whose mean RGB is closest to the original `glove` by Euclidean distance. It preserves the glove and cuff values and leaves all outfit PNGs untouched.

## Batch 3

[Compare all nine sets](outfits-batch3.jpg). The middle row adds three operators between the original operators and the drifters.

- **op_combat** pairs a solid ranger-green torso with woodland sleeves, gloves and padded pants from op_olive.
- **op_softshell** pairs a charcoal jacket with two chest zips and black gloves with coyote cargo pants, knee pads and dark boots.
- **op_rolled** pairs a navy work shirt with rolled cuffs and dark gloves with op_tan arid pants. The exposed forearms use the default [operator preset](../../src/server/Operator.luau) skin RGB (204, 160, 128). This colour is baked into the shirt and stays fixed across presets.

## Batch 2

[Compare the six sets](outfits-batch2.jpg). The top row shows woodland, arid and urban operators. The bottom row pairs a camo hoodie with distressed denim, a navy and red track jacket with green camo trousers, and a faded ochre work jacket with earth-tone camo trousers.

## Rebuilding

[The batch 3 helper](_uniform.py) uses the original layout and fabric renderer. Keep the op_olive shirt and pants and op_tan pants PNGs available when rebuilding the new sets. The commands below rebuild those inputs first.

From the repository root, use Python with Pillow and NumPy (tested with Pillow 13.0.0 and NumPy 2.3.5). To rebuild one set, run `python -B art/wear/op_olive/make_op_olive.py` or substitute another generator from the table. To rebuild everything in PowerShell, run

```powershell
Get-ChildItem art/wear/*/make_*.py | Sort-Object { $_.Directory.Name -in @("op_combat", "op_softshell", "op_rolled") } | ForEach-Object { python -B $_.FullName }
python -B art/wear/make_contact_sheet.py
python -B art/wear/make_sleeves.py
python -B art/wear/make_gloves.py
```

The sheet script reads the nine previews and writes only outfits-batch3.jpg. Regenerate changed sets first.

The original six generators define RGB palettes for the shirt and pants. [The shared renderer](_template.py) seeds NumPy from the folder name and layers noise at several scales around each body part. The grey set samples the pattern in four-pixel blocks. Folds, twill, grime and stitching are applied at final resolution.

The original classic layout uses the wearer's right and left. All faces are opaque, including the glove bands and palms. The assembled views show the shirt over the waistband. Check the flat maps for the belt, outer pockets, palms and soles. The previews omit 3D gear and do not simulate R15 joint deformation.
