"""Props for the rail yard and the factory, in the same terms as props.py.

Rail wagons stand on their own track: their wheels touch the rail tops at
RAIL studs above the ground, and the track itself is a separate prop.
"""
import json
import math

import numpy as np

from kit import Prop, beam, box, card, curve, lathe, loft, rod, rot, slab, tube
from props import (BLACK, BLUE, CHROME, CREAM, DARK, GREEN, GREY, NONE, ORANGE, PICTURES, RED, WHITE, WOOD, YELLOW,
                   prop, rng)

PRINT = json.loads((PICTURES / "prints.json").read_text())
RAIL = 0.62
WAGON, OLIVE, PINE = (106, 54, 43), (84, 92, 66), (182, 164, 134)
IRON = (84, 80, 76)


def sign(name, w, h, at, turn=None):
    return card(w, h, PRINT[name], at, turn)


def wrapped(name, w, h, side, y, z, out, cut=8):
    """A picture on the side of a tank along Y. out(height) is how far the tank reaches."""
    c = card(w, h, PRINT[name], cut=cut)
    high = c.v[:, 2] + z
    x = np.array([out(q) for q in high]) + 0.03
    tilt = np.array([(out(q + 0.05) - out(q - 0.05)) / 0.1 for q in high])
    normal = np.stack([side * np.ones(len(x)), 0 * x, -tilt], 1)
    normal /= np.linalg.norm(normal, axis=1, keepdims=True)
    c.v = np.stack([side * x, y + side * c.v[:, 0], high], 1)
    c.n = [normal[f] for f in c.f]
    return c


def across(z):  # a card on the +X or -X side of something
    return rot(z=90 if z > 0 else -90)


# --- Track and wagons --------------------------------------------------------


@prop("track", "none")
def track(p):  # 24 studs of track along X, rails 5.1 apart
    r = rng(2)
    for i in range(12):
        x = -11 + i * 2
        c = 86 + int(r.integers(-10, 10))
        p.add("planks", (c + 16, c + 4, c - 8), box((0.95, 9.0, 0.5), (x, r.normal(0, 0.05), 0.02), rot(z=r.normal(0, 0.7)), r=0.05))
        for y in (-2.55, 2.55):
            p.add("rust", (150, 140, 132), box((0.7, 1.1, 0.1), (x, y, 0.3), r=0))
    prof = [(-0.42, 0.28), (0.42, 0.28), (0.42, 0.34), (0.07, 0.42), (0.07, 0.68), (0.2, 0.72), (0.2, 0.84), (-0.2, 0.84), (-0.2, 0.72), (-0.07, 0.68), (-0.07, 0.42), (-0.42, 0.34)]
    for y in (-2.55, 2.55):
        p.add("rust", (150, 132, 118), slab([(a, z - 0.2) for a, z in prof], 24, (0, y, 0), rot(z=90)))
        p.add("steel", (176, 176, 174), box((24, 0.26, 0.03), (0, y, 0.645), r=0))


@prop("buffer_stop", "hull")
def buffer_stop(p):  # stops wagons coming from -Y
    for x in (-2.55, 2.55):
        p.add("paint", RED, beam((x, -0.6, 0), (x, -0.6, 4.6), 0.5, 0.5), beam((x, 5.4, 0.2), (x, -0.4, 4.0), 0.4, 0.4))
    p.add("planks", (92, 76, 62), box((9, 1.0, 1.2), (0, -1.1, 3.9), r=0.06))
    for x in (-3.1, 3.1):
        p.add("steel", GREY, rod((x, -1.6, 3.9), (x, -2.2, 3.9), 0.6, 16))
    p.add("prints", NONE, sign("stripes", 8.6, 0.9, (0, -1.61, 3.9)))


def wheelset(p, y, half=3.35):
    z = RAIL + 1.62
    p.add("steel", IRON, rod((-half, y, z), (half, y, z), 0.26, 10))
    for s in (-1, 1):
        turn = rot(y=90 * s)
        p.add("rust", (120, 104, 94), lathe([(0, 0.18), (0.5, 0.2), (0.62, 0.04), (1.2, 0.02), (1.34, 0.2), (1.34, -0.24), (0, -0.24)], 24, (s * 2.55, y, z), turn))
        p.add("steel", (142, 140, 136), lathe([(1.34, 0.22), (1.6, 0.2), (1.62, -0.14), (1.78, -0.16), (1.78, -0.26), (1.34, -0.24)], 24, (s * 2.55, y, z), turn))


def axle_guard(p, y, floor=3.55):
    """Leaf spring, axle box and W-iron outside each wheel."""
    z = RAIL + 1.62
    for s in (-1, 1):
        x = s * 3.55
        p.add("steel", IRON, slab([(-1.9, floor), (1.9, floor), (1.0, z - 0.2), (0.72, z - 0.75), (-0.72, z - 0.75), (-1.0, z - 0.2)], 0.12, (x - s * 0.34, y, 0), rot(z=90)))
        p.add("steel", (70, 68, 66), box((0.7, 0.9, 0.95), (x, y, z), r=0.08), rod((x, y, z), (x + s * 0.48, y, z), 0.34, 14, r=0.05))
        for i in range(5):
            p.add("steel", (74, 70, 66), box((0.42, 5.2 - i * 0.9, 0.11), (x, y, z + 1.04 - i * 0.11), r=0.02))
        for k in (-1, 1):
            p.add("steel", IRON, beam((x, y + k * 2.55, z + 1.0), (x, y + k * 2.8, floor + 0.05), 0.2, 0.24))


def chassis(p, half, colour, axles, deck=4.4):
    """Frame, wheels, buffers, hooks and brake gear. `half` is half the frame's length."""
    for s in (-1, 1):
        p.add("paint", colour, box((0.36, 2 * half, 0.95), (s * 3.95, 0, deck - 0.5), r=0.03))
        p.add("paint", colour, box((8.3, 0.4, 1.1), (0, s * (half - 0.2), deck - 0.55), r=0.03))
        for x in (-3.1, 3.1):
            y = s * half
            p.add("steel", IRON, box((1.0, 0.12, 1.0), (x, y + s * 0.05, 3.85), r=0.02), rod((x, y, 3.85), (x, y + s * 1.1, 3.85), 0.42, 14), rod((x, y + s * 1.0, 3.85), (x, y + s * 1.75, 3.85), 0.28, 12))
            p.add("steel", (112, 108, 102), rod((x, y + s * 1.72, 3.85), (x, y + s * 1.98, 3.85), 0.8, 20, r=0.06))
        p.add("steel", IRON, box((0.4, 0.9, 0.5), (0, s * (half + 0.4), 3.75), r=0.08), box((0.3, 0.3, 0.9), (0, s * (half + 0.8), 4.05), r=0.08))
        for k in range(3):  # coupling links hanging down
            p.add("steel", (92, 88, 84), box((0.5, 0.18, 0.56), (0, s * (half + 0.55), 3.25 - k * 0.52), r=0.07))
        p.add("rubber", BLACK, tube(curve([(1.3, s * half, 3.5), (1.35, s * (half + 0.7), 3.3), (1.3, s * (half + 0.75), 2.3), (1.0, s * (half + 0.5), 1.9)], 4), 0.11, 6))
        p.add("steel", GREY, box((1.5, 0.8, 0.1), (-3.9, s * (half - 1.4), 2.0)), beam((-4.5, s * (half - 1.4), 2.0), (-4.2, s * (half - 1.4), 3.6), 0.12, 0.4), beam((-3.2, s * (half - 1.4), 2.0), (-3.6, s * (half - 1.4), 3.6), 0.12, 0.4))
    for y in np.linspace(-half + 5, half - 5, 5):
        p.add("steel", IRON, box((7.8, 0.3, 0.6), (0, y, deck - 0.6), r=0))
    for x in (-1.4, 1.4):
        p.add("steel", IRON, box((0.3, 2 * half - 0.6, 0.7), (x, 0, deck - 0.65), r=0))
    p.add("steel", (92, 88, 84), rod((-1.8, -2.4, 2.5), (-1.8, 1.4, 2.5), 0.72, 14, r=0.12), rod((1.7, 0, 2.7), (1.7, 1.6, 2.7), 0.5, 12, r=0.08))
    for s in (-1, 1):
        p.add("paint", YELLOW, beam((s * 4.2, 1.2, 2.5), (s * 4.2, 2.6, 2.9), 0.12, 0.16))
    p.add("steel", IRON, rod((0.4, -half + 4, 2.3), (0.4, half - 4, 2.3), 0.09, 6))
    for y in axles:
        wheelset(p, y)
        axle_guard(p, y, deck - 0.9)


def arc_roof(half_w, edge, top, n=13):
    """Outline (x, z) of a curved wagon roof with a small thickness."""
    a = np.linspace(-1, 1, n)
    z = edge + (top - edge) * np.cos(a * math.pi / 2) ** 0.75
    up = [(half_w * t, q) for t, q in zip(a, z)]
    return up + [(half_w * 0.97 * t, q - 0.18) for t, q in zip(a[::-1], z[::-1])]


@prop("boxcar", "exact")
def boxcar(p):  # closed goods wagon along Y; the door at -X is shut, at +X open
    half, w, z0, z1 = 20.9, 4.55, 4.4, 12.1
    chassis(p, half, (70, 62, 58), (-12.6, 12.6))
    r = rng(5)
    p.add("planks", (128, 112, 92), box((2 * w - 0.1, 2 * half, 0.22), (0, 0, z0 + 0.1), r=0))
    for s in (-1, 1):
        for k in (-1, 1):  # side walls either side of the doorway
            y0, y1 = k * 5.1, k * half
            mid, long = (y0 + y1) / 2, abs(y1 - y0)
            p.add("paint", WAGON, box((0.14, long, z1 - z0), (s * w, mid, (z0 + z1) / 2), r=0))
            p.add("planks", (146, 126, 100), box((0.1, long, z1 - z0 - 0.3), (s * (w - 0.14), mid, (z0 + z1) / 2), r=0))
            for i in range(7):
                p.add("paint", WAGON, box((0.3, 0.34, z1 - z0), (s * (w + 0.14), y0 + (y1 - y0) * i / 6 - k * 0.17 * (i > 0) + k * 0.17 * (i == 0), (z0 + z1) / 2), r=0.03))
            for i in (1, 4):  # vents under the roof
                y = y0 + (y1 - y0) * (i + 0.5) / 6
                p.add("paint", (90, 46, 37), box((0.12, 1.9, 1.3), (s * (w + 0.08), y, 11.0), r=0.02))
                for j in range(4):
                    p.add("paint", (112, 60, 48), box((0.1, 1.75, 0.22), (s * (w + 0.16), y, 10.55 + j * 0.3), rot(y=s * 32), r=0))
        p.add("paint", WAGON, box((0.36, 2 * half, 0.4), (s * (w + 0.1), 0, z1), r=0.04), box((0.36, 2 * half, 0.34), (s * (w + 0.1), 0, z0 + 0.1), r=0.03))
        p.add("steel", IRON, box((0.16, 2 * half - 8, 0.2), (s * 5.02, 0, z1 + 0.02), r=0), box((0.16, 2 * half - 8, 0.14), (s * 5.02, 0, z0 - 0.1), r=0))
        slide = 0 if s < 0 else 9.6  # the door
        for i in range(11):
            p.add("paint", (98, 50, 40), box((0.18 if i % 2 else 0.1, 10.5, 0.7), (s * 4.96, slide, z0 + 0.48 + i * 0.7), r=0.03))
        for y in (-5.15, 0, 5.15):
            p.add("paint", (98, 50, 40), box((0.26, 0.3, 7.6), (s * 4.99, slide + y, (z0 + z1) / 2), r=0.03))
        p.add("steel", GREY, rod((s * 5.14, slide - 4.4, 7.4), (s * 5.14, slide - 4.4, 9.4), 0.07, 6), box((0.12, 1.4, 0.24), (s * 5.12, slide - 4.6, 7.3), r=0.03))
        p.add("paint", (96, 48, 38), box((0.06, 4.9, 1.5), (s * (w + 0.31), s * -12.9, 8.3), r=0), box((0.06, 2.2, 1.5), (s * (w + 0.31), s * -18.3, 6.6), r=0))
        p.add("prints", NONE, sign(f"wagon{0 if s < 0 else 1}", 4.7, 1.34, (s * (w + 0.35), s * -12.9, 8.3), across(s)))
        p.add("prints", NONE, sign("wagon_table", 2.0, 1.36, (s * (w + 0.35), s * -18.3, 6.6), across(s)))
    for k in (-1, 1):  # ends
        p.add("paint", WAGON, slab([(-w, z0), (w, z0)] + [(x, q - 0.1) for x, q in arc_roof(w, z1, 13.6)[:13][::-1]], 0.16, (0, k * half, 0)))
        p.add("planks", (146, 126, 100), box((2 * w - 0.3, 0.1, z1 - z0), (0, k * (half - 0.14), (z0 + z1) / 2), r=0))
        for x in (-2.7, 0, 2.7):
            p.add("paint", WAGON, box((0.36, 0.32, 8.6), (x, k * (half + 0.16), 8.7), r=0.04))
        for i in range(9):  # ladder at one corner
            p.add("steel", GREY, rod((k * 3.4, k * (half + 0.34), 4.9 + i * 0.85), (k * 4.4, k * (half + 0.34), 4.9 + i * 0.85), 0.05, 6))
    p.add("ribbed", (150, 146, 140), slab(arc_roof(5.0, z1 + 0.15, 13.95), 2 * half + 0.6, r=0, angle=40))
    for y in (-14, -7, 0, 7, 14):
        o = [(x, q + 0.05) for x, q in arc_roof(5.02, z1 + 0.15, 13.95)]
        p.add("paint", (142, 138, 132), slab(o, 0.3, (0, y, 0), angle=40))
    # What was left inside.
    for y, z, turn in ((13, 0, 8), (15.5, 0, -20), (14, 1.9, 30)):
        p.add("card", (182, 150, 108), box((2.6, 2.2, 1.85), (-1.6 + r.uniform(-1, 1), y, z0 + 1.15 + z), rot(z=turn), r=0.03))
    p.add("planks", WOOD, beam((2.0, -18, z0 + 0.4), (3.2, -9, z0 + 0.4), 0.7, 0.2), beam((1.0, -17, z0 + 0.6), (3.3, -11, z0 + 0.55), 0.7, 0.2))


