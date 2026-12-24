"""Props for the chemical works, in the same terms as props.py."""
import math

import numpy as np

from kit import beam, box, card, curve, lathe, loft, rod, rot, slab, tube
from props import (BLACK, BLUE, CHROME, CREAM, DARK, GREEN, GREY, NONE, ORANGE, RED, WHITE, YELLOW, prop, rng)
from props_rail import IRON, OLIVE, PRINT, sign

PLANT, PIPE = (118, 134, 126), (150, 156, 152)
STAINLESS, CONCRETE, BAG = (184, 188, 188), (178, 176, 168), (150, 138, 108)


def ring(at, radius, thick, turn=None, n=20, sides=6):
    """A hoop round Z at a point, turned if asked."""
    turn = rot() if turn is None else turn
    return tube([np.array(at, float) + turn @ (radius * math.cos(a), radius * math.sin(a), 0) for a in np.linspace(0, 2 * math.pi, n + 1)], thick, sides)


def flange(p, at, axis, radius, colour=PIPE):
    """Two plates and their bolts, where pipes along `axis` (0, 1, 2) meet."""
    at, d = np.array(at, float), np.zeros(3)
    d[axis] = 1
    p.add("steel", colour, rod(at - d * 0.16, at - d * 0.02, radius * 1.5, 16), rod(at + d * 0.02, at + d * 0.16, radius * 1.5, 16))
    u, v = [np.eye(3)[k] for k in range(3) if k != axis]
    for a in np.linspace(0, 2 * math.pi, 7)[:-1]:
        o = at + 1.28 * radius * (math.cos(a) * u + math.sin(a) * v)
        p.add("steel", IRON, rod(o - d * 0.24, o + d * 0.24, 0.07, 6))


def valve(p, at, colour=RED, size=0.7, lying=False):
    """A gate valve on a pipe: body, stem and hand wheel, standing up or facing -Y."""
    at = np.array(at, float)
    up = np.array((0, -1.0, 0)) if lying else np.array((0, 0, 1.0))
    p.add("paint", (84, 96, 104), rod(at - up * 0.1, at + up * size * 1.1, size * 0.5, 12, r=0.05))
    p.add("steel", CHROME, rod(at + up * size, at + up * size * 2.1, 0.08, 8))
    turn = rot(x=90) if lying else rot()
    hub = at + up * size * 1.9
    p.add("paint", colour, ring(hub, size * 0.8, 0.075, turn, 16))
    for k in range(2):
        d = turn @ np.array((math.cos(k * math.pi / 2), math.sin(k * math.pi / 2), 0)) * size * 0.8
        p.add("paint", colour, rod(hub - d, hub + d, 0.05, 6))


def ladder(p, x, y, z0, z1, side=0.0, colour=YELLOW):
    """A steel ladder 1.6 wide whose rungs run along X; hoops round it reach to `side`."""
    for k in (-0.8, 0.8):
        p.add("paint", colour, box((0.16, 0.24, z1 - z0), (x + k, y, (z0 + z1) / 2), r=0))
    for z in np.arange(z0 + 1, z1, 1.1):
        p.add("steel", GREY, rod((x - 0.8, y, z), (x + 0.8, y, z), 0.07, 6))
    if side:
        hoops = np.arange(z0 + 9, z1 + 0.1, 3.2)
        half = [(x + 1.25 * math.cos(a), y + side * 2.3 * math.sin(a)) for a in np.linspace(0, math.pi, 9)]
        for z in hoops:
            p.add("paint", colour, tube([(a, b, z) for a, b in half], 0.07, 5))
        for a, b in half[1:-1:2]:
            p.add("paint", colour, beam((a, b, hoops[0]), (a, b, hoops[-1]), 0.12, 0.06, r=0))


def round_sign(name, w, h, radius, z, middle=0.0, n=8):
    """A picture bent round a standing tank, `middle` degrees from its front."""
    u0, v0, u1, v1 = PRINT[name]
    out = []
    for i in range(n):
        a = math.radians(middle) + (i + 0.5 - n / 2) * w / n / radius
        at = (radius * math.sin(a), -radius * math.cos(a), z)
        out.append(card(w / n * 1.002, h, (u0 + (u1 - u0) * i / n, v0, u0 + (u1 - u0) * (i + 1) / n, v1), at, rot(z=math.degrees(a))))
    return out


def dome(radius, z, high, down=False, n=6):
    """Profile of a tank end from its rim to its middle."""
    s = -1 if down else 1
    return [(radius * math.cos(a), z + s * high * math.sin(a)) for a in np.linspace(0, math.pi / 2, n + 1)]


@prop("vat", "hull")
def vat(p):  # steel reactor on short legs with a stirrer on top
    body = dome(7.2, 4.6, 2.2, True)[::-1] + dome(7.2, 19.6, 2.4)
    p.add("paint", STAINLESS, lathe(body, 36))
    for z in (4.9, 12.1, 19.3):
        p.add("steel", GREY, lathe([(7.2, z - 0.25), (7.42, z - 0.2), (7.42, z + 0.2), (7.2, z + 0.25)], 36))
    for a in (45, 135, 225, 315):
        t = rot(z=a)
        at = t @ np.array((6.6, 0, 0))
        p.add("paint", PLANT, box((0.9, 0.9, 6.2), (at[0], at[1], 3.2), t, r=0.05), box((1.8, 1.8, 0.2), (at[0], at[1], 0.1), t, r=0.02))
    # Stirrer, manhole and pipes on the lid.
    p.add("paint", PLANT, rod((0, 0, 21.9), (0, 0, 23.0), 1.7, 20, r=0.08), box((1.6, 2.6, 0.7), (0, 0, 23.3), r=0.1))
    p.add("paint", BLUE, rod((0, 0, 23.5), (0, 0, 25.8), 1.0, 18, r=0.15))
    for a in np.linspace(0, 2 * math.pi, 13)[:-1]:
        p.add("paint", BLUE, box((0.1, 0.24, 1.6), (1.04 * math.cos(a), 1.04 * math.sin(a), 24.6), rot(z=math.degrees(a) + 90), r=0))
    p.add("steel", GREY, rod((3.6, -2.4, 20.6), (3.6, -2.4, 22.3), 1.2, 18, r=0.05), rod((3.6, -2.4, 22.3), (3.6, -2.4, 22.5), 1.45, 18))
    p.add("steel", PIPE, tube(curve([(-3.8, 0, 20.8), (-3.8, 0, 23.4), (-5.4, 0, 24.6), (-7.5, 0, 23.2), (-7.6, 0, 19), (-7.6, 0, 1.6)], 6), 0.42, 12))
    p.add("steel", PIPE, rod((0, 0, 1.0), (0, 0, 2.8), 0.6, 14), tube(curve([(0, 0, 1.3), (0, -2, 1.1), (0, -6.6, 1.1)], 5), 0.5, 12))
    flange(p, (0, -5.4, 1.1), 1, 0.5)
    valve(p, (0, -4.2, 1.4), RED, 0.8)
    # Sight glass, dials and name plate at eye height.
    for x, k in ((-1.2, 0), (1.2, 3)):
        y = -math.sqrt(7.2**2 - x * x)
        p.add("steel", CHROME, rod((x, y, 6.6), (x, y - 0.35, 6.6), 0.62, 18))
        p.add("prints", NONE, sign(f"dial{k}", 1.08, 1.08, (x, y - 0.36, 6.6)))
    p.add("prints", NONE, *round_sign("vat_name", 5.6, 1.98, 7.24, 9.6), *round_sign("acid", 4.2, 1.11, 7.24, 7.9))


