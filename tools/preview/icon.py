"""Makes the inventory picture of an item: cut out, on nothing.

    python icon.py <item.blend> <out.png> [side|front|back|three|x,y,z] [longest side in pixels]

Needs the bpy package. `side` is for guns and magazines (muzzle to the right),
`front` for things that are worn, `back` for backpacks, `three` for the rest;
three numbers are any other place of the camera, seen from the item.
"""

import math
import sys

import bpy
from mathutils import Vector

blend, out = sys.argv[1:3]
view = sys.argv[3] if len(sys.argv) > 3 else "three"
longest = int(sys.argv[4]) if len(sys.argv) > 4 else 512
# Where the camera stands, seen from the item (guns point along +X, worn things face -Y).
FROM = {"side": (0, -1, 0.0001), "front": (0.35, -1, 0.12), "back": (-0.4, 1, 0.12), "three": (0.5, -1, 0.6)}

bpy.ops.wm.read_factory_settings(use_empty=True)
with bpy.data.libraries.load(blend) as (src, dst):
    dst.objects = src.objects
scene = bpy.context.scene
corners = []
for ob in dst.objects:
    if ob is not None and ob.type == "MESH" and not ob.name.startswith("Body_"):
        scene.collection.objects.link(ob)
bpy.context.view_layer.update()
for ob in scene.collection.objects:
    corners += [ob.matrix_world @ v.co for v in ob.data.vertices]

back = Vector(FROM.get(view) or [float(v) for v in view.split(",")]).normalized()
turn = back.to_track_quat("Z", "Y")
right, up = turn @ Vector((1, 0, 0)), turn @ Vector((0, 1, 0))
xs, ys, zs = ([c.dot(axis) for c in corners] for axis in (right, up, back))
w, h = max(xs) - min(xs), max(ys) - min(ys)
size = max(w, h)

camera = bpy.data.objects.new("Camera", bpy.data.cameras.new("Camera"))
camera.data.type = "ORTHO"
camera.data.ortho_scale = size * 1.04
camera.data.clip_end = size * 10
camera.data.clip_start = size * 0.001
camera.location = right * (max(xs) + min(xs)) / 2 + up * (max(ys) + min(ys)) / 2 + back * (max(zs) + size)
camera.rotation_euler = turn.to_euler()
scene.collection.objects.link(camera)
scene.camera = camera


def light(direction, strength, angle):
    sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
    sun.data.energy = strength
    sun.data.angle = math.radians(angle)
    towards = right * direction[0] + up * direction[1] + back * direction[2]
    sun.rotation_euler = towards.to_track_quat("Z", "Y").to_euler()
    scene.collection.objects.link(sun)


light((-0.5, 1, 0.8), 4.5, 12)
light((1, 0.2, 0.6), 1.8, 30)
world = bpy.data.worlds.new("World")
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (0.75, 0.8, 0.85, 1)
world.node_tree.nodes["Background"].inputs[1].default_value = 0.9
scene.world = world

scene.render.engine = "CYCLES"
scene.cycles.samples = 24
scene.cycles.use_denoising = True
scene.render.film_transparent = True
scene.view_settings.view_transform = "Standard"
scene.render.resolution_x = max(8, round(longest * (w / size)))
scene.render.resolution_y = max(8, round(longest * (h / size)))
scene.render.image_settings.file_format = "PNG"
scene.render.image_settings.color_mode = "RGBA"
scene.render.filepath = out
bpy.ops.render.render(write_still=True)
