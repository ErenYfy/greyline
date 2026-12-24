"""Props for the small places between the areas: graves, a hunting stand, tents,
the siren, luggage left at the roadside. Also the boards, posters, notes and
painted words that tell what happened (pictures: labels_story.py). Same rules as
props.py, which loads this file.
"""
import json
import math

import numpy as np

from kit import Shape, beam, box, card, curve, lathe, loft, rod, rot, tube
from props import BLACK, DARK, GREY, NONE, PICTURES, WHITE, prop, rng

STORY = json.loads((PICTURES / "stories.json").read_text())
TIMBER, OLD, ROPE, EARTH = (166, 146, 118), (128, 116, 100), (196, 178, 136), (112, 92, 72)
CANVAS, STEEL = (98, 106, 78), (138, 142, 142)


def picture(name, w, at, turn=None):
    u0, v0, u1, v1 = STORY[name]
    return card(w, w * (v1 - v0) / (u1 - u0), STORY[name], at, turn)


def tall(name, w):
    u0, v0, u1, v1 = STORY[name]
    return w * (v1 - v0) / (u1 - u0)


# --- Boards on posts, posters and paint --------------------------------------


def on_posts(id, name, w, foot, post=TIMBER, lean=0.0):
    h = tall(name, w)

    @prop(id, "hull")
    def make(p, w=w, h=h):
        t = rot(y=lean)
        for x in (-w * 0.36, w * 0.36):
            p.add("planks", post, beam(t @ np.array((x, 0.22, -0.8)), t @ np.array((x, 0.22, foot + h + 0.25)), 0.36, 0.36))
        at = t @ np.array((0, 0, foot + h / 2))
        p.add("planks", OLD, box((w + 0.3, 0.16, h + 0.3), at, t, r=0.03))
        p.add("stories", NONE, picture(name, w, at + np.array((0, -0.1, 0)), t))


on_posts("board_burial", "burial", 9, 3.2, lean=1.5)
on_posts("board_road", "closed_road", 9.5, 3.4)
on_posts("board_special", "special", 5.4, 4.2)
on_posts("board_sold", "sold", 6, 3.4, lean=-2.5)
on_posts("board_dump", "dump", 5, 2.8, lean=4)
on_posts("board_camp", "reception", 10, 5)
on_posts("board_line", "line", 6.4, 3.4)
on_posts("board_club", "club", 6.6, 4.6)
on_posts("board_plots", "plots", 7, 3.6)
on_posts("board_soil", "soil", 4.4, 1.6, lean=-3)


@prop("board_halt", "hull")
def board_halt(p):  # the station's name, on two steel posts
    for x in (-5.2, 5.2):
        p.add("steel", STEEL, rod((x, 0, -0.8), (x, 0, 9), 0.17, 10))
    p.add("paint", WHITE, box((11.6, 0.2, 2.1), (0, -0.2, 7.8), r=0.04))
    p.add("stories", NONE, picture("halt_name", 11.3, (0, -0.32, 7.8)))


def flat(id, name, w):
    """Paper or paint on a wall: its middle is the origin, its back the wall."""

    @prop(id, "none")
    def make(p, w=w):
        p.add("stories", NONE, picture(name, w, (0, -0.03, 0)))


for n, w in (("drill", 2.2), ("clean", 2.6), ("mayor", 2.6), ("curfew", 2.2), ("missing", 2.7)):
    flat(f"poster_{n}", n, w)
for n in ("log", "soup", "tally", "watch", "boat"):
    flat(f"note_{n}", n, 1.15)
for n, w in (("count", 9), ("time", 7.5), ("who", 12), ("boat", 13), ("train", 11), ("here", 10.5), ("siren", 9.5)):
    flat(f"paint_{n}", f"g_{n}", w)


# --- Graves and the siren ----------------------------------------------------


