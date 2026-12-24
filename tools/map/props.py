"""Every prop on the map, built from the shapes in kit.py.

Sizes are studs and fit a 5.5 stud tall operator. A prop's front faces -Y and
its origin is on the floor in the middle, unless its note says otherwise.
"""
import json
import math
import os
from pathlib import Path

import numpy as np

from kit import Prop, Shape, beam, box, card, curve, lathe, loft, rod, rot, slab, tube, unit

PICTURES = Path(os.environ.get("MAP_PICTURES", "mapout/pic"))
LABEL = json.loads((PICTURES / "labels.json").read_text())

TEAL, CREAM, ORANGE = (30, 92, 85), (224, 216, 194), (206, 108, 40)
WHITE, GREY, DARK, BLACK = (214, 214, 208), (138, 141, 142), (62, 65, 67), (34, 35, 36)
CHROME, RED, BLUE, WOOD = (196, 200, 203), (158, 44, 34), (44, 78, 118), (150, 116, 78)
YELLOW, GREEN = (212, 164, 44), (58, 88, 62)
NONE = (255, 255, 255)

PROPS = {}


def prop(id, collide="box"):
    def add(make):
        p = Prop(id, collide)
        make(p)
        PROPS[id] = p
        return make
    return add


def label(name, w, h, at, turn=None):
    return card(w, h, LABEL[name], at, turn)


def rng(seed):
    return np.random.default_rng(seed)


# --- Forecourt -------------------------------------------------------------


@prop("fuel_pump")
def fuel_pump(p):
    p.add("concrete", (176, 174, 168), box((4.2, 2.6, 0.5), (0, 0, 0.25), r=0.08))
    p.add("paint", CREAM, box((3.3, 1.7, 3.1), (0, 0, 2.05), r=0.1))
    p.add("paint", TEAL, box((3.5, 1.84, 0.5), (0, 0, 0.75), r=0.05), box((3.5, 1.84, 0.62), (0, 0, 5.95), r=0.1))
    p.add("paint", DARK, box((3.1, 1.5, 2.2), (0, 0, 4.6), r=0.06))
    p.add("paint", GREY, box((0.18, 1.72, 2.1), (-1.6, 0, 4.6)), box((0.18, 1.72, 2.1), (1.6, 0, 4.6)))
    for s in (-1, 1):
        turn = rot(z=0 if s < 0 else 180)
        p.add("labels", NONE, label("pump", 1.5, 2.1, (0, s * 0.765, 4.6), turn))
        for i in range(4):  # nozzle holsters along the lower half
            x = -1.14 + i * 0.76
            c = [GREEN, BLUE, BLACK, ORANGE][i]
            p.add("rubber", BLACK, box((0.56, 0.24, 1.5), (x, s * 0.92, 2.5), r=0.05))
            p.add("plastic", c, box((0.44, 0.3, 0.52), (x, s * 1.1, 2.74), rot(x=s * 14), r=0.09))
            p.add("steel", CHROME, rod((x, s * 1.08, 2.55), (x, s * 0.98, 1.85), 0.075, 8, end=0.06))
            hose = curve([(x, s * 1.16, 3.0), (x, s * 1.42, 3.05), (x + 0.1, s * 1.52, 2.2), (x + 0.14, s * 1.4, 1.2),
                          (x + 0.2, s * 1.28, 1.5), (x + 0.22, s * 1.0, 3.4), (x + 0.22, s * 0.86, 3.62)], 5)
            p.add("rubber", (44, 44, 46), tube(hose, 0.07, 7))
    p.add("paint", CREAM, rod((1.35, 0, 6.2), (1.35, 0, 6.5), 0.1, 10), box((0.7, 0.5, 0.2), (1.35, 0, 6.55), r=0.08))


@prop("pump_bollard", "hull")
def pump_bollard(p):
    p.add("paint", YELLOW, rod((0, 0, 0), (0, 0, 3.1), 0.3, 16, r=0.1))
    for z in (1.5, 2.3):
        p.add("paint", BLACK, rod((0, 0, z), (0, 0, z + 0.4), 0.306, 16))
    p.add("steel", GREY, rod((0, 0, 0), (0, 0, 0.08), 0.52, 12))


@prop("price_sign", "exact")
def price_sign(p):
    p.add("concrete", (170, 168, 162), box((7, 3, 0.7), (0, 0, 0.35), r=0.1))
    for x in (-2.5, 2.5):
        p.add("paint", GREY, box((0.55, 0.9, 21), (x, 0, 11), r=0.05))
    p.add("paint", TEAL, box((6.2, 1.2, 13.2), (0, 0, 15.2), r=0.14))
    for s, a in ((-1, 0), (1, 180)):
        p.add("labels", NONE, label("price", 5.9, 12.7, (0, s * 0.605, 15.2), rot(z=a)))
    for z in (3.2, 6.2):
        p.add("paint", GREY, box((4.6, 0.3, 0.3), (0, 0, z)))


@prop("canopy_light", "none")
def canopy_light(p):  # origin at the ceiling, hangs down
    p.add("paint", WHITE, box((3.4, 3.4, 0.3), (0, 0, -0.13), r=0.06))
    p.add("glow", (255, 244, 222), box((2.8, 2.8, 0.06), (0, 0, -0.29), r=0.02), glow=True)


@prop("air_unit")
def air_unit(p):
    p.add("paint", TEAL, box((1.5, 1.1, 4.4), (0, 0, 2.2), r=0.1))
    p.add("paint", CREAM, box((1.2, 0.1, 1.2), (0, -0.55, 3.4), r=0.03))
    p.add("paint", DARK, rod((0, -0.6, 3.45), (0, -0.66, 3.45), 0.42, 20))
    p.add("labels", NONE, label("clock", 0.7, 0.7, (0, -0.665, 3.45)))
    loop = [(0.75 * math.cos(a) * 0.62, -0.7 - 0.01 * i, 1.75 + 0.62 * math.sin(a)) for i, a in enumerate(np.linspace(0, 4 * math.pi, 44))]
    p.add("rubber", ORANGE, tube(loop, 0.06, 6))
    p.add("steel", CHROME, rod((0, -0.5, 2.36), (0, -0.95, 2.36), 0.07, 8))


@prop("gas_cage")
def gas_cage(p):
    w, d, h = 6.6, 2.7, 5.4
    for x in (-w / 2, 0, w / 2):
        for y in (-d / 2, d / 2):
            p.add("steel", GREY, box((0.18, 0.18, h), (x, y, h / 2), r=0.02))
    for z in (0.3, h / 2, h):
        for y in (-d / 2, d / 2):
            p.add("steel", GREY, box((w, 0.14, 0.14), (0, y, z), r=0.02))
        for x in (-w / 2, w / 2):
            p.add("steel", GREY, box((0.14, d, 0.14), (x, 0, z), r=0.02))
    p.add("steel", GREY, box((w, d, 0.08), (0, 0, 0.3), r=0), box((w + 0.3, d + 0.3, 0.1), (0, 0, h + 0.06), rot(x=3), r=0.02))
    for i in range(1, 22):
        x = -w / 2 + i * w / 22
        p.add("steel", GREY, rod((x, -d / 2, 0.3), (x, -d / 2, h), 0.028, 5))
    for z in (h / 2 + 0.05, 0.36):
        for i in range(5):
            for j in range(2):
                if (i + j * 2 + int(z)) % 5 == 4:
                    continue
                at = (-2.6 + i * 1.3, -0.6 + j * 1.2, z)
                c = [ORANGE, (74, 104, 128), ORANGE][(i + j) % 3]
                p.add("paint", c, lathe([(0, 0.12), (0.4, 0.12), (0.52, 0.32), (0.52, 1.32), (0.36, 1.58), (0, 1.62)], 14, at))
                p.add("paint", DARK, rod(np.add(at, (0, 0, 0)), np.add(at, (0, 0, 0.15)), 0.42, 12))
                p.add("paint", GREY, *[beam(np.add(at, (0.3 * math.cos(a), 0.3 * math.sin(a), 1.5)), np.add(at, (0.32 * math.cos(a), 0.32 * math.sin(a), 1.98)), 0.1, 0.06) for a in (0, 2.1, 4.2)])
                p.add("steel", (170, 144, 80), rod(np.add(at, (0, 0, 1.6)), np.add(at, (0, 0, 1.85)), 0.09, 8))
    p.add("labels", NONE, label("flammable", 1.1, 1.1, (-1.65, -d / 2 - 0.05, 4.1)), label("nosmoking", 1.1, 1.1, (1.65, -d / 2 - 0.05, 4.1)))


@prop("ice_chest")
def ice_chest(p):
    p.add("paint", WHITE, box((5.6, 2.6, 3.5), (0, 0, 1.95), r=0.12))
    p.add("rubber", BLACK, box((5.4, 2.4, 0.3), (0, 0, 0.15)))
    p.add("plastic", BLUE, box((5.66, 2.66, 0.5), (0, 0, 3.6), r=0.1))
    for x in (-1.36, 1.36):
        p.add("plastic", (184, 200, 208), box((2.5, 2.3, 0.14), (x, 0, 3.9), r=0.04))
        p.add("plastic", BLUE, box((0.9, 0.14, 0.12), (x, -1.0, 4.02), r=0.03))
    p.add("labels", NONE, label("fridge", 4.6, 0.72, (0, -1.31, 2.4)))


@prop("bin")
def litter_bin(p):
    p.add("paint", TEAL, box((1.6, 1.5, 3.0), (0, 0, 1.6), r=0.1), box((1.75, 1.65, 0.25), (0, 0, 3.75), r=0.08))
    p.add("paint", DARK, box((1.4, 1.3, 0.6), (0, 0, 3.35), r=0.02), box((1.3, 1.2, 0.16), (0, 0, 0.08)))
    for x in (-0.7, 0.7):
        p.add("paint", TEAL, box((0.2, 1.5, 0.6), (x, 0, 3.35), r=0.03))


@prop("dumpster")
def dumpster(p):
    c = (62, 92, 74)
    side = [(-1.9, 0.7), (1.7, 0.7), (2.0, 3.7), (-1.7, 4.5), (-2.0, 4.4)]
    p.add("paint", c, slab([(y, z) for y, z in side], 6.4, (0, 0, 0), rot(z=90), r=0.05))
    for x in np.linspace(-2.7, 2.7, 5):
        p.add("paint", c, slab([(-2.06, 0.9), (1.84, 0.9), (2.12, 3.6), (-1.85, 4.35), (-2.12, 4.2)], 0.22, (x, 0, 0), rot(z=90), r=0.03))
    p.add("paint", c, box((6.9, 0.3, 0.34), (0, -1.98, 4.3), r=0.05), box((6.9, 0.3, 0.34), (0, 1.96, 3.6), r=0.05))
    for x in (-1.62, 1.62):
        p.add("plastic", (44, 48, 46), beam((x, -2.05, 4.62), (x, 2.05, 3.86), 3.1, 0.12, r=0.04))
        for k in (-0.9, 0, 0.9):
            p.add("plastic", (44, 48, 46), beam((x + k, -1.9, 4.7), (x + k, 1.9, 3.94), 0.2, 0.1, r=0.03))
    for x in (-3.4, 3.4):
        p.add("steel", GREY, box((0.4, 1.3, 0.35), (x, 0, 2.9), r=0.05))
    for x in (-2.7, 2.7):
        for y in (-1.35, 1.35):
            p.add("steel", GREY, box((0.45, 0.45, 0.35), (x, y, 0.6), r=0.03))
            p.add("rubber", BLACK, rod((x - 0.13, y, 0.32), (x + 0.13, y, 0.32), 0.32, 14, r=0.05))


