"""Props for the hideout's smaller stations: gym, still, hatch, walls for guns
and trophies and so on. Same rules as props.py, which loads this file."""
import math

import numpy as np

from kit import beam, box, curve, lathe, rod, rot, slab, tube
from props import BLACK, CHROME, CREAM, DARK, GREEN, GREY, NONE, RED, WHITE, YELLOW, prop, rng
from props_hideout import AMBER, GREENLIT, LAMP, OLIVE, REDLIT, ZINC, gauge, panel, pipe, ring, wheel

OAK, WALNUT, PINE = (150, 112, 74), (104, 74, 50), (188, 154, 108)
COPPER, BRASS = (196, 112, 70), (196, 158, 84)


# --- Reading, resting, washing ------------------------------------------------


@prop("bookshelf")
def bookshelf(p):  # 6 wide, wall at +Y
    for x in (-2.95, 2.95):
        p.add("planks", WALNUT, box((0.14, 1.15, 5.6), (x, 0, 2.8), r=0.02))
    p.add("planks", WALNUT, box((5.8, 0.06, 5.5), (0, 0.54, 2.8), r=0))
    r = rng(71)
    inks = [(120, 46, 38), (44, 70, 92), (62, 84, 60), (150, 128, 88), (70, 62, 58), (164, 120, 54), (92, 52, 74), (188, 180, 160)]
    for level, z in enumerate((0.2, 1.52, 2.84, 4.16, 5.5)):
        p.add("planks", WALNUT, box((5.8, 1.1, 0.12), (0, 0, z), r=0.01))
        if level == 4:
            break
        x = -2.8
        while x < 2.6:
            k = r.random()
            if k < 0.08:  # a gap where one leans
                t, h = 0.16, r.uniform(0.85, 1.05)
                p.add("card", inks[int(r.integers(8))], box((t, 0.8, h), (x + 0.3, -0.02, z + h / 2 + 0.05), rot(y=16), r=0.01))
                x += 0.55
            elif k < 0.13 and x < 1.6:  # a pile lying down
                for i in range(3):
                    p.add("card", inks[int(r.integers(8))], box((0.95, 0.78, 0.17), (x + 0.52, -0.02 + r.normal(0, 0.02), z + 0.15 + i * 0.18), rot(z=r.normal(0, 4)), r=0.01))
                x += 1.1
            else:
                t, h, d = r.uniform(0.1, 0.26), r.uniform(0.75, 1.1), r.uniform(0.7, 0.85)
                c = inks[int(r.integers(8))]
                y = -0.45 + d / 2 + r.uniform(0, 0.08)
                p.add("card", c, box((t, d, h), (x + t / 2, y, z + 0.06 + h / 2), r=0.012))
                if t > 0.17:
                    p.add("card", (206, 186, 130), box((t * 1.01, 0.02, 0.05), (x + t / 2, y - d / 2, z + 0.06 + h * 0.78), r=0))
                x += t + 0.012
    p.add("card", (190, 176, 140), box((1.3, 0.8, 0.5), (-1.7, 0, 5.82), r=0.02))
    p.add("paint", (72, 84, 72), lathe([(0, 0), (0.34, 0), (0.36, 0.1), (0.08, 0.2), (0.07, 0.9), (0.14, 1.0)], 18).move((1.7, 0, 5.56)))
    p.add("glow", LAMP, lathe([(0.16, 0), (0.44, -0.36), (0.42, -0.38), (0, -0.2)], 18).move((1.7, 0, 6.85)), glow=True)


@prop("armchair", "exact")
def armchair(p):  # worn leather, 3 wide
    c = (118, 78, 52)
    p.add("cloth", c, box((2.0, 2.2, 0.62), (0, -0.1, 1.2), r=0.18), box((2.2, 0.7, 2.3), (0, 0.95, 2.2), rot(x=-10), r=0.26))
    for x in (-1.3, 1.3):
        p.add("cloth", (104, 68, 45), box((0.62, 2.5, 1.75), (x, -0.02, 1.1), r=0.2))
        for y in (-1.05, 1.0):
            p.add("planks", WALNUT, rod((x, y, 0), (x, y, 0.3), 0.09, 8))
    p.add("cloth", (96, 104, 84), box((1.5, 0.3, 1.1), (0.2, 0.42, 2.0), rot(x=-14, z=6), r=0.14))