def grave(id, seed, cross):
    @prop(id, "none")
    def make(p):
        r = rng(seed)
        rings = []
        for y in np.linspace(-3.4, 3.2, 9):
            k = math.sqrt(max(0.05, 1 - (abs(y) / 3.6) ** 4))
            rings.append([((1.35 * math.cos(a) + r.normal(0, 0.06)) * k, y, max(-0.15, 0.8 * k * math.sin(a) + r.normal(0, 0.05))) for a in np.linspace(-0.2, math.pi + 0.2, 10)])
        p.add("soil", EARTH, loft(rings, angle=70))
        lean = rot(y=r.normal(0, 5), x=r.normal(0, 3))
        if cross:
            top = np.array((0, 3.75, 0))
            p.add("planks", TIMBER, beam(top + lean @ np.array((0, 0, -0.5)), top + lean @ np.array((0, 0, 3.5)), 0.34, 0.2), beam(top + lean @ np.array((-0.95, -0.12, 2.6)), top + lean @ np.array((0.95, -0.12, 2.5)), 0.32, 0.14))
        else:  # no name, only a number on a stake
            p.add("planks", TIMBER, beam((0, 3.75, -0.5), (0.12, 3.75, 2.0), 0.24, 0.2))
            p.add("paint", WHITE, box((0.9, 0.08, 0.6), (0.1, 3.6, 1.7), rot(y=6), r=0.02))


grave("grave_a", 1, True)
grave("grave_b", 2, True)
grave("grave_c", 3, False)


@prop("grave_open", "none")
def grave_open(p):  # the next one, dug and left; the hole itself is dark earth
    p.add("rubber", (30, 25, 20), box((2.8, 6.8, 0.06), (0, 0, 0.05), r=0))
    r = rng(8)
    rings = [[(2.7 + (1.3 * math.cos(a) + r.normal(0, 0.1)) * k, y, max(-0.1, 1.7 * k * math.sin(a) + r.normal(0, 0.08))) for a in np.linspace(-0.1, math.pi + 0.1, 10)] for y, k in ((-3.6, 0.2), (-2.6, 0.8), (-1, 1), (0.8, 0.9), (2.4, 0.75), (3.4, 0.2))]
    p.add("soil", EARTH, loft(rings, angle=70))
    p.add("planks", TIMBER, rod((2.2, 0.6, 1.2), (3.4, 0.2, 5.0), 0.09, 8))
    p.add("steel", (120, 116, 110), box((0.75, 0.08, 1.1), (2.07, 0.64, 0.85), rot(y=17), r=0.03))


@prop("hand_cart", "exact")
def hand_cart(p):  # two wheels, long shafts
    p.add("planks", OLD, box((3.4, 6.4, 0.22), (0, 0, 2.3)), *[box((0.16, 6.4, 1.1), (s * 1.7, 0, 2.9)) for s in (-1, 1)], box((3.4, 0.16, 1.1), (0, 3.2, 2.9)))
    for s in (-1, 1):
        p.add("planks", TIMBER, beam((s * 1.3, -3, 2.2), (s * 1.1, -7.4, 0.25), 0.26, 0.26))
        t = rot(y=90)
        p.add("planks", OLD, lathe([(1.75, -0.14), (2.0, -0.14), (2.0, 0.14), (1.75, 0.14), (1.75, -0.14)], 22, (s * 2.1, 0.5, 2.0), t))
        p.add("planks", OLD, *[beam((s * 2.1, 0.5, 2.0), (s * 2.1, 0.5 + 1.8 * math.cos(a), 2.0 + 1.8 * math.sin(a)), 0.16, 0.12) for a in np.arange(8) * math.pi / 4])
    p.add("rust", (120, 100, 86), rod((-2.3, 0.5, 2.0), (2.3, 0.5, 2.0), 0.14, 10))
    p.add("cloth", (120, 118, 104), box((3.0, 5.4, 0.5), (0, 0.2, 2.65), rot(z=3), r=0.2))


