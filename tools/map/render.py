"""Draws an area of the map in Blender, from the same data the game builds.

    python tools/map/render.py <mapout folder> <area> <shot,shot,...|all> [width] [samples]

Boxes and props get the tiling surfaces the way Roblox lays them on: projected
from the sides in each part's own space. The light is Blender's, so the game
will look close to this but not the same.
"""
import json
import math
import os
import sys
import time
from pathlib import Path

import bpy
import numpy as np
from mathutils import Matrix, Vector

OUT = Path(sys.argv[1])
AREA, WANT = sys.argv[2], sys.argv[3]
WIDTH = int(sys.argv[4]) if len(sys.argv) > 4 else 960
SAMPLES = int(sys.argv[5]) if len(sys.argv) > 5 else 48
os.environ.setdefault("MAP_PICTURES", str(OUT / "pic"))
import props as library  # noqa: E402

DATA = json.loads((OUT / f"{AREA}.json").read_text())
SURFACES = DATA["surfaces"]
MX, MZ = DATA["middle"]


def linear(c):
    c = np.asarray(c, float) / 255
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def roblox(at, turn=(0, 0, 0)):
    """Roblox position and turn as a Blender matrix, with the area's middle at 0."""
    rx, ry, rz = (math.radians(t) for t in turn)
    r = Matrix.Rotation(ry, 3, "Y") @ Matrix.Rotation(rx, 3, "X") @ Matrix.Rotation(rz, 3, "Z")
    c = Matrix(((1, 0, 0), (0, 0, -1), (0, 1, 0)))
    m = (c @ r @ c.transposed()).to_4x4()
    m.translation = Vector((at[0] - MX, -(at[2] - MZ), at[1]))
    return m


bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene


# --- Materials ----------------------------------------------------------------


def picture(path, data=False):
    im = bpy.data.images.load(str(path), check_existing=True)
    if data:
        im.colorspace_settings.name = "Non-Color"
    return im


HAZE = (0.6, 0.645, 0.67, 1)
_haze = []


def finish(m, shader, alpha=None):
    """Fades a surface into the distance, like the game's Atmosphere, then cuts it out."""
    n, link = m.node_tree.nodes, m.node_tree.links.new
    far, start, path, near, air, mix = (
        n.new(f"ShaderNode{k}") for k in ("CameraData", "MapRange", "LightPath", "Math", "Emission", "MixShader")
    )
    start.inputs["From Min"].default_value, start.inputs["From Max"].default_value = 60, 960
    start.inputs["To Max"].default_value = 0.72
    _haze.append(start)
    link(far.outputs["View Distance"], start.inputs["Value"])
    near.operation = "MULTIPLY"
    link(start.outputs[0], near.inputs[0])
    link(path.outputs["Is Camera Ray"], near.inputs[1])
    air.inputs[0].default_value = HAZE
    link(near.outputs[0], mix.inputs[0])
    link(shader, mix.inputs[1])
    link(air.outputs[0], mix.inputs[2])
    out = mix
    if alpha is not None:
        out, clear = n.new("ShaderNodeMixShader"), n.new("ShaderNodeBsdfTransparent")
        link(alpha, out.inputs[0])
        link(clear.outputs[0], out.inputs[1])
        link(mix.outputs[0], out.inputs[2])
    link(out.outputs[0], n["Material Output"].inputs[0])


_made = {}