@prop("sewing_table", "exact")
def sewing_table(p):  # an old machine on its iron table, wall at +Y
    p.add("planks", OAK, box((4.4, 1.9, 0.14), (0, 0, 2.95), r=0.03))
    for x in (-1.9, 1.9):
        for a, b in (((x, -0.8, 0), (x, 0.55, 2.85)), ((x, 0.8, 0), (x, -0.55, 2.85))):
            p.add("steel", DARK, beam(a, b, 0.12, 0.12))
        p.add("steel", DARK, beam((x, -0.85, 0.06), (x, 0.85, 0.06), 0.14, 0.12))
    p.add("steel", DARK, beam((-1.9, 0, 1.4), (1.9, 0, 1.4), 0.1, 0.1), box((1.3, 0.8, 0.08), (0, -0.1, 0.5), rot(x=12), r=0.02))
    wheel(p, (1.45, 0.1, 1.4), 0.62, DARK, rot(z=90))
    # The machine.
    p.add("paint", BLACK, box((1.9, 0.75, 0.16), (-0.35, 0.05, 3.1), r=0.05), box((0.42, 0.42, 1.0), (0.4, 0.05, 3.6), r=0.14), box((1.7, 0.36, 0.38), (-0.35, 0.05, 4.06), r=0.15), box((0.3, 0.36, 0.72), (-1.1, 0.05, 3.76), r=0.1))
    p.add("steel", CHROME, rod((-1.1, 0.05, 3.2), (-1.1, 0.05, 3.45), 0.04, 6), rod((0.62, 0.05, 3.9), (0.74, 0.05, 3.9), 0.34, 20, r=0.03))
    p.add("paint", BRASS, box((0.9, 0.38, 0.05), (-0.3, 0.05, 4.02), r=0))
    p.add("cloth", (168, 52, 40), rod((-0.1, 0.05, 4.25), (-0.1, 0.05, 4.6), 0.11, 12))
    r = rng(5)
    for i, c in enumerate(((88, 94, 66), (112, 98, 72), (60, 66, 70))):
        p.add("cloth", c, box((1.1, 1.2, 0.17), (1.35, -0.05, 3.12 + i * 0.17), rot(z=r.normal(0, 5)), r=0.07))
    p.add("cloth", (92, 98, 70), box((1.5, 1.0, 0.05), (-1.15, -0.45, 3.06), rot(z=8), r=0.02), box((1.1, 0.05, 1.5), (-1.2, -0.98, 2.35), rot(z=8), r=0.02))


