"""Renders the gun behind the gun building screen, from gunsmith.luau's scene.json.

    python gunsmith.py <folder> <items folder>

Needs the bpy package. The pictures on the tiles come from icon.py.
"""

import json
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

folder, items = sys.argv[1:3]
scene_file = json.load(open(os.path.join(folder, "scene.json")))
# Blender (forward x, left y, up z) to the game (right x, up y, back z). The
# .blend files are already in studs.
TO_GAME = Matrix(((0, -1, 0, 0), (0, 0, 1, 0), (-1, 0, 0, 0), (0, 0, 0, 1)))
TO_BLENDER = TO_GAME.inverted()


def matrix(n):
    x, y, z, r = n[0], n[1], n[2], n[3:]
    return Matrix(((r[0], r[1], r[2], x), (r[3], r[4], r[5], y), (r[6], r[7], r[8], z), (0, 0, 0, 1)))


bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene


def load(path):
    with bpy.data.libraries.load(path) as (src, dst):
        dst.objects = src.objects
    found = [o for o in dst.objects if o is not None and o.type == "MESH" and not o.name.startswith("Body_")]
    for ob in found:
        scene.collection.objects.link(ob)
    bpy.context.view_layer.update()
    return found


def place(ob, frame):
    ob.matrix_world = TO_BLENDER @ matrix(frame) @ TO_GAME @ ob.matrix_world


magazine = any(p["kind"] == "magazine" for p in scene_file["parts"])
gun = scene_file["gun"]
for ob in load(os.path.join(items, gun + "_v2", gun + ".blend")):
    name = ob.name.split(".")[0]
    own = scene_file["own"].get(name)
    if own is False or (magazine and name == "Magazine"):
        ob.hide_render = True
    elif own:
        place(ob, own)
for part in scene_file["parts"]:
    for ob in load(os.path.join(items, part["id"], part["id"] + ".blend")):
        name = ob.name.split(".")[0]
        if name in part["without"]:
            ob.hide_render = True
        elif name == "SightFront":
            ob.matrix_world = Matrix.Translation((part["stretch"], 0, 0)) @ ob.matrix_world
        place(ob, part["frame"])

seen = TO_BLENDER @ matrix(scene_file["camera"])
camera = bpy.data.objects.new("Camera", bpy.data.cameras.new("Camera"))
camera.data.sensor_fit = "VERTICAL"
camera.data.angle = math.radians(scene_file["field"])
camera.data.clip_start, camera.data.clip_end = 0.01, 50
camera.matrix_world = Matrix.LocRotScale(seen.to_translation(), seen.to_quaternion(), None)
back = seen.to_3x3() @ Vector((0, 0, 1))
up = seen.to_3x3() @ Vector((0, 1, 0))
side = seen.to_3x3() @ Vector((1, 0, 0))
camera.matrix_world = Matrix.Translation(seen.to_translation()) @ Matrix(
    (side.normalized(), up.normalized(), back.normalized())
).transposed().to_4x4()
scene.collection.objects.link(camera)
scene.camera = camera


def light(direction, strength, angle, colour=(1, 1, 1)):
    sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
    sun.data.energy, sun.data.angle, sun.data.color = strength, math.radians(angle), colour
    towards = side.normalized() * direction[0] + up.normalized() * direction[1] + back.normalized() * direction[2]
    sun.rotation_euler = towards.to_track_quat("Z", "Y").to_euler()
    scene.collection.objects.link(sun)


light((-0.6, 1.2, 0.9), 5.5, 20, (1, 0.95, 0.86))
light((1, 0.4, 0.5), 1.6, 40, (1, 0.9, 0.74))
light((0.2, 0.6, -1), 6, 20, (1, 0.88, 0.7))
world = bpy.data.worlds.new("World")
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (0.56, 0.54, 0.5, 1)
world.node_tree.nodes["Background"].inputs[1].default_value = 0.85
scene.world = world
scene.render.engine = "CYCLES"
scene.cycles.samples = 40
scene.cycles.use_denoising = True
scene.render.film_transparent = True
scene.view_settings.view_transform = "AgX" if len(sys.argv) > 3 else "Standard"
scene.render.resolution_x, scene.render.resolution_y = scene_file["width"], scene_file["height"]
scene.render.filepath = os.path.join(folder, "gun.png")
bpy.ops.render.render(write_still=True)