@prop("storage_tank", "hull")
def storage_tank(p):  # round tank with a caged ladder on the front
    r0 = 12.4
    p.add("concrete", CONCRETE, lathe([(0, 0), (13, 0), (13, 0.7), (0, 0.7)], 40))
    p.add("paint", (196, 196, 186), lathe([(0, 0.7), (r0, 0.7), (r0, 24.6), (0, 27.2)], 44))
    for z in (0.95, 6.6, 12.6, 18.6, 24.4):
        p.add("paint", (176, 176, 166), lathe([(r0, z - 0.14), (r0 + 0.16, z - 0.1), (r0 + 0.16, z + 0.1), (r0, z + 0.14)], 44))
    p.add("rust", (150, 120, 100), lathe([(r0 + 0.02, 0.72), (r0 + 0.03, 1.4), (r0 + 0.02, 1.5)], 44))
    posts = np.linspace(0, 2 * math.pi, 25)[:-1]
    for a in posts:
        p.add("paint", YELLOW, rod((12 * math.cos(a), 12 * math.sin(a), 24.7), (12 * math.cos(a), 12 * math.sin(a), 28.2), 0.08, 6))
    for z in (26.5, 28.2):
        p.add("paint", YELLOW, ring((0, 0, z), 12, 0.08, n=40, sides=5))
    ladder(p, 0, -12.75, 0.7, 28.2)
    p.add("steel", PIPE, tube(curve([(-6, -10, 2.2), (-6.2, -11.6, 2.2), (-6.4, -12.9, 2.2)], 4), 0.6, 12), tube(curve([(6, 10.5, 1.0), (6, 11, 14), (6, 10, 25.8), (4, 7, 27), (3, 5, 26.4)], 6), 0.4, 10))
    flange(p, (-6.3, -12.4, 2.2), 1, 0.6)
    p.add("steel", GREY, rod((0, 4, 26), (0, 4, 28.4), 0.7, 14), rod((0, 4, 28.4), (0, 4, 28.8), 1.1, 14))
    p.add("prints", NONE, *round_sign("solvent", 5.6, 1.48, r0 + 0.02, 8.6, 24), *round_sign("no4", 3.6, 3.6, r0 + 0.02, 15.4, -22))


@prop("smokestack", "hull")
def smokestack(p):  # brick chimney, 170 high
    p.add("concrete", CONCRETE, box((28, 28, 3), (0, 0, 1.5), r=0.2))
    red = (158, 96, 78)
    p.add("brick", red, lathe([(12.6, 3), (12.6, 16), (11.4, 18), (7.6, 160), (8.8, 163), (8.8, 168), (7.4, 169.4)], 36))
    p.add("brick", (196, 186, 170), *[lathe([(r1 + 0.05, z), (r1 + 0.05 - 4.5 * 0.0268, z + 4.5)], 36) for z in (120, 136, 152) for r1 in (11.4 - (z - 18) * 3.8 / 142,)])
    p.add("brick", (60, 52, 48), lathe([(7.4, 169.4), (6.2, 169.4), (6.2, 158), (0, 158)], 28))
    for z in np.arange(26, 158, 11):
        q = 11.4 - (z - 18) * 3.8 / 142
        p.add("rust", (120, 104, 94), lathe([(q + 0.02, z - 0.3), (q + 0.16, z - 0.28), (q + 0.14, z + 0.28), (q, z + 0.3)], 36))
    for z in np.arange(5, 161, 2.4):  # step irons up the front
        q = 12.6 if z < 16 else 11.9 if z < 18 else 11.4 - (z - 18) * 3.8 / 142
        p.add("steel", IRON, box((1.4, 0.5, 0.14), (0, -q - 0.2, z), r=0))
    p.add("steel", IRON, box((3.6, 0.5, 6.4), (0, -12.55, 6.2), r=0.05), *[rod((s, -12.9, z), (s + 0.5, -12.9, z), 0.12, 8) for s in (-1.7,) for z in (4.4, 8)])
    for a in (45, 135, 225, 315):
        x, y = 8.9 * math.cos(math.radians(a)), 8.9 * math.sin(math.radians(a))
        p.add("glow", (220, 60, 40), rod((x, y, 164), (x, y, 165), 0.4, 10), glow=True)


