"""Makes the four traders' portraits from the game's own blocky soldier, clothes and hats.

    python faces.py <claude-items folder> <out folder> [size] [trader]

Needs the bpy package.
"""

import math
import os
import sys

import bpy
import bmesh  # only there once bpy is
from mathutils import Vector

art, out = sys.argv[1:3]
size = int(sys.argv[3]) if len(sys.argv) > 3 else 512
only = sys.argv[4] if len(sys.argv) > 4 else None

HEAD = Vector((0, 0, 4.62))
DARK = (0.02, 0.018, 0.016)
TRADERS = {
    "quartermaster": {
        "clothes": "uniform_field_wood",
        "wears": ["hat_beret"],
        "skin": (0.78, 0.55, 0.42),
        "hair": (0.33, 0.31, 0.29),
        "brow": 9,
        "moustache": True,
        "back": (0.055, 0.065, 0.045),
    },
    "ilse": {
        "clothes": "uniform_combat_tan",
        "pale": True,
        "wears": ["eyes_ostrin_roamer"],
        "skin": (0.86, 0.66, 0.54),
        "hair": (0.42, 0.2, 0.09),
        "brow": -4,
        "bun": True,
        "back": (0.04, 0.062, 0.068),
    },
    "tinker": {
        "clothes": "uniform_drifter_work",
        "wears": ["hat_watchcap"],
        "skin": (0.3, 0.165, 0.1),
        "hair": (0.03, 0.025, 0.02),
        "brow": -5,
        "beard": True,
        "back": (0.075, 0.05, 0.03),
    },
    "broker": {
        "clothes": "uniform_combat_black",
        "wears": ["eyes_ostrin_navigator"],
        "shades": True,
        "skin": (0.72, 0.5, 0.36),
        "hair": (0.045, 0.035, 0.03),
        "slick": True,
        "brow": -3,
        "smirk": True,
        "back": (0.05, 0.04, 0.058),
    },
}


def material(name, colour, rough=0.75):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    shader = m.node_tree.nodes["Principled BSDF"]
    shader.inputs["Base Color"].default_value = (*colour, 1)
    shader.inputs["Roughness"].default_value = rough
    return m


def bring(name, at):
    with bpy.data.libraries.load(f"{art}/{name}/{name}.blend") as (src, dst):
        dst.objects = src.objects
    for ob in dst.objects:
        if ob is not None and ob.type == "MESH" and not ob.name.startswith("Body_"):
            bpy.context.scene.collection.objects.link(ob)
            ob.location += at
            yield ob


def block(name, where, dims, mat, round_by, turn=0):
    bpy.ops.mesh.primitive_cube_add(size=1, location=where)
    ob = bpy.context.object
    ob.name = name
    ob.scale = dims
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    ob.rotation_euler[1] = math.radians(turn)
    bevel = ob.modifiers.new("round", "BEVEL")
    bevel.width = round_by
    bevel.segments = 8
    bpy.ops.object.shade_smooth()
    ob.data.materials.append(mat)
    return ob


def oval(where, dims, mat, turn=0):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.5, location=where, segments=32, ring_count=16)
    ob = bpy.context.object
    ob.scale = dims
    ob.rotation_euler[1] = math.radians(turn)
    bpy.ops.object.shade_smooth()
    ob.data.materials.append(mat)


def light(where, power, big, colour=(1, 1, 1)):
    lamp = bpy.data.objects.new("Light", bpy.data.lights.new("Light", "AREA"))
    lamp.data.energy, lamp.data.size, lamp.data.color = power, big, colour
    lamp.location = where
    lamp.rotation_euler = (HEAD - Vector(where)).to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.collection.objects.link(lamp)


