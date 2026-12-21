"""Run in Blender 5.3 with --factory-startup."""
from pathlib import Path
from shutil import copyfile
from math import radians
import json, sys
import bpy
import numpy as np
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

root = Path(__file__).resolve().parent
item = root.name
base = root.with_name("hp_lynx_visor")
host = root.with_name("helmet_kordava_lynx_od")
if not (host / f"{host.name}.fbx").exists():
    host = root.with_name("helmet_kordava_lynx")
fbx = root / f"{item}.fbx"
copyfile(base / f"{base.name}.fbx", fbx)
copyfile(base / "rig.json", root / "rig.json")

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.fbx(filepath=str(fbx), global_scale=28, use_custom_normals=True)
groups = ["Armour", "Seal", "Glass", "Hardware"]
obs = [bpy.data.objects["Head_" + g] for g in groups]
assert sum(len(o.data.polygons) for o in obs) == 8786
# The preview loop sets world transforms directly, so bake import axes in memory.
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
pivot = Vector((0, -.045, .441))
angle, draft = 70, False

# Share the approved studio and procedural pixel recipe. Skip the UV packing,
# geometry construction and export. Preserve the atlas band order and RNG seed.
builder = base / f"build_{base.name}.py"
src = builder.read_text(encoding="utf-8")
studio = src[src.index("def rotation("):src.index("if 'test' in sys.argv:mount()")]
studio = studio.replace("('down',(.61,-1,.39)),", "")
atlas = src[src.index("def atlas():"):src.index("def export():")]
atlas = atlas[:atlas.index("        o.select_set(True)")] + atlas[atlas.index("        col,r,k=palette[g]"):]
exec(compile(studio + atlas, str(builder), "exec"))
palette["Armour"] = ("4e5a3c", *palette["Armour"][1:])
atlas()
for key in ("Normal", "Roughness", "Metalness"):
    original = base / "textures_pbr" / f"{base.name}_{key}.png"
    baked = root / "textures_pbr" / f"{item}_{key}.png"
    assert baked.read_bytes() == original.read_bytes(), key
previews()