@prop("floor_light", "none")
def floor_light(p):
    p.add("steel", GREY, rod((0, 0, 0), (0, 0, 0.1), 0.3))


@prop("lamp_post", "hull")
def lamp_post(p):  # the arm reaches out over -Y
    p.add("concrete", (164, 162, 156), rod((0, 0, 0), (0, 0, 0.8), 0.8, 12, r=0.06))
    p.add("steel", GREY, rod((0, 0, 0.7), (0, 0, 24), 0.34, 14, end=0.2), tube(curve([(0, 0, 23.8), (0, -0.4, 25.2), (0, -2.0, 26), (0, -4.6, 26.3)], 6), 0.17, 10))
    p.add("paint", DARK, loft([[(x * w, y, 26.32 + z * h) for x, z in ((-1, -0.4), (1, -0.4), (0.8, 0.7), (-0.8, 0.7))] for y, w, h in ((-4.2, 0.3, 0.2), (-5, 0.55, 0.3), (-6.6, 0.55, 0.26), (-7.2, 0.35, 0.14))]))
    p.add("glow", (255, 226, 180), box((0.75, 1.7, 0.08), (0, -5.75, 26.17), r=0.02), glow=True)
    p.add("steel", GREY, box((0.34, 0.1, 1.1), (0, -0.33, 3.0), r=0.02))


@prop("power_pole", "hull")
def power_pole(p):  # wires run along Y
    p.add("bark", (170, 160, 150), rod((0, 0, 0), (0, 0, 34), 0.62, 14, end=0.42))
    p.add("planks", (120, 104, 88), box((8.4, 0.5, 0.6), (0, -0.52, 31.6), r=0.04), box((6.2, 0.5, 0.6), (0, -0.52, 28.4), r=0.04))
    for a, b in (((-2.6, -0.5, 31.4), (0, -0.5, 29.6)), ((2.6, -0.5, 31.4), (0, -0.5, 29.6))):
        p.add("steel", GREY, beam(a, b, 0.14, 0.14))
    for z, xs in ((31.9, (-3.8, -1.7, 1.7, 3.8)), (28.7, (-2.7, 2.7))):
        for x in xs:
            p.add("plastic", (116, 74, 56), lathe([(0, 0), (0.1, 0), (0.1, 0.25), (0.28, 0.32), (0.28, 0.42), (0.16, 0.5), (0.24, 0.56), (0.24, 0.66), (0.1, 0.8), (0, 0.82)], 10, (x, -0.52, z)))
    p.add("paint", (128, 134, 132), rod((0, 1.15, 23.0), (0, 1.15, 26), 0.85, 16, r=0.1))
    p.add("steel", GREY, box((0.4, 0.9, 0.3), (0, 0.5, 25.2)), box((0.4, 0.9, 0.3), (0, 0.5, 23.7)))


@prop("wire_60", "none")
def wire_60(p):  # six wires sagging along Y from pole to pole, 60 studs apart
    for z, xs in ((32.7, (-3.8, -1.7, 1.7, 3.8)), (29.5, (-2.7, 2.7))):
        for x in xs:
            t = np.linspace(-1, 1, 9)
            p.add("rubber", BLACK, tube(np.stack([0 * t + x, 30 * t - 0.52, z - 1.7 * (1 - t * t)], 1), 0.05, 4))


@prop("guard_rail", "box")
def guard_rail(p):  # 12 studs long, along X, face to -Y
    prof = [(-0.5, 0.05), (-0.36, 0.05), (-0.2, -0.18), (-0.08, -0.18), (0, 0.02), (0.08, 0.02), (0.2, -0.18), (0.34, -0.18), (0.5, 0.05)]
    ring = [(y, z) for z, y in prof] + [(y + 0.05, z) for z, y in reversed(prof)]
    p.add("steel", GREY, loft([[(x, y - 0.25, 2.1 + z) for y, z in ring] for x in (-6, 6)], angle=50))
    for x in (-4, 0, 4):
        p.add("steel", GREY, box((0.2, 0.42, 2.6), (x, 0.1, 1.3), r=0.02))


@prop("concrete_barrier", "exact")
def concrete_barrier(p):
    half = [(1.05, 0), (1.05, 0.35), (0.62, 1.1), (0.36, 3.3)]
    p.add("concrete", (190, 187, 180), slab([(-x, z) for x, z in half[::-1]][::-1] + half[::-1], 8, (0, 0, 0), rot(z=90), r=0.05))
    for x in (-3.4, 3.4):
        p.add("rust", (170, 170, 170), tube(curve([(x - 0.4, 0, 3.2), (x - 0.3, 0, 3.7), (x + 0.3, 0, 3.7), (x + 0.4, 0, 3.2)], 5), 0.06, 6))


@prop("cone", "hull")
def cone(p):
    p.add("rubber", BLACK, box((1.5, 1.5, 0.14), (0, 0, 0.07), r=0.04))
    prof = lambda a, b: [(0.56 - 0.47 * a, 0.14 + 2.4 * a), (0.56 - 0.47 * b, 0.14 + 2.4 * b)]
    p.add("plastic", (214, 82, 36), lathe(prof(0, 0.38), 18), lathe(prof(0.55, 0.7), 18), lathe(prof(0.85, 1) + [(0, 2.54)], 18))
    p.add("plastic", WHITE, lathe(prof(0.38, 0.55), 18), lathe(prof(0.7, 0.85), 18))


@prop("town_sign", "box")
def town_sign(p):
    for x in (-2.6, 2.6):
        p.add("steel", GREY, rod((x, 0.12, 0), (x, 0.12, 8), 0.13, 10))
    p.add("steel", GREY, box((7.4, 0.12, 2.4), (0, 0, 6.6), r=0.03))
    p.add("labels", NONE, label("town", 7.3, 2.3, (0, -0.064, 6.6)))


@prop("speed_sign", "hull")
def speed_sign(p):
    p.add("steel", GREY, rod((0, 0.1, 0), (0, 0.1, 8.4), 0.13, 10), rod((0, 0.02, 7.4), (0, -0.03, 7.4), 1.1, 28))
    n, uv = 28, LABEL["speed"]
    disc = card(2.2, 2.2, uv, (0, -0.036, 7.4))
    a = np.linspace(0, 2 * math.pi, n, endpoint=False)
    disc.v = np.stack([1.08 * np.cos(a), 0 * a - 0.036, 7.4 + 1.08 * np.sin(a)], 1)
    disc.f = [list(range(n))]
    disc.n = [np.tile((0.0, -1.0, 0.0), (n, 1))]
    disc.uv = [np.stack([uv[0] + (uv[2] - uv[0]) * (0.5 + 0.49 * np.cos(a)), uv[1] + (uv[3] - uv[1]) * (0.5 + 0.49 * np.sin(a))], 1)]
    p.add("labels", NONE, disc)


# --- Fences ----------------------------------------------------------------


@prop("mesh_fence", "box")
def mesh_fence(p):  # 10 studs along X; the netting is a see-through picture
    for x in (-5, 5):
        p.add("steel", GREY, rod((x, 0, 0), (x, 0, 7.6), 0.14, 10, r=0.04))
    p.add("steel", GREY, rod((-5, 0, 7.3), (5, 0, 7.3), 0.08, 8), rod((-5, 0, 0.3), (5, 0, 0.3), 0.05, 6))
    p.add("netting", (178, 182, 184), card(10, 7, (0, 0, 10, 7), (0, 0, 3.8), both=True))


# --- Cars ------------------------------------------------------------------


def wheel(p, x, y, z=1.08, r=1.08, side=1, flat=0.0):
    turn = rot(y=90) if side > 0 else rot(y=-90)
    tyre = [(0.66, 0.0), (0.7, 0.36), (0.98, 0.4), (1.05, 0.34), (r, 0.2), (r, -0.2), (1.05, -0.34), (0.98, -0.4), (0.66, -0.38)]
    p.add("rubber", BLACK, lathe(tyre, 26, (x, y, z), turn, angle=40))
    p.add("steel", (170, 172, 174), lathe([(0, 0.2), (0.16, 0.24), (0.2, 0.18), (0.42, 0.13), (0.56, 0.22), (0.68, 0.3), (0.68, 0.0)], 26, (x, y, z), turn))
    for k in range(10):
        a = k * math.pi / 5
        s = 1 if side > 0 else -1
        p.add("paint", BLACK, rod((x + s * 0.14, y + 0.46 * math.cos(a), z + 0.46 * math.sin(a)), (x + s * 0.19, y + 0.46 * math.cos(a), z + 0.46 * math.sin(a)), 0.065, 6))


def arch(cx, r, a0=0.0, a1=180.0, n=11, cz=1.08):
    return [(cx + r * math.cos(math.radians(a)), cz + r * math.sin(math.radians(a))) for a in np.linspace(a0, a1, n)]