def material(surface, clear=0.0, glow=False, overlay=False):
    key = (surface, round(clear, 2), glow, overlay)
    if key in _made:
        return _made[key]
    m = bpy.data.materials.new("_".join(map(str, key)))
    m.use_nodes = True
    t = m.node_tree
    n, link = t.nodes, t.links.new
    bsdf = n["Principled BSDF"]
    tint = n.new("ShaderNodeAttribute")
    tint.attribute_name = "tint"
    info = SURFACES.get(surface, {})
    shader, alpha, done = bsdf.outputs[0], None, glow or bool(clear)
    if glow:
        link(tint.outputs["Color"], bsdf.inputs["Emission Color"])
        bsdf.inputs["Emission Strength"].default_value = 5
    elif surface == "glass":
        link(tint.outputs["Color"], bsdf.inputs["Base Color"])
        bsdf.inputs["Roughness"].default_value = 0.08
        if clear:
            # A see-through tint plus a faint even sheen: no grain in the panes.
            see, sheen, both = (n.new(f"ShaderNode{k}") for k in ("BsdfTransparent", "Emission", "AddShader"))
            tone = 0.4 + 0.56 * clear
            see.inputs[0].default_value = (tone * 0.97, tone, tone * 0.98, 1)
            sheen.inputs[0].default_value = (0.7, 0.78, 0.82, 1)
            sheen.inputs[1].default_value = 0.035
            link(see.outputs[0], both.inputs[0])
            link(sheen.outputs[0], both.inputs[1])
            link(both.outputs[0], n["Material Output"].inputs[0])
    elif surface == "netting":
        uv = n.new("ShaderNodeUVMap")
        link(tint.outputs["Color"], bsdf.inputs["Base Color"])
        bsdf.inputs["Metallic"].default_value = 0.8
        bsdf.inputs["Roughness"].default_value = 0.45
        im = n.new("ShaderNodeTexImage")
        im.image = picture(OUT / "pic/netting.png")
        link(uv.outputs[0], im.inputs[0])
        alpha = im.outputs["Alpha"]
    elif overlay or info.get("picture"):
        im = n.new("ShaderNodeTexImage")
        folder = "overlays/" if overlay else "leaves/" if surface.startswith("leaf_") else ""
        im.image = picture(OUT / f"pic/{folder}{surface.replace('leaf_', '')}.png")
        im.interpolation = "Cubic" if folder == "leaves/" else "Linear"
        link(im.outputs["Color"], bsdf.inputs["Base Color"])
        bsdf.inputs["Roughness"].default_value = 0.85 if folder else 0.45
        if surface == "prints":  # stencils show only their letters
            alpha = im.outputs["Alpha"]
        if folder:
            if folder == "leaves/":  # alpha cut-out as the game does it, plus light through the leaf
                cut = n.new("ShaderNodeMath")
                cut.operation = "GREATER_THAN"
                cut.inputs[1].default_value = 0.42
                link(im.outputs["Alpha"], cut.inputs[0])
                bsdf.inputs["Specular IOR Level"].default_value = 0.15
                # Leaves keep their crown's normal on both sides, as they do in the game.
                geo, flip, keep = n.new("ShaderNodeNewGeometry"), n.new("ShaderNodeMapRange"), n.new("ShaderNodeVectorMath")
                flip.inputs["To Min"].default_value, flip.inputs["To Max"].default_value = 1, -1
                link(geo.outputs["Backfacing"], flip.inputs["Value"])
                keep.operation = "SCALE"
                link(geo.outputs["Normal"], keep.inputs[0])
                link(flip.outputs[0], keep.inputs["Scale"])
                link(keep.outputs[0], bsdf.inputs["Normal"])
                # The game lights a leaf by its normal alone, even from behind.
                back, turn = n.new("ShaderNodeBsdfTranslucent"), n.new("ShaderNodeVectorMath")
                turn.operation = "SCALE"
                turn.inputs["Scale"].default_value = -1
                link(keep.outputs[0], turn.inputs[0])
                link(turn.outputs[0], back.inputs["Normal"])
                link(im.outputs["Color"], back.inputs["Color"])
                both = n.new("ShaderNodeAddShader")
                link(bsdf.outputs[0], both.inputs[0])
                link(back.outputs[0], both.inputs[1])
                shader, alpha = both.outputs[0], cut.outputs[0]
            else:
                alpha = im.outputs["Alpha"]
    else:
        def tex(kind, data):
            im = n.new("ShaderNodeTexImage")
            im.image = picture(OUT / f"tex/{surface}_{kind}.png", data)
            return im
        c, nm, r = tex("Color", False), tex("Normal", True), tex("Roughness", True)
        mul = n.new("ShaderNodeMix")
        mul.data_type, mul.blend_type = "RGBA", "MULTIPLY"
        mul.inputs["Factor"].default_value = 1
        link(c.outputs["Color"], mul.inputs[6])
        link(tint.outputs["Color"], mul.inputs[7])
        link(mul.outputs[2], bsdf.inputs["Base Color"])
        link(r.outputs["Color"], bsdf.inputs["Roughness"])
        bump = n.new("ShaderNodeNormalMap")
        link(nm.outputs["Color"], bump.inputs["Color"])
        link(bump.outputs[0], bsdf.inputs["Normal"])
        if info.get("metal"):
            bsdf.inputs["Metallic"].default_value = 0.6
    if not done:
        finish(m, shader, alpha)
    _made[key] = m
    return m


