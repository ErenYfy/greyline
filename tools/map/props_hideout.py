"""Props for the hideout: machines and furniture that get better with a room's
level. Same rules as props.py, which loads this file."""
import json
import math

import numpy as np

from kit import beam, box, card, curve, lathe, loft, rod, rot, slab, tube
from props import BLACK, BLUE, CHROME, CREAM, DARK, GREEN, GREY, NONE, ORANGE, PICTURES, RED, WHITE, WOOD, YELLOW, prop, rng

PANEL = json.loads((PICTURES / "panels.json").read_text())
OLIVE, ZINC, NAVY = (88, 94, 66), (168, 172, 172), (46, 62, 80)
LAMP, GREENLIT, AMBER, REDLIT = (255, 226, 170), (96, 236, 122), (255, 178, 62), (255, 62, 44)


def panel(name, w, h, at, turn=None):
    return card(w, h, PANEL[name], at, turn)


def ring(at, r, thick, turn=None, sides=26):
    a = np.linspace(0, 2 * math.pi, sides)
    return tube(np.stack([r * np.cos(a), r * np.sin(a), 0 * a], 1), thick, 7).move(at, turn)


def wheel(p, at, r, colour, turn=None):
    """A valve or door wheel facing -Y."""
    turn = np.eye(3) if turn is None else turn
    face = turn @ rot(x=90)
    p.add("paint", colour, ring(at, r, r * 0.1, face))
    for a in (0, 60, 120):
        d = turn @ np.array((math.cos(math.radians(a)), 0, math.sin(math.radians(a)))) * r
        p.add("paint", colour, rod(np.array(at) - d, np.array(at) + d, r * 0.07, 6))
    p.add("steel", GREY, rod(at, np.array(at) + turn @ np.array((0, r * 0.7, 0)), r * 0.12, 8))


def gauge(p, name, at, r=0.32, turn=None):
    turn = np.eye(3) if turn is None else turn
    at = np.array(at, float)
    p.add("steel", GREY, rod(at + turn @ np.array((0, 0.14, 0)), at + turn @ np.array((0, 0.01, 0)), r * 1.08, 18))
    p.add("panels", NONE, panel(name, r * 1.8, r * 1.8, at, turn))


def pipe(p, points, r, colour, bend=0.45, surface="paint"):
    """A pipe through square corners, with elbows and collars."""
    q = [np.array(v, float) for v in points]
    path = [q[0]]
    for a, b, c in zip(q, q[1:], q[2:]):
        k = min(bend, np.linalg.norm(b - a) / 2, np.linalg.norm(c - b) / 2)
        i, o = b - (b - a) / np.linalg.norm(b - a) * k, b + (c - b) / np.linalg.norm(c - b) * k
        path += [(1 - t) ** 2 * i + 2 * t * (1 - t) * b + t * t * o for t in np.linspace(0, 1, 6)]
        for e, d in ((i, a - b), (o, c - b)):
            d = d / np.linalg.norm(d)
            p.add(surface, colour, rod(e, e + d * r * 0.7, r * 1.22, 14))
    path.append(q[-1])
    p.add(surface, colour, tube(path, r, 12))


# --- Everywhere ---------------------------------------------------------------


@prop("cord_lamp", "none")
def cord_lamp(p):  # hangs from the origin, 3 down
    p.add("rubber", BLACK, rod((0, 0, -2.3), (0, 0, 0), 0.035, 6), rod((0, 0, -0.14), (0, 0, 0), 0.2, 12))
    p.add("paint", (56, 84, 72), lathe([(0.12, -2.1), (0.2, -2.2), (0.24, -2.44), (0.98, -2.86), (1.0, -2.92), (0.94, -2.9), (0.2, -2.52), (0.12, -2.4)], 28, angle=50))
    p.add("glow", LAMP, lathe([(0, -3.0), (0.17, -2.94), (0.24, -2.78), (0.18, -2.6), (0.1, -2.48), (0, -2.48)], 14, angle=80), glow=True)


@prop("lantern", "none")
def lantern(p):  # burns without the generator
    p.add("paint", (150, 52, 38), rod((0, 0, 0), (0, 0, 0.34), 0.4, 18, r=0.06), rod((0, 0, 1.05), (0, 0, 1.2), 0.32, 18, r=0.04), rod((0, 0, 1.2), (0, 0, 1.42), 0.16, 12, r=0.04))
    p.add("glass", (255, 236, 200), rod((0, 0, 0.36), (0, 0, 1.05), 0.27, 16), clear=0.6)
    p.add("flame", (255, 190, 96), lathe([(0, 0.42), (0.09, 0.5), (0.1, 0.62), (0, 0.9)], 10, angle=80), glow=True)
    for x in (-0.34, 0.34):
        p.add("steel", GREY, rod((x, 0, 0.3), (x, 0, 1.12), 0.03, 6))
    p.add("steel", GREY, tube(curve([(-0.34, 0, 1.0), (-0.3, 0, 1.6), (0, 0, 1.86), (0.3, 0, 1.6), (0.34, 0, 1.0)], 5), 0.025, 5))


@prop("ceiling_pipes", "none")
def ceiling_pipes(p):  # 12 along X, hangs from the origin
    for y, z, r, c in ((-0.55, -0.62, 0.3, (112, 122, 112)), (0.15, -0.52, 0.2, (142, 70, 48)), (0.62, -0.46, 0.13, ZINC)):
        p.add("paint", c, rod((-6, y, z), (6, y, z), r, 14))
        for x in (-5.8, 0.1):
            p.add("paint", c, rod((x, y, z), (x + 0.24, y, z), r * 1.26, 14))
    for x in (-4, 2):
        p.add("steel", GREY, box((0.16, 1.9, 0.1), (x, 0, -1.0), r=0.01), rod((x, -0.92, -1.0), (x, -0.92, 0), 0.04, 6), rod((x, 0.92, -1.0), (x, 0.92, 0), 0.04, 6))


@prop("cable_tray", "none")
def cable_tray(p):  # 12 along X, hangs from the origin
    for y in (-0.6, 0.6):
        p.add("steel", ZINC, box((12, 0.05, 0.32), (0, y, -0.86), r=0.01))
    for i in range(16):
        p.add("steel", ZINC, box((0.14, 1.2, 0.05), (-5.6 + i * 0.75, 0, -0.98), r=0))
    r = rng(5)
    for i in range(6):
        y = -0.45 + i * 0.18
        w = [(x, y + r.normal(0, 0.04), -0.9 + 0.1 + r.normal(0, 0.03)) for x in np.linspace(-6, 6, 9)]
        p.add("rubber", [BLACK, (92, 40, 34), BLACK, (50, 60, 74), BLACK, (120, 104, 62)][i], tube(w, 0.085, 6))
    for x in (-4, 3):
        for y in (-0.6, 0.6):
            p.add("steel", GREY, rod((x, y, -0.8), (x, y, 0), 0.035, 6))


@prop("vent_duct", "none")
def vent_duct(p):  # 12 along X, hangs from the origin, grille to -Y
    p.add("steel", ZINC, box((12, 2.0, 1.5), (0, 0, -0.95), r=0.02))
    for x in (-6, -3, 0, 3, 5.92):
        p.add("steel", (150, 154, 154), box((0.12, 2.2, 1.7), (x, 0, -0.95), r=0.01))
    p.add("paint", DARK, box((1.9, 0.06, 0.86), (1.5, -1.01, -0.95), r=0.01))
    for i in range(5):
        p.add("steel", GREY, box((1.8, 0.1, 0.07), (1.5, -1.05, -1.26 + i * 0.16), rot(x=35), r=0))


@prop("blast_door")
def blast_door(p):  # shut, in a wall at +Y; 9 wide, 10.4 high
    steel = (104, 116, 104)
    p.add("concrete", (150, 148, 140), box((1.0, 1.2, 10.4), (-4.5, 0.2, 5.2), r=0.08), box((1.0, 1.2, 10.4), (4.5, 0.2, 5.2), r=0.08), box((10, 1.2, 1.0), (0, 0.2, 9.9), r=0.08))
    p.add("paint", YELLOW, box((8.0, 0.16, 0.3), (0, -0.4, 9.32), r=0.02))
    p.add("paint", steel, box((7.8, 0.7, 9.0), (0, 0.0, 4.6), r=0.16))
    for z in (1.0, 3.2, 6.0, 8.2):
        p.add("paint", (92, 104, 92), box((7.2, 0.3, 0.42), (0, -0.42, z), r=0.05))
    for x in (-3.2, 3.2):
        p.add("paint", (92, 104, 92), box((0.42, 0.3, 8.2), (x, -0.42, 4.6), r=0.05))
    wheel(p, (0, -1.0, 4.6), 1.15, RED)
    p.add("steel", GREY, rod((0, -0.9, 4.6), (0, -0.3, 4.6), 0.34, 16))
    for s in (-1, 1):
        for z in (2.1, 7.1):
            p.add("steel", GREY, beam((s * 2.6, -0.52, z), (s * 4.3, -0.52, z), 0.3, 0.34, r=0.05), rod((s * 2.6, -0.8, z), (s * 2.6, -0.3, z), 0.24, 12))
        p.add("steel", GREY, beam((0, -0.52, 4.6), (s * 2.6, -0.52, 7.1), 0.16, 0.16), beam((0, -0.52, 4.6), (s * 2.6, -0.52, 2.1), 0.16, 0.16))
    for z in (1.6, 7.6):
        p.add("steel", DARK, rod((-3.95, -0.6, z - 0.6), (-3.95, -0.6, z + 0.6), 0.26, 12))
    p.add("rubber", BLACK, box((7.9, 0.12, 0.24), (0, -0.36, 0.14), r=0.03))