@prop("siren_mast", "hull")
def siren_mast(p):  # a lattice mast with eight horns; its wire hangs loose
    for i in range(4):
        a, b = math.pi / 4 + i * math.pi / 2, math.pi / 4 + (i + 1) * math.pi / 2
        f = lambda t, z: np.array((math.cos(t) * (1.5 - z * 0.022), math.sin(t) * (1.5 - z * 0.022), z))
        p.add("steel", STEEL, beam(f(a, -0.4), f(a, 40), 0.24, 0.24))
        for k in range(10):
            p.add("steel", STEEL, beam(f(a, k * 4), f(b, k * 4 + 4), 0.13, 0.13), beam(f(a, k * 4 + 4), f(b, k * 4 + 4), 0.13, 0.13))
    p.add("concrete", GREY, box((4, 4, 0.8), (0, 0, 0.1), r=0.1))
    for level, turn in ((38.6, 0), (41.6, 45)):
        for i in range(4):
            t = rot(z=turn + i * 90) @ rot(x=90)
            p.add("paint", (216, 198, 92), lathe([(0.3, 0), (0.34, 0.8), (0.62, 1.7), (1.3, 2.5), (1.36, 2.5), (0.7, 1.6), (0.42, 0.7), (0.4, 0)], 18, (0, 0, level), t))
    p.add("steel", DARK, rod((0, 0, 37), (0, 0, 43), 0.34, 12))
    p.add("paint", (196, 190, 168), box((2.2, 1.1, 3), (0, -1.75, 4.6), r=0.06))  # its box stands open
    p.add("paint", (196, 190, 168), box((0.1, 2.1, 2.9), (1.2, -3.2, 4.6), rot(z=14), r=0.03))
    p.add("rubber", BLACK, tube(curve([(0.9, -1, 6.1), (1.2, -0.9, 14), (0.8, -0.5, 24), (0.3, 0, 37)]), 0.09, 6), tube(curve([(0.7, -1.8, 5.6), (0.9, -2.6, 5.0), (0.8, -2.7, 3.8)]), 0.1, 6))
    p.add("steel", (196, 120, 70), rod((0.8, -2.7, 3.8), (0.8, -2.72, 3.5), 0.05, 6))
    p.add("stories", NONE, picture("siren", 2.9, (0, -1.35, 8.2)))
    p.add("planks", OLD, box((3.1, 0.12, 1.85), (0, -1.25, 8.2)))


# --- Camps and stands --------------------------------------------------------


@prop("hunting_stand", "exact")
def hunting_stand(p):  # a box on legs, twelve up, with a ladder at the back
    for x in (-3, 3):
        for y in (-2.6, 2.6):
            p.add("bark", (120, 104, 84), rod((x * 1.25, y * 1.25, -0.6), (x, y, 12), 0.34, 9))
    for s in (-1, 1):
        p.add("bark", (120, 104, 84), rod((s * 3.6, -3.0, 2.6), (s * 3.05, 2.6, 10.6), 0.2, 8), rod((-3.6, s * 3.05, 2.6), (3.05, s * 2.6, 10.6), 0.2, 8))
    p.add("planks", TIMBER, box((7, 6.2, 0.4), (0, 0, 12.0)))
    for x, y, w, d in ((0, -3, 7, 0.24), (-3.4, 0, 0.24, 6.2), (3.4, 0, 0.24, 6.2)):
        p.add("planks", OLD, box((w, d, 3.2), (x, y, 13.7)))
    p.add("planks", OLD, box((2.2, 0.24, 3.2), (-2.4, 3, 13.7)), box((2.2, 0.24, 3.2), (2.4, 3, 13.7)))
    for x in (-3.35, 3.35):
        for y in (-2.95, 2.95):
            p.add("planks", TIMBER, beam((x, y, 12), (x, y, 19.4 + y * 0.25), 0.3, 0.3))
    p.add("roofing", (104, 100, 94), box((8.6, 8, 0.24), (0, 0, 19.6), rot(x=14)))
    for x in (-0.95, 0.95):
        p.add("planks", TIMBER, beam((x, 5.4, -0.4), (x, 3.2, 14.4), 0.3, 0.3))
    for k in range(11):
        z = 1 + k * 1.15
        p.add("planks", TIMBER, rod((-1.1, 5.2 - z * 0.149, z), (1.1, 5.2 - z * 0.149, z), 0.13, 8))
    p.add("planks", OLD, box((5, 1.1, 0.25), (0, 1.4, 13.7)))


def card_triangle(corners, y):
    (a, b), (c, d), (e, f) = corners
    front = [(a, y, b), (c, y, d), (e, y, f)]
    rear = [(x, q + 0.07, z) for x, q, z in front]
    return Shape(np.array(front + rear), [(0, 1, 2), (5, 4, 3), (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0)])