@prop("boiler", "hull")
def boiler(p):  # lying along Y, fired from -Y
    c = (74, 100, 88)
    turn = rot(x=90)
    r0, z = 4.9, 6.4
    p.add("concrete", CONCRETE, box((9.6, 3, 1.6), (0, -7, 0.8), r=0.06), box((9.6, 3, 1.6), (0, 7, 0.8), r=0.06))
    for y in (-7, 7):
        p.add("paint", IRON, slab([(-4.4, 1.6), (4.4, 1.6), (4.4, 4.4), (0, 1.8), (-4.4, 4.4)], 0.5, (0, y, 0)))
    p.add("paint", c, lathe([(0, -10.9), (r0, -10.9), (r0, 10.9), (0, 10.9)], 36, (0, 0, z), turn))
    for y in (-10.6, -5.4, 0, 5.4, 10.6):
        p.add("steel", STAINLESS, lathe([(r0, -0.2), (r0 + 0.1, -0.18), (r0 + 0.1, 0.18), (r0, 0.2)], 36, (0, y, z), turn))
    # Front: burner, hatches with bolts, dials.
    p.add("paint", (58, 72, 66), rod((0, -10.9, z), (0, -11.1, z), r0 - 0.4, 32))
    p.add("paint", BLUE, rod((0, -11.0, 5.0), (0, -11.8, 5.0), 1.5, 22, r=0.1), box((2.2, 0.5, 1.3), (0, -11.7, 3.3), r=0.1))
    for x in (-2.7, 2.7):
        p.add("steel", GREY, rod((x, -11.0, 7.0), (x, -11.4, 7.0), 1.15, 20, r=0.05))
        for a in np.linspace(0, 2 * math.pi, 9)[:-1]:
            p.add("steel", CHROME, rod((x + 0.95 * math.cos(a), -11.38, 7 + 0.95 * math.sin(a)), (x + 0.95 * math.cos(a), -11.5, 7 + 0.95 * math.sin(a)), 0.1, 6))
    for x, k in ((-1.0, 1), (1.0, 4)):
        p.add("steel", CHROME, rod((x, -11.05, 9.4), (x, -11.35, 9.4), 0.72, 18))
        p.add("prints", NONE, sign(f"dial{k}", 1.24, 1.24, (x, -11.36, 9.4)))
    p.add("prints", NONE, sign("warn_bolt", 1.1, 1.1, (-3.3, -11.13, 4.2)), sign("maker", 2.0, 0.62, (0, -11.13, 8.1)))
    # Steam drum, flue and pipes on top.
    p.add("steel", PIPE, rod((0, -3, 11), (0, -3, 12.5), 1.3, 20, r=0.15), tube(curve([(0, -3, 12.2), (2.4, -3, 12.4), (5.6, -3, 11.6), (6.2, -3, 9), (6.2, -3, 1.2), (6.2, 0, 0.8), (6.2, 8, 0.8)], 6), 0.45, 12))
    p.add("steel", (120, 116, 110), rod((0, 8, 11), (0, 8, 13.0), 1.5, 20))
    flange(p, (6.2, -3, 6), 2, 0.45)
    valve(p, (6.2, -3, 4), RED, 0.7, True)
    p.add("steel", PIPE, tube(curve([(-4.6, 4, 8), (-6.2, 4, 7.6), (-6.4, 4, 5), (-6.4, 4, 0.5)], 5), 0.34, 10), tube(curve([(-4.6, -4, 8), (-6.2, -4, 7.6), (-6.4, -4, 5), (-6.4, -4, 0.5)], 5), 0.34, 10))
    valve(p, (-3, 2, 11.0), YELLOW, 0.5)


def pump(p, x, colour):
    p.add("paint", colour, rod((x, 0.6, 2.0), (x, -1.0, 2.0), 1.25, 22, r=0.18), rod((x, -1.0, 2.0), (x, -1.9, 2.0), 0.5, 14), rod((x, -0.2, 3.0), (x, -0.2, 4.3), 0.42, 14), box((1.6, 1.4, 0.7), (x, -0.2, 0.95), r=0.05))
    p.add("steel", CHROME, rod((x, 0.6, 2.0), (x, 1.2, 2.0), 0.2, 10))
    p.add("paint", (70, 94, 124), rod((x, 1.2, 2.0), (x, 2.9, 2.0), 1.0, 20, r=0.12), box((0.9, 0.9, 0.4), (x, 2.0, 3.1), r=0.05))
    for a in np.linspace(0, 2 * math.pi, 15)[:-1]:
        p.add("paint", (70, 94, 124), box((0.08, 1.4, 0.2), (x + 1.04 * math.cos(a), 2.1, 2 + 1.04 * math.sin(a)), rot(y=-math.degrees(a) + 90), r=0))
    flange(p, (x, -1.8, 2.0), 1, 0.45)


@prop("pump_set", "box")
def pump_set(p):  # two pumps on one base, pipes run up behind
    p.add("concrete", CONCRETE, box((12, 5.9, 0.5), (0, 0, 0.25), r=0.05))
    p.add("paint", IRON, *[box((0.35, 5.2, 0.3), (x + k, 0.2, 0.62), r=0) for x in (-3, 3) for k in (-0.8, 0.8)])
    for x, c in ((-3, GREEN), (3, GREEN)):
        pump(p, x, c)
        p.add("steel", PIPE, tube(curve([(x, -1.9, 2.0), (x, -2.4, 2.0), (x, -2.55, 1.6), (x, -2.55, 0.5)], 4), 0.4, 10))
        flange(p, (x, -0.2, 4.2), 2, 0.4)
    p.add("steel", PIPE, rod((-5.9, -0.2, 4.6), (5.9, -0.2, 4.6), 0.42, 14))
    valve(p, (0, -0.4, 4.6), RED, 0.6, True)
    p.add("paint", GREY, box((1.3, 0.6, 1.8), (0, 2.2, 1.9), r=0.05), box((0.2, 0.2, 1.2), (0, 2.2, 0.9)))
    p.add("prints", NONE, sign("warn_bolt", 0.7, 0.7, (0, 1.89, 2.2)))


@prop("pipe_manifold", "hull")
def pipe_manifold(p):  # two headers with five branches and their valves
    for x in (-4.2, 4.2):
        p.add("paint", PLANT, box((0.4, 0.4, 6.6), (x, 1.8, 3.3), r=0.02), box((0.4, 0.4, 2.4), (x, -1.8, 1.2), r=0.02), beam((x, -1.8, 2.3), (x, 1.8, 2.3), 0.3, 0.3))
    p.add("paint", (92, 128, 104), rod((-5, 1.8, 6.2), (5, 1.8, 6.2), 0.8, 18))
    p.add("paint", (170, 142, 60), rod((-5, -1.8, 2.8), (5, -1.8, 2.8), 0.8, 18))
    for i in range(5):
        x = -3.2 + i * 1.6
        p.add("steel", PIPE, tube(curve([(x, 1.8, 6.2), (x, 0.4, 6.1), (x, -0.9, 5.4), (x, -1.8, 4.4), (x, -1.8, 3.2)], 5), 0.34, 10), rod((x, -1.8, 2.4), (x, -1.8, 0), 0.34, 10))
        flange(p, (x, -1.8, 4.1), 2, 0.34)
        valve(p, (x, -1.9, 4.8 if i % 2 else 1.3), RED if i != 2 else YELLOW, 0.52, True)
    for s in (-1, 1):
        flange(p, (s * 4.7, 1.8, 6.2), 0, 0.8, (92, 128, 104))
        flange(p, (s * 4.7, -1.8, 2.8), 0, 0.8, (170, 142, 60))
    p.add("steel", CHROME, rod((-1.0, 0.95, 6.6), (-1.0, 0.75, 6.6), 0.55, 16))
    p.add("prints", NONE, sign("dial2", 0.96, 0.96, (-1.0, 0.74, 6.6)), sign("warn_drop", 0.9, 0.9, (4.2, -2.02, 1.6)))