@prop("flat_wagon", "exact")
def flat_wagon(p):  # along Y, with stakes and some pipes still on
    half = 19.9
    chassis(p, half, (86, 84, 80), (-12, 12), 4.3)
    r = rng(8)
    for i in range(39):
        c = 104 + int(r.integers(-16, 16))
        if i in (11, 12, 27):
            continue
        p.add("planks", (c + 20, c + 6, c - 12), box((9.2, 0.96, 0.26), (0, -19 + i, 4.32), r=0.03))
    for s in (-1, 1):
        for i, y in enumerate((-17, -11.4, -5.7, 0, 5.7, 11.4, 17)):
            if (i, s) in ((2, 1), (4, -1)):
                continue
            p.add("paint", (86, 84, 80), box((0.4, 0.5, 3.6), (s * 4.75, y, 5.6), rot(y=r.normal(0, 1.5)), r=0.04), box((0.6, 0.9, 0.7), (s * 4.7, y, 4.0), r=0.04))
        p.add("prints", NONE, sign("flat_no", 5.2, 0.74, (s * 4.14, s * -5, 3.84), across(s)))
        p.add("paint", (86, 84, 80), box((9.2, 0.24, 1.0), (0, s * 19.8, 4.9), r=0.03))
    for i, (x, z) in enumerate(((-2.4, 5.15), (-0.9, 5.15), (0.65, 5.15), (-1.6, 6.42), (3.2, 5.15))):
        turn = 0.6 if i == 4 else 0
        prof = [(0.72, -11), (0.72, 11), (0.62, 11), (0.62, -11), (0.72, -11)]
        p.add("rust", (166, 142, 122), lathe(prof, 18, (x, 4.5, z), rot(z=turn) @ rot(x=90)))
    for y in (-4.5, 4.5, 13.5):
        p.add("planks", WOOD, box((8, 0.4, 0.3), (0, y, 4.55), r=0.02))


@prop("tank_wagon", "exact")
def tank_wagon(p):  # along Y
    half, z, rad = 19.9, 8.9, 3.95
    chassis(p, half, (62, 64, 66), (-12.2, 12.2), 4.2)
    tank = (170, 174, 172)
    round_ = lambda q: math.sqrt(rad**2 - (q - z) ** 2)
    p.add("paint", tank, lathe([(0, -18.4), (1.6, -18.3), (3.0, -17.8), (3.7, -17.0), (rad, -16), (rad, 16), (3.7, 17.0), (3.0, 17.8), (1.6, 18.3), (0, 18.4)], 32, (0, 0, z), rot(x=90), angle=30))
    for y in (-16, -8, 8, 16):
        p.add("paint", tank, lathe([(rad, -0.12), (rad + 0.06, -0.12), (rad + 0.06, 0.12), (rad, 0.12)], 32, (0, y, z), rot(x=90)))
    for y in (-13, -4.5, 4.5, 13):  # saddles
        o = [(-4, 4.2), (4, 4.2)] + [(3.96 * math.sin(a), z - 3.96 * math.cos(a)) for a in np.linspace(1.0, -1.0, 11)]
        p.add("paint", (62, 64, 66), slab(o, 0.3, (0, y, 0)))
        p.add("steel", GREY, lathe([(rad + 0.03, -0.25), (rad + 0.09, -0.25), (rad + 0.09, 0.25), (rad + 0.03, 0.25)], 32, (0, y, z), rot(x=90)))
    # Dome, walkway and ladders
    p.add("paint", tank, rod((0, 0, 12.6), (0, 0, 13.6), 1.15, 20, r=0.12))
    p.add("steel", GREY, rod((0, 0, 13.55), (0, 0, 13.75), 1.25, 20, r=0.05))
    for a in np.linspace(0, 2 * math.pi, 8, endpoint=False):
        p.add("steel", CHROME, rod((1.08 * math.cos(a), 1.08 * math.sin(a), 13.7), (1.08 * math.cos(a), 1.08 * math.sin(a), 13.9), 0.1, 6))
    for y in (-7.4, 7.4):
        for x in np.linspace(-1.1, 1.1, 5):
            p.add("steel", GREY, box((0.2, 11.4, 0.1), (x, y, 13.05), r=0))
        for yy in np.linspace(y - 5, y + 5, 5):
            p.add("steel", GREY, box((2.5, 0.14, 0.14), (0, yy, 12.95), r=0))
    for s in (-1, 1):
        x = s * 4.6
        for y in (-0.8, 0.8):
            p.add("steel", GREY, tube([(x, y, 3.4), (x, y, 9.5), (s * 3.3, y, 12.2), (s * 1.3, y, 13.1)], 0.09, 6))
        for i in range(8):
            p.add("steel", GREY, rod((x, -0.8, 3.9 + i * 0.8), (x, 0.8, 3.9 + i * 0.8), 0.06, 6))
        p.add("prints", NONE, wrapped("tank_brand", 9.3, 1.95, s, s * -9.0, z + 0.4, round_))
        p.add("prints", NONE, wrapped("tank_no", 5.0, 0.84, s, s * 7.5, z + 0.4, round_))
        p.add("prints", NONE, sign("tank_plate", 1.5, 1.09, (s * 4.2, s * -16.4, 3.72), across(s)), wrapped("goods3", 1.2, 1.2, s, s * 14.4, z + 0.4, round_))
    # Outlet pipes underneath
    p.add("steel", GREY, tube(curve([(0, 0, 5.2), (0, 0, 3.4), (1.6, 0, 2.9), (4.3, 0, 2.8)], 5), 0.3, 10), rod((4.2, 0, 2.8), (4.8, 0, 2.8), 0.46, 14))
    p.add("paint", RED, tube([(2.6 + 0.55 * math.cos(a), 0.55 * math.sin(a), 3.7) for a in np.linspace(0, 2 * math.pi, 15)], 0.06, 6), rod((2.6, 0, 3.0), (2.6, 0, 3.7), 0.08, 6), box((1.1, 0.1, 0.08), (2.6, 0, 3.7)))


