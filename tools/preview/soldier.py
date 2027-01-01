"""Draws dressed soldiers from soldier.luau with the real models and textures.

    python tools/preview/soldier.py <items folder> <outfits out.json> <out folder> [front,side,back,...] [height]

Needs the bpy package. Meshes are cut, placed and stretched the way the game
does it, so what is wrong here is wrong in the game too. Set PART=2/4 to draw
only the second quarter, to spread the work over processes.
"""

import json
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "wear"))
import gear  # noqa: E402

folder, plan, out = sys.argv[1:4]
VIEWS = {  # turn around the soldier, height of the camera, middle of the picture, studs shown
    "front": (0, 6, -0.75, 6.6), "side": (90, 6, -0.75, 6.6), "back": (180, 6, -0.75, 6.6),
    "angle": (32, 14, -0.75, 6.6), "behind": (212, 14, -0.75, 6.6),
    "chest": (28, 10, 0.1, 3.9), "shoulder": (30, 38, 0.3, 3.9), "chestside": (90, 5, 0.1, 3.9),
    "chestback": (205, 14, 0.1, 3.9), "chestfront": (0, 5, 0.1, 3.9), "top": (0, 80, 0.1, 3.9),
    "head": (32, 8, 1.45, 2.5), "headside": (90, 4, 1.45, 2.5), "headfront": (0, 3, 1.45, 2.5),
    "headback": (212, 12, 1.45, 2.5), "headleft": (-60, 8, 1.45, 2.5),
}
views = (sys.argv[4] if len(sys.argv) > 4 else "angle,back").split(",")
height = int(sys.argv[5]) if len(sys.argv) > 5 else 700
data = json.load(open(plan))
part, parts = map(int, os.environ.get("PART", "1/1").split("/"))

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
# Game space to Blender's: +Y up becomes +Z up.
stand = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))


def colour(name, rgb, rough=0.85):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    shader = m.node_tree.nodes["Principled BSDF"]
    shader.inputs["Base Color"].default_value = (*rgb, 1)
    shader.inputs["Roughness"].default_value = rough
    return m


def textured(item, files, alpha):
    m = bpy.data.materials.new(item)
    m.use_nodes = True
    nodes, links = m.node_tree.nodes, m.node_tree.links
    shader = nodes["Principled BSDF"]
    for key, target in (("BaseColor", "Base Color"), ("Roughness", "Roughness"), ("Metalness", "Metallic"), ("Normal", None)):
        if key not in files:  # heads are only painted
            continue
        node = nodes.new("ShaderNodeTexImage")
        node.image = bpy.data.images.load(f"{folder}/{item}/{files[key]}", check_existing=True)
        if key != "BaseColor":
            node.image.colorspace_settings.name = "Non-Color"
        if target:
            links.new(node.outputs["Color"], shader.inputs[target])
        else:
            bump = nodes.new("ShaderNodeNormalMap")
            links.new(node.outputs["Color"], bump.inputs["Color"])
            links.new(bump.outputs["Normal"], shader.inputs["Normal"])
    if alpha is not None:
        shader.inputs["Alpha"].default_value = alpha
    return m


items = {}


def load(item):
    if item not in items:
        pieces, rig = gear.pieces(folder, item)
        files = json.load(open(f"{folder}/{item}/pbr.json"))
        made, materials = {}, {}
        for name, piece in pieces.items():
            source = piece.get("source", name)
            alpha = rig.get("lens", {}).get("alpha", gear.CLEAR) if source == "Head_Lens" else None
            key = (files[source]["BaseColor"], alpha)
            if key not in materials:
                materials[key] = textured(item, files[source], alpha)
            points = piece["tri"].reshape(-1, 3)
            low, high = points.min(0), points.max(0)
            mesh = bpy.data.meshes.new(name)
            mesh.from_pydata(points - (low + high) / 2, [], np.arange(len(points)).reshape(-1, 3))
            mesh.uv_layers.new().data.foreach_set("uv", piece["uv"].astype("f4").ravel())
            mesh.normals_split_custom_set(piece["normal"].reshape(-1, 3))
            mesh.materials.append(materials[key])
            made[name] = (mesh, high - low)
        items[item] = made
    return items[item]