def car(p, colour, plate, estate):
    """A plain square 1980s family car, nose to -Y. 15.2 long, 5.8 wide."""
    W = 2.9
    f, b = -4.7, 4.45  # axles
    # Lower body, drawn from the side as (y, z).
    body = [(-7.45, 0.95), (-7.55, 1.3), (-7.5, 2.55), (-7.3, 2.82), (-2.95, 3.12), (7.05, 3.16), (7.42, 3.0), (7.5, 1.35), (7.35, 0.95)]
    under = [(b + 1.3, 0.8)] + arch(b, 1.3)[1:-1] + [(b - 1.3, 0.72), (f + 1.3, 0.72)] + arch(f, 1.3)[1:-1] + [(f - 1.3, 0.8)]
    # Turn so the outline's x runs along the car.
    p.add("paint", colour, slab(body + under, 2 * W, (0, 0, 0), rot(z=90), r=0.2, angle=32))
    p.add("rubber", (26, 26, 27), box((4.6, 13.6, 1.0), (0, 0, 1.5), r=0))
    # Swage line, door seams, handles.
    for s in (-1, 1):
        p.add("rubber", (40, 40, 41), box((0.07, 14.6, 0.24), (s * (W + 0.01), 0, 1.92), r=0.03))
        for y, z0 in ((-2.45, 0.9), (1.1, 0.9), (3.35, 2.2)):
            p.add("rubber", BLACK, box((0.03, 0.045, 3.02 - z0), (s * (W + 0.002), y, (3.02 + z0) / 2), r=0))
        for y in (0.55, 3.0):
            p.add("paint", BLACK, box((0.12, 0.6, 0.14), (s * (W + 0.05), y, 2.72), r=0.03))
        p.add("rubber", BLACK, slab(arch(0, 1.42, -8, 188, 15, 0) + arch(0, 1.26, 188, -8, 15, 0), 0.16, (s * (W - 0.04), f, 1.08), rot(z=90), r=0.03))
        p.add("rubber", BLACK, slab(arch(0, 1.42, -8, 188, 15, 0) + arch(0, 1.26, 188, -8, 15, 0), 0.16, (s * (W - 0.04), b, 1.08), rot(z=90), r=0.03))
        # Mirror
        p.add("plastic", BLACK, box((0.62, 0.34, 0.46), (s * (W + 0.36), -2.15, 3.5), r=0.09), box((0.3, 0.16, 0.14), (s * (W + 0.02), -2.1, 3.32)))
    # Cabin: base and roof outlines, front to back.
    top_y = (-0.95, 6.35 if estate else 3.55)
    low_y = (-2.95, 7.1 if estate else 5.35)
    base_w, top_w, z0, z1 = W - 0.12, W - 0.62, 3.05, 5.02
    p.add("paint", colour, loft([
        [(-top_w - 0.08, top_y[0] - 0.12, z1 - 0.1), (top_w + 0.08, top_y[0] - 0.12, z1 - 0.1), (top_w + 0.08, top_y[1] + 0.12, z1 - 0.1), (-top_w - 0.08, top_y[1] + 0.12, z1 - 0.1)],
        [(-top_w - 0.04, top_y[0], z1 + 0.06), (top_w + 0.04, top_y[0], z1 + 0.06), (top_w + 0.04, top_y[1], z1 + 0.06), (-top_w - 0.04, top_y[1], z1 + 0.06)],
        [(-top_w + 0.3, top_y[0] + 0.3, z1 + 0.15), (top_w - 0.3, top_y[0] + 0.3, z1 + 0.15), (top_w - 0.3, top_y[1] - 0.3, z1 + 0.15), (-top_w + 0.3, top_y[1] - 0.3, z1 + 0.15)],
    ], angle=45))
    side = lambda s, y, t: np.array((s * (base_w + (top_w - base_w) * t), y, z0 + (z1 - z0) * t))
    def lean(s, ylow, ytop, wide, tone, lift=0.0):
        a, c = side(s, ylow, 0), side(s, ytop, 1)
        p.add(*tone, beam(a, c, 0.14, wide, r=0.03, up=(0, 1, 0)))
    panes = [(low_y[0], top_y[0])]
    posts = [(low_y[0], top_y[0], 0.26), (1.1, 1.02, 0.34)]
    if estate:
        posts += [(3.95, 3.7, 0.3), (low_y[1], top_y[1], 0.55)]
    else:
        posts += [(low_y[1], top_y[1], 0.85)]
    for s in (-1, 1):
        for i, (a, c, wide) in enumerate(posts):
            lean(s, a, c, wide, ("paint", colour if i in (0, len(posts) - 1) else BLACK))
        p.add("rubber", BLACK, beam(side(s, low_y[0], 0.02), side(s, low_y[1], 0.02), 0.12, 0.12, r=0.02))
    glass = [
        [side(-1, low_y[0], 0), side(1, low_y[0], 0), side(1, low_y[1], 0), side(-1, low_y[1], 0)],
        [side(-1, top_y[0], 1), side(1, top_y[0], 1), side(1, top_y[1], 1), side(-1, top_y[1], 1)],
    ]
    p.add("glass", (52, 62, 62), loft([np.array(g) * (0.985, 1, 1) for g in glass], close=False, angle=10), clear=0.35)
    # Inside
    for y in (-0.5, 2.6):
        for x in ((-1.25, 1.25) if y < 0 else (0,)):
            w = 1.7 if y < 0 else 4.3
            p.add("cloth", (74, 66, 58), box((w, 1.7, 0.6), (x, y, 2.75), r=0.12), box((w, 0.45, 2.0), (x, y + 0.95, 3.6), rot(x=-14), r=0.14))
            if y < 0:
                p.add("cloth", (74, 66, 58), box((0.9, 0.3, 0.5), (x, y + 1.2, 4.7), r=0.1))
    p.add("plastic", BLACK, box((4.9, 0.9, 0.7), (0, -2.3, 3.0), r=0.12))
    p.add("rubber", BLACK, tube([(-1.25 + 0.55 * math.cos(a), -1.65 + 0.2 * math.sin(a), 3.4 + 0.5 * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 17)], 0.05, 6))
    # Nose: grille, lamps, bumper, plate
    p.add("rubber", (30, 30, 31), box((5.5, 0.3, 0.82), (0, -7.46, 2.1), r=0.04), box((5.95, 0.6, 0.62), (0, -7.75, 1.2), r=0.12))
    for i in range(7):
        p.add("steel", CHROME, box((2.7, 0.06, 0.035), (0, -7.62, 1.82 + i * 0.095), r=0))
    p.add("steel", CHROME, box((2.9, 0.08, 0.06), (0, -7.62, 2.48), r=0.02), beam((-1.2, -7.64, 1.8), (1.2, -7.64, 2.45), 0.05, 0.1))
    for s in (-1, 1):
        p.add("glass", (214, 220, 222), box((1.05, 0.16, 0.62), (s * 1.98, -7.58, 2.12), r=0.06))
        p.add("steel", CHROME, lathe([(0, 0.02), (0.18, 0), (0.24, 0.1)], 14, (s * 1.98, -7.66, 2.12), rot(x=90)))
        p.add("glass", (206, 112, 36), box((0.3, 0.3, 0.62), (s * 2.68, -7.5, 2.12), r=0.06))
        # Tail lamps
        z = 2.35
        p.add("glass", (150, 26, 22), box((1.05, 0.16, 0.44), (s * 2.25, 7.47, z + 0.12), r=0.05))
        p.add("glass", (206, 112, 36), box((0.5, 0.16, 0.22), (s * 2.52, 7.47, z - 0.22), r=0.03))
        p.add("glass", (210, 210, 206), box((0.5, 0.16, 0.22), (s * 1.98, 7.47, z - 0.22), r=0.03))
    p.add("rubber", (30, 30, 31), box((5.95, 0.6, 0.62), (0, 7.68, 1.2), r=0.12))
    p.add("labels", NONE, label(plate, 1.7, 0.38, (0, -8.06, 1.22)), label(plate, 1.7, 0.38, (0, 7.56, 2.2), rot(z=180)))
    # Shut lines on bonnet and boot, wipers
    for s in (-1, 1):
        p.add("rubber", BLACK, beam((s * 2.5, -7.2, 2.85), (s * 2.5, -3.05, 3.135), 0.04, 0.03, r=0))
        p.add("rubber", BLACK, beam((s * 1.1 - 0.9, -2.86, 3.24), (s * 1.1 + 0.6, -2.55, 3.55), 0.05, 0.05, r=0))
    for y, s in ((f, 1), (b, 1), (f, -1), (b, -1)):
        wheel(p, s * (W - 0.36), y, side=s)


@prop("car_estate", "hull")
def car_estate(p):
    car(p, (118, 40, 34), "plate0", True)


@prop("car_saloon", "hull")
def car_saloon(p):
    car(p, (150, 160, 160), "plate1", False)


# --- Workshop --------------------------------------------------------------


def tyre_shape(at, turn=None, r=1.15, w=0.36):
    prof = [(0.66, -w * 0.8), (0.98, -w), (1.09, -w * 0.8), (r, -w * 0.45), (r, w * 0.45), (1.09, w * 0.8), (0.98, w), (0.66, w * 0.8), (0.6, w * 0.5), (0.6, -w * 0.5), (0.66, -w * 0.8)]
    return lathe(prof, 24, at, turn, angle=40)


@prop("tyre_stack", "hull")
def tyre_stack(p):
    r = rng(1)
    for i in range(5):
        p.add("rubber", (46, 46, 47), tyre_shape((r.normal(0, 0.05), r.normal(0, 0.05), 0.37 + i * 0.72), rot(z=r.uniform(0, 90))))


@prop("tyre", "hull")
def tyre(p):
    p.add("rubber", (46, 46, 47), tyre_shape((0, 0, 0.36)))


@prop("tyre_rack")
def tyre_rack(p):
    for x in (-3.4, 0, 3.4):
        for y in (-0.7, 0.7):
            p.add("paint", BLUE, box((0.16, 0.16, 7.0), (x, y, 3.5)))
    for z in (0.8, 3.0, 5.2):
        for y in (-0.55, 0.55):
            p.add("paint", ORANGE, box((7.0, 0.14, 0.24), (0, y, z)))
        n = 8 if z < 5 else 5
        for i in range(n):
            p.add("rubber", (46, 46, 47), tyre_shape((-3.0 + i * 0.8 + (0.2 if z > 5 else 0), 0, z + 1.02), rot(y=90)))


@prop("car_lift", "exact")
def car_lift(p):  # two posts, arms down
    for s in (-1, 1):
        x = s * 5.0
        p.add("paint", BLUE, box((0.7, 1.3, 10.4), (x, 0, 5.2), r=0.04), box((1.8, 2.8, 0.14), (x, 0, 0.07), r=0.02))
        p.add("paint", DARK, box((0.3, 0.8, 10.0), (x - s * 0.3, 0, 5.2), r=0.02))
        p.add("paint", ORANGE, box((0.8, 1.5, 1.6), (x - s * 0.35, 0, 1.15), r=0.05))
        for k in (-1, 1):
            a, b = np.array((x - s * 0.8, k * 0.5, 0.45)), np.array((x - s * 2.7, k * 3.0, 0.45))
            p.add("paint", ORANGE, beam(a, b, 0.46, 0.34, r=0.03))
            p.add("rubber", BLACK, rod(b + (0, 0, 0.12), b + (0, 0, 0.4), 0.3, 14, r=0.04))
    p.add("paint", BLUE, box((10.7, 0.7, 0.5), (0, 0, 10.6), r=0.04))
    p.add("paint", DARK, box((0.7, 0.6, 1.4), (5.55, -0.4, 5.0), r=0.05))
    p.add("plastic", RED, rod((5.55, -0.7, 5.3), (5.55, -0.8, 5.3), 0.14, 12))


@prop("workbench")
def workbench(p):
    p.add("planks", (150, 126, 98), box((8.2, 2.6, 0.3), (0, 0, 3.35), r=0.04))
    for x in (-3.8, 3.8):
        for y in (-1.05, 1.05):
            p.add("paint", GREEN, box((0.3, 0.3, 3.2), (x, y, 1.6), r=0.02))
    p.add("paint", GREEN, box((7.6, 2.0, 0.12), (0, 0, 0.7)), box((7.6, 0.12, 0.4), (0, 1.05, 3.0)))
    p.add("paint", RED, box((2.4, 2.2, 1.9), (2.4, 0, 2.2), r=0.05))
    for i in range(3):
        p.add("paint", (182, 52, 40), box((2.2, 0.08, 0.52), (2.4, -1.12, 1.62 + i * 0.58), r=0.03))
        p.add("steel", CHROME, box((1.2, 0.1, 0.08), (2.4, -1.19, 1.76 + i * 0.58), r=0.02))
    # Vice
    p.add("paint", BLUE, box((0.7, 1.0, 0.5), (-3.0, -0.7, 3.75), r=0.08), box((0.8, 0.3, 0.6), (-3.0, -1.35, 4.05), r=0.05), box((0.8, 0.3, 0.6), (-3.0, -0.85, 4.05), r=0.05))
    p.add("steel", CHROME, rod((-3.0, -2.0, 3.8), (-3.0, -0.8, 3.8), 0.09, 8), rod((-3.45, -1.95, 3.8), (-2.55, -1.95, 3.8), 0.05, 6))
    # Jars, oil tins and a rag
    for i, c in enumerate([ORANGE, (70, 100, 70), (190, 184, 170), DARK]):
        p.add("paint", c, rod((-1.5 + i * 0.55, 0.7, 3.5), (-1.5 + i * 0.55, 0.7, 4.1 + 0.2 * (i % 2)), 0.22, 12, r=0.03))
    p.add("cloth", (150, 70, 52), box((1.1, 0.8, 0.12), (0.4, -0.5, 3.55), rot(z=24), r=0.05))
    for i in range(3):
        p.add("steel", CHROME, beam((-1.4 + i * 0.35, -0.9, 3.54), (-1.2 + i * 0.35, 0.1, 3.54), 0.13, 0.06))