@prop("air_scrubber", "exact")
def air_scrubber(p):  # two carbon drums and a blower, wall at +Y
    p.add("steel", DARK, box((7.4, 3.4, 0.3), (0, 0, 0.15), r=0.04))
    for x in (-2.3, 0.5):
        p.add("paint", (188, 194, 188), lathe([(0, 0.3), (1.2, 0.3), (1.25, 0.4), (1.25, 5.4), (1.0, 5.9), (0.5, 6.1), (0.5, 6.5), (0, 6.5)], 32, angle=30).move((x, 0, 0)))
        for z in (0.9, 3.0, 5.1):
            p.add("steel", GREY, lathe([(1.25, -0.09), (1.31, -0.09), (1.31, 0.09), (1.25, 0.09)], 32).move((x, 0, z)))
        p.add("paint", (56, 104, 116), lathe([(1.255, 3.5), (1.265, 3.5), (1.265, 4.5), (1.255, 4.5)], 32).move((x, 0, 0)))
        gauge(p, "dial1", (x, -1.34, 2.3), 0.3)
        wheel(p, (x + 0.75, -1.12, 1.45), 0.28, RED, rot(z=32))
    pipe(p, [(-2.3, 0, 6.4), (-2.3, 0, 7.5), (0.5, 0, 7.5), (0.5, 0, 6.4)], 0.48, ZINC, 0.7, "steel")
    # The blower with its grille.
    p.add("paint", (56, 104, 116), box((1.7, 2.6, 3.4), (2.75, 0, 2.0), r=0.08))
    p.add("rubber", BLACK, rod((2.75, -1.28, 2.4), (2.75, -1.32, 2.4), 0.68, 28))
    for q in (0.2, 0.36, 0.52, 0.68):
        p.add("steel", GREY, ring((2.75, -1.36, 2.4), q, 0.025, rot(x=90)))
    p.add("steel", GREY, beam((2.07, -1.36, 2.4), (3.43, -1.36, 2.4), 0.05, 0.05), beam((2.75, -1.36, 1.72), (2.75, -1.36, 3.08), 0.05, 0.05))
    p.add("glow", GREENLIT, rod((2.2, -1.3, 3.4), (2.2, -1.36, 3.4), 0.07, 10), glow=True)
    p.add("glow", AMBER, rod((2.5, -1.3, 3.4), (2.5, -1.36, 3.4), 0.07, 10), glow=True)
    pipe(p, [(2.75, 0.2, 3.7), (2.75, 0.2, 9.0), (2.75, 1.9, 9.0)], 0.52, ZINC, 0.7, "steel")


@prop("fan_shaft", "box")
def fan_shaft(p):  # a square shaft with a fan in it, wall at +Y
    c = (124, 134, 134)
    p.add("steel", c, box((3.8, 1.5, 3.8), (0, 0, 5.9), r=0.05), box((2.4, 1.3, 4.0), (0, 0.05, 2.0), r=0.04), box((2.2, 1.2, 4.2), (0, 0.08, 9.7), r=0.04))
    for z in (0.25, 3.7, 8.1, 11.6):
        p.add("steel", GREY, box((2.7, 1.55, 0.16), (0, 0, z), r=0.02))
    p.add("rubber", (20, 21, 22), rod((0, -0.7, 5.9), (0, -0.77, 5.9), 1.55, 36))
    for i in range(5):
        a = math.radians(72 * i)
        d = np.array((math.cos(a), 0, math.sin(a)))
        p.add("paint", (170, 172, 166), beam(np.array((0, -0.82, 5.9)) + d * 0.25, np.array((0, -0.82, 5.9)) + d * 1.42, 0.05, 0.62, up=np.cross(d, (0.5, 0.87, 0.2))))
    p.add("paint", (170, 172, 166), rod((0, -0.75, 5.9), (0, -1.0, 5.9), 0.32, 18, r=0.05))
    for q in (0.5, 0.86, 1.22, 1.58):
        p.add("steel", GREY, ring((0, -1.06, 5.9), q, 0.028, rot(x=90), 36))
    for a in (0, 45, 90, 135):
        d = np.array((math.cos(math.radians(a)), 0, math.sin(math.radians(a)))) * 1.62
        p.add("steel", GREY, rod(np.array((0, -1.06, 5.9)) - d, np.array((0, -1.06, 5.9)) + d, 0.026, 6))
    for z in np.arange(1.0, 3.1, 0.36):
        p.add("rubber", (28, 29, 30), box((1.7, 0.06, 0.2), (0, -0.62, z), rot(x=30), r=0))
    p.add("paint", (56, 66, 66), box((0.8, 0.4, 1.1), (1.6, -0.5, 3.2), r=0.04))
    p.add("glow", GREENLIT, rod((1.6, -0.7, 3.5), (1.6, -0.74, 3.5), 0.07, 10), glow=True)


# --- Power and drink ----------------------------------------------------------


