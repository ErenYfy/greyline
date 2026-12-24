"""Draws the effects on the real map, without Studio, as one sheet.

    lune run tools/map/dump mapout "Gas station"
    lune run tools/effects/dump mapout/effects.json
    lune run tools/preview/poses.luau ar556_sentry mapout/poses.json
    python tools/effects/preview.py mapout <pictures folder> <items folder> <out folder> [panel,...] [width] [samples]

The particles come from the same recipes the game plays, moved by the same
rules, and stand as flat pictures between the walls. The light is Blender's.
Each panel is saved by itself; `sheet` puts all that are there together.
"""
import json
import math
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(HERE.parent / "map")]
MAP, PICTURES, ITEMS, OUT = (Path(a) for a in sys.argv[1:5])
WANT = sys.argv[5] if len(sys.argv) > 5 else "all"
WIDTH = int(sys.argv[6]) if len(sys.argv) > 6 else 960
SAMPLES = int(sys.argv[7]) if len(sys.argv) > 7 else 40

GAME = json.loads((MAP / "effects.json").read_text())
POSES = json.loads((MAP / "poses.json").read_text())


def sheet():
    from PIL import Image, ImageDraw, ImageFont

    rows = [
        [("rifle", "M4 burst, flash hider", 2), ("frag", "Frag grenade, 0.15 s", 1)],
        [("bare", "Bare muzzle", 1), ("brake", "Muzzle brake", 1), ("silencer", "Silencer", 1)],
        [("hard", "Concrete, brick, plaster", 1), ("soft", "Planks, painted steel, tiles", 1), ("blood", "Blood", 1)],
        [("smoke", "Smoke grenade", 1), ("night", "Fire at night", 1), ("fear", "Bullets passing close", 1)],
    ]
    w, gap = 800, 8
    h = w * 9 // 16
    font = ImageFont.truetype("DejaVuSans.ttf", 24)
    tall = [2 * h + gap] + [h] * 3
    out = Image.new("RGB", (3 * w + 2 * gap, sum(tall) + 3 * gap), (18, 18, 17))
    draw = ImageDraw.Draw(out)

    def put(name, text, x, y, wide, high):
        im = Image.open(OUT / f"{name}.png").convert("RGB")
        s = max(wide / im.width, high / im.height)
        im = im.resize((round(im.width * s), round(im.height * s)), Image.LANCZOS)
        left, top = (im.width - wide) // 2, (im.height - high) // 2
        out.paste(im.crop((left, top, left + wide, top + high)), (x, y))
        draw.text((x + 14, y + high - 40), text, fill=(236, 234, 228), font=font, stroke_width=2, stroke_fill=(20, 20, 18))

    y = 0
    for row, high in zip(rows, tall):
        x = 0
        for name, text, across in row:
            wide = across * w + (across - 1) * gap
            if name == "frag":
                put(name, text, x, y, wide, h)
                put("haze", "The same, 1.2 s", x, y + h + gap, wide, h)
            else:
                put(name, text, x, y, wide, high)
            x += wide + gap
        y += high + gap
    out.save(OUT / "effects.jpg", quality=90)
    print(out.size)


def fear():
    """What the game lays over the screen, on the rifle's panel."""
    import numpy as np
    from PIL import Image, ImageFilter

    look = GAME["strain"]
    im = Image.open(OUT / "rifle.png").convert("RGB")
    im = im.filter(ImageFilter.GaussianBlur(look["blur"] * im.width / 1920 * 0.8))
    a = np.asarray(im, float)
    grey = a.mean(2, keepdims=True)
    a += (grey - a) * look["grey"]
    h, w = a.shape[:2]
    x, y = np.meshgrid(np.linspace(0, 1, w), np.linspace(0, 1, h))
    keep = np.ones((h, w))
    for edge in (x, 1 - x, y, 1 - y):  # the four strips of client/Effects/Nerves
        clear = np.interp(edge / 0.36, (0, 0.45, 1), (0, 0.62, 1))
        keep *= 1 - look["dark"] * (1 - clear)
    a = a * keep[..., None] + 8 * (1 - keep[..., None])
    Image.fromarray(a.astype("uint8")).save(OUT / "fear.png")


if WANT in ("sheet", "fear"):
    {"sheet": sheet, "fear": fear}[WANT]()
    sys.exit()