def project(v, faces, tile):
    """Corner UVs from the side each face looks at, as Roblox lays materials on."""
    out = []
    for f in faces:
        p = v[f]
        n = np.abs(np.cross(p, np.roll(p, -1, 0)).sum(0))
        a, b = ((1, 2), (0, 2), (0, 1))[int(np.argmax(n))]
        out.append(p[:, (a, b)] / tile)
    return out


def mesh(name, parts):
    """parts: [(material, colour, verts, faces, normals or None, uvs)] as one mesh."""
    me = bpy.data.meshes.new(name)
    v = np.concatenate([p[2] for p in parts])
    faces, uv, normals, slot, tint, base = [], [], [], [], [], 0
    mats = []
    for m, c, pv, pf, pn, puv in parts:
        if m not in mats:
            mats.append(m)
        k = mats.index(m)
        faces += [[i + base for i in f] for f in pf]
        uv += puv
        normals += pn
        slot += [k] * len(pf)
        corners = sum(len(f) for f in pf)
        tint.append(np.tile((*linear(c), 1.0), (corners, 1)))
        base += len(pv)
    me.from_pydata(v.tolist(), [], faces)
    layer = me.uv_layers.new(name="UVMap")
    layer.data.foreach_set("uv", np.concatenate(uv).astype(np.float32).ravel())
    col = me.color_attributes.new("tint", "FLOAT_COLOR", "CORNER")
    col.data.foreach_set("color", np.concatenate(tint).astype(np.float32).ravel())
    for m in mats:
        me.materials.append(m)
    me.polygons.foreach_set("material_index", np.array(slot, np.int32))
    me.polygons.foreach_set("use_smooth", np.ones(len(faces), bool))
    me.normals_split_custom_set(np.concatenate(normals).tolist())
    return me


def show(name, data, matrix=None):
    ob = bpy.data.objects.new(name, data)
    if matrix is not None:
        ob.matrix_world = matrix
    scene.collection.objects.link(ob)
    return ob


# --- The map's pieces ----------------------------------------------------------

_props = {}


def prop_mesh(id):
    if id not in _props:
        parts = []
        for (surface, colour, clear, glow), v, f, n, uv in library.PROPS[id].merged():
            info = SURFACES[surface]
            if surface.startswith("leaf_") or surface == "netting":
                # The game needs both sides of a leaf; Blender draws both from one.
                seen, keep = set(), []
                for i, face in enumerate(f):
                    if tuple(sorted(face)) not in seen:
                        seen.add(tuple(sorted(face)))
                        keep.append(i)
                f, n, uv = [f[i] for i in keep], [n[i] for i in keep], [uv[i] for i in keep]
            uv = uv or project(v, f, info["tile"])
            parts.append((material(surface, clear, glow), colour, v, f, n, uv))
        _props[id] = mesh(id, parts)
    return _props[id]


def netting():
    """The wire netting, 0.62 stud diamonds; one picture covers one stud square."""
    from PIL import Image, ImageDraw
    s = 512
    im = Image.new("RGBA", (s, s), (255, 255, 255, 0))
    d = ImageDraw.Draw(im)
    k = s // 2
    for i in range(-s, 2 * s, k):
        d.line([(i, 0), (i + s, s)], fill=(255, 255, 255, 255), width=26)
        d.line([(i + s, 0), (i, s)], fill=(255, 255, 255, 255), width=26)
    im.save(OUT / "pic/netting.png")