@prop("pipe_stack", "hull")
def pipe_stack(p):  # pipes along Y on beams, three layers
    for y in (-13, 0, 13):
        p.add("planks", (120, 100, 78), box((12, 1.0, 0.6), (0, y, 0.3), r=0.04))
        for s in (-1, 1):
            p.add("steel", IRON, box((0.4, 0.5, 4.6), (s * 5.75, y, 2.5), r=0.02))
    r = rng(31)
    r0 = 0.98
    for row, n in enumerate((5, 4, 3)):
        for i in range(n):
            x, z = (i - (n - 1) / 2) * 2.06, 0.62 + r0 + row * 1.76
            y, long = r.uniform(-0.8, 0.8), 34
            c = (126 + int(r.integers(-14, 14)), 110, 98)
            tone = ("rust", c) if r.uniform() < 0.6 else ("paint", (86, 98, 104))
            p.add(*tone, lathe([(r0 - 0.16, -long / 2), (r0, -long / 2), (r0, long / 2), (r0 - 0.16, long / 2), (r0 - 0.16, -long / 2)], 16, (x, y, z), rot(x=90)))


@prop("steel_stack", "box")
def steel_stack(p):  # bars and sheets on bearers, along X
    r = rng(41)
    for x in (-5, 0, 5):
        p.add("planks", (120, 100, 78), box((0.7, 6, 0.6), (x, 0, 0.3), r=0.04))
    for i in range(9):  # plates, not quite square to each other
        p.add("rust" if i % 3 else "steel", (128 + int(r.integers(-12, 12)), 112, 100), box((13.4, 3.0, 0.16), (r.normal(0, 0.1), -1.4 + r.normal(0, 0.05), 0.7 + i * 0.18), rot(z=r.normal(0, 0.5)), r=0))
    for x in (-4.6, 4.6):
        p.add("planks", (132, 110, 84), box((0.5, 2.8, 0.3), (x, -1.4, 2.4), r=0.03))
    for k in range(5):  # angle iron on top
        y = -2.4 + k * 0.5
        p.add("steel", (110, 106, 102), slab([(-0.22, 0), (0.22, 0), (0.22, 0.06), (-0.16, 0.06), (-0.16, 0.44), (-0.22, 0.44)], 13, (0, y, 2.56), rot(z=90)))
    for row in range(3):  # round bars in a pile behind
        for i in range(4 - row):
            p.add("rust" if (i + row) % 2 else "steel", (120, 108, 98), rod((-6.7 + r.uniform(-0.3, 0.3), 0.8 + (i + row / 2) * 0.62, 0.9 + row * 0.54), (6.5, 0.8 + (i + row / 2) * 0.62, 0.9 + row * 0.54), 0.3, 10))
    for x in (-3, 3):
        p.add("steel", GREY, tube([(x, 0.3, 0.65), (x, 1.1, 2.4), (x, 1.9, 2.5), (x, 2.9, 0.7)], 0.05, 5))


@prop("press_machine", "box")
def press_machine(p):  # hydraulic press, worked from -Y
    c = (84, 112, 98)
    p.add("paint", IRON, box((10, 8.6, 0.5), (0, 0, 0.25), r=0.04))
    for s in (-1, 1):
        p.add("paint", c, box((1.7, 5.6, 11.2), (s * 3.9, 0.6, 6.0), r=0.12))
        p.add("steel", CHROME, rod((s * 2.5, -1.2, 3.0), (s * 2.5, -1.2, 9.6), 0.36, 14))
        p.add("prints", NONE, sign("stripes", 1.5, 0.375, (s * 3.9, -2.21, 4.2)), sign("stripes", 1.5, 0.375, (s * 3.9, -2.21, 8.6)))
    p.add("paint", c, box((9.4, 5.6, 2.6), (0, 0.6, 10.9), r=0.15), box((6.4, 4.8, 2.6), (0, 0.4, 1.7), r=0.1))
    p.add("steel", (120, 122, 120), box((6.0, 4.6, 0.5), (0, 0.2, 3.2), r=0.04), box((5.8, 4.2, 1.1), (0, 0.3, 6.6), r=0.06), box((3.2, 2.6, 0.6), (0, 0.2, 3.7), r=0.05), box((2.6, 2.2, 0.6), (0, 0.2, 5.8), r=0.05))
    p.add("steel", CHROME, rod((0, 0.3, 7.1), (0, 0.3, 9.7), 1.0, 20))
    p.add("paint", BLUE, rod((0, 0.4, 12.1), (0, 0.4, 12.95), 1.5, 22, r=0.1))
    p.add("rubber", BLACK, tube(curve([(1.2, 0.4, 12.4), (3.4, 1.5, 12.8), (4.6, 2.8, 11), (4.4, 3.6, 5), (4.2, 3.8, 1)], 6), 0.16, 8), tube(curve([(-1.2, 0.4, 12.4), (-3.4, 1.5, 12.8), (-4.6, 2.8, 11), (-4.4, 3.6, 5), (-4.2, 3.8, 1)], 6), 0.16, 8))
    p.add("paint", GREY, box((1.3, 0.7, 2.4), (4.2, -2.7, 5.4), r=0.06))
    p.add("prints", NONE, sign("maker", 3.4, 1.05, (0, -2.215, 11.1)), sign("warn_mark", 0.8, 0.8, (-3.9, -2.215, 6.3)), sign("dial5", 0.8, 0.8, (4.2, -3.06, 6.1)))
    for x, z, k in ((3.95, 5.2, GREEN), (4.45, 5.2, RED), (4.2, 4.7, YELLOW)):
        p.add("plastic", k, rod((x, -3.0, z), (x, -3.2, z), 0.17, 12))
    p.add("paint", (98, 110, 104), box((3.4, 2.4, 3.0), (0, 3.4, 2.0), r=0.08))


