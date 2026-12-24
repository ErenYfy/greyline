"""Props for the fields and forests, the edge of the map and the weir, in the same terms as props.py."""
import math

import numpy as np

from kit import beam, box, curve, lathe, loft, rod, rot, tube
from props import BLACK, CHROME, DARK, GREY, NONE, RED, WHITE, YELLOW, frond, prop, rng
from props_rail import IRON, big_wheel, sign


# --- Fields ----------------------------------------------------------------------
# Hedges and walls are short pieces, so a long run follows the ground.


@prop("hedge", "none")
def hedge(p):  # 12 along X; you can walk through but not see through
    r = rng(201)
    for i in range(9):
        x = -5.4 + i * 1.35
        p.add("bark", (150, 140, 126), rod((x, r.uniform(-0.6, 0.6), -1), (x + r.uniform(-0.8, 0.8), r.uniform(-0.8, 0.8), r.uniform(3, 4.6)), 0.16, 6, end=0.05))
    centre = np.array((0, 0, 1.0))
    for i in range(34):
        x = -6 + 12 * (i + r.uniform(0.1, 0.9)) / 34
        z = r.uniform(-0.4, 2.6)
        a = r.uniform(0, 2 * math.pi)
        out = np.array((math.cos(a), math.sin(a), 0))
        s = r.uniform(3.4, 4.6)
        p.add("leaf_shrub", NONE, frond(s, s, (x, r.uniform(-1.0, 1.0), z), np.array((-out[1], out[0], 0.4)), out * r.uniform(0.2, 0.7) + (0, 0, 1), -0.3, centre + (x, 0, 0)))


def stones(p, seed, top):
    """A dry stone wall, 8 along X; top(x) is how high it still stands there."""
    r = rng(seed)
    z, row = -0.8, 0
    while z < 3.4:
        high = r.uniform(0.5, 0.72)
        thick = 1.05 - 0.09 * z
        x = -4.1 + (row % 2) * 0.4
        while x < 3.7:
            w = min(r.uniform(0.8, 1.6), 4.15 - x)
            mid = x + w / 2
            if z + high * 0.6 < top(mid):
                tone = int(r.integers(-2, 3)) * 9
                for s in (-1, 1):
                    p.add("concrete", (146 + tone, 142 + tone, 132 + tone), box((w * 0.97, thick, high * 0.97), (mid, s * thick / 2 + r.normal(0, 0.05), z + high / 2), rot(z=r.normal(0, 2.4), y=r.normal(0, 2)), r=0.13))
            x += w
        z += high
        row += 1


@prop("stone_wall", "box")
def stone_wall(p):
    stones(p, 211, lambda x: 3.0)
    r = rng(212)
    for i in range(9):  # copes standing on edge
        p.add("concrete", (150, 146, 136), box((0.7, 1.7, 0.8), (-3.7 + i * 0.93, 0, 3.2), rot(y=r.normal(8, 5)), r=0.12))


@prop("stone_wall_fallen", "exact")
def stone_wall_fallen(p):
    stones(p, 221, lambda x: 0.9 + 0.55 * abs(x - 0.4))
    r = rng(222)
    for _ in range(17):
        x, y = r.normal(0.4, 1.5), r.choice((-1, 1)) * r.uniform(1.2, 2.6)
        p.add("concrete", (146, 142, 132), box((r.uniform(0.6, 1.2), r.uniform(0.6, 1), r.uniform(0.4, 0.6)), (x, y, 0.1), rot(z=r.uniform(0, 180), x=r.normal(0, 12)), r=0.13))


@prop("round_bale", "hull")
def round_bale(p):  # lying, its axis along X
    r = rng(231)
    straw = (206, 176, 104)
    turn = rot(y=90)
    prof = [(0, -2.25), (2.05, -2.25), (2.35, -2.0), (2.4, 0), (2.35, 2.0), (2.05, 2.25), (0, 2.25)]
    p.add("bark", straw, lathe(prof, 26, (0, 0, 2.3), turn))
    for s in (-1, 1):  # the rolled layers show on the ends
        for q in (0.5, 1.0, 1.5, 1.95):
            p.add("bark", (178, 148, 84), tube([(s * 2.26, q * math.cos(a), 2.3 + q * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 21)], 0.05, 4))
    for i in range(7):
        x = -1.8 + i * 0.6
        p.add("plastic", (224, 220, 206), tube([(x, 2.42 * math.cos(a), 2.3 + 2.42 * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 25)], 0.025, 3))
    for _ in range(26):  # loose straw round it
        a, d = r.uniform(0, 2 * math.pi), r.uniform(1.4, 3.2)
        at = np.array((d * math.cos(a), d * math.sin(a), 0.05))
        p.add("bark", straw, beam(at, at + (r.uniform(-0.6, 0.6), r.uniform(-0.6, 0.6), 0.05), 0.05, 0.03, r=0))