sys.argv = ["render.py", str(MAP), "Gasstation", "none", str(WIDTH), str(SAMPLES)]
import bpy  # noqa: E402
import numpy as np  # noqa: E402
import render as world  # noqa: E402
from kit import box as shape  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

scene, linear = world.scene, world.linear
RIFLE = ITEMS / "ar556_sentry_v2/ar556_sentry.blend"
Y = Vector((0, 0, 1))
added = []  # what one panel brought, taken away before the next


def show(name, data, matrix=None):
    ob = world.show(name, data, matrix)
    added.append(ob)
    return ob


def spot(x, y, z):
    """A place given like the map's shots: east, up, south of the area's middle."""
    ox, oy, oz = world.DATA["origin"]
    return Vector((x + ox - world.MX, -(z + oz - world.MZ), y + oy))


def look(eye, at, fov, exposure=0.5):
    cam = bpy.data.cameras.new("cam")
    ob = show("cam", cam)
    ob.matrix_world = Matrix.Translation(eye) @ (at - eye).to_track_quat("-Z", "Y").to_matrix().to_4x4()
    cam.lens_unit, cam.sensor_fit, cam.angle = "FOV", "VERTICAL", math.radians(fov)
    cam.clip_start, cam.clip_end = 0.05, 4000
    scene.camera = ob
    scene.view_settings.exposure = exposure
    return ob.matrix_world


# --- Particles -----------------------------------------------------------------


def curve(points, t):
    return float(np.interp(t, [p[0] for p in points], [p[1] for p in points]))


def sprite(picture, light):
    """Roblox's own mix: `light` 1 only adds, 0 covers what is behind."""
    key = f"{picture}_{light}"
    if key in bpy.data.materials:
        return bpy.data.materials[key]
    m = bpy.data.materials.new(key)
    m.use_nodes = True
    n, link = m.node_tree.nodes, m.node_tree.links.new
    im, tint, col, a, keep, clear, burn, both = (
        n.new(f"ShaderNode{k}")
        for k in ("TexImage", "Attribute", "Mix", "Math", "MapRange", "BsdfTransparent", "Emission", "AddShader")
    )
    im.image = world.picture(PICTURES / f"{picture}.png")
    im.extension = "CLIP"
    tint.attribute_name = "tint"
    col.data_type, col.blend_type = "RGBA", "MULTIPLY"
    col.inputs["Factor"].default_value = 1
    link(im.outputs["Color"], col.inputs[6])
    link(tint.outputs["Color"], col.inputs[7])
    a.operation = "MULTIPLY"
    link(im.outputs["Alpha"], a.inputs[0])
    link(tint.outputs["Alpha"], a.inputs[1])
    link(a.outputs[0], keep.inputs["Value"])
    keep.inputs["To Min"].default_value, keep.inputs["To Max"].default_value = 1, light
    link(keep.outputs[0], clear.inputs[0])
    link(col.outputs[2], burn.inputs[0])
    link(a.outputs[0], burn.inputs[1])
    link(clear.outputs[0], both.inputs[0])
    link(burn.outputs[0], both.inputs[1])
    link(both.outputs[0], n["Material Output"].inputs[0])
    return m