def build():
    from kit import box as shape

    netting()
    walls = []
    for i, p in enumerate(DATA["pieces"]):
        if p["kind"] == "box":
            w, h, d = p["size"]
            b = shape((w, d, h), r=0)
            info = SURFACES[p["id"]]
            uv = project(b.v, b.f, info["tile"])
            m = roblox(p["at"], p["turn"])
            r = np.array(m.to_3x3())
            v = b.v @ r.T + np.array(m.translation)
            walls.append((material(p["id"], p["clear"], p["id"] == "glow"), p["colour"], v, b.f, [n @ r.T for n in b.n], uv))
        elif p["kind"] == "prop":
            m = roblox(p["at"], p["turn"]) @ Matrix.Scale(p["size"][0], 4)
            show(p["id"], prop_mesh(p["id"]), m)
        elif p["kind"] == "overlay":
            from kit import card
            w, h, _ = p["size"]
            c = card(w, h, (0, 0, 1, 1))
            # Long lines repeat the picture so the wear stays the right size.
            if p["id"] in ("line", "yellow"):
                c.uv = [u * (max(1, w / 8), max(0.08, h / 8)) for u in c.uv]
            me = mesh("overlay", [(material(p["id"], overlay=True), (255, 255, 255), c.v, c.f, c.n, c.uv)])
            ob = show("overlay", me, roblox(p["at"], p["turn"]))
            ob.visible_shadow = False
    show("walls", mesh("walls", walls))


def ground():
    g = DATA["ground"]
    h = np.array(g["rows"])
    rows, cols = h.shape
    # Finer grid than the game's 4 stud cells only where the surface kind blends.
    x = g["x0"] + np.arange(cols) * g["step"] - MX
    y = -(g["z0"] + np.arange(rows) * g["step"] - MZ)
    xx, yy = np.meshgrid(x, y)
    v = np.stack([xx, yy, h], -1).reshape(-1, 3)
    idx = np.arange(rows * cols).reshape(rows, cols)
    f = np.stack([idx[:-1, :-1], idx[1:, :-1], idx[1:, 1:], idx[:-1, 1:]], -1).reshape(-1, 4)
    me = bpy.data.meshes.new("ground")
    me.from_pydata(v.tolist(), [], f.tolist())
    me.polygons.foreach_set("use_smooth", np.ones(len(f), bool))
    kinds = np.array(g["surfaces"]).reshape(-1)
    w = np.stack([kinds == "gravel", kinds == "soil", kinds == "turf", np.ones(len(kinds))], 1).astype(np.float32)
    a = me.color_attributes.new("kind", "FLOAT_COLOR", "POINT")
    a.data.foreach_set("color", w.ravel())
    m = bpy.data.materials.new("ground")
    m.use_nodes = True
    n, link = m.node_tree.nodes, m.node_tree.links.new
    bsdf = n["Principled BSDF"]
    kind = n.new("ShaderNodeAttribute")
    kind.attribute_name = "kind"
    split = n.new("ShaderNodeSeparateColor")
    link(kind.outputs["Color"], split.inputs[0])
    geo = n.new("ShaderNodeNewGeometry")

    def layer(name, what, data):
        s = n.new("ShaderNodeMapping")
        s.inputs["Scale"].default_value = [1 / SURFACES[name]["tile"]] * 3
        link(geo.outputs["Position"], s.inputs[0])
        im = n.new("ShaderNodeTexImage")
        im.image = picture(OUT / f"tex/{name}_{what}.png", data)
        link(s.outputs[0], im.inputs[0])
        return im.outputs["Color"]

    def blend(what, data):
        out = layer("turf", what, data)
        for ch, name in ((1, "soil"), (0, "gravel")):
            mx = n.new("ShaderNodeMix")
            mx.data_type = "RGBA"
            link(split.outputs[ch], mx.inputs["Factor"])
            link(out, mx.inputs[6])
            link(layer(name, what, data), mx.inputs[7])
            out = mx.outputs[2]
        return out

    link(blend("Color", False), bsdf.inputs["Base Color"])
    link(blend("Roughness", True), bsdf.inputs["Roughness"])
    # World-flat tangent: turn the picture's normal straight into a bump.
    nm = n.new("ShaderNodeNormalMap")
    nm.space = "WORLD"
    nm.inputs["Strength"].default_value = 0.8
    link(blend("Normal", True), nm.inputs["Color"])
    link(nm.outputs[0], bsdf.inputs["Normal"])
    finish(m, bsdf.outputs[0])
    me.materials.append(m)
    show("ground", me)