@prop("locomotive", "exact")
def locomotive(p):  # a diesel shunter along Y, long nose to -Y, engine doors open at +X
    paint, frame, half = (134, 44, 33), (54, 56, 58), 23.6
    z0 = 5.0
    # Frame, platform and buffer beams
    p.add("paint", frame, box((9.8, 2 * half, 0.34), (0, 0, z0 - 0.17), r=0.04), box((3.4, 2 * half - 2, 1.0), (0, 0, z0 - 0.8), r=0))
    for s in (-1, 1):
        p.add("paint", RED, box((10, 0.5, 2.0), (0, s * half, 4.3), r=0.05))
        p.add("prints", NONE, sign("stripes", 9.8, 0.6, (0, s * (half + 0.262), 5.0), rot(z=0 if s < 0 else 180)))
        for x in (-3.1, 3.1):
            y = s * (half + 0.2)
            p.add("steel", IRON, rod((x, y, 3.95), (x, y + s * 1.0, 3.95), 0.46, 14), rod((x, y + s * 0.9, 3.95), (x, y + s * 1.7, 3.95), 0.3, 12))
            p.add("steel", (112, 108, 102), rod((x, y + s * 1.66, 3.95), (x, y + s * 1.92, 3.95), 0.84, 20, r=0.06))
        p.add("steel", IRON, box((0.5, 1.1, 0.6), (0, s * (half + 0.6), 3.9), r=0.1), box((0.3, 0.3, 1.0), (0, s * (half + 1.05), 4.2), r=0.08))
        for x in (-4.6, 4.6):  # steps and handrails at the corners
            for i in range(3):
                p.add("steel", GREY, box((1.0, 2.0, 0.12), (x, s * (half - 1.8), 1.4 + i * 1.2)))
            p.add("steel", frame, box((0.12, 0.2, 3.6), (x, s * (half - 0.8), 3.2)), box((0.12, 0.2, 3.6), (x, s * (half - 2.8), 3.2)))
            p.add("paint", YELLOW, tube([(x, s * (half - 3), z0), (x, s * (half - 3), 8.2), (x, s * (half - 0.4), 8.2), (x, s * (half - 0.4), z0)], 0.09, 6))
        p.add("paint", YELLOW, tube([(-4.4, s * (half - 0.3), z0), (-4.4, s * (half - 0.3), 8.2), (-1.4, s * (half - 0.3), 8.2), (-1.4, s * (half - 0.3), z0)], 0.09, 6), tube([(4.4, s * (half - 0.3), z0), (4.4, s * (half - 0.3), 8.2), (1.4, s * (half - 0.3), 8.2), (1.4, s * (half - 0.3), z0)], 0.09, 6))
    # Bogies: two axles each
    for s in (-1, 1):
        mid = s * 14.6
        for k in (-4.0, 4.0):
            wheelset(p, mid + k, 3.6)
        for x in (-3.7, 3.7):
            q = 1 if x > 0 else -1
            p.add("paint", frame, slab([(-6.2, 2.2), (-5.4, 3.5), (5.4, 3.5), (6.2, 2.2), (5.2, 1.7), (2.8, 1.9), (1.6, 2.7), (-1.6, 2.7), (-2.8, 1.9), (-5.2, 1.7)], 0.5, (x, mid, 0), rot(z=90), r=0.05))
            for k in (-4.0, 4.0):
                p.add("steel", (70, 68, 66), box((0.8, 1.2, 1.2), (x + q * 0.2, mid + k, 2.24), r=0.1))
                for t in (-1.05, 1.05):
                    p.add("steel", (96, 92, 86), *[lathe([(0.32, 0), (0.4, 0.09), (0.32, 0.18)], 10, (x + q * 0.2, mid + k + t, 2.55 + j * 0.2)) for j in range(5)])
            p.add("steel", IRON, rod((x + q * 0.3, mid - 1.1, 3.1), (x + q * 0.3, mid + 1.1, 3.1), 0.36, 12))
    # Fuel tank and battery boxes between them
    p.add("paint", frame, box((7.6, 9.2, 2.6), (0, 0, 2.95), r=0.3))
    for s in (-1, 1):
        for y in (-2.4, 2.4):
            p.add("paint", (66, 68, 70), box((0.2, 3.8, 1.9), (s * 3.9, y, 3.0), r=0.05))
    # Long hood: frame with doors, those at +X at the engine open
    y0, y1, w, top = -22.2, 1.2, 3.1, 11.4
    hood = [(-w, z0), (w, z0), (w, top - 0.7), (w - 0.5, top), (-w + 0.5, top), (-w, top - 0.7)]
    shell = [(w, top - 1.2), (w, top - 0.7), (w - 0.5, top), (-w + 0.5, top), (-w, top - 0.7), (-w, z0), (-w + 0.16, z0), (-w + 0.16, top - 0.8), (-w + 0.56, top - 0.18), (w - 0.56, top - 0.18), (w - 0.16, top - 0.8), (w - 0.16, top - 1.2)]
    p.add("paint", paint, slab(shell, 14.4, (0, -8.0, 0), rot(), r=0, angle=30))
    p.add("paint", paint, slab(hood, y1 + 0.8 + 0, (0, 0.2, 0), r=0.04), slab(hood, 7.0, (0, y0 + 3.5, 0), r=0.12))
    for y in np.linspace(y0 + 7.4, -0.9, 6):
        p.add("paint", paint, box((0.24, 0.3, top - z0 - 1), (w - 0.08, y, (top + z0) / 2 - 0.4), r=0.03))
    for i in range(8):  # doors at -X, shut
        y = y0 + 1.6 + i * 2.8
        p.add("paint", (141, 48, 36), box((0.1, 2.6, 4.9), (-w - 0.03, y, z0 + 2.7), r=0.03))
        for j in range(6):
            p.add("paint", (112, 38, 29), box((0.12, 1.9, 0.14), (-w - 0.08, y, z0 + 3.4 + j * 0.28), rot(y=-30), r=0))
        p.add("steel", CHROME, box((0.12, 0.1, 0.5), (-w - 0.1, y + 1.0, z0 + 2.4), r=0.02))
    for i, y in enumerate((-15, -12.2, -9.4, -6.6, -3.8, -1.0)):  # open doors at +X, some gone
        if i in (1, 4):
            continue
        p.add("paint", (141, 48, 36), box((2.5, 0.1, 4.9), (w + 1.22, y, z0 + 2.7), rot(z=[8, 0, -14, 22, 0, 4][i]), r=0.03))
    # The engine inside
    p.add("paint", (92, 108, 100), box((2.9, 11.4, 2.2), (-0.2, -8.2, z0 + 1.6), r=0.12), box((3.6, 11.8, 0.5), (-0.2, -8.2, z0 + 0.4), r=0.05))
    for i in range(6):
        y = -13 + i * 1.9
        for x, t in ((0.75, 24), (-1.15, -24)):
            p.add("paint", (118, 132, 122), box((1.1, 1.5, 1.7), (x, y, z0 + 3.2), rot(y=t), r=0.08))
        p.add("steel", (150, 140, 128), tube(curve([(1.2, y, z0 + 3.7), (1.9, y, z0 + 3.3), (2.0, y, z0 + 2.2), (1.5, y, z0 + 1.4)], 3), 0.1, 6))
    p.add("rust", (150, 126, 108), rod((-0.2, -13.6, z0 + 4.7), (-0.2, -2.6, z0 + 4.7), 0.42, 12))
    p.add("steel", GREY, rod((-0.2, -2.0, z0 + 2.2), (-0.2, -0.6, z0 + 2.2), 1.5, 20))
    p.add("rubber", BLACK, tube(curve([(1.8, -14, z0 + 0.8), (3.4, -13, z0 + 0.5), (4.1, -11, z0 + 0.2), (4.6, -10.6, 3)], 5), 0.09, 6))
    # Nose: grille, lamps, number
    for i in range(11):
        p.add("paint", DARK, box((4.6, 0.12, 0.16), (0, y0 - 0.05, z0 + 1.0 + i * 0.32), rot(x=30), r=0))
    for x in (-2.3, 2.3):
        p.add("paint", DARK, rod((x, y0, z0 + 5.4), (x, y0 - 0.35, z0 + 5.4), 0.44, 16, r=0.04))
        p.add("glass", (214, 220, 220), rod((x, y0 - 0.34, z0 + 5.4), (x, y0 - 0.4, z0 + 5.4), 0.36, 16))
    p.add("prints", NONE, sign("loco_no", 2.6, 0.65, (0, y0 - 0.02, z0 + 5.0)))
    p.add("steel", DARK, rod((0, -11, top - 0.1), (0, -11, top + 1.0), 0.5, 14, end=0.42))
    for y in (-18.6, -5.5):
        p.add("paint", DARK, rod((0, y, top - 0.02), (0, y, top + 0.18), 1.7, 24, r=0.05))
        p.add("steel", GREY, *[beam((-1.6, y + k, top + 0.22), (1.6, y + k, top + 0.22), 0.07, 0.05) for k in (-0.9, -0.45, 0, 0.45, 0.9)])
    # Cab, with glass all round
    c0, c1, cw, ct = 1.2, 10.2, 4.75, 14.2
    for x in (-cw, cw):
        s = 1 if x > 0 else -1
        p.add("paint", paint, box((0.2, 6.2, 4.4), (x, c0 + 3.1, z0 + 2.2), r=0.03), box((0.2, c1 - c0, 0.9), (x, (c0 + c1) / 2, ct - 0.55), r=0.03))
        for y in (c0 + 0.25, c0 + 3.2, c0 + 6.1, c1 - 0.25):
            p.add("paint", paint, box((0.22, 0.5, 4.4), (x, y, z0 + 6.2), r=0.03))
        p.add("glass", (52, 62, 62), box((0.08, 5.6, 3.5), (x, c0 + 3.1, z0 + 6.2), r=0), clear=0.35)
        p.add("paint", paint, box((0.2, 0.5, 4.4), (x, c1 - 0.25, z0 + 2.2), r=0.03))
        p.add("steel", CHROME, rod((x + s * 0.3, c1 - 0.2, z0 + 0.6), (x + s * 0.3, c1 - 0.2, z0 + 6), 0.07, 6), rod((x + s * 0.3, c0 + 6.0, z0 + 0.6), (x + s * 0.3, c0 + 6.0, z0 + 6), 0.07, 6))
        p.add("prints", NONE, sign("loco_no", 4.4, 1.1, (x + s * 0.11, c0 + 3.1, z0 + 2.5), across(s)))
    p.add("paint", CREAM, box((9.72, 6.24, 0.5), (0, c0 + 3.1, z0 + 3.95), r=0.03))
    for y in (c0, c1):
        k = -1 if y == c0 else 1
        p.add("paint", paint, box((2 * cw, 0.2, 4.4 if k < 0 else 4.4), (0, y, z0 + 2.2), r=0.03), box((2 * cw, 0.2, 0.9), (0, y, ct - 0.55), r=0.03))
        for x in (-cw + 0.2, -1.2, 1.2, cw - 0.2):
            p.add("paint", paint, box((0.45, 0.22, 4.4), (x, y, z0 + 6.2), r=0.03))
        for x in (-2.9, 2.9):
            p.add("glass", (52, 62, 62), box((3.0, 0.08, 3.5), (x, y, z0 + 6.2), r=0), clear=0.35)
        p.add("paint", paint, box((2.4, 0.12, 3.8), (0, y, z0 + 6.2), r=0))
    p.add("paint", (96, 98, 98), slab(arc_roof(5.2, ct - 0.3, 15.0), c1 - c0 + 1.2, (0, (c0 + c1) / 2, 0), angle=40))
    p.add("planks", (86, 76, 66), box((9.2, 8.8, 0.1), (0, (c0 + c1) / 2, z0 + 0.06), r=0))
    p.add("paint", (120, 134, 126), box((5.2, 1.6, 3.2), (0, c0 + 1.2, z0 + 1.6), r=0.06), box((5.2, 1.5, 0.2), (0, c0 + 1.3, z0 + 3.4), rot(x=16)))
    for i in range(5):
        p.add("prints", NONE, sign(f"dial{i}", 0.7, 0.7, (-1.8 + i * 0.9, c0 + 2.01, z0 + 2.7), rot(z=180)))
    for x in (-3.2, 3.2):
        p.add("cloth", (54, 52, 50), box((1.7, 1.6, 0.4), (x, c0 + 4.6, z0 + 2.0), r=0.1), box((1.7, 0.4, 1.8), (x, c0 + 5.5, z0 + 3.0), rot(x=-8), r=0.1))
        p.add("steel", GREY, rod((x, c0 + 4.6, z0), (x, c0 + 4.6, z0 + 1.8), 0.14, 8))
    # Short hood behind the cab
    p.add("paint", paint, slab([(-w, z0), (w, z0), (w, 9.3), (w - 0.5, 9.9), (-w + 0.5, 9.9), (-w, 9.3)], 11.4, (0, c1 + 5.7, 0), r=0.12))
    for s in (-1, 1):
        for i in range(4):
            y = c1 + 1.7 + i * 2.7
            p.add("paint", (141, 48, 36), box((0.1, 2.5, 3.5), (s * (w + 0.03), y, z0 + 2.0), r=0.03))
            p.add("steel", CHROME, box((0.12, 0.1, 0.5), (s * (w + 0.1), y + 0.95, z0 + 2.0), r=0.02))
    for x in (-2.3, 2.3):
        p.add("paint", DARK, rod((x, c1 + 11.4, 8.8), (x, c1 + 11.75, 8.8), 0.44, 16, r=0.04))
        p.add("glass", (150, 40, 34), rod((x, c1 + 11.74, 8.8), (x, c1 + 11.8, 8.8), 0.36, 16))


@prop("loose_wheels", "exact")
def loose_wheels(p):  # two wheelsets off a wagon, standing on the ground, axles along X
    for y in (-2.1, 2.1):
        part = Prop("part")
        wheelset(part, 0)
        for (surface, colour, *_), shapes in part.parts.items():
            p.add(surface, colour, *[s.move((0.2 * y, y, -RAIL + 0.16)) for s in shapes])
    for x in (-2.6, 2.6):
        p.add("planks", WOOD, *[beam((x, y - 0.6, 0.12), (x, y + 0.6, 0.12), 0.9, 0.24) for y in (-4.1, 0, 4.1)])


@prop("signal_light", "hull")
def signal_light(p):  # lamps face -Y
    p.add("concrete", (172, 170, 164), box((1.6, 1.6, 0.8), (0, 0, 0.4), r=0.06))
    p.add("steel", GREY, rod((0, 0.3, 0.7), (0, 0.3, 15.4), 0.24, 12))
    p.add("paint", BLACK, box((1.7, 0.3, 4.6), (0, 0, 13.6), r=0.1))
    p.add("paint", WHITE, box((0.9, 0.1, 2.6), (0, 0.02, 9.4), r=0.02))
    p.add("paint", RED, box((0.9, 0.12, 0.7), (0, 0.015, 9.4), r=0.02))
    for z, c, on in ((15, (60, 90, 66), False), (13.7, (120, 96, 40), False), (12.4, (255, 74, 48), True)):
        p.add("glow" if on else "glass", c, rod((0, -0.14, z), (0, -0.2, z), 0.44, 18), glow=on)
        hood = [(0.56 * math.cos(a), 0.56 * math.sin(a)) for a in np.linspace(-0.3, math.pi + 0.3, 13)]
        p.add("paint", BLACK, slab(hood + [(x * 0.9, q * 0.9) for x, q in hood[::-1]], 0.8, (0, -0.5, z)))
    p.add("steel", GREY, *[rod((0.24, 0.3, 1.6 + i * 0.95), (0.95, 0.3, 1.6 + i * 0.95), 0.05, 6) for i in range(14)], rod((0.95, 0.3, 1.2), (0.95, 0.3, 14.6), 0.06, 6))


