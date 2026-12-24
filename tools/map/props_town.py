"""Props for the town and the apartment blocks. Same rules as props.py, which
loads this file, so PROPS holds them all."""
import json
import math

import numpy as np

from kit import Shape, beam, box, card, curve, lathe, loft, rod, rot, slab, tube
from props import (
    BLACK, LABEL, CHROME, CREAM, DARK, GREY, NONE, PICTURES, RED, YELLOW, car, goods, prop, rng,
)

SIGN = json.loads((PICTURES / "signs.json").read_text())
OAK, PINE, IRON = (157, 130, 104), (180, 158, 127), (44, 50, 48)


def disc(r, uv, sides=28):
    """A round picture facing -Y, cut from the middle of a square one."""
    u0, v0, u1, v1 = uv
    a = np.linspace(0, 2 * math.pi, sides, endpoint=False)
    ring = [(r * math.cos(t), -0.32, r * math.sin(t)) for t in a]
    around = np.array([((u0 + u1) / 2 + 0.49 * (u1 - u0) * math.cos(t), (v0 + v1) / 2 + 0.49 * (v1 - v0) * math.sin(t)) for t in a])
    return Shape(ring, [list(range(sides))], [np.tile((0.0, -1.0, 0.0), (sides, 1))], [around])


def sign(name, w, h, at, turn=None):
    return card(w, h, SIGN[name], at, turn)


def pillow(p, at, size, colour, turn=None):
    p.add("cloth", colour, box(size, at, turn, r=min(size) * 0.45))


# --- Windows ------------------------------------------------------------------
# One frame for every size of opening the layouts use. The origin is the middle
# of the opening's lower edge, half way into a wall one stud thick.


def window(p, w, h, style, broken):
    r = rng(int(w * 10 + h))
    house = style == "house"
    tone = (214, 210, 198) if house or style == "block" else (176, 180, 182) if style == "shop" else (70, 78, 76)
    skin = "steel" if style == "shop" else "paint"
    t, d = {"house": (0.26, 0.42), "shop": (0.2, 0.4), "block": (0.28, 0.4), "steel": (0.16, 0.3)}[style]
    p.add(skin, tone, box((w, d, t), (0, 0, t / 2), r=0.02), box((w, d, t), (0, 0, h - t / 2), r=0.02))
    for x in (-w / 2 + t / 2, w / 2 - t / 2):
        p.add(skin, tone, box((t, d, h - 2 * t), (x, 0, h / 2), r=0.02))
    # Sill outside, board inside
    p.add("concrete" if house else "steel", (186, 184, 178) if house else GREY, box((w + 0.5, 0.5, 0.18), (0, -0.62, 0.02), rot(x=5), r=0.02))
    if house:
        p.add("paint", tone, box((w + 0.2, 0.5, 0.14), (0, 0.6, 0.05), r=0.03))
    many = max(1, round(w / {"house": 3.2, "shop": 5.6, "block": 3.4, "steel": 2.0}[style]))
    rows = {"house": [0.68] if h > 5 else [], "shop": [], "block": [], "steel": list(np.arange(1, round(h / 2)) / max(1, round(h / 2)))}[style]
    bar = t * (0.9 if house else 0.8)
    for i in range(1, many):
        p.add(skin, tone, box((bar, d * 0.8, h - 2 * t), (-w / 2 + i * w / many, 0, h / 2), r=0.02))
    for k in rows:
        p.add(skin, tone, box((w - 2 * t, d * 0.8, bar), (0, 0, h * k), r=0.02))
    zs = [t] + [h * k for k in rows] + [h - t]
    glass = (186, 204, 202) if style != "steel" else (160, 176, 172)
    clear = 0.76 if style != "steel" else 0.5
    if style == "house":  # a moulded surround on the outside
        edge = (206, 202, 192)
        for x in (-w / 2 - 0.3, w / 2 + 0.3):
            p.add("concrete", edge, box((0.6, 0.2, h + 0.1), (x, -0.56, h / 2), r=0.03))
        p.add("concrete", edge, box((w + 1.6, 0.34, 0.7), (0, -0.62, h + 0.35), r=0.05))
    for i in range(many):
        x0, x1 = -w / 2 + i * w / many + 0.06, -w / 2 + (i + 1) * w / many - 0.06
        for j in range(len(zs) - 1):
            z0, z1 = zs[j], zs[j + 1]
            if broken and r.random() < (0.75 if house else 0.55):
                # Teeth of glass left in the putty
                for _ in range(5):
                    side, a = int(r.integers(4)), r.uniform(0.1, 0.8)
                    wide, long = r.uniform(0.3, 0.9), r.uniform(0.3, min(1.5, (z1 - z0) * 0.6))
                    X, Z = x1 - x0, z1 - z0
                    q = [
                        [(a * X, 0), (min(X, a * X + wide), 0), (a * X + wide * 0.4, long)],
                        [(a * X, Z), (a * X + wide * 0.6, Z - long), (min(X, a * X + wide), Z)],
                        [(0, a * Z), (long, a * Z + wide * 0.4), (0, min(Z, a * Z + wide))],
                        [(X, a * Z), (X, min(Z, a * Z + wide)), (X - long, a * Z + wide * 0.5)],
                    ][side]
                    p.add("glass", glass, slab([(x0 + u, z0 + v) for u, v in q], 0.05), clear=clear)
            else:
                p.add("glass", glass, box((x1 - x0, 0.05, z1 - z0), ((x0 + x1) / 2, 0, (z0 + z1) / 2), r=0), clear=clear)


WINDOWS = {
    "house": [(6, 2), (6, 4), (6, 6), (7, 6), (8, 6), (8, 7), (9, 6), (10, 6)],
    "shop": [(10, 8), (14, 6), (16, 6), (17, 7), (18, 7), (20, 7), (22, 8), (24, 7)],
    "block": [(6, 6), (7, 6)],
    "steel": [(8, 5), (8, 6), (8, 7), (9, 6), (9, 7), (9, 8), (10, 6), (14, 6), (14, 14)],
}
for _style, _sizes in WINDOWS.items():
    for _w, _h in _sizes:
        for _broken in (False, True):

            def _window(p, a=(_w, _h, _style, _broken)):
                window(p, *a)

            prop(f"window_{_style}_{_w}x{_h}" + ("_broken" if _broken else ""), "window")(_window)


@prop("door_frame", "none")
def door_frame(p):  # round a 4.4 x 8 opening in a 0.8 wall, casing on both sides
    c = (206, 200, 184)
    for x in (-2.14, 2.14):
        p.add("paint", c, box((0.14, 0.86, 8), (x, 0, 4), r=0.01))
        for y in (-0.45, 0.45):
            p.add("paint", c, box((0.5, 0.1, 8.3), (x * 1.13, y, 4.15), r=0.03))
    p.add("paint", c, box((4.4, 0.86, 0.14), (0, 0, 7.93), r=0.01))
    for y in (-0.45, 0.45):
        p.add("paint", c, box((5.4, 0.1, 0.5), (0, y, 8.24), r=0.03))


@prop("rubble", "none")
def rubble(p):  # what lies under a hole knocked through a wall, 5 wide
    r = rng(12)
    for i in range(34):
        x, y = r.normal(0, 1.1), r.normal(0, 1.0)
        z = max(0.0, 0.5 - 0.28 * math.hypot(x, y))
        big = r.uniform(0.3, 0.95)
        c = [(206, 202, 190), (190, 186, 178), (178, 122, 98)][int(r.integers(3))]
        p.add("brick" if c[2] == 98 else "concrete", c, box((big, big * 0.6, big * 0.36), (x, y, z * r.uniform(0.4, 1) + 0.1), rot(x=r.uniform(-30, 30), y=r.uniform(-30, 30), z=r.uniform(0, 180)), r=0.04))


def leaf(p, w, wood, glass):
    """A panelled front door, w wide and 7.7 high, hinge at x = 0."""
    h = 7.7
    for x in (0.3, w - 0.3):
        p.add("planks", wood, box((0.56, 0.24, h), (x, 0, h / 2 + 0.05), r=0.02))
    for z, t in ((0.5, 0.9), (3.3, 0.6), (7.4, 0.7)):
        p.add("planks", wood, box((w - 1.1, 0.24, t), (w / 2, 0, z), r=0.02))
    dark = tuple(int(c * 0.86) for c in wood)
    p.add("planks", dark, box((w - 1.1, 0.12, 2.2), (w / 2, 0, 2.0), r=0))
    p.add("planks", wood, box((w - 1.7, 0.2, 1.5), (w / 2, 0, 2.0), r=0.05))
    if glass:
        p.add("glass", (176, 194, 192), box((w - 1.1, 0.06, 3.6), (w / 2, 0, 5.3), r=0), clear=0.7)
        p.add("planks", wood, box((0.16, 0.18, 3.6), (w / 2, 0, 5.3), r=0.01))
    else:
        p.add("planks", dark, box((w - 1.1, 0.12, 3.6), (w / 2, 0, 5.3), r=0))
        p.add("planks", wood, box((w - 1.7, 0.2, 2.9), (w / 2, 0, 5.3), r=0.05))
    for s in (-1, 1):
        p.add("steel", (182, 154, 92), box((0.24, 0.04, 0.9), (w - 0.32, s * 0.13, 3.5), r=0.02), rod((w - 0.32, s * 0.12, 3.6), (w - 0.32, s * 0.34, 3.6), 0.06, 8), beam((w - 0.3, s * 0.34, 3.6), (w - 0.95, s * 0.34, 3.6), 0.1, 0.12, r=0.04))


@prop("front_door")
def front_door(p):  # one half of a wide entrance
    leaf(p, 3.4, (104, 70, 46), True)


@prop("house_door")
def house_door(p):
    leaf(p, 4.3, (82, 100, 88), False)


@prop("balcony", "exact")
def balcony(p):  # hangs on a wall at +Y, 12 wide; the origin is its floor
    p.add("concrete", (186, 184, 178), box((12, 3.6, 0.5), (0, -1.8, -0.35), r=0.04))
    for x in (-5.9, -2, 2, 5.9):
        p.add("paint", (92, 98, 98), box((0.16, 0.16, 3.3), (x, -3.5, 1.55), r=0.01))
    p.add("paint", (92, 98, 98), box((12, 0.2, 0.16), (0, -3.5, 3.25), r=0.02))
    p.add("ribbed", (150, 166, 170), box((11.9, 0.08, 2.5), (0, -3.6, 1.6), r=0))
    for x in (-5.95, 5.95):
        p.add("ribbed", (150, 166, 170), box((0.08, 3.4, 2.5), (x, -1.8, 1.6), r=0))
        p.add("paint", (92, 98, 98), box((0.16, 3.5, 0.16), (x, -1.75, 3.25), r=0.02))