@prop("battery_bank")
def battery_bank(p):  # shelves of batteries and their converter, wall at +Y
    for x in (-3.5, 1.3):
        for y in (-0.8, 0.8):
            p.add("paint", (78, 84, 82), box((0.18, 0.18, 6.4), (x, y, 3.2), r=0.02))
    for level, z in enumerate((0.5, 2.5, 4.5)):
        p.add("paint", (78, 84, 82), box((5.0, 1.8, 0.14), (-1.1, 0, z), r=0.02))
        for i in range(4):
            x = -2.9 + i * 1.2
            p.add("plastic", (44, 48, 52), box((1.06, 1.35, 1.0), (x, 0, z + 0.57), r=0.05))
            p.add("plastic", (176, 58, 42) if (i + level) % 2 else (52, 92, 120), box((1.08, 1.37, 0.2), (x, 0, z + 0.98), r=0.04))
            for s, c in ((-0.3, RED), (0.3, BLACK)):
                p.add("steel", CHROME, rod((x + s, -0.4, z + 1.07), (x + s, -0.4, z + 1.2), 0.07, 8))
                p.add("rubber", c, rod((x + s, -0.4, z + 1.18), (x + s, -0.4, z + 1.26), 0.1, 8))
            if i < 3:
                p.add("rubber", BLACK, tube(curve([(x + 0.3, -0.4, z + 1.22), (x + 0.6, -0.42, z + 1.42), (x + 0.9, -0.4, z + 1.22)], 5), 0.045, 6))
    p.add("rubber", RED, tube(curve([(0.7, -0.4, 5.72), (1.0, -0.5, 6.2), (1.8, -0.5, 6.1), (2.2, -0.4, 5.5)], 6), 0.06, 6))
    p.add("paint", (214, 210, 196), box((1.9, 1.1, 3.6), (2.7, 0.2, 3.8), r=0.08))
    p.add("paint", (214, 160, 52), box((1.92, 1.12, 0.3), (2.7, 0.2, 2.35), r=0.03))
    p.add("panels", NONE, panel("bars", 1.2, 0.75, (2.7, -0.37, 4.85)))
    for i, c in enumerate((GREENLIT, GREENLIT, AMBER)):
        p.add("glow", c, rod((2.3 + i * 0.4, -0.34, 4.1), (2.3 + i * 0.4, -0.38, 4.1), 0.07, 10), glow=True)
    pipe(p, [(2.4, 0.3, 5.5), (2.4, 0.3, 11.8)], 0.12, ZINC)
    pipe(p, [(3.0, 0.3, 5.5), (3.0, 0.3, 11.8)], 0.12, ZINC)


@prop("still", "exact")
def still(p):  # a copper pot, its column and the cooling barrel
    p.add("brick", (168, 104, 80), lathe([(0, 0), (1.35, 0), (1.35, 1.3), (0.9, 1.3), (0.9, 0.2), (0, 0.2)], 8, spin=math.pi / 8).move((-1.3, 0, 0)))
    p.add("rubber", (18, 14, 12), box((0.9, 0.1, 0.7), (-1.3, -1.24, 0.5), r=0))
    p.add("flame", (255, 140, 60), box((0.7, 0.05, 0.26), (-1.3, -1.28, 0.3), r=0.02), glow=True)
    p.add("steel", COPPER, lathe([(0, 1.3), (1.1, 1.3), (1.28, 1.6), (1.32, 2.6), (1.15, 3.1), (0.7, 3.5), (0.42, 3.75), (0.42, 4.0), (0.75, 4.4), (0.78, 4.7), (0.5, 5.15), (0.2, 5.4), (0, 5.4)], 32, angle=50).move((-1.3, 0, 0)))
    for z, q in ((1.62, 1.33), (2.6, 1.36), (3.86, 0.47)):
        p.add("steel", BRASS, lathe([(q - 0.05, -0.05), (q, -0.05), (q, 0.05), (q - 0.05, 0.05)], 32).move((-1.3, 0, z)))
    gauge(p, "dial0", (-1.3, -1.42, 2.3), 0.26)
    path = curve([(-1.3, 0, 5.3), (-1.1, 0, 5.95), (0.2, 0, 6.1), (1.3, 0, 5.4), (1.6, 0, 4.5)], 8)
    p.add("steel", COPPER, tube(path, 0.15, 12))
    # The worm in its barrel.
    p.add("planks", (134, 96, 62), lathe([(0, 0.05), (0.95, 0.05), (1.12, 1.9), (1.0, 3.7), (0.88, 3.7), (0.95, 3.2), (0, 3.2)], 20, angle=20).move((1.6, 0, 0)))
    for z, q in ((0.6, 1.03), (1.9, 1.135), (3.2, 1.06)):
        p.add("steel", DARK, lathe([(q - 0.03, -0.09), (q + 0.02, -0.09), (q + 0.02, 0.09), (q - 0.03, 0.09)], 20).move((1.6, 0, z)))
    turns = [(1.6 + 0.62 * math.cos(a), 0.62 * math.sin(a), 4.4 - a * 0.07) for a in np.linspace(0, 6 * math.pi, 60)]
    p.add("steel", COPPER, tube(turns, 0.09, 8))
    p.add("steel", COPPER, tube(curve([(1.6, -1.0, 0.9), (1.6, -1.35, 0.95), (1.6, -1.5, 0.75)], 5), 0.08, 8))
    p.add("glass", (196, 214, 190), lathe([(0, 0), (0.36, 0), (0.4, 0.1), (0.4, 0.45), (0.14, 0.62), (0.12, 0.74)], 16).move((1.6, -1.5, 0)), clear=0.4)