@prop("tractor", "exact")
def tractor(p):  # old field tractor, front to -Y, one front tyre flat
    c, rusty = (142, 58, 40), (140, 116, 100)
    for s in (-1, 1):
        big_wheel(p, s * 2.9, 3.4, 2.6, hub=(196, 170, 70))
        p.add("paint", c, loft([[(s * 2.1, 3.4 + q * math.cos(a), 2.6 + q * math.sin(a)) for q, a in [(3.0, t) for t in np.linspace(0.3, 2.9, 11)] + [(2.8, t) for t in np.linspace(2.9, 0.3, 11)]], [(s * 3.6, 3.4 + q * math.cos(a), 2.6 + q * math.sin(a)) for q, a in [(3.0, t) for t in np.linspace(0.3, 2.9, 11)] + [(2.8, t) for t in np.linspace(2.9, 0.3, 11)]]]))
    big_wheel(p, 2.5, -4.9, 1.5, hub=(196, 170, 70))
    big_wheel(p, -2.5, -4.9, 1.36, hub=(196, 170, 70))
    p.add("steel", IRON, rod((-2.4, -4.9, 1.45), (2.4, -4.9, 1.45), 0.22, 10), box((1.6, 9.6, 1.1), (0, -0.8, 2.3), r=0.1), rod((-2.6, 3.4, 2.6), (2.6, 3.4, 2.6), 0.5, 14))
    p.add("paint", c, box((2.0, 5.4, 2.0), (0, -3.4, 3.9), r=0.28))
    p.add("rust", rusty, box((1.7, 0.2, 1.9), (0, -6.15, 3.7), r=0.05), box((2.02, 1.6, 0.05), (0, -2.4, 4.9), r=0))
    for i in range(7):
        p.add("steel", IRON, box((1.6, 0.06, 0.1), (0, -6.28, 3.0 + i * 0.24), r=0))
    for s in (-1, 1):
        p.add("glaze", (214, 214, 200), rod((s * 1.35, -5.7, 4.2), (s * 1.35, -6.05, 4.2), 0.42, 16, r=0.08))
        for i in range(5):
            p.add("steel", IRON, box((0.06, 0.12, 1.1), (s * 1.02, -4.6 + i * 0.4, 3.9), r=0))
    p.add("rust", (110, 92, 80), rod((0.6, -4.2, 4.8), (0.6, -4.2, 7.4), 0.2, 10), rod((0.6, -4.2, 5.4), (0.6, -4.2, 6.6), 0.36, 12, r=0.08))
    p.add("paint", c, box((2.6, 0.3, 1.4), (0, -0.5, 4.5), r=0.08))
    wheel = rot(x=-38)
    p.add("plastic", BLACK, tube([np.array((0, 0.9, 5.3)) + wheel @ (0.85 * math.cos(a), 0.85 * math.sin(a), 0) for a in np.linspace(0, 2 * math.pi, 19)], 0.09, 6), rod((0, -0.3, 4.6), (0, 0.9, 5.3), 0.08, 6))
    p.add("steel", GREY, box((1.7, 1.5, 0.16), (0, 3.0, 4.2), rot(x=6), r=0.05), box((1.7, 0.14, 1.2), (0, 3.8, 4.9), rot(x=-12), r=0.05), beam((0, 2.6, 3.0), (0, 3.0, 4.2), 0.3, 0.3))
    for x in (-1.9, 1.9):  # roll bar with a tin roof
        p.add("paint", DARK, rod((x, 4.4, 3.0), (x, 4.4, 8.6), 0.14, 8), rod((x, -0.4, 3.4), (x, -0.4, 8.6), 0.12, 8))
    p.add("ribbed", (150, 110, 92), box((4.6, 5.8, 0.12), (0, 2.0, 8.7), rot(x=2), r=0))
    p.add("steel", IRON, box((0.6, 1.8, 0.24), (0, 5.9, 1.8), r=0.04), *[beam((s * 0.9, 4.4, 2.2), (s * 1.2, 6.8, 1.3), 0.18, 0.3) for s in (-1, 1)])


# --- The edge of the map -------------------------------------------------------------


