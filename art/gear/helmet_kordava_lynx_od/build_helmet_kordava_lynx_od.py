"""Run with Blender 5.3 --factory-startup. Use the approved UV atlas directly."""
import json
import sys
from pathlib import Path
from shutil import copyfile

import bpy
import numpy as np
from mathutils import Vector

sys.dont_write_bytecode = True
root = Path(__file__).resolve().parent
sys.path.insert(0, str(root.parent))
from gearkit import png

base = root.with_name("helmet_kordava_lynx")
fbx = root / f"{root.name}.fbx"
copyfile(base / f"{base.name}.fbx", fbx)
copyfile(base / "rig.json", root / "rig.json")
pbr = (base / "pbr.json").read_text().replace(base.name, root.name)
(root / "pbr.json").write_text(pbr)
maps = json.loads(pbr)["Head_Shell"]
(root / "textures_pbr").mkdir(exist_ok=True)

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.wm.fbx_import(filepath=str(fbx), global_scale=28.0)
obs = list(bpy.context.scene.objects)
assert set(json.loads(pbr)) == {o.name for o in obs}
mat = bpy.data.materials.new(root.name)
mat.use_nodes = True
tree = mat.node_tree
bs = tree.nodes.get("Principled BSDF")
for channel, path in maps.items():
    src = base / path.replace(root.name, base.name)
    if channel == "BaseColor":
        img = bpy.data.images.load(str(src))
        img.colorspace_settings.name = "Non-Color"
        pixels = np.empty(1024 * 1024 * 4, np.float32)
        img.pixels.foreach_get(pixels)
        rgb = np.rint(pixels.reshape(1024, 1024, 4)[:, :, :3] * 255).astype(int)
        # The base finish adds equal grain to each channel. Only shell paint
        # has these channel differences, including in the UV padding.
        paint = ((rgb - rgb[:, :, :1]) == [0, 2, 6]).all(axis=2)
        assert paint.sum() > 100000
        rgb[paint] += np.array([78, 90, 60]) - [38, 40, 44]
        png(root / path, rgb.astype(np.uint8))
    else:
        copyfile(src, root / path)
    tex = tree.nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(str(root / path))
    if channel != "BaseColor":
        tex.image.colorspace_settings.name = "Non-Color"
    pin = tex.outputs[0]
    if channel == "Normal":
        normal = tree.nodes.new("ShaderNodeNormalMap")
        tree.links.new(pin, normal.inputs["Color"])
        pin = normal.outputs[0]
    key = {"BaseColor": "Base Color", "Metalness": "Metallic"}.get(channel, channel)
    tree.links.new(pin, bs.inputs[key])
for obj in obs:
    obj.data.materials.clear()
    obj.data.materials.append(mat)

# Reuse only the mannequin, studio and preview invocation from the base.
builder = base / f"build_{base.name}.py"
source = builder.read_text(encoding="utf-8")
exec(compile(source[source.index("def mannequin():"):], str(builder), "exec"))