@prop("filling_machine", "exact")
def filling_machine(p):  # fills drums on a short roller track
    p.add("steel", STAINLESS, box((9, 8.6, 0.2), (0, 0, 0.1), r=0.02))
    for x in (-4, 4):
        for y in (1.2, 3.8):
            p.add("steel", STAINLESS, box((0.4, 0.4, 9.6), (x, y, 5), r=0.03))
    p.add("steel", STAINLESS, box((8.6, 3.2, 0.3), (0, 2.5, 6.2), r=0.04), lathe([(0, 6.3), (1.4, 6.4), (2.3, 7.4), (2.3, 9.6), (0, 9.9)], 26, (0, 2.5, 0)))
    for y in (-2.9, 0.3):
        p.add("paint", GREEN, box((9, 0.24, 0.5), (0, y, 1.3), r=0.03), *[box((0.24, 0.24, 1.1), (x, y, 0.6)) for x in (-4, 0, 4)])
    for x in np.arange(-4.1, 4.2, 0.82):
        p.add("steel", CHROME, rod((x, -2.8, 1.4), (x, 0.2, 1.4), 0.2, 10))
    for i, (x, c) in enumerate(((-2.7, BLUE), (0.6, BLUE), (3.2, (70, 74, 78)))):
        p.add("paint", c, lathe([(0, 0), (1.12, 0), (1.15, 0.1), (1.12, 1.0), (1.17, 1.05), (1.12, 1.1), (1.12, 2.0), (1.17, 2.05), (1.12, 2.1), (1.15, 3.1), (1.05, 3.1), (1.05, 3.02), (0, 3.02)], 22, (x, -1.3, 1.62)))
    p.add("paint", PLANT, box((0.6, 3.2, 0.6), (0.6, 0, 6.6), r=0.05))
    p.add("steel", CHROME, rod((0.6, -1.3, 6.8), (0.6, -1.3, 4.8), 0.2, 12))
    p.add("rubber", BLACK, tube(curve([(0, 2.2, 6.3), (0.2, 0.8, 5.6), (0.3, -0.7, 6.0), (0.6, -1.3, 6.7)], 6), 0.16, 8))
    p.add("paint", CREAM, box((2.0, 0.7, 2.6), (-3.2, 0.8, 5.3), r=0.06))
    p.add("prints", NONE, sign("buttons", 1.7, 0.69, (-3.2, 0.44, 4.7)), sign("dial3", 0.9, 0.9, (-3.2, 0.44, 5.9)), sign("solvent", 2.6, 0.69, (0, 0.17, 8.5)))


@prop("switch_cabinet", "box")
def switch_cabinet(p):  # back to a wall at +Y
    c = (150, 156, 150)
    p.add("paint", DARK, box((8, 2.7, 0.4), (0, 0.1, 0.2), r=0.02))
    for i in range(3):
        x = -2.67 + i * 2.67
        p.add("paint", c, box((2.62, 2.7, 7.5), (x, 0.12, 4.15), r=0.05), box((2.4, 0.1, 6.9), (x, -1.26, 4.2), r=0.04))
        p.add("steel", CHROME, box((0.16, 0.16, 0.8), (x + 1.0, -1.36, 4.0), r=0.04))
        for k in range(5):
            p.add("paint", (70, 74, 72), box((1.5, 0.05, 0.08), (x, -1.32, 1.4 + k * 0.2), r=0))
        p.add("prints", NONE, sign("warn_bolt", 0.8, 0.8, (x, -1.318, 3.2)))
    p.add("prints", NONE, sign("buttons", 1.9, 0.77, (-2.67, -1.318, 5.4)), sign("scheme", 2.0, 1.4, (0, -1.318, 5.9)), sign("no7", 0.5, 0.5, (-2.67, -1.318, 7.1)), sign("no8", 0.5, 0.5, (2.67, -1.318, 7.1)))
    for k, x in enumerate((2.2, 3.1)):
        p.add("steel", CHROME, rod((x, -1.3, 5.9), (x, -1.44, 5.9), 0.42, 16))
        p.add("prints", NONE, sign(f"dial{k + 1}", 0.74, 0.74, (x, -1.445, 5.9)))
    p.add("rubber", BLACK, *[tube(curve([(x, 1.2, 7.8), (x, 1.2, 8.0), (x + 0.1, 1.3, 7.9)], 3), 0.12, 6) for x in (-3, -2.6, 0.2, 2.7)])


GLASS = {
    0: [(0, 0), (0.42, 0), (0.44, 0.05), (0.14, 0.72), (0.14, 1.0), (0.18, 1.02)],  # flask
    1: [(0, 0), (0.3, 0), (0.3, 0.8), (0.34, 0.82)],  # beaker
    2: [(0, 0.05), (0.3, 0.1), (0.46, 0.42), (0.34, 0.74), (0.12, 0.86), (0.12, 1.3)],  # round flask
}
LIQUID = [(182, 140, 40), (70, 130, 110), (150, 60, 50), (90, 120, 170)]


def glassware(p, things, z):
    for i, (x, y, kind) in enumerate(things):
        prof = GLASS[kind]
        p.add("glass", (214, 226, 226), lathe(prof, 14, (x, y, z)), clear=0.55)
        level = 0.36 if kind != 1 else 0.5
        inside = [(max(a - 0.04, 0), b + 0.03) for a, b in prof if b < level]
        edge = np.interp(level, [b for _, b in prof], [a for a, _ in prof]) - 0.04
        p.add("glaze", LIQUID[i % 4], lathe(inside + [(edge, level), (0, level)], 14, (x, y, z)))


