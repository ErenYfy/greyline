"""Draws the soldier of the menus, dressed and with their gun, on nothing, for draft pictures.

    python tools/preview/figure.py <items folder> <figure.json from figure.luau> <out.png> [height] [turn] [up]

`turn` and `up` are where the camera stands, in degrees. Needs the bpy package.
"""

import json
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [os.path.join(HERE, "../wear"), os.path.join(HERE, "../upload")]
import export  # noqa: E402
import gear  # noqa: E402

folder, plan, out = sys.argv[1:4]
height, turn, up = (float(v) for v in (sys.argv[4:7] + ["1000", "0", "3"][len(sys.argv[4:7]) :]))
data = json.load(open(plan))
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
STAND = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))  # +Y up becomes +Z up


def place(c):
    return STAND @ Matrix(((*c[3:6], c[0]), (*c[6:9], c[1]), (*c[9:12], c[2]), (0, 0, 0, 1)))


def material(name, home, files, alpha=None, skin=None):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nodes, links = m.node_tree.nodes, m.node_tree.links
    shader = nodes["Principled BSDF"]
    for key, target in (("BaseColor", "Base Color"), ("Roughness", "Roughness"), ("Metalness", "Metallic"), ("Normal", None)):
        if key not in files:
            continue
        node = nodes.new("ShaderNodeTexImage")
        node.image = bpy.data.images.load(f"{home}/{files[key]}", check_existing=True)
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


def add(name, piece, look, at, size=None):
    points = piece["tri"].reshape(-1, 3)
    if size:
        low, high = points.min(0), points.max(0)
        points = (points - (low + high) / 2) * (np.array(size) / np.maximum(high - low, 1e-6))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(points, [], np.arange(len(points)).reshape(-1, 3))
    mesh.uv_layers.new().data.foreach_set("uv", piece["uv"].astype("f4").ravel())
    mesh.normals_split_custom_set(piece["normal"].reshape(-1, 3))
    mesh.materials.append(look)
    ob = bpy.data.objects.new(name, mesh)
    ob.matrix_world = at
    scene.collection.objects.link(ob)


cloth = bpy.data.materials.new("cloth")
cloth.use_nodes = True
cloth.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.10, 0.11, 0.07, 1)
for block in data["body"]:
    bpy.ops.mesh.primitive_cube_add(size=1)
    ob = bpy.context.object
    ob.scale = [v * 0.985 for v in block["size"]]
    bpy.ops.object.transform_apply(scale=True)
    ob.data.materials.append(cloth)
    ob.matrix_world = place(block["cframe"])
    if block["name"] == "Head":
        ob.scale = (0.8, 0.8, 0.8)

head = next(b for b in data["body"] if b["name"] == "Head")
if os.path.isdir(f"{folder}/head_soldier"):
    face = json.load(open(f"{folder}/head_soldier/pbr.json"))["Head_Face"]
    piece = gear.read(folder, "head_soldier")[0]["Head_Face"]
    add("face", piece, material("face", f"{folder}/head_soldier", face), place(head["cframe"]))

known = {}
for one in data["meshes"]:
    item = one["item"]
    if item not in known:
        known[item] = (*gear.pieces(folder, item), json.load(open(f"{folder}/{item}/pbr.json")), {})
    pieces, rig, files, looks = known[item]
    piece = pieces[one["name"]]
    source = piece.get("source", one["name"])
    clear = rig.get("lens", {}).get("alpha", gear.CLEAR) if source == "Head_Lens" else None
    if source not in looks:
        looks[source] = material(f"{item}-{source}", f"{folder}/{item}", files[source], clear)
    add(one["name"], piece, looks[source], place(one["cframe"]), one["size"])

gun = data.get("gun")
if gun:
    id = gun["id"]
    name = f"{id}_v2" if os.path.isdir(f"{folder}/{id}_v2") else id
    files = json.load(open(f"{folder}/{name}/pbr.json"))
    for piece, mesh in export.gun_pieces(folder, name).items():
        look = files.get(piece) or files.get(export.OWNER.get(piece, "")) or next(iter(files.values()))
        add(piece, mesh, material(piece, f"{folder}/{name}", look), place(gun["cframe"]) @ Matrix.Scale(gun["scale"], 4))

scene.world = bpy.data.worlds.new("sky")
scene.world.use_nodes = True
sky = scene.world.node_tree.nodes["Background"]
sky.inputs[0].default_value, sky.inputs[1].default_value = (0.8, 0.88, 1, 1), 0.32
# The lamp on the ceiling of the tunnel, a little before the soldier, and what the walls give back.
for spot, energy, size, tint in (
    ((-3, -7, 7), 620, 2.5, (1, 0.93, 0.84)),
    ((6, -6, 2), 160, 4, (0.85, 0.92, 1)),
    ((4, 7, 5), 420, 3, (0.85, 0.93, 1)),
    ((-6, 5, 4), 260, 3, (1, 0.9, 0.78)),
):
    lamp = bpy.data.objects.new("lamp", bpy.data.lights.new("lamp", "AREA"))
    lamp.data.energy, lamp.data.size, lamp.data.color, lamp.location = energy, size, tint, spot
    lamp.rotation_euler = (-Vector(spot)).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(lamp)

low = min((place(b["cframe"]) @ Vector((0, -b["size"][1] / 2, 0))).z for b in data["body"])
camera = bpy.data.objects.new("camera", bpy.data.cameras.new("camera"))
camera.data.sensor_fit = "VERTICAL"
camera.data.angle_y = math.radians(24)
scene.collection.objects.link(camera)
scene.camera = camera
TALL = 6.6
a, b = math.radians(turn), math.radians(up)
away = Vector((math.sin(a) * math.cos(b), -math.cos(a) * math.cos(b), math.sin(b)))
camera.location = Vector((0, 0, low + 2.95)) + away * (TALL / 2 / math.tan(math.radians(12)))
camera.rotation_euler = (-away).to_track_quat("-Z", "Y").to_euler()
render = scene.render
render.engine = "CYCLES"
scene.cycles.samples = int(os.environ.get("SAMPLES", 48))
scene.cycles.use_denoising = True
scene.cycles.max_bounces = 3
scene.cycles.transparent_max_bounces = 8
render.film_transparent = True
render.resolution_y, render.resolution_x = int(height), int(height * 0.8)
render.image_settings.file_format = "PNG"
render.image_settings.color_mode = "RGBA"
scene.view_settings.view_transform = "Standard"
render.filepath = os.path.abspath(out)
bpy.ops.render.render(write_still=True)