@prop("tool_board", "none")
def tool_board(p):  # hangs on a wall behind it, origin at its middle
    p.add("planks", (134, 122, 104), box((6.4, 0.12, 3.0), (0, 0, 0), r=0.02))
    for i in range(7):  # spanners, small to big
        x, h = -2.8 + i * 0.36, 0.7 + i * 0.14
        p.add("steel", CHROME, box((0.1, 0.06, h), (x, -0.1, 0.9 - h / 2), r=0.02), rod((x, -0.07, 0.9), (x, -0.13, 0.9), 0.13, 8), rod((x, -0.07, 0.9 - h), (x, -0.13, 0.9 - h), 0.12, 8))
    for i in range(5):  # screwdrivers
        x = 0.1 + i * 0.34
        p.add("plastic", [RED, YELLOW, RED, BLUE, YELLOW][i], rod((x, -0.12, 0.5), (x, -0.12, 1.05), 0.08, 8, r=0.02))
        p.add("steel", CHROME, rod((x, -0.12, -0.1), (x, -0.12, 0.5), 0.03, 6))
    p.add("planks", WOOD, beam((2.2, -0.12, -0.7), (2.2, -0.12, 0.8), 0.12, 0.12))
    p.add("steel", DARK, box((0.8, 0.22, 0.26), (2.2, -0.14, 0.85), r=0.04))
    p.add("steel", CHROME, slab([(-0.9, 0), (0.9, -0.1), (0.9, 0.1), (-0.9, 0.5)], 0.04, (-0.2, -0.09, -1.0)))
    p.add("planks", WOOD, box((0.6, 0.12, 0.62), (-1.35, -0.1, -0.8), r=0.08))


@prop("tool_cabinet")
def tool_cabinet(p):
    p.add("paint", RED, box((3.0, 1.9, 3.4), (0, 0, 2.2), r=0.06))
    p.add("rubber", BLACK, box((3.1, 2.0, 0.14), (0, 0, 3.96), r=0.04))
    for i, h in enumerate((0.36, 0.36, 0.36, 0.62, 0.86)):
        z = 3.76 - sum((0.36, 0.36, 0.36, 0.62, 0.86)[: i + 1]) - i * 0.07
        p.add("paint", (172, 50, 40), box((2.8, 0.08, h), (0, -0.96, z + h / 2), r=0.02))
        p.add("steel", CHROME, box((2.6, 0.12, 0.07), (0, -1.0, z + h - 0.08), r=0.02))
    for x in (-1.2, 1.2):
        for y in (-0.7, 0.7):
            p.add("rubber", BLACK, rod((x - 0.1, y, 0.26), (x + 0.1, y, 0.26), 0.26, 12))
            p.add("steel", GREY, box((0.3, 0.3, 0.16), (x, y, 0.5)))


@prop("oil_drum", "hull")
def oil_drum(p):
    prof = [(0, 0.05), (0.95, 0.05), (1.0, 0), (1.03, 0.06), (0.98, 0.12), (0.98, 1.2), (1.04, 1.26), (0.98, 1.32), (0.98, 2.25), (1.04, 2.31), (0.98, 2.37), (0.98, 3.44), (1.03, 3.5), (1.0, 3.56), (0.95, 3.5), (0, 3.5)]
    p.add("paint", (46, 78, 96), lathe(prof, 24, angle=60))
    p.add("steel", GREY, rod((0.55, 0, 3.5), (0.55, 0, 3.58), 0.17, 10), rod((-0.6, 0.1, 3.5), (-0.6, 0.1, 3.56), 0.1, 10))
    p.add("labels", NONE, label("flammable", 0.8, 0.8, (0, -1.0, 1.8)))


@prop("burning_drum", "hull")
def burning_drum(p):
    """An open drum somebody lit a fire in: burnt paint, air holes, glowing coals."""
    prof = [(0, 0.05), (0.95, 0.05), (1.0, 0), (1.03, 0.06), (0.98, 0.12), (0.98, 1.2), (1.04, 1.26), (0.98, 1.32), (0.98, 2.25), (1.04, 2.31), (0.98, 2.37), (0.98, 3.42), (1.03, 3.48), (1.0, 3.54), (0.94, 3.48), (0.93, 2.6), (0, 2.6)]
    p.add("rust", (150, 122, 104), lathe(prof, 24, angle=60))
    r = rng(12)
    for ring, high in ((0, 0.5), (1, 0.85)):
        for k in range(7):
            a = 2 * math.pi * (k + ring / 2) / 7
            x, y = math.cos(a), math.sin(a)
            p.add("glow", (255, 118, 40), rod((x * 0.9, y * 0.9, high), (x * 0.995, y * 0.995, high), 0.1, 8), glow=True)
    for k in range(14):
        a, d = r.uniform(0, 2 * math.pi), r.uniform(0.1, 0.62)
        at = (math.cos(a) * d, math.sin(a) * d, 2.66 + r.uniform(0, 0.12))
        hot = k % 3 == 0
        p.add("glow" if hot else "bark", (255, 104, 30) if hot else (52, 46, 42), box((r.uniform(0.2, 0.42), 0.2, 0.18), at, rot(z=r.uniform(0, 180), x=r.uniform(-25, 25)), r=0.03), glow=hot)
    for a, lean in ((20, 24), (150, 30), (265, 20)):  # planks that stick out
        t = rot(z=a)
        lo, hi = t @ np.array([0.1, 0, 2.65]), t @ np.array([0.98 * math.sin(math.radians(lean)) + 0.5, 0, 4.0])
        p.add("planks", (70, 58, 48), rod(tuple(lo), tuple(hi), 0.1, 5))


@prop("compressor")
def compressor(p):
    p.add("paint", ORANGE, lathe([(0, -2.1), (0.55, -2.0), (0.8, -1.7), (0.8, 1.7), (0.55, 2.0), (0, 2.1)], 20, (0, 0, 1.45), rot(y=90)), box((1.1, 1.0, 0.8), (-0.8, 0, 2.7), r=0.06))
    p.add("paint", DARK, box((0.9, 1.0, 1.1), (0.7, 0, 2.8), r=0.06), rod((0.7, -0.75, 2.8), (0.7, -0.5, 2.8), 0.62, 18))
    for i in range(5):
        p.add("steel", GREY, box((1.0, 1.1, 0.06), (-0.8, 0, 3.2 + i * 0.12), r=0))
    for x in (-1.2, 1.2):
        p.add("paint", ORANGE, box((0.3, 1.3, 0.8), (x, 0, 0.4), r=0.03))
    p.add("rubber", BLACK, tube(curve([(-1.8, -0.4, 1.6), (-2.3, -0.9, 0.6), (-1.6, -1.4, 0.1), (0.3, -1.5, 0.08), (1.2, -1.1, 0.08), (0.2, -0.95, 0.08)], 7), 0.06, 6))


# --- Shop ------------------------------------------------------------------


def goods(p, x0, x1, y, z, seed, depth=0.8, full=0.8):
    """Fills a shelf edge with packets, tins and bottles, front at y."""
    r, x = rng(seed), x0
    while x < x1 - 0.5:
        kind, k = r.integers(4), int(r.integers(12))
        many = int(r.integers(2, 5))
        for _ in range(many):
            w = 0.62 if kind < 2 else 0.4
            if x + w > x1:
                break
            if r.random() < full:
                turn = rot(z=r.normal(0, 5))
                if kind < 2:
                    h = 0.8 if kind == 0 else 0.98
                    at = np.array((x + w / 2, y + 0.22 + r.uniform(0, 0.2), z + h / 2))
                    c = [(180, 60, 44), (200, 196, 178), (206, 160, 60), (116, 82, 56), (44, 76, 116), (200, 112, 50), (64, 100, 66), (190, 200, 206), (94, 54, 50), (214, 194, 124), (200, 200, 196), (44, 46, 64)][k]
                    p.add("card", c, box((w * 0.94, 0.36, h), at, turn, r=0))
                    p.add("labels", NONE, card(w * 0.94, h, LABEL[f"packet{k}"], at + turn @ (0, -0.186, 0), turn))
                elif kind == 2:
                    c = [RED, GREEN, YELLOW, BLUE][k % 4]
                    p.add("steel", CHROME, rod((x + 0.19, y + 0.24, z), (x + 0.19, y + 0.24, z + 0.55), 0.18, 10))
                    p.add("card", c, rod((x + 0.19, y + 0.24, z + 0.06), (x + 0.19, y + 0.24, z + 0.49), 0.184, 10))
                else:
                    c = [(60, 96, 66), (120, 70, 40), (180, 190, 190), (170, 60, 40)][k % 4]
                    p.add("plastic", c, lathe([(0, 0), (0.16, 0), (0.17, 0.05), (0.17, 0.62), (0.07, 0.86), (0.07, 0.98), (0, 0.98)], 9, (x + 0.19, y + 0.24, z)))
                    p.add("card", CREAM, rod((x + 0.19, y + 0.24, z + 0.2), (x + 0.19, y + 0.24, z + 0.48), 0.174, 9))
            x += w + 0.03
        x += r.uniform(0.05, 0.5)


def gondola(p, seed, full):
    p.add("paint", CREAM, box((6.0, 0.16, 5.0), (0, 0, 2.7), r=0.02), box((6.1, 2.7, 0.4), (0, 0, 0.2), r=0.04))
    for x in (-3.0, 3.0):
        p.add("paint", GREY, box((0.14, 0.3, 5.3), (x, 0, 2.65), r=0.02))
    for s in (-1, 1):
        for i, z in enumerate((0.45, 1.75, 2.95, 4.1)):
            d = 1.28 if i == 0 else 1.05
            p.add("paint", CREAM, box((5.9, d, 0.08), (0, s * (d / 2 + 0.05), z), r=0.01))
            p.add("plastic", TEAL, box((5.9, 0.04, 0.2), (0, s * (d + 0.06), z), r=0.01))
            sub = Prop("x")
            goods(sub, -2.85, 2.85, -d - 0.02, z + 0.04, seed * 10 + i + (4 if s > 0 else 0), full=full)
            for key, shapes in sub.parts.items():
                for shape in shapes:
                    p.parts.setdefault(key, []).append(shape.move(turn=rot(z=180)) if s > 0 else shape)


@prop("shelf_full")
def shelf_full(p):
    gondola(p, 11, 0.86)


@prop("shelf_looted")
def shelf_looted(p):
    gondola(p, 12, 0.22)


@prop("wall_shelf")
def wall_shelf(p):  # back against a wall at +Y
    p.add("paint", CREAM, box((6.0, 0.12, 6.4), (0, 0.65, 3.4), r=0.02), box((6.0, 1.5, 0.4), (0, 0, 0.2), r=0.03))
    for i, z in enumerate((0.45, 1.7, 2.9, 4.1, 5.3)):
        p.add("paint", CREAM, box((5.9, 1.15, 0.08), (0, 0.1, z), r=0.01))
        p.add("plastic", TEAL, box((5.9, 0.04, 0.2), (0, -0.49, z), r=0.01))
        goods(p, -2.85, 2.85, -0.44, z + 0.04, 40 + i, full=0.6)