@prop("bunk_beds", "exact")
def bunk_beds(p):  # long side along X, wall at +Y
    for x in (-4.1, 4.1):
        for y in (-1.6, 1.6):
            p.add("paint", OLIVE, rod((x, y, 0), (x, y, 6.9), 0.13, 10, r=0.03))
        for z in (1.5, 2.5, 4.9, 5.9, 6.6):
            p.add("paint", OLIVE, rod((x, -1.6, z), (x, 1.6, z), 0.08, 8))
    for i, z in enumerate((1.7, 5.1)):
        for y in (-1.6, 1.6):
            p.add("paint", OLIVE, box((8.2, 0.12, 0.3), (0, y, z), r=0.02))
        p.add("cloth", (186, 180, 164), box((8.0, 3.0, 0.6), (0, 0, z + 0.35), r=0.2))
        p.add("cloth", (206, 202, 190), box((1.5, 2.3, 0.45), (-3.1, 0, z + 0.85), rot(z=5 - 8 * i), r=0.2))
        p.add("cloth", [(96, 84, 60), (70, 82, 88)][i], box((5.2, 3.12, 0.4), (1.3, 0, z + 0.55), r=0.16), box((1.2, 3.14, 0.5), (-1.0, 0, z + 0.62), rot(y=6), r=0.2))
        p.add("cloth", [(84, 72, 52), (60, 72, 78)][i], box((5.0, 0.12, 0.9), (1.4, -1.6, z + 0.2), r=0.05))
    for z in (2.6, 3.7, 4.8):
        p.add("paint", OLIVE, rod((2.6, -1.75, z), (3.9, -1.75, z), 0.07, 8))
    p.add("paint", OLIVE, rod((2.6, -1.75, 0), (2.6, -1.75, 6.4), 0.08, 8), rod((3.9, -1.75, 0), (3.9, -1.75, 6.4), 0.08, 8))


@prop("plan_table", "exact")
def plan_table(p):  # radio, mugs and papers; stand at -Y
    p.add("planks", (120, 92, 62), box((8.4, 3.6, 0.24), (0, 0, 3.2), r=0.04))
    for x in (-3.8, 3.8):
        p.add("steel", DARK, beam((x, -1.5, 0), (x, 1.5, 3.1), 0.16, 0.16), beam((x, 1.5, 0), (x, -1.5, 3.1), 0.16, 0.16))
    p.add("steel", DARK, beam((-3.8, 0, 1.55), (3.8, 0, 1.55), 0.12, 0.12))
    p.add("card", (224, 216, 194), box((3.4, 2.4, 0.03), (-1.3, -0.3, 3.34), rot(z=4), r=0), box((1.3, 1.0, 0.03), (1.3, -0.9, 3.34), rot(z=-18), r=0), box((1.2, 0.9, 0.03), (1.5, -0.7, 3.37), rot(z=9), r=0))
    p.add("panels", NONE, card(3.0, 2.1, (PANEL["map"][0], PANEL["map"][1] + 0.05, PANEL["map"][2], PANEL["map"][3] - 0.05), (-1.3, -0.3, 3.365), rot(z=4) @ rot(x=-90)))
    # Field radio
    p.add("paint", OLIVE, box((2.2, 1.2, 1.5), (2.7, 0.8, 4.08), r=0.06))
    p.add("paint", DARK, box((2.0, 0.06, 1.3), (2.7, 0.18, 4.08), r=0.02))
    p.add("glow", AMBER, box((0.8, 0.04, 0.26), (2.3, 0.14, 4.44), r=0), glow=True)
    for i in range(4):
        p.add("steel", CHROME, rod((2.05 + i * 0.44, 0.16, 3.7), (2.05 + i * 0.44, -0.02, 3.7), 0.13, 12, r=0.02))
    p.add("rubber", BLACK, tube(curve([(3.5, 0.1, 3.8), (3.7, -0.5, 3.36), (3.1, -0.9, 3.36), (2.7, -0.6, 3.4)], 6), 0.05, 6), beam((2.2, -0.5, 3.45), (3.0, -0.75, 3.45), 0.24, 0.2, r=0.07))
    p.add("steel", GREY, rod((3.6, 1.2, 4.8), (3.75, 1.3, 7.4), 0.03, 6))
    for x, y, c in ((0.5, 0.6, CREAM), (-3.5, 0.9, (70, 104, 120))):
        p.add("glaze", c, lathe([(0, 3.33), (0.2, 3.33), (0.22, 3.75), (0.18, 3.75), (0.16, 3.42), (0, 3.42)], 14, (x, y, 0)), tube(curve([(x + 0.2, y, 3.68), (x + 0.36, y, 3.62), (x + 0.34, y, 3.48), (x + 0.2, y, 3.42)], 4), 0.035, 6))


@prop("stool", "hull")
def stool(p):
    p.add("planks", WOOD, rod((0, 0, 1.75), (0, 0, 1.95), 0.72, 18, r=0.04))
    for i in range(4):
        a = math.pi / 4 + i * math.pi / 2
        p.add("steel", DARK, rod((0.75 * math.cos(a), 0.75 * math.sin(a), 0), (0.45 * math.cos(a), 0.45 * math.sin(a), 1.75), 0.07, 8))
    p.add("steel", DARK, ring((0, 0, 0.7), 0.63, 0.04))


@prop("stove", "exact")
def stove(p):  # an iron stove, its pipe goes up 12
    p.add("steel", (56, 55, 54), rod((0, 0, 0.6), (0, 0, 3.4), 1.15, 24, r=0.1), rod((0, 0, 3.4), (0, 0, 3.6), 1.28, 24, r=0.05), rod((0, 0, 0.45), (0, 0, 0.65), 1.28, 24, r=0.05))
    for i in range(3):
        a = i * 2 * math.pi / 3 + 0.5
        p.add("steel", (56, 55, 54), rod((math.cos(a), math.sin(a), 0), (0.9 * math.cos(a), 0.9 * math.sin(a), 0.5), 0.12, 8))
    p.add("steel", (74, 72, 70), box((1.3, 0.2, 1.1), (0, -1.12, 1.9), r=0.05))
    p.add("flame", (255, 128, 40), *[box((0.9, 0.05, 0.12), (0, -1.225, 1.66 + i * 0.24), r=0) for i in range(3)], glow=True)
    p.add("steel", (70, 68, 66), rod((0, 0.3, 3.6), (0, 0.3, 12), 0.42, 16), *[rod((0, 0.3, z), (0, 0.3, z + 0.16), 0.47, 16) for z in (5.6, 8.6, 11.7)])
    p.add("steel", (140, 142, 144), lathe([(0, 3.62), (0.5, 3.62), (0.56, 3.8), (0.46, 4.35), (0.2, 4.5), (0, 4.5)], 18, (-0.45, -0.4, 0)))
    p.add("steel", (140, 142, 144), rod((-0.05, -0.55, 4.0), (0.35, -0.75, 4.35), 0.09, 8), tube(curve([(-0.85, -0.4, 4.3), (-0.7, -0.4, 4.95), (-0.2, -0.4, 4.95), (-0.05, -0.4, 4.3)], 5), 0.04, 6))


@prop("junk_heap", "none")
def junk_heap(p):  # what stands in a room nobody has cleared yet
    r = rng(91)
    for i in range(9):
        a, d = r.uniform(0, 6.3), r.uniform(0.2, 2.2)
        at = (d * math.cos(a), d * math.sin(a), 0.3 + (2.3 - d) * 0.25)
        p.add("concrete", (150, 146, 136), box(r.uniform((0.7, 0.6, 0.4), (1.7, 1.4, 0.9)), at, rot(*r.uniform(-28, 28, 2), r.uniform(0, 180)), r=0.06))
    for i in range(6):
        a = r.uniform(0, 3.1)
        c, z = np.array((r.uniform(-0.8, 0.8), r.uniform(-0.8, 0.8), r.uniform(0.7, 1.2))), r.uniform(-0.3, 0.5)
        d = np.array((math.cos(a), math.sin(a), z * 0.5)) * r.uniform(1.6, 2.7)
        p.add("planks", (120, 100, 78), beam(c - d, c + d, 0.62, 0.14, r=0.02))
    p.add("rust", (150, 120, 100), rod((-2.4, 1.0, 0.3), (1.8, -0.4, 1.7), 0.14, 10), rod((-1.4, -1.8, 0.2), (1.2, 1.4, 1.4), 0.1, 10))
    p.add("cloth", (98, 94, 78), box((1.7, 1.2, 0.55), (1.7, 1.3, 0.28), rot(z=30), r=0.25), box((1.5, 1.1, 0.5), (1.5, 1.5, 0.75), rot(z=-12, x=8), r=0.24))


# --- Stores -------------------------------------------------------------------


@prop("ammo_boxes", "exact")
def ammo_boxes(p):
    r = rng(12)
    for x, z, a in ((-1.0, 0, 3), (0.1, 0, -4), (1.15, 0, 2), (-0.55, 1.15, -5), (0.6, 1.15, 6)):
        c = (84 + int(r.integers(-6, 8)), 92, 64)
        t = rot(z=a)
        m = lambda *q: t @ np.array(q, float) + (x, 0, z)
        p.add("paint", c, box((0.92, 1.9, 0.96), m(0, 0, 0.5), t, r=0.04), box((0.98, 1.96, 0.16), m(0, 0, 1.06), t, r=0.04))
        p.add("steel", GREY, box((0.4, 0.06, 0.5), m(0, -0.99, 0.8), t, r=0.01), beam(m(0, -0.4, 1.18), m(0, 0.4, 1.18), 0.14, 0.05))
        p.add("card", (206, 180, 92), box((0.6, 0.02, 0.2), m(0, -0.955, 0.32), t, r=0))


