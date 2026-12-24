"""Props for the sawmill, the radio hill and the south checkpoint. Same rules as
props.py, which loads this file."""
import math

import numpy as np

from kit import beam, box, curve, lathe, loft, rod, rot, slab, tube
from props import BLACK, CHROME, CREAM, DARK, GREY, ORANGE, RED, WHITE, YELLOW, frond, prop, rng
from props_rail import big_wheel, lorry

IRON, OLIVE, MILL = (74, 74, 72), (78, 86, 62), (58, 92, 74)
BARK, CUT, BOARD = (206, 196, 186), (206, 174, 128), (198, 170, 130)


def log(p, a, b, radius, bark=BARK):
    """A trunk from a to b, a little thinner at b, with sawn ends."""
    a, b = np.asarray(a, float), np.asarray(b, float)
    along = (b - a) / np.linalg.norm(b - a)
    p.add("bark", bark, rod(a, b, radius, 14, end=radius * 0.9))
    p.add("planks", CUT, rod(a - along * 0.03, a + along * 0.05, radius * 0.9, 14), rod(b - along * 0.05, b + along * 0.03, radius * 0.81, 14))


def heap(seed, long, wide, high):
    """A loose heap: long along X."""
    r, n, rings = rng(seed), 26, []
    for t in np.linspace(0, 1, 8):
        k = math.cos(t * math.pi / 2) ** 0.8
        a = np.linspace(0, 2 * math.pi, n, endpoint=False)
        bump = 1 + 0.07 * np.sin(3 * a + seed) + 0.05 * np.sin(5 * a + 2 * seed) + r.normal(0, 0.012, n)
        rings.append(np.stack([long / 2 * k * bump * np.cos(a), wide / 2 * k * bump * np.sin(a), np.full(n, high * math.sin(t * math.pi / 2) ** 1.5)], 1))
    return loft(rings, angle=70)


def boards(p, seed, wide, long, z, layers, each=0.24, colour=BOARD):
    """Layers of sawn boards along Y with sticks between; returns the top."""
    r = rng(seed)
    for k in range(layers):
        for y in np.linspace(-long / 2 + 0.8, long / 2 - 0.8, 4):
            p.add("planks", (150, 128, 100), box((wide, 0.22, 0.12), (0, y, z + 0.06), r=0))
        z += 0.12
        many = 6
        w = wide / many
        for i in range(many):
            tone = r.uniform(0.86, 1.08)
            p.add("planks", tuple(int(min(255, c * round(tone, 1))) for c in colour),
                  box((w - 0.05, long + r.uniform(-0.5, 0.2), each), ((i + 0.5) * w - wide / 2, r.uniform(-0.15, 0.15), z + each / 2), r=0.02))
        z += each
    return z


# --- Sawmill -------------------------------------------------------------------


@prop("log_stack", "hull")
def log_stack(p):  # 26 long along Y, 10 wide, held by posts
    r = rng(3)
    for y in (-9, 0, 9):
        p.add("planks", (112, 92, 70), box((9.8, 0.7, 0.5), (0, y, 0.25), r=0.04))
        for x in (-4.75, 4.75):
            p.add("paint", (96, 62, 44), beam((x, y, 0), (x * 1.02, y, 7.4), 0.34, 0.34))
    z, row = 0.5, 0
    counts = (5, 4, 5, 4, 3)
    for many in counts:
        rad = 0.88
        for i in range(many):
            x = (i - (many - 1) / 2) * 1.82
            e = r.uniform(-0.9, 0.9, 2)
            size = rad * r.uniform(0.93, 1.02)
            a, b = (x, -12 + e[0], z + rad), (x, 12 + e[1], z + rad)
            log(p, a, b, size) if r.random() < 0.6 else log(p, b, a, size)
        z += 1.58
        row += 1
    # One has rolled off
    log(p, (-3.9, -11, 0.5), (-4.0, -4.5, 0.5), 0.3)


@prop("log_deck", "hull")
def log_deck(p):  # three logs on the ground, 20 long along Y
    log(p, (-1.7, -9.6, 0.86), (-1.9, 9.4, 0.82), 0.86)
    log(p, (0.1, 8.8, 0.92), (0.2, -10.0, 0.86), 0.92)
    log(p, (2.4, -8.4, 0.72), (3.4, 9.8, 0.66), 0.72)


@prop("plank_stack")
def plank_stack(p):  # 7 wide, 16 long along Y, 6 high: two packs drying
    for y in (-6, 0, 6):
        p.add("planks", (112, 92, 70), box((6.6, 0.5, 0.45), (0, y, 0.22), r=0.03))
    top = boards(p, 5, 6.6, 15.4, 0.45, 7)
    for y in (-5, 5):
        p.add("planks", (112, 92, 70), box((6.6, 0.4, 0.4), (0, y, top + 0.2), r=0.03))
        p.add("steel", GREY, box((6.72, 0.12, 0.04), (0, y * 0.7, top + 0.02), r=0), *(box((0.04, 0.12, top - 0.4), (x, y * 0.7, top / 2 + 0.2), r=0) for x in (-3.36, 3.36)))
    boards(p, 6, 6.2, 14.6, top + 0.4, 5)


@prop("sawdust", "hull")
def sawdust(p):  # heap under the saws, 9 by 6
    p.add("plaster", (206, 170, 118), heap(4, 9, 6, 1.7))