class Air:
    """All particles of a panel, gathered by picture."""

    def __init__(self, seed, camera, day):
        self.r, self.camera, self.day, self.quads = np.random.default_rng(seed), camera, day, {}

    def born(self, puff, at, front, t, scale, tint, radius=0.0):
        r = self.r
        life = r.uniform(*puff["life"])
        if t < 0 or t >= life:
            return
        up = Y if abs(front.dot(Y)) < 0.95 else Vector((1, 0, 0))
        side = front.cross(up).normalized()
        up = side.cross(front)
        a, b = (math.radians(r.uniform(-puff["spread"], puff["spread"])) for _ in range(2))
        way = front * math.cos(a) * math.cos(b) + side * math.sin(a) * math.cos(b) + up * math.sin(b)
        v = way * r.uniform(*puff["speed"]) * scale**0.5
        pull = Y * puff.get("rise", 0)
        k = puff.get("drag", 0) * math.log(2)
        if k > 0:
            held = (1 - math.exp(-k * t)) / k
            move, speed = v * held + pull * (t - held) / k, v * math.exp(-k * t) + pull * held
        else:
            move, speed = v * t + pull * t * t / 2, v + pull * t
        share = t / life
        size = min(10, curve(puff["size"], share) * scale)
        colour = np.array(puff["colour"][0], float) * (1 - share) + np.array(puff["colour"][-1], float) * share
        if tint is not None and puff.get("tint"):
            colour += (np.array(tint, float) - colour) * puff["tint"]
        picture = GAME["puffs"][puff["picture"]]
        grid = picture.get("grid", 1)
        cells = grid * grid
        cell = {"play": int(share * cells), "loop": int(r.uniform(0, cells) + t * 18) % cells}.get(
            picture.get("how"), int(r.integers(cells))
        )
        if radius:
            way = Vector(r.normal(size=3)).normalized()
            at = at + way * radius * r.uniform() ** (1 / 3)
        middle = at + move
        back = (self.camera.translation - middle).normalized()
        if puff.get("along") == "flight" and speed.length > 1e-3:
            up = speed.normalized()
            side = up.cross(back).normalized()
        elif puff.get("along") == "ground":
            side, up = side, up
        else:
            turn = 0 if puff.get("upright") else r.uniform(0, 2 * math.pi)
            turn += math.radians(r.uniform(*puff["spin"])) * t if puff.get("spin") else 0
            q = self.camera.to_3x3()
            x, y = q.col[0], q.col[1]
            side, up = x * math.cos(turn) + y * math.sin(turn), y * math.cos(turn) - x * math.sin(turn)
        light = puff.get("light", 0)
        bright = puff.get("bright", 1) * (light + (1 - light) * self.day)
        rgb = linear(colour) * bright
        if not light:
            rgb = rgb * (1.03, 0.97, 0.88)  # a low sun
        u, w = (cell % grid) / grid, 1 - (cell // grid) / grid
        s = 1 / grid
        self.quads.setdefault((puff["picture"], light), []).append(
            (
                [middle + (side * i + up * j) * size / 2 for i, j in ((-1, -1), (1, -1), (1, 1), (-1, 1))],
                [(u, w - s), (u + s, w - s), (u + s, w), (u, w)],
                (*rgb, 1 - curve(puff["clear"], share)),
            )
        )

    def play(self, name, at, front, t, scale=1.0, tint=None, lamp=1.0):
        """A burst, `t` seconds after it went off."""
        recipe = GAME["recipes"][name]
        for puff in recipe["puffs"]:
            for _ in range(puff["count"]):
                self.born(puff, at, front.normalized(), t, scale, tint)
        lit = recipe.get("lamp")
        if lit and 0 <= t < lit["seconds"] and lamp > 0:
            bulb(at + front.normalized() * 0.1, lit["colour"], lit["bright"] * lamp, lit["range"] * lamp**0.5)

    def burn(self, name, at, front, scale=1.0, tint=None, seconds=8.0, radius=0.0, rate=1.0):
        """Something that has gone on for a while; counts are for each second."""
        for puff in GAME["recipes"][name]["puffs"]:
            for i in range(int(puff["count"] * rate * seconds)):
                self.born(puff, at, front.normalized(), i / puff["count"] / rate, scale, tint, radius)

    def draw(self):
        for (picture, light), quads in self.quads.items():
            me = bpy.data.meshes.new(picture)
            v = [p for q in quads for p in q[0]]
            me.from_pydata(v, [], [[i * 4 + k for k in range(4)] for i in range(len(quads))])
            me.uv_layers.new(name="UVMap").data.foreach_set("uv", np.array([q[1] for q in quads], np.float32).ravel())
            tint = me.color_attributes.new("tint", "FLOAT_COLOR", "CORNER")
            tint.data.foreach_set("color", np.repeat(np.array([q[2] for q in quads], np.float32), 4, 0).ravel())
            me.materials.append(sprite(picture, light))
            ob = show(picture, me)
            ob.visible_shadow = ob.visible_diffuse = ob.visible_glossy = False


def bulb(at, colour, bright, reach):
    lamp = bpy.data.lights.new("burst", "POINT")
    lamp.color, lamp.energy, lamp.shadow_soft_size = linear(colour), 90 * bright * (reach / 10) ** 2, 0.15
    show("burst", lamp, Matrix.Translation(at))


def mark(name, at, normal, size, r):
    """A flat picture on a surface."""
    pick = f"{name}_{int(r.integers(GAME['marks'][name])) + 1}"
    m = bpy.data.materials.get(pick)
    if m is None:
        m = bpy.data.materials.new(pick)
        m.use_nodes = True
        n, link = m.node_tree.nodes, m.node_tree.links.new
        im = n.new("ShaderNodeTexImage")
        im.image, im.extension = world.picture(PICTURES / f"{pick}.png"), "CLIP"
        shader = n["Principled BSDF"]
        shader.inputs["Roughness"].default_value = 0.35 if "blood" in name else 0.9
        link(im.outputs["Color"], shader.inputs["Base Color"])
        link(im.outputs["Alpha"], shader.inputs["Alpha"])
    turn = r.uniform(0, 2 * math.pi)
    q = normal.to_track_quat("Z", "Y").to_matrix()
    x, y = q.col[0], q.col[1]
    side, up = x * math.cos(turn) + y * math.sin(turn), y * math.cos(turn) - x * math.sin(turn)
    me = bpy.data.meshes.new(pick)
    middle = at + normal * r.uniform(0.012, 0.024)
    me.from_pydata([middle + (side * i + up * j) * size / 2 for i, j in ((-1, -1), (1, -1), (1, 1), (-1, 1))], [], [(0, 1, 2, 3)])
    me.uv_layers.new(name="UVMap").data.foreach_set("uv", [0, 0, 1, 0, 1, 1, 0, 1])
    me.materials.append(m)
    show(pick, me).visible_shadow = False


# --- The rifle -------------------------------------------------------------------

# A gun in Blender has its muzzle at +X; in the game it looks down -Z.
TO_GAME = Matrix(((0, -1, 0, 0), (0, 0, 1, 0), (-1, 0, 0, 0), (0, 0, 0, 1)))


def frame(c):
    return Matrix(((c[3], c[4], c[5], c[0]), (c[6], c[7], c[8], c[1]), (c[9], c[10], c[11], c[2]), (0, 0, 0, 1)))


def model(path, at, skip=(), parts=None):
    with bpy.data.libraries.load(str(path)) as (src, dst):
        dst.objects = src.objects
    found = [o for o in dst.objects if o is not None and o.type == "MESH" and o.name.split(".")[0] not in skip]
    for ob in found:
        scene.collection.objects.link(ob)
        added.append(ob)
    bpy.context.view_layer.update()
    for ob in found:
        moved = (parts or {}).get(ob.name.split(".")[0])
        ob.matrix_world = at @ (frame(moved) if moved else Matrix()) @ TO_GAME @ ob.matrix_world


def shoot(air, at, device, moments, moving=Vector()):
    """What came out of the rifle at `at` after shots that long ago."""
    blast = GAME["blasts"][device]
    turn = at.to_3x3()
    front, right, up = turn @ Vector((0, 0, -1)), turn @ Vector((1, 0, 0)), turn @ Vector((0, 1, 0))
    muzzle, port = at @ Vector(GAME["muzzle"]), at @ Vector(GAME["port"])
    for t in moments:
        if blast["flash"] > 0:
            air.play("flash", muzzle, front, t, blast["flash"], None, blast["lamp"])
        if blast["jets"] > 0:
            for way in blast["ways"]:
                air.play("jet", muzzle, turn @ Vector(way), t, blast["jets"])
        air.play("muzzleSmoke", muzzle, front, t, blast["smoke"])
        air.play("portSmoke", port, right + up * 0.5, t, blast["port"])
        case, way = GAME["case"], GAME["throw"]
        fly = right * way[0] + up * way[1] - front * way[2]
        bpy.ops.mesh.primitive_cylinder_add(vertices=20, radius=case["wide"] / 2, depth=case["long"])
        ob = bpy.context.active_object
        added.append(ob)
        ob.matrix_world = (
            Matrix.Translation(port + fly * t + Y * (-17.5 * t * t))
            @ Vector((air.r.normal(), air.r.normal(), air.r.normal() + 0.3)).to_track_quat("Z", "Y").to_matrix().to_4x4()
        )
        ob.data.materials.append(brass())


def brass():
    m = bpy.data.materials.get("brass")
    if m is None:
        m = bpy.data.materials.new("brass")
        m.use_nodes = True
        shader = m.node_tree.nodes["Principled BSDF"]
        shader.inputs["Base Color"].default_value = (*linear((190, 150, 80)), 1)
        shader.inputs["Metallic"].default_value, shader.inputs["Roughness"].default_value = 0.9, 0.35
    return m


# --- Panels ------------------------------------------------------------------------


def rifle():
    camera = look(spot(72, 6.0, 92), spot(4, 7.5, 28), 70)
    pose = next(f for f in POSES["frames"] if f["name"] == "hip")
    at = camera @ frame(pose["gun"])
    model(RIFLE, at, parts=pose["parts"])
    sleeve = bpy.data.materials.new("sleeve")
    sleeve.use_nodes = True
    sleeve.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.1, 0.115, 0.07, 1)
    sleeve.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.95
    for block in pose["blocks"]:
        bpy.ops.mesh.primitive_cube_add(size=1)
        ob = bpy.context.active_object
        added.append(ob)
        ob.data.materials.append(sleeve)
        ob.matrix_world = camera @ frame(block["cframe"]) @ Matrix.Diagonal((*block["size"], 1))
    air = Air(4, camera, 1.0)
    shoot(air, at, "hider", (0.012, 0.087, 0.162, 0.237, 0.312))
    air.draw()