@prop("flood_mast", "hull")
def flood_mast(p):  # 40 high, lamps to -Y and +Y
    p.add("concrete", (172, 170, 164), box((3, 3, 1.0), (0, 0, 0.5), r=0.08))
    for x in (-0.8, 0.8):
        for y in (-0.8, 0.8):
            p.add("steel", GREY, beam((x * 1.3, y * 1.3, 0.9), (x * 0.6, y * 0.6, 38), 0.24, 0.24))
    for i in range(12):
        z = 1.4 + i * 3.05
        k, q = 1.02 - 0.55 * z / 38, 1.02 - 0.55 * (z + 3.05) / 38
        for a, b in (((-k, -k), (q, -q)), ((k, -k), (q, q)), ((k, k), (-q, q)), ((-k, k), (-q, -q))):
            p.add("steel", GREY, beam((*a, z), (*b, z + 3.05), 0.1, 0.1))
    p.add("steel", GREY, box((9, 2.4, 0.2), (0, 0, 38), r=0.02), *[tube([(-4.4, y, 38), (-4.4, y, 41), (4.4, y, 41), (4.4, y, 38)], 0.08, 6) for y in (-1.15, 1.15)])
    for y in (-1.2, 1.2):
        s = 1 if y > 0 else -1
        for x in (-3.4, -1.1, 1.1, 3.4):
            t = rot(x=s * 32)
            p.add("paint", DARK, box((1.7, 0.8, 1.4), (x, y + s * 0.4, 39.8), t, r=0.08))
            p.add("glow", (255, 238, 206), box((1.4, 0.06, 1.1), np.add((x, y + s * 0.4, 39.8), t @ np.array((0, s * 0.42, 0))), t, r=0.02), glow=True)
    p.add("paint", (120, 128, 126), box((1.6, 0.8, 2.4), (0, -1.4, 3.4), r=0.05))
    p.add("prints", NONE, sign("warn_bolt", 0.8, 0.8, (0, -1.812, 3.6)))


@prop("point_lever", "hull")
def point_lever(p):  # hand lever beside a set of points
    p.add("planks", (92, 76, 62), box((3.4, 1.4, 0.4), (0, 0, 0.2), r=0.05))
    p.add("steel", IRON, box((1.4, 0.7, 0.7), (0, 0, 0.7), r=0.08), rod((0, 0, 0.8), (0.9, 0, 3.6), 0.09, 8))
    p.add("paint", (190, 190, 184), rod((-1.0, 0, 0.8), (-0.5, 0, 1.2), 0.42, 16, r=0.08))
    p.add("paint", YELLOW, rod((0.72, 0, 3.05), (0.98, 0, 3.86), 0.13, 10, r=0.04))


@prop("cable_reel", "hull")
def cable_reel(p):  # wooden drum lying on its rim, axle along X
    for x in (-1.7, 1.7):
        p.add("planks", (168, 150, 122), rod((x - 0.14, 0, 2.9), (x + 0.14, 0, 2.9), 2.9, 28))
        p.add("steel", IRON, rod((x - 0.17, 0, 2.9), (x + 0.17, 0, 2.9), 0.36, 12))
        for a in np.linspace(0, 2 * math.pi, 6, endpoint=False):
            p.add("steel", IRON, rod((x - 0.18, 1.5 * math.cos(a), 2.9 + 1.5 * math.sin(a)), (x + 0.18, 1.5 * math.cos(a), 2.9 + 1.5 * math.sin(a)), 0.09, 6))
    ribs = []
    for i in range(12):
        x = -1.54 + i * 0.28
        ribs += [(1.98, x), (2.1, x + 0.07), (2.1, x + 0.2), (1.98, x + 0.27)]
    p.add("rubber", (42, 42, 44), lathe([(0, -1.55), *ribs, (0, 1.83)], 26, (0, 0, 2.9), rot(y=90)))
    p.add("rubber", (42, 42, 44), tube(curve([(0.6, -2.0, 2.4), (0.7, -2.3, 1.2), (1.0, -3.0, 0.14), (2.2, -3.9, 0.12)], 5), 0.12, 6))
    for y in (-1.5, 1.5):
        p.add("planks", WOOD, slab([(-0.5, 0), (0.5, 0), (0.5 if y < 0 else -0.5, 0.7)], 3.8, (0, y * 1.05, 0), rot(z=90)))


@prop("truss", "none")
def truss(p):  # 20 studs of roof truss along X, its top at the origin
    c = (126, 134, 136)
    for z in (-0.2, -3.0):
        p.add("paint", c, box((20, 0.6, 0.12), (0, 0, z), r=0), box((20, 0.12, 0.5), (0, 0, z - 0.24 if z < -1 else z - 0.3), r=0))
    for i in range(5):
        x = -10 + i * 4
        p.add("paint", c, beam((x, 0, -2.9), (x + 2, 0, -0.4), 0.2, 0.2, r=0), beam((x + 2, 0, -0.4), (x + 4, 0, -2.9), 0.2, 0.2, r=0))
        p.add("paint", c, box((1.0, 0.08, 0.7), (x + 2, 0, -0.6), r=0))


def bay(p, on):
    tilt = rot() if on else rot(x=14, y=6)
    q = lambda *v: tilt @ np.array(v, float)
    p.add("steel", GREY, rod((0, 0, 0), q(0, 0, -0.9) if on else (0, 0, -0.5), 0.06, 6))
    if not on:
        p.add("rubber", BLACK, tube(curve([(0, 0, -0.4), (0.5, 0, -1.0), (0.2, 0.2, -1.4)], 4), 0.05, 5))
    drop = np.array((0, 0, 0 if on else -0.7))
    p.add("paint", (92, 112, 104), rod(q(0, 0, -0.5) + drop, q(0, 0, -1.3) + drop, 0.42, 14, r=0.06))
    p.add("paint", (92, 112, 104), lathe([(0.3, 0), (0.55, -0.15), (1.5, -0.95), (1.62, -1.2), (1.56, -1.2), (1.42, -0.98), (0.3, -0.12)], 20, q(0, 0, -1.2) + drop, tilt))
    p.add("glow" if on else "glass", (255, 238, 206) if on else (120, 124, 122), lathe([(0, -0.95), (0.6, -0.85), (0.8, -0.6), (0.4, -0.2), (0, -0.2)], 14, q(0, 0, -1.2) + drop, tilt), glow=on)


@prop("bay_lamp", "none")
def bay_lamp(p):  # hangs from the origin, 2.4 down
    bay(p, True)


@prop("bay_lamp_dead", "none")
def bay_lamp_dead(p):
    bay(p, False)


@prop("skylight", "exact")
def skylight(p):  # 20 by 6, sits over a hole in a flat roof; long side along X
    c = (150, 156, 156)
    for y in (-2.9, 2.9):
        p.add("steel", c, box((20, 0.3, 1.2), (0, y, 0.2), r=0.02))
    for x in (-9.85, 9.85):
        p.add("steel", c, slab([(-3, -0.4), (3, -0.4), (3, 0.8), (0, 2.1), (-3, 0.8)], 0.3, (x, 0, 0), rot(z=90)))
    p.add("steel", c, box((20, 0.24, 0.24), (0, 0, 2.06), r=0.02))
    for i in range(9):
        x = -9.7 + i * 2.425
        for s in (-1, 1):
            p.add("steel", c, beam((x, s * 2.95, 0.82), (x, 0, 2.1), 0.14, 0.12, r=0))
            if i < 8 and (i, s) not in ((2, 1), (6, -1)):  # two panes are gone
                p.add("glass", (52, 62, 62), beam((x + 1.21, s * 2.95, 0.8), (x + 1.21, 0, 2.06), 2.3, 0.05, r=0), clear=0.35)


@prop("tunnel_portal", "exact")
def tunnel_portal(p):  # stone arch over the line, opening 27 wide and 18 high, face at -Y
    stone, half, spring, inner = (168, 162, 150), 13.5, 8.0, 10.0
    a = np.linspace(0, math.pi, 25)
    arch = [(half * math.cos(t), spring + inner * math.sin(t)) for t in a]
    face = [(21, 0), (21, 26), (-21, 26), (-21, 0), (-half, 0)] + arch[::-1] + [(half, 0)]
    p.add("concrete", stone, slab(face, 4.0, (0, 1.0, 0)))
    n = 19  # wedge stones round the arch
    for i in range(n):
        t0, t1 = math.pi * i / n + 0.008, math.pi * (i + 1) / n - 0.008
        k = 1.26 if i == n // 2 else 1.17
        o = [(half * q * math.cos(t), spring + inner * (q + (q - 1) * 0.35) * math.sin(t)) for q, t in ((1.0, t0), (k, t0), (k, t1), (1.0, t1))]
        p.add("concrete", (184, 178, 166) if i % 2 else (176, 170, 158), slab(o, 0.5, (0, -1.15, 0), r=0.04))
    for s in (-1, 1):
        for i in range(4):
            p.add("concrete", (184, 178, 166) if i % 2 else (176, 170, 158), box((2.4 + (i % 2) * 0.6, 0.5, 1.9), (s * (half + 1.2 + (i % 2) * 0.3), -1.15, 1.0 + i * 2.0), r=0.05))
    p.add("concrete", (184, 178, 166), box((43, 5.0, 1.2), (0, 0.8, 26.4), r=0.08), box((42.6, 0.6, 0.7), (0, -1.1, 23.6), r=0.06))
    p.add("prints", NONE, sign("stripes", 4.8, 1.2, (-half - 0.9, -1.42, 4.4), rot(y=90)), sign("stripes", 4.8, 1.2, (half + 0.9, -1.42, 4.4), rot(y=-90)))


@prop("wall_pipes", "none")
def wall_pipes(p):  # 24 studs along X on a wall at +Y, origin at their middle
    for z, r, c in ((0.9, 0.34, (150, 152, 146)), (0, 0.24, (134, 60, 46)), (-0.62, 0.16, (170, 150, 78)), (-1.05, 0.12, GREY)):
        p.add("paint", c, rod((-12, -0.6, z), (12, -0.6, z), r, 12))
        for x in (-6, 6):
            p.add("steel", GREY, rod((x - 0.16, -0.6, z), (x + 0.16, -0.6, z), r + 0.09, 12))
    for x in (-9, 0, 9):
        p.add("steel", IRON, box((0.24, 0.16, 2.9), (x, -0.1, 0), r=0), box((0.24, 0.9, 0.16), (x, -0.5, 1.36), r=0), box((0.24, 0.9, 0.16), (x, -0.5, -1.3), r=0))


@prop("yard_board", "box")
def yard_board(p):
    for x in (-6.2, 6.2):
        p.add("steel", GREY, rod((x, 0.2, 0), (x, 0.2, 8.8), 0.2, 10))
    p.add("paint", (32, 52, 74), box((15.2, 0.2, 2.8), (0, 0, 7.2), r=0.04))
    p.add("prints", NONE, sign("yard_board", 15, 2.57, (0, -0.105, 7.2)))


@prop("tunnel_board", "none")
def tunnel_board(p):  # on a wall at +Y, origin at its middle
    p.add("paint", YELLOW, box((8.2, 0.16, 1.9), (0, -0.08, 0), r=0.02))
    p.add("prints", NONE, sign("tunnel_board", 8, 1.7, (0, -0.165, 0)))