@prop("border_fence", "none")
def border_fence(p):  # 14 along X: two leaning posts and slack barbed wire
    r = rng(241)
    for x in (-7, 0):
        lean = r.normal(0, 0.35, 2)
        p.add("concrete", (164, 160, 150), beam((x, 0, -1.2), (x + lean[0], lean[1], 5.0), 0.42, 0.42, r=0.04), beam((x + lean[0], lean[1], 4.9), (x + lean[0], lean[1] - 1.0, 5.9), 0.34, 0.34, r=0.04))
    for i, z in enumerate((1.0, 2.0, 3.0, 4.0, 4.9)):
        for a, b in ((-7, 0), (0, 7)):
            sag = r.uniform(0.05, 0.4) if (i, a) != (1, 0) else 1.0
            path = [(a + (b - a) * t, -0.25, z - sag * 4 * t * (1 - t)) for t in np.linspace(0, 1, 6)]
            p.add("rust", (120, 100, 88), tube(path, 0.035, 3))
            for t in np.linspace(0.08, 0.92, 7):
                x, zz = a + (b - a) * t, z - sag * 4 * t * (1 - t)
                p.add("rust", (120, 100, 88), beam((x - 0.1, -0.35, zz - 0.1), (x + 0.1, -0.15, zz + 0.1), 0.03, 0.03, r=0), beam((x + 0.1, -0.35, zz - 0.1), (x - 0.1, -0.15, zz + 0.1), 0.03, 0.03, r=0))


def warning(id, picture, frame):
    @prop(id, "none")
    def make(p):  # faces -Y, towards the map
        for x in (-1.5, 1.5):
            p.add("steel", GREY, rod((x, 0.16, -1.2), (x, 0.16, 6.4), 0.11, 8))
        p.add("paint", frame, box((4.4, 0.12, 2.9), (0, 0, 5.0), rot(y=1.5), r=0.03))
        p.add("prints", NONE, sign(picture, 4.1, 2.6, (0, -0.075, 5.0), rot(y=1.5)))


warning("sign_mines", "edge_mines", RED)
warning("sign_snipers", "edge_snipers", DARK)


# --- The weir ------------------------------------------------------------------------


@prop("sluice_gate", "exact")
def sluice_gate(p):  # stands across a 14 wide opening; origin at the walkway's height
    green = (74, 100, 88)
    for x in (-6.6, 6.6):
        p.add("paint", green, box((0.7, 0.9, 21), (x, 0, -2.5), r=0.04))
    p.add("paint", green, box((14.2, 1.2, 0.9), (0, 0, 7.6), r=0.05))
    p.add("rust", (132, 110, 96), box((12.6, 0.4, 13), (0, 0, -6.2), r=0.03))
    for z in (-9.4, -6.4, -3.4, -0.4):
        p.add("rust", (116, 96, 84), box((12.6, 0.7, 0.4), (0, -0.2, z), r=0.02))
    for x in (-3.2, 3.2):
        p.add("steel", CHROME, rod((x, 0, 1.2), (x, 0, 9.8), 0.18, 10))
        p.add("paint", green, box((1.2, 1.5, 1.2), (x, 0, 8.6), r=0.08))
    p.add("steel", IRON, rod((-3.2, 0, 8.6), (3.2, 0, 8.6), 0.14, 8), rod((0, 0, 8.6), (0, -1.6, 8.6), 0.14, 8), beam((0, -1.0, 8.6), (0, -1.0, 7.6), 0.3, 0.3))
    ring = [(1.2 * math.cos(a), -1.6, 8.6 + 1.2 * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 21)]
    p.add("paint", RED, tube(ring, 0.1, 6), *[rod((-1.2 * math.cos(a), -1.6, 8.6 - 1.2 * math.sin(a)), (1.2 * math.cos(a), -1.6, 8.6 + 1.2 * math.sin(a)), 0.06, 6) for a in (0, math.pi / 3, 2 * math.pi / 3)])
    p.add("prints", NONE, sign("warn_mark", 0.9, 0.9, (5.2, -0.62, 7.6)))


@prop("weir_board", "box")
def weir_board(p):
    for x in (-2.6, 2.6):
        p.add("steel", GREY, rod((x, 0.2, -0.6), (x, 0.2, 6.6), 0.13, 8))
    p.add("paint", WHITE, box((6.4, 0.16, 2.6), (0, 0, 5.2), r=0.03))
    p.add("prints", NONE, sign("weir", 6.1, 2.35, (0, -0.085, 5.2)))
