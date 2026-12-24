"""Pictures of single props side by side, to check models quickly.

    python tools/map/look.py <mapout folder> <id,id,...> <picture.png> [turn] [width]

Needs one dumped area in the folder, because it borrows render.py's materials.
"""
import math
import os
import sys

NAMES, FILE = sys.argv[2].split(","), sys.argv[3]
TURN = float(sys.argv[4]) if len(sys.argv) > 4 else 28
WIDE = int(sys.argv[5]) if len(sys.argv) > 5 else 1400
sys.argv = [sys.argv[0], sys.argv[1], os.environ.get("AREA", "Gasstation"), "all"]

import bpy  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

import render as r  # noqa: E402

r.netting()
cols = math.ceil(math.sqrt(len(NAMES)))
rows = math.ceil(len(NAMES) / cols)
s = r.scene
s.render.engine = "CYCLES"
s.cycles.samples, s.cycles.use_denoising = 14, True
s.render.use_persistent_data = True
s.view_settings.view_transform, s.view_settings.look = "AgX", "AgX - Medium High Contrast"
s.view_settings.exposure = 0.4
r.sky()
floor = r.library.box((900, 900, 1), (0, 0, -0.5), r=0)
r.show("floor", r.mesh("floor", [(r.material("concrete"), (150, 150, 146), floor.v, floor.f, floor.n, r.project(floor.v, floor.f, 16))]))
cam = bpy.data.cameras.new("cam")
eye = r.show("cam", cam)
s.camera, cam.clip_end = eye, 3000
cell = WIDE // cols
s.render.resolution_x, s.render.resolution_y = cell, cell * 3 // 4
tiles = []
for i, id in enumerate(NAMES):
    p = r.library.PROPS[id]
    lo, hi = p.bounds()
    size = float(max((hi - lo)[:2].max(), (hi - lo)[2] * 1.3))
    lift = Matrix.Translation((0, 0, max(0, -lo[2]) + (4 if lo[2] < -0.5 else 0)))
    ob = r.show(id, r.prop_mesh(id), Matrix.Rotation(math.radians(TURN), 4, "Z") @ lift)
    at = Vector((0, 0, float(lo[2] + hi[2]) / 2 + lift.translation.z))
    eye.location = at + Vector((0, -size * 1.75, size * 0.55))
    eye.rotation_euler = (at - eye.location).to_track_quat("-Z", "Y").to_euler()
    cam.lens = 50
    s.render.filepath = f"{FILE}.{i}.png"
    bpy.ops.render.render(write_still=True)
    tiles.append(f"{FILE}.{i}.png")
    bpy.data.objects.remove(ob)
    print(id, p.triangles(), "triangles,", " x ".join(f"{v:.1f}" for v in hi - lo), flush=True)

from PIL import Image, ImageDraw, ImageFont  # noqa: E402

sheet = Image.new("RGB", (cell * cols, cell * 3 // 4 * rows))
for i, (id, t) in enumerate(zip(NAMES, tiles)):
    im = Image.open(t).convert("RGB")
    ImageDraw.Draw(im).text((8, 6), id, fill=(20, 20, 20), font=ImageFont.load_default(18))
    sheet.paste(im, (i % cols * cell, i // cols * cell * 3 // 4))
    os.remove(t)
sheet.save(FILE)