@prop("rifle_rack")
def rifle_rack(p):  # against a wall at +Y; six rifles
    for x in (-3.4, 3.4):
        p.add("planks", (112, 84, 56), box((0.3, 1.5, 5.6), (x, 0, 2.8), r=0.03))
    p.add("planks", (112, 84, 56), box((7.0, 1.5, 0.3), (0, 0, 0.4), r=0.03), box((7.0, 0.5, 0.34), (0, 0.3, 4.0), r=0.03), box((7.0, 0.1, 5.2), (0, 0.7, 2.9), r=0))
    for i in range(6):
        x, wood = -2.75 + i * 1.1, i % 3 == 1
        c = (122, 78, 44) if wood else (46, 47, 48)
        s = "planks" if wood else "plastic"
        p.add(s, c, slab([(-0.13, 0.55), (0.3, 0.55), (0.2, 1.75), (-0.05, 1.75)], 0.16, (x, 0.05, 0), rot(z=90), r=0.03))
        p.add("steel", (50, 51, 52), box((0.18, 0.42, 1.15), (x, 0.12, 2.3), r=0.04), rod((x, 0.12, 2.8), (x, 0.12, 5.1), 0.055, 8))
        p.add(s, c, box((0.24, 0.32, 1.25), (x, 0.12, 3.5), r=0.07), beam((x, -0.02, 2.05), (x, -0.42, 1.8), 0.15, 0.24, r=0.04))
        p.add("steel", (58, 59, 60), slab([(-0.24, 0), (0.12, 0), (0.0, 0.95), (-0.36, 0.95)][::-1], 0.13, (x, -0.35, 2.25), rot(z=90, x=70), r=0.02))


@prop("kit_stand", "hull")
def kit_stand(p):  # a vest and helmet on a post
    p.add("planks", (112, 84, 56), rod((0, 0, 0), (0, 0, 0.2), 0.95, 20, r=0.04), rod((0, 0, 0.2), (0, 0, 5.4), 0.13, 10), beam((-1.0, 0, 4.7), (1.0, 0, 4.7), 0.2, 0.2))
    p.add("cloth", (96, 92, 68), box((1.95, 0.42, 2.0), (0, -0.42, 3.7), r=0.12), box((1.95, 0.42, 2.0), (0, 0.42, 3.7), r=0.12), box((0.4, 1.1, 0.16), (-0.62, 0, 4.78), r=0.05), box((0.4, 1.1, 0.16), (0.62, 0, 4.78), r=0.05), box((2.15, 1.0, 0.7), (0, 0, 3.2), r=0.12))
    for i in range(3):
        p.add("cloth", (84, 80, 58), box((0.54, 0.34, 0.95), (-0.62 + i * 0.62, -0.74, 3.2), r=0.06))
    p.add("cloth", (84, 80, 58), box((0.8, 0.26, 0.5), (0.5, -0.7, 4.2), r=0.06))
    p.add("paint", (92, 90, 68), lathe([(0, 6.55), (0.45, 6.44), (0.78, 6.1), (0.86, 5.7), (0.84, 5.42), (0.78, 5.42), (0.7, 5.8), (0, 6.2)], 22, (0, 0.04, 0), angle=70))


@prop("store_rack")
def store_rack(p):  # heavy shelves, wall at +Y
    for x in (-4.4, 4.4):
        for y in (-1.1, 1.1):
            p.add("paint", (58, 82, 104), box((0.24, 0.24, 8.6), (x, y, 4.3), r=0.02))
        for z in (1.6, 5.2):
            p.add("paint", (58, 82, 104), beam((x, -1.1, z), (x, 1.1, z + 1.8), 0.1, 0.1))
    r = rng(44)
    for level, z in enumerate((0.5, 3.2, 5.9, 8.4)):
        for y in (-1.1, 1.1):
            p.add("paint", ORANGE, box((8.6, 0.16, 0.34), (0, y, z), r=0.02))
        p.add("planks", (170, 146, 112), box((8.6, 2.1, 0.12), (0, 0, z + 0.2), r=0))
        if level == 3:
            break
        x = -4.1
        while x < 3.1:
            w = r.uniform(1.0, 2.2)
            h, d = r.uniform(1.0, 2.05), r.uniform(1.4, 1.9)
            at, k = (x + w / 2, r.uniform(-0.1, 0.1), z + 0.27 + h / 2), r.random()
            if k < 0.42:
                p.add("card", (188, 162, 128), box((w * 0.94, d, h), at, rot(z=r.normal(0, 3)), r=0.02))
                p.add("plastic", (170, 142, 98), box((0.2, d + 0.02, h + 0.02), at, r=0))
            elif k < 0.66:
                p.add("paint", (86, 94, 66), box((w * 0.92, d, h * 0.8), (at[0], at[1], z + 0.27 + h * 0.4), r=0.05))
                p.add("steel", GREY, box((0.3, 0.08, 0.3), (at[0], at[1] - d / 2, z + 0.27 + h * 0.6), r=0.01))
            elif k < 0.86:
                c = [(52, 84, 116), (150, 60, 42), (88, 96, 98)][int(r.integers(3))]
                p.add("plastic", c, box((w * 0.92, d, h * 0.7), (at[0], at[1], z + 0.27 + h * 0.35), r=0.08), box((w * 0.96, d + 0.08, 0.16), (at[0], at[1], z + 0.27 + h * 0.7), r=0.04))
            else:
                p.add("cloth", (104, 98, 74), box((w * 0.9, d, h * 0.8), (at[0], at[1], z + 0.27 + h * 0.4), r=0.3))
            x += w + r.uniform(0.05, 0.3)


@prop("wire_wall", "box")
def wire_wall(p):  # a caged partition 8 along X, 9 high
    for x in (-4, 0, 4):
        p.add("paint", (72, 80, 78), box((0.18, 0.18, 9), (x, 0, 4.5), r=0.02))
    for z in (0.2, 4.5, 8.9):
        p.add("paint", (72, 80, 78), box((8, 0.14, 0.18), (0, 0, z), r=0.02))
    c = card(7.9, 8.7, (0, 0, 7.9, 8.7), (0, 0, 4.55), both=True)
    p.add("netting", (176, 180, 180), c)


# --- Power --------------------------------------------------------------------


@prop("genset_small", "hull")
def genset_small(p):  # a petrol set to carry, for a building site
    for y in (-1.15, 1.15):
        p.add("paint", RED, tube(curve([(-1.7, y, 0.2), (-1.75, y, 1.4), (-1.6, y, 2.6), (-1.1, y, 2.8), (1.1, y, 2.8), (1.6, y, 2.6), (1.75, y, 1.4), (1.7, y, 0.2)], 4), 0.1, 8), rod((-1.7, y, 0.25), (1.7, y, 0.25), 0.1, 8))
    for x in (-1.3, 1.3):
        p.add("paint", RED, rod((x, -1.15, 2.76), (x, 1.15, 2.76), 0.09, 8), rod((x, -1.15, 0.25), (x, 1.15, 0.25), 0.09, 8))
        p.add("rubber", BLACK, rod((x, -0.95, 0), (x, -0.95, 0.2), 0.16, 10), rod((x, 0.95, 0), (x, 0.95, 0.2), 0.16, 10))
    p.add("paint", RED, box((2.7, 1.9, 0.7), (0, 0, 2.35), r=0.2))
    p.add("steel", DARK, rod((0.5, 0, 2.7), (0.5, 0, 2.86), 0.26, 14))
    p.add("steel", (150, 152, 152), box((1.3, 1.4, 1.2), (-0.6, 0, 1.2), r=0.08))
    for i in range(6):
        p.add("steel", GREY, box((1.44, 1.5, 0.06), (-0.6, 0, 0.8 + i * 0.2), r=0))
    p.add("steel", (92, 94, 94), rod((0.2, 0, 1.15), (1.5, 0, 1.15), 0.66, 20, r=0.08))
    p.add("paint", DARK, box((1.5, 0.14, 0.9), (0.75, -1.1, 1.3), r=0.04))
    gauge(p, "dial2", (0.4, -1.2, 1.45), 0.2)
    for i in range(2):
        p.add("plastic", CREAM, rod((0.92 + i * 0.4, -1.16, 1.2), (0.92 + i * 0.4, -1.22, 1.2), 0.15, 12))
    p.add("rust", (170, 150, 140), rod((-1.5, 0.5, 1.5), (-1.5, -0.6, 1.5), 0.26, 12))