def shed_number(i):
    @prop(f"shed_{i}", "none")
    def number(p):  # painted on a wall at +Y, 6 high
        p.add("prints", NONE, sign(f"shed{i}", 5.3, 6, (0, -0.03, 0)))


for number in range(1, 7):
    shed_number(number)


# --- Lorries and the forklift --------------------------------------------------


def big_wheel(p, x, y, r=1.75, double=False, hub=(150, 60, 44)):
    s = 1 if x > 0 else -1
    turn = rot(y=90 * s)
    k = r / 1.75
    prof = [(1.02, 0.1), (1.1, 0.42), (1.55, 0.5), (1.68, 0.44), (1.75, 0.3), (1.75, -0.3), (1.68, -0.44), (1.1, -0.44), (1.02, -0.3)]
    for d in ((0, -1.0) if double else (0,)):
        p.add("rubber", (40, 40, 41), lathe([(a * k, b) for a, b in prof], 26, (x + s * d, y, r), turn, angle=40))
    dish = [(0, 0.3), (0.3, 0.3), (0.36, 0.14), (0.62, 0.02), (0.92, 0.12), (1.04, 0.34), (1.04, 0.0)] if not double else [(0, 0.42), (0.34, 0.42), (0.4, 0.0), (0.62, -0.2), (0.92, -0.2), (1.04, 0.3), (1.04, 0.0)]
    p.add("paint", hub, lathe([(a * k, b) for a, b in dish], 22, (x, y, r), turn))
    for i in range(8):
        a = i * math.pi / 4
        c = (x + s * (0.02 if not double else -0.16), y + 0.68 * k * math.cos(a), r + 0.68 * k * math.sin(a))
        p.add("steel", GREY, rod(c, np.add(c, (s * 0.14, 0, 0)), 0.09, 6))


def lorry(p, half, colour, rear):
    """Chassis and a square cab over the engine, nose at y = -half. 8.4 wide."""
    y0, w = -half, 4.1
    frame = (46, 48, 50)
    for x in (-1.5, 1.5):
        p.add("paint", frame, box((0.4, 2 * half - 2.4, 0.8), (x, 0.8, 3.0), r=0.03))
    for y in np.linspace(y0 + 7, half - 1, 5):
        p.add("paint", frame, box((3, 0.4, 0.6), (0, y, 3.0), r=0))
    front = y0 + 4.6
    for x in (-3.4, 3.4):
        big_wheel(p, x, front)
        for y in rear:
            big_wheel(p, x, y, double=True)
    for y in (front, *rear):
        p.add("steel", IRON, rod((-3.2, y, 1.75), (3.2, y, 1.75), 0.3, 10))
    p.add("steel", IRON, rod((0, front + 2, 2.4), (0, rear[0], 1.9), 0.2, 10), lathe([(0, -0.8), (0.7, -0.5), (0.8, 0), (0.7, 0.5), (0, 0.8)], 14, (0, rear[0], 1.8), rot(x=90)))
    # Cab: a shell cut round the wheel arch
    z0, z1, d = 2.2, 8.9, 6.6
    arch = [(front - y0 + 2.1 * math.cos(a), 1.75 + 2.1 * math.sin(a)) for a in np.linspace(math.pi - 0.2, 0.2, 9)]
    low = [(0.25, 5.6), (0.0, 5.0), (0.0, z0), *arch, (d, 2.2), (d, 5.6)]
    for x in (-w + 0.1, w - 0.1):
        p.add("paint", colour, slab(low, 0.2, (x, y0, 0), rot(z=90), r=0.04))
    p.add("paint", colour, box((2 * w, 0.24, 2.5), (0, y0 + 0.08, 4.35), r=0.08), box((2 * w, 0.2, 6.5), (0, y0 + d, 5.6), r=0.05), box((2 * w - 0.2, d - 0.2, 0.2), (0, y0 + d / 2, 3.9), r=0))
    # Pillars, roof and glass
    lean = 0.75
    for x in (-w + 0.16, w - 0.16):
        s = 1 if x > 0 else -1
        for a, b, wide in (((0.15), lean, 0.34), (3.9, 3.9, 0.26), (d - 0.3, d - 0.3, 0.6)):
            p.add("paint", colour, beam((x, y0 + a, 5.5), (x - s * 0.1, y0 + b, 8.3), 0.2, wide, up=(0, 1, 0)))
        p.add("glass", (52, 62, 62), slab([(0.3, 5.6), (lean + 0.1, 8.25), (d - 0.5, 8.25), (d - 0.5, 5.6)], 0.06, (x - s * 0.02, y0, 0), rot(z=90)), clear=0.35)
        p.add("rubber", BLACK, box((0.05, 0.06, 5.4), (x + s * 0.13, y0 + 4.05, 5.6), r=0), box((0.05, 0.06, 2.2), (x + s * 0.13, y0 + 0.7, 5.0), r=0))
        p.add("paint", BLACK, box((0.14, 0.7, 0.16), (x + s * 0.18, y0 + 3.3, 5.1), r=0.03))
        # Mirror arm, step
        p.add("rubber", BLACK, tube([(x, y0 + 0.4, 7.6), (x + s * 0.6, y0 + 0.1, 7.5), (x + s * 0.6, y0 + 0.1, 5.9), (x, y0 + 0.4, 5.8)], 0.05, 6), box((0.12, 0.6, 1.3), (x + s * 0.6, y0 + 0.05, 6.7), r=0.04))
        p.add("paint", frame, box((0.9, 1.4, 0.2), (x - s * 0.3, y0 + 1.6, 1.7), r=0.03))
    p.add("glass", (52, 62, 62), beam((0, y0 + 0.2, 5.65), (0, y0 + lean, 8.3), 2 * w - 0.7, 0.07, r=0, up=(0, -1, 0)), clear=0.35)
    p.add("rubber", BLACK, box((0.12, 0.12, 2.7), (0, y0 + 0.46, 6.95), rot(x=-11.5), r=0))
    p.add("paint", colour, loft([[(-w + 0.1, y0 + lean - 0.25, 8.2), (w - 0.1, y0 + lean - 0.25, 8.2), (w - 0.1, y0 + d + 0.08, 8.2), (-w + 0.1, y0 + d + 0.08, 8.2)],
                                  [(-w + 0.12, y0 + lean - 0.2, 8.6), (w - 0.12, y0 + lean - 0.2, 8.6), (w - 0.12, y0 + d, 8.6), (-w + 0.12, y0 + d, 8.6)],
                                  [(-w + 0.8, y0 + lean + 0.5, z1), (w - 0.8, y0 + lean + 0.5, z1), (w - 0.8, y0 + d - 0.4, z1), (-w + 0.8, y0 + d - 0.4, z1)]], angle=45))
    # Face: grille, lamps, bumper
    p.add("paint", DARK, box((4.6, 0.12, 1.5), (0, y0 - 0.06, 4.0), r=0.04))
    for i in range(5):
        p.add("steel", GREY, box((4.4, 0.1, 0.09), (0, y0 - 0.14, 3.45 + i * 0.28), r=0.02))
    p.add("paint", (190, 190, 184), box((8.6, 0.5, 0.9), (0, y0 - 0.2, 2.35), r=0.08))
    for x in (-3.1, 3.1):
        p.add("steel", CHROME, rod((x, y0, 3.9), (x, y0 - 0.16, 3.9), 0.62, 20, r=0.03))
        p.add("glass", (218, 222, 220), lathe([(0.52, 0), (0.36, 0.08), (0, 0.12)], 20, (x, y0 - 0.16, 3.9), rot(x=90)))
        p.add("glass", (206, 112, 36), box((0.5, 0.12, 0.34), (x, y0 - 0.06, 4.95), r=0.04))
        p.add("rubber", BLACK, beam((x * 0.55 - 0.9, y0 + 0.2, 5.8), (x * 0.55 + 0.8, y0 + 0.36, 6.7), 0.06, 0.06))
    p.add("prints", NONE, sign("lorry_plate", 1.9, 0.475, (0, y0 - 0.46, 2.35)))
    # Inside: seats, wheel, dash
    p.add("plastic", DARK, box((7.4, 1.0, 0.8), (0, y0 + 1.0, 5.4), r=0.1))
    p.add("rubber", BLACK, tube([(-2.1 + 0.85 * math.cos(a), y0 + 1.95 + 0.4 * math.sin(a), 6.0 + 0.6 * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 17)], 0.07, 6))
    for x in (-2.1, 1.6):
        wide = 2 if x < 0 else 3.4
        p.add("cloth", (78, 70, 60), box((wide, 1.8, 0.6), (x, y0 + 4.4, 4.9), r=0.12), box((wide, 0.5, 2.6), (x, y0 + 5.6, 6.1), rot(x=-8), r=0.14))
    # Tank, battery box, spare wheel, tail
    p.add("steel", (160, 164, 164), rod((3.2, front + 3.2, 2.5), (3.2, front + 6.8, 2.5), 0.85, 16, r=0.08))
    p.add("paint", frame, box((1.4, 2.6, 1.3), (-3.2, front + 4.6, 2.5), r=0.05), box((8.4, 0.3, 0.6), (0, half - 0.25, 2.2), r=0.04))
    for x in (-3.4, 3.4):
        p.add("glass", (150, 26, 22), box((1.2, 0.14, 0.5), (x, half - 0.06, 2.9), r=0.04))
        p.add("rubber", BLACK, box((1.9, 0.08, 1.8), (x, rear[-1] + 2.3, 1.7), r=0))


@prop("truck_box", "exact")
def truck_box(p):  # nose to -Y, one rear door open
    lorry(p, 14, (72, 96, 116), (8.2,))
    y0, y1, z0, z1, w = -6.6, 13.9, 3.6, 11.9, 4.4
    c, mid = (206, 210, 206), (y0 + y1) / 2
    p.add("planks", (124, 108, 88), box((2 * w, y1 - y0, 0.3), (0, mid, z0 + 0.1), r=0))
    for s in (-1, 1):
        p.add("paint", c, box((0.16, y1 - y0, z1 - z0), (s * w, mid, (z0 + z1) / 2), r=0.02))
        for z in (z0 + 0.1, z1):
            p.add("steel", GREY, box((0.3, y1 - y0 + 0.2, 0.34), (s * w, mid, z), r=0.04))
        for y in (y0, y1):
            p.add("steel", GREY, box((0.34, 0.34, z1 - z0), (s * w, y, (z0 + z1) / 2), r=0.05))
        p.add("prints", NONE, sign("lorry_side", 17.2, 4.2, (s * (w + 0.09), mid, 8.0), across(s)))
        p.add("steel", GREY, *[box((0.1, 0.16, z1 - z0), (s * (w - 0.12), y, (z0 + z1) / 2), r=0) for y in np.linspace(y0 + 2, y1 - 2, 7)])
    p.add("paint", c, box((2 * w, 0.16, z1 - z0), (0, y0, (z0 + z1) / 2), r=0.02), box((2 * w, y1 - y0, 0.14), (0, mid, z1 + 0.03), r=0.02))
    shut, open_ = box((4.2, 0.16, 7.7), (-2.12, y1 + 0.02, 7.7), r=0.03), box((4.2, 0.16, 7.7), (2.1, 0, 0), r=0.03)
    p.add("paint", c, shut, open_.move((w, y1 - 0.02, 7.7), rot(z=-62) @ rot(z=180) @ rot(z=180)))
    for x in (-3.4, -0.8):
        p.add("steel", CHROME, rod((x, y1 + 0.2, 4.0), (x, y1 + 0.2, 11.4), 0.07, 6), box((0.9, 0.1, 0.16), (x + 0.3, y1 + 0.24, 7.0), r=0.02))
    for at, size, t in (((-2.6, 9, 4.9), (2.4, 2.4, 2.2), 6), ((-2.4, 9.2, 7.0), (2.0, 2.0, 1.8), -14), ((1.6, 4, 5.0), (2.6, 3, 2.4), 12)):
        p.add("card", (184, 152, 110), box(size, at, rot(z=t), r=0.03))


