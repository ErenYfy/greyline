"""Draws poses that touch.py measured, with the real models in plain grey.

    python tools/holds/draw.py <claude-items> <out folder of touch.py> <picture.jpg> <id>:<view>:<pose> ...

Every pose gets two pictures side by side: what the player sees (or the soldier
from the front) and the hand from close by. The hands are green, orange
when the item is only at their edge, or red where there is a gap. Needs the bpy package.
"""

import json
import os
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import touch  # noqa: E402

W, H = 640, 420
folder, out, picture = sys.argv[1:4]
frames = {(f["id"], f["view"], f["name"]): f for f in json.load(open(f"{out}/frames.json"))}
rows = {(r["id"], r["view"], r["name"], r["hand"]): r for r in json.load(open(f"{out}/holds.json"))}


def matrix(c):
    return Matrix((c[3:6] + c[:1], c[6:9] + c[1:2], c[9:12] + c[2:3], (0, 0, 0, 1)))


def colour(name, rgb):
    m = bpy.data.materials.new(name)
    m.diffuse_color = (*rgb, 1)
    m.use_nodes = True
    m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*rgb, 1)
    m.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.8
    return m


def draw(frame):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    grey, dark = colour("grey", (0.35, 0.36, 0.38)), colour("magazine", (0.6, 0.45, 0.2))
    shades = {
        "floats": colour("floats", (0.7, 0.08, 0.05)),
        "edge": colour("edge", (0.8, 0.35, 0.03)),
    }
    good = colour("good", (0.1, 0.35, 0.12))
    for piece, tri in touch.triangles(folder, frame["id"]).items():
        at = touch.stands(frame, piece)
        if at is None:
            continue
        points = tri.reshape(-1, 3)
        for cframe in at:
            points = touch.moved(cframe, points)
        mesh = bpy.data.meshes.new(piece)
        mesh.from_pydata(points.tolist(), [], np.arange(len(points)).reshape(-1, 3).tolist())
        mesh.materials.append(dark if piece == "Magazine" else grey)
        scene.collection.objects.link(bpy.data.objects.new(piece, mesh))
    look = None
    for hand in frame["hands"]:
        row = rows[frame["id"], frame["view"], frame["name"], hand["side"]]
        bpy.ops.mesh.primitive_cube_add(size=1)
        block = bpy.context.object
        block.matrix_world = matrix(hand["cframe"]) @ Matrix.Diagonal((*hand["size"], 1))
        fault = touch.faults(row)
        block.data.materials.append(shades.get(fault, good))
        end = matrix(hand["cframe"]) @ Vector((0, 0, -hand["size"][2] / 2))
        if look is None or fault or hand["side"] == "left":
            look = end
    scene.world = bpy.data.worlds.new("sky")
    scene.world.use_nodes = True
    scene.world.node_tree.nodes["Background"].inputs[0].default_value = (0.75, 0.8, 0.9, 1)
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 2.5
    sun.rotation_euler = Vector((0.5, -1, -0.6)).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(sun)
    camera = bpy.data.objects.new("camera", bpy.data.cameras.new("camera"))
    camera.data.sensor_fit, camera.data.clip_start = "VERTICAL", 0.05
    scene.collection.objects.link(camera)
    scene.camera = camera
    scene.render.engine = "CYCLES"
    scene.cycles.samples, scene.cycles.use_denoising, scene.cycles.max_bounces = 8, True, 2
    scene.render.resolution_x, scene.render.resolution_y = W, H
    scene.view_settings.view_transform = "Standard"
    first = frame["view"] == "first person"
    front = Vector((-2.2, 1.2, -5)) if not first else None
    places = [
        (Vector(), None, 70) if first else (front, Vector((0, 0.2, -0.8)), 45),
        (look + (Vector((-1.7, 0.5, -0.9)) if first else Vector((-2.4, 0.3, -1.2))), look, 38 if first else 48),
    ]
    shots = []
    for at, aim, angle in places:
        turn = Matrix() if aim is None else upright(aim - at)
        camera.matrix_world = Matrix.Translation(at) @ turn
        camera.data.angle_y = np.radians(angle)
        scene.render.filepath = f"{out}/shot.png"
        bpy.ops.render.render(write_still=True)
        image = bpy.data.images.load(scene.render.filepath)
        shots.append(np.array(image.pixels[:], "f4").reshape(H, W, 4))
        bpy.data.images.remove(image)
    os.remove(scene.render.filepath)
    return np.concatenate(shots, 1)


def upright(direction):
    """A camera that looks along `direction` with +Y up."""
    back = -direction.normalized()
    side = Vector((0, 1, 0)).cross(back).normalized()
    return Matrix((side, back.cross(side), back)).transposed().to_4x4()


drawn = [draw(frames[tuple(name.split(":", 2))]) for name in sys.argv[4:]]
while len(drawn) % 2:
    drawn.append(np.ones_like(drawn[0]))
lines = [np.concatenate(drawn[i : i + 2], 1) for i in range(0, len(drawn), 2)]
sheet = np.concatenate(lines[::-1], 0)
image = bpy.data.images.new("sheet", sheet.shape[1], sheet.shape[0])
image.pixels = sheet.ravel()
image.file_format, image.filepath_raw = "JPEG", picture
image.save()