def grass():
    for id, x, y, z, turn, s in DATA["grass"]:
        show("grass", prop_mesh(id), roblox((x, y, z), (0, turn, 0)) @ Matrix.Scale(s, 4))


def distance_forest():
    """Beyond the area: hills and a tree line, so previews don't end at an edge."""
    if AREA != "Gasstation":
        return far_country()
    r = np.random.default_rng(3)
    for _ in range(1300):
        a, d = r.uniform(0, 2 * math.pi), r.uniform(170, 520)
        x, y = d * math.cos(a) - 20, d * math.sin(a) - 40
        g = DATA["ground"]
        inside = g["x0"] - 5 < x + MX < g["x0"] + len(g["rows"][0]) * g["step"] + 5 and g["z0"] - 5 < MZ - y < g["z0"] + len(g["rows"]) * g["step"] + 5
        if inside or abs(y + 104) < 34:
            continue
        m = Matrix.Translation((x, y, max(0, d - 250) * 0.03 - 1.6)) @ Matrix.Rotation(r.uniform(0, 6), 4, "Z") @ Matrix.Scale(r.uniform(0.85, 1.4), 4)
        show("far", prop_mesh(["spruce_tall", "spruce_mid", "birch_tall"][int(r.choice(3, p=[0.55, 0.3, 0.15]))]), m)
    me = bpy.data.meshes.new("far")
    me.from_pydata([(-2500, -2500, -1.6), (2500, -2500, -1.6), (2500, 2500, -1.6), (-2500, 2500, -1.6)], [], [(0, 1, 2, 3)])
    m = bpy.data.materials.new("far")
    m.use_nodes = True
    m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.075, 0.08, 0.035, 1)
    finish(m, m.node_tree.nodes["Principled BSDF"].outputs[0])
    me.materials.append(m)
    show("far", me)
    for s in (-1, 1):
        x0, x1 = (-1400, -189) if s < 0 else (152, 1400)
        b = library.box((x1 - x0, 32.2, 0.8), ((x0 + x1) / 2, -104.5, -0.3), r=0)
        show("far road", mesh("far road", [(material("asphalt"), (214, 214, 216), b.v, b.f, b.n, project(b.v, b.f, SURFACES["asphalt"]["tile"]))]))


def far_country():
    """The same for areas that bring their own roads and trees: only what lies past their ground."""
    g, r = DATA["ground"], np.random.default_rng(3)
    x0, z0 = g["x0"], g["z0"]
    x1, z1 = x0 + (len(g["rows"][0]) - 1) * g["step"], z0 + (len(g["rows"]) - 1) * g["step"]
    reach = 620
    for _ in range(2600):
        x, z = r.uniform(x0 - reach, x1 + reach), r.uniform(z0 - reach, z1 + reach)
        away = max(x0 - x, x - x1, z0 - z, z - z1)
        if away < 6 or r.random() > 0.35 + away / 500:
            continue
        kind = ["spruce_tall", "spruce_mid", "birch_tall"][int(r.choice(3, p=[0.55, 0.3, 0.15]))]
        show("far", prop_mesh(kind), roblox((x, -1.5 + away * 0.03, z), (0, r.uniform(0, 360), 0)) @ Matrix.Scale(r.uniform(0.85, 1.4), 4))
    m = bpy.data.materials.new("far")
    m.use_nodes = True
    m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.075, 0.08, 0.035, 1)
    finish(m, m.node_tree.nodes["Principled BSDF"].outputs[0])
    a, b, c, d, far = x0 - MX, x1 - MX, MZ - z1, MZ - z0, 2500
    v = [(a, c, 0), (b, c, 0), (b, d, 0), (a, d, 0)]
    v = [(x, y, -1.4) for x, y, _ in v] + [(math.copysign(far, x), math.copysign(far, y), 40) for x, y, _ in v]
    me = bpy.data.meshes.new("far")
    me.from_pydata(v, [], [(i, (i + 1) % 4, (i + 1) % 4 + 4, i + 4) for i in range(4)])
    me.materials.append(m)
    show("far", me)