@prop("drinks_fridge")
def drinks_fridge(p):  # back against a wall at +Y
    w = 7.4
    p.add("paint", (222, 224, 224), box((w, 0.2, 7.2), (0, 1.15, 3.9), r=0.03), box((w, 2.5, 0.9), (0, 0, 7.4), r=0.06), box((w, 2.5, 0.8), (0, 0, 0.4), r=0.05))
    for x in (-w / 2 + 0.1, w / 2 - 0.1):
        p.add("paint", (222, 224, 224), box((0.2, 2.5, 6.4), (x, 0, 3.9), r=0.03))
    p.add("rubber", BLACK, box((w - 0.5, 0.06, 0.4), (0, -1.26, 0.38), r=0))
    p.add("labels", NONE, label("fridge", 5.8, 0.72, (0, -1.262, 7.4)))
    r = rng(5)
    for i, z in enumerate((0.9, 2.2, 3.5, 4.8)):
        p.add("steel", CHROME, box((w - 0.4, 1.9, 0.06), (0, 0.1, z), r=0))
        for k in range(17):
            if r.random() < 0.55:
                at = (-3.4 + k * 0.42, -0.45, z + 0.04)
                c = [(60, 96, 66), (150, 60, 40), (190, 200, 204), (200, 120, 40), (52, 86, 130)][(k // 3 + i) % 5]
                p.add("plastic", c, lathe([(0, 0), (0.17, 0), (0.18, 0.05), (0.18, 0.7), (0.07, 0.95), (0.07, 1.06), (0, 1.06)], 9, at))
                p.add("card", CREAM if k % 2 else ORANGE, rod(np.add(at, (0, 0, 0.24)), np.add(at, (0, 0, 0.55)), 0.184, 9))
    for i in range(3):
        x = -2.4 + i * 2.4
        for dx in (-1.13, 1.13):
            p.add("paint", DARK, box((0.14, 0.14, 6.1), (x + dx, -1.16, 3.9), r=0.02))
        for z in (0.92, 6.88):
            p.add("paint", DARK, box((2.36, 0.14, 0.14), (x, -1.16, z), r=0.02))
        p.add("glass", (196, 212, 214), box((2.2, 0.05, 5.9), (x, -1.15, 3.9), r=0), clear=0.78)
        p.add("steel", CHROME, rod((x + 0.94, -1.34, 3.1), (x + 0.94, -1.34, 5.0), 0.05, 8))


@prop("counter", "exact")
def counter(p):  # till counter, customers stand at -Y; runs 10 studs with a return
    p.add("planks", (146, 116, 84), box((10, 0.24, 3.3), (0, -1.05, 1.75), r=0.02), box((0.24, 5.0, 3.3), (4.9, 1.4, 1.75), r=0.02))
    p.add("paint", TEAL, box((10.1, 0.3, 0.5), (0, -1.08, 0.3), r=0.02), box((0.3, 5.0, 0.5), (4.93, 1.4, 0.3), r=0.02))
    p.add("plastic", (196, 190, 176), box((10.4, 2.6, 0.2), (0, -0.05, 3.5), r=0.05), box((2.4, 5.0, 0.2), (4.0, 1.5, 3.5), r=0.05))
    # Till with drawer and keys
    p.add("plastic", (196, 192, 178), box((1.9, 1.7, 0.5), (-1.6, 0.1, 3.85), r=0.05), slab([(-0.8, 0), (0.8, 0), (0.8, 0.75), (-0.5, 0.25)], 1.7, (-1.6, 0.05, 4.1), rot(z=-90), r=0.04))
    p.add("plastic", DARK, box((1.2, 0.3, 0.55), (-1.6, -0.6, 5.1), r=0.05), rod((-1.6, -0.6, 4.6), (-1.6, -0.6, 4.9), 0.12, 10))
    p.add("labels", NONE, label("keys", 1.4, 0.95, (-1.6, 0.18, 4.67), rot(z=180) @ rot(x=-70)))
    # Sweets rack, papers
    p.add("steel", CHROME, box((2.6, 0.9, 0.08), (1.2, -0.7, 3.7), rot(x=16), r=0.02))
    for i in range(6):
        p.add("card", [RED, YELLOW, TEAL, ORANGE, BLUE, (120, 70, 50)][i], box((0.36, 0.7, 0.3), (0.12 + i * 0.43, -0.7, 3.9), rot(x=16), r=0.02))
    p.add("card", (206, 202, 188), box((1.2, 1.6, 0.18), (3.7, 2.6, 3.7), rot(z=12), r=0.01))
    for i, z in enumerate((1.1, 2.3)):
        p.add("planks", (146, 116, 84), box((9.6, 1.6, 0.1), (0, -0.2, z), r=0))


@prop("coffee_corner")
def coffee_corner(p):  # back against a wall at +Y
    p.add("planks", (146, 116, 84), box((6.0, 2.2, 3.1), (0, 0, 1.6), r=0.03))
    for x in (-1.5, 1.5):
        p.add("plastic", CREAM, box((2.8, 0.1, 2.5), (x, -1.12, 1.6), r=0.04))
        p.add("steel", CHROME, box((0.9, 0.12, 0.08), (x, -1.2, 2.6), r=0.02))
    p.add("plastic", (120, 116, 108), box((6.2, 2.4, 0.2), (0, 0, 3.25), r=0.05))
    p.add("plastic", BLACK, box((1.9, 1.6, 2.4), (-1.5, 0.2, 4.55), r=0.08))
    p.add("steel", CHROME, box((1.6, 0.1, 0.7), (-1.5, -0.62, 5.2), r=0.03), box((1.5, 0.9, 0.1), (-1.5, -0.4, 3.46), r=0.02))
    p.add("glass", (70, 44, 30), lathe([(0, 0), (0.42, 0), (0.5, 0.2), (0.42, 0.6), (0.34, 0.75), (0, 0.75)], 14, (-1.5, -0.35, 3.52)))
    for i in range(3):
        p.add("card", (230, 226, 214), lathe([(0, 0), (0.17, 0), (0.24, 1.1 - 0.3 * i), (0, 1.1 - 0.3 * i)], 12, (0.5 + i * 0.55, 0.3, 3.35)))
    p.add("steel", CHROME, box((1.2, 0.9, 0.7), (2.2, 0.4, 3.7), r=0.04))


@prop("magazine_rack")
def magazine_rack(p):  # back against a wall at +Y
    p.add("paint", DARK, box((4.4, 0.1, 5.6), (0, 0.6, 3.2)), box((4.4, 1.3, 0.3), (0, 0, 0.15)))
    for x in (-2.2, 2.2):
        p.add("paint", DARK, slab([(-0.65, 0.2), (0.65, 0.2), (0.65, 6.0), (0.3, 6.0)], 0.1, (x, 0, 0), rot(z=90)))
    r = rng(8)
    for j in range(4):
        z, y = 0.55 + j * 1.38, -0.52 + j * 0.27
        p.add("paint", DARK, box((4.3, 0.34, 0.1), (0, y, z)), box((4.3, 0.05, 0.3), (0, y - 0.16, z + 0.15)))
        for i in range(4):
            if r.random() < 0.85:
                k = int(r.integers(6))
                turn = rot(x=-14, z=r.normal(0, 2))
                at = np.array((-1.6 + i * 1.07, y + 0.1, z + 0.68))
                p.add("card", (210, 208, 200), box((0.9, 0.1, 1.2), at, turn, r=0))
                p.add("labels", NONE, card(0.9, 1.2, LABEL[f"magazine{k}"], at + turn @ (0, -0.056, 0), turn))


@prop("spilled_goods", "none")
def spilled_goods(p):
    """Packets and tins somebody dropped on the way out."""
    r = rng(14)
    for i in range(22):
        k, a, d = int(r.integers(12)), r.uniform(0, 6.3), 2.9 * math.sqrt(r.random())
        x, y, turn = d * math.cos(a), d * math.sin(a) * 0.7, rot(z=r.uniform(0, 360))
        if i % 3:
            up = turn @ rot(x=-90)
            p.add("card", CREAM, box((0.58, 0.34, 0.8), (x, y, 0.17), up, r=0))
            p.add("labels", NONE, card(0.58, 0.8, LABEL[f"packet{k}"], np.array((x, y, 0.17)) + up @ (0, -0.176, 0), up))
        else:
            b = np.array((x, y, 0.19))
            v = turn @ np.array((0.28, 0, 0))
            p.add("steel", CHROME, rod(b - v, b + v, 0.18, 10))
            p.add("card", [RED, GREEN, YELLOW, BLUE][k % 4], rod(b - v * 0.75, b + v * 0.75, 0.185, 10))


@prop("basket", "none")
def basket(p):
    c = (170, 44, 36)
    out = lambda k, z: [(x * k, y * k, z) for x, y in ((-0.95, -0.6), (0.95, -0.6), (0.95, 0.6), (-0.95, 0.6))]
    s = loft([out(0.8, 0), out(1, 1.0), out(1.06, 1.02), out(1.06, 1.1), out(0.96, 1.1), out(0.78, 0.08)])
    p.add("plastic", c, s.move((0, 0, 0.62), rot(x=96)))
    p.add("steel", CHROME, tube(curve([(-0.95, -0.4, 0.4), (-0.9, -1.0, 0.12), (0.9, -1.0, 0.12), (0.95, -0.4, 0.4)], 5), 0.05, 6))


@prop("ceiling_light", "none")
def ceiling_light(p):  # origin at the ceiling
    p.add("paint", WHITE, box((4.4, 1.3, 0.24), (0, 0, -0.12), r=0.03))
    p.add("glow", (255, 246, 226), rod((-2.05, -0.3, -0.3), (2.05, -0.3, -0.3), 0.1, 8), rod((-2.05, 0.3, -0.3), (2.05, 0.3, -0.3), 0.1, 8), glow=True)
    for x in (-2.1, 2.1):
        p.add("plastic", WHITE, box((0.14, 1.0, 0.3), (x, 0, -0.32), r=0.02))


@prop("ceiling_light_dead", "none")
def ceiling_light_dead(p):  # hangs from one end
    turn = rot(y=17)
    parts = Prop("x")
    parts.add("paint", WHITE, box((4.4, 1.3, 0.24), (2.2, 0, -0.12), r=0.03))
    parts.add("glass", (190, 190, 186), rod((0.15, -0.3, -0.3), (4.25, -0.3, -0.3), 0.1, 8))
    for key, shapes in parts.parts.items():
        p.parts[key] = [s.move((-2.2, 0, -0.05), turn) for s in shapes]
    p.add("rubber", BLACK, tube(curve([(1.6, 0.2, 0), (1.9, 0.2, -0.5), (1.7, 0.2, -1.2)], 5), 0.03, 5))


# --- Office, stock room, toilet ---------------------------------------------


@prop("desk")
def desk(p):  # the chair goes at +Y
    p.add("planks", (140, 104, 70), box((6.0, 2.9, 0.2), (0, 0, 2.95), r=0.03), box((5.6, 0.12, 1.8), (0, -1.2, 1.95), r=0))
    for x in (-2.85, 2.85):
        p.add("planks", (140, 104, 70), box((0.16, 2.7, 2.85), (x, 0, 1.42), r=0.01))
    p.add("planks", (126, 92, 62), box((1.7, 2.4, 2.2), (1.9, 0.1, 1.75), r=0.02))
    for i in range(3):
        p.add("planks", (146, 110, 74), box((1.56, 0.08, 0.64), (1.9, 1.33, 1.04 + i * 0.7), r=0.02))
        p.add("steel", CHROME, box((0.6, 0.1, 0.07), (1.9, 1.4, 1.14 + i * 0.7), r=0.02))
    # Computer
    p.add("plastic", (198, 192, 174), box((1.9, 1.5, 1.6), (-0.7, -0.35, 4.15), rot(z=8), r=0.12), box((1.3, 1.2, 0.2), (-0.7, -0.3, 3.16), rot(z=8)), box((1.9, 0.75, 0.12), (-0.6, 0.85, 3.12), rot(z=4), r=0.03))
    p.add("glass", (30, 38, 38), box((1.45, 0.06, 1.1), (-0.8, 0.4, 4.2), rot(z=8), r=0.02))
    p.add("card", (222, 218, 206), *[box((0.8, 1.1, 0.02), (1.1 + 0.3 * i, 0.2 + 0.2 * i, 3.07 + 0.02 * i), rot(z=20 * i - 14), r=0) for i in range(4)])
    p.add("plastic", BLACK, box((0.9, 0.7, 0.26), (-2.2, 0.2, 3.18), rot(z=-20), r=0.06), beam((-2.65, 0.0, 3.4), (-1.8, 0.36, 3.4), 0.2, 0.16, r=0.06))


@prop("office_chair", "hull")
def office_chair(p):
    p.add("cloth", (56, 72, 82), box((1.7, 1.6, 0.36), (0, 0, 1.85), r=0.14), box((1.6, 0.34, 1.9), (0, 0.85, 3.3), rot(x=-8), r=0.14))
    p.add("steel", GREY, rod((0, 0, 0.45), (0, 0, 1.7), 0.12, 10), beam((0, 0.6, 1.75), (0, 0.98, 2.8), 0.24, 0.1))
    for i in range(5):
        a = i * 2 * math.pi / 5
        tip = np.array((0.95 * math.cos(a), 0.95 * math.sin(a), 0.32))
        p.add("plastic", BLACK, beam((0, 0, 0.5), tip, 0.2, 0.14), rod(tip + (-0.07, 0, -0.18), tip + (0.07, 0, -0.18), 0.14, 10))


@prop("filing_cabinet")
def filing_cabinet(p):
    p.add("paint", (126, 134, 126), box((1.7, 2.1, 4.8), (0, 0, 2.4), r=0.04))
    for i in range(4):
        p.add("paint", (136, 144, 136), box((1.54, 0.08, 1.08), (0, -1.07, 0.68 + i * 1.16), r=0.03))
        p.add("steel", CHROME, box((0.6, 0.12, 0.1), (0, -1.14, 0.86 + i * 1.16), r=0.03), box((0.5, 0.03, 0.22), (0, -1.12, 1.06 + i * 1.16), r=0))


@prop("safe")
def safe(p):
    p.add("paint", (58, 70, 66), box((2.4, 2.2, 2.9), (0, 0, 1.55), r=0.08), box((2.1, 0.16, 2.5), (0, -1.14, 1.55), r=0.05))
    p.add("steel", CHROME, lathe([(0, 0.22), (0.22, 0.2), (0.3, 0.1), (0.32, 0), (0, 0)], 20, (-0.3, -1.22, 1.95), rot(x=90)), rod((0.5, -1.2, 1.6), (0.5, -1.45, 1.6), 0.09, 10), beam((0.5, -1.45, 1.3), (0.5, -1.45, 1.9), 0.14, 0.12))
    for z in (0.7, 2.4):
        p.add("steel", GREY, rod((1.12, -1.2, z - 0.2), (1.12, -1.2, z + 0.2), 0.09, 8))


@prop("metal_shelf")
def metal_shelf(p):
    for x in (-2.9, 2.9):
        for y in (-0.8, 0.8):
            p.add("steel", GREY, box((0.16, 0.16, 6.8), (x, y, 3.4), r=0.01))
    r = rng(21)
    for i, z in enumerate((0.5, 2.3, 4.1, 5.9)):
        p.add("steel", GREY, box((5.9, 1.75, 0.1), (0, 0, z), r=0.01))
        x = -2.7
        while i < 4 and x < 2.0:
            w, d, h = r.uniform(0.9, 1.7), r.uniform(1.0, 1.4), r.uniform(0.7, 1.45 if i < 3 else 1.0)
            if r.random() < 0.72:
                at = (x + w / 2, r.uniform(-0.15, 0.1), z + 0.05 + h / 2)
                t = rot(z=r.normal(0, 4))
                p.add("card", (184, 160, 128), box((w * 0.94, d, h), at, t, r=0.02))
                p.add("plastic", (178, 150, 104), box((0.2, d + 0.01, h + 0.01), at, t, r=0))
            x += w


@prop("carton_pile", "exact")
def carton_pile(p):
    r = rng(23)
    for at, s, a in (((-0.9, 0.1, 0.7), (1.8, 1.5, 1.4), 6), ((0.95, -0.1, 0.6), (1.6, 1.6, 1.2), -9), ((-0.8, 0.1, 1.95), (1.5, 1.4, 1.1), -14), ((0.8, 0.0, 1.55), (1.2, 1.1, 0.7), 20)):
        t = rot(z=a)
        c = tuple(int(v * r.uniform(0.9, 1.04)) for v in (188, 162, 130))
        p.add("card", c, box(s, at, t, r=0.02))
        p.add("plastic", (178, 150, 104), box((0.22, s[1] + 0.012, s[2] + 0.012), at, t, r=0))
    p.add("card", (200, 172, 138), box((0.75, 1.3, 0.03), (0.35, -0.02, 2.05), rot(z=20, y=-38), r=0), box((0.75, 1.3, 0.03), (1.4, 0.3, 2.02), rot(z=20, y=48), r=0))


@prop("pallet")
def pallet(p):
    for y in (-1.6, 0, 1.6):
        for x in (-1.6, 0, 1.6):
            p.add("planks", (164, 142, 114), box((0.42, 0.6, 0.34), (x, y, 0.27), r=0.01))
        p.add("planks", (172, 150, 120), box((4.0, 0.4, 0.09), (0, y, 0.045), r=0.01), box((4.0, 0.4, 0.09), (0, y, 0.49), r=0.01))
    for i in range(7):
        p.add("planks", (178, 156, 126), box((0.44, 4.0, 0.09), (-1.78 + i * 0.593, 0, 0.58), r=0.01))


@prop("wood_crate")
def wood_crate(p):
    p.add("planks", (150, 124, 92), box((3.0, 3.0, 2.8), (0, 0, 1.42), r=0))
    for s in (-1, 1):
        for a in (0, 90):
            t = rot(z=a)
            for z in (0.24, 2.6):
                p.add("planks", (172, 146, 110), box((3.14, 0.12, 0.42), t @ np.array((0, s * 1.55, z)), t, r=0.02))
            for x in (-1.35, 1.35):
                p.add("planks", (172, 146, 110), box((0.42, 0.12, 2.8), t @ np.array((x, s * 1.55, 1.42)), t, r=0.02))
            p.add("planks", (172, 146, 110), box((3.2, 0.08, 0.36), t @ np.array((0, s * 1.54, 1.42)), t @ rot(y=39), r=0.01))


@prop("toilet", "hull")
def toilet(p):  # back against a wall at +Y
    c = (228, 228, 222)
    p.add("glaze", c, loft([[(r * math.cos(a), -0.55 + y + r * 1.25 * math.sin(a), z) for a in np.linspace(0, 2 * math.pi, 20, endpoint=False)] for r, y, z in ((0.5, 0.25, 0), (0.46, 0.2, 0.6), (0.6, 0.05, 1.15), (0.78, 0, 1.5), (0.8, 0, 1.6))]), box((1.7, 0.75, 1.5), (0, 0.85, 2.4), r=0.1), box((1.8, 0.85, 0.16), (0, 0.85, 3.2), r=0.05))
    p.add("plastic", (206, 204, 194), loft([[(r * math.cos(a), -0.55 + r * 1.25 * math.sin(a), z) for a in np.linspace(0, 2 * math.pi, 20, endpoint=False)] for r, z in ((0.84, 1.62), (0.86, 1.7), (0.8, 1.76))]))
    p.add("steel", CHROME, rod((0, 0.85, 3.26), (0, 0.85, 3.34), 0.18, 12))


@prop("sink", "box")
def sink(p):  # on a wall at +Y, origin on the floor
    c = (228, 228, 222)
    out = [(-1.1, 0.75), (1.1, 0.75), (1.1, -0.35), (0.7, -0.85), (-0.7, -0.85), (-1.1, -0.35)]
    ring = lambda k, z: [(x * k, 0.75 + (y - 0.75) * k, z) for x, y in out]
    p.add("glaze", c, loft([ring(0.6, 2.4), ring(0.96, 2.8), ring(1, 3.1), ring(0.99, 3.16), ring(0.86, 3.16), ring(0.6, 2.75)], angle=30), rod((0, 0.45, 0), (0, 0.45, 2.5), 0.28, 14, end=0.36))
    p.add("steel", CHROME, tube(curve([(0, 0.6, 3.1), (0, 0.6, 3.6), (0, 0.3, 3.75), (0, 0.0, 3.55)], 5), 0.07, 8), rod((-0.4, 0.6, 3.14), (-0.4, 0.6, 3.36), 0.12, 8), rod((0.4, 0.6, 3.14), (0.4, 0.6, 3.36), 0.12, 8))
    p.add("glass", (150, 164, 168), box((1.9, 0.06, 2.4), (0, 0.72, 5.6), r=0.02))


@prop("wall_clock", "none")
def wall_clock(p):
    p.add("plastic", BLACK, rod((0, 0.1, 0), (0, -0.06, 0), 0.82, 24, r=0.04))
    a = np.linspace(0, 2 * math.pi, 24, endpoint=False)
    uv = LABEL["clock"]
    disc = card(1, 1, uv)
    disc.v = np.stack([0.76 * np.cos(a), 0 * a - 0.066, 0.76 * np.sin(a)], 1)
    disc.f, disc.n = [list(range(24))], [np.tile((0.0, -1.0, 0.0), (24, 1))]
    disc.uv = [np.stack([uv[0] + (uv[2] - uv[0]) * (0.5 + 0.48 * np.cos(a)), uv[1] + (uv[3] - uv[1]) * (0.5 + 0.48 * np.sin(a))], 1)]
    p.add("labels", NONE, disc)


@prop("fire_extinguisher", "none")
def fire_extinguisher(p):  # hangs on a wall at +Y
    p.add("paint", (176, 34, 28), lathe([(0, 0), (0.28, 0), (0.32, 0.06), (0.32, 1.3), (0.2, 1.55), (0.1, 1.6), (0, 1.6)], 16, (0, -0.35, 0)))
    p.add("plastic", BLACK, box((0.16, 0.5, 0.1), (0, -0.5, 1.8), rot(x=12)), box((0.16, 0.44, 0.08), (0, -0.5, 1.66)), rod((0, -0.35, 1.55), (0, -0.35, 1.74), 0.08, 8), tube(curve([(0, -0.5, 1.7), (0.32, -0.55, 1.4), (0.38, -0.45, 0.8), (0.34, -0.42, 0.4)], 5), 0.05, 6))
    p.add("steel", GREY, box((0.3, 0.08, 1.0), (0, 0, 0.8)))


@prop("first_aid_box", "none")
def first_aid_box(p):  # on a wall at +Y, origin at its middle
    p.add("paint", (232, 234, 230), box((2.0, 0.7, 2.2), (0, -0.35, 0), r=0.06), box((1.86, 0.06, 2.06), (0, -0.72, 0), r=0.03))
    p.add("paint", (36, 122, 78), box((0.36, 0.05, 1.1), (0, -0.76, 0.1), r=0.01), box((1.1, 0.052, 0.36), (0, -0.76, 0.1), r=0.01))
    p.add("steel", CHROME, box((0.12, 0.1, 0.36), (0.78, -0.78, 0), r=0.02))


for _name in ("notice", "coffee", "tyres"):

    def _poster(p, name=_name):  # on a wall at +Y, origin at its middle
        p.add("card", (200, 196, 184), box((1.9, 0.02, 2.66), (0, 0, 0), r=0))
        p.add("labels", NONE, label(name, 1.9, 2.66, (0, -0.012, 0)))

    prop(f"poster_{_name}", "none")(_poster)


@prop("sign_shop", "none")
def sign_shop(p):  # lit box letters over the shop
    p.add("paint", TEAL, box((13, 0.7, 2.7), (0, 0, 0), r=0.08))
    p.add("labels", NONE, label("fascia", 12.7, 2.5, (0, -0.355, 0)))


@prop("sign_workshop", "none")
def sign_workshop(p):
    p.add("paint", CREAM, box((10.4, 0.4, 1.96), (0, 0, 0), r=0.05))
    p.add("labels", NONE, label("workshop", 10.1, 1.8, (0, -0.205, 0)))


@prop("sign_exit", "none")
def sign_exit(p):
    p.add("paint", (36, 112, 66), box((1.8, 0.2, 0.76), (0, 0, 0), r=0.03))
    p.add("labels", NONE, label("exit", 1.7, 0.68, (0, -0.105, 0)))


# --- Doors and windows -------------------------------------------------------


@prop("steel_door")
def steel_door(p):  # 4.4 x 7.6, hinge at x = 0, opens round Z
    p.add("paint", (112, 122, 118), box((4.3, 0.22, 7.5), (2.2, 0, 3.8), r=0.03))
    for s in (-1, 1):
        p.add("paint", (120, 130, 126), box((3.4, 0.04, 2.7), (2.2, s * 0.115, 5.6), r=0.02), box((3.4, 0.04, 2.6), (2.2, s * 0.115, 2.2), r=0.02))
        p.add("steel", CHROME, box((0.3, 0.06, 0.9), (3.9, s * 0.13, 3.6), r=0.03), rod((3.9, s * 0.12, 3.75), (3.9, s * 0.38, 3.75), 0.06, 8), beam((3.94, s * 0.36, 3.75), (3.3, s * 0.36, 3.75), 0.1, 0.12, r=0.03))


@prop("inner_door")
def inner_door(p):  # 4.0 x 7.4, hinge at x = 0
    p.add("paint", (214, 206, 188), box((3.9, 0.2, 7.3), (2.0, 0, 3.7), r=0.02))
    for s in (-1, 1):
        for z, h in ((5.5, 2.9), (2.0, 2.9)):
            for dx in (-1.25, 1.25):
                p.add("paint", (226, 219, 203), box((0.14, 0.05, h), (2.0 + dx, s * 0.11, z), r=0.01))
            for dz in (-h / 2, h / 2):
                p.add("paint", (226, 219, 203), box((2.6, 0.05, 0.14), (2.0, s * 0.11, z + dz), r=0.01))
        p.add("steel", (178, 152, 92), lathe([(0, 0.34), (0.12, 0.32), (0.16, 0.22), (0.06, 0.12), (0.06, 0), (0, 0)], 12, (3.55, s * 0.1, 3.7), rot(x=90 if s < 0 else -90)))


@prop("glass_door")
def glass_door(p):  # 3.6 x 7.8 shop door, hinge at x = 0
    f = (176, 180, 182)
    p.add("steel", f, box((0.34, 0.2, 7.7), (0.2, 0, 3.9), r=0.02), box((0.34, 0.2, 7.7), (3.4, 0, 3.9), r=0.02), box((2.9, 0.2, 0.7), (1.8, 0, 0.4), r=0.02), box((2.9, 0.2, 0.34), (1.8, 0, 7.6), r=0.02), box((2.9, 0.16, 0.2), (1.8, 0, 3.5), r=0.02))
    p.add("glass", (176, 194, 192), box((2.9, 0.06, 6.8), (1.8, 0, 4.1), r=0), clear=0.72)
    for s in (-1, 1):
        p.add("steel", CHROME, rod((3.2, s * 0.32, 2.7), (3.2, s * 0.32, 4.6), 0.07, 10), rod((3.2, 0, 2.9), (3.2, s * 0.32, 2.9), 0.05, 6), rod((3.2, 0, 4.4), (3.2, s * 0.32, 4.4), 0.05, 6))


@prop("roller_door")
def roller_door(p):  # 13 wide, 11 high, shut; origin at the bottom middle
    ys = []
    for i in range(22):
        z = i * 0.5
        ys += [(0.0, z + 0.02), (-0.09, z + 0.1), (-0.09, z + 0.4), (0.0, z + 0.48)]
    ring = ys + [(0.1, z) for _, z in reversed(ys)]
    p.add("paint", (190, 190, 182), loft([[(x, y, z) for y, z in ring] for x in (-6.5, 6.5)], angle=20))
    p.add("rubber", BLACK, box((13, 0.24, 0.24), (0, 0, 0.1), r=0.04))
    p.add("steel", GREY, box((0.9, 0.16, 0.2), (0, -0.14, 0.9), r=0.03))


@prop("roller_drum", "none")
def roller_drum(p):  # the rolled part above the doorway, origin at its middle
    p.add("paint", (190, 190, 182), rod((-6.6, 0, 0), (6.6, 0, 0), 0.72, 18))
    for x in (-6.75, 6.75):
        p.add("steel", GREY, box((0.16, 1.8, 1.8), (x, 0, 0), r=0.04))


# --- Outside walls and roof ---------------------------------------------------


@prop("ac_unit")
def ac_unit(p):
    p.add("paint", (206, 206, 198), box((3.6, 1.5, 2.8), (0, 0, 1.65), r=0.08))
    p.add("rubber", (30, 30, 31), rod((-0.55, -0.74, 1.65), (-0.55, -0.76, 1.65), 1.12, 24))
    for k in range(5):
        p.add("steel", GREY, tube([(-0.55 + (0.25 + k * 0.21) * math.cos(a), -0.8, 1.65 + (0.25 + k * 0.21) * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 25)], 0.022, 4))
    for a in (0, 90):
        p.add("steel", GREY, box((2.24, 0.04, 0.05), (-0.55, -0.81, 1.65), rot(y=a), r=0))
    for i in range(8):
        p.add("paint", (190, 190, 182), box((0.9, 0.06, 0.1), (1.25, -0.77, 0.7 + i * 0.27), rot(x=-30), r=0))
    for x in (-1.3, 1.3):
        p.add("steel", GREY, box((0.3, 1.7, 0.26), (x, 0, 0.13)))


@prop("roof_vent", "hull")
def roof_vent(p):
    p.add("steel", GREY, rod((0, 0, 0), (0, 0, 2.0), 0.6, 16), lathe([(0, 2.9), (1.0, 2.5), (1.02, 2.4), (0, 2.4)], 18), rod((0, 0, 2.0), (0, 0, 2.4), 0.45, 12), rod((0, 0, 0), (0, 0, 0.12), 1.1, 16))


@prop("roof_ladder", "none")
def roof_ladder(p):  # 18 studs, on a wall at +Y; the game adds the climbing part
    for x in (-0.8, 0.8):
        p.add("steel", GREY, box((0.12, 0.28, 18), (x, 0, 9.6), r=0.02))
        for z in (1.5, 7, 13):
            p.add("steel", GREY, box((0.12, 0.8, 0.12), (x, 0.4, z)))
        p.add("steel", GREY, tube(curve([(x, 0, 18.5), (x, 0.3, 19.6), (x, 1.4, 19.8), (x, 2.2, 19.2), (x, 2.2, 16.2)], 5), 0.08, 6))
    for i in range(17):
        p.add("steel", GREY, rod((-0.8, 0, 1.0 + i), (0.8, 0, 1.0 + i), 0.07, 8))


@prop("downpipe", "none")
def downpipe(p):  # 14 studs, on a wall at +Y
    p.add("steel", GREY, tube([(0, 0.2, 14.4), (0, 0, 13.9), (0, 0, 1.0), (0, -0.15, 0.55), (0, -0.6, 0.35)], 0.22, 12))
    for z in (2.5, 7.5, 12.5):
        p.add("steel", GREY, rod((0, 0, z), (0, 0, z + 0.2), 0.27, 12), box((0.2, 0.4, 0.14), (0, 0.25, z + 0.1)))


@prop("wall_lamp", "none")
def wall_lamp(p):  # on a wall at +Y
    p.add("paint", DARK, box((0.7, 0.3, 0.9), (0, -0.05, 0), r=0.06), box((0.9, 0.9, 0.3), (0, -0.55, 0.3), rot(x=16), r=0.06))
    p.add("glow", (255, 220, 170), box((0.7, 0.66, 0.05), (0, -0.52, 0.13), rot(x=16), r=0), glow=True)


@prop("meter_box", "none")
def meter_box(p):
    p.add("paint", (132, 138, 134), box((2.0, 0.7, 2.8), (0, -0.35, 0), r=0.05), box((1.8, 0.06, 2.6), (0, -0.72, 0), r=0.03))
    p.add("steel", GREY, rod((0, -0.35, 1.4), (0, -0.35, 6.4), 0.11, 8), box((0.2, 0.1, 0.4), (0.7, -0.77, 0), r=0.02))


def steel_box(p, c):  # 20 foot shipping container, doors at -Y
    W, L, H = 8.0, 20.0, 8.6
    prof = []
    n = 26
    for i in range(n):
        y = -L / 2 + 0.4 + i * (L - 0.8) / n
        s = (L - 0.8) / n
        prof += [(y, 0.0), (y + s * 0.36, 0.0), (y + s * 0.5, 0.2), (y + s * 0.86, 0.2)]
    prof.append((L / 2 - 0.4, 0.0))
    for s in (-1, 1):
        ring = [[(s * (W / 2 - 0.05 - d), y, z) for y, d in prof] + [(s * (W / 2 - 0.5), y, z) for y, _ in reversed(prof)] for z in (0.5, H - 0.3)]
        p.add("paint", c, loft(ring, angle=15))
    p.add("paint", c, box((W - 0.3, L - 0.3, 0.14), (0, 0, H - 0.12)), box((W - 0.4, 0.3, H - 0.8), (0, L / 2 - 0.25, H / 2)))
    for x in (-W / 2 + 0.2, W / 2 - 0.2):
        p.add("paint", c, box((0.42, L, 0.42), (x, 0, H - 0.21), r=0.03), box((0.42, L, 0.5), (x, 0, 0.25), r=0.03))
        for y in (-L / 2 + 0.2, L / 2 - 0.2):
            p.add("paint", c, box((0.44, 0.44, H), (x, y, H / 2), r=0.03))
            for z in (0.25, H - 0.25):
                p.add("steel", (110, 112, 112), box((0.56, 0.56, 0.5), (x, y, z), r=0.04))
    p.add("planks", (120, 104, 84), box((W - 0.5, L - 0.5, 0.2), (0, 0, 0.45), r=0))
    for s in (-1, 1):
        p.add("paint", c, box((3.7, 0.2, H - 0.9), (s * 1.88, -L / 2 + 0.12, H / 2), r=0.03))
        for k in range(4):
            p.add("paint", c, box((3.3, 0.1, 0.9), (s * 1.88, -L / 2 - 0.02, 1.4 + k * 1.95), r=0.04))
        for dx in (-0.9, 0.9):
            x = s * 1.88 + dx
            p.add("steel", GREY, rod((x, -L / 2 - 0.2, 0.3), (x, -L / 2 - 0.2, H - 0.3), 0.09, 8), beam((x, -L / 2 - 0.26, 3.6), (x + 0.8, -L / 2 - 0.26, 3.6), 0.1, 0.16))


@prop("container", "box")
def container(p):
    steel_box(p, (54, 92, 112))


@prop("container_red", "box")
def container_red(p):
    steel_box(p, (118, 48, 38))


@prop("container_grey", "box")
def container_grey(p):
    steel_box(p, (128, 132, 128))


@prop("container_green", "box")
def container_green(p):
    steel_box(p, (62, 84, 66))


@prop("log_pile", "hull")
def log_pile(p):
    r = rng(31)
    k = 0
    for row, z in enumerate((0.62, 1.68, 2.74)):
        for i in range(5 - row):
            x, rad = (i - (4 - row) / 2) * 1.24, r.uniform(0.54, 0.62)
            p.add("bark", (220, 210, 200), rod((x, -5 + r.uniform(-0.4, 0.4), z), (x, 5 + r.uniform(-0.4, 0.4), z), rad, 14))
            k += 1


@prop("rock", "hull")
def rock(p):
    r = rng(33)
    verts, faces = [], []
    n, m = 14, 9
    for j in range(m):
        t = math.pi * (j + 0.5) / m
        for i in range(n):
            a = 2 * math.pi * i / n
            d = np.array((math.sin(t) * math.cos(a), math.sin(t) * math.sin(a), math.cos(t)))
            k = 1 + 0.16 * math.sin(3.1 * d[0] + 1) * math.cos(2.7 * d[1]) + 0.1 * math.sin(6 * d[2] + 4 * d[0]) + r.normal(0, 0.035)
            verts.append(d * k * (2.0, 1.5, 1.15) + (0, 0, 0.6))
    p.add("concrete", (138, 136, 128), loft([verts[j * n : (j + 1) * n] for j in range(m)], angle=38))


# --- Trees and plants ---------------------------------------------------------


def frond(w, h, at, out, up, bend=0.0, centre=None, cut=2):
    """A leaf card rooted at `at`, growing along `up`, lit as part of a round crown."""
    up = unit(up)
    side = unit(np.cross(up, out))
    face = np.cross(side, up)
    c = card(w, h, (0.01, 0.0, 0.99, 0.995), (0, 0, h / 2), both=True, cut=cut, bend=bend)
    c.move(at, np.stack([side, -face, up], 1))
    if centre is not None:
        for i, f in enumerate(c.f):
            c.n[i] = unit(c.v[f] - centre)
    return c


def bough(w, h, at, a, slope, fold, centre, cut=2):
    """A drooping branch, folded along its stem so it has body from every side."""
    out = np.array((math.cos(a), math.sin(a), 0.0))
    up = unit(out + (0, 0, slope))
    side = np.array((-math.sin(a), math.cos(a), 0.0))
    over = np.cross(up, side)
    over = over if over[2] > 0 else -over
    verts, uvs = [], []
    for t in np.linspace(0, 1, cut + 1):
        root = at + up * h * t - (0, 0, 0.2 * h * t * t)
        for k in (-1, 0, 1):
            verts.append(root + side * k * w / 2 * math.cos(fold) - over * abs(k) * w / 2 * math.sin(fold))
            uvs.append((0.5 + 0.49 * k, 0.995 * t))
    faces = [[3 * j + i, 3 * j + i + 1, 3 * j + i + 4, 3 * j + i + 3] for j in range(cut) for i in (0, 1)]
    verts, uvs = np.array(verts), np.array(uvs)
    s = Shape(verts, [], [])
    for f in faces:
        n = unit(verts[f] - centre)
        s.f += [f, f[::-1]]
        s.n += [n, n[::-1]]
        s.uv = (s.uv or []) + [uvs[f], uvs[f][::-1]]
    return s


def spruce(p, tall, seed):
    r = rng(seed)
    p.add("bark", (200, 186, 172), rod((0, 0, -1), (0, 0, tall * 0.97), 0.022 * tall + 0.2, 10, end=0.08))
    levels = int(tall / 1.5)
    for k in range(levels):
        t = k / levels
        z = tall * (0.07 + 0.9 * t)
        reach = (tall * 0.2 + 0.8) * (1 - t) ** 0.8 * r.uniform(0.84, 1.12) + 1.1
        n = max(4, round(6 * (1 - t) + 3))
        turn = r.uniform(0, 6.3)
        for i in range(n):
            a = turn + 2 * math.pi * i / n + r.normal(0, 0.18)
            long = reach * r.uniform(0.8, 1.12)
            slope = -0.5 + 0.8 * t + r.normal(0, 0.07)
            p.add("leaf_spruce", NONE, bough(long * 0.95, long, np.array((0, 0, z)), a, slope, math.radians(r.uniform(34, 52)), np.array((0, 0, z - reach * 0.5))))
    p.add("leaf_spruce", NONE, *[frond(1.7, 3.6, (0, 0, tall - 3.2), np.array((math.cos(a), math.sin(a), 0)), (0, 0, 1), centre=np.array((0, 0, tall - 6))) for a in (0.2, 1.8)])


def far_spruce(p, tall, seed):
    """What a spruce looks like from far away: the same shape with a few big branches."""
    r = rng(seed)
    p.add("bark", (200, 186, 172), rod((0, 0, -1), (0, 0, tall * 0.9), 0.022 * tall + 0.2, 4, end=0.08))
    levels = max(8, int(tall / 3.4))
    for k in range(levels):
        t = k / levels
        z, reach = tall * (0.07 + 0.9 * t), (tall * 0.2 + 0.8) * (1 - t) ** 0.8 + 1.1
        n = 5 if t < 0.6 else 4
        for i in range(n):
            a = k * 2.1 + 2 * math.pi * i / n + r.normal(0, 0.12)
            p.add("leaf_spruce", NONE, bough(reach * 1.4, reach * 1.05, np.array((0, 0, z)), a, -0.62 + 0.8 * t, math.radians(50), np.array((0, 0, z - reach * 0.5)), cut=1))
    p.add("leaf_spruce", NONE, *[frond(1.9, tall * 0.13, (0, 0, tall * 0.9), np.array((math.cos(a), math.sin(a), 0)), (0, 0, 1), centre=np.array((0, 0, tall - 6)), cut=1) for a in (0.2, 1.8)])


@prop("spruce_tall_far", "none")
def spruce_tall_far(p):
    far_spruce(p, 44, 51)


@prop("spruce_mid_far", "none")
def spruce_mid_far(p):
    far_spruce(p, 32, 52)


@prop("spruce_small_far", "none")
def spruce_small_far(p):
    far_spruce(p, 16, 53)


@prop("spruce_tall", "none")
def spruce_tall(p):
    spruce(p, 44, 51)


@prop("spruce_mid", "none")
def spruce_mid(p):
    spruce(p, 32, 52)


@prop("spruce_small", "none")
def spruce_small(p):
    spruce(p, 16, 53)


def birch(p, tall, seed, far=False):
    r = rng(seed)
    sway = r.uniform(-1, 1, 2) * tall * 0.035
    trunk = curve([(0, 0, -1), (sway[0] * 0.4, sway[1] * 0.4, tall * 0.3), (*sway, tall * 0.65), (*(sway * 1.8), tall * 0.96)], 1 if far else 5)
    for a, b, t in zip(trunk, trunk[1:], np.linspace(0, 1, len(trunk) - 1)):
        w = (0.017 * tall + 0.16) * (1 - 0.82 * t)
        p.add("birch", NONE, rod(a, b + unit(b - a) * 0.05, w, 4 if far else 10, end=w * 0.95))
    centre = np.array((*(sway * 1.1), tall * 0.62))
    for i in range(17):
        t = r.uniform(0.36, 0.95)
        root = trunk[int(t * (len(trunk) - 1))]
        a = i * 2.4 + r.normal(0, 0.3)
        reach = tall * 0.26 * math.sin(math.pi * min(1, (1.12 - t) * 1.05)) + 1.5
        out = np.array((math.cos(a), math.sin(a), 0))
        tip = root + out * reach * 0.75 + (0, 0, reach * 0.62)
        if not far:
            p.add("birch", (120, 108, 100), rod(root, tip, 0.13, 6, end=0.04))
        for k in range(2 if far else 3):
            at = root + (tip - root) * r.uniform(0.25, 0.85)
            d = out * r.uniform(0.5, 1.1) + (r.normal(0, 0.45), r.normal(0, 0.45), r.uniform(-0.1, 0.8))
            s = (reach * r.uniform(0.75, 1.1) + 1.4) * (1.15 if far else 1)
            p.add("leaf_birch", NONE, frond(s, s, at, unit((r.normal(), r.normal(), 1.2)), d, -0.1 * s, centre, cut=1 if far else 2))


@prop("birch_tall", "none")
def birch_tall(p):
    birch(p, 30, 61)


@prop("birch_mid", "none")
def birch_mid(p):
    birch(p, 22, 62)


@prop("birch_tall_far", "none")
def birch_tall_far(p):
    birch(p, 30, 61, far=True)


@prop("birch_mid_far", "none")
def birch_mid_far(p):
    birch(p, 22, 62, far=True)


@prop("shrub", "none")
def shrub(p):
    r = rng(71)
    for i in range(11):
        a = i * 2.4
        out = np.array((math.cos(a), math.sin(a), 0))
        s = r.uniform(3.4, 4.8)
        p.add("leaf_shrub", NONE, frond(s, s, out * r.uniform(0, 0.8) - (0, 0, 0.35), np.array((-out[1], out[0], 0.5)), out * r.uniform(0.2, 1.1) + (0, 0, 1), -0.3, np.array((0, 0, 0.3))))


def tuft(p, leaf, seed, n, spread, w, h):
    """A patch of standing blades, shaded like the ground under it."""
    r = rng(seed)
    for i in range(n):
        a, d = r.uniform(0, math.pi), spread * math.sqrt(r.random())
        b = r.uniform(0, 2 * math.pi)
        s = r.uniform(0.7, 1.2)
        c = card(w * s, h * s, (0.01, 0.0, 0.99, 0.995), (0, 0, h * s / 2), rot(z=math.degrees(a)), both=True, cut=1)
        c.move((d * math.cos(b), d * math.sin(b), -0.12), rot(x=r.normal(0, 7), y=r.normal(0, 7)))
        c.n = [np.tile(unit((0.0, 0.0, 1.0)), (len(f), 1)) for f in c.f]
        p.add(leaf, NONE, c)


@prop("grass_a", "none")
def grass_a(p):
    tuft(p, "leaf_grass", 81, 13, 3.4, 3.6, 2.7)


@prop("grass_b", "none")
def grass_b(p):
    tuft(p, "leaf_grass", 82, 12, 3.4, 3.0, 1.6)


@prop("weed", "none")
def weed(p):
    tuft(p, "leaf_weed", 83, 4, 0.5, 1.5, 1.1)


if __name__ == "__main__":
    for id, p in PROPS.items():
        lo, hi = p.bounds()
        print(f"{id:22}{p.triangles():7} tris  {len(p.parts):2} parts  {np.round(hi - lo, 1)}")


import props_town  # noqa: E402,F401  (adds its own)
import props_rail  # noqa: E402,F401  the rail yard, which uses the props above
import props_factory  # noqa: E402,F401  the chemical works
import props_hideout  # noqa: E402,F401
import props_home  # noqa: E402,F401  (the hideout's smaller stations)
import props_water  # noqa: E402,F401  the docks and the canal
import props_hills  # noqa: E402,F401  (sawmill, radio hill and checkpoint)
import props_places  # noqa: E402,F401  (small places between the areas, boards, posters)
import props_loose  # noqa: E402,F401  small things that can be kicked about
import props_fields  # noqa: E402,F401  fields, the map's edge and the weir