@prop("truck_tanker", "exact")
def truck_tanker(p):  # nose to -Y
    lorry(p, 17, (176, 170, 146), (6.6, 11.0))
    z, y0, y1 = 7.5, -9.4, 16.2
    c = (188, 182, 158)
    ring = lambda k, y, a: [(4.15 * k * math.copysign(abs(math.cos(t)) ** 0.75, math.cos(t)), y, z + 3.2 * k * math.copysign(abs(math.sin(t)) ** 0.75, math.sin(t))) for t in np.linspace(0, 2 * math.pi, 28, endpoint=False)]
    p.add("paint", c, loft([ring(k, y, 0) for k, y in ((0.86, y0), (0.97, y0 + 0.3), (1, y0 + 0.8), (1, y1 - 0.8), (0.97, y1 - 0.3), (0.86, y1))], angle=32))
    for y in np.linspace(y0 + 4, y1 - 4, 4):
        p.add("steel", GREY, loft([ring(1.012, y - 0.2, 0), ring(1.012, y + 0.2, 0)], close=False))
        p.add("paint", (46, 48, 50), box((5.2, 0.6, 1.4), (0, y, 3.9), r=0.03))
    for y in (-3.4, 3.4, 10.2):
        p.add("steel", GREY, rod((0, y, 10.5), (0, y, 11.2), 0.9, 18, r=0.06), box((0.4, 1.3, 0.12), (0, y, 11.25)))
    for x in (-1.7, 1.7):
        p.add("steel", GREY, box((0.8, y1 - y0 - 2, 0.1), (x, (y0 + y1) / 2, 10.72), r=0), rod((x * 1.35, y0 + 2, 11.7), (x * 1.35, y1 - 1, 11.7), 0.06, 6))
        for y in np.linspace(y0 + 2, y1 - 1, 5):
            p.add("steel", GREY, rod((x * 1.35, y, 10.5), (x * 1.35, y, 11.7), 0.05, 6))
    for s in (-1, 1):
        p.add("prints", NONE, wrapped("fuel_side", 11, 1.88, s, 3.4, z + 0.3, lambda q: 4.15 * (1 - abs((q - z) / 3.2) ** (8 / 3)) ** 0.375))
        p.add("steel", GREY, rod((s * 3.9, y0 + 2, 4.3), (s * 3.9, y1 - 1, 4.3), 0.42, 12))
    for x in (0.9, 2.3):
        p.add("steel", GREY, rod((x, y1 + 0.25, 5), (x, y1 + 0.25, 10.8), 0.07, 6))
    for i in range(7):
        p.add("steel", GREY, rod((0.9, y1 + 0.25, 5.2 + i * 0.85), (2.3, y1 + 0.25, 5.2 + i * 0.85), 0.05, 6))
    p.add("prints", NONE, sign("tank_plate", 1.6, 1.16, (-1.6, y1 + 0.02, 7.4), rot(z=180)), sign("goods3", 1.3, 1.3, (-1.6, y1 + 0.02, 5.9), rot(z=180)))


@prop("forklift", "exact")
def forklift(p):  # forks to -Y
    c = (206, 142, 36)
    p.add("paint", c, slab([(-1.6, 1.0), (4.6, 1.0), (4.9, 1.7), (4.9, 3.6), (4.4, 4.0), (1.4, 4.0), (0.9, 2.6), (-1.0, 2.6), (-1.6, 3.2)], 3.7, (0, 0, 0), rot(z=90), r=0.14))
    p.add("paint", DARK, box((3.9, 1.0, 1.9), (0, 4.6, 2.2), r=0.2), box((3.9, 1.9, 0.14), (0, -0.05, 2.64)))
    for x, y, r in ((-1.9, -1.2, 1.15), (1.9, -1.2, 1.15), (-1.8, 3.5, 0.92), (1.8, 3.5, 0.92)):
        big_wheel(p, x, y, r, hub=(196, 190, 178))
    for x in (-1.65, 1.65):  # overhead guard
        p.add("paint", DARK, tube([(x, -1.7, 2.6), (x, -1.2, 7.7), (x, 2.6, 7.8), (x, 4.2, 3.9)], 0.14, 8))
        # Mast rails
        p.add("paint", (60, 62, 62), box((0.34, 0.5, 7.4), (x * 0.75, -2.5, 4.1), r=0.03), box((0.24, 0.36, 6.8), (x * 0.56, -2.7, 4.4), r=0.03))
        p.add("steel", GREY, slab([(-6.0, 0.36), (-5.9, 0.5), (-3.1, 0.6), (-3.1, 2.6), (-2.85, 2.6), (-2.85, 0.34)], 0.46, (x * 0.62, 0.3, 0), rot(z=90), r=0.03))
        p.add("steel", CHROME, rod((x * 0.32, -2.5, 1.0), (x * 0.32, -2.5, 6.6), 0.13, 10))
    for i in range(7):
        p.add("paint", DARK, box((3.3, 0.16, 0.12), (0, -1.0 + i * 0.58, 7.8), r=0.02))
    for z in (1.0, 4.6, 7.7):
        p.add("paint", (60, 62, 62), box((2.7, 0.24, 0.4), (0, -2.35, z), r=0.03))
    for z in (0.9, 2.3):
        p.add("paint", DARK, box((3.3, 0.24, 0.4), (0, -2.72, z), r=0.03))
    p.add("cloth", (44, 44, 46), box((1.8, 1.7, 0.4), (0, 2.0, 4.2), r=0.1), box((1.8, 0.4, 1.7), (0, 2.95, 5.0), rot(x=-8), r=0.1))
    p.add("rubber", BLACK, tube([(0.6 * math.cos(a), 0.35 + 0.25 * math.sin(a), 4.4 + 0.5 * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 15)], 0.06, 6), rod((0, -0.5, 2.6), (0, 0.3, 4.4), 0.1, 8))
    p.add("paint", c, box((3.0, 0.5, 1.5), (0, -1.0, 3.3), r=0.08))
    for x in (-0.5, -0.2, 0.1):
        p.add("steel", CHROME, rod((x + 1.2, -0.6, 3.8), (x + 1.2, -0.4, 4.7), 0.04, 6))
        p.add("plastic", BLACK, lathe([(0, -0.1), (0.1, 0), (0, 0.1)], 8, (x + 1.2, -0.38, 4.74)))
    p.add("steel", GREY, rod((1.3, 4.0, 3.9), (1.3, 4.0, 5.2), 0.14, 10))
    for s in (-1, 1):
        p.add("prints", NONE, sign("forklift", 2.6, 0.69, (s * 1.87, 1.9, 3.1), across(s)))


# --- Goods and stores ------------------------------------------------------------


def pallet_shape(p, at, w=4.6, d=4.6, seed=0):
    x, y, z = at
    c = (174, 154, 124)
    for k in (-1, 0, 1):
        p.add("planks", c, box((0.4, d, 0.12), (x + k * (w / 2 - 0.2), y, z + 0.06), r=0.01), box((0.5, d, 0.36), (x + k * (w / 2 - 0.25), y, z + 0.3), r=0.01))
    for i in range(7):
        p.add("planks", c, box((w, 0.5, 0.12), (x, y - d / 2 + 0.25 + i * (d - 0.5) / 6, z + 0.54), r=0.01))


def drum(p, at, colour, mark=None, turn=0):
    prof = [(0, 0.05), (0.95, 0.05), (1.0, 0), (1.03, 0.06), (0.98, 0.12), (0.98, 1.2), (1.04, 1.26), (0.98, 1.32), (0.98, 2.25), (1.04, 2.31), (0.98, 2.37), (0.98, 3.44), (1.03, 3.5), (1.0, 3.56), (0.95, 3.5), (0, 3.5)]
    at = np.asarray(at, float)
    p.add("paint", colour, lathe(prof, 20, at, angle=60))
    p.add("steel", GREY, rod(at + (0.55, 0, 3.5), at + (0.55, 0, 3.58), 0.16, 8))
    if mark:
        t = rot(z=turn)
        p.add("prints", NONE, sign(mark, 0.8, 0.8, at + t @ (0, -0.99, 1.8), t))


@prop("barrel_pallet", "hull")
def barrel_pallet(p):
    pallet_shape(p, (0, 0, 0))
    for x, y, c, m, t in ((-1.1, -1.1, (46, 78, 96), "goods3", -10), (1.1, -1.05, (46, 78, 96), "goods3", 14), (-1.05, 1.1, (126, 48, 37), "goods8", -90), (1.1, 1.1, (46, 78, 96), "goods3", 90)):
        drum(p, (x, y, 0.62), c, m, t)
    p.add("steel", GREY, *[tube([(sx * 2.16, sy * 1.0, z) if a else (sx * 1.0, sy * 2.16, z) for sx, sy, a in ((1, 1, 0), (1, 1, 1), (1, -1, 1), (1, -1, 0), (-1, -1, 0), (-1, -1, 1), (-1, 1, 1), (-1, 1, 0), (1, 1, 0))], 0.04, 5) for z in (1.9, 3.3)])


def crate(p, size, at, turn=0, seed=0, marks=True):
    """A nailed wooden crate standing on `at`."""
    w, d, h = size
    r, t, c = rng(seed), rot(z=turn), PINE
    put = lambda s, o, tone=c, rr=0.02: p.add("planks", tone, box(s, np.add(at, t @ np.array(o, float)), t, r=rr))
    put((w - 0.3, d - 0.3, h - 0.5), (0, 0, h / 2), (150, 134, 108), 0)
    n = max(3, round(h / 0.95))
    for i in range(n):
        z = 0.35 + (h - 0.6) * (i + 0.5) / n
        k = 1 + r.normal(0, 0.06)
        tone = tuple(int(q * k) for q in c)
        for s in (-1, 1):
            put((w - 0.1, 0.14, (h - 0.6) / n - 0.05), (0, s * (d / 2 - 0.12), z), tone, 0)
            put((0.14, d - 0.1, (h - 0.6) / n - 0.05), (s * (w / 2 - 0.12), 0, z), tone, 0)
    for s in (-1, 1):
        for q in (-1, 1):
            put((0.55, 0.16, h - 0.1), (s * (w / 2 - 0.28), q * (d / 2), h / 2 + 0.05))
            put((0.16, 0.55, h - 0.1), (s * (w / 2), q * (d / 2 - 0.28), h / 2 + 0.05))
        put((w, 0.16, 0.5), (0, s * d / 2, h - 0.3))
        put((w, 0.16, 0.5), (0, s * d / 2, 0.55))
        put((0.5, d + 0.16, 0.3), (s * (w / 2 - 0.8), 0, 0.15))
    m = max(3, round(w / 1.1))
    for i in range(m):
        put((w / m - 0.05, d + 0.1, 0.14), (-w / 2 + w * (i + 0.5) / m, 0, h - 0.04), c, 0)
    if marks:
        for k in (0, 180):
            f = t @ rot(z=k)
            p.add("prints", NONE, card(3.4, 1.6, PRINT["crate_from"], np.add(at, f @ np.array((-w * 0.14, -d / 2 - 0.0, h * 0.52))), f))
            if w > 6:
                p.add("prints", NONE, card(1.2, 1.52, PRINT["this_way_up"], np.add(at, f @ np.array((w * 0.3, -d / 2 - 0.0, h * 0.52))), f))


@prop("crate_wall", "box")
def crate_wall(p):  # three crates below, two on top
    crate(p, (6.4, 6.2, 5.2), (-6.7, 0, 0), 0, 1)
    crate(p, (6.2, 6.6, 5.2), (0, 0.05, 0), 0, 2)
    crate(p, (6.4, 6.0, 5.2), (6.7, -0.1, 0), 0, 3)
    crate(p, (7.8, 5.8, 4.7), (-4.4, 0, 5.2), 2, 4)
    crate(p, (7.4, 6.0, 4.7), (4.3, 0.1, 5.2), -3, 5)


