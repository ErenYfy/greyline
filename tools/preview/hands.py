"""Draws the moves from hands.luau with the real Blender item, without Studio.

    python hands.py <item.blend> <moves.json> <out.jpg> [width of one picture]

Needs the bpy and numpy packages. All moves go on one sheet, in order. The camera
is at the origin looking down -Z with +Y up, which is Roblox camera space.
"""

import json
import os
import sys
import tempfile

import bpy
import numpy as np
from mathutils import Matrix, Vector

blend, moves, out = sys.argv[1:4]
width = int(sys.argv[4]) if len(sys.argv) > 4 else 480
data = json.load(open(moves))

bpy.ops.wm.read_factory_settings(use_empty=True)
with bpy.data.libraries.load(blend) as (src, dst):
    dst.objects = src.objects
scene = bpy.context.scene
# Weapons have +X to the tip, which becomes -Z. Loose items stand upright, turned around.
to_game = (
    Matrix(((0, -1, 0, 0), (0, 0, 1, 0), (-1, 0, 0, 0), (0, 0, 0, 1)))
    if data["tip"]
    else Matrix(((-1, 0, 0, 0), (0, 0, 1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
)
item = {}
for ob in dst.objects:
    if ob is None or ob.type != "MESH":
        continue
    scene.collection.objects.link(ob)
    item[ob.name] = ob
bpy.context.view_layer.update()
middles = {}
for name, ob in item.items():
    world = ob.matrix_world.copy()
    ob.parent = None
    ob.data = ob.data.copy()
    ob.data.transform(to_game @ world)
    ob.matrix_world = Matrix()
    low = [min(v.co[i] for v in ob.data.vertices) for i in range(3)]
    high = [max(v.co[i] for v in ob.data.vertices) for i in range(3)]
    middles[name] = (Vector(low) + Vector(high)) / 2
    print(name, [round(x, 3) for x in low], [round(x, 3) for x in high])


def matrix(c):
    return Matrix(((c[3], c[4], c[5], c[0]), (c[6], c[7], c[8], c[1]), (c[9], c[10], c[11], c[2]), (0, 0, 0, 1)))


sleeve = bpy.data.materials.new("sleeve")
sleeve.use_nodes = True
sleeve.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.10, 0.115, 0.07, 1)
sleeve.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.95
arms = []
for i in range(4):
    bpy.ops.mesh.primitive_cube_add(size=1)
    arms.append(bpy.context.active_object)
    arms[-1].data.materials.append(sleeve)
scene.world = bpy.data.worlds.new("w")
scene.world.use_nodes = True
scene.world.node_tree.nodes["Background"].inputs[0].default_value = (0.35, 0.5, 0.75, 1)
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
sun.data.energy = 3.5
sun.rotation_euler = Vector((0.5, -1, -0.6)).to_track_quat("-Z", "Y").to_euler()
scene.collection.objects.link(sun)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
cam.data.sensor_fit = "VERTICAL"
cam.data.clip_start = 0.05
cam.data.angle_y = 70 * 3.14159265 / 180
scene.collection.objects.link(cam)
scene.camera = cam
scene.render.engine = "CYCLES"
scene.cycles.samples = 12
scene.cycles.use_denoising = True
scene.cycles.max_bounces = 2
scene.render.resolution_x = width
scene.render.resolution_y = width * 9 // 16
scene.render.use_persistent_data = True
scene.render.image_settings.file_format = "PNG"
scene.view_settings.view_transform = "Standard"

pictures = []
folder = tempfile.mkdtemp()
for frame in data["frames"]:
    for name, ob in item.items():
        ob.matrix_world = matrix(frame["item"])
        ob.hide_render = False
        # An empty table is written as a list.
        off = dict(frame["loose"] or {}).get(name)
        if off is not None:
            ob.hide_render = off is False
            if off:
                ob.matrix_world = matrix(off) @ Matrix.Translation(-middles[name])
    for i, ob in enumerate(arms):
        ob.hide_render = i >= len(frame["blocks"])
        if not ob.hide_render:
            piece = frame["blocks"][i]
            ob.matrix_world = matrix(piece["cframe"]) @ Matrix.Diagonal((*piece["size"], 1))
    scene.render.filepath = os.path.join(folder, frame["name"] + ".png")
    bpy.ops.render.render(write_still=True)
    image = bpy.data.images.load(scene.render.filepath)
    w, h = image.size
    pictures.append(np.array(image.pixels[:], dtype=np.float32).reshape(h, w, 4))

columns = 4
while len(pictures) % columns:
    pictures.append(np.zeros_like(pictures[0]))
rows = [np.concatenate(pictures[i : i + columns], axis=1) for i in range(0, len(pictures), columns)]
sheet = np.concatenate(rows[::-1], axis=0)
image = bpy.data.images.new("sheet", sheet.shape[1], sheet.shape[0])
image.pixels = sheet.ravel()
image.file_format = "JPEG"
image.filepath_raw = out
image.save()
print("order:", ", ".join(f["name"] for f in data["frames"]))