# --- Body and guns ------------------------------------------------------------


@prop("gym_mat", "none")
def gym_mat(p):  # rubber tiles, 12 x 9
    for i in range(4):
        for k in range(3):
            c = 40 + (i + k) % 2 * 9
            p.add("rubber", (c, c + 1, c + 3), box((2.97, 2.97, 0.09), (-4.5 + i * 3, -3 + k * 3, 0.05), r=0.02))


@prop("barbell_bench", "exact")
def barbell_bench(p):  # the head end at +Y
    p.add("cloth", (44, 46, 48), box((1.15, 4.3, 0.42), (0, -0.4, 1.62), r=0.14))
    p.add("paint", RED, box((0.3, 3.6, 0.3), (0, -0.3, 1.25), r=0.03), box((1.7, 0.3, 0.3), (0, -2.0, 0.16), r=0.03), beam((0, -2.0, 0.2), (0, -1.9, 1.2), 0.3, 0.3))
    for x in (-1.45, 1.45):
        p.add("paint", RED, box((0.3, 0.3, 4.0), (x, 1.5, 2.0), r=0.03), box((0.3, 2.0, 0.24), (x, 1.4, 0.12), r=0.03))
        p.add("steel", CHROME, box((0.12, 0.7, 0.12), (x, 1.2, 3.56), r=0.02), box((0.12, 0.12, 0.42), (x, 0.88, 3.72), r=0.02))
    p.add("paint", RED, beam((-1.45, 1.5, 1.25), (1.45, 1.5, 1.25), 0.26, 0.26))
    p.add("steel", CHROME, rod((-3.7, 1.18, 3.72), (3.7, 1.18, 3.72), 0.075, 12))
    for s in (-1, 1):
        for x, q, t in ((2.35, 0.98, 0.26), (2.65, 0.98, 0.26), (2.92, 0.68, 0.2)):
            p.add("rubber", (34, 35, 37), rod((s * x, 1.18, 3.72), (s * (x + t), 1.18, 3.72), q, 30, r=0.05))
            p.add("steel", GREY, rod((s * (x + t), 1.18, 3.72), (s * (x + t + 0.02), 1.18, 3.72), q * 0.34, 18))
        p.add("steel", CHROME, rod((s * 3.14, 1.18, 3.72), (s * 3.3, 1.18, 3.72), 0.16, 12))
    p.add("cloth", (190, 188, 178), box((0.9, 0.06, 1.0), (0.14, -2.58, 1.42), rot(z=4), r=0.02), box((0.9, 0.7, 0.05), (0.14, -2.28, 1.87), rot(z=4), r=0.02))