@prop("fume_hood", "exact")
def fume_hood(p):  # back to a wall at +Y, sash half up
    c = (206, 208, 200)
    p.add("paint", c, box((8, 3.2, 3.0), (0, 0.1, 1.6), r=0.04), box((8, 3.2, 1.9), (0, 0.1, 7.6), r=0.04), box((0.5, 3.2, 3.6), (-3.75, 0.1, 4.9), r=0.02), box((0.5, 3.2, 3.6), (3.75, 0.1, 4.9), r=0.02), box((7.4, 0.2, 3.6), (0, 1.6, 4.9), r=0))
    p.add("paint", DARK, box((7.6, 2.8, 0.2), (0, 0, 0.1)))
    p.add("tiles", (90, 96, 98), box((8.1, 3.4, 0.2), (0, 0, 3.2), r=0.03))
    for x in (-1.95, 1.95):
        p.add("paint", (190, 194, 186), box((3.7, 0.1, 2.5), (x, -1.53, 1.6), r=0.03))
        p.add("steel", CHROME, box((0.9, 0.14, 0.12), (x, -1.62, 2.5), r=0.03))
    p.add("steel", CHROME, box((7.1, 0.12, 0.16), (0, -1.3, 5.1), r=0.02), box((7.1, 0.12, 0.12), (0, -1.3, 6.6), r=0.02))
    p.add("glass", (190, 206, 206), box((7.0, 0.06, 1.5), (0, -1.3, 5.85), r=0), clear=0.65)
    p.add("prints", NONE, sign("acid", 2.6, 0.69, (-2.0, -1.51, 7.6)), sign("dial0", 0.8, 0.8, (2.6, -1.51, 7.6)))
    glassware(p, [(-2.4, 0.3, 0), (-1.3, 0.7, 1), (0.4, 0.2, 2), (1.4, 0.6, 0), (2.5, 0.3, 1)], 3.3)
    p.add("steel", CHROME, rod((0, 1.0, 3.3), (0, 1.0, 5.6), 0.05, 6), rod((-0.8, 1.0, 5), (0.8, 1.0, 5), 0.05, 6))


@prop("lab_bench", "exact")
def lab_bench(p):  # worked from both long sides, shelf along the middle
    c = (214, 214, 206)
    for x in (-3.9, 0, 3.9):
        p.add("paint", c, box((3.5, 4.2, 2.7), (x, 0, 1.55), r=0.04))
        for s in (-1, 1):
            for z in (0.75, 1.55, 2.4):
                p.add("paint", (188, 196, 196), box((3.2, 0.08, 0.72), (x, s * 2.13, z), r=0.02))
                p.add("steel", CHROME, box((0.8, 0.12, 0.08), (x, s * 2.2, z + 0.18), r=0.02))
    p.add("paint", DARK, box((11.2, 3.6, 0.24), (0, 0, 0.12), r=0))
    p.add("tiles", (74, 80, 84), box((12, 5, 0.22), (0, 0, 3.0), r=0.04))
    for x in (-5.4, 5.4):
        p.add("steel", CHROME, rod((x, 0, 3.1), (x, 0, 4.7), 0.08, 8))
    p.add("glass", (190, 206, 206), box((11, 0.9, 0.08), (0, 0, 4.6), r=0), clear=0.5)
    r = rng(51)
    glassware(p, [(-4.6, -1.3, 0), (-3.9, -1.7, 1), (-3.0, 1.3, 2), (0.8, -1.5, 1), (1.5, 1.4, 0), (2.2, 1.8, 1)], 3.11)
    glassware(p, [(-3.6, 0, 1), (-1.0, 0, 0), (2.8, 0, 2)], 4.64)
    for i in range(7):  # brown bottles
        x = -2.6 + i * 0.52
        p.add("glaze", (86, 48, 24), lathe([(0, 0), (0.19, 0), (0.19, 0.5), (0.08, 0.64), (0.08, 0.8), (0, 0.8)], 10, (x, r.normal(0, 0.05), 4.64)))
    # Microscope.
    p.add("plastic", BLACK, box((0.7, 1.1, 0.16), (4.2, -1.2, 3.2), r=0.04), box((0.6, 0.6, 0.08), (4.2, -1.35, 3.75), r=0.02))
    p.add("plastic", CREAM, tube(curve([(4.2, -0.8, 3.2), (4.2, -0.62, 3.9), (4.2, -0.95, 4.5)], 5), 0.16, 8), rod((4.2, -1.35, 3.9), (4.2, -1.35, 4.5), 0.14, 10), rod((4.2, -1.35, 4.4), (4.2, -1.9, 5.0), 0.15, 10))
    p.add("card", WHITE, box((1.0, 1.3, 0.02), (0, -1.5, 3.13), rot(z=12), r=0), box((1.0, 1.3, 0.02), (-0.7, 1.5, 3.13), rot(z=-20), r=0))


@prop("specimen_fridge", "box")
def specimen_fridge(p):  # back to a wall at +Y
    p.add("paint", WHITE, box((0.24, 2.7, 7.2), (-2.35, 0.1, 3.9), r=0.03), box((0.24, 2.7, 7.2), (2.35, 0.1, 3.9), r=0.03), box((4.9, 0.2, 7.2), (0, 1.36, 3.9), r=0.02), box((4.9, 2.7, 1.3), (0, 0.1, 6.95), r=0.05), box((4.9, 2.7, 0.9), (0, 0.1, 0.7), r=0.05))
    p.add("rubber", BLACK, *[box((0.4, 0.4, 0.3), (x, y, 0.13)) for x in (-2, 2) for y in (-0.9, 1.1)])
    p.add("steel", CHROME, *[box((4.4, 2.2, 0.08), (0, 0.2, z), r=0) for z in (2.4, 3.7, 5.0)])
    p.add("glow", (206, 232, 244), box((4.0, 0.12, 0.1), (0, -0.9, 6.2), r=0), glow=True)
    p.add("steel", GREY, *[box((0.16, 0.14, 5.1), (x, -1.32, 3.72), r=0.02) for x in (-2.35, 0, 2.35)], *[box((4.7, 0.14, 0.16), (0, -1.32, z), r=0.02) for z in (1.2, 6.25)])
    p.add("glass", (186, 210, 216), box((4.6, 0.05, 5.0), (0, -1.32, 3.72), r=0), clear=0.6)
    r = rng(61)
    for z in (1.18, 2.46, 3.76, 5.06):
        for i in range(7):
            if r.uniform() < 0.78:
                c = LIQUID[int(r.integers(4))]
                x, y = -1.9 + i * 0.63, r.uniform(-0.5, 0.6)
                if r.uniform() < 0.4:
                    p.add("plastic", c, box((0.5, 0.9, 0.5), (x, y, z + 0.25), r=0.03))
                else:
                    p.add("glaze", c, lathe([(0, 0), (0.16, 0), (0.16, 0.6), (0, 0.6)], 8, (x, y, z)))
                    p.add("plastic", WHITE, rod((x, y, z + 0.6), (x, y, z + 0.74), 0.17, 8))
    p.add("prints", NONE, sign("samples", 3.0, 0.92, (0, -1.262, 6.95)))
    p.add("steel", CHROME, box((0.1, 0.2, 1.4), (0.3, -1.45, 3.8), r=0.03), box((0.1, 0.2, 1.4), (-0.3, -1.45, 3.8), r=0.03))