@prop("tent_ridge", "exact")
def tent_ridge(p):  # two people, one end tied open
    h, w, l = 4.6, 3.5, 4.4
    for s in (-1, 1):
        rows = [[(s * w * t + s * 0.18 * math.sin(math.pi * t), y, h * (1 - t) - 0.22 * math.sin(math.pi * (y + l) / (2 * l)) * (1 - t * 0.5)) for t in np.linspace(0, 1, 5)] for y in np.linspace(-l, l, 7)]
        thick = [row + [(x - s * 0.08, y, z - 0.08) for x, y, z in reversed(row)] for row in rows]
        p.add("cloth", CANVAS, loft(thick, angle=60))
    back = [(-w, 0), (w, 0), (0, h - 0.1)]
    p.add("cloth", (86, 94, 70), card_triangle(back, l - 0.05))
    for y in (-l, l):
        p.add("planks", TIMBER, rod((0, y, 0), (0, y, h + 0.3), 0.1, 8))
        p.add("cloth", ROPE, rod((0, y, h + 0.2), (0, y * 1.75, 0), 0.035, 5))
    for y in (-l, 0, l):
        for s in (-1, 1):
            p.add("steel", GREY, rod((s * (w + 0.2), y, 0.4), (s * (w + 0.4), y, -0.2), 0.05, 6))
    p.add("cloth", (96, 84, 62), box((5.6, 7.8, 0.08), (0, 0.2, 0.06), r=0))
    p.add("cloth", (70, 84, 104), box((2, 6, 0.5), (-1.3, 0.6, 0.3), r=0.22))


@prop("tarp_shelter", "exact")
def tarp_shelter(p):  # a sheet between four poles, sagging in the middle
    spots = {(-1, -1): 6.6, (1, -1): 6.4, (-1, 1): 4.6, (1, 1): 4.9}
    for (x, y), z in spots.items():
        p.add("bark", (120, 104, 84), rod((x * 5, y * 3.6, -0.4), (x * 4.9, y * 3.5, z + 0.3), 0.16, 8))
        p.add("cloth", ROPE, rod((x * 4.9, y * 3.5, z), (x * 6.8, y * 5, 0), 0.035, 5))
    rows = []
    for u in np.linspace(-1, 1, 9):
        top = []
        for v in np.linspace(-1, 1, 7):
            z = sum(spots[a, b] * (1 + a * u) * (1 + b * v) / 4 for a, b in spots)
            top.append((u * 4.9, v * 3.5, z - 0.75 * (1 - u * u) * (1 - v * v * 0.6)))
        rows.append(top + [(x, y, z - 0.06) for x, y, z in reversed(top)])
    p.add("cloth", (74, 100, 116), loft(rows, angle=70))


@prop("campfire", "none")
def campfire(p):  # cold ash in a ring of stones, a pot on a stick
    r = rng(4)
    for i in range(10):
        a = i * math.pi / 5 + r.uniform(-0.1, 0.1)
        s = r.uniform(0.4, 0.62)
        p.add("concrete", (128, 126, 120), lathe([(0, -0.2), (s, 0), (s * 0.9, s * 0.7), (0, s)], 7, (1.7 * math.cos(a), 1.7 * math.sin(a), 0), rot(z=i * 40), angle=50))
    p.add("rubber", (52, 50, 48), lathe([(0, 0.14), (1.4, 0.05), (1.5, 0)], 14))
    for a in (0.3, 1.4, 2.5):
        p.add("bark", (56, 48, 42), rod((-1.1 * math.cos(a), -1.1 * math.sin(a), 0.2), (1.2 * math.cos(a), 1.2 * math.sin(a), 0.4), 0.17, 7))
    for s in (-1, 1):
        p.add("bark", (110, 94, 76), rod((s * 2.3, 0, -0.3), (s * 2.3, 0, 2.9), 0.1, 7))
    p.add("bark", (110, 94, 76), rod((-2.6, 0, 2.85), (2.6, 0, 2.85), 0.09, 7))
    p.add("steel", (74, 72, 70), lathe([(0, 0), (0.6, 0.05), (0.68, 0.9), (0.62, 0.9), (0.55, 0.12), (0, 0.1)], 16, (0.2, 0, 1.3)), tube(curve([(-0.45, 0, 2.2), (0.2, 0, 2.8), (0.85, 0, 2.2)]), 0.04, 6))