def close(device, part):
    def panel():
        muzzle = Vector(GAME["muzzle"])
        at = Matrix.Translation(spot(66, 5.4, 64)) @ Matrix.Rotation(math.radians(90), 4, "X")
        camera = look(at @ Vector((3.1, 0.35, muzzle.z - 0.4)), at @ Vector((0, 0.05, muzzle.z - 0.25)), 42)
        model(RIFLE, at, skip=("Muzzle",))
        if part:
            model(ITEMS / part / f"{part}.blend", at @ Matrix.Translation((0, 0, -1.6408)))
        air = Air(11, camera, 1.0)
        kept = GAME["muzzle"]
        GAME["muzzle"] = [0, 0, -1.6408 - {"supp_556": 0.4548, "comp_556_jp": 0.2, None: 0}[part]]
        shoot(air, at, device, (0.012, 0.087, 0.162))
        GAME["muzzle"] = kept
        air.draw()

    return panel


def walls(kinds):
    def panel():
        camera = look(spot(64, 5.6, 70.5), spot(64, 5.4, 60), 34)
        air = Air(21, camera, 1.0)
        for i, (surface, colour) in enumerate(kinds):
            w, h, d = 3.1, 7, 0.6
            b = shape((w, d, h), r=0)
            uv = world.project(b.v, b.f, world.SURFACES[surface]["tile"])
            me = world.mesh(surface, [(world.material(surface), colour, b.v, b.f, b.n, uv)])
            at = spot(64 + (i - 1) * 3.15, 5, 63)
            show(surface, me, Matrix.Translation(at))
            hit, front = GAME["impacts"][surface], Vector((0, -1, 0))
            for x, y in ((-0.75, 1.0), (0.35, 1.45), (0.85, 0.35), (-0.35, -0.75), (0.1, 0.1)):
                there = at + Vector((x + air.r.uniform(-0.15, 0.15), -d / 2, y + air.r.uniform(-0.15, 0.15)))
                mark(hit["mark"], there, front, hit["size"] * air.r.uniform(0.85, 1.15), air.r)
            air.play(hit["recipe"], there, Vector((-0.35, -1, 0.1)), 0.11, 1, colour)
        air.draw()

    return panel