@prop("pallet_rack", "exact")
def pallet_rack(p):  # 24 wide, two bays, floor and two levels of beams
    r = rng(14)
    for x in (-11.8, 0, 11.8):
        for y in (-2.1, 2.1):
            p.add("paint", BLUE, box((0.34, 0.34, 15), (x, y, 7.5), r=0.03), box((0.6, 0.6, 0.08), (x, y, 0.04), r=0))
        for i in range(5):
            a, b = (-2.1, 2.1) if i % 2 else (2.1, -2.1)
            p.add("paint", BLUE, beam((x, a, 1 + i * 2.7), (x, b, 3.7 + i * 2.7), 0.14, 0.14))
    for z in (5.4, 10.4):
        for y in (-2.1, 2.1):
            for x in (-5.9, 5.9):
                p.add("paint", ORANGE, box((11.4, 0.26, 0.5), (x, y, z), r=0.03))
        for x in (-9.6, -7.0, -4.4, -2.0, 2.0, 4.4, 7.0, 9.6):
            p.add("planks", (174, 154, 124), box((1.6, 4.6, 0.14), (x, 0, z + 0.3), r=0))
    p.add("prints", NONE, sign("rack_load", 2.1, 0.56, (-8, -2.26, 5.4)), sign("rack_load", 2.1, 0.56, (4, -2.26, 5.4)))
    # Loads, with gaps where people have been
    def cartons(x, z, n, rows, tone):
        pallet_shape(p, (x, 0, z), 4.4, 4.2)
        for k in range(rows):
            for i in range(2):
                for j in range(2):
                    if k == rows - 1 and r.random() < 0.35:
                        continue
                    p.add("card", tone, box((2.05, 1.95, 1.4), (x - 1.05 + i * 2.1 + r.normal(0, 0.03), -1 + j * 2, z + 1.32 + k * 1.42), rot(z=r.normal(0, 1.5)), r=0.02))
        p.add("prints", NONE, sign("parcel", 0.75, 0.5, (x - 1, -1.99 - 0.02, z + 1.5)))
    cartons(-8.6, 0, 4, 2, (184, 152, 110))
    cartons(3.2, 5.7, 4, 2, (176, 146, 108))
    cartons(-3.2, 10.7, 4, 2, (190, 160, 120))
    cartons(8.6, 10.7, 4, 2, (184, 152, 110))
    pallet_shape(p, (-3.2, 0, 5.7), 4.4, 4.2)
    pallet_shape(p, (-3.2, 0, 6.3), 4.4, 4.2)
    pallet_shape(p, (8.8, 0, 0), 4.4, 4.2)
    for x, y in ((7.8, -1), (9.9, -1), (7.8, 1.05), (9.9, 1.05)):
        drum(p, (x, y, 0.62), (62, 92, 74), "goods8" if y < 0 else None)
    # Sacks
    pallet_shape(p, (-8.6, 0, 5.7), 4.4, 4.2)
    for k in range(4):
        for i in range(2):
            p.add("cloth", (188, 178, 154), box((2.1, 4.0, 0.62), (-9.65 + i * 2.1, 0, 6.6 + k * 0.56), rot(z=r.normal(0, 3)), r=0.26))


@prop("parcel_cage", "exact")
def parcel_cage(p):  # two roll cages side by side, open to -Y
    r = rng(17)
    for c, turn in ((-2.05, 3), (2.05, -4)):
        t = rot(z=turn)
        at = lambda q: np.add((c, 0, 0), t @ np.array(q, float))
        put = lambda tone, s, o, k="steel", rr=0.02: p.add(k, tone, box(s, at(o), t, r=rr))
        put(GREY, (3.7, 4.2, 0.16), (0, 0, 0.8))
        for x in (-1.6, 1.6):
            for y in (-1.8, 1.8):
                p.add("rubber", (52, 52, 54), rod(at((x - 0.12, y, 0.32)), at((x + 0.12, y, 0.32)), 0.32, 12))
                put(GREY, (0.36, 0.36, 0.2), (x, y, 0.68))
                p.add("steel", GREY, rod(at((x * 1.12, y * 1.12, 0.8)), at((x * 1.12, y * 1.12, 6.9)), 0.08, 8))
        for s in (-1, 1):
            for i in range(7):
                p.add("steel", GREY, rod(at((s * 1.79, -2.0, 1.4 + i * 0.9)), at((s * 1.79, 2.0, 1.4 + i * 0.9)), 0.035, 5))
            for i in range(5):
                p.add("steel", GREY, rod(at((s * 1.79, -1.4 + i * 0.7, 0.8)), at((s * 1.79, -1.4 + i * 0.7, 6.85)), 0.035, 5))
        for i in range(7):
            p.add("steel", GREY, rod(at((-1.79, 2.0, 1.4 + i * 0.9)), at((1.79, 2.0, 1.4 + i * 0.9)), 0.035, 5))
        z = 0.9
        while z < (4.6 if c < 0 else 3.2):
            h, x = r.uniform(0.7, 1.3), -1.6
            while x < 1.2:
                w = r.uniform(0.9, 1.6)
                w = min(w, 1.62 - x)
                d = r.uniform(2.2, 3.4)
                hh = h * r.uniform(0.75, 1)
                tone = [(184, 152, 110), (170, 138, 98), (200, 178, 142), (206, 204, 194)][int(r.integers(4))]
                put(tone, (w - 0.05, d, hh), (x + w / 2, -0.1, z + hh / 2), "card")
                if r.random() < 0.6 and w > 0.95:
                    p.add("prints", NONE, sign("parcel", 0.75, 0.5, at((x + w / 2, -0.1 - d / 2 - 0.012, z + hh / 2)), t))
                x += w
            z += h
        p.add("cloth", (120, 112, 92), box((3.0, 0.9, 0.4), at((0, -1.7, 1.05)), t @ rot(z=9), r=0.18))


@prop("meat_rack", "exact")
def meat_rack(p):  # cold store rail, hooks, plastic sheets
    r = rng(19)
    for x in (-7.7, 7.7):
        for y in (-1.6, 1.6):
            p.add("steel", (176, 180, 180), beam((x, y, 0), (x, y * 0.4, 8.6), 0.26, 0.26))
        p.add("steel", (176, 180, 180), box((0.24, 1.8, 0.24), (x, 0, 8.7)), box((0.2, 2.6, 0.2), (x, 0, 2.0)))
    for y in (-0.8, 0.8):
        p.add("steel", (176, 180, 180), box((15.8, 0.16, 0.4), (0, y, 8.7), r=0.03))
        for i in range(10):
            x = -6.8 + i * 1.5 + r.uniform(-0.2, 0.2)
            hook = [(x, y, 8.95), (x, y - 0.2, 9.0), (x, y - 0.22, 8.4), (x, y, 8.0), (x, y, 7.4), (x, y - 0.24, 7.1), (x, y - 0.42, 7.3)]
            p.add("steel", CHROME, tube(curve(hook, 3), 0.055, 6))
    for x, y in ((-5.0, -0.9), (-2.1, 0.6), (3.7, -0.9), (5.6, 0.6)):  # wrapped sides, left to hang
        k = r.uniform(0.9, 1.1)
        ring = lambda a, b, z: [(x + a * k * math.cos(t), y + b * k * math.sin(t), z) for t in np.linspace(0, 2 * math.pi, 12, endpoint=False)]
        p.add("cloth", (206, 198, 180), loft([ring(0.1, 0.08, 7.2), ring(0.42, 0.3, 6.6), ring(0.66, 0.44, 5.2), ring(0.78, 0.52, 3.6), ring(0.7, 0.46, 2.4), ring(0.3, 0.24, 1.7)], angle=50))
        for z in (6.1, 4.3, 2.9):
            p.add("cloth", (150, 128, 98), loft([ring(0.62 if z > 6 else 0.8, 0.42 if z > 6 else 0.54, z), ring(0.62 if z > 6 else 0.8, 0.42 if z > 6 else 0.54, z + 0.1)]))


@prop("conveyor", "exact")
def conveyor(p):  # runs along X, 34 long
    p.add("rubber", (44, 45, 46), box((33.4, 2.9, 0.14), (0, 0, 3.52), r=0.02), box((33.0, 2.9, 0.1), (0, 0, 2.86), r=0))
    for s in (-1, 1):
        p.add("paint", (86, 112, 108), box((33.6, 0.22, 1.0), (0, s * 1.75, 3.25), r=0.03))
        p.add("steel", CHROME, rod((s * 16.6, -1.6, 3.2), (s * 16.6, 1.6, 3.2), 0.34, 14))
        p.add("steel", GREY, box((33, 0.1, 0.24), (0, s * 1.98, 4.0), r=0.02))
        for x in np.linspace(-15.4, 15.4, 7):
            p.add("steel", GREY, box((0.16, 0.2, 0.9), (x, s * 1.9, 3.7), r=0))
        for x in (-14.4, -4.8, 4.8, 14.4):
            p.add("paint", (86, 112, 108), box((0.36, 0.36, 2.9), (x, s * 1.75, 1.45), r=0.03), box((0.8, 0.8, 0.08), (x, s * 1.75, 0.04), r=0))
    for x in (-14.4, -4.8, 4.8, 14.4):
        p.add("paint", (86, 112, 108), box((0.24, 3.4, 0.24), (x, 0, 1.0)))
    for x in np.linspace(-14, 14, 11):
        p.add("steel", GREY, rod((x, -1.6, 3.2), (x, 1.6, 3.2), 0.24, 8))
    p.add("paint", DARK, box((2.4, 1.6, 1.3), (12, -0.2, 2.0), r=0.08), rod((10.4, -0.2, 2.0), (13.6, -0.2, 2.0), 0.55, 14))
    p.add("paint", YELLOW, box((0.7, 0.4, 1.0), (15.2, -2.05, 3.9), r=0.05))
    p.add("plastic", RED, rod((15.2, -2.25, 4.05), (15.2, -2.42, 4.05), 0.2, 12))
    p.add("prints", NONE, sign("maker", 1.8, 0.55, (-13, -1.87, 3.3)), sign("stripes", 2.4, 0.6, (15.4, -1.87, 3.3)))
    for x, w, d, h, t in ((-9, 2.0, 1.6, 1.2, 12), (-5.6, 1.4, 1.8, 0.9, -8), (3.4, 2.4, 2.0, 1.4, 5), (9.2, 1.3, 1.2, 1.0, 30)):
        p.add("card", (184, 152, 110), box((w, d, h), (x, 0.1, 3.6 + h / 2), rot(z=t), r=0.02))