@prop("log_seat", "hull")
def log_seat(p):
    p.add("bark", (128, 112, 94), rod((-3.1, 0, 0.62), (3.1, 0.2, 0.7), 0.72, 14))
    p.add("planks", (206, 178, 136), rod((-3.14, 0, 0.62), (-3.1, 0, 0.62), 0.64, 14), rod((3.1, 0.2, 0.7), (3.14, 0.2, 0.7), 0.64, 14))


def case(p, at, size, tone, turn):
    w, d, h = size
    t = rot(z=turn)
    f = lambda v: np.asarray(at, float) + t @ np.array(v, float)
    p.add("plastic", tone, box((w, d, h), f((0, 0, h / 2)), t, r=0.12))
    p.add("steel", (170, 164, 150), *[box((0.22, 0.06, 0.16), f((x, -d / 2 - 0.02, h * 0.72)), t, r=0) for x in (-w * 0.28, w * 0.28)])
    p.add("plastic", (60, 46, 36), tube(np.array([f((-0.35, 0, h)), f((-0.3, 0, h + 0.2)), f((0.3, 0, h + 0.2)), f((0.35, 0, h))]), 0.06, 6), *[box((0.18, d + 0.05, h + 0.04), f((x, 0, h / 2)), t, r=0.03) for x in (-w * 0.28, w * 0.28)])


@prop("luggage", "none")
def luggage(p):  # what people put down when they had to walk
    case(p, (-1.6, 0.2, 0), (2.5, 0.8, 1.8), (124, 78, 50), 12)
    case(p, (0.7, 0.9, 0), (2.1, 0.7, 1.5), (72, 84, 96), -24)
    case(p, (0.2, -1.4, 0), (2.3, 1.5, 0.62), (150, 122, 80), 40)
    p.add("cloth", (150, 70, 66), box((1.3, 1.0, 0.14), (0.4, -1.3, 0.7), rot(z=20, x=4), r=0.05))
    p.add("cloth", (178, 170, 150), box((1.2, 0.7, 0.1), (2.1, -0.7, 0.06), rot(z=-30), r=0.04))
    p.add("cloth", (196, 164, 116), lathe([(0, 0), (0.36, 0.08), (0.42, 0.4), (0.3, 0.72), (0, 0.8)], 12, (2.2, 0.8, 0)), lathe([(0, 0), (0.3, 0.1), (0.3, 0.42), (0, 0.55)], 12, (2.2, 0.78, 0.72)))  # a bear


@prop("pram", "hull")
def pram(p):
    for x in (-0.85, 0.85):
        for y in (-1.1, 1.1):
            p.add("rubber", BLACK, lathe([(0.52, -0.06), (0.64, -0.06), (0.64, 0.06), (0.52, 0.06), (0.52, -0.06)], 16, (x, y, 0.62), rot(y=90)))
            p.add("steel", STEEL, *[rod((x, y, 0.62), (x, y + 0.55 * math.cos(a), 0.62 + 0.55 * math.sin(a)), 0.025, 5) for a in np.arange(6) * math.pi / 3])
    p.add("steel", STEEL, rod((-0.7, -1.1, 0.7), (-0.7, 1.1, 2.0), 0.05, 6), rod((0.7, -1.1, 0.7), (0.7, 1.1, 2.0), 0.05, 6), rod((-0.7, 1.1, 0.7), (-0.7, -1.1, 2.0), 0.05, 6), rod((0.7, 1.1, 0.7), (0.7, -1.1, 2.0), 0.05, 6), tube(np.array([(-0.7, 1.5, 2.6), (-0.7, 2.5, 3.6), (0.7, 2.5, 3.6), (0.7, 1.5, 2.6)]), 0.06, 6))
    p.add("cloth", (44, 58, 88), loft([[(x * k, y, z) for x, z in ((-0.85, 3.1), (-0.8, 2.2), (-0.5, 1.8), (0.5, 1.8), (0.8, 2.2), (0.85, 3.1), (0.75, 3.1), (0.45, 2.1), (-0.45, 2.1), (-0.75, 3.1))] for y, k in ((-1.6, 0.8), (-1.3, 1), (1.3, 1), (1.6, 0.8))], angle=50))
    p.add("cloth", (36, 48, 76), loft([[(0.9 * math.cos(a), -0.4 - 1.25 * math.cos(b), 3.0 + 1.15 * math.sin(a) * math.sin(b + 0.35)) for a in np.linspace(0, math.pi, 9)] + [(0.82 * math.cos(a), -0.4 - 1.17 * math.cos(b), 2.95 + 1.07 * math.sin(a) * math.sin(b + 0.35)) for a in np.linspace(math.pi, 0, 9)] for b in np.linspace(0, 1.35, 5)], angle=60))