def portrait(name, look):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    for ob in bring(look["clothes"], Vector()):
        if look.get("pale"):  # a doctor's light coat, from the same cloth
            for slot in ob.material_slots:
                tree = slot.material.node_tree
                shader = next(n for n in tree.nodes if n.type == "BSDF_PRINCIPLED")
                link = shader.inputs["Base Color"].links
                if link and not slot.material.get("pale"):
                    slot.material["pale"] = True
                    source = link[0].from_socket
                    change = tree.nodes.new("ShaderNodeHueSaturation")
                    change.inputs["Saturation"].default_value = 0.12
                    change.inputs["Value"].default_value = 1.75
                    tree.links.new(source, change.inputs["Color"])
                    tree.links.new(change.outputs["Color"], shader.inputs["Base Color"])
    for item in look["wears"]:
        for ob in bring(item, HEAD):
            if "Lens" in ob.name:
                lens = material("lens", (0.012, 0.012, 0.014), 0.12)
                if not look.get("shades"):
                    lens.node_tree.nodes["Principled BSDF"].inputs["Alpha"].default_value = 0.08
                ob.data.materials.clear()
                ob.data.materials.append(lens)
    skin, hair = material("skin", look["skin"], 0.7), material("hair", look["hair"], 0.85)
    dark = material("dark", DARK, 0.6)
    block("head", HEAD, (1.2, 1.2, 1.2), skin, 0.257)
    face = HEAD + Vector((0, -0.6, 0))
    for side in (-1, 1):
        oval(face + Vector((0.23 * side, 0, 0)), (0.09, 0.03, 0.155), dark)
        oval(face + Vector((0.23 * side, 0, 0.13)), (0.29, 0.035, 0.05), hair, look["brow"] * -side)
    mouth = face + Vector((0, 0.003, -0.27 if look.get("beard") else -0.31))
    block("mouth", mouth, (0.25, 0.02, 0.022), dark, 0.004, -7 if look.get("smirk") else 0)
    if look.get("moustache"):
        for side in (-1, 1):
            oval(face + Vector((0.11 * side, 0, -0.225)), (0.3, 0.09, 0.1), hair, 14 * side)
    if look.get("beard"):
        beard = block("beard", HEAD, (1.215, 1.215, 1.215), hair, 0.257)
        bpy.ops.object.modifier_apply(modifier="round")
        shape = bmesh.new()
        shape.from_mesh(beard.data)
        geometry = shape.verts[:] + shape.edges[:] + shape.faces[:]
        # Up at the ears, down at the mouth.
        bmesh.ops.bisect_plane(
            shape, geom=geometry, plane_co=(0, -0.6, -0.36), plane_no=(0, -0.3, 1), clear_outer=True
        )
        shape.to_mesh(beard.data)
    if look.get("bun") or look.get("slick"):
        block("hair", HEAD + Vector((0, 0.07, 0.4)), (1.27, 1.22, 0.5), hair, 0.2)
        block("back", HEAD + Vector((0, 0.38, 0.05)), (1.27, 0.6, 1.05), hair, 0.22)
    if look.get("bun"):
        oval(HEAD + Vector((0, 0.3, 0.75)), (0.62, 0.62, 0.52), hair)
    wall = material("wall", look["back"], 1)
    bpy.ops.mesh.primitive_plane_add(size=40, location=(0, 5, 4), rotation=(math.pi / 2, 0, 0))
    bpy.context.object.data.materials.append(wall)
    light((-4.5, -6, 8), 620, 3, (1, 0.94, 0.86))
    light((5, -5, 4.5), 130, 4, (0.8, 0.9, 1))
    light((3.5, 3.5, 7.5), 420, 2, (0.85, 0.92, 1))
    camera = bpy.data.objects.new("Camera", bpy.data.cameras.new("Camera"))
    camera.data.lens = 85
    aim = Vector((0, 0, 4.42))
    away = Vector((0.42, -1, 0.05)).normalized()
    camera.location = aim + away * 6.4
    camera.rotation_euler = away.to_track_quat("Z", "Y").to_euler()
    scene.collection.objects.link(camera)
    scene.camera = camera
    world = bpy.data.worlds.new("World")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.6, 0.7, 0.85, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.18
    scene.world = world
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 48
    scene.cycles.use_denoising = True
    scene.cycles.max_bounces = 4
    scene.view_settings.view_transform = "Standard"
    scene.render.resolution_x = scene.render.resolution_y = size
    scene.render.image_settings.file_format = "PNG"
    scene.render.filepath = os.path.join(out, f"trader_{name}.png")
    bpy.ops.render.render(write_still=True)


for name, look in TRADERS.items():
    if only in (None, name):
        portrait(name, look)
