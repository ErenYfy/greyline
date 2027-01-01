"""Puts guns together out of their parts, for the pictures of the previews.

    python tools/preview/compose.py <claude-items> <folder with plans> <ids.txt ...>

Every plan is a .json that built.luau wrote; next to it comes a .blend with the
whole gun. The lists say which .blend an id is: "id folder/file.blend ...". Needs
the bpy package. The picture itself is made with icon.py or a tool like it.
"""

import glob
import json
import os
import sys

import bpy
from mathutils import Matrix

items, folder = sys.argv[1:3]
blends = {}
for path in reversed(sys.argv[3:]):
    for line in open(path):
        words = line.split()
        if len(words) > 1 and words[1].endswith(".blend"):
            blends[words[0]] = words[1]
# Blender (forward x, left y, up z) to the game (right x, up y, back z). The
# .blend files are already in studs.
TO_GAME = Matrix(((0, -1, 0, 0), (0, 0, 1, 0), (-1, 0, 0, 0), (0, 0, 0, 1)))
TO_BLENDER = TO_GAME.inverted()


def matrix(n):
    r = n[3:]
    return Matrix(((r[0], r[1], r[2], n[0]), (r[3], r[4], r[5], n[1]), (r[6], r[7], r[8], n[2]), (0, 0, 0, 1)))


def load(id):
    path = blends[id] if os.path.isabs(blends[id]) else os.path.join(items, blends[id])
    with bpy.data.libraries.load(path) as (src, dst):
        dst.objects = src.objects
    found = [o for o in dst.objects if o is not None and o.type == "MESH" and not o.name.startswith("Body_")]
    for ob in found:
        bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.update()
    return found


def place(ob, frame):
    ob.matrix_world = TO_BLENDER @ matrix(frame) @ TO_GAME @ ob.matrix_world


def compose(plan):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for ob in load(plan["gun"]):
        own = plan["own"].get(ob.name.split(".")[0])
        if own is False:
            bpy.data.objects.remove(ob)
        elif own:
            place(ob, own)
    for part in plan["parts"]:
        for ob in load(part["id"]):
            name = ob.name.split(".")[0]
            if name in part["without"]:
                bpy.data.objects.remove(ob)
                continue
            if name == "SightFront":
                ob.matrix_world = Matrix.Translation((part["stretch"], 0, 0)) @ ob.matrix_world
            place(ob, part["frame"])


for path in sorted(glob.glob(f"{folder}/*.json")):
    out = path[:-5] + ".blend"
    if os.path.exists(out) or os.path.exists(path[:-5] + ".png"):
        continue
    compose(json.load(open(path)))
    bpy.ops.file.make_paths_absolute()
    bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(out))
    print("composed", out)