def lights():
    for k in DATA["lights"]:
        x, y, z = k["at"]
        cone = k.get("cone")
        lamp = bpy.data.lights.new("lamp", "SPOT" if cone else "POINT")
        lamp.color = linear(k["colour"])
        lamp.energy = 150 * k["bright"] * (k["range"] / 10) ** 2 * 2.2
        lamp.shadow_soft_size = 0.6
        if cone:
            lamp.spot_size = math.radians(cone)
            lamp.spot_blend = 0.6
        ob = show("lamp", lamp)
        ob.location = roblox((x, y, z)).translation


SUN = (math.radians(56), 0, math.radians(-32))


def sky(kind="day"):
    w = bpy.data.worlds.new("sky")
    scene.world = w
    w.use_nodes = True
    n, link = w.node_tree.nodes, w.node_tree.links.new
    bg = n["Background"]
    # A soft overcast sky: pale at the horizon, bluer above, broken by cloud.
    co = n.new("ShaderNodeTexCoord")
    sep = n.new("ShaderNodeSeparateXYZ")
    link(co.outputs["Generated"], sep.inputs[0])
    ramp = n.new("ShaderNodeValToRGB")
    e = ramp.color_ramp.elements
    e[0].position, e[0].color = 0.0, (0.62, 0.66, 0.68, 1)
    e[1].position, e[1].color = 0.6, (0.2, 0.29, 0.4, 1)
    link(sep.outputs["Z"], ramp.inputs[0])
    flat = n.new("ShaderNodeMapping")
    flat.inputs["Scale"].default_value = (1.4, 1.4, 5)
    link(co.outputs["Generated"], flat.inputs[0])
    cloud = n.new("ShaderNodeTexNoise")
    cloud.inputs["Scale"].default_value = 2.1
    cloud.inputs["Detail"].default_value = 9
    cloud.inputs["Roughness"].default_value = 0.55
    link(flat.outputs[0], cloud.inputs["Vector"])
    puff = n.new("ShaderNodeValToRGB")
    puff.color_ramp.elements[0].position = 0.4
    puff.color_ramp.elements[1].position = 0.66
    link(cloud.outputs["Fac"], puff.inputs[0])
    mix = n.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    link(puff.outputs["Color"], mix.inputs["Factor"])
    link(ramp.outputs["Color"], mix.inputs[6])
    mix.inputs[7].default_value = (0.78, 0.79, 0.79, 1)
    link(mix.outputs[2], bg.inputs["Color"])
    bg.inputs["Strength"].default_value = 1.0
    sun = bpy.data.lights.new("sun", "SUN")
    sun.energy, sun.angle, sun.color = 4.5, math.radians(1.5), (1.0, 0.88, 0.7)
    show("sun", sun).rotation_euler = SUN


# The gas station's, in the area's own space, x east, y up, z south; field of view
GAS_SHOTS = {
    "road": ((-92, 6.2, 112), (4, 8.5, 45), 50),
    "front": ((72, 6.0, 92), (4, 8.5, 28), 54),
    "pumps": ((-30, 5.8, 63), (14, 5.4, 46), 54),
    "shop": ((14.6, 5.8, 15.2), (-9, 4.0, 0), 64),
    "till": ((5, 5.8, 6), (46, 4.2, 5), 62),
    "workshop": ((-18.6, 6, -10.5), (-44, 4, 9), 70),
    "bay": ((-37, 5.6, 33), (-41, 5.2, -6), 66),
    "office": ((29.4, 6.9, -9.0), (18.5, 2.6, -17.6), 78),
    "stock": ((-14.6, 6, -7.4), (8, 3.4, -16.4), 70),
    "yard": ((70, 6.2, -40), (0, 6, -25), 60),
    "forest": ((-112, 11.5, 62), (0, 8, 34), 50),
    "above": ((150, 128, 176), (6, -6, 24), 46),
}