@prop("genset_diesel", "exact")
def genset_diesel(p):  # an old engine and dynamo on one frame, along X
    c = (62, 98, 82)
    for y in (-1.2, 1.2):
        p.add("steel", DARK, box((9.6, 0.4, 0.55), (0, y, 0.28), r=0.03))
    for x in (-4.4, -1.6, 1.4, 4.4):
        p.add("steel", DARK, box((0.4, 2.4, 0.4), (x, 0, 0.3), r=0.02))
    p.add("paint", c, box((3.9, 1.9, 1.5), (-1.3, 0, 1.5), r=0.1), box((3.7, 1.5, 1.2), (-1.3, 0, 2.8), r=0.08))  # block and heads
    for i in range(4):
        x = -2.7 + i * 0.93
        p.add("paint", (74, 112, 94), box((0.78, 1.1, 0.42), (x, 0, 3.6), r=0.12))
        p.add("steel", CHROME, tube(curve([(x, -0.5, 3.6), (x, -0.95, 3.4), (x + 0.1, -1.0, 2.6)], 5), 0.05, 6), rod((x, 0, 3.8), (x, 0, 3.95), 0.12, 8))
        pipe(p, [(x, 0.7, 3.0), (x, 1.15, 3.0)], 0.17, (120, 84, 66), surface="rust")
    p.add("rust", (150, 116, 96), rod((-3.1, 1.2, 3.0), (0.6, 1.2, 3.0), 0.27, 12))
    pipe(p, [(0.4, 1.2, 3.0), (0.4, 1.2, 12)], 0.27, (150, 116, 96), surface="rust")
    p.add("rust", (140, 110, 92), rod((0.4, 1.2, 5.6), (0.4, 1.2, 8.8), 0.62, 18, r=0.12))
    p.add("paint", DARK, box((0.7, 2.7, 3.4), (-4.2, 0, 2.2), r=0.06))  # radiator
    for i in range(11):
        p.add("steel", GREY, box((0.08, 2.4, 0.09), (-4.58, 0, 0.9 + i * 0.27), r=0))
    p.add("steel", DARK, rod((-3.6, 0, 2.2), (-3.5, 0, 2.2), 1.1, 20), rod((0.75, 0, 1.7), (1.25, 0, 1.7), 1.25, 26, r=0.06))
    p.add("paint", c, rod((1.25, 0, 1.75), (4.1, 0, 1.75), 1.12, 26, r=0.14))  # dynamo
    for i in range(9):
        p.add("paint", (54, 88, 72), box((2.3, 0.1, 0.16), (2.7, 1.14 * math.cos(i * 0.4 - 1.6 + math.pi / 2 + 0.001), 1.75 + 1.14 * math.sin(i * 0.4 - 1.6 + math.pi / 2)), rot(x=math.degrees(i * 0.4 - 1.6)), r=0))
    p.add("steel", GREY, rod((4.1, 0, 1.75), (4.35, 0, 1.75), 0.8, 20, r=0.05))
    p.add("paint", (146, 150, 142), box((1.8, 0.9, 1.9), (2.7, -0.4, 3.85), r=0.05))
    p.add("panels", NONE, panel("board", 1.6, 1.75, (2.7, -0.86, 3.85)))
    p.add("rubber", BLACK, tube(curve([(3.5, -0.4, 3.0), (4.4, -1.2, 2.2), (4.7, -1.5, 0.4), (4.9, -0.6, 0.1)], 6), 0.12, 8))
    p.add("paint", ORANGE, rod((-1.9, -1.2, 1.5), (-1.9, -1.2, 2.4), 0.28, 14, r=0.04), rod((-0.9, -1.2, 1.5), (-0.9, -1.2, 2.3), 0.24, 14, r=0.04))


@prop("genset_silent")
def genset_silent(p):  # a modern set in its own housing, along X
    c, d = (196, 168, 60), (176, 150, 50)
    p.add("steel", DARK, box((11.4, 4.2, 0.6), (0, 0, 0.3), r=0.04))
    p.add("paint", c, box((11.0, 3.9, 5.0), (0, 0, 3.1), r=0.14))
    p.add("paint", d, box((11.2, 4.1, 0.24), (0, 0, 5.65), r=0.08))
    for k, x in enumerate((-3.9, -0.6)):
        p.add("paint", d, box((3.0, 0.1, 4.2), (x, -1.98, 3.0), r=0.04))
        p.add("steel", DARK, box((0.2, 0.14, 0.7), (x + 1.2, -2.04, 3.1), r=0.03))
        for i in range(9):
            p.add("paint", (88, 78, 40), box((2.1, 0.09, 0.1), (x - 0.25, -2.04, 1.5 + i * 0.2), rot(x=-30), r=0))
    p.add("paint", DARK, box((2.7, 0.1, 3.4), (3.3, -1.98, 3.4), r=0.04))
    p.add("panels", NONE, panel("bars", 1.5, 1.05, (3.0, -2.05, 4.3)))
    for i, (g, col) in enumerate(((GREENLIT, "a"), (GREENLIT, "b"), (AMBER, "c"))):
        p.add("glow", g, rod((4.15, -2.02, 4.7 - i * 0.35), (4.15, -2.08, 4.7 - i * 0.35), 0.09, 10), glow=True)
    p.add("plastic", RED, rod((4.15, -2.0, 3.2), (4.15, -2.2, 3.2), 0.26, 16, r=0.04))
    for i in range(3):
        gauge(p, f"dial{i}", (2.4 + i * 0.75, -2.06, 2.7), 0.28)
    pipe(p, [(-3.6, 0.6, 5.7), (-3.6, 0.6, 12)], 0.36, (150, 152, 152), surface="steel")
    p.add("steel", (150, 152, 152), rod((-3.6, 0.6, 6.6), (-3.6, 0.6, 9.4), 0.85, 20, r=0.14))
    p.add("steel", DARK, box((3.4, 2.6, 0.1), (2.6, 0, 5.8), r=0.02))
    for i in range(7):
        p.add("steel", GREY, box((3.2, 0.12, 0.1), (2.6, -1.0 + i * 0.33, 5.88), r=0))


@prop("switch_wall")
def switch_wall(p):  # cabinets against a wall at +Y
    p.add("paint", (146, 150, 142), box((3.6, 1.3, 7.0), (-1.9, 0, 3.5), r=0.05), box((3.0, 1.3, 7.0), (1.5, 0, 3.5), r=0.05))
    p.add("panels", NONE, panel("board", 3.1, 3.6, (-1.9, -0.67, 4.8)))
    p.add("paint", (134, 138, 130), box((3.1, 0.06, 2.2), (-1.9, -0.66, 1.5), r=0.02), box((2.6, 0.06, 6.3), (1.5, -0.66, 3.5), r=0.03))
    p.add("panels", NONE, panel("volt", 1.1, 1.25, (1.5, -0.7, 5.4)))
    p.add("steel", DARK, box((0.7, 0.2, 1.3), (1.5, -0.72, 3.4), r=0.03))
    p.add("plastic", RED, beam((1.5, -0.85, 3.3), (1.5, -1.5, 3.9), 0.2, 0.2, r=0.06), rod((1.22, -1.5, 3.9), (1.78, -1.5, 3.9), 0.12, 10, r=0.03))
    for i in range(4):
        p.add("steel", GREY, rod((-3.1 + i * 0.7, 0.1, 7.0), (-3.1 + i * 0.7, 0.1, 12), 0.14, 10))


@prop("fuel_drum_rack", "exact")
def fuel_drum_rack(p):  # a drum lying on a cradle, tap at -Y
    for y in (-1.3, 1.3):
        p.add("paint", DARK, beam((-1.3, y, 0), (-0.9, y, 2.0), 0.2, 0.2), beam((1.3, y, 0), (0.9, y, 2.0), 0.2, 0.2), box((2.6, 0.2, 0.2), (0, y, 1.6), r=0.02))
    prof = [(0, 0.05), (0.95, 0.05), (1.03, 0.06), (0.98, 0.12), (0.98, 1.2), (1.04, 1.26), (0.98, 1.32), (0.98, 2.25), (1.04, 2.31), (0.98, 2.37), (0.98, 3.44), (1.03, 3.5), (0.95, 3.5), (0, 3.5)]
    p.add("paint", (150, 58, 40), lathe(prof, 24, (0, 1.75, 2.75), rot(x=90), angle=60))
    p.add("steel", CHROME, rod((0, -1.75, 2.1), (0, -2.2, 2.1), 0.1, 10), rod((0, -2.12, 2.1), (0, -2.12, 1.75), 0.08, 8), beam((-0.25, -2.0, 2.3), (0.25, -2.0, 2.3), 0.08, 0.08))
    p.add("steel", GREY, lathe([(0, 0), (0.55, 0), (0.7, 0.7), (0.66, 0.7), (0.5, 0.06), (0, 0.06)], 18, (0, -2.0, 0)))


@prop("fuel_cans", "exact")
def fuel_cans(p):
    for x, y, a, c in ((-1.1, 0, 5, OLIVE), (0.0, 0.1, -3, (142, 48, 36)), (1.1, -0.15, 12, OLIVE)):
        t = rot(z=a)
        m = lambda *q: t @ np.array(q, float) + (x, y, 0)
        p.add("paint", c, box((0.72, 1.6, 2.1), m(0, 0, 1.08), t, r=0.12))
        for s in (-1, 1):
            p.add("paint", c, beam(m(s * 0.37, -0.55, 0.5), m(s * 0.37, 0.55, 1.6), 0.07, 0.1), beam(m(s * 0.37, 0.55, 0.5), m(s * 0.37, -0.55, 1.6), 0.07, 0.1))
        for k in (-0.2, 0, 0.2):
            p.add("paint", c, tube(curve([m(k, -0.25, 2.1), m(k, -0.2, 2.4), m(k, 0.4, 2.4), m(k, 0.45, 2.1)], 4), 0.05, 6))
        p.add("steel", GREY, rod(m(0, -0.6, 2.1), m(0, -0.75, 2.35), 0.19, 10))


@prop("fuel_tank_wall", "exact")
def fuel_tank_wall(p):  # a long tank on legs, along X, wall at +Y
    p.add("paint", (170, 172, 164), lathe([(0, -4.2), (0.9, -4.1), (1.6, -3.7), (1.7, -3.4), (1.7, 3.4), (1.6, 3.7), (0.9, 4.1), (0, 4.2)], 28, (0, 0, 3.9), rot(y=90), angle=50))
    for x in (-2.6, 2.6):
        p.add("steel", DARK, box((0.4, 3.0, 0.3), (x, 0, 2.3), r=0.02), box((0.3, 0.3, 2.3), (x, -1.2, 1.15)), box((0.3, 0.3, 2.3), (x, 1.2, 1.15)), rod((x - 0.12, 0, 3.9), (x + 0.12, 0, 3.9), 1.75, 28))
    p.add("paint", RED, box((3.2, 0.03, 0.5), (0, -1.71, 3.9), r=0))
    gauge(p, "dial2", (3.0, -1.76, 4.4), 0.4)
    pipe(p, [(0, -0.6, 2.3), (0, -0.6, 1.0), (-4.4, -0.6, 1.0), (-4.4, -0.6, 0)], 0.14, (142, 70, 48))
    wheel(p, (0, -1.05, 1.5), 0.3, RED)


# --- Workshop -----------------------------------------------------------------