@prop("wreath", "none")
def wreath(p):  # somebody brought flowers anyway, and candles
    r = rng(6)
    for i in range(26):
        a = i * 0.483
        q = 0.75 + r.uniform(-0.14, 0.14)
        p.add("cloth", (56, 78, 48) if i % 3 else ((176, 60, 56), (222, 214, 190))[i % 2], lathe([(0, 0), (0.2, 0.08), (0.12, 0.22), (0, 0.26)], 6, (q * math.cos(a), q * math.sin(a), 0.05), rot(x=r.uniform(-30, 30), z=i * 50)))
    for x, y, h in ((1.3, -0.7, 0.55), (1.6, -0.3, 0.35), (-1.4, -0.6, 0.45)):
        p.add("paint", (176, 44, 38), rod((x, y, 0), (x, y, h), 0.17, 10))


# --- Fields, gardens, dumps --------------------------------------------------


def field_fence(id, broken):
    @prop(id, "none")
    def make(p):
        r = rng(9 + broken)
        for i, x in enumerate((-9, -3, 3, 9)):
            down = broken and i in (1, 2)
            t = rot(y=(58 if i == 1 else -66)) if down else rot(y=r.normal(0, 3), x=r.normal(0, 3))
            p.add("bark", (132, 118, 98), rod(np.array((x, 0, -0.5)), np.array((x, 0, 0)) + t @ np.array((0, 0, 4.2)), 0.2, 8))
        for z in (1.5, 2.6, 3.7):
            if broken:
                p.add("steel", GREY, tube(curve([(-9, -0.2, z), (-6.5, -0.4, z * 0.7), (-4, -0.9, 0.1), (-3.2, -1.8, 0.06)]), 0.035, 5), tube(curve([(9, -0.2, z), (6.6, -0.3, z * 0.7), (4.6, 0.7, 0.1), (3.6, 1.4 + z * 0.3, 0.06)]), 0.035, 5))
            else:
                p.add("steel", GREY, tube(np.array([(x, -0.2, z - 0.12 * math.cos(x * 0.52) ** 2) for x in np.linspace(-9, 9, 13)]), 0.035, 5))


field_fence("field_fence", False)
field_fence("field_fence_down", True)


@prop("garden_bed", "none")
def garden_bed(p):  # beans on sticks, cabbages gone to seed
    r = rng(12)
    p.add("planks", OLD, *[box((9, 0.25, 0.8), (0, s * 2.4, 0.35)) for s in (-1, 1)], *[box((0.25, 5, 0.8), (s * 4.5, 0, 0.35)) for s in (-1, 1)])
    p.add("soil", (92, 74, 58), box((8.8, 4.6, 0.6), (0, 0, 0.3), r=0.08))
    for x in np.arange(-3.6, 0.1, 1.2):
        a, b = np.array((x, -0.2, 0.4)), np.array((x, 1.9, 0.4))
        top = np.array((x, 0.85, 5.2))
        p.add("bark", (150, 134, 104), rod(a, top, 0.06, 6), rod(b, top, 0.06, 6))
        for k in range(8):
            q = a + (top - a) * r.uniform(0.1, 0.95) if k % 2 else b + (top - b) * r.uniform(0.1, 0.95)
            p.add("cloth", (112, 116, 58) if k % 3 else (150, 128, 66), box((0.55, 0.04, 0.45), q, rot(x=r.uniform(-60, 60), z=r.uniform(0, 360)), r=0))
    p.add("bark", (150, 134, 104), rod((-4, 0.85, 5.1), (0.4, 0.85, 5.1), 0.06, 6))
    for x in (1.3, 2.6, 3.7):
        for y in (-1.4, 0.1, 1.5):
            s = r.uniform(0.4, 0.62)
            p.add("cloth", (108, 134, 92), lathe([(0, 0), (s, 0.1), (s * 1.15, s * 0.7), (s * 0.6, s * 1.25), (0, s * 1.35)], 9, (x + r.normal(0, 0.1), y, 0.55), rot(z=r.uniform(0, 90)), angle=30))


