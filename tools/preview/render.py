"""Draws the poses from poses.luau with the real Blender gun, without Studio.

    python render.py <gun.blend> <poses.json> <out folder> [names,comma,separated] [width] [uniform.blend]

Needs the bpy package. The camera is at the origin looking down -Z with +Y up,
which is Roblox camera space, so nothing has to be converted but the gun.
"""

import json
import os
import sys

import bpy
from mathutils import Matrix, Vector

blend, poses, out = sys.argv[1:4]
only = set(sys.argv[4].split(",")) if len(sys.argv) > 4 and sys.argv[4] else None
width = int(sys.argv[5]) if len(sys.argv) > 5 else 640
cloth = sys.argv[6] if len(sys.argv) > 6 else None

bpy.ops.wm.read_factory_settings(use_empty=True)
with bpy.data.libraries.load(blend) as (src, dst):
    dst.objects = src.objects
scene = bpy.context.scene
gun = {}
data = json.load(open(poses))
for ob in dst.objects:
    if ob is None or ob.type != "MESH":
        continue
    scene.collection.objects.link(ob)
    gun[ob.name] = ob
bpy.context.view_layer.update()
# Some .blend files are in metres and some already in studs: go by the length.
front = max((ob.matrix_world @ Vector(c)).x for ob in gun.values() for c in ob.bound_box)
s = data["front"] / front
to_game = Matrix(((0, -s, 0, 0), (0, 0, s, 0), (-s, 0, 0, 0), (0, 0, 0, 1)))
for ob in gun.values():
    world = ob.matrix_world.copy()
    ob.parent = None
    ob.data = ob.data.copy()
    ob.data.transform(to_game @ world)
    ob.matrix_world = Matrix()
print("meshes", sorted(gun))


def matrix(c):
    return Matrix(((c[3], c[4], c[5], c[0]), (c[6], c[7], c[8], c[1]), (c[9], c[10], c[11], c[2]), (0, 0, 0, 1)))


def material(name, colour, rough):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*colour, 1)
    b.inputs["Roughness"].default_value = rough
    return m


sleeve = material("sleeve", (0.10, 0.115, 0.07), 0.95)
arms = []
for i in range(4):
    bpy.ops.mesh.primitive_cube_add(size=1)
    ob = bpy.context.active_object
    ob.data.materials.append(sleeve)
    arms.append(ob)

# The uniform's own arm meshes, each in a box of one stud: a size is a scale.
sleeves = {}
if cloth:
    with bpy.data.libraries.load(cloth) as (src, dst):
        dst.objects = src.objects
    names = {piece["name"] for frame in data["frames"] for piece in frame["sleeves"]}
    for ob in dst.objects:
        name = ob.name.split(".")[0] if ob else None
        if name not in names:
            continue
        scene.collection.objects.link(ob)
        bpy.context.view_layer.update()
        ob.data = ob.data.copy()
        ob.data.transform(
            Matrix(((-1, 0, 0, 0), (0, 0, 1, 0), (0, 1, 0, 0), (0, 0, 0, 1))) @ ob.matrix_world
        )
        corners = [v.co for v in ob.data.vertices]
        low = Vector([min(c[i] for c in corners) for i in range(3)])
        high = Vector([max(c[i] for c in corners) for i in range(3)])
        ob.data.transform(
            Matrix.Diagonal((*(1 / v for v in high - low), 1))
            @ Matrix.Translation(-(low + high) / 2)
        )
        ob.parent = None
        sleeves[name] = ob
    print("sleeves", sorted(sleeves))

bpy.ops.mesh.primitive_plane_add(size=2000)
ground = bpy.context.active_object
ground.matrix_world = Matrix.Translation((0, -4.6, 0)) @ Matrix.Rotation(-1.5708, 4, "X")
ground.data.materials.append(material("ground", (0.16, 0.13, 0.09), 1))
world = bpy.data.worlds.new("w")
scene.world = world
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (0.35, 0.5, 0.75, 1)
world.node_tree.nodes["Background"].inputs[1].default_value = 0.9
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
sun.data.energy = 3.5
sun.data.angle = 0.02
sun.rotation_euler = Vector((0.5, -1, -0.6)).to_track_quat("-Z", "Y").to_euler()
scene.collection.objects.link(sun)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
cam.data.sensor_fit = "VERTICAL"
cam.data.clip_start = 0.05
cam.data.clip_end = 3000
scene.collection.objects.link(cam)
scene.camera = cam
scene.render.engine = "CYCLES"
scene.cycles.samples = 20
scene.cycles.use_denoising = True
scene.cycles.max_bounces = 3
scene.render.resolution_x = width
scene.render.resolution_y = width * 9 // 16
scene.render.use_persistent_data = True
scene.render.image_settings.file_format = "JPEG"
scene.view_settings.view_transform = "Standard"

os.makedirs(out, exist_ok=True)
pivot = Matrix.Translation(Vector(data["magazinePivot"]))
for frame in data["frames"]:
    if only and frame["name"] not in only:
        continue
    base = matrix(frame["gun"])
    for name, ob in gun.items():
        moved = frame["parts"].get(name)
        ob.matrix_world = base @ matrix(moved) if moved else base
        if name == "Magazine":
            ob.hide_render = "magazine" not in frame
            if not ob.hide_render:
                ob.matrix_world = matrix(frame["magazine"]) @ pivot.inverted()
    for ob, piece in zip(arms, frame["blocks"]):
        ob.matrix_world = matrix(piece["cframe"]) @ Matrix.Diagonal((*piece["size"], 1))
        ob.hide_render = cloth is not None
    for piece in frame["sleeves"] if cloth else []:
        sleeves[piece["name"]].matrix_world = matrix(piece["cframe"]) @ Matrix.Diagonal(
            (*piece["size"], 1)
        )
    cam.data.angle_y = frame["fov"] * 3.14159265 / 180
    scene.render.filepath = os.path.join(out, frame["name"] + ".jpg")
    bpy.ops.render.render(write_still=True)