body = []
skin, cloth = colour("skin", (0.58, 0.37, 0.25)), colour("cloth", (0.12, 0.13, 0.08))
for block in data["body"]:
    bpy.ops.mesh.primitive_cube_add(size=1)
    ob = bpy.context.object
    ob.scale = block["size"]
    bpy.ops.object.transform_apply(scale=True)
    ob.data.materials.append(skin if block["name"] == "Head" else cloth)
    if block["name"] == "Head":
        round_ = ob.modifiers.new("round", "BEVEL")
        round_.width, round_.segments = 0.257, 8
        bpy.ops.object.shade_smooth()
    ob.matrix_world = stand @ Matrix.Translation(block["centre"])
    ob["part"] = block["name"]
    body.append(ob)

bpy.ops.mesh.primitive_plane_add(size=400, location=(0, 0, -3.2))
bpy.context.object.data.materials.append(colour("ground", (0.23, 0.26, 0.30), 0.9))
scene.world = bpy.data.worlds.new("sky")
scene.world.use_nodes = True
sky = scene.world.node_tree.nodes["Background"]
sky.inputs[0].default_value, sky.inputs[1].default_value = (0.85, 0.9, 1, 1), 0.7
for place, energy, size in (((-7, -10, 8), 1500, 5), ((9, -6, 4), 600, 4), ((3, 11, 7), 1300, 5), ((-9, 7, 4), 500, 4)):
    lamp = bpy.data.objects.new("lamp", bpy.data.lights.new("lamp", "AREA"))
    lamp.data.energy, lamp.data.size, lamp.location = energy, size, place
    lamp.rotation_euler = (-Vector(place)).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(lamp)
camera = bpy.data.objects.new("camera", bpy.data.cameras.new("camera"))
camera.data.sensor_fit = "VERTICAL"
camera.data.angle_y = math.radians(20)
scene.collection.objects.link(camera)
scene.camera = camera
render = scene.render
render.engine = "CYCLES"
scene.cycles.samples = int(os.environ.get("SAMPLES", 8))
scene.cycles.use_denoising = True
scene.cycles.max_bounces = 3
scene.cycles.transparent_max_bounces = 8
render.use_persistent_data = True
render.resolution_y, render.resolution_x = height, height * 4 // 5
render.image_settings.file_format = "JPEG"
scene.view_settings.view_transform = "Standard"
if parts > 1:
    render.threads_mode, render.threads = "FIXED", 1

os.makedirs(out, exist_ok=True)
for outfit in data["outfits"][part - 1 :: parts]:
    shown = []
    faced = any(placed["name"] == "Head_Face" for placed in outfit["meshes"])
    for ob in body:  # a painted head lies exactly over the plain one
        ob.hide_render = ob["part"] == "Head" and faced

    for placed in outfit["meshes"]:
        mesh, size = load(placed["item"])[placed["name"]]
        ob = bpy.data.objects.new(placed["name"], mesh)
        c = placed["cframe"]
        at = Matrix(((*c[3:6], c[0]), (*c[6:9], c[1]), (*c[9:12], c[2]), (0, 0, 0, 1)))
        stretch = [new / max(old, 1e-6) for new, old in zip(placed["size"], size)]
        ob.matrix_world = stand @ at @ Matrix.Diagonal((*stretch, 1))
        scene.collection.objects.link(ob)
        shown.append(ob)
    for view in views:
        turn, lift, middle, tall = VIEWS[view]
        turn, lift = math.radians(turn + 180), math.radians(lift)
        away = Vector((math.sin(turn) * math.cos(lift), -math.cos(turn) * math.cos(lift), math.sin(lift)))
        camera.location = Vector((0, 0, middle)) + away * (tall / 2 / math.tan(math.radians(10)))
        camera.rotation_euler = (-away).to_track_quat("-Z", "Y").to_euler()
        render.filepath = os.path.join(out, f"{outfit['name']}-{view}.jpg")
        bpy.ops.render.render(write_still=True)
    for ob in shown:
        bpy.data.objects.remove(ob)