@prop("scarecrow", "none")
def scarecrow(p):
    p.add("planks", TIMBER, rod((0, 0, -0.5), (0, 0, 6), 0.14, 8), rod((-2.4, 0, 4.5), (2.4, 0, 4.6), 0.12, 8))
    p.add("cloth", (92, 86, 74), loft([[(q * math.cos(a), 0.5 * q * math.sin(a) + 0.03 * math.cos(3 * a), z) for a in np.linspace(0, 2 * math.pi, 14, endpoint=False)] for z, q in ((1.9, 1.25), (2.6, 1.05), (3.8, 0.9), (4.7, 0.95), (5.0, 0.4))], angle=60))
    for s in (-1, 1):
        p.add("cloth", (92, 86, 74), loft([[(s * x, 0.36 * k * math.cos(a), z + 0.42 * k * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 10, endpoint=False)] for x, z, k in ((0.6, 4.4, 1.1), (1.5, 4.4, 0.95), (2.3, 4.3, 1.15))], angle=60))
    p.add("cloth", (196, 176, 130), lathe([(0, 0), (0.4, 0.12), (0.55, 0.6), (0.4, 1.1), (0, 1.25)], 14, (0, 0, 5.1)))
    p.add("cloth", (60, 56, 50), lathe([(1.0, 0), (0.98, 0.06), (0.5, 0.1), (0.46, 0.7), (0, 0.78)], 16, (0, 0, 6.05), rot(x=6)))


@prop("beehive", "box")
def beehive(p):
    for s in (-0.9, 0.9):
        p.add("concrete", GREY, box((0.6, 2.2, 0.6), (s, 0, 0.3)))
    p.add("paint", (214, 206, 176), box((2.6, 2.4, 1.3), (0, 0, 1.3)), box((2.5, 2.3, 1.2), (0, 0, 2.56)))
    p.add("rubber", BLACK, box((1.4, 0.06, 0.16), (0, -1.2, 0.85), r=0))
    p.add("steel", (160, 164, 160), box((2.9, 2.7, 0.2), (0, 0, 3.26)))
    p.add("concrete", (128, 126, 120), box((0.9, 0.6, 0.35), (0.3, 0, 3.5), rot(z=20), r=0.1))


@prop("drum_heap", "hull")
def drum_heap(p):  # the works' drums, tipped off a lorry
    prof = [(0, 0), (1, 0), (0.98, 1.1), (1.04, 1.16), (0.98, 1.22), (0.98, 2.2), (1.04, 2.26), (0.98, 2.32), (1, 3.4), (0.9, 3.4), (0.88, 3.3), (0, 3.3)]
    r = rng(3)
    spots = [((-2.6, 0.3, 1), (90, 0, 10)), ((-0.4, -0.2, 1), (90, 0, -8)), ((1.8, 0.4, 1), (90, 0, 4)), ((4.0, 0.2, 1), (90, 0, 24)), ((-1.5, 0.2, 2.75), (90, 0, 3)), ((0.7, 0.1, 2.75), (90, 0, -14)), ((-5.2, -1.8, 0), (0, 0, 0)), ((3.0, -4.0, 0.98), (90, 0, 70)), ((-3.4, -4.2, -0.4), (14, 10, 0))]
    for i, (at, (x, y, z)) in enumerate(spots):
        t = rot(z=z) @ rot(x=x) @ rot(y=y)
        mid = np.asarray(at, float) - (t @ np.array((0, 0, 1.7)) if x == 90 else 0)
        p.add("rust" if i % 3 == 1 else "paint", ((60, 104, 88), (132, 108, 92), (188, 158, 60))[i % 3], lathe(prof, 18, mid, t))
    p.add("rubber", (52, 56, 34), lathe([(0, 0.05), (2.8, 0.04), (3.4, 0)], 16, (0.6, -3.4, 0), rot(z=20)))