@prop("bunk_bed", "exact")
def bunk_bed(p):  # along Y, head at +Y
    for x in (-1.85, 1.85):
        for y in (-3.85, 3.85):
            p.add("paint", OLIVE, box((0.2, 0.2, 6.3), (x, y, 3.15), r=0.03))
    r = rng(71)
    for z, c in ((1.5, (92, 98, 78)), (4.7, (110, 104, 88))):
        for x in (-1.85, 1.85):
            p.add("paint", OLIVE, box((0.14, 7.6, 0.26), (x, 0, z), r=0.02))
        for y in (-3.85, 3.85):
            p.add("paint", OLIVE, box((3.6, 0.14, 0.2), (0, y, z), r=0.02), box((3.6, 0.1, 0.14), (0, y, z + 1.4), r=0.02), *[rod((x, y, z), (x, y, z + 1.4), 0.05, 6) for x in (-0.9, 0, 0.9)])
        p.add("steel", GREY, *[box((3.6, 0.06, 0.04), (0, y, z), r=0) for y in np.linspace(-3.4, 3.4, 9)])
        p.add("cloth", (188, 180, 160), box((3.5, 7.4, 0.55), (0, 0, z + 0.34), r=0.18))
        p.add("cloth", c, box((3.66, 4.4, 0.24), (0, -1.0, z + 0.66), rot(z=2), r=0.11), box((3.5, 0.9, 0.3), (0.05, 1.3, z + 0.76), rot(z=-3), r=0.13), box((0.12, 4.2, 0.9), (1.85, -1.0, z + 0.3), rot(y=4), r=0.05))
        p.add("cloth", (200, 196, 182), box((2.3, 1.2, 0.5), (r.uniform(-0.3, 0.3), 2.9, z + 0.8), rot(z=r.uniform(-9, 9), x=6), r=0.24))
    p.add("paint", OLIVE, *[rod((-1.95, y, z), (-1.95, y + 1.1, z), 0.06, 6) for y in (-3.8,) for z in (2.4, 3.2, 4.0)], rod((-1.95, -2.7, 1.5), (-1.95, -2.7, 4.8), 0.07, 6))


def bag(at, turn, r, size=(2.3, 1.1, 0.66)):
    """One filled sandbag: a flattened pillow with a tied end."""
    n, m, rings = 12, 7, []
    bulge = r.uniform(0.94, 1.06, 2)
    for t in np.linspace(-1, 1, m):
        w = (1 - abs(t) ** 3.2) ** 0.45 if abs(t) < 1 else 0.0
        w = max(w, 0.18)
        a = np.linspace(0, 2 * math.pi, n + 1)[:-1]
        c, s = np.cos(a), np.sin(a)
        rings.append(np.stack([np.full(n, t * size[0] / 2), np.sign(c) * abs(c) ** 0.7 * w * size[1] / 2 * bulge[0], np.sign(s) * abs(s) ** 0.8 * w * size[2] / 2 * bulge[1]], 1))
    return loft(rings, angle=70).move(at, turn)