@prop("punch_bag", "exact")
def punch_bag(p):  # a bag on its own gallows, the post at +Y
    p.add("paint", DARK, box((0.4, 0.4, 8.2), (0, 1.9, 4.1), r=0.04), box((3.4, 0.4, 0.26), (0, 1.9, 0.13), r=0.03), box((0.4, 3.6, 0.26), (0, 0.3, 0.13), r=0.03), beam((0, 2.05, 8.1), (0, -0.4, 8.1), 0.36, 0.36), beam((0, 1.9, 6.6), (0, 0.6, 8.0), 0.22, 0.22))
    for a in range(4):
        d = np.array((math.cos(math.pi / 4 + a * math.pi / 2), math.sin(math.pi / 4 + a * math.pi / 2), 0))
        p.add("steel", CHROME, rod((0, -0.2, 7.75), np.array((0, -0.2, 6.5)) + d * 0.6, 0.03, 5))
    p.add("cloth", (120, 42, 34), lathe([(0, 1.9), (0.6, 1.92), (0.78, 2.1), (0.8, 4.0), (0.76, 6.3), (0.66, 6.5), (0, 6.5)], 26, angle=50).move((0, -0.2, 0)))
    p.add("cloth", (168, 160, 140), lathe([(0.82, 4.3), (0.84, 4.32), (0.835, 4.9), (0.81, 4.92)], 26).move((0, -0.2, 0)))
    for i, x in enumerate((-1.15, 1.15)):
        p.add("concrete", (150, 148, 142), box((0.95, 1.0, 0.5), (x, 1.75, 0.5), r=0.05))


@prop("dumbbell_rack")
def dumbbell_rack(p):  # wall at +Y
    for x in (-2.7, 2.7):
        p.add("paint", DARK, beam((x, 0.6, 0), (x, 0.1, 3.4), 0.22, 0.3), box((0.24, 1.7, 0.2), (x, 0, 0.1), r=0.02))
    for k, (y, z) in enumerate(((-0.25, 1.0), (0.0, 2.0), (0.2, 3.0))):
        p.add("steel", GREY, box((5.4, 0.9, 0.12), (0, y, z), rot(x=14), r=0.02))
        n, q = (4, 0.42) if k == 0 else (5, 0.34) if k == 1 else (6, 0.26)
        for i in range(n):
            x = -2.35 + (i + 0.5) * 4.7 / n
            for s in (-1, 1):
                p.add("rubber", (36, 37, 40), rod((x, y + s * 0.18, z + q + 0.08), (x, y + s * 0.52, z + q + 0.08), q, 6, r=0.03))
            p.add("steel", CHROME, rod((x, y - 0.2, z + q + 0.08), (x, y + 0.2, z + q + 0.08), 0.08, 10))


@prop("gun_wall", "none")
def gun_wall(p):  # a slatted board for guns, 7.6 x 7, flat on the wall at +Y; its foot is the origin
    p.add("steel", (70, 76, 76), box((7.6, 0.1, 7.0), (0, -0.08, 3.5), r=0.02))
    for i in range(14):
        p.add("steel", (98, 105, 104), box((7.5, 0.1, 0.36), (0, -0.16, 0.3 + i * 0.49), r=0.03))
    for x in (-3.8, 3.8):
        p.add("paint", (206, 160, 74), box((0.12, 0.26, 7.1), (x, -0.13, 3.5), r=0.02))
    for z in (0, 7.05):
        p.add("paint", (206, 160, 74), box((7.72, 0.26, 0.12), (0, -0.13, z), r=0.02))
    for z in (0.95, 2.6, 4.25, 5.9):
        for x in (-1.2, 1.2):
            p.add("rubber", BLACK, rod((x, -0.2, z), (x, -0.62, z), 0.055, 8), rod((x, -0.6, z), (x, -0.6, z + 0.16), 0.055, 8))
    p.add("steel", DARK, box((7.2, 0.5, 0.18), (0, -0.4, 7.35), r=0.03))
    p.add("glow", LAMP, box((6.8, 0.22, 0.05), (0, -0.44, 7.24), r=0), glow=True)