@prop("antenna", "none")
def antenna(p):
    p.add("steel", GREY, rod((0, 0, 0), (0, 0, 9), 0.1, 6), rod((-2.6, 0, 8.2), (2.6, 0, 8.2), 0.05, 5))
    for i in range(8):
        x, k = -2.4 + i * 0.68, 1.3 - i * 0.1
        p.add("steel", GREY, rod((x, -k, 8.2), (x, k, 8.2), 0.035, 4))
    for a in (0, 2.1, 4.2):
        p.add("steel", DARK, rod((0, 0, 6), (3 * math.cos(a), 3 * math.sin(a), 0), 0.025, 4))


@prop("radiator", "none")
def radiator(p):  # under a window at +Y
    for i in range(11):
        p.add("paint", (214, 210, 198), box((0.3, 0.42, 2.0), (-1.9 + i * 0.38, 0, 1.4), r=0.1))
    p.add("paint", (214, 210, 198), rod((-2.3, 0, 0.6), (2.3, 0, 0.6), 0.09, 8), rod((2.3, 0, 0), (2.3, 0, 0.7), 0.08, 8))


@prop("rug", "none")
def rug(p):
    p.add("cloth", (120, 60, 50), box((7.4, 4.8, 0.05), (0, 0, 0.04), r=0))
    p.add("signs", NONE, card(7.2, 4.6, SIGN["rug"], (0, 0, 0.07), rot(x=-90)))


