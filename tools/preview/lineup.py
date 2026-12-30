"""Draws soldiers with different guns next to each other, to judge the size of the guns.

    python tools/preview/lineup.py <items folder> <out.json from lineup.luau> <out.png> [width height tall]

`tall` is how many studs the picture shows from top to bottom. Needs the bpy package.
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
width, height, tall = (float(v) for v in (sys.argv[4:7] + ["1920", "800", "7.6"][len(sys.argv[4:7]) :]))
people = json.load(open(plan))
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
known, guns = {}, {}
floor = None
for person in people:
    spot = Matrix.Translation((person["x"], person.get("y", 0), 0)) @ Matrix.Rotation(math.radians(person["turn"] + 180), 4, "Z")
    for block in person["body"]:
        if block["name"] in ("HumanoidRootPart", "Head"):
            continue
        bpy.ops.mesh.primitive_cube_add(size=1)
        ob = bpy.context.object
        ob.data.materials.append(cloth)
        ob.matrix_world = spot @ place(block["cframe"]) @ Matrix.Diagonal((*[v * 0.985 for v in block["size"]], 1))
        if block["name"].endswith("Foot"):
            sole = (ob.matrix_world @ Vector((0, -0.5, 0))).z
            floor = sole if floor is None else min(floor, sole)
    head = next(b for b in person["body"] if b["name"] == "Head")
    face = json.load(open(f"{folder}/head_soldier/pbr.json"))["Head_Face"]
    piece = gear.read(folder, "head_soldier")[0]["Head_Face"]
    add("face", piece, material("face", f"{folder}/head_soldier", face), spot @ place(head["cframe"]))
    for one in person["meshes"]:
        item = one["item"]
        if item not in known:
            known[item] = (*gear.pieces(folder, item), json.load(open(f"{folder}/{item}/pbr.json")), {})
        pieces, rig, files, looks = known[item]
        piece = pieces[one["name"]]
        source = piece.get("source", one["name"])
        clear = rig.get("lens", {}).get("alpha", gear.CLEAR) if source == "Head_Lens" else None
        if source not in looks:
            looks[source] = material(f"{item}-{source}", f"{folder}/{item}", files[source], clear)
        add(one["name"], piece, looks[source], spot @ place(one["cframe"]), one["size"])
    gun = person["gun"]
    id = gun["id"]
    name = f"{id}_v2" if os.path.isdir(f"{folder}/{id}_v2") else id
    if id not in guns:
        files = json.load(open(f"{folder}/{name}/pbr.json"))
        guns[id] = [
            (piece, mesh, material(piece, f"{folder}/{name}", files.get(piece) or files.get(export.OWNER.get(piece, "")) or next(iter(files.values()))))
            for piece, mesh in export.gun_pieces(folder, name).items()
        ]
    for piece, mesh, look in guns[id]:
        add(piece, mesh, look, spot @ place(gun["cframe"]) @ Matrix.Scale(gun["scale"], 4))

bpy.ops.mesh.primitive_plane_add(size=300, location=(0, 0, floor))
ground = bpy.data.materials.new("ground")
ground.use_nodes = True
ground.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.10, 0.11, 0.12, 1)
ground.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.9
bpy.context.object.data.materials.append(ground)
scene.world = bpy.data.worlds.new("sky")
scene.world.use_nodes = True
sky = scene.world.node_tree.nodes["Background"]
sky.inputs[0].default_value, sky.inputs[1].default_value = (0.75, 0.84, 1, 1), 0.55
for spot, energy, size, tint in (
    ((-14, -16, 14), 6500, 7, (1, 0.94, 0.86)),
    ((16, -12, 6), 1800, 8, (0.85, 0.92, 1)),
    ((0, 14, 10), 3000, 10, (0.85, 0.93, 1)),
):
    lamp = bpy.data.objects.new("lamp", bpy.data.lights.new("lamp", "AREA"))
    lamp.data.energy, lamp.data.size, lamp.data.color, lamp.location = energy, size, tint, spot
    lamp.rotation_euler = (-Vector(spot)).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(lamp)
camera = bpy.data.objects.new("camera", bpy.data.cameras.new("camera"))
camera.data.sensor_fit = "VERTICAL"
camera.data.angle_y = math.radians(14)
scene.collection.objects.link(camera)
scene.camera = camera
up = math.radians(5)
away = Vector((0, -math.cos(up), math.sin(up)))
camera.location = Vector((0, 0, floor + 2.9)) + away * (tall / 2 / math.tan(math.radians(7)))
camera.rotation_euler = (-away).to_track_quat("-Z", "Y").to_euler()
render = scene.render
render.engine = "CYCLES"
scene.cycles.samples = int(os.environ.get("SAMPLES", 24))
scene.cycles.use_denoising = True
scene.cycles.max_bounces = 4
render.resolution_x, render.resolution_y = int(width), int(height)
render.image_settings.file_format = "PNG"
scene.view_settings.view_transform = "AgX"
scene.view_settings.exposure = 0.5
render.filepath = os.path.abspath(out)
bpy.ops.render.render(write_still=True)