@prop("bench_rough", "exact")
def bench_rough(p):  # a door laid over two trestles
    p.add("planks", (146, 120, 88), box((7.4, 2.9, 0.22), (0, 0, 3.2), rot(z=1.5), r=0.02))
    for x in (-2.6, 2.6):
        for s in (-1, 1):
            p.add("planks", (128, 100, 70), beam((x - 0.5, s * 1.2, 0), (x, s * 0.5, 3.0), 0.3, 0.16), beam((x + 0.5, s * 1.2, 0), (x, s * 0.5, 3.0), 0.3, 0.16))
        p.add("planks", (128, 100, 70), beam((x, -1.3, 3.0), (x, 1.3, 3.0), 0.34, 0.26))
    p.add("paint", (70, 86, 96), box((0.7, 1.0, 0.5), (-2.7, -0.8, 3.56), r=0.08), box((0.8, 0.3, 0.6), (-2.7, -1.45, 3.86), r=0.05), box((0.8, 0.3, 0.6), (-2.7, -0.95, 3.86), r=0.05))
    p.add("steel", CHROME, rod((-2.7, -2.1, 3.6), (-2.7, -0.9, 3.6), 0.09, 8), rod((-3.1, -2.05, 3.6), (-2.3, -2.05, 3.6), 0.05, 6))
    p.add("paint", (150, 50, 38), box((1.9, 0.9, 0.7), (1.0, 0.7, 3.68), rot(z=-10), r=0.05), box((0.12, 0.9, 0.7), (1.0, 0.7, 4.3), rot(z=-10, y=10), r=0.03))
    p.add("planks", WOOD, beam((-1.2, -0.9, 3.38), (0.3, -0.4, 3.38), 0.14, 0.12))
    p.add("steel", DARK, box((0.3, 0.7, 0.26), (0.35, -0.38, 3.42), rot(z=18), r=0.04))
    for i in range(4):
        p.add("steel", CHROME, beam((1.6 + i * 0.3, -0.9, 3.34), (1.8 + i * 0.3, 0.0, 3.34), 0.12, 0.05))