@prop("spire", "none")
def spire(p):  # copper roof for a tower 17 wide
    c = (118, 150, 132)
    ring = lambda k, z: [(x * k, y * k, z) for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    p.add("ribbed", c, loft([ring(9.4, 0), ring(9.6, 0.5), ring(7.2, 3.2), ring(4.6, 8), ring(1.2, 15), ring(0.3, 19)], angle=20))
    p.add("steel", (182, 154, 92), rod((0, 0, 18.6), (0, 0, 25), 0.12, 6), lathe([(0, 0), (0.5, 0.2), (0.6, 0.6), (0.5, 1.0), (0, 1.2)], 12, (0, 0, 20.4)), slab([(0, 0), (2.4, 0.4), (2.4, 1.1), (0, 1.5)], 0.06, (0, 0, 23)))


@prop("tower_clock", "none")
def tower_clock(p):  # on a wall at +Y, origin at its middle
    p.add("paint", (60, 58, 52), lathe([(0, 0), (3.5, 0), (3.5, 0.4), (3.1, 0.4), (3.1, 0.3), (0, 0.3)], 32, (0, 0, 0), rot(x=90)))
    s = disc(3.1, LABEL["clock"])
    p.add("labels", NONE, s)


# --- Homes ----------------------------------------------------------------------


@prop("bed", "exact")
def bed(p):  # 6 x 9, the head at +Y
    w = OAK
    p.add("planks", w, box((5.4, 0.3, 3.2), (0, 4.3, 1.6), r=0.06), box((5.4, 0.3, 1.9), (0, -4.3, 0.95), r=0.06))
    for x in (-2.55, 2.55):
        p.add("planks", w, box((0.24, 8.4, 0.7), (x, 0, 1.0), r=0.03))
    p.add("planks", PINE, *[box((4.9, 0.4, 0.08), (0, -3.7 + i * 0.93, 1.2), r=0) for i in range(9)])
    t = rot(z=5)
    p.add("cloth", (206, 200, 184), box((4.9, 8.0, 0.85), (0.35, -0.15, 1.7), t, r=0.2))
    p.add("cloth", (150, 160, 176), *[box((4.94, 0.12, 0.86), t @ np.array((0, y, 0)) + (0.35, -0.15, 1.7), t, r=0.05) for y in np.linspace(-3.2, 3.2, 9)])
    pillow(p, (0.1, 3.1, 2.4), (2.8, 1.5, 0.6), (214, 208, 194), rot(z=16, x=4))
    # A blanket kicked to the foot end, half on the floor.
    rings = []
    for k in range(9):
        x = -2.4 + k * 0.67
        drop = max(0.0, (x - 1.9) / 1.5)
        z = 2.3 - drop * 1.7
        rings.append([(x + math.sin(k * 1.9 + a) * 0.1, -1.6 + 1.7 * math.cos(a) + 0.2 * math.sin(k * 2.3), z + (0.12 + 0.07 * math.sin(k * 2.7 + a * 3)) * math.sin(a) + 0.09 * math.sin(k * 1.7)) for a in np.linspace(0, 2 * math.pi, 14, endpoint=False)])
    p.add("cloth", (96, 60, 54), loft(rings, angle=80))


@prop("sofa", "exact")
def sofa(p):
    c, dark = (112, 92, 64), (92, 74, 52)
    p.add("cloth", c, box((7.8, 3.1, 1.0), (0, 0, 0.95), r=0.12), box((7.4, 0.9, 2.5), (0, 1.15, 2.1), rot(x=-7), r=0.3))
    for x in (-3.5, 3.5):
        p.add("cloth", c, box((0.95, 3.1, 1.9), (x, 0, 1.35), r=0.3))
    for i, (tilt, lift) in enumerate(((2, 0), (-3, 0.05), (9, 0.3))):
        p.add("cloth", dark, box((2.0, 2.3, 0.65), (-2.02 + i * 2.02, -0.35, 1.7 + lift), rot(y=tilt, x=3 * i), r=0.2))
        p.add("cloth", dark, box((2.0, 0.55, 1.7), (-2.02 + i * 2.02, 0.72, 2.65), rot(x=-9, y=tilt / 2), r=0.22))
    pillow(p, (-2.5, -0.1, 2.5), (1.4, 0.6, 1.3), (150, 60, 48), rot(x=-25, z=20))
    for x in (-3.5, 3.5):
        for y in (-1.3, 1.3):
            p.add("planks", OAK, rod((x, y, 0), (x, y, 0.5), 0.13, 8))


@prop("wardrobe", "exact")
def wardrobe(p):  # back against a wall at +Y; its right door leans beside it
    w = (166, 139, 111)
    p.add("planks", w, box((5, 0.1, 7.2), (0, 0.9, 3.9), r=0), box((5, 1.9, 0.3), (0, 0, 7.45), r=0.03), box((5, 1.9, 0.5), (0, 0, 0.25), r=0.03))
    for x in (-2.4, 0, 2.4):
        p.add("planks", w, box((0.16, 1.8, 7.0), (x, 0, 3.9), r=0.01))
    p.add("planks", tuple(int(v * 1.08) for v in w), box((2.36, 0.12, 6.7), (-1.22, -0.93, 3.9), r=0.02), box((1.7, 0.08, 2.6), (-1.22, -1.0, 5.3), r=0.05), box((1.7, 0.08, 2.3), (-1.22, -1.0, 2.2), r=0.05))
    p.add("steel", CHROME, rod((-0.28, -1.0, 3.9), (-0.28, -1.16, 3.9), 0.09, 8), rod((0.1, 0, 6.5), (2.3, 0, 6.5), 0.06, 8))
    for i, (x, c) in enumerate(((0.5, (72, 84, 104)), (0.85, (140, 120, 90)), (1.5, (96, 48, 44)))):
        p.add("cloth", c, slab([(-0.75, 0), (0.75, 0), (0.62, 2.6), (0.2, 3.0), (-0.2, 3.0), (-0.62, 2.6)], 0.24, (x, 0, 3.4), rot(z=84 + i * 6), r=0.08))
    p.add("cloth", (84, 88, 96), box((1.8, 1.2, 0.5), (1.2, -0.1, 0.75), rot(z=12), r=0.2))
    p.add("cloth", (180, 172, 152), box((1.3, 1.0, 0.4), (1.3, -0.2, 1.15), rot(z=-20), r=0.18))


@prop("kitchen_range", "exact")
def kitchen_range(p):  # back against a wall at +Y: cooker, sink, cupboards
    c, top = (206, 202, 186), (112, 108, 100)
    p.add("paint", c, box((7.4, 2.5, 2.7), (1.2, 0.2, 1.75), r=0.02))
    p.add("paint", DARK, box((9.9, 2.2, 0.4), (0, 0.3, 0.2), r=0))
    p.add("plastic", top, box((7.5, 2.8, 0.18), (1.25, 0.1, 3.2), r=0.04))
    for i in range(4):
        x = -1.55 + i * 1.84
        tilt = rot(z=-24) if i == 2 else rot()
        p.add("paint", c, box((1.74, 0.1, 2.5), np.array((x, -1.12, 1.75)) + ((0.05, -0.32, 0) if i == 2 else (0, 0, 0)), tilt, r=0.03))
        p.add("steel", CHROME, box((0.7, 0.08, 0.08), (x, -1.24 - (0.35 if i == 2 else 0), 2.7), r=0.02))
    # Sink: a steel bowl let into the top
    p.add("steel", CHROME, box((2.4, 1.9, 0.06), (1.4, 0.0, 3.31), r=0.02), tube(curve([(1.4, 1.1, 3.3), (1.4, 1.1, 4.3), (1.4, 0.7, 4.5), (1.4, 0.3, 4.2)], 5), 0.08, 8))
    p.add("rubber", (48, 50, 50), box((1.7, 1.3, 0.02), (1.4, -0.1, 3.35), r=0))
    for i in range(3):
        p.add("glaze", (222, 220, 210), lathe([(0, 0), (0.3, 0), (0.62, 0.12), (0.58, 0.14), (0, 0.05)], 16, (3.4, -0.1, 3.3 + i * 0.12), rot(x=3 * i)))
    p.add("glaze", (150, 60, 50), lathe([(0.0, 0), (0.24, 0), (0.26, 0.55), (0.2, 0.55), (0.18, 0.08), (0, 0.08)], 12, (4.4, 0.4, 3.3)))
    # Cooker
    p.add("glaze", (222, 220, 212), box((2.4, 2.6, 3.2), (-3.75, 0.15, 1.7), r=0.05), box((2.4, 0.2, 1.0), (-3.75, 1.3, 3.8), r=0.04))
    p.add("glass", (34, 34, 34), box((1.7, 0.06, 1.1), (-3.75, -1.17, 1.6), r=0.02))
    p.add("steel", CHROME, rod((-4.6, -1.35, 2.45), (-2.9, -1.35, 2.45), 0.06, 8))
    p.add("signs", NONE, sign("dials", 2.1, 0.42, (-3.75, -1.165, 2.92)))
    for x in (-4.3, -3.2):
        for y in (-0.5, 0.6):
            p.add("paint", BLACK, rod((x, y, 3.3), (x, y, 3.38), 0.42, 16))
    p.add("steel", (110, 112, 114), lathe([(0, 0), (0.5, 0), (0.54, 0.8), (0.58, 0.82), (0.48, 0.82), (0.45, 0.06), (0, 0.06)], 16, (-4.25, 0.5, 3.38)), beam((-3.8, 0.4, 4.0), (-2.9, 0.0, 4.0), 0.12, 0.08))
    # Wall cupboards
    p.add("paint", c, box((7.4, 1.2, 2.2), (1.2, 0.85, 6.3), r=0.02))
    for i in range(4):
        if i != 1:
            p.add("paint", c, box((1.74, 0.1, 2.05), (-1.55 + i * 1.84, 0.2, 6.3), r=0.03))
            p.add("steel", CHROME, box((0.08, 0.08, 0.6), (-0.9 + i * 1.84, 0.1, 5.8), r=0.02))
        else:
            p.add("rubber", (62, 60, 54), box((1.6, 0.02, 1.9), (0.29, 0.24, 6.3), r=0))
            p.add("paint", c, box((1.74, 0.1, 2.05), (-0.45, -0.55, 6.3), rot(z=-70), r=0.03))


@prop("play_tower", "exact")
def play_tower(p):
    a, b = (164, 60, 44), (52, 92, 130)
    for x in (-4.6, -0.6):
        for y in (-2, 2):
            p.add("paint", a, rod((x, y, 0), (x, y, 10.4), 0.16, 10))
    p.add("planks", PINE, *[box((4.2, 0.72, 0.2), (-2.6, -1.6 + i * 0.8, 5.4), r=0.02) for i in range(5)])
    for y in (-2, 2):
        for z in (6.5, 7.9):
            p.add("paint", a, rod((-4.6, y, z), (-0.6, y, z), 0.1, 8))
        p.add("paint", a, *[rod((-4.0 + i * 0.7, y, 6.5), (-4.0 + i * 0.7, y, 7.9), 0.05, 6) for i in range(5)])
    p.add("ribbed", b, loft([[(x, -2.6, 10.3), (x, 0, 12), (x, 2.6, 10.3), (x, 2.6, 10.18), (x, 0, 11.86), (x, -2.6, 10.18)] for x in (-5.0, -0.2)], angle=20))
    p.add("paint", b, *[rod((-4.6, -0.8, 0.9 + i * 1.0), (-4.6, 0.8, 0.9 + i * 1.0), 0.09, 8) for i in range(5)], rod((-4.6, -0.8, 0), (-4.6, -0.8, 6), 0.1, 8), rod((-4.6, 0.8, 0), (-4.6, 0.8, 6), 0.1, 8))
    # Slide
    path = [(-0.6, 5.5), (0.4, 5.4), (3.8, 1.5), (4.8, 0.9), (5.9, 0.85)]
    prof = [(-1, 0.7), (-0.94, 0.7), (-0.86, 0.1), (0.86, 0.1), (0.94, 0.7), (1, 0.7), (0.95, 0), (-0.95, 0)]
    p.add("steel", CHROME, loft([[(x, y, z + h) for y, h in prof] for x, z in path], angle=45))
    p.add("paint", a, rod((4.6, -0.8, 0), (4.6, -0.8, 1), 0.1, 8), rod((4.6, 0.8, 0), (4.6, 0.8, 1), 0.1, 8))
    p.add("paint", YELLOW, *[tube([(-2.6 + 1.6 * math.cos(t), 2.1 + s, 2.6 + 1.6 * math.sin(t)) for t in np.linspace(0, 2 * math.pi, 21)], 0.09, 7) for s in (0, 1.7)])
    p.add("paint", YELLOW, *[rod((-2.6 + 1.6 * math.cos(t), 2.1, 2.6 + 1.6 * math.sin(t)), (-2.6 + 1.6 * math.cos(t), 3.8, 2.6 + 1.6 * math.sin(t)), 0.07, 6) for t in np.linspace(0, 5.24, 6)])


@prop("swing_set", "exact")
def swing_set(p):
    c = (62, 96, 78)
    for x in (-6.6, 6.6):
        for s in (-1, 1):
            p.add("paint", c, rod((x, s * 2.3, 0), (x, 0, 8.8), 0.17, 10))
        p.add("paint", c, rod((x, -1.15, 4.4), (x, 1.15, 4.4), 0.1, 8))
    p.add("paint", c, rod((-6.9, 0, 8.8), (6.9, 0, 8.8), 0.17, 10))
    for x0, z0, z1 in ((-3, 1.7, 1.7), (3, 1.0, 3.2)):
        broken = z0 != z1
        a, b = (x0 - 0.9, 0, 8.8), (x0 + 0.9, 0, 8.8)
        p.add("steel", GREY, rod(a, (x0 - 0.9, 0.3, z1), 0.04, 5))
        if not broken:
            p.add("steel", GREY, rod(b, (x0 + 0.9, 0.3, z0), 0.04, 5))
            p.add("rubber", BLACK, box((2.1, 0.8, 0.18), (x0, 0.3, z0), r=0.05))
        else:
            p.add("steel", GREY, rod(b, (x0 + 0.95, 0.05, 5.0), 0.04, 5))
            p.add("rubber", BLACK, box((2.1, 0.8, 0.18), (x0 - 0.5, 0.3, 2.3), rot(y=66), r=0.05))


@prop("sand_pit", "exact")
def sand_pit(p):
    for s in (-1, 1):
        p.add("concrete", (184, 180, 172), box((12, 0.6, 1.0), (0, s * 5.7, 0.4), r=0.06), box((0.6, 10.8, 1.0), (s * 5.7, 0, 0.4), r=0.06))
    n = 12
    g = np.linspace(-5.4, 5.4, n)
    r = rng(4)
    h = 0.42 + r.normal(0, 0.09, (n, n))
    v = [(x, y, h[i, j]) for i, x in enumerate(g) for j, y in enumerate(g)] + [(x, y, -0.1) for x in (-5.4, 5.4) for y in (-5.4, 5.4)]
    f = [[i * n + j, (i + 1) * n + j, (i + 1) * n + j + 1, i * n + j + 1] for i in range(n - 1) for j in range(n - 1)]
    s = Shape(v[: n * n], f, angle=80)
    if sum(m.sum(0)[2] for m in s.n) < 0:
        s.f, s.n = [q[::-1] for q in s.f], [-m[::-1] for m in s.n]
    p.add("plaster", (206, 184, 140), s)
    p.add("plastic", RED, lathe([(0, 0), (0.4, 0), (0.55, 0.9), (0.5, 0.9), (0.36, 0.06), (0, 0.06)], 14, (1.6, -1.2, 0.5), rot(x=70)))


# --- Shops, offices, clinic ---------------------------------------------------------


@prop("shop_counter")
def shop_counter(p):  # 12 long, customers at -Y
    w = (166, 141, 114)
    p.add("planks", w, box((11.6, 3.2, 3.2), (0, 0.1, 1.7), r=0.03))
    p.add("paint", DARK, box((11.4, 3.0, 0.3), (0, 0.15, 0.15), r=0))
    for i in range(6):
        p.add("planks", tuple(int(v * 1.1) for v in w), box((1.7, 0.1, 2.3), (-4.75 + i * 1.9, -1.55, 1.8), r=0.06))
    p.add("plastic", (78, 74, 68), box((12, 3.9, 0.22), (0, 0, 3.4), r=0.05))
    p.add("plastic", (188, 184, 170), box((1.8, 1.6, 0.55), (-3.6, 0.2, 3.78), r=0.05), slab([(-0.8, 0), (0.8, 0), (0.8, 0.8), (-0.5, 0.25)], 1.6, (-3.6, 0.1, 4.05), rot(z=-90), r=0.04))
    p.add("plastic", DARK, box((1.3, 0.25, 0.6), (-3.6, -0.6, 5.0), rot(z=6), r=0.05), rod((-3.6, -0.6, 4.3), (-3.6, -0.6, 4.8), 0.1, 8))
    p.add("glass", (190, 206, 206), box((3.6, 0.06, 1.0), (1.6, -1.7, 4.0), r=0), clear=0.76)
    goods(p, 0.0, 3.4, -1.4, 3.52, 91, full=0.7)
    p.add("card", CREAM, box((1.2, 0.9, 0.1), (4.6, 0.3, 3.56), rot(z=14), r=0.01))
    p.add("signs", NONE, card(1.8, 2.4, SIGN["closed"], (4.6, -1.62, 1.8)))


@prop("reception_desk")
def reception_desk(p):  # visitors at -Y, a curved front
    w = (150, 122, 100)
    a = np.linspace(math.radians(204), math.radians(336), 13)
    cx, cy, R = 0, 6.6, 9.0
    def ring(r, z):
        return [(cx + r * math.cos(t) * 0.84, -2.5 + (cy + r * math.sin(t) + 2.5) * 0.8, z) for t in a]
    def wall(r0, r1, z0, z1):
        A, B = ring(r0, z0), ring(r1, z0)
        C, D = ring(r0, z1), ring(r1, z1)
        return loft([A + B[::-1], C + D[::-1]], angle=30)
    p.add("planks", w, wall(9.0, 8.6, 0, 3.9))
    p.add("plastic", (60, 56, 52), wall(9.1, 7.9, 3.9, 4.1))
    p.add("planks", (164, 135, 109), wall(8.7, 6.6, 2.7, 2.86))
    p.add("steel", (182, 154, 92), wall(9.05, 9.0, 0.3, 0.45), wall(9.05, 9.0, 3.4, 3.5))
    p.add("plastic", BLACK, box((0.9, 0.7, 0.26), (-2.6, -0.6, 3.0), rot(z=20), r=0.06), beam((-3.0, -0.8, 3.24), (-2.2, -0.4, 3.24), 0.2, 0.16, r=0.06))
    p.add("plastic", (198, 192, 174), box((1.8, 1.4, 1.5), (1.6, -0.5, 3.7), rot(z=-10), r=0.12))
    p.add("glass", (30, 38, 38), box((1.4, 0.06, 1.0), (1.72, 0.22, 3.75), rot(z=-10), r=0.02))
    p.add("card", CREAM, box((1.2, 0.9, 0.06), (-0.7, -0.9, 2.9), rot(z=-16), r=0), box((0.7, 1.0, 0.2), (3.6, 0.4, 2.96), rot(z=30), r=0))
    p.add("steel", (182, 154, 92), lathe([(0, 0), (0.3, 0), (0.28, 0.08), (0.1, 0.24), (0, 0.28)], 14, (0.4, -2.0, 4.1)))


@prop("cafe_counter", "exact")
def cafe_counter(p):  # guests at -Y, stools in front
    w = (136, 109, 91)
    p.add("planks", w, box((19.6, 1.8, 3.7), (0, 0.55, 1.9), r=0.03))
    for i in range(7):
        p.add("planks", tuple(int(v * 1.14) for v in w), box((2.4, 0.1, 2.6), (-8.4 + i * 2.8, -0.38, 2.0), r=0.08))
    p.add("planks", (149, 120, 98), box((20, 2.5, 0.26), (0, 0.4, 3.88), r=0.06))
    p.add("steel", (182, 154, 92), rod((-9.6, -0.7, 0.7), (9.6, -0.7, 0.7), 0.09, 10))
    # Coffee machine, its back to the guests, with cups warming on top.
    p.add("steel", CHROME, box((3.4, 1.4, 0.24), (0, 0.55, 4.16), r=0.05), box((3.4, 0.8, 1.0), (0, 0.25, 4.75), r=0.1), box((3.5, 1.5, 0.3), (0, 0.6, 5.35), r=0.08))
    p.add("paint", (150, 44, 36), box((3.0, 0.06, 0.7), (0, -0.17, 4.75), r=0.02))
    for x in (-0.8, 0.8):
        p.add("steel", GREY, rod((x, 0.95, 4.9), (x, 0.95, 5.2), 0.26, 14))
        p.add("plastic", BLACK, rod((x, 0.95, 4.96), (x, 1.75, 4.9), 0.09, 8))
    china = [(0, 0), (0.14, 0), (0.22, 0.3), (0.19, 0.3), (0.12, 0.05), (0, 0.05)]
    p.add("glaze", (228, 224, 212), *[lathe(china, 12, (-1.3 + i * 0.52, 0.35 + (i % 2) * 0.45, 5.5)) for i in range(6)])
    # Grinder with beans.
    p.add("plastic", BLACK, box((0.8, 0.9, 1.0), (2.6, 0.6, 4.51), r=0.08))
    p.add("glass", (74, 46, 30), lathe([(0, 0), (0.22, 0), (0.4, 0.7), (0, 0.7)], 14, (2.6, 0.6, 5.0)), clear=0.2)
    # Buns under glass, cups and saucers waiting on the wood.
    p.add("steel", CHROME, box((3.6, 1.3, 0.1), (-4.6, 0.4, 4.06), r=0.02), box((3.6, 1.3, 0.06), (-4.6, 0.4, 5.2), r=0.02))
    p.add("glass", (190, 208, 208), box((3.5, 0.05, 1.1), (-4.6, -0.2, 4.65), r=0), *[box((0.05, 1.2, 1.1), (x, 0.4, 4.65), r=0) for x in (-6.35, -2.85)], clear=0.75)
    p.add("card", (188, 128, 68), *[lathe([(0.3, 0), (0.34, 0.12), (0.2, 0.3), (0, 0.34)], 12, (-5.9 + i * 0.66, 0.15 + (i % 2) * 0.5, 4.11)) for i in range(5)])
    for x, y in ((-8.6, 0.2), (-7.4, 0.7), (4.6, 0.1), (6.0, 0.6), (7.7, 0.0), (8.8, 0.7)):
        p.add("glaze", (228, 224, 212), lathe([(0, 0), (0.2, 0), (0.36, 0.06), (0, 0.04)], 14, (x, y, 4.01)), lathe(china, 12, (x, y, 4.06)))
    for i in range(5):
        x, y = -8 + i * 3.9, -1.15
        turn = None
        p.add("steel", GREY, rod((x, y, 0.06), (x, y, 2.6), 0.1, 8), rod((x, y, 0), (x, y, 0.08), 0.55, 16))
        p.add("cloth", (110, 40, 36), lathe([(0, 0), (0.6, 0.02), (0.66, 0.16), (0.55, 0.34), (0, 0.38)], 16, (x, y, 2.6), turn))


@prop("kitchen_counter", "exact")
def kitchen_counter(p):
    p.add("steel", CHROME, box((12, 3, 0.14), (0, 0, 3.4), r=0.03), box((11.4, 2.6, 0.08), (0, 0, 0.9), r=0.02))
    for x in (-5.7, 0, 5.7):
        for y in (-1.3, 1.3):
            p.add("steel", GREY, box((0.18, 0.18, 3.35), (x, y, 1.68), r=0.02))
    p.add("planks", PINE, box((2.4, 1.6, 0.14), (-3.4, -0.2, 3.54), rot(z=8), r=0.03))
    p.add("steel", CHROME, slab([(0, 0), (1.5, 0.05), (1.5, 0.3), (0.2, 0.36)], 0.04, (-4.1, -0.4, 3.65), rot(x=-90, z=20)))
    p.add("plastic", BLACK, box((0.9, 0.16, 0.16), (-2.2, 0.35, 3.68), rot(z=20), r=0.05))
    for x, y, R, H, z in ((1.0, 0.2, 0.8, 1.0, 3.47), (3.1, -0.2, 0.6, 1.3, 3.47), (-3.6, 0, 0.9, 0.8, 0.94), (2.4, 0.2, 0.75, 1.1, 0.94)):
        p.add("steel", (150, 152, 154), lathe([(0, 0), (R, 0), (R + 0.02, H), (R + 0.08, H + 0.03), (R - 0.05, H), (R - 0.06, 0.08), (0, 0.08)], 18, (x, y, z)), rod((x - R - 0.3, y, z + H * 0.75), (x - R + 0.05, y, z + H * 0.75), 0.06, 6), rod((x + R - 0.05, y, z + H * 0.75), (x + R + 0.3, y, z + H * 0.75), 0.06, 6))
    p.add("card", (190, 166, 130), box((1.8, 1.6, 1.1), (4.6, 0, 1.5), rot(z=9), r=0.02))


@prop("washing_machines")
def washing_machines(p):  # back against a wall at +Y
    for i in range(4):
        x = -4.5 + i * 3
        p.add("glaze", (218, 220, 218), box((2.86, 2.8, 3.8), (x, 0.1, 1.95), r=0.08))
        p.add("paint", (170, 176, 180), box((2.7, 0.06, 0.56), (x, -1.31, 3.44), r=0.02))
        p.add("signs", NONE, card(1.8, 0.44, SIGN["dials"], (x, -1.345, 3.44)))
        p.add("steel", CHROME, lathe([(0.72, 0), (0.96, 0), (0.92, 0.14), (0.74, 0.16)], 24, (x, -1.3, 1.85), rot(x=90)))
        if i != 2:
            p.add("glass", (52, 62, 66), lathe([(0, 0.2), (0.4, 0.16), (0.74, 0.06), (0.74, 0)], 20, (x, -1.32, 1.85), rot(x=90)))
        else:
            p.add("rubber", (30, 32, 34), rod((x, -1.31, 1.85), (x, -1.32, 1.85), 0.74, 20))
            p.add("steel", CHROME, lathe([(0.72, 0), (0.96, 0), (0.92, 0.14), (0.74, 0.16)], 20, (x - 1.0, -1.52, 1.85), rot(z=-15) @ rot(x=90)))
    p.add("plastic", (60, 110, 160), box((1.1, 0.7, 0.9), (3.2, 0.2, 4.25), rot(z=14), r=0.06))


@prop("medicine_cabinet")
def medicine_cabinet(p):  # back against a wall at +Y
    c = (218, 222, 218)
    p.add("paint", c, box((5, 0.1, 7.2), (0, 0.85, 3.7), r=0), box((5, 1.8, 0.4), (0, 0, 0.2), r=0.03), box((5, 1.8, 0.24), (0, 0, 7.28), r=0.03), box((4.9, 1.7, 2.0), (0, 0, 1.3), r=0.02))
    for x in (-2.42, 2.42):
        p.add("paint", c, box((0.16, 1.8, 7.0), (x, 0, 3.7), r=0.01))
    for x in (-1.2, 1.2):
        p.add("paint", c, box((2.3, 0.06, 1.8), (x, -0.88, 1.3), r=0.02))
        p.add("glass", (190, 208, 208), box((2.2, 0.05, 4.6), (x, -0.86, 4.8), r=0), clear=0.78)
        p.add("steel", CHROME, box((0.1, 0.1, 0.7), (x * 0.15, -0.95, 4.4), r=0.02), box((0.1, 0.1, 0.5), (x * 0.15, -0.95, 1.7), r=0.02))
        for z in (2.5, 7.0):
            p.add("steel", CHROME, box((2.3, 0.09, 0.12), (x, -0.86, z), r=0.01))
    r = rng(61)
    for i, z in enumerate((2.4, 3.6, 4.8, 6.0)):
        p.add("glass", (190, 208, 208), box((4.7, 1.5, 0.05), (0, 0.05, z), r=0), clear=0.6)
        x = -2.2
        while x < 2.0:
            w = r.uniform(0.3, 0.6)
            if r.random() < 0.7:
                if r.random() < 0.5:
                    p.add("card", [(236, 236, 230), (190, 210, 220), (210, 120, 100), (120, 160, 130)][r.integers(4)], box((w, 0.5, r.uniform(0.35, 0.8)), (x + w / 2, r.uniform(-0.3, 0.3), z + 0.3), r=0))
                else:
                    p.add("plastic", [(120, 72, 36), (222, 220, 210)][r.integers(2)], lathe([(0, 0), (0.16, 0), (0.16, 0.5), (0.09, 0.6), (0.11, 0.62), (0.11, 0.74), (0, 0.74)], 9, (x + 0.2, r.uniform(-0.3, 0.3), z + 0.03)))
            x += w + 0.08
    p.add("paint", (36, 122, 78), box((0.2, 0.03, 0.7), (-1.2, -0.92, 1.3), r=0), box((0.7, 0.032, 0.2), (-1.2, -0.92, 1.3), r=0))


@prop("hospital_bed", "exact")
def hospital_bed(p):  # head at +Y
    c = (206, 210, 210)
    for y in (-3.9, 3.9):
        for x in (-1.7, 1.7):
            p.add("steel", CHROME, rod((x, y, 0.5), (x, y, 3.0 + (0.8 if y > 0 else 0)), 0.09, 8))
            p.add("rubber", BLACK, rod((x - 0.1, y, 0.28), (x + 0.1, y, 0.28), 0.28, 12))
        z = 3.8 if y > 0 else 3.0
        p.add("steel", CHROME, rod((-1.7, y, z), (1.7, y, z), 0.09, 8))
        p.add("plastic", (150, 176, 180), box((3.0, 0.12, 1.2), (0, y, z - 0.8), r=0.05))
    for x in (-1.75, 1.75):
        p.add("steel", c, box((0.14, 7.8, 0.24), (x, 0, 1.8), r=0.02))
    p.add("plastic", (96, 128, 134), box((3.4, 5.0, 0.6), (0, -1.2, 2.2), r=0.12), box((3.4, 2.9, 0.6), (0, 2.6, 2.75), rot(x=24), r=0.12))
    p.add("cloth", (222, 224, 220), box((3.5, 3.0, 0.16), (0.1, -1.5, 2.56), rot(z=3), r=0.07), box((0.12, 2.6, 1.0), (1.86, -1.6, 2.1), rot(y=4), r=0.05))
    pillow(p, (0, 3.1, 3.4), (2.4, 1.2, 0.5), (226, 226, 220), rot(x=24))
    p.add("steel", CHROME, rod((1.9, 3.6, 0.6), (1.9, 3.6, 4.0), 0.05, 6))


@prop("meeting_table", "exact")
def meeting_table(p):
    w = (148, 121, 100)
    p.add("planks", w, box((17.4, 4.6, 0.24), (0, 0, 2.86), r=0.06))
    for x in (-6.4, 0, 6.4):
        p.add("planks", (138, 115, 96), box((0.9, 2.4, 2.7), (x, 0, 1.4), r=0.04), box((1.3, 3.2, 0.2), (x, 0, 0.1), r=0.03))
    def chair(x, y, a):
        t = rot(z=a)
        at = np.array((x, y, 0))
        put = lambda q: at + t @ np.array(q)
        for dx in (-0.6, 0.6):
            for dy, h in ((-0.6, 1.6), (0.6, 3.0)):
                p.add("planks", (134, 112, 93), beam(put((dx, dy, 0)), put((dx, dy * 1.08, h)), 0.14, 0.14))
        p.add("cloth", (70, 84, 76), box((1.45, 1.45, 0.26), put((0, 0, 1.7)), t, r=0.1), box((1.4, 0.16, 0.9), put((0, 0.66, 2.55)), t, r=0.06))
    r = rng(9)
    for i in range(5):
        x = -7 + i * 3.5
        if i != 3:
            chair(x + r.uniform(-0.2, 0.2), 3.0 + r.uniform(0, 0.25), r.uniform(-14, 14))
        if i != 1:
            chair(x + r.uniform(-0.2, 0.2), -3.0 - r.uniform(0, 0.25), 180 + r.uniform(-14, 14))
    chair(9.0, 0.2, -80)
    for i in range(9):
        p.add("card", [(224, 220, 206), (206, 198, 172)][i % 2], box((0.8, 1.1, 0.03), (r.uniform(-8, 8), r.uniform(-1.6, 1.6), 2.99 + 0.004 * i), rot(z=r.uniform(0, 360)), r=0))
    p.add("glass", (170, 190, 186), lathe([(0, 0), (0.4, 0), (0.44, 0.9), (0.2, 1.2), (0.24, 1.4), (0, 1.4)], 14, (1.4, 0.3, 2.98)), clear=0.5)


@prop("boss_desk")
def boss_desk(p):  # the chair goes at +Y
    w, d = (140, 112, 92), (132, 106, 89)
    p.add("planks", w, box((9, 4.4, 0.26), (0, 0, 3.12), r=0.06), box((8.2, 0.16, 2.6), (0, -1.6, 1.6), r=0.02))
    p.add("cloth", (44, 70, 56), box((5.2, 2.8, 0.03), (0, 0.1, 3.26), r=0))
    for s in (-1, 1):
        p.add("planks", w, box((2.4, 3.8, 2.8), (s * 3.1, 0, 1.5), r=0.04), box((2.6, 4.0, 0.3), (s * 3.1, 0, 0.15), r=0.04))
        p.add("planks", d, box((1.7, 0.1, 1.8), (s * 3.1, -1.93, 1.6), r=0.06))
        for i in range(3):
            p.add("planks", d, box((2.0, 0.1, 0.76), (s * 3.1, 1.93, 0.75 + i * 0.86), r=0.04))
            p.add("steel", (182, 154, 92), rod((s * 3.1, 1.95, 0.8 + i * 0.86), (s * 3.1, 2.12, 0.8 + i * 0.86), 0.09, 8))
    p.add("planks", d, box((2.6, 0.1, 1.8), (0, -1.71, 1.6), r=0.06))
    # Lamp, ink stand, papers
    p.add("steel", (182, 154, 92), lathe([(0, 0), (0.5, 0), (0.46, 0.12), (0.08, 0.2), (0.08, 1.4), (0, 1.4)], 16, (-3.4, -1.0, 3.25)))
    p.add("glass", (32, 92, 62), lathe([(0.2, 0.42), (0.55, 0.3), (0.72, 0), (0.66, 0), (0.5, 0.24), (0.2, 0.34)], 18, (-3.4, -1.0, 4.5)))
    p.add("card", (220, 214, 198), *[box((0.9, 1.2, 0.02), (0.2 + 0.4 * i, 0.3 - 0.2 * i, 3.28 + 0.02 * i), rot(z=18 * i - 20), r=0) for i in range(3)])
    p.add("card", (120, 48, 42), box((1.0, 1.4, 0.3), (3.0, -0.4, 3.42), rot(z=12), r=0.02))
    p.add("plastic", BLACK, box((0.9, 0.7, 0.26), (3.4, 1.1, 3.38), rot(z=-20), r=0.06), beam((2.95, 0.9, 3.62), (3.8, 1.26, 3.62), 0.2, 0.16, r=0.06))


@prop("coat_rack")
def coat_rack(p):
    for x in (-2.8, 2.8):
        p.add("steel", GREY, rod((x, 0, 0.1), (x, 0, 6.2), 0.1, 8), rod((x, -0.65, 0.1), (x, 0.65, 0.1), 0.1, 8))
    p.add("steel", GREY, rod((-2.8, 0, 6.2), (2.8, 0, 6.2), 0.08, 8), rod((-2.8, 0, 0.7), (2.8, 0, 0.7), 0.07, 8))
    r = rng(17)
    for i in range(6):
        x = -2.2 + i * 0.82
        if i == 3:
            continue
        c = [(60, 66, 74), (122, 100, 70), (74, 82, 60), None, (40, 42, 46), (130, 56, 46)][i]
        long = r.uniform(3.0, 3.9)
        p.add("cloth", c, slab([(-0.66, 0), (0.66, 0), (0.62, long - 0.5), (0.2, long), (-0.2, long), (-0.62, long - 0.5)], 0.42, (x, 0, 5.8 - long), rot(z=88 + r.uniform(-10, 10)), r=0.16))
        p.add("steel", CHROME, tube(curve([(x, 0, 5.75), (x, 0, 6.1), (x, 0.12, 6.32), (x, -0.1, 6.3)], 4), 0.03, 5))


@prop("archive_shelf")
def archive_shelf(p):
    c = (116, 126, 122)
    p.add("paint", c, box((14, 3, 0.4), (0, 0, 0.3), r=0.03), box((14, 3, 0.16), (0, 0, 7.9), r=0.02), box((13.8, 0.08, 7.4), (0, 0, 4.1), r=0))
    for x in (-6.95, -2.3, 2.3, 6.95):
        p.add("paint", c, box((0.14, 3, 7.5), (x, 0, 4.1), r=0.01))
    for i, z in enumerate((0.5, 2.35, 4.2, 6.05)):
        p.add("paint", c, box((13.8, 2.9, 0.1), (0, 0, z), r=0))
        for k in range(3):
            x = -4.62 + k * 4.62
            for s in (-1, 1):
                if (i * 3 + k + s) % 5 == 0:
                    p.add("card", (190, 162, 124), box((1.8, 1.1, 1.1), (x + 0.9, s * 0.8, z + 0.6), rot(z=8 * s), r=0.02))
                else:
                    p.add("card", (70, 66, 60), box((4.3, 1.0, 1.24), (x, s * 0.7, z + 0.67), r=0))
                    p.add("signs", NONE, card(4.3, 1.24, SIGN["files"], (x, s * 1.206, z + 0.67), None if s < 0 else rot(z=180)))
    for y in (-1, 1):
        p.add("steel", DARK, rod((-7.1, y, 3.6), (-7.1, y, 3.6 + 0.01), 0.1, 6))
    p.add("steel", CHROME, tube([(-7.2, 0.8 * math.cos(a), 4 + 0.8 * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 21)], 0.07, 7), rod((-7.25, 0, 4), (-6.95, 0, 4), 0.14, 10), rod((-7.2, -0.8, 4), (-7.2, 0.8, 4), 0.05, 6), rod((-7.2, 0, 3.2), (-7.2, 0, 4.8), 0.05, 6))


# --- Streets --------------------------------------------------------------------------


@prop("bench", "exact")
def bench(p):  # sit facing -Y
    for x in (-2.4, 2.4):
        p.add("paint", IRON, slab([(-0.85, 0), (-0.7, 0), (-0.55, 1.35), (0.55, 1.35), (0.7, 0), (0.85, 0), (0.72, 1.5), (0.98, 3.0), (0.82, 3.0), (0.55, 1.6), (-0.75, 1.6)], 0.2, (x, 0, 0), rot(z=90), r=0.04))
    p.add("planks", PINE, *[box((6, 0.34, 0.12), (0, -0.62 + i * 0.4, 1.66), r=0.03) for i in range(4)])
    p.add("planks", PINE, *[box((6, 0.12, 0.34), (0, 0.66 + i * 0.09, 2.2 + i * 0.46), rot(x=-9), r=0.03) for i in range(2)])


@prop("street_lamp", "hull")
def street_lamp(p):  # an old town lamp with two lanterns
    p.add("paint", IRON, lathe([(0, 0), (0.62, 0), (0.62, 0.5), (0.4, 0.9), (0.34, 2.8), (0.42, 3.0), (0.24, 3.3), (0.17, 17.4), (0.28, 17.6), (0.14, 18), (0.08, 21.2), (0.16, 21.5), (0, 22)], 14))
    for s in (-1, 1):
        p.add("paint", IRON, tube(curve([(0, 0, 16.4), (s * 0.9, 0, 17.0), (s * 1.6, 0, 18.4), (s * 2.1, 0, 18.7), (s * 2.3, 0, 18.3)], 6), 0.09, 8))
        p.add("glow", (255, 226, 180), lathe([(0, 0), (0.36, 0.05), (0.5, 0.5), (0.4, 0.95), (0, 1.0)], 14, (s * 2.3, 0, 16.9)), glow=True)
        p.add("paint", IRON, lathe([(0, 0.55), (0.16, 0.5), (0.72, 0.05), (0.72, 0), (0, 0)], 14, (s * 2.3, 0, 17.85)), rod((s * 2.3, 0, 16.75), (s * 2.3, 0, 16.95), 0.18, 10))


@prop("brick_wall", "exact")
def brick_wall(p):  # 24 long; its east end has come down
    c = (178, 122, 98)
    p.add("brick", c, slab([(-12, 0), (12, 0), (12, 1.6), (11.1, 1.6), (11.1, 2.4), (10.2, 2.4), (10.2, 3.6), (9.4, 3.6), (9.4, 4.4), (8.7, 4.4), (8.7, 5.6), (-12, 5.6)], 0.8, angle=20))
    for x in (-11.5, -4, 3.5):
        p.add("brick", c, box((1.3, 1.1, 5.8), (x, 0, 2.9), r=0))
        p.add("concrete", (190, 186, 178), box((1.6, 1.4, 0.3), (x, 0, 6.0), r=0.04))
    p.add("concrete", (190, 186, 178), box((6.2, 1.1, 0.24), (-7.75, 0, 5.72), r=0.04), box((6.2, 1.1, 0.24), (-0.25, 0, 5.72), r=0.04), box((4.4, 1.1, 0.24), (6.4, 0, 5.72), r=0.04))
    r = rng(2)
    for _ in range(26):
        p.add("brick", c, box((0.8, 0.4, 0.3), (11.3 + r.normal(0, 0.9) - 0.6, r.choice([-1, 1]) * abs(r.normal(0.7, 0.5)), 0.14 + r.uniform(0, 0.1)), rot(z=r.uniform(0, 180), x=r.uniform(-14, 14)), r=0.02))


@prop("bus_stop", "exact")
def bus_stop(p):  # open to -Y
    c = (56, 74, 92)
    for x in (-5.8, 5.8):
        for y in (-1.4, 2.2):
            p.add("paint", c, box((0.24, 0.24, 8.4), (x, y, 4.2), r=0.02))
    p.add("paint", c, box((12.2, 5, 0.3), (0, 0.1, 8.6), rot(x=-3), r=0.05), box((11.6, 0.2, 0.2), (0, 2.2, 1.4), r=0.02), box((11.6, 0.2, 0.2), (0, 2.2, 7.6), r=0.02))
    for i, x in enumerate((-3.85, 0, 3.85)):
        p.add("paint", c, box((0.16, 0.2, 6.2), (x + 1.92, 2.2, 4.5), r=0.02))
        if i != 1:
            p.add("glass", (184, 202, 200), box((3.7, 0.06, 6.0), (x, 2.2, 4.5), r=0), clear=0.74)
    for q in ([(-1.85, 1.5), (-0.6, 1.5), (-1.5, 3.4), (-1.85, 3.0)], [(1.85, 1.5), (1.85, 4.8), (1.2, 2.6), (0.4, 1.5)], [(-1.85, 7.5), (-1.85, 5.9), (-1.1, 6.6), (0.6, 7.5)]):
        p.add("glass", (184, 202, 200), slab(q, 0.06, (0, 2.2, 0)), clear=0.74)
    p.add("glass", (184, 202, 200), box((0.06, 3.3, 6.0), (-5.8, 0.4, 4.5), r=0), clear=0.74)
    p.add("paint", c, box((0.34, 3.4, 6.2), (5.8, 0.4, 4.5), r=0.04))
    p.add("signs", NONE, card(3.0, 5.8, SIGN["advert1"], (5.62, 0.4, 4.5), rot(z=-90)), sign("times", 1.7, 2.4, (-3.85, 2.12, 4.8)), sign("busname", 5, 0.66, (0, -2.44, 8.75)))
    p.add("planks", PINE, *[box((8, 0.36, 0.12), (0, 1.0 + i * 0.42, 1.8), r=0.03) for i in range(3)])
    for x in (-3.2, 3.2):
        p.add("paint", c, box((0.2, 1.2, 1.7), (x, 1.4, 0.86), r=0.02))


@prop("kiosk")
def kiosk(p):  # sells to -Y, its shutter half down
    c, d = (62, 88, 74), (48, 70, 60)
    p.add("paint", c, box((9.6, 6.4, 3.4), (0, 0.1, 1.7), r=0.04), box((9.6, 0.3, 8), (0, 3.1, 4), r=0.02))
    for x in (-4.7, 4.7):
        p.add("paint", c, box((0.3, 6.3, 8), (x, 0.1, 4), r=0.02))
    p.add("paint", d, *[box((1.7, 0.1, 2.5), (-3.8 + i * 1.9, -3.12, 1.7), r=0.06) for i in range(5)])
    p.add("planks", PINE, box((9.4, 1.6, 0.18), (0, -3.0, 3.5), r=0.04))
    p.add("ribbed", (150, 156, 156), box((9.1, 0.16, 2.5), (0, -2.95, 6.2), r=0))
    p.add("steel", GREY, box((9.1, 0.24, 0.2), (0, -2.95, 4.95), r=0.03))
    p.add("rubber", (30, 32, 32), box((9.0, 0.05, 4.4), (0, -1.4, 5.6), r=0))
    p.add("paint", c, box((10, 7, 0.4), (0, 0, 8.2), r=0.08), box((10, 0.4, 1.1), (0, -3.3, 8.2), r=0.04))
    p.add("ribbed", (110, 118, 116), box((9.8, 6.8, 0.2), (0, 0, 8.6), rot(x=-2), r=0.02))
    p.add("signs", NONE, sign("kiosk", 9.4, 0.96, (0, -3.51, 8.2)))
    for i in range(4):
        x = -3.4 + i * 2.2
        p.add("signs", NONE, card(1.3, 1.7, SIGN[f"paper{i}"], (x, -2.7, 3.62), rot(x=-90) @ rot(z=8 * (i - 2))))
    for s in (-1, 1):
        for i in range(3):
            p.add("signs", NONE, card(1.5, 2.0, SIGN[f"paper{(i + s) % 4}"], (s * 4.87, -1.6 + i * 1.9, 5.2), rot(z=90 * s)))


@prop("phone_box")
def phone_box(p):
    c = (158, 40, 34)
    for x in (-1.55, 1.55):
        for y in (-1.55, 1.55):
            p.add("paint", c, box((0.3, 0.3, 7.6), (x, y, 3.9), r=0.03))
    p.add("paint", c, box((3.4, 3.4, 0.4), (0, 0, 0.2), r=0.04), box((3.4, 3.4, 0.8), (0, 0, 7.8), r=0.08), box((3.0, 3.0, 0.2), (0, 0, 8.28), r=0.09))
    p.add("concrete", (140, 138, 132), box((2.9, 2.9, 0.1), (0, 0, 0.42), r=0))
    for a in (0, 90, 270):
        t = rot(z=a)
        for z in (1.6, 2.9, 4.2, 5.5):
            p.add("paint", c, box((2.9, 0.12, 0.12), t @ np.array((0, -1.6, z)), t, r=0))
        p.add("paint", c, box((0.12, 0.12, 7), t @ np.array((0, -1.6, 3.9)), t, r=0), box((2.9, 0.12, 0.9), t @ np.array((0, -1.6, 0.8)), t, r=0.02))
        p.add("glass", (186, 204, 202), box((2.9, 0.05, 6.2), t @ np.array((0, -1.58, 4.3)), t, r=0), clear=0.76)
        p.add("signs", NONE, card(3.0, 0.52, SIGN["phone"], t @ np.array((0, -1.705, 7.8)), t))
    p.add("paint", c, box((3, 0.2, 7.4), (0, 1.6, 3.9), r=0.02))
    p.add("plastic", DARK, box((1.4, 0.7, 2.0), (0, 1.2, 4.4), r=0.08), box((0.28, 0.3, 1.3), (-0.9, 0.8, 4.0), rot(y=14), r=0.09))
    p.add("steel", CHROME, box((1.0, 0.06, 0.9), (0.1, 0.83, 4.6), r=0.02))
    p.add("rubber", BLACK, tube(curve([(-0.9, 0.8, 3.4), (-0.6, 0.5, 2.6), (0, 0.6, 2.5), (0.3, 0.9, 3.4)], 6), 0.05, 6))


@prop("bus_wreck", "exact")
def bus_wreck(p):
    """A burnt-out city bus, nose to -Y, doors on its right side."""
    c, soot = (132, 92, 70), (58, 52, 48)
    W, L = 4.3, 19.6
    p.add("rust", c, box((2 * W, 2 * L, 0.4), (0, 0, 1.7), r=0.03))
    # Sides below the windows, cut open at the doors (x > 0)
    def wall(x, y0, y1, z0, z1, tone=c):
        p.add("rust", tone, box((0.24, y1 - y0, z1 - z0), (x, (y0 + y1) / 2, (z0 + z1) / 2), r=0.02))
    cuts = {1: [(-18.4, -15.0), (-1.8, 1.8)], -1: []}
    for s in (-1, 1):
        y = -L
        for a, b in cuts[s] + [(L, L)]:
            if a > y:
                # Wheel arches
                for ax in (-12.2, 11.0):
                    pass
                wall(s * W, y, a, 1.5, 5.0)
                wall(s * W, y, a, 9.4, 10.6, soot)
            y = b
        for a, b in cuts[s]:
            wall(s * W, a, b, 9.4, 10.6, soot)
        for i in range(12):
            yy = -L + 0.3 + i * (2 * L - 0.6) / 11
            if not any(a < yy < b for a, b in cuts[s]):
                p.add("rust", soot, box((0.3, 0.42, 4.6), (s * W, yy, 7.2), r=0.03))
        p.add("steel", GREY, box((0.1, 2 * L - 0.4, 0.16), (s * (W + 0.13), 0, 3.2), r=0.02)) if s < 0 else None
        for ax in (-12.2, 11.0):
            p.add("rubber", (30, 29, 28), slab([(1.95 * math.cos(t), 1.95 * math.sin(t)) for t in np.linspace(0, math.pi, 13)], 0.1, (s * (W + 0.09), ax, 1.3), rot(z=90)))
            p.add("rust", (120, 100, 88), lathe([(0, 0.3), (0.4, 0.34), (0.5, 0.12), (1.0, 0.1), (1.12, 0.36), (1.18, 0.36), (1.18, -0.5), (0, -0.5)], 20, (s * (W - 0.4), ax, 1.18), rot(y=90 * s)))
    # Roof with a burnt hole
    n = [(-W, 10.4), (-W + 0.5, 11.0), (W - 0.5, 11.0), (W, 10.4), (W, 10.2), (-W, 10.2)]
    for y0, y1 in ((-L, 3.0), (8.6, L)):
        p.add("rust", c if y0 < 0 else soot, loft([[(x, y, z) for x, z in n] for y in (y0, y1)], angle=30))
    for y in (4.4, 6.0, 7.4):
        p.add("rust", soot, box((2 * W, 0.24, 0.3), (0, y, 10.5), rot(y=2), r=0.02))
    # Front and back
    for s, y in ((-1, -L), (1, L)):
        p.add("rust", c, box((2 * W, 0.3, 3.7), (0, y, 3.3), r=0.06), box((2 * W, 0.3, 1.5), (0, y, 10.2), r=0.05))
        p.add("rubber", (40, 38, 36), box((2 * W + 0.1, 0.5, 0.8), (0, y + s * 0.2, 1.7), r=0.1))
        for x in (-W + 0.2, W - 0.2):
            p.add("rust", soot, box((0.4, 0.4, 5), (x, y, 7.4), r=0.05))
        for x in (-3.2, 3.2):
            p.add("steel", (120, 118, 114), lathe([(0.5, 0), (0.5, 0.16), (0.4, 0.16), (0.1, -0.1), (0, -0.1)], 16, (x, y + s * 0.14, 2.9), rot(x=-90 * s)))
    p.add("steel", DARK, box((0.14, 0.2, 4.8), (0, -L, 7.2), r=0.02))
    # Seat frames
    for i in range(9):
        y = -12 + i * 3.1
        for x in (-2.7, 2.7):
            if x > 0 and -4 < y < 4:
                continue
            p.add("rust", (110, 92, 82), box((2.4, 0.14, 1.9), (x, y + 0.7, 3.9), rot(x=-10), r=0.05), box((2.4, 1.3, 0.12), (x, y, 2.95), r=0.04), box((0.12, 1.2, 1.1), (x - 0.9, y, 2.4), r=0), box((0.12, 1.2, 1.1), (x + 0.9, y, 2.4), r=0))
    p.add("rust", soot, box((2.2, 1.0, 1.4), (-2.2, -L + 1.0, 2.9), r=0.06))
    p.add("rubber", BLACK, tube([(-2.2 + 0.8 * math.cos(a), -L + 1.9 + 0.3 * math.sin(a), 4.3 + 0.7 * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 19)], 0.06, 6))


@prop("police_car", "hull")
def police_car(p):
    car(p, (226, 226, 220), "plate1", False)
    for s in (-1, 1):
        p.add("paint", (28, 48, 88), box((0.05, 14.7, 0.7), (s * 2.92, 0, 2.45), r=0.01))
        p.add("signs", NONE, card(3.4, 0.68, SIGN["livery"], (s * 2.965, -0.6, 2.45), rot(z=90 * s)))
    p.add("paint", DARK, box((3.6, 0.7, 0.16), (0, 1.2, 5.24), r=0.03))
    for s in (-1, 1):
        p.add("glass", (36, 74, 168), box((1.3, 0.8, 0.5), (s * 1.2, 1.2, 5.5), r=0.12))
    p.add("plastic", (200, 200, 196), box((0.9, 0.6, 0.4), (0, 1.2, 5.46), r=0.08))


@prop("garages_row")
def garages_row(p):  # doors to -Y
    c = (186, 180, 168)
    p.add("brick", (182, 134, 108), box((42, 17.6, 8), (0, 0.2, 4), r=0))
    p.add("concrete", c, box((42.4, 18, 0.7), (0, 0, 8.6), r=0.05))
    p.add("roofing", (170, 170, 170), box((41.6, 17.2, 0.1), (0, 0, 8.98), r=0))
    for i, d in enumerate(((78, 104, 92), (116, 72, 56), (90, 100, 116))):
        x = -14 + i * 14
        p.add("concrete", c, box((0.8, 0.5, 8), (x - 5.4, -8.75, 4), r=0.03), box((0.8, 0.5, 8), (x + 5.4, -8.75, 4), r=0.03), box((11.6, 0.5, 0.9), (x, -8.75, 7.8), r=0.03))
        for s in (-1, 1):
            tilt = rot(z=-7) if (i, s) == (1, 1) else rot()
            at = np.array((x + s * 2.5, -8.75, 3.7)) + ((0, -0.35, 0) if (i, s) == (1, 1) else (0, 0, 0))
            p.add("planks", d, box((4.9, 0.24, 7.3), at, tilt, r=0.02))
            for z in (1.2, 6.2):
                p.add("steel", DARK, box((3.4, 0.08, 0.26), at + tilt @ np.array((s * 0.6, -0.15, z - 3.7)), tilt, r=0.02))
        p.add("steel", GREY, box((1.0, 0.16, 0.24), (x, -8.95, 3.6), r=0.03), box((0.36, 0.2, 0.44), (x + 0.1, -9.02, 3.3), r=0.05))


@prop("garden_shed")
def garden_shed(p):  # door at -Y
    c = (142, 112, 80)
    p.add("planks", c, box((8, 7, 6.2), (0, 0, 3.1), r=0), slab([(-4, 0), (4, 0), (0, 1.9)], 7, (0, 0, 6.2)))
    for x in np.linspace(-4, 4, 9):
        for y in (-3.52, 3.52):
            p.add("planks", tuple(int(v * 0.86) for v in c), box((0.14, 0.08, 6.2), (x, y, 3.1), r=0))
    for s in (-1, 1):
        p.add("roofing", (120, 126, 120), beam((s * 4.6, 0, 5.85), (0, 0, 8.05), 8, 0.2, r=0.02))
    p.add("planks", (173, 150, 123), box((2.9, 0.16, 5.5), (0.6, -3.62, 2.95), r=0.02), box((2.9, 0.1, 0.4), (0.6, -3.72, 1.2), r=0.02), box((2.9, 0.1, 0.4), (0.6, -3.72, 4.7), r=0.02), beam((-0.7, -3.72, 1.3), (1.9, -3.72, 4.6), 0.1, 0.4))
    p.add("steel", DARK, box((0.7, 0.1, 0.16), (-0.6, -3.76, 3.0), r=0.02))
    p.add("glass", (100, 112, 108), box((1.3, 0.08, 1.3), (-2.6, -3.58, 4.2), r=0))
    p.add("planks", (173, 150, 123), box((1.6, 0.1, 0.16), (-2.6, -3.62, 4.9), r=0), box((1.6, 0.1, 0.16), (-2.6, -3.62, 3.5), r=0), box((0.1, 0.1, 1.4), (-2.6, -3.64, 4.2), r=0))


@prop("substation")
def substation(p):
    p.add("brick", (184, 172, 152), box((15.6, 11.6, 8.6), (0, 0, 4.3), r=0))
    p.add("concrete", (176, 174, 168), box((16, 12, 0.8), (0, 0, 9.0), r=0.05), box((15.8, 11.8, 0.7), (0, 0, 0.35), r=0.03))
    p.add("roofing", (170, 170, 170), box((15, 11, 0.4), (0, 0, 9.5), r=0.04))
    for s in (-1, 1):
        p.add("paint", (74, 92, 86), box((3.2, 0.2, 7), (-3.4 + s * 1.65, -5.85, 3.9), r=0.03))
        for i in range(6):
            p.add("paint", (60, 76, 70), beam((-3.4 + s * 1.65 - 1.2, -5.98, 1.3 + i * 0.4), (-3.4 + s * 1.65 + 1.2, -5.98, 1.3 + i * 0.4), 0.18, 0.1))
    p.add("steel", CHROME, box((0.2, 0.2, 0.9), (-3.2, -6.0, 3.8), r=0.03))
    p.add("signs", NONE, sign("danger", 2.9, 0.4, (-5.05, -5.96, 5.6)))
    for x in (2.6, 5.4):
        p.add("rubber", (40, 42, 42), box((2.2, 0.1, 2.0), (x, -5.81, 6.2), r=0))
        p.add("paint", (112, 120, 116), *[beam((x - 1.1, -5.92, 5.4 + k * 0.4), (x + 1.1, -5.92, 5.4 + k * 0.4), 0.26, 0.08) for k in range(5)])
    for x in (-5, 0, 5):
        p.add("plastic", (116, 74, 56), lathe([(0, 0), (0.2, 0), (0.2, 0.2), (0.42, 0.3), (0.2, 0.4), (0.4, 0.5), (0.2, 0.6), (0.14, 0.9), (0, 0.9)], 10, (x, 2, 9.7)))


@prop("monument", "exact")
def monument(p):
    """A worker with a hammer on a stone plinth."""
    st, br = (178, 172, 160), (86, 110, 96)
    p.add("concrete", st, box((12, 12, 0.7), (0, 0, 0.35), r=0.06), box((9.6, 9.6, 0.7), (0, 0, 1.05), r=0.06), box((7.2, 7.2, 0.7), (0, 0, 1.75), r=0.06))
    ring = lambda k, z: [(x * k, y * k, z) for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    p.add("concrete", st, loft([ring(2.7, 2.1), ring(2.4, 8.6)], angle=20), box((5.6, 5.6, 0.6), (0, 0, 8.8), r=0.08), box((5.2, 5.2, 0.4), (0, 0, 2.3), r=0.06))
    p.add("steel", (150, 124, 76), box((3.2, 0.1, 1.7), (0, -2.62, 5.6), rot(x=-2.6), r=0.03))
    p.add("signs", NONE, card(3.0, 0.4, SIGN["townhall"], (0, -2.7, 5.9), rot(x=-2.6)))
    z = 9.1
    lim = lambda a, b, r0, r1: p.add("steel", br, rod(np.add(a, (0, 0, z)), np.add(b, (0, 0, z)), r0, 12, r=0.05, end=r1))
    for s, y in ((-1, 0.4), (1, -0.5)):  # legs and boots
        p.add("steel", br, box((0.95, 1.7, 0.6), (s * 0.8, y - 0.2, z + 0.3), r=0.2))
        lim((s * 0.8, y, 0.4), (s * 0.7, y * 0.4, 2.6), 0.5, 0.56)
        lim((s * 0.7, y * 0.4, 2.5), (s * 0.52, 0, 4.9), 0.56, 0.74)
    body = [(0.95, 0.65, 4.6), (1.05, 0.72, 5.4), (1.0, 0.66, 6.2), (1.35, 0.8, 7.4), (1.4, 0.72, 8.0), (0.5, 0.45, 8.6)]
    p.add("steel", br, loft([[(a * math.cos(t), b * math.sin(t), z + h) for t in np.linspace(0, 2 * math.pi, 18, endpoint=False)] for a, b, h in body], angle=60))
    p.add("steel", br, loft([[(a * math.cos(t), a * 0.7 * math.sin(t), z + h) for t in np.linspace(0, 2 * math.pi, 18, endpoint=False)] for a, h in ((1.18, 5.0), (1.5, 3.4), (1.44, 3.36), (1.1, 4.9))], angle=60))
    p.add("steel", br, lathe([(0, 0), (0.4, 0), (0.42, 0.3), (0.62, 0.7), (0.66, 1.15), (0.5, 1.6), (0, 1.75)], 16, (0, -0.05, z + 8.5)), lathe([(0, 0.4), (0.6, 0.36), (0.74, 0.1), (0.7, 0), (0, 0)], 16, (0, -0.12, z + 9.85), rot(x=-6)))
    lim((1.35, 0, 7.6), (2.0, -0.5, 5.8), 0.4, 0.34)
    lim((2.0, -0.5, 5.9), (1.5, -1.7, 5.4), 0.34, 0.26)
    lim((-1.35, 0, 7.6), (-2.1, 0.1, 5.9), 0.4, 0.34)
    lim((-2.1, 0.1, 6.0), (-2.15, -0.7, 4.6), 0.34, 0.26)
    p.add("steel", br, rod((1.5, -1.8, z + 2.2), (1.5, -1.5, z + 8.4), 0.13, 10), box((0.8, 2.2, 0.9), (1.5, -1.5, z + 8.5), rot(x=-3), r=0.1))


@prop("army_tent", "exact")
def army_tent(p):
    """Ridge along X, its south side rolled up."""
    c = (104, 110, 82)
    wl, ridge = 5.0, 9.0
    p.add("cloth", c, slab([(-6, wl), (0, ridge), (6, wl), (6, wl - 0.12), (0, ridge - 0.14), (-6, wl - 0.12)], 16, (0, 0, 0), rot(z=90)))
    p.add("cloth", c, box((16, 0.1, wl), (0, 5.9, wl / 2), r=0))
    for x, cut in ((-7.95, False), (7.95, True)):
        out = [(-5.9, 0), (-1.8, 0), (0, 6.4), (1.8, 0), (5.9, 0), (5.9, wl), (0, ridge - 0.1), (-5.9, wl)] if cut else [(-5.9, 0), (5.9, 0), (5.9, wl), (0, ridge - 0.1), (-5.9, wl)]
        p.add("cloth", c, slab(out, 0.1, (x, 0, 0), rot(z=90)))
    p.add("cloth", (92, 98, 72), rod((-7.9, -6.0, wl - 0.2), (7.9, -6.0, wl - 0.2), 0.34, 12))
    for x in (-7.6, 0, 7.6):
        p.add("planks", PINE, rod((x, -5.8, 0), (x, -5.8, wl), 0.13, 8))
        p.add("cloth", (60, 62, 48), box((0.2, 0.8, 0.8), (x + 0.6 if x < 7 else x - 0.6, -6.0, wl - 0.2), r=0.05))
    p.add("planks", PINE, rod((-7.6, 0, 0), (-7.6, 0, ridge - 0.3), 0.16, 8), rod((0, 0, 0), (0, 0, ridge - 0.3), 0.16, 8), rod((-7.8, 0, ridge - 0.25), (7.8, 0, ridge - 0.25), 0.12, 8))
    p.add("planks", (166, 148, 122), box((6.4, 2.6, 0.16), (-3.4, 3.8, 2.7), r=0.02), *[box((0.16, 2.4, 2.6), (x, 3.8, 1.3), r=0) for x in (-6.2, -0.6)])
    p.add("card", (190, 166, 130), box((1.4, 1.2, 0.9), (-5, 3.8, 3.25), rot(z=10), r=0.02))
    p.add("signs", NONE, card(5, 0.8, SIGN["tent"], (0, -6.03, 6.05), rot(x=-56)).move((0, 0.75, -0.02)))


@prop("water_tower", "exact")
def water_tower(p):
    """The town's landmark: a steel tank on six legs, 120 studs up."""
    c, leg = (168, 178, 172), (112, 122, 118)
    R0, R1, top = 14, 9.6, 84
    at = lambda i, t: np.array((math.cos(i * math.pi / 3) * (R0 + (R1 - R0) * t), math.sin(i * math.pi / 3) * (R0 + (R1 - R0) * t), top * t))
    for i in range(6):
        p.add("paint", leg, rod(at(i, 0), at(i, 1), 0.8, 12, end=0.62))
        p.add("concrete", (176, 172, 164), box((3.4, 3.4, 1.4), np.array(at(i, 0)) + (0, 0, 0.5), rot(z=60 * i), r=0.1))
        for k in range(4):
            a, b = 0.02 + k * 0.245, 0.02 + (k + 1) * 0.245
            p.add("paint", leg, rod(at(i, b), at(i + 1, b), 0.26, 8))
            p.add("steel", leg, rod(at(i, a), at(i + 1, b), 0.1, 6), rod(at(i + 1, a), at(i, b), 0.1, 6))
    p.add("paint", leg, rod((0, 0, 0), (0, 0, 88), 1.5, 18))
    p.add("concrete", (176, 172, 164), box((6, 6, 1.6), (0, 0, 0.6), r=0.1))
    p.add("paint", c, lathe([(0, 82), (4, 82.6), (8, 84.4), (11, 87.4), (12.2, 90), (12.2, 108), (12.5, 108.4), (12.5, 109), (6, 114.6), (1.6, 117.2), (1.6, 118.6), (0, 119.6)], 36, angle=30))
    for z in (93, 98, 103):
        p.add("paint", (150, 160, 154), lathe([(12.2, z - 0.2), (12.36, z - 0.16), (12.36, z + 0.16), (12.2, z + 0.2)], 36))
    # Walkway with a rail round the tank, a ladder up one leg
    p.add("steel", leg, lathe([(12, 89.6), (15, 89.6), (15, 89.9), (12, 89.9)], 36))
    for z in (91.4, 93.2):
        p.add("steel", leg, tube([(14.9 * math.cos(a), 14.9 * math.sin(a), z) for a in np.linspace(0, 2 * math.pi, 37)], 0.09, 6))
    for i in range(24):
        a = i * math.pi / 12
        p.add("steel", leg, rod((14.9 * math.cos(a), 14.9 * math.sin(a), 89.8), (14.9 * math.cos(a), 14.9 * math.sin(a), 93.2), 0.07, 5))
    a, b = at(4, 0.03) * (1.09, 1.09, 1), at(4, 1.06) * (1.14, 1.14, 1)
    side = np.array((math.cos(4 * math.pi / 3 + math.pi / 2), math.sin(4 * math.pi / 3 + math.pi / 2), 0)) * 0.7
    p.add("steel", leg, rod(a + side, b + side, 0.08, 5), rod(a - side, b - side, 0.08, 5))
    for k in range(1, 56):
        q = a + (b - a) * k / 56
        p.add("steel", leg, rod(q - side, q + side, 0.05, 4))
    p.add("glow", (220, 40, 30), lathe([(0, 0), (0.4, 0), (0.4, 0.5), (0, 0.8)], 10, (0, 0, 119.4)), glow=True)


# --- Signs on the houses, hung on a wall at +Y, origin at their middle ------------------

HOUSE_SIGNS = {
    "pharmacy": (18, 1.95), "hotel": (17, 2.0), "grocer": (15.6, 2.0), "hardware": (20, 2.0), "police": (8.3, 2.0),
    "cafe": (11.7, 2.0), "laundry": (11.7, 2.0), "townhall": (19, 1.6),
    "timber": (22, 2.7), "quarantine": (16, 1.96), "restricted": (7.6, 1.0),
}
for _name, (_w, _h) in HOUSE_SIGNS.items():

    def _sign(p, name=_name, w=_w, h=_h):
        p.add("paint", (52, 54, 54), box((w + 0.3, 0.4, h + 0.3), (0, -0.2, 0), r=0.05))
        p.add("signs", NONE, sign(name, w, h, (0, -0.405, 0)))

    prop(f"sign_{_name}", "none")(_sign)

for _i in range(4):

    def _block(p, i=_i):
        p.add("paint", (30, 46, 72), box((3.1, 0.14, 3.1), (0, -0.07, 0), r=0.03))
        p.add("signs", NONE, sign(f"block{i}", 3.0, 3.0, (0, -0.145, 0)))

    prop(f"sign_block_{'abcd'[_i]}", "none")(_block)


@prop("sign_hotel_tall", "none")
def sign_hotel_tall(p):  # sticks out from the wall, read from both sides
    p.add("paint", (92, 34, 34), box((0.6, 3, 11), (0, -2.2, 0), r=0.06))
    for z in (-4, 4):
        p.add("steel", DARK, rod((0, 0, z), (0, -1, z), 0.12, 8))
    for s in (-1, 1):
        t = rot(z=90 * s) @ rot(y=90 * 1)
        p.add("signs", NONE, card(10.6, 2.8, SIGN["hotel_tall"], (s * 0.305, -2.2, 0), t))


@prop("awning", "none")
def awning(p):  # striped cloth over a shop window, 10 wide, wall at +Y
    for i in range(10):
        c = (188, 60, 46) if i % 2 else (222, 214, 196)
        x = -4.5 + i
        p.add("cloth", c, loft([[(x + dx, 0, 2.4), (x + dx, -4, 0.7), (x + dx, -4.04, -0.1), (x + dx, -3.98, -0.1), (x + dx, -3.92, 0.6), (x + dx, 0, 2.3)] for dx in (-0.5, 0.5)], angle=20))
    for x in (-4.9, 4.9):
        p.add("steel", DARK, rod((x, 0, 0.4), (x, -3.9, 0.7), 0.06, 6))
