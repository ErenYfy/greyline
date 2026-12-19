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

Run `python -B art/wear/op_olive/make_op_olive.py` from the repository root with Pillow installed. Substitute the corresponding path for another set. Each folder name seeds the fabric and dirt patterns. Tested with Pillow 13.0.0.

[`_template.py`](_template.py) draws all panels and previews. Its [face coordinates](https://skineditor.org/roblox/templates/roblox-classic-clothing-template) use the wearer's right and left. The pants include a waistband under the shirt. Operator base colors and painted skin come from [Operator.luau](../../src/server/Operator.luau). Drifters wear dark gloves.