@prop("bench_steel")
def bench_steel(p):  # 14 long, wall at +Y: loading press, lamps, parts bins
    p.add("steel", (128, 132, 132), box((14, 3.2, 0.22), (0, 0, 3.4), r=0.04))
    p.add("paint", (46, 62, 72), box((14, 0.3, 3.4), (0, 1.45, 5.3), r=0.03))
    for x0 in (-5.3, 5.3):
        p.add("paint", (46, 62, 72), box((3.2, 2.8, 3.2), (x0, 0, 1.65), r=0.05))
        for i in range(4):
            p.add("paint", (58, 76, 88), box((2.9, 0.08, 0.66), (x0, -1.42, 0.55 + i * 0.74), r=0.03))
            p.add("steel", CHROME, box((1.4, 0.12, 0.08), (x0, -1.5, 0.74 + i * 0.74), r=0.02))
    p.add("steel", (110, 114, 114), box((7.2, 2.6, 0.12), (0, 0, 0.8), r=0.01))
    p.add("paint", OLIVE, box((1.8, 1.6, 1.1), (-2.2, 0, 1.42), r=0.05), box((1.6, 1.6, 0.9), (0.4, 0, 1.32), r=0.05))
    # Bins on the back board
    r = rng(8)
    for row in range(2):
        for i in range(9):
            c = [RED, (52, 92, 140), YELLOW][(i // 3 + row) % 3]
            x, z = -6.2 + i * 0.92, 5.05 + row * 0.86
            p.add("plastic", c, box((0.8, 0.9, 0.12), (x, 0.88, z - 0.26), r=0.02), box((0.8, 0.1, 0.36), (x, 0.44, z - 0.12), r=0.02), box((0.06, 0.9, 0.6), (x - 0.38, 0.88, z), r=0), box((0.06, 0.9, 0.6), (x + 0.38, 0.88, z), r=0))
            p.add("steel", [(196, 160, 82), GREY, CHROME][int(r.integers(3))], box((0.62, 0.66, 0.2), (x, 0.88, z - 0.1), rot(x=6), r=0.08))
    for i in range(6):  # tools on the right of the board
        x = 2.8 + i * 0.55
        p.add("steel", CHROME, box((0.12, 0.06, 1.0 + 0.16 * i), (x, 1.26, 5.7 - 0.08 * i), r=0.02))
        p.add("plastic", [RED, YELLOW][i % 2], box((0.18, 0.12, 0.5), (x, 1.24, 5.0 - 0.14 * i), r=0.05))
    # Loading press
    p.add("paint", (156, 48, 36), box((0.9, 0.9, 0.3), (-4.4, -0.8, 3.66), r=0.05), box((0.34, 0.5, 1.9), (-4.75, -0.8, 4.7), r=0.06), box((0.34, 0.5, 1.9), (-4.05, -0.8, 4.7), r=0.06), box((1.06, 0.7, 0.36), (-4.4, -0.8, 5.7), r=0.06))
    p.add("steel", CHROME, rod((-4.4, -0.8, 3.8), (-4.4, -0.8, 4.9), 0.14, 12), rod((-4.4, -0.8, 5.8), (-4.4, -0.8, 6.2), 0.16, 12), rod((-3.9, -1.0, 4.0), (-3.2, -1.5, 5.6), 0.06, 8))
    p.add("plastic", BLACK, lathe([(0, -0.2), (0.18, -0.12), (0.2, 0.05), (0, 0.2)], 12, (-3.2, -1.5, 5.7)))
    p.add("steel", (200, 164, 84), *[rod((-3.0 + 0.2 * (i % 6), -0.6 - 0.2 * (i // 6), 3.5), (-3.0 + 0.2 * (i % 6), -0.6 - 0.2 * (i // 6), 3.92), 0.065, 8, end=0.05) for i in range(24)])
    # Vice, mat and a gun being worked on
    p.add("paint", (70, 86, 96), box((0.8, 1.1, 0.5), (5.9, -0.9, 3.76), r=0.08), box((0.9, 0.34, 0.7), (5.9, -1.6, 4.1), r=0.05), box((0.9, 0.34, 0.7), (5.9, -1.05, 4.1), r=0.05))
    p.add("rubber", (52, 74, 66), box((4.2, 2.0, 0.06), (1.6, -0.4, 3.54), r=0.02))
    p.add("steel", (52, 53, 54), box((1.5, 0.2, 0.42), (1.4, -0.2, 3.74), rot(z=8), r=0.05), rod((2.1, -0.1, 3.78), (3.5, 0.1, 3.78), 0.06, 8), box((0.5, 0.18, 0.24), (0.8, -1.0, 3.66), rot(z=-20), r=0.03))
    p.add("plastic", (48, 48, 48), box((0.9, 0.26, 0.5), (0.2, -0.35, 3.76), rot(z=8), r=0.08))
    for x in (-1.6, 4.6):  # jointed lamps
        p.add("steel", DARK, rod((x, 1.1, 3.5), (x, 1.1, 3.7), 0.3, 14), rod((x, 1.1, 3.7), (x + 0.5, 0.6, 5.2), 0.05, 6), rod((x + 0.5, 0.6, 5.2), (x + 0.1, -0.5, 6.0), 0.05, 6))
        p.add("paint", (156, 48, 36), lathe([(0.1, 0.5), (0.2, 0.4), (0.46, 0), (0.42, 0), (0.14, 0.34)], 16, (x + 0.1, -0.6, 5.6), rot(x=-14)))
        p.add("glow", LAMP, rod((x + 0.1, -0.6, 5.64), (x + 0.1, -0.58, 5.72), 0.3, 14), glow=True)


@prop("pillar_drill", "hull")
def pillar_drill(p):
    c = (60, 104, 92)
    p.add("steel", (104, 108, 108), box((1.9, 2.4, 0.3), (0, 0, 0.15), r=0.05), rod((0, 0.7, 0.3), (0, 0.7, 6.0), 0.24, 14), box((1.6, 1.6, 0.18), (0, -0.4, 3.2), r=0.04))
    p.add("paint", c, box((1.3, 2.6, 1.2), (0, -0.1, 5.8), r=0.12), box((1.4, 2.9, 0.4), (0, 0.1, 6.6), r=0.14))
    p.add("steel", CHROME, rod((0, -0.9, 5.3), (0, -0.9, 4.6), 0.2, 12), rod((0, -0.9, 4.6), (0, -0.9, 4.2), 0.16, 12, end=0.1), rod((0, -0.9, 4.2), (0, -0.9, 3.6), 0.05, 6))
    for a in (0, 120, 240):
        t = math.radians(a)
        p.add("steel", CHROME, rod((0.7, -0.5, 5.6), (0.85, -0.5 + 0.8 * math.cos(t), 5.6 + 0.8 * math.sin(t)), 0.05, 6))
        p.add("plastic", BLACK, rod((0.83, -0.5 + 0.75 * math.cos(t), 5.6 + 0.75 * math.sin(t)), (0.87, -0.5 + 0.98 * math.cos(t), 5.6 + 0.98 * math.sin(t)), 0.1, 8, r=0.02))
    p.add("plastic", RED, rod((0.3, -1.4, 6.0), (0.3, -1.5, 6.0), 0.15, 12))


@prop("solder_desk")
def solder_desk(p):  # electronics, wall at +Y
    p.add("planks", (168, 142, 108), box((6.4, 2.8, 0.22), (0, 0, 3.2), r=0.03))
    for x in (-2.95, 2.95):
        p.add("paint", GREY, box((0.24, 2.5, 3.1), (x, 0, 1.55), r=0.02))
    p.add("paint", GREY, box((6.0, 0.8, 0.12), (0, 0.9, 5.3), r=0.02), box((0.16, 0.7, 2.1), (-2.9, 0.95, 4.3)), box((0.16, 0.7, 2.1), (2.9, 0.95, 4.3)))
    for x, s, c in ((-1.7, "scope", (120, 128, 122)), (0.6, "text2", (96, 98, 96))):
        p.add("paint", c, box((2.1, 1.4, 1.5), (x, 0.5, 4.08), r=0.07))
        p.add("panels", NONE, panel(s, 1.2, 1.0, (x - 0.3, -0.225, 4.12)))
        for i in range(6):
            p.add("steel", CHROME, rod((x + 0.55 + 0.26 * (i % 2), -0.2, 3.7 + 0.35 * (i // 2)), (x + 0.55 + 0.26 * (i % 2), -0.32, 3.7 + 0.35 * (i // 2)), 0.09, 10))
    p.add("rubber", (52, 74, 66), box((2.8, 1.3, 0.05), (-0.4, -0.7, 3.33), r=0.01))
    p.add("plastic", (40, 96, 62), box((1.0, 0.7, 0.06), (-0.6, -0.7, 3.4), rot(z=12), r=0))
    r = rng(3)
    for i in range(12):
        p.add("plastic", BLACK if i % 3 else (190, 150, 60), box((0.16, 0.12, 0.1), (-0.95 + 0.17 * (i % 5) + r.normal(0, 0.02), -0.95 + 0.2 * (i // 5), 3.46), rot(z=12), r=0))
    p.add("plastic", (60, 74, 92), box((0.9, 0.8, 0.6), (2.2, -0.4, 3.62), r=0.05))
    p.add("steel", CHROME, rod((1.6, -0.9, 3.5), (0.9, -0.75, 3.42), 0.04, 6))
    p.add("plastic", ORANGE, rod((2.1, -1.0, 3.55), (1.6, -0.9, 3.5), 0.08, 8, r=0.02))
    for i in range(5):
        p.add("plastic", [RED, BLUE, YELLOW, GREEN, BLACK][i], rod((-2.3 + i * 0.9, 0.7, 5.75), (-2.3 + i * 0.9, 1.1, 5.75), 0.36, 16, r=0.05))


# --- First aid ----------------------------------------------------------------


@prop("field_cot", "exact")
def field_cot(p):  # a stretcher on trestles, head at +Y
    for x in (-1.15, 1.15):
        p.add("planks", (140, 108, 74), rod((x, -4.4, 2.3), (x, 4.4, 2.3), 0.12, 10))
    p.add("cloth", (112, 112, 84), box((2.3, 7.2, 0.14), (0, 0, 2.28), r=0.05))
    p.add("cloth", (204, 200, 188), box((1.8, 1.2, 0.36), (0, 2.8, 2.5), r=0.15))
    p.add("cloth", (128, 58, 48), box((2.2, 2.2, 0.3), (0, -2.2, 2.44), rot(z=3), r=0.12))
    for y in (-2.6, 2.6):
        for s in (-1, 1):
            p.add("steel", DARK, beam((s * 1.4, y - 0.6, 0), (s * -0.0 + s * 1.1, y, 2.2), 0.12, 0.12), beam((s * 1.4, y + 0.6, 0), (s * 1.1, y, 2.2), 0.12, 0.12))
        p.add("steel", DARK, beam((-1.2, y, 2.12), (1.2, y, 2.12), 0.14, 0.12))


@prop("drip_stand", "hull")
def drip_stand(p):
    for i in range(5):
        a = i * 2 * math.pi / 5
        p.add("steel", CHROME, rod((0, 0, 0.35), (0.85 * math.cos(a), 0.85 * math.sin(a), 0.2), 0.05, 6))
        p.add("rubber", BLACK, rod((0.85 * math.cos(a) - 0.04, 0.85 * math.sin(a), 0.1), (0.85 * math.cos(a) + 0.04, 0.85 * math.sin(a), 0.1), 0.1, 10))
    p.add("steel", CHROME, rod((0, 0, 0.3), (0, 0, 6.6), 0.05, 8), tube(curve([(-0.6, 0, 6.35), (-0.5, 0, 6.6), (0, 0, 6.6), (0.5, 0, 6.6), (0.6, 0, 6.35)], 4), 0.035, 6))
    p.add("glass", (206, 220, 216), box((0.62, 0.2, 1.0), (-0.55, 0, 5.75), r=0.09), clear=0.35)
    p.add("glass", (150, 34, 30), box((0.6, 0.2, 0.9), (0.55, 0, 5.8), r=0.09))
    p.add("plastic", (214, 220, 218), tube(curve([(-0.55, 0, 5.2), (-0.5, -0.1, 4.0), (-0.2, -0.3, 3.0), (-0.5, -0.5, 2.6)], 6), 0.025, 5))


@prop("theatre_lamp", "none")
def theatre_lamp(p):  # over the operating table, hangs from the origin
    p.add("paint", WHITE, rod((0, 0, -0.2), (0, 0, 0), 0.5, 20, r=0.04), rod((0, 0, -2.0), (0, 0, -0.2), 0.12, 12), rod((0, 0, -1.9), (1.7, 0, -2.6), 0.1, 10), rod((1.7, 0, -2.6), (0.2, 0, -3.3), 0.1, 10))
    p.add("paint", WHITE, lathe([(0, 0.55), (0.6, 0.5), (1.5, 0.18), (1.6, 0), (1.5, -0.04), (0, -0.04)], 30, (0, 0, -3.9), angle=50))
    p.add("steel", CHROME, rod((0, 0, -4.3), (0, 0, -3.9), 0.09, 8))
    for i in range(7):
        a, d = i * math.pi / 3, 0 if i == 6 else 0.95
        p.add("glow", (255, 250, 236), rod((d * math.cos(a), d * math.sin(a), -3.99), (d * math.cos(a), d * math.sin(a), -3.94), 0.36, 16), glow=True)


@prop("med_trolley", "hull")
def med_trolley(p):
    for x in (-1.3, 1.3):
        for y in (-0.8, 0.8):
            p.add("steel", CHROME, rod((x, y, 0.3), (x, y, 3.4), 0.06, 8))
            p.add("rubber", BLACK, rod((x - 0.06, y, 0.17), (x + 0.06, y, 0.17), 0.17, 12))
    for z in (0.7, 1.9, 3.1):
        p.add("steel", (196, 202, 204), box((2.7, 1.7, 0.08), (0, 0, z), r=0.02), box((2.7, 0.05, 0.24), (0, -0.83, z + 0.12), r=0), box((2.7, 0.05, 0.24), (0, 0.83, z + 0.12), r=0))
    p.add("cloth", (204, 214, 212), box((1.5, 1.2, 0.05), (-0.4, 0, 3.18), r=0.01))
    for i in range(5):
        p.add("steel", CHROME, beam((-0.95 + i * 0.26, -0.45, 3.23), (-0.9 + i * 0.26, 0.35, 3.23), 0.07, 0.04))
    for i, c in enumerate(((120, 72, 32), (206, 216, 214), (56, 104, 140))):
        p.add("glaze", c, lathe([(0, 0), (0.17, 0), (0.18, 0.4), (0.08, 0.5), (0.08, 0.62), (0, 0.62)], 12, (0.65 + (i % 2) * 0.4, -0.3 + i * 0.32, 3.15)))
    p.add("card", (222, 224, 216), box((1.0, 0.8, 0.6), (-0.6, 0, 2.24), r=0.02), box((0.8, 0.8, 0.45), (0.5, 0, 2.17), rot(z=8), r=0.02))
    p.add("cloth", (196, 204, 202), box((1.7, 1.2, 0.5), (0, 0, 1.0), r=0.16))


@prop("screen_cloth", "box")
def screen_cloth(p):  # a folding screen, 7 along X
    for i in range(3):
        a = (18, -18, 18)[i]
        x, y = -2.25 + i * 2.25, 0
        t = rot(z=a)
        m = lambda *q: t @ np.array(q, float) + (x, y, 0)
        for s in (-1.15, 1.15):
            p.add("steel", CHROME, rod(m(s, 0, 0.1), m(s, 0, 6.2), 0.05, 8))
        for z in (0.8, 6.1):
            p.add("steel", CHROME, rod(m(-1.15, 0, z), m(1.15, 0, z), 0.04, 6))
        pts = np.linspace(-1.08, 1.08, 15)
        ring_ = [(u, 0.05 * math.sin(k * 2.2)) for k, u in enumerate(pts)]
        ring_ = ring_ + [(u, v + 0.03) for u, v in reversed(ring_)]
        p.add("cloth", (176, 196, 188), loft([[m(u, v, z) for u, v in ring_] for z in (0.85, 6.05)], angle=60))


# --- Water --------------------------------------------------------------------


@prop("water_drums", "exact")
def water_drums(p):  # three blue drums, one on top as a filter
    for x, y, z in ((-1.15, 0, 0), (1.15, 0, 0), (0, 0, 3.7)):
        prof = [(0, 0), (0.9, 0), (1.04, 0.12), (1.06, 1.1), (1.0, 1.18), (1.06, 1.26), (1.06, 2.3), (1.0, 2.38), (1.06, 2.46), (1.04, 3.25), (0.9, 3.4), (0, 3.4)]
        p.add("plastic", (40, 92, 148), lathe(prof, 24, (x, y, z), angle=55))
        p.add("plastic", BLACK, rod((x + 0.45, y, z + 3.4), (x + 0.45, y, z + 3.5), 0.2, 12))
    p.add("planks", WOOD, box((3.8, 1.9, 0.2), (0, 0, 3.55), r=0.02))
    p.add("cloth", (212, 206, 188), lathe([(0, 7.4), (0.6, 7.3), (1.12, 7.16), (1.14, 6.8), (1.1, 6.8)], 22, angle=60))
    p.add("rubber", (66, 92, 72), tube(curve([(0, -1.0, 4.0), (0.2, -1.5, 3.9), (1.0, -1.7, 3.0), (2.0, -1.3, 3.6), (1.5, -0.3, 3.8), (1.45, 0, 3.4)], 7), 0.08, 7))
    p.add("steel", CHROME, rod((-1.15, -1.0, 0.6), (-1.15, -1.4, 0.6), 0.09, 8), rod((-1.15, -1.32, 0.6), (-1.15, -1.32, 0.3), 0.07, 8))
    p.add("steel", ZINC, lathe([(0, 0), (0.45, 0), (0.6, 0.8), (0.56, 0.8), (0.42, 0.06), (0, 0.06)], 18, (-1.15, -1.7, 0)))


@prop("filter_columns", "exact")
def filter_columns(p):  # three filters on a frame, wall at +Y, tap and sink left
    for x in (-3.2, 3.2):
        p.add("steel", DARK, box((0.2, 0.2, 6.8), (x, 0.7, 3.4), r=0.02), beam((x, 0.7, 0.1), (x, -0.9, 0.1), 0.2, 0.16))
    for z in (2.2, 5.6):
        p.add("steel", DARK, box((6.6, 0.16, 0.24), (0, 0.7, z), r=0.02))
    for i in range(3):
        x = -1.6 + i * 1.9
        p.add("plastic", (54, 108, 160), rod((x, 0, 1.6), (x, 0, 5.0), 0.6, 22, r=0.12))
        p.add("plastic", (28, 34, 42), rod((x, 0, 5.0), (x, 0, 5.5), 0.68, 22, r=0.05))
        for k in range(3):
            p.add("plastic", (44, 94, 144), rod((x, 0, 2.4 + k * 0.8), (x, 0, 2.5 + k * 0.8), 0.64, 22))
        p.add("steel", GREY, box((0.5, 0.8, 0.14), (x, 0.4, 4.9), r=0.01))
        gauge(p, "dial0", (x, -0.64, 5.9), 0.26)
        p.add("steel", CHROME, rod((x, 0, 5.5), (x, 0, 6.2), 0.09, 8), rod((x, -0.5, 5.9), (x, 0, 5.9), 0.06, 8))
        if i < 2:
            p.add("steel", CHROME, rod((x, 0, 6.2), (x + 1.9, 0, 6.2), 0.12, 10))
            wheel(p, (x + 0.95, -0.35, 6.2), 0.24, RED)
    pipe(p, [(2.2, 0, 6.2), (2.9, 0, 6.2), (2.9, 0, 12)], 0.14, CHROME, surface="steel")
    pipe(p, [(-1.6, 0, 6.2), (-2.7, 0, 6.2), (-2.7, -0.3, 3.6)], 0.12, CHROME, surface="steel")
    p.add("steel", (170, 174, 174), loft([[(-3.4, -1.1, 2.3), (-2.0, -1.1, 2.3), (-2.0, 0.3, 2.3), (-3.4, 0.3, 2.3)], [(-3.5, -1.2, 3.0), (-1.95, -1.2, 3.0), (-1.95, 0.4, 3.0), (-3.5, 0.4, 3.0)]]))
    p.add("paint", (120, 124, 120), box((1.2, 0.9, 2.3), (-2.7, -0.3, 1.15), r=0.04))


@prop("filter_plant", "exact")
def filter_plant(p):  # 13 along X: two pressure tanks, a pump and a panel, wall at +Y
    for x, c in ((-4.4, (70, 116, 140)), (-0.9, (70, 116, 140))):
        for a in (45, 135, 225, 315):
            t = math.radians(a)
            p.add("steel", DARK, box((0.24, 0.24, 1.3), (x + 1.1 * math.cos(t), 1.1 * math.sin(t), 0.65), r=0.02))
        p.add("paint", c, lathe([(0, 1.0), (0.9, 1.1), (1.45, 1.5), (1.55, 1.9), (1.55, 6.6), (1.45, 7.0), (0.9, 7.4), (0, 7.5)], 30, (x, 0, 0), angle=45))
        p.add("steel", GREY, *[rod((x, 0, z), (x, 0, z + 0.14), 1.6, 30) for z in (2.4, 6.0)])
        p.add("steel", CHROME, rod((x, -1.5, 4.2), (x, -1.66, 4.2), 0.55, 20, r=0.03), *[rod((x + 0.44 * math.cos(k * math.pi / 4), -1.64, 4.2 + 0.44 * math.sin(k * math.pi / 4)), (x + 0.44 * math.cos(k * math.pi / 4), -1.74, 4.2 + 0.44 * math.sin(k * math.pi / 4)), 0.06, 6) for k in range(8)])
        gauge(p, "dial0", (x + 0.7, -1.58, 5.5), 0.32)
        pipe(p, [(x, 0, 7.4), (x, 0, 8.4), (3.4, 0, 8.4)], 0.24, (142, 70, 48))
        pipe(p, [(x, 0, 1.1), (x, 0, 0.5), (x, -1.9, 0.5), (3.2, -1.9, 0.5)], 0.2, (58, 98, 128))
        wheel(p, (x + 0.9, -0.42, 8.4), 0.34, RED)
    pipe(p, [(3.4, 0, 8.4), (3.4, 0, 2.2)], 0.24, (142, 70, 48))
    pipe(p, [(1.6, 0, 8.4), (1.6, 0, 12)], 0.24, (142, 70, 48))
    p.add("concrete", (160, 158, 150), box((4.0, 2.6, 0.5), (4.3, 0, 0.25), r=0.04))
    p.add("paint", (70, 86, 96), rod((3.4, 0, 0.7), (3.4, 0, 2.2), 0.7, 20, r=0.08), rod((3.9, 0, 1.4), (6.0, 0, 1.4), 0.62, 20, r=0.08))
    p.add("paint", (62, 76, 86), *[box((1.4, 0.08, 0.14), (5.0, 0.62 * math.cos(k * 0.52), 1.4 + 0.62 * math.sin(k * 0.52)), rot(x=math.degrees(k * 0.52)), r=0) for k in range(12)])
    p.add("paint", (146, 150, 142), box((2.0, 0.7, 2.8), (5.2, 1.0, 5.2), r=0.05), box((0.3, 0.3, 3.8), (5.2, 1.0, 1.9)))
    p.add("panels", NONE, panel("bars", 1.4, 1.0, (5.2, 0.63, 5.8)))
    for i in range(3):
        p.add("glow", [GREENLIT, GREENLIT, AMBER][i], rod((4.7 + i * 0.5, 0.66, 4.8), (4.7 + i * 0.5, 0.6, 4.8), 0.1, 10), glow=True)
        p.add("plastic", BLACK, rod((4.7 + i * 0.5, 0.66, 4.3), (4.7 + i * 0.5, 0.5, 4.3), 0.13, 10))


@prop("bottle_crates", "exact")
def bottle_crates(p):
    for x, y, z, a in ((-0.9, 0, 0, 3), (1.0, 0.1, 0, -5), (-0.8, 0, 1.3, -4)):
        t = rot(z=a)
        m = lambda *q: t @ np.array(q, float) + (x, y, z)
        c = (52, 104, 86)
        p.add("plastic", c, box((1.7, 1.3, 0.1), m(0, 0, 0.05), t, r=0), *[box((1.7, 0.08, 0.3), m(0, s * 0.62, h), t, r=0.02) for s in (-1, 1) for h in (0.3, 0.8)], *[box((0.08, 1.3, 0.3), m(s * 0.82, 0, h), t, r=0.02) for s in (-1, 1) for h in (0.3, 0.8)], *[box((0.12, 0.12, 0.95), m(s * 0.8, q * 0.6, 0.5), t, r=0.02) for s in (-1, 1) for q in (-1, 1)])
        for i in range(3):
            for j in range(2):
                p.add("glass", (150, 196, 214), lathe([(0, 0.1), (0.22, 0.1), (0.22, 0.85), (0.09, 1.05), (0.09, 1.16), (0, 1.16)], 10, m(-0.52 + i * 0.52, -0.3 + j * 0.6, 0)), clear=0.35)
                p.add("plastic", (40, 92, 148), rod(m(-0.52 + i * 0.52, -0.3 + j * 0.6, 1.14), m(-0.52 + i * 0.52, -0.3 + j * 0.6, 1.25), 0.11, 8))


# --- Signals --------------------------------------------------------------------


def machine(p, x, y, z, w, kind, seed):
    """One unit in a rack, its front at y."""
    r = rng(seed)
    h = (0.5, 0.78, 0.36)[kind % 3]
    p.add("paint", [(48, 51, 53), (74, 78, 80), (38, 40, 42)][kind % 3], box((w, 0.3, h * 0.94), (x, y + 0.15, z + h / 2), r=0.02))
    if kind % 3 == 1:  # drives
        for i in range(8):
            p.add("steel", (104, 108, 110), box((w * 0.1, 0.05, h * 0.74), (x - w * 0.42 + i * w * 0.115, y - 0.02, z + h / 2), r=0.01))
            p.add("glow", GREENLIT if r.random() < 0.8 else AMBER, box((0.06, 0.02, 0.05), (x - w * 0.42 + i * w * 0.115, y - 0.055, z + h * 0.78), r=0), glow=True)
    else:
        p.add("rubber", BLACK, *[box((w * 0.03, 0.03, h * 0.5), (x - w * 0.36 + i * w * 0.05, y - 0.005, z + h / 2), r=0) for i in range(9)])
        for i in range(5):
            if r.random() < 0.8:
                p.add("glow", [GREENLIT, (90, 170, 255), AMBER][int(r.integers(3))], box((0.07, 0.02, 0.07), (x + w * (0.16 + i * 0.06), y - 0.01, z + h * 0.55), r=0), glow=True)
    return h


def cabinet(p, x, seed, high=7.6):
    p.add("paint", (34, 36, 38), box((2.6, 0.16, high), (x, 1.3, high / 2), r=0.02), box((2.7, 2.9, 0.18), (x, 0, high), r=0.03), box((2.7, 2.9, 0.3), (x, 0, 0.15), r=0.03))
    for s in (-1.3, 1.3):
        p.add("paint", (34, 36, 38), box((0.1, 2.8, high - 0.3), (x + s, 0, high / 2), r=0.01))
        p.add("steel", GREY, box((0.1, 0.1, high - 0.5), (x + s * 0.9, -1.1, high / 2), r=0))
    z, k, r = 0.45, 0, rng(seed)
    while z < high - 0.9:
        z += machine(p, x, -1.1, z, 2.2, int(r.integers(3)), seed * 31 + k) + 0.05
        k += 1
        if r.random() < 0.16:
            z += 0.3
    for i in range(4):
        q = r.uniform(1.2, high - 1.5, 2)
        p.add("rubber", [(40, 92, 150), (190, 150, 50), (150, 50, 40), BLACK][i], tube(curve([(x - 0.9 + i * 0.5, -1.14, q[0]), (x - 1.0 + i * 0.5, -1.5, (q[0] + q[1]) / 2 - 0.3), (x - 0.7 + i * 0.5, -1.14, q[1])], 7), 0.035, 5))


@prop("rack_open", "exact")
def rack_open(p):  # one frame with a few old machines
    for x in (-1.25, 1.25):
        for y in (-0.9, 0.9):
            p.add("steel", GREY, box((0.12, 0.12, 6.6), (x, y, 3.3), r=0.01))
        p.add("steel", GREY, box((0.12, 1.9, 0.12), (x, 0, 0.1)), box((0.12, 1.9, 0.12), (x, 0, 6.55)))
    p.add("steel", GREY, box((2.6, 0.12, 0.12), (0, -0.9, 6.55)), box((2.6, 0.12, 0.12), (0, 0.9, 6.55)))
    z = 0.8
    for i, k in enumerate((1, 0, 2, 1, 0)):
        p.add("paint", (60, 64, 66), box((2.3, 1.7, (0.5, 0.78, 0.36)[k] * 0.9), (0, 0, z + (0.5, 0.78, 0.36)[k] / 2), r=0.02))
        z += machine(p, 0, -1.0, z, 2.3, k, 60 + i) + (0.12, 0.5, 0.1, 0.4, 0)[i]
    p.add("rubber", BLACK, tube(curve([(0.9, 0.9, 4.6), (1.5, 1.2, 3.0), (1.3, 1.1, 0.6), (2.2, 0.6, 0.08), (3.0, 0.9, 0.08)], 7), 0.07, 6), tube(curve([(-0.6, -1.05, 3.2), (-0.9, -1.4, 2.6), (-0.5, -1.05, 1.6)], 6), 0.04, 5))


@prop("rack_pair")
def rack_pair(p):
    cabinet(p, -1.4, 3)
    cabinet(p, 1.4, 7)


@prop("rack_row")
def rack_row(p):
    for i in range(4):
        cabinet(p, -4.2 + i * 2.8, 11 + i, 8.2)
    p.add("steel", ZINC, box((11.2, 1.2, 0.1), (0, 0.4, 9.2), r=0))
    for i in range(5):
        p.add("rubber", [BLACK, (40, 92, 150), BLACK, (150, 50, 40), BLACK][i], rod((-5.6, 0.0 + i * 0.2, 9.32), (5.6, 0.0 + i * 0.2, 9.32), 0.08, 6))
    for x in (-5.4, 0, 5.4):
        p.add("steel", GREY, rod((x, 0.4, 9.2), (x, 0.4, 12), 0.04, 6))


@prop("signal_desk")
def signal_desk(p):  # sit at -Y; three screens
    p.add("paint", (70, 76, 78), box((8.0, 3.0, 0.22), (0, 0, 2.95), r=0.03), box((0.2, 2.7, 2.9), (-3.8, 0, 1.45)), box((0.2, 2.7, 2.9), (3.8, 0, 1.45)), box((7.6, 0.12, 1.6), (0, 1.2, 2.0), r=0))
    for x, a, s in ((-2.5, 20, "text"), (0, 0, "text2"), (2.5, -20, "bars")):
        t = rot(z=a)
        y = 0.5 - abs(x) * 0.12
        m = lambda *q: t @ np.array(q, float) + (x, y, 0)
        p.add("plastic", (62, 64, 64), box((2.3, 0.5, 1.8), m(0, 0, 4.6), t, r=0.08), box((1.6, 1.0, 1.3), m(0, 0.6, 4.5), t, r=0.14), box((1.1, 0.9, 0.5), m(0, 0.3, 3.4), t, r=0.05))
        p.add("panels", NONE, panel(s, 1.95, 1.45, m(0, -0.26, 4.62), t))
    p.add("plastic", (150, 148, 138), box((2.6, 0.9, 0.14), (0, -0.9, 3.13), r=0.03))
    p.add("plastic", (60, 62, 62), *[box((0.17, 0.15, 0.06), (-1.15 + i * 0.21, -1.2 + j * 0.2, 3.23), r=0.01) for i in range(12) for j in range(4)])
    p.add("card", (220, 216, 200), box((0.9, 1.2, 0.05), (-2.6, -0.8, 3.1), rot(z=14), r=0), box((0.9, 1.2, 0.05), (2.6, -0.9, 3.1), rot(z=-20), r=0))
    p.add("glaze", CREAM, lathe([(0, 3.06), (0.2, 3.06), (0.22, 3.48), (0.18, 3.48), (0.16, 3.14), (0, 3.14)], 14, (1.9, -0.7, 0)))


# --- Range ----------------------------------------------------------------------


@prop("target_man", "exact")
def target_man(p):  # paper on a wooden frame, its front to -Y
    for x in (-1.15, 1.15):
        p.add("planks", WOOD, box((0.18, 0.14, 6.4), (x, 0.06, 3.3), r=0.01), beam((x, -1.1, 0.1), (x, 1.1, 0.1), 0.2, 0.2))
    p.add("planks", WOOD, box((2.6, 0.14, 0.18), (0, 0.06, 6.3), r=0.01), box((2.6, 0.14, 0.18), (0, 0.06, 1.9), r=0.01))
    p.add("card", (190, 164, 126), box((2.5, 0.05, 4.3), (0, -0.03, 4.1), r=0))
    p.add("panels", NONE, panel("target", 2.3, 3.9, (0, -0.07, 4.1)))


@prop("range_bench", "exact")
def range_bench(p):  # the shooter stands at -Y; 6 along X
    p.add("planks", (132, 104, 74), box((6, 2.0, 0.24), (0, 0, 3.7), r=0.03))
    for x in (-2.7, 2.7):
        p.add("steel", DARK, box((0.2, 0.2, 3.6), (x, -0.8, 1.8)), box((0.2, 0.2, 3.6), (x, 0.8, 1.8)), box((0.2, 1.7, 0.2), (x, 0, 0.3)))
    p.add("rubber", (40, 42, 42), box((5.2, 1.7, 0.05), (0, 0, 3.84), r=0))
    p.add("plastic", (190, 52, 40), box((0.24, 0.34, 0.5), (2.2, 0.3, 4.1), r=0.08), box((0.24, 0.34, 0.5), (1.3, 0.3, 4.1), r=0.08), tube(curve([(2.2, 0.3, 4.3), (2.1, 0.3, 4.75), (1.75, 0.3, 4.88), (1.4, 0.3, 4.75), (1.3, 0.3, 4.3)], 5), 0.05, 6))
    p.add("card", (196, 170, 120), box((0.7, 0.5, 0.34), (-2.0, 0.4, 4.03), rot(z=10), r=0.01), box((0.7, 0.5, 0.34), (-1.2, 0.5, 4.03), rot(z=-6), r=0.01))


@prop("bullet_trap")
def bullet_trap(p):  # sandbags and timber across the end, 16 along X, front to -Y
    r = rng(77)
    for row in range(7):
        n = 8 - row % 2
        for i in range(n):
            x = (i - (n - 1) / 2) * 2.0
            p.add("cloth", (150 + int(r.integers(-10, 10)), 136, 100), box((2.05, 1.7, 0.95), (x, 0.16 * row + r.normal(0, 0.05), 0.46 + row * 0.84), rot(z=r.normal(0, 3), y=r.normal(0, 2)), r=0.34))
    for x in (-7.6, 0, 7.6):
        p.add("planks", (112, 88, 62), box((0.7, 0.7, 11.6), (x, 1.9, 5.8), r=0.04))
    for i in range(6):
        p.add("planks", (124, 100, 72), box((16, 0.4, 0.86), (0, 1.5, 6.9 + i * 0.9), r=0.03))


# --- Signs and pictures on the walls ----------------------------------------------


def enamel(name, picture):
    @prop(name, "none")
    def made(p):  # on a wall at +Y, origin at its middle
        p.add("paint", (34, 52, 62), box((5.9, 0.08, 1.44), (0, -0.03, 0), r=0.02))
        p.add("panels", NONE, panel(picture, 5.8, 5.8 * 118 / 500, (0, -0.075, 0)))
        for x in (-2.8, 2.8):
            p.add("steel", CHROME, rod((x, -0.07, 0.58), (x, -0.1, 0.58), 0.05, 8))


for each in ("stash", "workbench", "generator", "medical", "water", "server", "range", "way_out"):
    enamel(f"sign_{each}", each)


@prop("wall_map", "none")
def wall_map(p):  # the town, on a board
    p.add("planks", (112, 86, 60), box((6.6, 0.1, 6.6), (0, -0.05, 0), r=0.02))
    p.add("panels", NONE, panel("map", 6.2, 6.2, (0, -0.105, 0)))
    for x, z in ((-2.9, 2.9), (2.9, 2.9), (-2.9, -2.9), (2.9, -2.9)):
        p.add("plastic", RED, rod((x, -0.1, z), (x, -0.18, z), 0.08, 8, r=0.02))


for each, name in (("lamp_low", "shelter"), ("boil", "boil"), ("hands", "hands")):
    @prop(f"poster_{name}", "none")
    def made(p, each=each):
        p.add("panels", NONE, panel(each, 2.2, 3.08, (0, -0.02, 0)))
        p.add("card", CREAM, box((2.2, 0.01, 3.08), (0, -0.01, 0), r=0))