@prop("field_toilet", "box")
def field_toilet(p):  # a hut with a heart in the door
    p.add("planks", TIMBER, box((3.6, 0.2, 7.4), (0, 1.7, 3.7)), *[box((0.2, 3.4, 7.4), (s * 1.7, 0, 3.7)) for s in (-1, 1)], box((3.2, 0.2, 6.9), (0, -1.75, 3.6)))
    p.add("roofing", (104, 100, 94), box((4.4, 4.6, 0.2), (0, 0, 7.7), rot(x=8)))
    p.add("rubber", BLACK, *[lathe([(0, 0), (0.2, 0), (0.2, 0.02), (0, 0.02)], 12, (s * 0.13, -1.87, 5.8), rot(x=90)) for s in (-1, 1)], box((0.28, 0.02, 0.28), (0, -1.87, 5.66), rot(y=45), r=0))
    p.add("steel", GREY, box((0.7, 0.1, 0.2), (1.2, -1.9, 3.6)))


@prop("stretcher", "none")
def stretcher(p):
    p.add("planks", TIMBER, *[rod((s * 1.0, -3.9, 0.6), (s * 1.0, 3.9, 0.6), 0.1, 8) for s in (-1, 1)])
    p.add("cloth", (120, 122, 96), box((2.0, 5.8, 0.1), (0, 0, 0.52), r=0.03))
    p.add("cloth", (176, 170, 156), loft([[(q * math.cos(a), y, 0.55 + 0.42 * q * max(0, math.sin(a)) + 0.02 * math.sin(5 * y)) for a in np.linspace(0, 2 * math.pi, 12, endpoint=False)] for y, q in ((-2.6, 0.5), (-2.2, 0.9), (-0.5, 0.95), (1.2, 0.8), (2.4, 0.3))], angle=70))
    p.add("steel", GREY, *[box((0.14, 0.2, 0.5), (sx * 1.0, sy * 2.4, 0.25)) for sx in (-1, 1) for sy in (-1, 1)])


@prop("fish_rack", "none")
def fish_rack(p):  # what was hung up to dry is still there
    for x in (-3, 3):
        p.add("bark", (132, 118, 98), rod((x, -0.9, -0.3), (x, 0.1, 5.2), 0.13, 7), rod((x, 0.9, -0.3), (x, -0.1, 5.2), 0.13, 7))
    for z in (3.6, 5.0):
        p.add("bark", (132, 118, 98), rod((-3.4, 0, z), (3.4, 0, z), 0.1, 7))
        for x in np.arange(-2.6, 2.7, 0.65):
            p.add("plastic", (142, 128, 104), loft([[(x + 0.07 * math.cos(a) * k, 0.2 * k * math.sin(a), z - d) for a in np.linspace(0, 2 * math.pi, 8, endpoint=False)] for d, k in ((0.05, 0.3), (0.3, 1), (0.8, 0.9), (1.1, 0.25), (1.3, 0.9))], angle=60))


@prop("signal_lamp", "none")
def signal_lamp(p):  # a red lantern on a pole, for boats
    p.add("bark", (132, 118, 98), rod((0, 0, -0.5), (0.2, 0, 7), 0.15, 8), rod((0.2, 0, 6.6), (1.3, 0, 6.9), 0.09, 7))
    p.add("steel", DARK, rod((1.3, 0, 5.4), (1.3, 0, 5.55), 0.36, 12), lathe([(0.4, 0), (0.12, 0.4), (0, 0.42)], 12, (1.3, 0, 6.25)))
    p.add("glass", (220, 60, 44), rod((1.3, 0, 5.55), (1.3, 0, 6.25), 0.28, 12), glow=True)