@prop("plank_loose", "none")
def plank_loose(p):  # a few boards on the ground
    r = rng(8)
    for i in range(6):
        p.add("planks", BOARD, box((0.95, r.uniform(7, 12), 0.2), (r.normal(0, 1.4), r.normal(0, 0.8), 0.1 + 0.17 * (i // 2) + 0.03 * (i % 2)), rot(z=r.normal(0, 16)), r=0.02))


@prop("band_saw", "exact")
def band_saw(p):  # 20 long along X; the log travels along X past the blade
    # Bed: rails with a carriage and a log being cut
    for y in (-2.6, 0.2):
        p.add("paint", IRON, box((20, 0.4, 0.6), (0, y, 1.0), r=0.03))
        p.add("steel", CHROME, box((20, 0.16, 0.14), (0, y, 1.37), r=0))
    for x in np.linspace(-9, 9, 6):
        p.add("paint", IRON, box((0.5, 3.4, 0.7), (x, -1.2, 0.35), r=0.03))
    for x in (-8, -4, 5, 8.6):
        p.add("paint", YELLOW, box((0.5, 3.2, 0.3), (x, -1.2, 1.6), r=0.03), beam((x, 0.3, 1.6), (x, 0.3, 3.8), 0.35, 0.35))
        p.add("steel", GREY, rod((x, 0.3, 3.2), (x, -0.3, 2.9), 0.1, 8))
    log(p, (-9.4, -1.1, 2.75), (0.2, -1.1, 2.75), 1.0)
    p.add("bark", BARK, slab([(math.cos(a), math.sin(a)) for a in np.linspace(math.pi, 2 * math.pi, 9)], 9, (5, -1.1, 2.75), rot(z=90)))
    p.add("planks", CUT, box((9, 1.98, 0.05), (5, -1.1, 2.76), r=0))
    # Saw head: two big wheels in a hood on a portal
    for x in (0.9, 3.1):
        p.add("paint", MILL, box((0.7, 0.7, 7.4), (x, 2.4, 3.7), r=0.05))
    p.add("paint", MILL, box((3.4, 1.3, 1.6), (2, 2.6, 7.6), r=0.12))
    hood = [(1.75 * math.cos(a), 1.75 * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 24, endpoint=False)]
    for z in (1.95, 8.9):
        p.add("paint", MILL, slab(hood, 0.9, (2, 1.3, z), r=0.08))
        p.add("paint", YELLOW, slab([(a * 0.72, b * 0.72) for a, b in hood], 0.08, (2, 0.82, z), r=0.02))
        p.add("steel", GREY, rod((2, 0.85, z), (2, 0.66, z), 0.3, 14), rod((2, 1.7, z), (2, 2.6, z), 0.3, 12))
    p.add("paint", MILL, box((0.9, 0.9, 3.0), (3.35, 1.3, 5.6), r=0.05))
    p.add("steel", (206, 208, 208), box((0.5, 0.04, 6.6), (0.5, 1.2, 5.4), r=0))
    p.add("paint", RED, box((0.9, 0.7, 0.9), (0.5, 1.25, 4.4), r=0.06))
    # Motor, belt guard, switch box and its cable
    p.add("paint", (70, 96, 122), rod((3.6, 3.2, 1.3), (6.4, 3.2, 1.3), 0.95, 18, r=0.12), box((2.4, 1.8, 0.4), (5, 3.2, 0.2), r=0.03))
    for i in range(9):
        p.add("paint", (70, 96, 122), rod((3.95 + i * 0.26, 3.2, 1.3), (4.03 + i * 0.26, 3.2, 1.3), 1.06, 18))
    p.add("paint", YELLOW, box((0.5, 2.6, 2.4), (3.4, 2.5, 1.5), r=0.08))
    p.add("paint", GREY, box((1.6, 0.6, 2.2), (-2.4, 3.3, 4.2), r=0.05), box((0.3, 0.3, 3.2), (-2.4, 3.4, 1.6)))
    p.add("plastic", RED, rod((-2.4, 3.0, 4.6), (-2.4, 2.84, 4.6), 0.26, 14, r=0.04))
    p.add("plastic", (50, 130, 70), rod((-2.4, 3.0, 3.9), (-2.4, 2.88, 3.9), 0.18, 14, r=0.03))
    p.add("rubber", BLACK, tube(curve([(-2.4, 3.5, 3.2), (-1.2, 3.6, 0.3), (1.6, 3.6, 0.2), (3.7, 3.4, 0.9)], 5), 0.09, 6))


@prop("roller_table", "exact")
def roller_table(p):  # 30 long along X, 5 deep, boards on it
    for y in (-2.1, 2.1):
        p.add("paint", MILL, box((30, 0.3, 0.7), (0, y, 2.6), r=0.03))
    for x in np.linspace(-13.6, 13.6, 6):
        for y in (-2.1, 2.1):
            p.add("paint", IRON, box((0.4, 0.4, 2.3), (x, y, 1.15), r=0.02), box((0.9, 0.9, 0.1), (x, y, 0.05), r=0.02))
        p.add("paint", IRON, box((0.3, 4.2, 0.3), (x, 0, 0.9), r=0.02))
    for x in np.linspace(-14.4, 14.4, 17):
        p.add("steel", (168, 170, 170), rod((x, -1.95, 2.75), (x, 1.95, 2.75), 0.27, 12))
    r = rng(9)
    for x, y, long in ((-6, -0.9, 13), (-5.2, 0.2, 13), (-6.4, 1.2, 12), (8, -0.6, 10)):
        p.add("planks", BOARD, box((long, 0.98, 0.24), (x, y, 3.14), rot(z=r.normal(0, 1.4)), r=0.02))
    p.add("planks", BOARD, box((12, 0.98, 0.24), (-5.5, -0.2, 3.38), rot(z=2.5), r=0.02))


@prop("chip_blower", "exact")
def chip_blower(p):  # dust pipe and cyclone, stands outside the hall, wall at +Y
    for x in (-2.2, 2.2):
        for y in (-2.2, 2.2):
            p.add("paint", IRON, beam((x * 1.15, y * 1.15, 0), (x, y, 11), 0.35, 0.35))
        p.add("paint", IRON, beam((x * 1.12, -2.4, 2), (x, 2.2, 9), 0.2, 0.2), beam((x * 1.12, 2.4, 2), (x, -2.2, 9), 0.2, 0.2))
    p.add("steel", (186, 188, 186), lathe([(0, 5), (0.7, 5), (0.7, 6), (2.7, 11), (2.7, 17), (2.5, 17.3), (1.0, 17.6), (1.0, 19), (0, 19)], 24, angle=30))
    p.add("steel", GREY, lathe([(1.8, 19.4), (0, 20.4)], 20), *(rod((0.8 * math.cos(a), 0.8 * math.sin(a), 19), (0.8 * math.cos(a), 0.8 * math.sin(a), 19.6), 0.08, 6) for a in (0, 2.1, 4.2)))
    for z in (11, 14, 17):
        p.add("steel", GREY, lathe([(2.7, z - 0.12), (2.86, z - 0.12), (2.86, z + 0.12), (2.7, z + 0.12)], 24))
    p.add("steel", (186, 188, 186), tube(curve([(1.9, 0.6, 15.6), (1.9, 4, 15.6), (1.9, 6.6, 15.2), (1.9, 8.4, 14.8)], 5), 0.8, 14))
    p.add("plaster", (206, 170, 118), heap(7, 7, 7, 2.6))


@prop("log_loader", "exact")
def log_loader(p):  # wheel loader, 20 long, grab at -Y holding a log
    c = (206, 148, 40)
    for y in (-3.4, 5.0):
        for x in (-3.3, 3.3):
            big_wheel(p, x, y, r=2.35, hub=(196, 142, 44))
        p.add("steel", IRON, rod((-3.2, y, 2.35), (3.2, y, 2.35), 0.4, 12))
    # Rear body with the engine, front frame, joint between
    p.add("paint", c, loft([[(-2.2, 1.6, z), (2.2, 1.6, z), (2.2, 9.4 - k, z), (-2.2, 9.4 - k, z)] for z, k in ((3.0, 0.2), (3.4, 0), (6.4, 0), (6.9, 0.5))], angle=30))
    p.add("paint", DARK, box((3.6, 0.1, 2.4), (0, 9.44, 4.9), r=0.03), box((4.9, 0.7, 1.4), (0, 9.3, 2.9), r=0.08))
    for i in range(7):
        p.add("paint", BLACK, box((3.4, 0.08, 0.12), (0, 9.52, 3.95 + i * 0.32), r=0))
        for x in (-2.23, 2.23):
            p.add("paint", BLACK, box((0.06, 2.2, 0.12), (x, 7.4, 4.2 + i * 0.28), r=0))
    p.add("paint", c, box((2.4, 5.6, 1.6), (0, -2.6, 3.4), r=0.1), *(box((1.5, 3.0, 0.2), (x, -3.4, 4.9), r=0.08) for x in (-3.2, 3.2)))
    p.add("steel", IRON, rod((0, 0.9, 2.2), (0, 0.9, 4.6), 0.55, 14))
    p.add("steel", (70, 60, 54), tube([(1.4, 6.6, 6.8), (1.4, 6.6, 9.0), (1.4, 6.9, 9.5)], 0.2, 10))
    # Cab
    for x in (-1.9, 1.9):
        for y in (0.9, 4.6):
            p.add("paint", DARK, box((0.26, 0.26, 4.6), (x, y, 8.9), r=0.03))
        p.add("glass", (120, 140, 140), box((0.06, 3.5, 4.2), (x, 2.75, 8.9), r=0), clear=0.6)
    for y in (0.9, 4.6):
        p.add("glass", (120, 140, 140), box((3.6, 0.06, 4.2), (0, y, 8.9), r=0), clear=0.6)
    p.add("paint", c, box((4.5, 4.6, 0.5), (0, 2.75, 11.4), r=0.14), box((4.2, 4.2, 0.3), (0, 2.75, 6.75), r=0.04))
    p.add("rubber", BLACK, box((1.7, 1.6, 0.5), (0, 3.4, 7.7), r=0.12), box((1.7, 0.4, 2), (0, 4.2, 8.8), r=0.12), rod((0, 1.4, 6.9), (0, 1.9, 8.6), 0.1, 8), rod((0, 1.84, 8.55), (0, 1.94, 8.68), 0.7, 18))
    for x in (-1.5, 1.5):
        p.add("glass", CREAM, box((0.8, 0.14, 0.5), (x, 0.45, 11.4), r=0.04))
        p.add("paint", IRON, box((0.9, 1.5, 0.14), (x * 1.75, 2.6, 2.4 + 1.6), r=0.02), box((0.9, 1.2, 0.14), (x * 1.75, 2.6, 5.4), r=0.02))
    p.add("glow", ORANGE, rod((0, 4, 11.6), (0, 4, 12.1), 0.28, 12, r=0.08), glow=True)
    # Arms and grab
    for x in (-1.35, 1.35):
        p.add("paint", c, slab([(0, 0), (0.5, -0.5), (3.6, 0.3), (6.0, -2.2), (6.6, -1.8), (4.2, 1.6), (0.2, 0.9)], 0.45, (x, -1.0, 5.4), rot(z=-90), r=0.05))
        p.add("steel", CHROME, rod((x, -2.2, 3.6), (x, -5.4, 4.6), 0.18, 10))
        p.add("steel", DARK, rod((x, -1.2, 3.3), (x, -3.6, 4.05), 0.3, 12))
    p.add("paint", IRON, box((6.4, 0.6, 1.6), (0, -7.4, 3.6), r=0.06))
    for x in (-2.6, -0.9, 0.9, 2.6):
        p.add("paint", IRON, beam((x, -7.4, 3.0), (x, -9.9, 2.4), 0.3, 0.4), tube([(x, -7.4, 4.3), (x, -8.4, 5.5), (x, -9.5, 5.2), (x, -10, 4.2)], 0.2, 8))
    log(p, (-6.4, -8.7, 3.6), (6.2, -8.7, 3.6), 0.95)


@prop("truck_logs", "exact")
def truck_logs(p):  # nose to -Y, 38 long, half loaded
    lorry(p, 18.8, (52, 96, 74), (10.2, 14.4))
    p.add("paint", IRON, box((8, 0.4, 5.4), (0, -11.2, 6.0), r=0.04))
    for y in (-8, -1, 6, 13):
        p.add("paint", IRON, box((8.4, 0.7, 0.7), (0, y, 3.8), r=0.04))
        for x in (-4.0, 4.0):
            p.add("paint", ORANGE, beam((x, y, 3.6), (x * 1.03, y, 10.2), 0.35, 0.35))
    r, z = rng(12), 4.15
    for many in (4, 3, 2):
        for i in range(many):
            x = (i - (many - 1) / 2) * 1.86 - (0.0 if many > 2 else 1.0)
            log(p, (x, -10.4 + r.uniform(0, 0.8), z + 0.9), (x, 16.4 + r.uniform(-1, 1.4), z + 0.86), 0.9)
        z += 1.62
    p.add("cloth", (196, 120, 40), tube(curve([(-4.1, 2.4, 4), (-3.2, 2.4, 6.8), (-1.6, 2.4, 9.05), (0.6, 2.4, 8.2), (2.9, 2.4, 6.6), (4.1, 2.4, 4)], 5), 0.07, 5))


@prop("fuel_tank", "exact")
def fuel_tank(p):  # 12 long along X, on legs, tap at -Y
    p.add("paint", (148, 60, 44), lathe([(0, -5.8), (1.4, -5.6), (2.3, -4.9), (2.45, -4.3), (2.45, 4.3), (2.3, 4.9), (1.4, 5.6), (0, 5.8)], 26, (0, 0, 4.4), rot(y=90), angle=30))
    for x in (-3.8, 3.8):
        p.add("paint", IRON, box((0.5, 4.4, 0.6), (x, 0, 1.9), r=0.03))
        for y in (-2, 2):
            p.add("paint", IRON, beam((x, y * 1.15, 0), (x, y, 3.2), 0.4, 0.4), box((1, 1, 0.12), (x, y * 1.15, 0.06), r=0.02))
        p.add("steel", GREY, lathe([(2.46, -0.14), (2.54, -0.14), (2.54, 0.14), (2.46, 0.14)], 26, (x, 0, 4.4), rot(y=90)))
    p.add("steel", GREY, rod((0, 0, 6.7), (0, 0, 7.1), 0.6, 16, r=0.05), tube([(2.6, 0, 6.7), (2.6, 0, 7.3), (2.6, -0.5, 7.4)], 0.12, 8))
    p.add("steel", CHROME, rod((-4.8, -1.4, 2.6), (-4.8, -2.7, 2.5), 0.14, 10), rod((-4.8, -2.3, 2.6), (-4.8, -2.3, 3.0), 0.06, 8))
    p.add("plastic", RED, box((0.7, 0.14, 0.14), (-4.8, -2.3, 3.0), r=0.04))
    p.add("rubber", BLACK, tube(curve([(-4.8, -2.7, 2.5), (-4.6, -3.0, 1.2), (-3.4, -3.0, 0.3), (-1.8, -2.7, 0.14), (-0.6, -2.9, 0.14)], 5), 0.13, 8))
    p.add("soil", (96, 90, 84), heap(11, 3, 2, 0.06))


# --- Radio hill ------------------------------------------------------------------


@prop("radio_mast", "exact")
def radio_mast(p):  # 160 high lattice, 10 wide at the foot, red and white
    levels = [0, 13, 25, 36, 47, 58, 69, 80, 91, 102, 113, 124, 135, 146]
    half = lambda z: 4.6 - 3.5 * min(1, z / 113)
    for k, (a, b) in enumerate(zip(levels, levels[1:])):
        c = (176, 52, 40) if (k // 2) % 2 == 0 else (222, 222, 216)
        u, v = half(a), half(b)
        thick = 0.5 if a < 58 else 0.34
        for i in range(4):
            s, t = [(-1, -1), (1, -1), (1, 1), (-1, 1)][i], [(1, -1), (1, 1), (-1, 1), (-1, -1)][i]
            p.add("paint", c, beam((s[0] * u, s[1] * u, a), (s[0] * v, s[1] * v, b), thick, thick, r=0),
                  beam((s[0] * v, s[1] * v, b), (t[0] * v, t[1] * v, b), thick * 0.6, thick * 0.6, r=0),
                  beam((s[0] * u, s[1] * u, a), (t[0] * v, t[1] * v, b), thick * 0.5, thick * 0.5, r=0),
                  beam((t[0] * u, t[1] * u, a), (s[0] * v, s[1] * v, b), thick * 0.5, thick * 0.5, r=0))
    for x in (-4.6, 4.6):
        for y in (-4.6, 4.6):
            p.add("concrete", (176, 174, 168), box((2.2, 2.2, 1.0), (x, y, 0.3), r=0.06))
    # Dishes, panels and the whip on top
    for z, a, size in ((92, 20, 2.6), (104, 160, 2.2), (117, -70, 1.8)):
        turn = rot(z=a)
        out = turn @ np.array((0, -half(z) - 0.9, 0)) + (0, 0, z)
        p.add("paint", WHITE, lathe([(size, 0.9), (size * 0.7, 0.35), (0, 0), (size * 0.7, 0.25), (size, 0.8)], 22, out, turn @ rot(x=90)))
        p.add("steel", GREY, rod(turn @ np.array((0, 0, 0)) + (0, 0, z), out, 0.16, 8))
    for i in range(3):
        t = rot(z=i * 120)
        p.add("paint", (208, 210, 208), box((1.1, 0.4, 6.4), t @ np.array((0, -2.4, 0)) + (0, 0, 138), t, r=0.06))
        p.add("steel", GREY, rod((0, 0, 138), t @ np.array((0, -2.3, 0)) + (0, 0, 138), 0.1, 8))
    p.add("paint", (176, 52, 40), rod((0, 0, 146), (0, 0, 160), 0.22, 10, end=0.08))
    for z, x in ((80, 2.3), (146.4, 0)):
        p.add("glow", (255, 60, 40), rod((x, 0, z), (x, 0, z + 0.8), 0.36, 12, r=0.1), glow=True)
    p.add("rubber", BLACK, *(tube([(x, 0.4, 0.4), (x, 0.4, 5), (x * 0.5, 0.2, 113)], 0.1, 6) for x in (-0.5, 0, 0.5)))
    # Ladder in the middle with a cage at the bottom
    for x in (-0.7, 0.7):
        p.add("steel", GREY, beam((x, -0.6, 0), (x, -0.6, 112), 0.12, 0.12, r=0))
    p.add("steel", GREY, *(rod((-0.7, -0.6, z), (0.7, -0.6, z), 0.05, 5) for z in range(2, 60, 2)))


@prop("mast_wire", "none")
def mast_wire(p):  # one stay from 80 high down to its block, 46 out along -Y
    a, b = np.array((0, -2, 80.0)), np.array((0, -46, 1.2))
    line = [a + (b - a) * t - (0, 0, 2.2 * math.sin(t * math.pi)) for t in np.linspace(0, 1, 12)]
    p.add("steel", GREY, tube(line, 0.09, 6))
    for t in (0.3, 0.6):
        q = a + (b - a) * t - (0, 0, 2.2 * math.sin(t * math.pi))
        p.add("paint", ORANGE, lathe([(0, -0.5), (0.4, -0.2), (0.4, 0.2), (0, 0.5)], 12, q))
    p.add("concrete", (176, 174, 168), box((3, 4, 1.6), (0, -46.6, 0.5), r=0.08))
    p.add("steel", IRON, rod((0, -46, 1.2), (0, -46.4, 0.9), 0.24, 8))


@prop("satellite_dish", "exact")
def satellite_dish(p):  # looks up over -Y
    p.add("concrete", (176, 174, 168), box((6.4, 6.4, 0.7), (0, 0.4, 0.35), r=0.06))
    p.add("paint", GREY, rod((0, 0.6, 0.7), (0, 0.6, 5.4), 0.55, 16), box((1.5, 1.9, 1.6), (0, 0.5, 5.9), r=0.1))
    turn = rot(x=52)
    at = np.array((0, -0.9, 7.2))
    bowl = [(0, 0), (2.6, 0.28), (4.4, 0.8), (6.0, 1.6), (6.05, 1.75), (4.4, 0.95), (2.6, 0.42), (0, 0.14)]
    p.add("paint", (216, 216, 210), lathe(bowl, 36, at, turn, angle=50))
    tip = at + turn @ np.array((0, 0, 4.4))
    for a in (0.5, 2.6, 4.7):
        p.add("paint", GREY, rod(at + turn @ np.array((5.4 * math.cos(a), 5.4 * math.sin(a), 1.3)), tip, 0.09, 6))
    p.add("paint", DARK, rod(tip, tip + turn @ np.array((0, 0, -1.1)), 0.42, 14, r=0.05))
    for x in (-1.6, 1.6):
        p.add("paint", GREY, beam((x, 0.8, 5.6), at + turn @ np.array((x * 1.4, 1.6, 0.3)), 0.28, 0.28))
    p.add("rubber", BLACK, tube(curve([(0.5, 0.9, 5.4), (0.8, 1.3, 3), (0.8, 1.4, 0.9), (1.8, 2.6, 0.75)], 5), 0.1, 6))


@prop("generator")
def generator(p):  # 10 long along X, doors at -Y
    p.add("paint", IRON, box((10, 4.8, 0.7), (0, 0, 0.35), r=0.04))
    p.add("paint", OLIVE, box((9.6, 4.5, 5.0), (0, 0, 3.2), r=0.14), box((9.8, 4.7, 0.2), (0, 0, 5.76), r=0.06))
    for x in (-3.1, 0.1):
        p.add("paint", OLIVE, box((3.0, 0.1, 4.0), (x, -2.28, 3.1), r=0.03))
        p.add("steel", CHROME, box((0.16, 0.16, 0.7), (x + 1.15, -2.36, 3.2), r=0.04))
        for i in range(6):
            p.add("paint", BLACK, box((2.1, 0.05, 0.12), (x, -2.34, 1.6 + i * 0.28), r=0))
    p.add("paint", DARK, box((2.4, 0.1, 2.6), (3.3, -2.28, 3.9), r=0.04))
    for x, c in ((2.6, WHITE), (3.3, WHITE), (4.0, WHITE)):
        p.add("plastic", c, rod((x, -2.33, 4.6), (x, -2.37, 4.6), 0.27, 16))
        p.add("paint", RED, box((0.04, 0.02, 0.24), (x + 0.05, -2.38, 4.66), rot(y=35), r=0))
    for x, c in ((2.6, RED), (3.1, (50, 130, 70)), (3.6, YELLOW)):
        p.add("plastic", c, rod((x, -2.33, 3.6), (x, -2.42, 3.6), 0.13, 10))
    for x in (-4.82, 4.82):
        p.add("paint", BLACK, box((0.06, 3.4, 3.2), (x, 0, 3.3), r=0))
        for i in range(8):
            p.add("paint", OLIVE, box((0.12, 3.4, 0.14), (x, 0, 1.9 + i * 0.4), rot(y=30 if x > 0 else -30), r=0))
    p.add("rust", (150, 110, 90), tube([(-3.4, 0.8, 5.8), (-3.4, 0.8, 6.6), (-3.8, 0.8, 7.0), (-4.4, 0.8, 7.0)], 0.28, 12))
    p.add("rubber", BLACK, tube(curve([(4.6, -2.3, 2.2), (5.0, -2.9, 0.6), (4.2, -3.4, 0.14), (2.0, -3.6, 0.14)], 5), 0.14, 7))


@prop("radio_rack")
def radio_rack(p):  # 14 wide, on a wall at +Y; worked from -Y
    r = rng(21)
    for i in range(3):
        x = -4.7 + i * 4.7
        p.add("paint", (92, 100, 96), box((4.6, 2.2, 7.4), (x, 0.1, 3.7), r=0.06))
        z = 0.7
        while z < 6.6:
            h = float(r.choice([0.9, 1.3, 1.8]))
            h = min(h, 7.0 - z)
            tone = [(58, 62, 62), (74, 80, 78), (120, 124, 118)][int(r.integers(3))]
            p.add("paint", tone, box((4.1, 0.14, h - 0.08), (x, -1.02, z + h / 2), r=0.03))
            kind = int(r.integers(4))
            y = -1.12
            if kind == 0:  # receiver: dial and knobs
                p.add("plastic", (226, 206, 150), box((1.7, 0.05, h * 0.45), (x - 0.7, y, z + h * 0.58), r=0.01))
                p.add("paint", RED, box((0.04, 0.02, h * 0.42), (x - 0.5, y - 0.04, z + h * 0.58), r=0))
                for k in range(3):
                    p.add("plastic", BLACK, rod((x + 0.6 + k * 0.5, y + 0.05, z + h * 0.45), (x + 0.6 + k * 0.5, y - 0.16, z + h * 0.45), 0.18, 14, r=0.03))
            elif kind == 1:  # meters and lamps
                for k in range(3):
                    p.add("plastic", CREAM, rod((x - 1.3 + k * 0.9, y + 0.05, z + h * 0.55), (x - 1.3 + k * 0.9, y - 0.05, z + h * 0.55), min(0.34, h * 0.33), 16))
                    p.add("paint", BLACK, box((0.03, 0.02, 0.3), (x - 1.3 + k * 0.9, y - 0.06, z + h * 0.58), rot(y=r.uniform(-40, 40)), r=0))
                p.add("glow", (90, 220, 110), box((0.14, 0.05, 0.14), (x + 1.5, y, z + h * 0.6), r=0.02), glow=True)
            elif kind == 2 and h > 1.1:  # tape recorder
                for k in (-0.75, 0.75):
                    p.add("plastic", (180, 170, 150), rod((x + k, y + 0.05, z + h * 0.55), (x + k, y - 0.08, z + h * 0.55), min(0.62, h * 0.38), 22))
                    p.add("steel", CHROME, rod((x + k, y - 0.05, z + h * 0.55), (x + k, y - 0.16, z + h * 0.55), 0.14, 10))
            else:  # rows of switches
                for a in range(8):
                    for b in range(max(1, int(h / 0.5))):
                        p.add("steel", CHROME, box((0.07, 0.16, 0.18), (x - 1.6 + a * 0.45, y, z + 0.35 + b * 0.45), rot(x=20 if r.random() < 0.5 else -20), r=0))
            for sx in (-1.9, 1.9):
                p.add("steel", CHROME, rod((x + sx, y + 0.06, z + h / 2), (x + sx, y, z + h / 2), 0.06, 6))
            z += h
    p.add("paint", (112, 104, 92), box((9.2, 1.6, 0.16), (-2.4, -1.7, 2.9), r=0.03))
    p.add("plastic", BLACK, rod((-3.4, -1.9, 2.98), (-3.4, -1.9, 3.1), 0.32, 14, r=0.03), tube([(-3.4, -1.9, 3.1), (-3.4, -1.9, 3.7), (-3.4, -2.2, 4.0)], 0.05, 6), box((0.24, 0.3, 0.24), (-3.4, -2.28, 4.05), r=0.06))
    ring = [(-1.2 + 0.42 * math.cos(a), -1.8 + 0.1 * math.sin(a), 3.1 + 0.42 * abs(math.sin(a))) for a in np.linspace(0, math.pi, 10)]
    p.add("rubber", BLACK, tube(ring, 0.06, 6), rod((-1.7, -1.8, 3.12), (-1.52, -1.8, 3.12), 0.26, 12), rod((-0.88, -1.8, 3.12), (-0.7, -1.8, 3.12), 0.26, 12))


# --- Checkpoint -------------------------------------------------------------------


@prop("barrier_arm", "exact")
def barrier_arm(p):  # 22 wide along X, hinge at -X, the far end up
    p.add("paint", (190, 192, 188), box((1.3, 1.5, 3.6), (-10.2, 0, 1.8), r=0.08))
    p.add("paint", DARK, box((1.0, 0.06, 1.3), (-10.2, -0.77, 2.5), r=0.02))
    p.add("concrete", (176, 174, 168), box((2.4, 2.4, 0.4), (-10.2, 0, 0.15), r=0.05))
    lean = math.radians(8)
    at = lambda d: (-10.2 + d * math.cos(lean), 0, 3.3 + d * math.sin(lean))
    n = 10
    for i in range(n):
        p.add("paint", (190, 44, 36) if i % 2 == 0 else (226, 226, 220), beam(at(0.6 + i * 2.0), at(2.6 + i * 2.0), 0.22, 0.5))
    p.add("paint", IRON, beam(at(-1.0), at(0.6), 0.3, 0.6))
    p.add("steel", GREY, rod((-10.2, -0.9, 3.3), (-10.2, 0.9, 3.3), 0.3, 14))
    p.add("glow", (255, 60, 40), rod((-10.2, 0, 3.6), (-10.2, 0, 4.2), 0.28, 12, r=0.08), glow=True)
    p.add("paint", (190, 192, 188), box((0.4, 0.5, 3.2), (10.4, 0, 1.6), r=0.04))


@prop("wire_coil", "none")
def wire_coil(p):  # 14 studs of razor wire along X on the ground
    turns, n = 15, 15 * 12
    t = np.linspace(0, turns * 2 * math.pi, n)
    r = 1.35 + 0.12 * np.sin(t * 0.31)
    path = np.stack([np.linspace(-7, 7, n), r * np.cos(t), 1.35 + r * np.sin(t)], 1)
    p.add("steel", (150, 152, 152), tube(path, 0.045, 4))
    for q, a in zip(path[::4], t[::4]):
        p.add("steel", (170, 172, 172), box((0.36, 0.02, 0.1), q, rot(x=math.degrees(a), z=20), r=0))
    for x in (-6.8, 0, 6.8):
        p.add("rust", (150, 110, 90), rod((x, 0, 0), (x, 0, 3.0), 0.09, 6))


@prop("stop_board", "hull")
def stop_board(p):  # "stop" boards on a stand, read from -Y
    p.add("paint", IRON, *(beam((x, -1.0, 0), (x, 0, 4.6), 0.16, 0.16) for x in (-1.7, 1.7)), *(beam((x, 1.0, 0), (x, 0, 4.6), 0.16, 0.16) for x in (-1.7, 1.7)))
    p.add("paint", (226, 226, 220), box((4.2, 0.14, 2.2), (0, -0.4, 3.6), rot(x=-12), r=0.03))
    for i in range(5):
        p.add("paint", (190, 44, 36), box((0.42, 0.06, 2.1), (-1.68 + i * 0.84, -0.49, 3.6), rot(x=-12), r=0))


@prop("search_light", "exact")
def search_light(p):  # on a tripod, shines to -Y
    for a in (90, 210, 330):
        q = (1.7 * math.cos(math.radians(a)), 1.7 * math.sin(math.radians(a)), 0)
        p.add("paint", IRON, beam(q, (0, 0, 3.8), 0.18, 0.18))
    p.add("paint", OLIVE, rod((0, 0.9, 5.2), (0, -0.9, 5.0), 1.15, 24, r=0.08), rod((0, 0.9, 5.2), (0, 1.3, 5.25), 0.7, 18, r=0.06))
    p.add("glow", (255, 246, 224), rod((0, -0.88, 5.0), (0, -0.98, 4.99), 1.0, 24), glow=True)
    p.add("paint", IRON, *(box((0.16, 0.4, 2.0), (x, 0, 4.7), r=0.03) for x in (-1.26, 1.26)), box((2.7, 0.4, 0.2), (0, 0, 3.8), r=0.03))
    p.add("rubber", BLACK, tube(curve([(0.4, 1.2, 5), (0.9, 1.9, 2), (1.6, 2.4, 0.15), (3.0, 2.6, 0.12)], 5), 0.08, 6))


# --- Fields between the areas ---------------------------------------------------


def boulder(seed, size, at, turn=0, n=20, m=12):
    """One ice-age boulder, sunk a little into the ground."""
    r = rng(seed)
    k = r.uniform(0, 6, 6)
    c, s, rings = math.cos(math.radians(turn)), math.sin(math.radians(turn)), []
    for j in range(m):
        t, ring = math.pi * (j + 0.35) / (m - 0.3), []
        for i in range(n):
            a = 2 * math.pi * i / n
            d = np.array((math.sin(t) * math.cos(a), math.sin(t) * math.sin(a), math.cos(t)))
            out = 1 + 0.13 * math.sin(2.6 * d[0] + k[0]) * math.cos(2.2 * d[1] + k[1]) + 0.07 * math.sin(5 * d[2] + 4 * d[0] + k[2]) + r.normal(0, 0.014)
            # Flat faces where it broke
            for f in range(3):
                face = np.array((math.cos(k[3 + f]), math.sin(k[3 + f]), 0.35))
                out = min(out, 0.86 / max(0.2, float(d @ face) / 1.06))
            q = d * out * size
            ring.append((q[0] * c - q[1] * s + at[0], q[0] * s + q[1] * c + at[1], q[2] + at[2]))
        rings.append(np.array(ring))
    return loft(rings, angle=34)


STONE, MOSS = (142, 140, 132), (112, 120, 84)


@prop("boulders", "hull")
def boulders(p):  # three together, the big one as high as a man
    p.add("concrete", STONE, boulder(4, (4.2, 3.1, 3.7), (-1.6, 0, 2.0), 20))
    p.add("concrete", (128, 126, 120), boulder(9, (2.7, 2.2, 2.0), (3.6, -0.9, 1.0), 70), boulder(12, (1.5, 1.2, 1.0), (2.2, -3.2, 0.5)))


@prop("boulder", "hull")
def one_boulder(p):  # enough to kneel behind
    p.add("concrete", STONE, boulder(17, (3.8, 2.5, 2.5), (0, 0, 1.2), 10))


@prop("stone_heap", "hull")
def stone_heap(p):  # what generations of farmers carried off the field
    r = rng(23)
    p.add("concrete", (120, 118, 110), heap(5, 10.4, 7.2, 3.4))
    for i in range(74):
        t, a = r.uniform(0, 1) ** 0.6, r.uniform(0, 2 * math.pi)
        s = r.uniform(0.45, 0.95) * (1.15 - 0.4 * (1 - t))
        at = (5.0 * t * math.cos(a), 3.4 * t * math.sin(a), 3.5 * (1 - t ** 2.1) + 0.05)
        tone = int(r.uniform(-16, 16))
        p.add("concrete", tuple(c + tone // 8 * 8 for c in STONE), boulder(100 + i % 9, (s * 1.25, s, s * 0.8), at, r.uniform(0, 360), 11, 7))


@prop("hay_rack", "box")
def hay_rack(p):  # hay hung on wires to dry, long along X
    r = rng(31)
    for x in np.linspace(-9, 9, 7):
        lean = r.uniform(-0.12, 0.12)
        p.add("planks", (150, 136, 116), rod((x, 0, -0.6), (x + lean, lean, 6.6), 0.15, 8))
    for x, q in ((-9, -12.2), (9, 12.2)):
        p.add("planks", (140, 126, 106), rod((q, 0, -0.3), (x, 0, 5.6), 0.13, 8))
    for z in (1.6, 3.1, 4.6, 6.0):
        p.add("steel", (110, 108, 104), rod((-9, 0, z), (9, 0, z), 0.03, 5))
    # One ragged curtain, wider under every wire, with loose hay hanging off it
    n, rings = 64, []
    for z in np.linspace(0.75, 6.35, 24):
        fat = 0.28 + 0.22 * ((6.2 - z) / 1.5 % 1)
        u = np.linspace(-9.2, 9.2, n // 2)
        out = fat + 0.1 * np.sin(u * 2.1 + z * 3) + r.normal(0, 0.07, n // 2)
        if z > 6.2:
            out = out * 0.4
        front = np.stack([u, -out, np.full(n // 2, z) + r.normal(0, 0.05, n // 2)], 1)
        back = np.stack([u[::-1], out, np.full(n // 2, z) + r.normal(0, 0.05, n // 2)], 1)
        rings.append(np.concatenate([front, back]))
    p.add("cloth", (112, 98, 58), loft(rings, angle=80))
    for z in (1.9, 2.7, 3.4, 4.2, 4.9, 5.7, 6.5):
        for x in np.arange(-9.0, 9.1, 1.5):
            for side in (-1, 1):
                w = r.uniform(2.0, 2.8)
                p.add("leaf_grass", (255, 188, 122), frond(w, r.uniform(1.7, 2.3), (x + r.uniform(-0.4, 0.4), side * 0.62, z), np.array((0, side, 0.0)), np.array((r.uniform(-0.15, 0.15), side * 0.22, -1.0)), 0, np.array((x, 0, 3))))


@prop("fallen_spruce", "exact")
def fallen_spruce(p):  # blown over, its root plate stands up; 26 long along X
    r = rng(41)
    a, b = np.array((-10.5, 0, 1.7)), np.array((15.5, 0.6, 0.9))
    p.add("bark", BARK, rod(a, b, 1.05, 14, end=0.45))
    p.add("planks", CUT, rod(b - (0.02, 0, 0), b + (0.05, 0, 0), 0.4, 12))
    plate = []
    for t in (0.0, 0.5, 1.0):
        n = 22
        ang = np.linspace(0, 2 * math.pi, n, endpoint=False)
        size = (3.9 - 1.6 * t) * (1 + 0.1 * np.sin(3 * ang + t) + r.normal(0, 0.05, n))
        plate.append(np.stack([np.full(n, -12.2 + 1.7 * t) + r.normal(0, 0.1, n), size * np.cos(ang), 2.7 + size * 0.92 * np.sin(ang)], 1))
    p.add("soil", (124, 104, 84), loft(plate, angle=60))
    for i in range(17):
        t = 2 * math.pi * i / 17 + r.normal(0, 0.1)
        d = np.array((-r.uniform(0.2, 1.0), math.cos(t), math.sin(t)))
        root = np.array((-11.8, 0, 2.7)) + d * (0, 2.6, 2.4)
        tip = root + d * r.uniform(1.4, 2.6)
        tip[2] = max(tip[2], 0.1)
        p.add("bark", (170, 150, 132), rod(root, tip, 0.22, 7, end=0.05))
    for i in range(20):  # snapped branches
        t = r.uniform(0.2, 0.97)
        at, an = a + (b - a) * t, r.uniform(-0.3, math.pi + 0.3)
        d = np.array((0.5, math.cos(an), math.sin(an)))
        p.add("bark", (150, 136, 124), rod(at, at + d * r.uniform(1.2, 3.2), 0.13, 6, end=0.04))
    for i in range(9):  # what is left of its needles
        t = 0.45 + 0.06 * i
        at = a + (b - a) * t
        for side in (-1, 1):
            p.add("leaf_spruce", (150, 120, 84), frond(2.4, 4.6 - 0.3 * i, at, np.array((0, 0, 1.0)), np.array((0.8, side * 1.0, 0.25 + 0.1 * (i % 3))), -0.2, at - (0, 0, 4)))
