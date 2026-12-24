"""Props for the docks and the canal: boats, barges, the crane, the fish hall
and the bridge. Same rules as props.py, which loads this file.

Boats float: their origin is on the water, so they reach below it. What lies on
the quay has its origin on the ground, as everywhere else.
"""
import json
import math

import numpy as np

from kit import beam, box, card, curve, lathe, loft, rod, rot, slab, tube, unit
from props import BLACK, BLUE, CHROME, DARK, GREEN, GREY, NONE, ORANGE, PICTURES, RED, WHITE, YELLOW, prop, rng
from props_town import disc

NOTE = json.loads((PICTURES / "notices.json").read_text())
PRINT = json.loads((PICTURES / "prints.json").read_text())
TIMBER, WET, ROPE = (172, 152, 124), (118, 106, 90), (196, 178, 136)
IRON = (84, 80, 76)
HULL_RED, HULL_BLACK = (128, 52, 40), (46, 50, 54)


def note(name, w, h, at, turn=None):
    return card(w, h, NOTE[name], at, turn)


def side(s):  # turns a picture to face +X or -X
    return rot(z=90 if s > 0 else -90)


def ring(at, radius, thick, turn=None, sides=20, seg=8, start=0.0, sweep=2 * math.pi):
    """A hoop round Z, or part of one."""
    a = start + np.linspace(0, sweep, sides + 1)
    pts = np.stack([radius * np.cos(a), radius * np.sin(a), 0 * a], 1)
    if turn is not None:
        pts = pts @ turn.T
    return tube(pts + np.asarray(at, float), thick, seg)


def tyre(p, at, r=1.1, turn=None):
    prof = [(0.6, 0.0), (0.64, 0.32), (0.94, 0.36), (1.0, 0.2), (1.0, -0.2), (0.94, -0.36), (0.64, -0.32), (0.6, 0.0)]
    p.add("rubber", (44, 44, 45), lathe([(a * r, b * r) for a, b in prof], 20, at, turn, angle=40))