@prop("lathe", "exact")
def metal_lathe(p):  # worked from -Y
    c = (92, 116, 104)
    p.add("paint", c, box((3.0, 2.4, 2.6), (-3.6, 0.2, 1.3), r=0.08), box((2.2, 2.2, 2.6), (3.8, 0.2, 1.3), r=0.08), box((10.4, 2.0, 0.7), (0, 0.2, 2.7), r=0.05))
    p.add("steel", (166, 170, 170), box((7.0, 0.3, 0.24), (1.4, -0.4, 3.14), r=0.03), box((7.0, 0.3, 0.24), (1.4, 0.8, 3.14), r=0.03))
    p.add("paint", c, box((3.0, 2.3, 1.9), (-3.6, 0.2, 4.0), r=0.14), box((1.4, 1.3, 1.3), (4.0, 0.2, 3.8), r=0.12))
    p.add("steel", CHROME, rod((-2.1, 0.2, 4.1), (-1.5, 0.2, 4.1), 0.78, 22, r=0.05), rod((-1.5, 0.2, 4.1), (2.2, 0.2, 4.1), 0.22, 12), rod((2.7, 0.2, 4.1), (3.4, 0.2, 4.1), 0.24, 12), rod((2.2, 0.2, 4.1), (2.7, 0.2, 4.1), 0.02, 12, end=0.24))
    for a in (0, 2.1, 4.2):
        p.add("steel", GREY, box((0.35, 0.36, 0.5), (-1.42, 0.2 + 0.45 * math.cos(a), 4.1 + 0.45 * math.sin(a)), rot(x=math.degrees(a) - 90), r=0.03))
    p.add("paint", c, box((1.7, 2.6, 0.4), (0.7, 0.1, 3.4), r=0.05), box((1.4, 0.5, 1.4), (0.7, -1.2, 2.7), r=0.06))
    p.add("steel", CHROME, box((0.8, 0.9, 0.6), (0.7, -0.4, 3.9), r=0.05), beam((0.7, -0.4, 4.05), (0.7, 0.05, 4.1), 0.18, 0.2))
    for x, z in ((0.4, 2.8), (4.75, 3.8)):
        side = x > 4
        n = [(x + (0.12 if side else 0.5 * math.cos(a)), (0.2 + 0.5 * math.cos(a)) if side else -1.55, z + 0.5 * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 15)]
        p.add("steel", CHROME, tube(n, 0.06, 6))
    p.add("steel", (166, 170, 170), rod((-2.1, -1.0, 2.6), (3.0, -1.0, 2.6), 0.09, 8), rod((-2.1, -1.0, 2.25), (3.0, -1.0, 2.25), 0.07, 8))
    p.add("prints", NONE, sign("maker", 1.5, 0.46, (-3.6, -0.97, 4.4)))
    for i in range(3):
        p.add("plastic", BLACK, rod((-4.5 + i * 0.8, -0.95, 3.6), (-4.5 + i * 0.8, -1.25, 3.6), 0.16, 10))
    p.add("steel", GREY, box((6.4, 2.6, 0.14), (0.6, 0.2, 0.9), r=0.02), box((6.4, 0.1, 1.6), (1.0, 1.5, 3.8), r=0.02))
    r = rng(23)
    for _ in range(9):  # curls of swarf
        x, y = r.uniform(-1.6, 2.6), r.uniform(-0.8, 0.8)
        p.add("steel", (172, 164, 150), tube([(x + 0.14 * math.cos(a), y + 0.14 * math.sin(a), 1.0 + a * 0.02) for a in np.linspace(0, 9, 11)], 0.025, 3))


@prop("control_desk", "exact")
def control_desk(p):  # sat at from +Y, back wall at -Y... turned so the face looks to +Y
    c = (126, 138, 130)
    face = rot(z=180)
    p.add("paint", c, slab([(-1.9, 0.3), (1.0, 0.3), (1.0, 2.5), (1.8, 2.7), (1.8, 2.95), (0.0, 3.6), (-0.5, 5.0), (-1.9, 5.0)], 13.8, (0, 0, 0), rot(z=90), r=0.05))
    p.add("paint", DARK, box((13.4, 2.6, 0.3), (0, -0.4, 0.15), r=0.02))
    tilt = math.degrees(math.atan2(0.65, 1.8))
    for x in (-4.6, 0, 4.6):
        p.add("prints", NONE, card(4.2, 1.7, PRINT["buttons"], (x, 0.92, 3.3), face @ rot(x=-(90 - tilt))))
        p.add("rubber", BLACK, box((0.05, 0.04, 2.2), (x + 2.3, 1.02, 1.4), r=0))
    steep = math.degrees(math.atan2(0.5, 1.4))
    for i in range(8):
        x = -5.9 + i * 1.68
        p.add("prints", NONE, card(1.0, 1.0, PRINT[f"dial{i % 6}"], (x, -0.22, 4.34), face @ rot(x=-steep)))
        p.add("steel", GREY, *[tube([np.add((x, -0.2, 4.34), face @ rot(x=-steep) @ np.array((0.52 * math.cos(a), 0, 0.52 * math.sin(a)))) for a in np.linspace(0, 2 * math.pi, 17)], 0.045, 5)])
    p.add("plastic", CREAM, box((0.9, 0.9, 0.3), (6.2, 1.3, 3.2), r=0.06))
    p.add("plastic", BLACK, box((0.3, 1.1, 0.26), (6.2, 1.3, 3.46), r=0.08))


@prop("locker_row", "box")
def locker_row(p):  # back to a wall at +Y; the third door stands open
    c = (112, 128, 134)
    for i in range(5):
        p.add("paint", c, box((0.1, 1.8, 6.5), (-4.4 + i * 2.2, 0.05, 3.65), r=0.01))
    p.add("paint", c, box((8.9, 1.9, 0.12), (0, 0.05, 6.94), r=0.02), box((8.9, 1.9, 0.12), (0, 0.05, 0.45), r=0.02), box((8.9, 0.08, 6.5), (0, 0.95, 3.65), r=0))
    for x in (-4.3, 4.3):
        for y in (-0.7, 0.8):
            p.add("steel", GREY, box((0.24, 0.24, 0.4), (x, y, 0.2)))
    for i in range(4):
        x = -3.3 + i * 2.2
        t, at = rot(), np.array((x, -0.9, 3.7))
        if i == 2:
            t = rot(z=-72)
            at = np.array((x - 1.05, -0.88, 3.7)) + t @ (1.05, 0, 0)
        q = lambda o: at + t @ np.array(o, float)
        p.add("paint", (124, 140, 146), box((2.08, 0.1, 6.3), at, t, r=0.03))
        for k in range(4):
            for z in (2.4, -2.5):
                p.add("paint", (62, 70, 74), box((1.1, 0.05, 0.08), q((0, -0.04, z + k * 0.2)), t, r=0))
        p.add("steel", CHROME, box((0.16, 0.14, 0.5), q((0.8, -0.08, 0.1)), t, r=0.03))
        p.add("prints", NONE, sign(f"no{i + 1}", 0.42, 0.42, q((0, -0.056, 1.8)), t))
    p.add("cloth", (70, 82, 96), box((1.4, 0.5, 3.4), (1.1, 0.4, 4.2), r=0.2))
    p.add("paint", c, box((2.1, 1.7, 0.08), (1.1, 0.05, 6.0), r=0))
    p.add("rubber", BLACK, box((0.6, 1.4, 0.5), (0.8, 0, 0.75), rot(z=8), r=0.15), box((0.6, 1.4, 0.5), (1.6, 0, 0.75), rot(z=-5), r=0.15))


@prop("canteen_table", "exact")
def canteen_table(p):  # table along X with a bench on each side
    p.add("plastic", (196, 188, 166), box((9.8, 2.9, 0.2), (0, 0, 2.9), r=0.05))
    p.add("steel", GREY, box((9.9, 3.0, 0.1), (0, 0, 2.78), r=0.02))
    for s in (-1, 1):
        p.add("planks", (176, 136, 92), box((9.8, 1.2, 0.18), (0, s * 2.8, 1.75), r=0.05))
        for x in (-3.9, 3.9):
            p.add("steel", GREY, beam((x, s * 1.0, 0), (x, s * 1.0, 2.8), 0.2, 0.2), beam((x, s * 2.8, 0), (x, s * 2.8, 1.7), 0.2, 0.2))
    for x in (-3.9, 3.9):
        p.add("steel", GREY, box((0.2, 6.4, 0.2), (x, 0, 0.14)))
    for x, y in ((-3, -0.7), (1.4, 0.6)):
        p.add("glaze", WHITE, lathe([(0, 0), (0.4, 0), (0.62, 0.1), (0.6, 0.12), (0.36, 0.04), (0, 0.04)], 18, (x, y, 3.0)))
    p.add("steel", CHROME, lathe([(0, 0), (0.26, 0), (0.28, 0.5), (0.24, 0.5), (0.24, 0.06), (0, 0.06)], 14, (-1.7, -0.5, 3.0)), lathe([(0, 0), (0.55, 0), (0.6, 0.9), (0.4, 1.1), (0, 1.14)], 16, (3.4, -0.2, 3.0)))


# --- Military stores ---------------------------------------------------------------


@prop("gun_crate", "box")
def gun_crate(p):  # opens from -Y, lid ajar
    w, d = 5.8, 2.4
    p.add("planks", OLIVE, box((w, d, 1.7), (0, 0, 1.05), r=0.04))
    lid = rot(x=-5)
    p.add("planks", OLIVE, box((w + 0.12, d + 0.12, 0.3), (0, 0.02, 2.08), lid, r=0.04))
    for x in (-2.3, 2.3):
        p.add("planks", (92, 100, 72), box((0.5, d + 0.3, 0.22), (x, 0, 0.11), r=0.03), box((0.46, 0.14, 1.7), (x, -d / 2 - 0.04, 1.05), r=0.02), box((0.46, d + 0.16, 0.14), (x, 0.02, 2.27), lid, r=0.02))
        p.add("steel", (120, 118, 108), box((0.4, 0.14, 0.7), (x * 0.55, -d / 2 - 0.05, 1.8), r=0.03), box((0.5, 0.1, 0.5), (x, d / 2 + 0.08, 1.9), r=0.02))
    for s in (-1, 1):
        p.add("bark", (170, 150, 118), tube(curve([(s * w / 2, -0.6, 1.4), (s * (w / 2 + 0.16), -0.45, 1.05), (s * (w / 2 + 0.16), 0.45, 1.05), (s * w / 2, 0.6, 1.4)], 5), 0.08, 6))
    p.add("prints", NONE, sign("gun_crate", 3.5, 0.95, (0, -d / 2 - 0.012, 0.95)))


@prop("medical_crate", "box")
def medical_crate(p):
    p.add("paint", WHITE, box((3.3, 2.2, 2.0), (0, 0, 1.05), r=0.09), box((3.4, 2.3, 0.5), (0, 0, 2.32), r=0.1))
    p.add("paint", GREY, box((3.42, 2.32, 0.08), (0, 0, 2.05), r=0.02), *[box((0.3, 0.3, 2.5), (x, y, 1.28), r=0.08) for x in (-1.56, 1.56) for y in (-1.02, 1.02)])
    for x in (-1.0, 1.0):
        p.add("steel", CHROME, box((0.36, 0.14, 0.6), (x, -1.16, 2.05), r=0.03))
    for s in (-1, 1):
        p.add("steel", CHROME, tube([(s * 1.68, -0.5, 1.5), (s * 1.86, -0.5, 1.3), (s * 1.86, 0.5, 1.3), (s * 1.68, 0.5, 1.5)], 0.07, 6))
    p.add("prints", NONE, sign("green_cross", 1.1, 1.1, (0, -1.112, 1.25)), sign("medical", 1.5, 0.4, (0, -1.112, 0.42)), sign("green_cross", 1.3, 1.3, (0, 0, 2.578), rot(x=-90)))


@prop("jersey_barrier", "exact")
def jersey_barrier(p):  # 14 long
    half = [(1.05, 0), (1.05, 0.3), (0.62, 1.1), (0.34, 3.55)]
    p.add("concrete", (186, 184, 176), slab([(-x, z) for x, z in half] + half[::-1], 13.9, (0, 0, 0), rot(z=90), r=0.06))
    for s in (-1, 1):
        p.add("prints", NONE, card(3.0, 0.75, PRINT["stripes"], (s * 4.6, -0.49, 2.6), rot(x=-6.5)), card(3.0, 0.75, PRINT["stripes"], (s * 4.6, 0.49, 2.6), rot(z=180) @ rot(x=-6.5)))
        p.add("rust", (170, 170, 170), tube(curve([(s * 5 - 0.5, 0, 3.4), (s * 5 - 0.35, 0, 3.8), (s * 5 + 0.35, 0, 3.8), (s * 5 + 0.5, 0, 3.4)], 4), 0.07, 6))
        p.add("rubber", (30, 30, 30), box((1.0, 2.14, 0.3), (s * 4.2, 0, 0.14), r=0))