@prop("sandbags", "box")
def sandbags(p):  # a wall 12 long, five layers, narrower at the top
    r = rng(81)
    for layer in range(5):
        rows = (-0.9, 0.15) if layer > 2 else (-0.9, 0.1, 1.05)
        for y in rows:
            shift = (layer % 2) * 1.05
            for i in range(6):
                x = -5.0 + i * 2.05 + shift - 0.35
                if abs(x) > 4.9:
                    x = math.copysign(4.85, x)
                if layer == 4 and i in (0, 5):
                    continue
                tone = int(r.integers(-9, 9))
                c = (BAG[0] + tone, BAG[1] + tone, BAG[2] + tone // 2) if (i + layer) % 4 else (122, 122, 92)
                p.add("cloth", tuple(8 * round(q / 8) for q in c), bag((x, y + r.normal(0, 0.05), 0.33 + layer * 0.6), rot(z=r.normal(0, 4), y=r.normal(0, 1.5)), r))


@prop("weapon_rack", "exact")
def weapon_rack(p):  # on a wall at +Y; two rifles still in it
    c = (92, 98, 84)
    p.add("paint", c, box((8, 0.12, 5.6), (0, 0.72, 3.1), r=0.02), box((8, 1.4, 0.3), (0, 0.05, 0.5), r=0.03), box((8, 0.8, 0.3), (0, 0.3, 4.3), r=0.03), box((0.2, 1.5, 5.8), (-3.95, 0, 3.0), r=0.03), box((0.2, 1.5, 5.8), (3.95, 0, 3.0), r=0.03))
    for i in range(8):
        x = -3.3 + i * 0.94
        p.add("rubber", BLACK, box((0.12, 0.44, 0.36), (x - 0.22, -0.18, 4.32), r=0.03), box((0.12, 0.44, 0.36), (x + 0.22, -0.18, 4.32), r=0.03), box((0.6, 0.9, 0.1), (x, 0, 0.7), r=0.02))
    for x, lean in ((-1.42, 1.0), (2.34, -1.5)):  # rifles standing on their butts
        t = rot(y=lean)
        q = lambda o: np.array((x, -0.14, 0.76)) + t @ np.array(o, float)
        p.add("plastic", (38, 39, 40), box((0.2, 0.62, 1.1), q((0, 0, 0.55)), t, r=0.07), box((0.22, 0.36, 1.3), q((0, 0, 1.7)), t, r=0.05), box((0.2, 0.7, 0.26), q((0, -0.4, 1.4)), t @ rot(x=22), r=0.06), box((0.28, 0.34, 1.2), q((0, 0, 2.9)), t, r=0.07))
        p.add("steel", (58, 59, 60), rod(q((0, 0.02, 3.4)), q((0, 0.02, 4.5)), 0.065, 8), box((0.1, 0.26, 0.2), q((0, -0.14, 3.9)), t, r=0.02), box((0.14, 0.9, 0.34), q((0, -0.55, 1.95)), t @ rot(x=-8), r=0.04))
    p.add("prints", NONE, sign("no2", 0.5, 0.5, (-3.3, 0.655, 5.3)), sign("no6", 0.5, 0.5, (3.3, 0.655, 5.3)), sign("paper1", 0.8, 1.1, (0.4, 0.65, 5.15)))


@prop("guard_tower", "exact")
def guard_tower(p):  # platform at 13, ladder up the back (+Y)
    steel, tin = (96, 104, 92), (112, 120, 104)
    for x in (-3.6, 3.6):
        for y in (-3.6, 3.6):
            p.add("paint", steel, box((0.45, 0.45, 19), (x, y, 9.5), r=0.03))
            p.add("concrete", CONCRETE, box((0.8, 0.8, 0.5), (x, y, 0.2), r=0.04))
    for z0, z1 in ((0.6, 6.6), (6.6, 12.6)):
        for s in (-1, 1):
            p.add("paint", steel, beam((s * 3.6, -3.6, z0), (s * 3.6, 3.6, z1), 0.2, 0.2), beam((s * 3.6, 3.6, z0), (s * 3.6, -3.6, z1), 0.2, 0.2))
            p.add("paint", steel, box((7.2, 0.3, 0.3), (0, s * 3.6, z1), r=0.02), box((0.3, 7.2, 0.3), (s * 3.6, 0, z1), r=0.02))
        p.add("paint", steel, beam((-3.6, -3.6, z0), (3.6, -3.6, z1), 0.2, 0.2), beam((3.6, -3.6, z0), (-3.6, -3.6, z1), 0.2, 0.2))
    p.add("planks", (126, 108, 84), *[box((0.94, 7.9, 0.24), (-3.5 + i, 0, 12.88), r=0.02) for i in range(8)])
    for x, y, w, d in ((0, -3.85, 7.9, 0.12), (-3.85, 0, 0.12, 7.9), (3.85, 0, 0.12, 7.9)):
        p.add("ribbed", tin, box((w, d, 3.2), (x, y, 14.6), r=0))
        p.add("planks", (118, 100, 78), box((max(w, 0.5), max(d, 0.5), 0.2), (x, y, 16.25), r=0.03))
    for s in (-1, 1):
        p.add("ribbed", tin, box((2.6, 0.12, 3.2), (s * 2.6, 3.85, 14.6), r=0))
    p.add("ribbed", (104, 96, 86), box((8.8, 9.4, 0.16), (0, 0, 19.3), rot(x=5), r=0))
    ladder(p, 0, 4.3, 0, 14.6, colour=steel)
    # Searchlight on the front rail, a stool of sandbags under it.
    p.add("paint", DARK, rod((2.4, -3.6, 16.3), (2.4, -3.6, 17.0), 0.12, 8), rod((2.4, -3.0, 17.4), (2.4, -4.0, 17.2), 0.62, 18, r=0.05))
    p.add("glaze", (226, 230, 224), rod((2.4, -4.0, 17.2), (2.4, -4.04, 17.19), 0.54, 18))
    r = rng(91)
    p.add("cloth", BAG, *[bag((-2.4 + i * 2.2, -3.2, 13.33 + k * 0.6), rot(z=r.normal(0, 3)), r) for i in range(3) for k in range(2)])


# --- Pipes overhead and signs ------------------------------------------------------


RUNS = ((-2.4, 0.62, (150, 156, 152)), (-0.7, 0.46, (92, 128, 104)), (0.6, 0.34, (170, 142, 60)), (1.6, 0.34, (134, 60, 46)), (2.6, 0.24, (150, 156, 152)))


@prop("pipe_run", "none")
def pipe_run(p):  # five pipes under a roof, 24 along X, origin at the hangers' top
    for y, r, c in RUNS:
        p.add("paint", c, rod((-12, y, -3 + r), (12, y, -3 + r), r, 14))
        for x in (-6, 6):
            p.add("steel", GREY, rod((x - 0.18, y, -3 + r), (x + 0.18, y, -3 + r), r + 0.1, 14))
    for x in (-9, 0, 9):
        p.add("steel", IRON, box((0.3, 6.6, 0.3), (x, 0, -3.15), r=0), *[box((0.12, 0.12, 3.1), (x, y, -1.6), r=0) for y in (-3.1, 3.1)])


@prop("pipe_bridge", "exact")
def pipe_bridge(p):  # pipes on a trestle, 30 along X, 14 clear underneath
    for x in (-10, 10):
        for y in (-3, 3):
            p.add("paint", PLANT, box((0.6, 0.6, 15.2), (x, y, 7.6), r=0.03))
            p.add("concrete", CONCRETE, box((1.4, 1.4, 0.8), (x, y, 0.3), r=0.05))
        p.add("paint", PLANT, box((0.6, 7.2, 0.7), (x, 0, 14.9), r=0.03), beam((x, -3, 9.5), (x, 3, 14.4), 0.3, 0.3), beam((x, 3, 9.5), (x, -3, 14.4), 0.3, 0.3))
    for y in (-3, 3):
        p.add("paint", PLANT, box((30, 0.4, 0.7), (0, y, 14.9), r=0.02), beam((-10, y, 11.6), (-6, y, 14.6), 0.3, 0.3), beam((10, y, 11.6), (6, y, 14.6), 0.3, 0.3))
    for y, r, c in RUNS:
        p.add("paint", c, rod((-15, y * 0.95, 15.3 + r), (15, y * 0.95, 15.3 + r), r, 16))
        for x in (-10, 0, 10):
            p.add("steel", GREY, rod((x - 0.2, y * 0.95, 15.3 + r), (x + 0.2, y * 0.95, 15.3 + r), r + 0.1, 16))
    p.add("prints", NONE, sign("solvent", 3.4, 0.9, (0, -3.215, 14.9)))


def wall_sign(id, picture, w, h, frame):
    @prop(id, "none")
    def make(p):  # on a wall at +Y, origin at its middle
        p.add("paint", frame, box((w + 0.2, 0.16, h + 0.2), (0, -0.08, 0), r=0.02))
        p.add("prints", NONE, sign(picture, w, h, (0, -0.165, 0)))


wall_sign("works_board", "works_board", 22, 3.67, (36, 74, 62))
for _id in ("process", "laboratory", "offices", "workshop", "boilers"):
    wall_sign(f"name_{_id}", f"name_{_id}", 11.9, 2.0, (36, 74, 62))
wall_sign("sign_no_smoking", "no_smoking", 3.0, 1.1, WHITE)
wall_sign("sign_hard_hats", "hard_hats", 3.0, 1.1, WHITE)
wall_sign("sign_acid", "acid", 3.4, 0.9, WHITE)