@prop("trophy_board", "none")
def trophy_board(p):  # green cloth in a wooden frame, 5 x 4.4, flat on the wall at +Y
    p.add("cloth", (48, 66, 52), box((4.7, 0.06, 4.1), (0, -0.05, 2.2), r=0))
    for a, b in (((-2.5, 0), (2.5, 0)), ((-2.5, 4.4), (2.5, 4.4)), ((-2.5, 0), (-2.5, 4.4)), ((2.5, 0), (2.5, 4.4))):
        p.add("planks", WALNUT, beam((a[0], -0.1, a[1]), (b[0], -0.1, b[1]), 0.2, 0.26, up=(0, 1, 0)))
    for z in (1.15, 3.1):
        for x in (-1.2, 1.2):
            p.add("planks", WALNUT, box((1.5, 0.5, 0.1), (x, -0.3, z - 0.62), r=0.02))
            p.add("steel", BRASS, box((0.7, 0.02, 0.18), (x, -0.56, z - 0.62), r=0))
    p.add("steel", BRASS, rod((0, -0.1, 4.55), (0, -0.75, 4.75), 0.04, 8), rod((-0.9, -0.75, 4.75), (0.9, -0.75, 4.75), 0.13, 14, r=0.03))
    p.add("glow", LAMP, box((1.5, 0.14, 0.04), (0, -0.76, 4.62), r=0), glow=True)


@prop("gear_stand", "hull")
def gear_stand(p):  # a tailor's dummy with nothing on it
    p.add("steel", DARK, lathe([(0, 0), (0.95, 0), (0.95, 0.1), (0.2, 0.2), (0.09, 0.3), (0.09, 2.6), (0, 2.6)], 24))
    p.add("cloth", (176, 160, 130), lathe([(0, 2.45), (0.5, 2.5), (0.62, 2.9), (0.56, 3.5), (0.74, 4.4), (0.7, 4.85), (0.3, 5.15), (0.2, 5.3), (0.2, 5.5), (0, 5.5)], 24, angle=60).move((0, 0, 0)))
    p.add("planks", WALNUT, lathe([(0.21, 5.48), (0.24, 5.52), (0.1, 5.7), (0.12, 5.8), (0, 5.88)], 16))


# --- Under the floor ----------------------------------------------------------


@prop("hatch_lid", "hull")
def hatch_lid(p):  # a round steel lid in a concrete ring
    p.add("concrete", (126, 122, 114), lathe([(3.0, 0), (2.9, 0.26), (2.42, 0.3), (2.4, 0)], 40, angle=30))
    p.add("rust", (122, 104, 92), lathe([(2.36, 0), (2.36, 0.3), (2.2, 0.42), (0, 0.5)], 40, angle=20))
    p.add("rust", (104, 86, 76), ring((0, 0, 0.46), 1.55, 0.07, sides=40))
    for i in range(12):
        a = math.radians(30 * i)
        p.add("steel", DARK, rod((2.05 * math.cos(a), 2.05 * math.sin(a), 0.36), (2.05 * math.cos(a), 2.05 * math.sin(a), 0.54), 0.12, 6))
    wheel(p, (0, 0, 0.62), 0.78, (132, 48, 36), rot(x=-90))


@prop("candles", "none")
def candles(p):  # burnt down, on their own wax
    r = rng(8)
    for x, y, h in ((0, 0, 0.8), (0.42, 0.16, 0.5), (-0.34, 0.26, 0.62), (0.1, -0.4, 0.36), (-0.44, -0.22, 0.44)):
        p.add("plastic", (222, 208, 172), lathe([(0, 0), (0.26, 0), (0.2, 0.05), (0.14, 0.1), (0.13, h), (0.09, h - 0.03), (0, h - 0.05)], 14).move((x, y, 0)))
        p.add("flame", (255, 184, 92), lathe([(0, 0), (0.045, 0.06), (0.05, 0.12), (0, 0.3)], 8, angle=80).move((x, y, h)), glow=True)