def blood():
    camera = look(spot(60, 5.4, 68), spot(65.2, 3.9, 61), 46)
    air = Air(33, camera, 1.0)
    b = shape((12, 0.6, 9), r=0)
    colour = (196, 190, 176)
    uv = world.project(b.v, b.f, world.SURFACES["plaster"]["tile"])
    at = spot(65, 4.2, 60)
    show("plaster", world.mesh("plaster", [(world.material("plaster"), colour, b.v, b.f, b.n, uv)]), Matrix.Translation(at))
    floor = shape((12, 9, 0.4), r=0)
    uv = world.project(floor.v, floor.f, world.SURFACES["planks"]["tile"])
    low = spot(65, 0.6, 64.4)
    show("floor", world.mesh("floor", [(world.material("planks"), (150, 134, 116), floor.v, floor.f, floor.n, uv)]), Matrix.Translation(low))
    front = Vector((0, -1, 0))
    wall = Vector((at.x, at.y - 0.3, at.z))
    mark("blood_splash", wall + Vector((-0.6, 0, 1.2)), front, 1.7, air.r)
    top = low + Vector((0, 0, 0.2))
    for x, y, size in ((-1.3, 0.9, 1), (0.1, -0.4, 0.8), (-0.7, 1.9, 1.1)):
        mark("blood_drops", top + Vector((x, y, 0)), Y, size, air.r)
    mark("blood_pool", top + Vector((2.2, -0.3, 0)), Y, 2.8, air.r)
    air.play("blood", wall + Vector((0.9, -1.6, 0.6)), Vector((0, 1, 0.05)), 0.06, 1.1)
    air.draw()