RAIL_SHOTS = {
    "yard": ((452, 7, -272), (620, 9, -248), 62),
    "tunnel": ((872, 6.5, -262), (960, 9, -246), 56),
    "dock": ((664, 6, -300), (560, 10, -345), 62),
    "depot": ((458, 8.8, -350), (560, 9, -392), 68),
    "cold": ((790, 6.4, -368), (720, 7, -400), 68),
    "hall": ((553, 6.4, -28), (520, 10, -120), 70),
    "crates": ((458, 20.4, -76), (560, 6, -130), 70),
    "shed": ((672, 6.4, -138), (780, 9, -172), 66),
    "sorting": ((668, 6.2, -26), (760, 6, -40), 68),
    "row": ((446, 6.4, 54), (560, 9, 40), 58),
    "above": ((330, 210, 240), (680, -30, -200), 46),
}
INDOOR = {"shop", "till", "workshop", "office", "stock", "bay", "depot", "cold", "hall", "crates", "shed", "sorting"}
# Rail yard and later areas give their places on the map itself, not from the area's middle.
SHOTS = GAS_SHOTS if AREA == "Gasstation" else {
    name: (*(tuple(p - q for p, q in zip(place, (MX, 0, MZ))) for place in shot[:2]), shot[2])
    for name, shot in {"Railyard": RAIL_SHOTS}[AREA].items()
}


def shoot(name):
    eye, at, fov = SHOTS[name]
    cam = bpy.data.cameras.new("cam")
    ob = show("cam", cam)
    e, a = Vector((eye[0], -eye[2], eye[1])), Vector((at[0], -at[2], at[1]))
    ob.location = e
    ob.rotation_euler = (a - e).to_track_quat("-Z", "Y").to_euler()
    cam.lens_unit = "FOV"
    cam.sensor_fit = "VERTICAL"
    cam.angle = math.radians(fov)
    cam.clip_end, cam.clip_start = 4000, 0.05
    scene.camera = ob
    indoor = name in INDOOR
    scene.view_settings.exposure = {"bay": 0.6, "depot": 1.9, "hall": 1.9, "crates": 1.9, "shed": 1.9, "sorting": 1.9, "cold": 1.9}.get(name, 1.35 if indoor else 0.5)
    for node in _haze:
        start = 230 if name == "above" and AREA == "Gasstation" else 420 if name == "above" else 60
        node.inputs["From Min"].default_value = start
        node.inputs["From Max"].default_value = start + (900 if start < 400 else 1500)
    scene.render.filepath = str(OUT / f"shots/{name}.png")
    t = time.time()
    bpy.ops.render.render(write_still=True)
    print(f"{name}: {time.time() - t:.0f} s", flush=True)


if __name__ == "__main__":
    t = time.time()
    (OUT / "shots").mkdir(exist_ok=True)
    build()
    ground()
    grass()
    distance_forest()
    lights()
    sky()
    r = scene.render
    r.engine = "CYCLES"
    r.resolution_x, r.resolution_y = WIDTH, WIDTH * 9 // 16
    c = scene.cycles
    c.samples, c.use_denoising, c.use_adaptive_sampling = SAMPLES, True, True
    c.adaptive_threshold = 0.03
    c.max_bounces, c.diffuse_bounces, c.glossy_bounces = 6, 3, 2
    c.transparent_max_bounces = 24
    c.sample_clamp_indirect = 4
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    r.use_persistent_data = True
    if os.environ.get("CROP"):  # left, bottom, right, top as shares, to check a detail fast
        r.use_border = r.use_crop_to_border = True
        r.border_min_x, r.border_min_y, r.border_max_x, r.border_max_y = map(float, os.environ["CROP"].split(","))
    tris = sum(sum(len(p.vertices) - 2 for p in ob.data.polygons) for ob in scene.objects if ob.type == "MESH" and not ob.name.startswith("far"))
    print(f"built in {time.time() - t:.0f} s, {tris:,} triangles", flush=True)
    for name in SHOTS if WANT == "all" else WANT.split(","):
        shoot(name)
