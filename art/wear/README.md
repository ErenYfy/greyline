# Greyline classic R15 clothing

Each folder contains a Pillow generator, two 585 × 559 RGBA upload textures and a preview. The preview shows the assembled front and back above the shirt and pants maps. Only the shirt and pants files are for upload.

| Folder | Generator | Shirt | Pants | Preview |
| --- | --- | --- | --- | --- |
| op_olive | [make_op_olive.py](op_olive/make_op_olive.py) | [op_olive_shirt.png](op_olive/op_olive_shirt.png) | [op_olive_pants.png](op_olive/op_olive_pants.png) | [op_olive_preview.png](op_olive/op_olive_preview.png) |
| op_grey | [make_op_grey.py](op_grey/make_op_grey.py) | [op_grey_shirt.png](op_grey/op_grey_shirt.png) | [op_grey_pants.png](op_grey/op_grey_pants.png) | [op_grey_preview.png](op_grey/op_grey_preview.png) |
| op_tan | [make_op_tan.py](op_tan/make_op_tan.py) | [op_tan_shirt.png](op_tan/op_tan_shirt.png) | [op_tan_pants.png](op_tan/op_tan_pants.png) | [op_tan_preview.png](op_tan/op_tan_preview.png) |
| drifter_hoodie | [make_drifter_hoodie.py](drifter_hoodie/make_drifter_hoodie.py) | [drifter_hoodie_shirt.png](drifter_hoodie/drifter_hoodie_shirt.png) | [drifter_hoodie_pants.png](drifter_hoodie/drifter_hoodie_pants.png) | [drifter_hoodie_preview.png](drifter_hoodie/drifter_hoodie_preview.png) |
| drifter_tracksuit | [make_drifter_tracksuit.py](drifter_tracksuit/make_drifter_tracksuit.py) | [drifter_tracksuit_shirt.png](drifter_tracksuit/drifter_tracksuit_shirt.png) | [drifter_tracksuit_pants.png](drifter_tracksuit/drifter_tracksuit_pants.png) | [drifter_tracksuit_preview.png](drifter_tracksuit/drifter_tracksuit_preview.png) |
| drifter_workwear | [make_drifter_workwear.py](drifter_workwear/make_drifter_workwear.py) | [drifter_workwear_shirt.png](drifter_workwear/drifter_workwear_shirt.png) | [drifter_workwear_pants.png](drifter_workwear/drifter_workwear_pants.png) | [drifter_workwear_preview.png](drifter_workwear/drifter_workwear_preview.png) |

## Batch 2

[Compare the six sets](outfits-batch2.jpg). The top row shows woodland, arid and urban operators. The bottom row pairs a camo hoodie with distressed denim, a navy and red track jacket with green camo trousers, and a faded ochre work jacket with earth-tone camo trousers.

From the repository root, use Python with Pillow and NumPy (tested with Pillow 13.0.0 and NumPy 2.3.5). To rebuild one set, run `python -B art/wear/op_olive/make_op_olive.py` or substitute another generator from the table. To rebuild everything in PowerShell, run

```powershell
Get-ChildItem art/wear/*/make_*.py | ForEach-Object { python -B $_.FullName }
python -B art/wear/make_contact_sheet.py
```

The sheet reads the existing previews. Regenerate changed sets first.

Each generator defines RGB palettes for the shirt and pants. [The shared renderer](_template.py) seeds NumPy from the folder name and layers noise at several scales around each body part. The grey set samples the pattern in four-pixel blocks. Folds, twill, grime and stitching are applied at final resolution.

The original classic layout uses the wearer's right and left. All faces are opaque, including the glove bands and palms. The assembled views show the shirt over the waistband. Check the flat maps for the belt, outer pockets, palms and soles. The previews omit 3D gear and do not simulate R15 joint deformation.