def grenade(t):
    def panel():
        camera = look(spot(74, 5.8, 96), spot(50, 5.2, 58), 58)
        at = spot(57, 0.1, 68)
        air = Air(8, camera, 1.0)
        mark("scorch", at + Y * 0.1, Y, 5.5, air.r)
        air.play("frag", at + Y * 0.4, Y, t, 1, (110, 104, 96))
        air.play("haze", at + Y * 0.4, Y, t)
        air.draw()

    return panel


def smoke():
    camera = look(spot(74, 5.8, 96), spot(44, 5.8, 50), 58)
    air = Air(5, camera, 0.8)
    at, dye = spot(52, 0.4, 60), (206, 208, 204)
    air.burn("smokeCloud", at + Y * 4, Y, 9, dye, 6.5, 8)
    air.burn("smokeJet", at, Y, 1, dye, 1.5)
    air.draw()


def night():
    world.scene.world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.02
    for ob in scene.objects:
        if ob.name.startswith("sun"):
            ob.hide_render = True
    for m in bpy.data.materials:  # the far haze is dark as well
        for n in m.node_tree.nodes if m.node_tree else ():
            if n.type == "EMISSION" and tuple(round(v, 2) for v in n.inputs[0].default_value[:3]) == (0.6, 0.65, 0.67):
                n.inputs[0].default_value = (0.012, 0.014, 0.017, 1)
    fire = next(m for m in world.DATA["marks"] if m["tag"] == "Fire")
    at = Vector((fire["at"][0] - world.MX, -(fire["at"][2] - world.MZ), fire["at"][1]))
    camera = look(at + Vector((-9, 8, 5.4)), at + Vector((1.5, -2.5, 2.6)), 58, 1.6)
    air = Air(3, camera, 0.05)
    air.burn("fire", at, Y)
    bulb(at + Y * 1.4, (255, 150, 72), 1.7, 26)
    air.draw()


PANELS = {
    "rifle": rifle,
    "bare": close("bare", None),
    "brake": close("brake", "comp_556_jp"),
    "silencer": close("silencer", "supp_556"),
    "hard": walls([("concrete", (176, 174, 168)), ("brick", (168, 120, 100)), ("plaster", (206, 200, 186))]),
    "soft": walls([("planks", (170, 146, 116)), ("paint", (86, 104, 96)), ("tiles", (212, 212, 206))]),
    "blood": blood,
    "frag": grenade(0.15),
    "haze": grenade(1.2),
    "smoke": smoke,
    "night": night,  # last: it turns the day off
}

if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    for step in (world.build, world.ground, world.doors, world.grass, world.distance, world.lights, world.sky):
        step()
    r, c = scene.render, scene.cycles
    r.engine = "CYCLES"
    r.resolution_x, r.resolution_y = WIDTH, WIDTH * 9 // 16
    c.samples, c.use_denoising, c.use_adaptive_sampling, c.adaptive_threshold = SAMPLES, True, True, 0.03
    c.max_bounces, c.diffuse_bounces, c.glossy_bounces, c.transparent_max_bounces = 6, 3, 2, 160
    c.sample_clamp_indirect = 4
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    r.use_persistent_data = True
    names = list(PANELS) if WANT == "all" else WANT.split(",")
    for name in names:
        PANELS[name]()
        r.filepath = str(OUT / f"{name}.png")
        bpy.ops.render.render(write_still=True)
        print(name, flush=True)
        for ob in added:
            bpy.data.objects.remove(ob, do_unlink=True)
        added.clear()