def coil(p, at, r=1.0, turns=4, seed=0, tone=ROPE):
    g = rng(seed)
    a = np.linspace(0, 2 * math.pi * turns, turns * 14)
    k = r * (1 - 0.1 * (a // (2 * math.pi)) % 2 * 0.6) + g.normal(0, 0.02, len(a))
    pts = np.stack([at[0] + k * np.cos(a), at[1] + k * np.sin(a), at[2] + 0.12 + 0.17 * a / (2 * math.pi)], 1)
    p.add("cloth", tone, tube(pts, 0.11, 6))


def fish_box(p, at, tone, seed=0, ice=False, turn=0.0, w=3.6, d=2.3, h=1.28):
    """A plastic box with grips; the sides lean out so they stack."""
    t = rot(z=turn)
    put = lambda s, o, tilt=None, r=0.03: p.add("plastic", tone, box(s, np.add(at, t @ np.array(o, float)), t if tilt is None else t @ tilt, r=r))
    put((w - 0.3, d - 0.3, 0.1), (0, 0, 0.09))
    for s in (-1, 1):
        put((w - 0.2, 0.1, h), (0, s * (d / 2 - 0.1), h / 2), rot(x=-s * 3))
        put((0.1, d - 0.2, h), (s * (w / 2 - 0.1), 0, h / 2), rot(y=s * 3))
        put((w + 0.06, 0.24, 0.16), (0, s * d / 2, h - 0.06))
        put((0.24, d + 0.06, 0.16), (s * w / 2, 0, h - 0.06))
        for x in (-w * 0.28, w * 0.28):
            put((0.14, 0.16, h - 0.2), (x, s * (d / 2 - 0.02), h / 2))
    f = lambda k: t @ rot(z=k)
    for k in (0, 180):
        p.add("notices", NONE, card(1.7, 0.39, NOTE["box_mark"], np.add(at, f(k) @ np.array((0, -d / 2 - 0.02, h * 0.52))), f(k)))
    if ice:
        g = rng(seed)
        for i in range(26):
            q = (g.uniform(-w / 2 + 0.4, w / 2 - 0.4), g.uniform(-d / 2 + 0.35, d / 2 - 0.35), h * 0.62 + g.uniform(-0.1, 0.12))
            p.add("glaze", (214, 224, 228), box(g.uniform(0.25, 0.6, 3), np.add(at, t @ np.array(q)), rot(*g.uniform(0, 90, 3)), r=0.05))
        for i in range(5):
            fish(p, np.add(at, t @ np.array((-w * 0.3 + i * w * 0.15, g.uniform(-0.15, 0.15), h * 0.78))), t @ rot(z=90 + g.uniform(-24, 24)), g.uniform(0.8, 1.05))


def fish(p, at, turn, k=1.0):
    body = [(0.06, 0.08), (0.2, 0.2), (0.27, 0.28), (0.2, 0.22), (0.07, 0.1), (0.04, 0.2)]
    rings = []
    for (h, _), x in zip(body, (-0.85, -0.55, -0.1, 0.35, 0.68, 0.95)):
        rings.append([(x * k, 0.5 * h * k * math.cos(a) * (0.3 if x > 0.9 else 1), h * k * math.sin(a) * (2.2 if x > 0.9 else 1)) for a in np.linspace(0, 2 * math.pi, 8, endpoint=False)])
    p.add("glaze", (128, 136, 124), loft(rings, angle=60).move(at, turn @ rot(x=78)))


# --- Hulls --------------------------------------------------------------------


class Hull:
    """A boat's skin along Y with the bow at -Y. Heights are from the water."""

    def __init__(self, long, wide, keel, high, bow=0.9, stern=0.8, rake=0.09, thick=0.16):
        self.long, self.wide, self.keel, self.high = long, wide, keel, high
        self.bow, self.stern, self.rake, self.thick = bow, stern, rake, thick

    def y(self, t, u=1.0):  # t from bow to stern; the stem leans out towards the top
        return -self.long / 2 + self.long * t + (1 - u) * self.long * self.rake * (1 - t) ** 3

    def beam(self, t):
        front = 1 - (1 - min(t / 0.45, 1)) ** 2.1
        back = 1 - (1 - self.stern) * max(0, (t - 0.55) / 0.45) ** 2
        return max(0.07, self.wide / 2 * front ** 0.8 * back)

    def top(self, t):
        return self.high + self.bow * (1 - t) ** 2.4 + 0.3 * self.bow * max(0, t - 0.6)

    def low(self, t):
        return self.keel + (self.top(t) - self.keel) * 0.55 * max(0, 1 - t / 0.22) ** 2.4

    def at(self, t, u, inside=0.0):
        """A point on the skin, u from keel to gunwale, right-hand side."""
        a = u * math.pi / 2
        x = self.beam(t) * math.sin(a) ** 0.72
        z = self.low(t) + (self.top(t) - self.low(t)) * (1 - math.cos(a)) ** 0.85
        return np.array([max(0.0, x - inside * min(1, u * 3)), self.y(t, u), z + inside * (1 - u) * 0.9])

    def skin(self, sections=17, points=8, t0=0.0, t1=1.0, u0=0.0):
        rings = []
        for t in np.linspace(t0, t1, sections):
            us = np.linspace(1, u0, points)
            out = [self.at(t, u) for u in us]
            inn = [self.at(t, u, self.thick) for u in us]
            flip = np.array((-1, 1, 1))
            r = out + [q * flip for q in out[::-1][1 if u0 == 0 else 0:]]
            r2 = [q * flip for q in inn] + inn[::-1][1 if u0 == 0 else 0:]
            rings.append(r + r2)
        return loft(rings, angle=34)

    def line(self, u, radius, s=1, t0=0.0, t1=1.0, n=22, out=0.0):
        pts = np.array([self.at(t, u) for t in np.linspace(t0, t1, n)])
        pts[:, 0] = (pts[:, 0] + out) * s
        return tube(pts, radius, 6)

    def deck(self, t0, t1, z, inset=0.12, thick=0.14, n=12):
        """A flat floor between two places along the hull."""
        right = []
        for t in np.linspace(t0, t1, n):
            us = np.linspace(0, 1, 40)
            pts = np.array([self.at(t, u) for u in us])
            k = int(np.argmin(np.abs(pts[:, 2] - z)))
            right.append((max(0.05, pts[k][0] - inset), pts[k][1]))
        outline = right + [(-x, y) for x, y in right[::-1]]
        return _flat(outline, z, thick)


def _flat(outline, z, thick):
    """A level plate from an (x, y) outline."""
    s = slab([(x, y) for x, y in outline], thick)  # x, thickness, y
    s.v = np.stack([s.v[:, 0], s.v[:, 2], z - s.v[:, 1]], 1)
    s.n = [np.stack([n[:, 0], n[:, 2], -n[:, 1]], 1) for n in s.n]
    # Two axes swapped and one turned round: the winding stays as it was.
    return s


def wooden_boat(p, lift, paint, holes=False, seed=0):
    """The rowing and fishing boats on the stands: 20 long, planks on ribs."""
    h = Hull(21.5, 7.6, 0, 4.0, bow=1.5, stern=0.72, thick=0.14)
    parts = {"planks": [], "paint": []}
    up = np.array((0, 0, lift), float)
    if holes:  # some planks are off: the skin in strips, a few left out
        strips = []
        for k in range(7):
            u0, u1 = k / 7, (k + 1) / 7 + 0.015
            for s in (-1, 1):
                for t0, t1 in ((0.0, 0.34), (0.34, 0.68), (0.68, 1.0)):
                    if (k, s, t0) in ((3, 1, 0.34), (4, 1, 0.34), (2, 1, 0.34), (4, 1, 0.68), (3, -1, 0.0), (5, -1, 0.68), (4, -1, 0.68)):
                        continue
                    rings = []
                    for t in np.linspace(t0, t1, 8):
                        a, b = h.at(t, u0), h.at(t, min(1, u1))
                        c, d = h.at(t, min(1, u1), 0.14), h.at(t, u0, 0.14)
                        rings.append([q * (s, 1, 1) for q in (a, b, c, d)])
                    strips.append(loft(rings, angle=30))
        g = rng(seed)
        for i, q in enumerate(strips):
            k = g.uniform(0.86, 1.08)
            tone = paint if i % 3 else TIMBER
            p.add("paint" if i % 3 else "planks", tuple(int(c * k) for c in tone), q.move(up))
        for t in np.linspace(0.1, 0.94, 13):  # ribs
            for s in (-1, 1):
                pts = np.array([h.at(t, u, 0.2) for u in np.linspace(0.02, 1, 9)]) * (s, 1, 1)
                p.add("planks", (150, 126, 96), tube(pts, 0.13, 5).move(up))
    else:
        parts["paint"].append(h.skin())
        for u in (0.42, 0.58, 0.74, 0.88):
            parts["paint"] += [h.line(u, 0.05, s) for s in (-1, 1)]
    for s in (-1, 1):
        parts["planks"].append(h.line(1.0, 0.17, s, 0.01))
    for t, w in ((0.3, 0.9), (0.55, 1.0), (0.82, 1.3)):  # seats
        q = h.at(t, 0.86, 0.1)
        parts["planks"].append(box((2 * q[0], w, 0.16), (0, q[1], q[2]), r=0.02))
    a, b = h.at(1, 0.04), h.at(1, 1)
    out = [h.at(1, u) for u in np.linspace(0, 1, 9)]
    parts["planks"].append(slab([(q[0], q[2]) for q in out] + [(-q[0], q[2]) for q in out[::-1][:-1]], 0.24, (0, a[1], 0)))
    keel = [(h.y(0, 1) + 0.0, h.top(0) + 0.25), (h.y(0, 0.5) - 0.1, 2.4), (h.y(0.08, 0) - 0.1, 0.9), (h.y(0.24, 0), -0.12), (h.long / 2, -0.3), (h.long / 2, 0.12), (h.y(0.3, 0), 0.2), (h.y(0.12, 0) + 0.2, 1.2), (h.y(0, 0.6) + 0.3, 2.6), (h.y(0, 1) + 0.4, h.top(0) + 0.1)]
    parts["planks"].append(slab(keel, 0.34, (0, 0, 0), rot(z=90)))
    for q in parts["paint"]:
        p.add("paint", paint, q.move(up))
    for q in parts["planks"]:
        p.add("planks", (150, 126, 96), q.move(up))
    return h


def cradle(p, lift, h):
    for t in (0.2, 0.52, 0.84):
        y = h.y(t, 0)
        w = h.beam(t)
        p.add("planks", TIMBER, box((8.6, 0.8, 0.8), (0, y, 0.4), r=0.04), box((1.0, 0.9, lift - 0.8), (0, y, (lift + 0.8) / 2), r=0.03))
        for s in (-1, 1):
            q = h.at(t, 0.7) + (0, 0, lift)
            p.add("planks", TIMBER, beam((s * 4.0, y, 0.6), (s * (q[0] + 0.12), y, q[2]), 0.5, 0.5, up=(0, 1, 0)))
            p.add("rubber", BLACK, box((0.3, 0.9, 0.9), (s * (q[0] + 0.14), y, q[2]), rot(y=s * 28), r=0.06))
    for s in (-1, 1):
        p.add("planks", TIMBER, box((0.5, 17, 0.5), (s * 3.2, 0.6, 1.0), r=0.03))


@prop("boat_stand", "exact")
def boat_stand(p):
    h = wooden_boat(p, 2.6, (92, 122, 130))
    cradle(p, 2.6, h)
    p.add("cloth", (104, 112, 98), box((5.4, 4.4, 0.3), (0, 4.6, 6.3), rot(z=8, x=3), r=0.12))
    p.add("planks", TIMBER, beam((-1.0, -7, 6.2), (0.6, 5, 6.5), 0.14, 0.14), beam((-0.4, -7, 6.2), (1.2, 5, 6.5), 0.14, 0.14))


@prop("boat_stand_open", "exact")
def boat_stand_open(p):  # half its planks are off
    h = wooden_boat(p, 2.6, (150, 74, 56), holes=True, seed=3)
    cradle(p, 2.6, h)
    p.add("planks", TIMBER, *[box((0.7, 9, 0.12), (4.3 - i * 0.2, 1 + i * 0.6, 0.1 + i * 0.13), rot(z=i * 3), r=0.01) for i in range(3)])


@prop("rowboat", "exact")
def rowboat(p):  # upside down on two beams
    h = Hull(13, 4.8, 0, 2.3, bow=0.7, stern=0.75, thick=0.12)
    flip = rot(y=180)
    c = (70, 98, 84)
    p.add("paint", c, h.skin(13, 7).move((0, 0, 3.0), flip))
    for s in (-1, 1):
        p.add("planks", TIMBER, h.line(1, 0.14, s).move((0, 0, 3.0), flip))
        p.add("paint", c, h.line(0.5, 0.05, s).move((0, 0, 3.0), flip), h.line(0.75, 0.05, s).move((0, 0, 3.0), flip))
    p.add("planks", TIMBER, box((0.26, 9.6, 0.34), (0, 1.4, 3.05), r=0.03))
    out = [h.at(1, u) for u in np.linspace(0, 1, 8)]
    p.add("planks", TIMBER, slab([(q[0], q[2]) for q in out] + [(-q[0], q[2]) for q in out[::-1][:-1]], 0.2, (0, 0, 0)).move((0, 6.4, 3.0), flip))
    for y in (-3.4, 3.6):
        p.add("planks", WET, box((6.2, 0.8, 0.7), (0, y, 0.35), rot(z=3), r=0.04))


def rail(p, path, colour=GREY, high=2.6, r=0.08):
    """A tube handrail with a middle bar, posts at each corner of the path."""
    path = np.asarray(path, float)
    p.add("steel", colour, *[rod(a + (0, 0, z), b + (0, 0, z), r, 7) for a, b in zip(path, path[1:]) for z in (high, high * 0.52)])
    p.add("steel", colour, *[rod(a, a + (0, 0, high + r), r * 1.15, 7) for a in path])


@prop("motor_boat", "exact")
def motor_boat(p):  # 24 long, wheelhouse forward, work deck behind
    h = Hull(24, 8.8, -2.2, 3.4, bow=1.9, stern=0.86, thick=0.2)
    p.add("paint", (52, 78, 96), h.skin(19, 9, u0=0.0))
    p.add("paint", WHITE, *[h.line(0.96, 0.16, s, 0.0, out=0.04) for s in (-1, 1)])
    p.add("rubber", BLACK, *[h.line(1.0, 0.2, s, 0.0, out=0.06) for s in (-1, 1)])
    p.add("planks", (150, 134, 112), h.deck(0.05, 0.995, 2.0, 0.1))
    out = [h.at(0.995, u) for u in np.linspace(0, 1, 9)]
    p.add("paint", (52, 78, 96), slab([(q[0], q[2]) for q in out] + [(-q[0], q[2]) for q in out[::-1][:-1]], 0.3, (0, 11.85, 0)))
    # Wheelhouse
    w, y0, y1, z0, z1 = 2.55, -5.6, -0.2, 2.0, 8.0
    for s in (-1, 1):
        p.add("paint", WHITE, box((0.16, y1 - y0, 3.0), (s * w, (y0 + y1) / 2, 3.5), r=0.03), box((0.16, y1 - y0, 0.4), (s * w, (y0 + y1) / 2, z1 - 0.2), r=0.03))
        for y in (y0 + 0.2, (y0 + y1) / 2, y1 - 0.2):
            p.add("paint", WHITE, box((0.18, 0.4, 3.0), (s * w, y, 6.3), r=0.02))
        p.add("glass", (60, 74, 76), box((0.05, y1 - y0 - 0.4, 2.7), (s * w, (y0 + y1) / 2, 6.3), r=0), clear=0.4)
    for x in (-w + 0.1, 0, w - 0.1):
        p.add("paint", WHITE, box((0.34, 0.16, 6), (x, y0, 5.0), r=0.02))
    p.add("paint", WHITE, box((2 * w, 0.16, 3.0), (0, y0, 3.5), r=0.03), box((2 * w, 0.16, 0.5), (0, y0, z1 - 0.25), r=0.02), box((1.7, 0.16, 6), (-1.7, y1, 5.0), r=0.03), box((1.0, 0.16, 6), (2.1, y1, 5.0), r=0.03))
    p.add("glass", (60, 74, 76), box((2 * w - 0.3, 0.05, 2.7), (0, y0, 6.3), r=0), clear=0.4)
    p.add("paint", (150, 60, 44), box((2 * w + 0.9, y1 - y0 + 1.2, 0.26), (0, (y0 + y1) / 2 + 0.1, z1 + 0.1), r=0.1))
    p.add("planks", (126, 92, 62), box((4.6, 1.2, 0.3), (0, y0 + 0.8, 4.7), r=0.04))
    p.add("rubber", BLACK, ring((0, y0 + 1.7, 5.1), 0.7, 0.07, rot(x=68), 16, 6))
    p.add("steel", GREY, rod((0, y0 + 1.0, 4.9), (0, y0 + 1.7, 5.1), 0.1, 8))
    # Mast, lamp, exhaust
    p.add("steel", GREY, rod((0, -0.4, z1), (0, -0.4, 12.4), 0.13, 8, end=0.08), rod((-1.4, -0.4, 11), (1.4, -0.4, 11), 0.06, 6), rod((1.8, -0.7, z1), (1.8, -0.7, 10.0), 0.2, 10))
    p.add("glass", (190, 60, 44), rod((-w, -4.4, z1 + 0.3), (-w, -4.4, z1 + 0.8), 0.2, 8))
    p.add("glass", (60, 150, 90), rod((w, -4.4, z1 + 0.3), (w, -4.4, z1 + 0.8), 0.2, 8))
    # Work deck: engine box, winch, a box of nets
    p.add("planks", (140, 122, 98), box((3.0, 3.2, 1.9), (0, 2.6, 3.0), r=0.05), box((3.3, 3.5, 0.2), (0, 2.6, 4.0), r=0.04))
    p.add("steel", (92, 96, 92), rod((-1.4, 9.0, 3.4), (1.4, 9.0, 3.4), 0.5, 14), *[rod((s * 1.3, 9.0, 3.4), (s * 1.6, 9.0, 3.4), 0.95, 16) for s in (-1, 1)], *[box((0.3, 1.0, 1.6), (s * 1.8, 9.0, 2.8), r=0.03) for s in (-1, 1)])
    fish_box(p, (-2.0, 6.2, 2.08), BLUE, 9, True)
    coil(p, (2.4, 5.6, 2.05), 0.8, 4, 2)
    p.add("steel", GREY, rod((0, -9.6, 2.0), (0, -9.6, 4.4), 0.24, 10, r=0.05), rod((-0.6, -9.6, 4.0), (0.6, -9.6, 4.0), 0.12, 8))
    for s in (-1, 1):
        for t in (0.42, 0.62, 0.84):
            q = h.at(t, 0.86)
            tyre(p, (s * (q[0] + 0.32), q[1], q[2] - 0.3), 1.0, rot(y=90))
            top = h.at(t, 1)
            p.add("cloth", ROPE, rod((s * (q[0] + 0.3), q[1], q[2] + 0.5), (s * top[0], top[1], top[2]), 0.05, 5))
        a, b = h.at(0.12, 0.85), h.at(0.22, 0.85)
        d = unit(b - a)
        t = np.stack([(d * (1, 1, 0)) * (s, 1, 1) * s, unit(np.cross((0, 0, 1), (d * (1, 1, 0)) * (s, 1, 1) * s)), (0, 0, 1)], 1)
        c = card(3.0, 1.07, NOTE["tern"])
        c.move((a + b) / 2 * (s, 1, 1) + np.array((s * 0.3, -0.16, 0.0)), t)
        p.add("notices", NONE, c)


@prop("sunk_boat", "exact")
def sunk_boat(p):  # a wooden boat on the canal's edge, stern under water
    h = Hull(20, 7, -1.0, 3.0, bow=1.4, stern=0.74, thick=0.18)
    turn = rot(x=-13, y=17)
    at = (0, 0, 0.2)
    c = (124, 116, 98)
    p.add("planks", c, h.skin(15, 8).move(at, turn))
    for s in (-1, 1):
        p.add("planks", WET, h.line(1, 0.15, s).move(at, turn), h.line(0.6, 0.06, s).move(at, turn), h.line(0.8, 0.06, s).move(at, turn))
    for t in np.linspace(0.14, 0.9, 10):
        for s in (-1, 1):
            p.add("planks", WET, tube(np.array([h.at(t, u, 0.24) for u in np.linspace(0.05, 1, 7)]) * (s, 1, 1), 0.12, 5).move(at, turn))


# --- Barges --------------------------------------------------------------------


@prop("motor_barge", "exact")
def motor_barge(p):  # 64 long along X, deck 9 over the water, wheelhouse at +X; gap in the rail at +Y
    deck, half = 9.0, 9.6
    out = lambda k, w: [(-32 + k * 3.2, -w * 0.62), (-28.5 + k * 1.5, -w), (28.6, -w), (31.4 - k, -w * 0.72), (31.4 - k, w * 0.72), (28.6, w), (-28.5 + k * 1.5, w), (-32 + k * 3.2, w * 0.62)]
    def shell(z0, z1, k0, k1, w0, w1):
        return loft([[(x, y, z0) for x, y in out(k0, w0)], [(x, y, z1) for x, y in out(k1, w1)]], angle=20)
    p.add("paint", HULL_RED, shell(-3.0, 1.0, 1.4, 1.0, half - 0.5, half - 0.05))
    p.add("paint", HULL_BLACK, shell(1.0, deck, 1.0, 0.0, half - 0.05, half + 0.15))
    p.add("steel", (92, 96, 94), _flat(out(0.0, half + 0.1), deck, 0.12))
    for z in (3.4, 7.4):  # rubbing strakes
        k = 1 - (z - 1) / 8
        o = out(k, half + 0.2)
        p.add("paint", (58, 62, 66), *[beam((*a, z), (*b, z), 0.34, 0.5, r=0.05) for a, b in zip(o, o[1:] + o[:1])])
    # Bulwark, open where the gangway comes on board
    o = out(0, half + 0.1)
    for a, b in zip(o, o[1:] + o[:1]):
        runs = [(a, b)]
        if a[1] > 9 and b[1] > 9:
            runs = [(a, (-13.5, a[1])), ((-24.5, a[1]), b)]
        for q, r in runs:
            p.add("paint", HULL_BLACK, beam((*q, deck + 0.95), (*r, deck + 0.95), 0.16, 1.9, r=0.02))
            p.add("paint", (176, 176, 168), beam((*q, deck + 1.95), (*r, deck + 1.95), 0.4, 0.16, r=0.04))
    # Two holds with boards over them, one of them pulled back
    for x0, x1 in ((-23, -6), (-3.5, 12)):
        for s in (-1, 1):
            p.add("paint", (110, 66, 48), box((x1 - x0, 0.24, 2.0), ((x0 + x1) / 2, s * 5.9, deck + 1.0), r=0.03))
        for x in (x0, x1):
            p.add("paint", (110, 66, 48), box((0.24, 12, 2.0), (x, 0, deck + 1.0), r=0.03))
        n = int((x1 - x0) / 1.55)
        for i in range(n):
            if x0 > -10 and i in (3, 4, 5):
                continue
            shift = 0.0 if i % 4 else 0.2
            p.add("planks", (150 - (i * 7) % 18, 134 - (i * 7) % 18, 110 - (i * 7) % 16), box((1.5, 12.3, 0.24), (x0 + 0.9 + i * (x1 - x0 - 0.3) / n, shift, deck + 2.12), r=0.03))
    p.add("rubber", (22, 22, 22), box((4.6, 11.4, 0.06), (2.6, 0, deck + 0.12), r=0))
    # Wheelhouse
    x0, x1, w, top = 16.0, 26.5, 6.6, 16.0
    p.add("paint", (206, 202, 186), box((x1 - x0, 2 * w, 3.3), ((x0 + x1) / 2, 0, deck + 1.65), r=0.06))
    for y in (-w, w):
        p.add("paint", (206, 202, 186), box((x1 - x0, 0.2, 0.9), ((x0 + x1) / 2, y, top - 0.65), r=0.03))
        for x in np.linspace(x0 + 0.25, x1 - 0.25, 4):
            p.add("paint", (206, 202, 186), box((0.5, 0.2, 3.2), (x, y, deck + 4.6), r=0.02))
        p.add("glass", (56, 68, 70), box((x1 - x0 - 0.4, 0.06, 2.4), ((x0 + x1) / 2, y, deck + 4.6), r=0), clear=0.35)
        p.add("paint", (112, 72, 46), box((2.6, 0.12, 5.6), (x1 - 2.2, y * 1.012, deck + 2.9), r=0.04))
    for x in (x0, x1):
        p.add("paint", (206, 202, 186), box((0.2, 2 * w, 0.9), (x, 0, top - 0.65), r=0.03))
        for y in np.linspace(-w + 0.25, w - 0.25, 5):
            p.add("paint", (206, 202, 186), box((0.2, 0.5, 3.2), (x, y, deck + 4.6), r=0.02))
        p.add("glass", (56, 68, 70), box((0.06, 2 * w - 0.4, 2.4), (x, 0, deck + 4.6), r=0), clear=0.35)
    p.add("paint", (62, 90, 84), box((x1 - x0 + 1.6, 2 * w + 1.4, 0.3), ((x0 + x1) / 2, 0, top - 0.12), r=0.1))
    p.add("rubber", BLACK, ring((x0 + 1.6, 0, deck + 4.6), 1.1, 0.09, rot(y=80), 18, 6))
    p.add("steel", GREY, rod((x0 + 3, 2, top), (x0 + 3, 2, top + 5.4), 0.12, 7), rod((x0 + 3, 0.8, top + 4), (x0 + 3, 3.2, top + 4), 0.06, 6))
    p.add("paint", (62, 90, 84), rod((28.4, -3, deck), (28.4, -3, 14.8), 0.8, 16, r=0.1))
    p.add("paint", YELLOW, rod((28.4, -3, 12.8), (28.4, -3, 13.8), 0.83, 16))
    # Bow: windlass, bitts, anchor, a lamp
    p.add("steel", (92, 88, 80), rod((-27.4, -2.4, deck + 1.3), (-27.4, 2.4, deck + 1.3), 0.6, 14), *[box((1.4, 0.4, 2.0), (-27.4, y, deck + 0.95), r=0.05) for y in (-2.7, 0, 2.7)])
    for x, y in ((-29.4, -4), (-29.4, 4), (14.2, -8.2), (14.2, 8.2), (29.8, -4.6), (29.8, 4.6)):
        p.add("steel", (92, 88, 80), *[rod((x + d, y, deck), (x + d, y, deck + 1.7), 0.34, 12, r=0.05) for d in (-0.6, 0.6)], rod((x - 1.0, y, deck + 1.0), (x + 1.0, y, deck + 1.0), 0.13, 8))
    coil(p, (-25.0, 6.4, deck), 1.2, 5, 4)
    coil(p, (14.0, 5.4, deck), 1.0, 4, 5)
    for s, name in ((-1, 0), (1, 180)):
        p.add("notices", NONE, note("astrid", 7.4, 2.64, (s * -25.0, s * (half + 0.16), 5.5), rot(z=name)))
        p.add("notices", NONE, note("depth", 1.0, 5.8, (s * 22, s * (half + 0.16), 4.0), rot(z=name)))
        for x in (-16, -4, 8, 20):
            tyre(p, (x, s * (half + 0.55), 5.4), 1.3, rot(x=90))
            p.add("cloth", ROPE, rod((x, s * (half + 0.5), 6.5), (x, s * (half + 0.15), deck + 1.9), 0.06, 5))


@prop("pontoon", "none")
def pontoon(p):  # the outside of one barge of the crossing: 22 wide, 30.7 long, deck at 0, water at -9
    L = 30.6
    p.add("steel", (104, 98, 92), box((22, L, 0.05), (0, 0, 0.02), r=0))
    for i in range(1, 5):
        p.add("rust", (128, 110, 100), box((22, 0.14, 0.03), (0, -L / 2 + i * L / 5, 0.055), r=0))
    for s in (-1, 1):
        p.add("rust", (150, 128, 116), box((0.1, L, 13), (s * 11.02, 0, -6.5), r=0))
        for i in range(9):
            p.add("rust", (140, 118, 106), box((0.3, 0.3, 11.4), (s * 11.1, -L / 2 + 1.3 + i * (L - 2.6) / 8, -6.2), r=0.02))
        for z in (-0.5, -5.2):
            p.add("rust", (120, 100, 90), box((0.6, L, 0.5), (s * 11.15, 0, z), r=0.05))
        p.add("paint", (132, 60, 44), box((0.05, L, 2.2), (s * 11.09, 0, -9.2), r=0))
        for y in (-9, 1, 11):
            tyre(p, (s * 11.65, y, -3.4), 1.25, rot(y=90))
            p.add("steel", IRON, rod((s * 11.6, y, -2.3), (s * 11.2, y, -0.3), 0.05, 5))
        # Low walls: plates between posts
        for i in range(8):
            y = -L / 2 + 0.6 + i * (L - 1.2) / 7
            p.add("rust", (150, 128, 116), box((0.72, 0.4, 3.1), (s * 10.7, y, 1.55), r=0.03))
        p.add("rust", (120, 100, 90), box((0.8, L, 0.2), (s * 10.7, 0, 3.05), r=0.04))
    for s in (-1, 1):
        p.add("rust", (150, 128, 116), box((22, 0.1, 13), (0, s * L / 2, -6.5), r=0))
    for x, y in ((-9.2, -13), (9.2, -13), (-9.2, 13), (9.2, 13)):
        p.add("steel", (96, 88, 80), *[rod((x, y + d, 0), (x, y + d, 1.5), 0.32, 12, r=0.05) for d in (-0.55, 0.55)])
    p.add("steel", IRON, *[box((3.6, 3.6, 0.16), (x, y, 0.08), r=0.03) for x, y in ((4, 7), (-5, -4))], *[box((1.0, 0.16, 0.16), (x, y - 1, 0.24), r=0.04) for x, y in ((4, 7), (-5, -4))])
    p.add("notices", NONE, note("marta", 5.6, 2.0, (11.3, 8.8, -2.6), side(1)), note("marta", 5.6, 2.0, (-11.3, 8.8, -2.6), side(-1)))


@prop("gangway", "none")
def gangway(p):  # planks with cleats along Y, 10 wide and 11.4 long, top at 0
    g = rng(6)
    for i in range(7):
        k = int(g.integers(-14, 14))
        p.add("planks", (164 + k, 144 + k, 116 + k), box((1.36, 11.4 + g.uniform(-0.5, 0.5), 0.3), (-4.26 + i * 1.42, g.normal(0, 0.1), -0.13), rot(z=g.normal(0, 0.4)), r=0.03))
    for i in range(8):
        p.add("planks", (150, 130, 104), box((9.6, 0.26, 0.14), (0, -4.9 + i * 1.4, 0.07), r=0.02))
    for x in (-4.4, 4.4):
        p.add("planks", WET, box((0.6, 11, 0.7), (x, 0, -0.6), r=0.03))


@prop("pier", "none")
def pier(p):  # 16 wide, 28 long along Y; deck at 0, water at -9; quay at +Y
    g = rng(21)
    n = 30
    for i in range(n):
        if i in (4, 19):
            continue
        k = int(g.integers(-16, 14))
        y = -14 + (i + 0.5) * 28 / n
        p.add("planks", (158 + k, 142 + k, 118 + k), box((16 + g.uniform(-0.3, 0.4), 28 / n - 0.07, 0.3), (g.normal(0, 0.1), y, -0.1 + g.uniform(0, 0.03)), rot(z=g.normal(0, 0.25)), r=0.03))
    for i in (4, 19):  # broken off half way
        y = -14 + (i + 0.5) * 28 / n
        p.add("planks", (150, 134, 110), box((9.4, 0.84, 0.3), (-3.2, y, -0.1), rot(z=0.6), r=0.03))
        p.add("rubber", (26, 28, 28), box((6.6, 0.88, 0.02), (4.7, y, -0.06), r=0))
    for x in (-6.6, 0, 6.6):
        p.add("planks", WET, box((0.8, 28, 1.0), (x, 0, -0.95), r=0.03))
    for y in (-11.0, 8.0):
        p.add("planks", WET, box((16, 1.0, 1.0), (0, y, -1.9), r=0.04))
        for s in (-1, 1):
            p.add("bark", (128, 112, 92), rod((s * 7, y, -18), (s * 7, y, 2.55), 0.82, 14, r=0.1))
            p.add("bark", (84, 86, 62), rod((s * 7, y, -10.5), (s * 7, y, -7.2), 0.85, 14))
            p.add("steel", IRON, rod((s * 7, y, 1.7), (s * 7, y, 1.95), 0.87, 14))
            p.add("planks", WET, beam((s * 6.6, y, -2.4), (-s * 6.6, y + 0.6 * s, -10.5), 0.35, 0.8))
    for s in (-1, 1):
        for y in (-4.6, 2.6):
            p.add("steel", IRON, box((0.4, 1.6, 0.3), (s * 7.4, y, 0.5), r=0.1), *[rod((s * 7.4, y + d, 0), (s * 7.4, y + d, 0.45), 0.13, 8) for d in (-0.3, 0.3)])
        p.add("planks", (164, 144, 116), box((0.5, 28, 0.44), (s * 7.75, 0, 0.16), r=0.05))
        tyre(p, (s * 8.35, -6, -2.6), 1.25, rot(y=90))
        p.add("cloth", ROPE, rod((s * 8.35, -6, -1.5), (s * 7.9, -6, 0.2), 0.06, 5))


# --- On the quay ------------------------------------------------------------------


@prop("mooring_bollard", "hull")
def mooring_bollard(p):
    p.add("paint", (52, 54, 56), lathe([(0, 0), (1.05, 0), (1.05, 0.16), (0.62, 0.3), (0.5, 0.8), (0.52, 1.3), (0.86, 1.6), (0.88, 1.85), (0.6, 2.05), (0, 2.1)], 20))
    p.add("steel", GREY, *[rod((0.86 * math.cos(a), 0.86 * math.sin(a), 0.14), (0.86 * math.cos(a), 0.86 * math.sin(a), 0.24), 0.1, 6) for a in np.arange(6) * math.pi / 3])
    p.add("cloth", ROPE, *[ring((0, 0, 0.62 + i * 0.2), 0.62, 0.11, rot(x=3 * (i - 1)), 16, 6) for i in range(3)])


@prop("mooring_line", "none")
def mooring_line(p):  # from a bollard at the origin out along -Y and down to a boat, 16 away
    a = np.linspace(0, 1, 15)
    p.add("cloth", ROPE, tube(np.stack([0 * a + 0.4 * a, -16 * a, 0.8 - 5.8 * a - 2.6 * np.sin(a * math.pi)], 1), 0.11, 6))


@prop("quay_fender", "none")
def quay_fender(p):  # hangs on the quay's face at +Y, its top edge at 0
    for x in (-1.5, 1.5):
        p.add("steel", IRON, rod((x, -0.2, -0.2), (x, -0.55, -2.2), 0.07, 5), rod((x, -0.55, -4.2), (x, -0.55, -5.2), 0.07, 5))
        tyre(p, (x, -0.52, -3.2), 1.35, rot(x=90))
        tyre(p, (x, -0.52, -6.1), 1.35, rot(x=90))
    p.add("planks", WET, box((0.9, 0.5, 11), (0, -0.25, -5.6), r=0.05))


@prop("quay_ladder", "none")
def quay_ladder(p):  # on the quay's face at +Y, its top at 0, 14 down
    for x in (-0.8, 0.8):
        p.add("paint", (190, 150, 44), tube(curve([(x, 1.2, 0.12), (x, 1.1, 2.4), (x, 0.2, 2.6), (x, -0.45, 1.2), (x, -0.45, -14)], 5), 0.11, 7))
        for z in (-1.5, -6, -10.5):
            p.add("steel", IRON, rod((x, 0, z), (x, -0.45, z), 0.09, 6))
    p.add("steel", GREY, *[rod((-0.8, -0.45, 0.4 - i * 1.1), (0.8, -0.45, 0.4 - i * 1.1), 0.08, 6) for i in range(13)])


@prop("quay_crane", "exact")
def quay_crane(p):  # on a portal 14 wide you can walk through; the jib reaches over the water at -Y
    c, dark = (196, 150, 52), (70, 74, 76)
    for x in (-6.2, 6.2):
        for y in (-6.2, 6.2):
            p.add("paint", c, beam((x, y, 1.6), (x * 0.62, y * 0.62, 15), 1.1, 1.1, r=0.06))
            p.add("paint", dark, box((1.5, 2.6, 1.0), (x, y, 1.15), r=0.08))
            p.add("steel", IRON, *[rod((x - 0.35, y + d, 0.55), (x + 0.35, y + d, 0.55), 0.55, 14) for d in (-0.75, 0.75)])
        p.add("paint", c, box((0.8, 12.4, 0.9), (x, 0, 2.1), r=0.05))
        for s in (-1, 1):  # a brace in each side
            p.add("paint", c, beam((x * 0.97, s * 5.8, 3), (x * 0.68, -s * 4.4, 13), 0.4, 0.4))
    p.add("paint", c, box((9.6, 9.6, 1.3), (0, 0, 15.4), r=0.08))
    rail(p, [(-4.6, -4.6, 16), (4.6, -4.6, 16), (4.6, 4.6, 16), (-4.6, 4.6, 16), (-4.6, -4.6, 16)], GREY, 2.8)
    p.add("steel", (150, 152, 150), rod((0, 0, 16), (0, 0, 17.6), 3.0, 28))
    # The house that turns
    p.add("paint", c, box((7, 10.5, 0.8), (0, 1.6, 18), r=0.08), box((6.6, 6.8, 7.0), (0, 3.2, 21.8), r=0.1))
    p.add("ribbed", (140, 146, 146), box((7.1, 7.3, 0.4), (0, 3.2, 25.4), rot(x=2), r=0.06))
    p.add("concrete", (150, 148, 142), box((6.4, 2.0, 4.2), (0, 7.6, 20.4), r=0.1))
    for s in (-1, 1):
        for i in range(5):
            p.add("paint", dark, box((0.1, 3.0, 0.26), (s * 3.34, 4.4, 20 + i * 0.6), rot(y=s * 25), r=0))
        p.add("notices", NONE, note("crane_no", 4.4, 3.23, (s * 3.33, 2.6, 23.6), side(s)))
    # Cab at the front corner
    x, y = 2.0, -2.2
    p.add("paint", c, box((3.4, 3.8, 2.2), (x, y, 19.4), r=0.08), box((3.6, 4.0, 0.3), (x, y, 24.1), r=0.06))
    for dx in (-1.6, 1.6):
        for dy in (-1.8, 1.8):
            p.add("paint", c, box((0.24, 0.24, 3.6), (x + dx, y + dy, 22.2), r=0.03))
        p.add("glass", (52, 64, 66), box((0.05, 3.4, 3.4), (x + dx, y, 22.2), r=0), clear=0.35)
    p.add("glass", (52, 64, 66), box((3.0, 0.05, 3.4), (x, y - 1.8, 22.2), r=0), clear=0.35)
    p.add("cloth", (60, 56, 52), box((1.4, 1.3, 0.4), (x, y + 0.5, 21), r=0.1), box((1.4, 0.3, 1.8), (x, y + 1.2, 22), r=0.1))
    # Jib: four chords with lacing, up and out over the quay
    a, b = np.array((-1.2, -2.6, 19.6)), np.array((-1.2, -23.0, 44.2))
    d = unit(b - a)
    v = unit(np.cross((1, 0, 0), d))
    long = np.linalg.norm(b - a)
    def at(q, i, j):  # q along it, i and j are the corner
        k = 1.5 * (0.45 + 0.55 * math.sin(math.pi * min(1, q / long * 1.15 + 0.1)) ** 0.8)
        return a + d * q + np.array((1, 0, 0)) * i * k * 0.8 + v * j * k * 0.8
    qs = np.linspace(0, long, 13)
    for i, j in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
        p.add("paint", c, *[beam(at(m, i, j), at(n, i, j), 0.32, 0.32, r=0) for m, n in zip(qs, qs[1:])])
    for k, (m, n) in enumerate(zip(qs, qs[1:])):
        s = 1 if k % 2 else -1
        for (i0, j0), (i1, j1) in (((-1, -1), (1, -1)), ((1, -1), (1, 1)), ((1, 1), (-1, 1)), ((-1, 1), (-1, -1))):
            q0, q1 = (at(m, i0, j0), at(n, i1, j1)) if s > 0 else (at(m, i1, j1), at(n, i0, j0))
            p.add("paint", c, beam(q0, q1, 0.16, 0.16, r=0))
    # Tower for the stays, the stays, the pulley and the hook
    top = np.array((-1.2, 4.6, 35.0))
    for s in (-1, 1):
        p.add("paint", c, beam((-1.2 + s * 1.9, 1.0, 25.4), top + (s * 0.4, 0, 0), 0.5, 0.5), beam((-1.2 + s * 1.9, 6.4, 25.4), top + (s * 0.4, 0, 0), 0.4, 0.4))
        p.add("steel", DARK, rod(top + (s * 0.4, 0, 0), b + (s * 0.5, 0, 0.5), 0.09, 6))
    p.add("steel", IRON, rod(top - (0.9, 0, 0), top + (0.9, 0, 0), 0.8, 16), rod(b - (0.5, 0, 0), b + (0.5, 0, 0), 1.0, 18))
    hook = b + (0, -0.95, 0)
    low = np.array((hook[0], hook[1], 17.0))
    p.add("steel", DARK, rod(hook + (0.2, 0, 0), low + (0.2, 0, 0), 0.07, 6), rod(hook - (0.2, 0, 0), low - (0.2, 0, 0), 0.07, 6))
    p.add("paint", YELLOW, box((1.0, 1.7, 2.2), low - (0, 0, 0.8), r=0.2))
    p.add("steel", IRON, tube(curve([low + (0, 0, -1.8), low + (0, 0, -2.7), low + (0, -0.8, -3.4), low + (0, 0, -4.2), low + (0, 0.8, -3.6)], 5), 0.2, 8))
    # Ladder up one leg side
    for x in (-0.7, 0.7):
        p.add("paint", dark, rod((x, 5.2, 2.4), (x, 4.7, 18.4), 0.09, 6))
    p.add("paint", dark, *[rod((-0.7, 5.2 - 0.5 * i / 16, 2.6 + i), (0.7, 5.2 - 0.5 * i / 16, 2.6 + i), 0.06, 5) for i in range(16)])
    p.add("prints", NONE, card(5.6, 1.2, PRINT["stripes"], (0, -4.83, 15.4)), card(5.6, 1.2, PRINT["stripes"], (0, 4.83, 15.4), rot(z=180)))


@prop("crane_rail", "none")
def crane_rail(p):  # 28 studs of the crane's track along Y, let into the paving
    for x in (-6.2, 6.2):
        p.add("rubber", (40, 40, 40), box((0.9, 28, 0.03), (x, 0, 0.0), r=0))
        p.add("steel", (150, 142, 134), box((0.26, 28, 0.09), (x, 0, 0.02), r=0))


@prop("fish_boxes", "hull")
def fish_boxes(p):  # on a pallet; the front row is low enough to look into
    c = (170, 150, 122)
    for y in (-2.1, 0, 2.1):
        p.add("planks", c, box((8, 0.5, 0.4), (0, y, 0.2), r=0.02))
    p.add("planks", c, *[box((0.62, 4.9, 0.14), (-3.65 + i * 1.04, 0, 0.47), r=0.01) for i in range(8)])
    tones = [(64, 110, 156), (64, 110, 156), (196, 112, 52), (150, 156, 156)]
    g = rng(33)
    for i, x in enumerate((-2.0, 2.0)):
        for k in range(2):
            fish_box(p, (x + g.normal(0, 0.06), -1.2, 0.54 + k * 1.28), tones[(i + k) % 4], i * 5 + k, k == 1 and i == 0, g.normal(0, 1.5))
        for k in range(3):
            fish_box(p, (x + g.normal(0, 0.06), 1.25, 0.54 + k * 1.28), tones[(i * 2 + k + 1) % 4], i * 7 + k, False, g.normal(0, 1.8))
    fish_box(p, (-2.0, 1.2, 0.54 + 3 * 1.28), tones[2], 9, False, 5)


@prop("fish_box", "box")
def fish_box_one(p):
    fish_box(p, (0, 0, 0), (64, 110, 156), 4, True)


@prop("fish_box_pile", "hull")
def fish_box_pile(p):  # empties thrown together
    for i, (at, t, tone) in enumerate((((-1.2, 0, 0), 4, (196, 112, 52)), ((2.4, 0.6, 0), 32, (64, 110, 156)), ((-0.9, 0.1, 1.28), -9, (64, 110, 156)), ((-1.3, 0.0, 2.56), 14, (150, 156, 156)))):
        fish_box(p, at, tone, i, False, t)


@prop("net_rack", "exact")
def net_rack(p):  # a drying frame along X, 14 wide
    for x in (-6.7, 0, 6.7):
        for s in (-1, 1):
            p.add("planks", WET, beam((x, s * 1.4, 0), (x, 0, 7.7), 0.36, 0.36))
    p.add("planks", WET, rod((-7, 0, 7.6), (7, 0, 7.6), 0.18, 9), rod((-7, -0.7, 4.0), (7, -0.7, 4.0), 0.12, 8))
    g = rng(17)
    for i in range(14):  # hanging folds: netting you can see through
        x = -6.4 + i * 0.97
        long = g.uniform(5.2, 7.0)
        for s in (-1, 1):
            p.add("netting", (104, 122, 88), card(1.7, long, (0, 0, 2.6, long * 1.6), (x, s * 0.42, 7.55 - long / 2), rot(z=g.uniform(-38, 38), x=s * 6), both=True, cut=3, bend=0.2))
    a = np.linspace(-6.6, 6.6, 27)
    p.add("cloth", ROPE, tube(np.stack([a, -0.35 + 0 * a, 7.3 - 0.5 * np.abs(np.sin(a * 1.1))], 1), 0.08, 6))
    for x in a[::3]:
        p.add("plastic", ORANGE, lathe([(0, -0.3), (0.2, -0.2), (0.24, 0), (0.2, 0.2), (0, 0.3)], 10, (x, -0.42, 7.15 - 0.5 * abs(math.sin(x * 1.1))), rot(y=90)))
    a = np.linspace(-6, 6, 50)
    p.add("cloth", (96, 112, 82), *[tube(np.stack([a, k + 0.5 * np.sin(a * f + k), 0.2 + 0.16 * np.abs(np.sin(a * 2.3 + k))], 1), 0.22, 6) for k, f in ((-0.5, 1.3), (0.4, 1.7))])


@prop("fish_traps", "hull")
def fish_traps(p):  # eel pots in a heap
    def pot(at, turn):
        put = lambda q: np.asarray(at, float) + turn @ np.asarray(q, float)
        for y in (-2, -0.7, 0.7, 2):
            p.add("planks", (140, 118, 88), ring(put((0, y, 0)), 0.92, 0.07, turn @ rot(x=90), 14, 5))
        p.add("planks", (150, 128, 96), *[rod(put((0.94 * math.cos(b), -2.0, 0.94 * math.sin(b))), put((0.94 * math.cos(b), 2.0, 0.94 * math.sin(b))), 0.05, 5) for b in np.linspace(0, 2 * math.pi, 14, endpoint=False)])
        p.add("netting", (120, 130, 96), *[card(1.84, 1.84, (0, 0, 3, 3), put((0, y, 0)), turn, both=True) for y in (-2, 0.7)])
    pot((-1.0, 0, 0.98), rot(z=6))
    pot((1.0, 0.2, 0.98), rot(z=-5))
    pot((0.05, 0.1, 2.6), rot(z=14))
    coil(p, (2.6, -1.4, 0), 0.7, 3, 9, (70, 104, 130))


@prop("buoys", "hull")
def buoys(p):
    for (x, y, r), c in zip(((-1.3, 0.2, 0.95), (0.9, 0.5, 1.1), (0.0, -1.1, 0.8)), (ORANGE, RED, (212, 206, 190))):
        a = np.linspace(-math.pi / 2, math.pi / 2, 11)
        p.add("plastic", c, lathe([(max(0, r * math.cos(t)), r * math.sin(t)) for t in a], 18, (x, y, r), rot(x=30 * x, y=22)))
        p.add("steel", GREY, ring(np.add((x, y, r), rot(x=30 * x, y=22) @ np.array((0, 0, r + 0.14))), 0.2, 0.05, rot(x=90), 10, 5))
    coil(p, (2.6, -0.9, 0), 0.8, 4, 3)


@prop("anchor", "hull")
def anchor(p):  # lying on the ground
    c = (112, 98, 86)
    p.add("rust", c, beam((-3.0, 0, 0.5), (2.6, 0, 0.9), 0.42, 0.34, r=0.05))
    p.add("rust", c, tube(curve([(1.4, -2.3, 0.3), (2.5, -1.4, 0.4), (2.8, 0, 0.5), (2.5, 1.4, 0.4), (1.4, 2.3, 0.3)], 5), 0.26, 8))
    for s in (-1, 1):
        p.add("rust", c, slab([(-0.7, 0), (0.7, 0), (0, 1.5)], 0.14, (1.9, s * 1.9, 0.36), rot(z=90 + s * 20) @ rot(x=-84)))
        p.add("rust", c, lathe([(0, -0.22), (0.22, 0), (0, 0.22)], 8, (-2.4, s * 1.7, 0.56)))
    p.add("rust", c, rod((-2.4, -1.7, 0.56), (-2.4, 1.7, 0.56), 0.13, 8), ring((-3.3, 0, 0.5), 0.42, 0.1, rot(x=10), 14, 6))
    for i in range(12):  # chain
        t = i * 0.52
        p.add("rust", c, ring((-3.8 - 0.42 * math.sin(t) * 3, 0.2 + i * 0.36, 0.16), 0.24, 0.07, rot(x=84 if i % 2 else 12, z=20 * math.sin(t)), 8, 5))


@prop("lifebuoy_post", "hull")
def lifebuoy_post(p):
    p.add("paint", RED, box((0.34, 0.34, 6.4), (0, 0.2, 3.2), r=0.04), box((2.9, 0.16, 3.4), (0, 0, 5.0), r=0.06))
    for i in range(8):
        a0 = i * math.pi / 4
        p.add("plastic", ORANGE if i % 2 else WHITE, ring((0, -0.32, 5.0), 1.0, 0.25, rot(x=90), 4, 8, a0, math.pi / 4))
    p.add("cloth", ROPE, ring((0, -0.4, 5.0), 1.34, 0.05, rot(x=90), 16, 5))
    p.add("notices", NONE, note("deep_water", 1.7, 2.32, (0, -0.02, 2.2)))
    p.add("paint", WHITE, box((1.8, 0.1, 2.42), (0, 0.05, 2.2), r=0.02))


@prop("life_ring", "none")
def life_ring(p):  # on a wall at +Y, origin at its middle
    for i in range(8):
        p.add("plastic", ORANGE if i % 2 else WHITE, ring((0, -0.3, 0), 1.0, 0.25, rot(x=90), 4, 8, i * math.pi / 4, math.pi / 4))
    p.add("cloth", ROPE, ring((0, -0.36, 0), 1.34, 0.05, rot(x=90), 16, 5))


@prop("deep_water_sign", "hull")
def deep_water_sign(p):
    p.add("steel", GREY, rod((0, 0.12, 0), (0, 0.12, 7.4), 0.13, 9))
    p.add("paint", WHITE, box((2.4, 0.1, 3.2), (0, 0, 5.7), r=0.03))
    p.add("notices", NONE, note("deep_water", 2.3, 3.13, (0, -0.06, 5.7)))


@prop("dock_board", "box")
def dock_board(p):
    for x in (-5.6, 5.6):
        p.add("steel", GREY, rod((x, 0.2, 0), (x, 0.2, 8.4), 0.2, 10))
    p.add("paint", (28, 46, 66), box((13.4, 0.2, 3.1), (0, 0, 6.8), r=0.04))
    p.add("notices", NONE, note("dock_board", 13.2, 2.95, (0, -0.105, 6.8)))


@prop("landing_board", "hull")
def landing_board(p):
    p.add("planks", WET, box((0.4, 0.4, 7.4), (-2.6, 0.25, 3.7), r=0.04), box((0.4, 0.4, 7.4), (2.6, 0.25, 3.7), r=0.04))
    p.add("paint", YELLOW, box((7, 0.16, 2.1), (0, 0, 6.2), r=0.03))
    p.add("notices", NONE, note("landing", 6.8, 1.96, (0, -0.085, 6.2)))
    p.add("steel", GREY, rod((2.6, 0.25, 7.4), (2.6, 0.25, 8.0), 0.07, 6))
    p.add("glass", (222, 196, 120), lathe([(0, 0), (0.3, 0.05), (0.34, 0.6), (0.2, 0.8), (0, 0.85)], 12, (2.6, 0.25, 8.0)))


# --- The fish hall --------------------------------------------------------------------


@prop("sorting_table", "exact")
def sorting_table(p):  # 14 wide; steel top with a rim and a gutter
    c, leg = (186, 192, 194), (140, 146, 148)
    p.add("steel", c, box((14, 6, 0.12), (0, 0, 3.42), r=0.02))
    for s in (-1, 1):
        p.add("steel", c, box((14, 0.14, 0.5), (0, s * 2.95, 3.38), r=0.04), box((0.14, 6, 0.5), (s * 6.95, 0, 3.38), r=0.04))
        for x in (-6.4, 0, 6.4):
            p.add("steel", leg, box((0.26, 0.26, 3.4), (x, s * 2.6, 1.7), r=0.03))
        p.add("steel", leg, box((13, 0.16, 0.2), (0, s * 2.6, 0.9), r=0.02))
    p.add("rubber", (96, 104, 106), box((13.4, 0.5, 0.02), (0, 0, 3.49), r=0))
    for x in (-3.4, 3.4):
        p.add("plastic", (214, 212, 200), box((2.8, 1.9, 0.12), (x, -1.7, 3.53), rot(z=2 * x), r=0.03))
    p.add("steel", CHROME, slab([(0, 0), (1.4, 0.04), (1.5, 0.22), (0, 0.24)], 0.03, (-3.9, -1.5, 3.6), rot(z=16) @ rot(x=-90)))
    p.add("plastic", RED, box((0.7, 0.2, 0.05), (-4.2, -1.64, 3.61), rot(z=16), r=0.02))
    fish_box(p, (-3.6, 0.2, 0.98), (64, 110, 156), 1, False, 5)
    fish_box(p, (2.8, 0, 0.98), (150, 156, 156), 2, False, -7)
    p.add("steel", c, box((12.6, 5, 0.08), (0, 0, 0.92), r=0.01))
    p.add("rubber", (70, 74, 74), tube(curve([(6.2, 0, 3.3), (6.2, 0, 1.4), (6.0, 0.4, 0.3), (5.2, 1.4, 0.12)], 5), 0.16, 7))


@prop("platform_scale", "exact")
def platform_scale(p):
    p.add("paint", (92, 116, 108), box((3.4, 4.2, 0.5), (0, 0, 0.3), r=0.08), box((0.7, 0.6, 5.0), (0, 1.9, 2.9), r=0.08), box((1.2, 0.8, 0.8), (0, 1.8, 0.7), r=0.08))
    p.add("steel", (160, 166, 166), box((3.2, 3.2, 0.1), (0, -0.4, 0.6), r=0.03))
    p.add("paint", (92, 116, 108), rod((0, 2.15, 5.9), (0, 1.5, 5.9), 1.1, 26, r=0.08))
    p.add("prints", NONE, disc(0.96, PRINT["dial2"]).move((0, 1.8, 5.9)))
    fish_box(p, (0, -0.4, 0.65), (196, 112, 52), 12, True, 4)


@prop("ice_machine")
def ice_machine(p):  # back against a wall at +Y, 8 wide
    c = (204, 208, 206)
    p.add("paint", c, box((8, 4.6, 5.2), (0, 0.2, 6.2), r=0.1))
    p.add("steel", (170, 176, 178), box((7.6, 4.2, 3.4), (0, 0.2, 1.9), r=0.05), slab([(-0.3, 2.9), (-2.4, 1.3), (-2.4, 0.7), (-0.3, 0.7)], 6, (0, -1.6, 0.0), rot(z=90)))
    g = rng(5)
    for i in range(60):
        p.add("glaze", (214, 224, 228), box(g.uniform(0.3, 0.8, 3), (g.uniform(-2.7, 2.7), g.uniform(-4.0, -2.4), g.uniform(0.0, 0.5)), rot(*g.uniform(0, 90, 3)), r=0.05))
    p.add("notices", NONE, note("ice", 5, 1.43, (0, -2.12, 6.6)))
    for i in range(6):
        p.add("paint", DARK, box((2.6, 0.1, 0.16), (-2.0, -2.12, 4.1 + i * 0.26), r=0))
    p.add("prints", NONE, card(0.8, 0.8, PRINT["dial1"], (2.4, -2.13, 4.7)))
    p.add("steel", GREY, rod((3.2, 0.4, 8.8), (3.2, 0.4, 13), 0.3, 10), rod((2.4, 0.4, 8.8), (2.4, 0.4, 13), 0.18, 8))


@prop("wash_trough", "exact")
def wash_trough(p):  # back against a wall at +Y, 9 wide
    c = (186, 192, 194)
    p.add("steel", c, slab([(-1.5, 3.3), (-1.5, 2.9), (-1.0, 1.9), (0.9, 1.9), (0.9, 5.4), (0.78, 5.4), (0.78, 2.1), (-0.9, 2.1), (-1.36, 2.96), (-1.36, 3.3)], 9, (0, 0, 0), rot(z=90)))
    for x in (-4.45, 4.45):
        p.add("steel", c, slab([(-1.5, 3.3), (-1.5, 2.9), (-1.0, 1.9), (0.9, 1.9), (0.9, 3.3)], 0.08, (x, 0, 0), rot(z=90)))
    for x in (-3.8, 3.8):
        p.add("steel", GREY, rod((x, 0.2, 0), (x, 0.2, 2), 0.14, 8))
    p.add("steel", GREY, rod((-4.6, 0.7, 4.9), (4.6, 0.7, 4.9), 0.1, 8))
    for x in (-3, 0, 3):
        p.add("steel", CHROME, tube(curve([(x, 0.7, 4.9), (x, 0.1, 5.0), (x, -0.4, 4.7), (x, -0.45, 4.3)], 4), 0.08, 7), box((0.6, 0.1, 0.1), (x, 0.5, 5.15), r=0.03))
    p.add("paint", WHITE, box((3.4, 0.06, 2.1), (0, 0.92, 7), r=0.02))
    p.add("notices", NONE, note("hygiene", 3.3, 2.0, (0, 0.88, 7)))


@prop("hose_reel", "none")
def hose_reel(p):  # on a wall at +Y, origin at its middle
    p.add("paint", RED, *[rod((0, y, 0), (0, y - 0.08, 0), 1.3, 24) for y in (-0.2, -0.95)])
    p.add("rubber", (62, 66, 66), *[ring((0, -0.35 - i * 0.24, 0), 1.0, 0.13, rot(x=90), 22, 7) for i in range(3)], tube(curve([(0.9, -0.6, -0.4), (1.0, -0.7, -2.0), (0.8, -0.8, -3.6), (0.1, -1.0, -4.4)], 5), 0.12, 7))
    p.add("steel", CHROME, rod((0.1, -1.0, -4.4), (-0.4, -1.1, -4.6), 0.14, 8, end=0.08), rod((0, -0.95, 0), (0, -1.15, 0), 0.24, 12))


@prop("apron_hooks", "none")
def apron_hooks(p):  # on a wall at +Y, origin on the floor below
    p.add("planks", TIMBER, box((7, 0.16, 0.5), (0, -0.08, 6.2), r=0.03))
    for i in range(5):
        x = -2.8 + i * 1.4
        p.add("steel", GREY, tube([(x, -0.1, 6.2), (x, -0.5, 6.1), (x, -0.55, 6.35)], 0.05, 5))
        if i in (0, 1, 3):
            c = [(206, 152, 48), (206, 152, 48), 0, (222, 222, 214)][i]
            o = [(-0.7, 0), (0.7, 0), (0.75, 2.6), (0.3, 3.5), (0.08, 4.3), (-0.08, 4.3), (-0.3, 3.5), (-0.75, 2.6)]
            p.add("plastic", c, slab(o, 0.14, (x, -0.42, 2.0), rot(z=4 * i - 5, x=3), r=0.05))
    for i in range(4):
        for k in (-0.24, 0.24):
            x, y = -2.6 + i * 1.7 + k, -0.8 + 0.1 * (i % 2)
            p.add("rubber", (52, 74, 56) if i % 2 else (40, 42, 42), lathe([(0, 0), (0.24, 0), (0.26, 1.4), (0.2, 1.4), (0, 0.2)], 10, (x, y, 0.06)), box((0.42, 0.95, 0.42), (x, y - 0.25, 0.24), r=0.14))


@prop("auction_board", "none")
def auction_board(p):  # on a wall at +Y, origin at its middle
    p.add("planks", (120, 96, 70), box((9.6, 0.2, 6.2), (0, -0.1, 0), r=0.04), box((8, 0.5, 0.12), (0, -0.4, -3.05), r=0.03))
    p.add("notices", NONE, note("auction", 9.1, 5.87, (0, -0.205, 0)))
    p.add("plaster", (228, 226, 216), rod((-1, -0.45, -2.93), (-0.6, -0.42, -2.93), 0.06, 6))


@prop("floor_gutter", "none")
def floor_gutter(p):  # 12 studs of grating along X, let into the floor
    p.add("rubber", (22, 24, 24), box((12, 1.3, 0.02), (0, 0, 0.012), r=0))
    for s in (-1, 1):
        p.add("steel", GREY, box((12, 0.12, 0.05), (0, s * 0.68, 0.02), r=0))
    p.add("steel", GREY, *[box((0.1, 1.3, 0.05), (-5.8 + i * 0.4, 0, 0.022), r=0) for i in range(30)])


@prop("torn_curtain", "none")
def torn_curtain(p):  # what's left of a strip curtain, 12 wide, hangs from the origin
    p.add("steel", GREY, box((12, 0.24, 0.3), (0, 0, -0.15), r=0.02))
    g = rng(8)
    for i in range(16):
        if g.random() < 0.25:
            continue
        long = g.uniform(0.6, 2.2)
        p.add("plastic", (178, 186, 170), box((0.72, 0.05, long), (-5.6 + i * 0.75, g.normal(0, 0.04), -0.2 - long / 2), rot(x=g.normal(0, 5), z=g.normal(0, 8)), r=0), clear=0.35)


def wall_sign(id, name, w, h):
    @prop(id, "none")
    def make(p):  # on a wall at +Y, origin at its middle
        p.add("paint", (28, 46, 66), box((w + 0.3, 0.26, h + 0.3), (0, -0.13, 0), r=0.04))
        p.add("notices", NONE, note(name, w, h, (0, -0.27, 0)))


wall_sign("sign_fish_hall", "fish_hall", 26, 4.02)
wall_sign("sign_plaque", "plaque", 2.6, 1.3)


@prop("sign_boat_yard", "none")
def sign_boat_yard(p):  # painted straight on the shed, 52 long
    p.add("notices", NONE, note("boat_yard", 52, 8.98, (0, -0.03, 0)))


# --- The boat shed ---------------------------------------------------------------------


def cage_panel(id, w, h, low=0.0):
    @prop(id, "none")
    def make(p):  # wire in a frame along X; an invisible box in the layout does the blocking
        c = (150, 154, 154)
        for x in (-w / 2, w / 2):
            p.add("steel", c, box((0.24, 0.24, h - low), (x, 0, (h + low) / 2), r=0.02))
        for z in (low + 0.12, h - 0.12) + ((5.5,) if low == 0 else ()):
            p.add("steel", c, box((w, 0.2, 0.2), (0, 0, z), r=0.02))
        p.add("netting", (178, 182, 184), card(w, h - low, (0, 0, w, h - low), (0, 0, (h + low) / 2), both=True))


cage_panel("cage_panel", 8.33, 11)
cage_panel("cage_panel_wide", 8.62, 11)
cage_panel("cage_lintel", 4.4, 11, 8.1)


@prop("cage_notice", "none")
def cage_notice(p):  # origin at its middle, hangs at +Y
    p.add("paint", RED, box((3.4, 0.1, 1.7), (0, 0, 0), r=0.03))
    p.add("notices", NONE, note("cage", 3.3, 1.57, (0, -0.055, 0)))


def door(p, w, h, c):
    p.add("steel", GREY, box((2 * w + 0.6, 0.4, 0.4), (w / 2, -0.4, h + 0.5), r=0.03))
    p.add("ribbed", c, box((w, 0.16, h), (0, -0.42, h / 2 + 0.15), r=0))
    for x in (-w / 2 + 0.2, w / 2 - 0.2):
        p.add("paint", c, box((0.4, 0.3, h), (x, -0.44, h / 2 + 0.15), r=0.03))
    for z in (0.4, h / 2, h - 0.1):
        p.add("paint", c, box((w, 0.3, 0.4), (0, -0.44, z), r=0.03))
    p.add("paint", c, beam((-w / 2 + 0.3, -0.52, 0.5), (w / 2 - 0.3, -0.52, h / 2), 0.14, 0.34))
    for x in (-w * 0.3, w * 0.3):
        p.add("steel", IRON, box((0.4, 0.14, 1.1), (x, -0.62, h + 0.2), r=0.03), rod((x, -0.66, h + 0.78), (x, -0.3, h + 0.78), 0.32, 14))
    p.add("steel", CHROME, tube(curve([(w / 2 - 0.9, -0.5, 3.4), (w / 2 - 0.9, -0.85, 3.6), (w / 2 - 0.9, -0.85, 4.6), (w / 2 - 0.9, -0.5, 4.8)], 4), 0.09, 7))


@prop("sheet_door", "none")
def sheet_door(p):  # a sliding gate 14 by 12 pushed open, on a wall at +Y, with its rail
    door(p, 14, 12, (84, 108, 112))


@prop("sheet_door_tall", "none")
def sheet_door_tall(p):
    door(p, 20, 16, (126, 72, 54))


@prop("chain_hoist", "none")
def chain_hoist(p):  # runs on a beam 46 long along Y, hung from the origin
    c = (196, 150, 52)
    p.add("paint", c, box((0.9, 46, 0.14), (0, 0, -0.5), r=0), box((0.9, 46, 0.14), (0, 0, -1.7), r=0), box((0.14, 46, 1.1), (0, 0, -1.1), r=0))
    p.add("prints", NONE, *[card(4, 0.8, PRINT["stripes"], (s * 0.09, 9 * s, -1.1), side(s)) for s in (-1, 1)])
    y = 4
    p.add("paint", (70, 84, 96), box((1.8, 2.6, 0.9), (0, y, -2.3), r=0.1), rod((-0.9, y - 1.6, -2.9), (-0.9, y + 1.6, -2.9), 0.7, 14, r=0.08))
    p.add("steel", IRON, *[rod((0.1, y + d, -3.0), (0.1, y + d, -9.0), 0.06, 5) for d in (-0.2, 0.2)], *[rod((1.2, y + d, -2.6), (1.2, y + d, -13), 0.04, 5) for d in (-0.4, 0.3)])
    p.add("paint", YELLOW, box((0.9, 1.3, 1.5), (0.1, y, -9.6), r=0.18))
    p.add("steel", IRON, tube(curve([(0.1, y, -10.2), (0.1, y, -10.8), (0.1, y - 0.6, -11.3), (0.1, y, -11.9), (0.1, y + 0.6, -11.4)], 5), 0.15, 8))


def outboard(p, at, turn, tone):
    put = lambda q: np.asarray(at, float) + turn @ np.asarray(q, float)
    p.add("paint", tone, loft([[put((x * k, y * k + 0.1, z)) for x, y in ((-0.7, -1), (0.7, -1), (0.8, 0.6), (0.4, 1.2), (-0.4, 1.2), (-0.8, 0.6))] for k, z in ((0.8, 0.0), (1, 0.3), (1, 1.3), (0.72, 1.8))], angle=50))
    p.add("paint", (60, 64, 66), beam(put((0, 0.2, 0.1)), put((0, 0.2, -3.1)), 0.5, 0.8, r=0.08), rod(put((0, -0.9, -3.2)), put((0, 0.8, -3.2)), 0.28, 10, r=0.1), slab([(-0.6, 0), (0.6, 0), (0.2, -1.1), (-0.1, -1.1)], 0.1, put((0, 0.2, -3.3)), turn @ rot(z=90)))
    for i in range(3):
        a = i * 2 * math.pi / 3
        p.add("steel", (176, 168, 140), slab([(-0.1, 0), (0.1, 0), (0.3, 0.75), (-0.22, 0.8)], 0.06, put((0, 0.95, -3.2)), turn @ rot(y=math.degrees(a)) @ rot(z=28)))
    p.add("rubber", BLACK, rod(put((0, -1.0, 0.5)), put((0.2, -2.4, 0.8)), 0.12, 8))
    for s in (-1, 1):
        c = card(1.5, 0.48, NOTE["engine"], put((s * 0.83, 0.0, 0.85)), turn @ side(s))
        p.add("notices", NONE, c)


@prop("outboard_rack", "exact")
def outboard_rack(p):  # three engines on a trestle, 9 wide
    for x in (-4.3, 4.3):
        for s in (-1, 1):
            p.add("planks", TIMBER, beam((x, s * 1.6, 0), (x, 0, 4.7), 0.4, 0.4))
        p.add("planks", TIMBER, box((0.3, 2.2, 0.3), (x, 0, 1.4)))
    p.add("planks", TIMBER, box((9, 0.5, 0.9), (0, 0, 4.5), r=0.04))
    for x, c, t in ((-2.7, (54, 78, 104), 4), (0.1, (150, 52, 40), -6), (2.8, (54, 78, 104), 2)):
        outboard(p, (x, -0.5, 4.5), rot(z=180 + t), c)


@prop("oar_rack", "none")
def oar_rack(p):  # on a wall at +Y, origin at its middle, 11 wide
    for x in (-3.4, 3.4):
        p.add("planks", WET, box((0.3, 0.2, 4.4), (x, -0.1, 0), r=0.02), *[box((0.24, 1.0, 0.24), (x, -0.5, z), rot(x=8), r=0.03) for z in (-1.6, -0.5, 0.6, 1.7)])
    for i, z in enumerate((-1.4, -0.3, 0.8, 1.9)):
        s = 1 if i % 2 else -1
        p.add("planks", TIMBER, rod((-4.6 * s, -0.5, z + 0.1), (3.2 * s, -0.5, z + 0.1), 0.11, 8), slab([(0, -0.1), (0.7, -0.34), (2.4, -0.38), (2.6, 0), (2.4, 0.38), (0.7, 0.34), (0, 0.1)], 0.1, (3.0 * s, -0.5, z + 0.1), rot(z=0 if s > 0 else 180), r=0.03))
        p.add("paint", RED if i % 2 else BLUE, slab([(1.7, -0.37), (2.4, -0.39), (2.61, 0), (2.4, 0.39), (1.7, 0.37)], 0.12, (3.0 * s, -0.5, z + 0.1), rot(z=0 if s > 0 else 180)))


@prop("paint_tins", "none")
def paint_tins(p):
    g = rng(44)
    for i, (x, y, z, c) in enumerate(((0, 0, 0, RED), (0.9, 0.2, 0, WHITE), (0.4, 0.9, 0, BLUE), (0.45, 0.35, 0.95, (70, 98, 84)), (-1.0, 0.7, 0, WHITE))):
        p.add("steel", (166, 168, 166), lathe([(0, 0.02), (0.4, 0), (0.4, 0.9), (0.43, 0.93), (0.36, 0.93), (0.34, 0.84), (0, 0.84)], 14, (x, y, z)))
        p.add("paint", c, lathe([(0.405, 0.2), (0.41, 0.2), (0.41, 0.7), (0.405, 0.7)], 14, (x, y, z)), rod((x, y, z + 0.84), (x, y, z + 0.86), 0.33, 12))
    p.add("paint", RED, lathe([(0, 0), (1.0, 0), (0.8, 0.02), (0, 0.03)], 13, (-0.6, -1.1, 0)))
    p.add("planks", TIMBER, beam((-0.9, -0.9, 0.08), (-0.2, -1.5, 0.1), 0.14, 0.08))


@prop("rope_coils", "none")
def rope_coils(p):  # on the floor
    coil(p, (0, 0, 0), 1.3, 5, 1)
    coil(p, (2.6, 0.5, 0), 0.9, 4, 2, (86, 118, 140))


# --- The banks and the bridge -------------------------------------------------------------


@prop("reeds", "none")
def reeds(p):  # a patch at the water's edge, 6 wide
    g = rng(91)
    for i in range(15):
        x, y, t = g.uniform(-3, 3), g.uniform(-2, 2), g.uniform(0, 180)
        k = g.uniform(0.8, 1.25)
        c = card(3.0 * k, 5.6 * k, (0.01, 0, 0.99, 0.995), (0, 0, 2.8 * k), rot(z=t), both=True)
        c.move((x, y, -0.3), rot(x=g.normal(0, 5), y=g.normal(0, 5)))
        c.n = [np.tile(unit((0.0, 0.0, 1.0)), (len(f), 1)) for f in c.f]
        p.add("leaf_grass", NONE, c)
    for i in range(9):
        x, y, h = g.uniform(-2.6, 2.6), g.uniform(-1.6, 1.6), g.uniform(5.2, 7.4)
        lean = (x + g.normal(0, 0.5), y + g.normal(0, 0.5), h)
        p.add("planks", (128, 120, 72), rod((x, y, -0.3), lean, 0.045, 4))
        d = unit(np.subtract(lean, (x, y, -0.3)))
        p.add("cloth", (96, 66, 42), rod(np.subtract(lean, d * 1.3), np.subtract(lean, d * 0.3), 0.15, 7, r=0.05))


@prop("bridge_lamp", "hull")
def bridge_lamp(p):  # iron lamp on a parapet pillar
    c = (46, 58, 54)
    p.add("paint", c, lathe([(0, 0), (0.62, 0), (0.62, 0.3), (0.4, 0.55), (0.3, 1.6), (0.36, 1.75), (0.2, 1.95), (0.15, 9.0), (0.32, 9.2), (0.18, 9.4), (0, 9.4)], 14))
    p.add("paint", c, rod((-1.0, 0, 8.3), (1.0, 0, 8.3), 0.08, 7))
    cage = [(math.cos(a), math.sin(a)) for a in np.arange(6) * math.pi / 3]
    p.add("glass", (218, 214, 190), lathe([(0.42, 9.4), (0.74, 11.2), (0.7, 11.2), (0.38, 9.4)], 6))
    p.add("paint", c, *[beam((0.44 * x, 0.44 * y, 9.4), (0.78 * x, 0.78 * y, 11.2), 0.08, 0.08) for x, y in cage], lathe([(0.95, 11.2), (0.95, 11.3), (0.3, 12.0), (0.12, 12.1), (0.1, 12.6), (0, 12.7)], 6))


@prop("bridge_plate", "none")
def bridge_plate(p):  # weight limit on a post
    p.add("steel", GREY, rod((0, 0.1, 0), (0, 0.1, 9), 0.15, 9))
    p.add("notices", NONE, note("limit", 2.6, 2.6, (0, -0.06, 7.6)))
    p.add("paint", (120, 124, 124), box((2.62, 0.08, 2.62), (0, 0, 7.6), r=0.02))


@prop("halt_board", "exact")
def halt_board(p):  # painted board on trestles across half a lane
    for x in (-3.4, 3.4):
        for s in (-1, 1):
            p.add("planks", TIMBER, beam((x, s * 1.3, 0), (x, 0, 4.4), 0.36, 0.36))
    p.add("planks", TIMBER, box((9, 0.3, 0.9), (0, -0.1, 4.2), r=0.03))
    p.add("prints", NONE, card(8.8, 0.85, PRINT["stripes"], (0, -0.26, 4.2)))
    p.add("paint", WHITE, box((6, 0.16, 2.3), (0, -0.75, 2.4), rot(x=-14), r=0.03))
    p.add("notices", NONE, note("halt", 5.8, 2.23, np.array((0, -0.75, 2.4)) + rot(x=-14) @ np.array((0, -0.09, 0)), rot(x=-14)))


@prop("hedgehog", "hull")
def hedgehog(p):  # three steel beams welded into a cross against cars
    c = (140, 112, 96)
    for d in ((1, 0.15, 0.95), (-0.6, 0.9, 0.95), (-0.45, -1, 0.95)):
        d = unit(d) * 3.1
        m = np.array((0, 0, 2.05))
        u = unit(np.cross(d, (0.3, 0.2, 1)))
        p.add("rust", c, beam(m - d, m + d, 0.7, 0.14, up=u, r=0), beam(m - d + unit(np.cross(d, u)) * 0.28, m + d + unit(np.cross(d, u)) * 0.28, 0.14, 0.7, up=u, r=0))


@prop("bedroll", "none")
def bedroll(p):  # somebody sleeps under the bridge
    p.add("card", (166, 136, 98), box((4.0, 7.6, 0.12), (0, 0, 0.07), rot(z=3), r=0), box((3.0, 2.6, 0.1), (0.6, -4.2, 0.13), rot(z=24), r=0))
    r = [[(1.45 * k * math.cos(a) + 0.12 * math.sin(y * 1.7), y, 0.4 + 0.34 * k * math.sin(a) + 0.05 * math.sin(y * 3 + a)) for a in np.linspace(0, 2 * math.pi, 14, endpoint=False)] for y, k in ((-3.2, 0.7), (-2.8, 0.95), (-1.4, 1), (0, 0.96), (1.4, 1.04), (2.4, 0.95), (2.7, 0.6))]
    p.add("cloth", (74, 88, 66), loft(r, angle=70))
    p.add("cloth", (150, 140, 120), box((2.2, 1.2, 0.5), (0, 3.1, 0.42), rot(z=8), r=0.22))
    p.add("steel", (150, 152, 150), lathe([(0, 0), (0.42, 0), (0.42, 0.7), (0.38, 0.7), (0.36, 0.06), (0, 0.06)], 14, (2.8, 1.6, 0)))
    for x, y in ((2.7, 0.4), (3.1, 0.0), (2.6, -0.3)):
        t, at = (rot(x=90), (x, y, 0.2)) if x == 3.1 else (rot(), (x, y, 0))
        p.add("plastic", (176, 200, 212), lathe([(0, 0), (0.2, 0), (0.2, 0.9), (0.09, 1.15), (0, 1.15)], 10, at, t), clear=0.45)  # water
        p.add("plastic", (52, 96, 152), lathe([(0.205, 0.4), (0.205, 0.7)], 10, at, t), lathe([(0, 1.15), (0.1, 1.15), (0.1, 1.28), (0, 1.28)], 10, at, t))


@prop("fire_drum", "hull")
def fire_drum(p):  # an oil drum with holes, burnt out
    p.add("rust", (120, 92, 78), lathe([(0, 0.05), (1.0, 0), (0.98, 1.2), (1.04, 1.26), (0.98, 1.32), (0.98, 2.2), (1.04, 2.26), (0.98, 2.32), (0.98, 3.1), (0.9, 3.1), (0.9, 2.2), (0, 2.1)], 20))
    p.add("rubber", (24, 22, 20), *[box((0.36, 0.06, 0.36), (0.97 * math.cos(a), 0.97 * math.sin(a), z), rot(z=math.degrees(a) + 90), r=0) for z in (0.6, 1.7) for a in np.arange(8) * math.pi / 4 + z], rod((0, 0, 2.2), (0, 0, 2.3), 0.9, 16))
    p.add("bark", (52, 46, 42), beam((-0.5, -0.4, 2.3), (0.9, 0.5, 3.8), 0.3, 0.3), beam((0.5, -0.5, 2.3), (-0.7, 0.4, 3.5), 0.26, 0.26))
