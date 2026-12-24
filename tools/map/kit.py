"""Shapes the map's props are made from. Plain numpy, no Blender needed.

Units are studs. +X right, +Z up, and a prop's front faces -Y. Every corner
carries its own normal, so rounded edges shade softly and flat faces stay flat.
A prop is split by surface: each (surface, colour) becomes one MeshPart that
uses the shared tiling surface of that name, tinted with that colour.
"""
import math

import numpy as np


def rot(x=0.0, y=0.0, z=0.0):
    a, b, c = np.radians([x, y, z])
    rx = np.array([[1, 0, 0], [0, math.cos(a), -math.sin(a)], [0, math.sin(a), math.cos(a)]])
    ry = np.array([[math.cos(b), 0, math.sin(b)], [0, 1, 0], [-math.sin(b), 0, math.cos(b)]])
    rz = np.array([[math.cos(c), -math.sin(c), 0], [math.sin(c), math.cos(c), 0], [0, 0, 1]])
    return rz @ ry @ rx


def unit(v):
    v = np.asarray(v, float)
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-9)


class Shape:
    """verts (n,3); faces: index lists; normals: one (k,3) array per face; uvs: same or None."""

    def __init__(self, verts, faces, normals=None, uvs=None, angle=35):
        self.v = np.asarray(verts, float)
        self.f = [list(f) for f in faces]
        self.uv = uvs
        if normals is None:
            self._outward()
            self._shade(angle)
        else:
            self.n = normals
            for i, f in enumerate(self.f):
                if np.dot(self._face(f), self.n[i].sum(0)) < 0:
                    self.f[i] = f[::-1]
                    self.n[i] = self.n[i][::-1]
                    if self.uv:
                        self.uv[i] = self.uv[i][::-1]

    def _face(self, f):
        p = self.v[f]
        q = np.roll(p, -1, 0)
        return np.cross(p, q).sum(0)

    def _outward(self):
        mid = self.v.mean(0)
        volume = sum(np.dot(self._face(f), self.v[f].mean(0) - mid) for f in self.f)
        if volume < 0:
            self.f = [f[::-1] for f in self.f]
            if self.uv:
                self.uv = [u[::-1] for u in self.uv]

    def _shade(self, angle):
        raw = np.array([self._face(f) for f in self.f])
        flat = unit(raw)
        at = {}
        keys = [tuple(k) for k in np.round(self.v, 4)]
        for i, f in enumerate(self.f):
            for j in f:
                at.setdefault(keys[j], []).append(i)
        limit = math.cos(math.radians(angle))
        self.n = []
        for i, f in enumerate(self.f):
            rows = []
            for j in f:
                near = [k for k in at[keys[j]] if flat[k] @ flat[i] >= limit]
                rows.append(raw[near].sum(0))
            self.n.append(unit(rows))

    def move(self, at=(0, 0, 0), turn=None, scale=None):
        if scale is not None:
            s = np.broadcast_to(np.asarray(scale, float), 3)
            self.v = self.v * s
            self.n = [unit(n / s) for n in self.n]
            if np.prod(s) < 0:
                self.f = [f[::-1] for f in self.f]
                self.n = [n[::-1] for n in self.n]
                self.uv = [u[::-1] for u in self.uv] if self.uv else None
        if turn is not None:
            self.v = self.v @ turn.T
            self.n = [n @ turn.T for n in self.n]
        self.v = self.v + np.asarray(at, float)
        return self


# Nobody sees a round thing miss its circle by this much, in studs.
MISS = 0.006


def enough(radius, sides, least):
    """No more sides than a round thing this thick needs."""
    if radius <= MISS:
        return min(sides, least)
    return min(sides, max(least, math.ceil(math.pi / math.acos(1 - MISS / radius))))


def box(size, at=(0, 0, 0), turn=None, r=0.03):
    """A box with rounded edges, centred on `at`."""
    h = np.asarray(size, float) / 2
    r = min(r, h.min() * 0.6)
    if r <= 0.0201 and np.sort(h)[1] < 0.15:
        r = 0  # a thin bar: its rounding is too small to see
    if r <= 0:
        verts, faces, normals = [], [], []
        for ax in range(3):
            u, w = [a for a in range(3) if a != ax]
            for s in (-1, 1):
                n = np.zeros(3)
                n[ax] = s
                k = len(verts)
                for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                    p = np.zeros(3)
                    p[ax], p[u], p[w] = s * h[ax], a * h[u], b * h[w]
                    verts.append(p)
                faces.append([k, k + 1, k + 2, k + 3])
                normals.append(np.tile(n, (4, 1)))
        return Shape(verts, faces, normals).move(at, turn)
    verts, vn, index = [], [], {}
    for ax in range(3):
        for s in np.ndindex(2, 2, 2):
            sign = np.array(s) * 2 - 1
            p = sign * (h - r)
            p[ax] = sign[ax] * h[ax]
            n = np.zeros(3)
            n[ax] = sign[ax]
            index[(ax, *s)] = len(verts)
            verts.append(p)
            vn.append(n)
    faces = []
    for ax in range(3):
        u, w = [a for a in range(3) if a != ax]
        for s in (0, 1):
            ring = []
            for a, b in ((0, 0), (1, 0), (1, 1), (0, 1)):
                k = [0, 0, 0]
                k[ax], k[u], k[w] = s, a, b
                ring.append(index[(ax, *k)])
            faces.append(ring)
    for ax in range(3):  # edges running along ax
        u, w = [a for a in range(3) if a != ax]
        for a, b in np.ndindex(2, 2):
            k0, k1 = [0, 0, 0], [0, 0, 0]
            k0[ax], k1[ax] = 0, 1
            for k in (k0, k1):
                k[u], k[w] = a, b
            faces.append([index[(u, *k0)], index[(u, *k1)], index[(w, *k1)], index[(w, *k0)]])
    for s in np.ndindex(2, 2, 2):
        faces.append([index[(ax, *s)] for ax in range(3)])
    vn = np.array(vn)
    return Shape(verts, faces, [vn[f] for f in faces]).move(at, turn)


def beam(a, b, w, h=None, r=0.02, up=(0, 0, 1)):
    """A bar from a to b, w wide and h tall."""
    a, b = np.asarray(a, float), np.asarray(b, float)
    x = unit(b - a)
    up = np.asarray(up, float)
    if abs(x @ up) > 0.98:
        up = np.array([0, 1.0, 0])
    y = unit(np.cross(up, x))
    turn = np.stack([x, y, np.cross(x, y)], 1)
    return box((np.linalg.norm(b - a), w, h or w), (a + b) / 2, turn, r)


def lathe(profile, sides=16, at=(0, 0, 0), turn=None, angle=35, spin=0.0):
    """Turns (radius, height) points round Z. Ends at radius 0 close up."""
    sides = enough(max(radius for radius, _ in profile), sides, 6)
    verts, rings = [], []
    for radius, z in profile:
        if radius < 1e-5:
            rings.append([len(verts)] * sides)
            verts.append((0, 0, z))
        else:
            rings.append(list(range(len(verts), len(verts) + sides)))
            for i in range(sides):
                a = 2 * math.pi * i / sides + spin
                verts.append((radius * math.cos(a), radius * math.sin(a), z))
    faces = []
    for p, q in zip(rings, rings[1:]):
        for i in range(sides):
            j = (i + 1) % sides
            f = []
            for k in (p[i], p[j], q[j], q[i]):
                if k not in f:
                    f.append(k)
            if len(f) > 2:
                faces.append(f)
    return Shape(verts, faces, angle=angle).move(at, turn)


def rod(a, b, radius, sides=12, r=0.0, end=None):
    """A round bar from a to b, r rounds its rims, `end` = radius at b."""
    a, b = np.asarray(a, float), np.asarray(b, float)
    length = np.linalg.norm(b - a)
    e = radius if end is None else end
    prof = [(0, 0), (radius, 0), (e, length), (0, length)]
    if r > 0:
        prof = [(0, 0), (radius - r, 0), (radius, r), (e, length - r), (e - r, length), (0, length)]
    z = unit(b - a)
    x = unit(np.cross((0, 1, 0) if abs(z[1]) < 0.9 else (1, 0, 0), z))
    return lathe(prof, sides).move(a, np.stack([x, np.cross(z, x), z], 1))


def tube(path, radius, sides=8):
    """A bent pipe or cable through the given points."""
    sides = enough(radius, sides, 5)
    p = np.asarray(path, float)
    t = unit(np.gradient(p, axis=0))
    side = unit(np.cross(t[0], (0, 0, 1) if abs(t[0][2]) < 0.9 else (1, 0, 0)))
    verts, faces = [], []
    for i in range(len(p)):
        side = unit(side - t[i] * (side @ t[i]))
        up = np.cross(t[i], side)
        for k in range(sides):
            a = 2 * math.pi * k / sides
            verts.append(p[i] + radius * (math.cos(a) * side + math.sin(a) * up))
    for i in range(len(p) - 1):
        for k in range(sides):
            j = (k + 1) % sides
            faces.append([i * sides + k, i * sides + j, (i + 1) * sides + j, (i + 1) * sides + k])
    faces.append(list(range(sides))[::-1])
    faces.append([(len(p) - 1) * sides + k for k in range(sides)])
    return Shape(verts, faces, angle=50)


def curve(points, steps=8):
    """Smooth path through points (Catmull-Rom)."""
    p = np.asarray(points, float)
    p = np.concatenate([[2 * p[0] - p[1]], p, [2 * p[-1] - p[-2]]])
    out = []
    for i in range(1, len(p) - 2):
        for t in np.linspace(0, 1, steps, endpoint=False):
            a, b, c, d = p[i - 1 : i + 3]
            out.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t**2 + (3 * b - a - 3 * c + d) * t**3))
    return np.array(out + [p[-2]])


def _ears(poly):
    """Splits a simple outline (counter-clockwise) into triangles."""
    idx = list(range(len(poly)))
    out = []
    def cross(a, b, c):
        return (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
    guard = 0
    while len(idx) > 3 and guard < 9999:
        best = None
        for i in range(len(idx)):
            guard += 1
            a, b, c = idx[i - 1], idx[i], idx[(i + 1) % len(idx)]
            pa, pb, pc = poly[a], poly[b], poly[c]
            area = cross(pa, pb, pc)
            if area <= 1e-9:
                continue
            if any(
                cross(pa, pb, poly[k]) >= -1e-9 and cross(pb, pc, poly[k]) >= -1e-9 and cross(pc, pa, poly[k]) >= -1e-9
                for k in idx
                if k not in (a, b, c)
            ):
                continue
            longest = max(math.dist(pa, pb), math.dist(pb, pc), math.dist(pc, pa))
            score = area / longest**2
            if best is None or score > best[0]:
                best = (score, i, (a, b, c))
        if best is None:
            idx.pop(0)
            continue
        out.append(best[2])
        idx.pop(best[1])
    out.append(tuple(idx))
    return out


def slab(outline, depth, at=(0, 0, 0), turn=None, r=0.0, angle=35):
    """An (x, z) outline given thickness along Y, with its rims rounded by r."""
    p = np.asarray(outline, float)
    if 0.5 * np.sum(p[:, 0] * np.roll(p[:, 1], -1) - np.roll(p[:, 0], -1) * p[:, 1]) < 0:
        p = p[::-1]
    n = len(p)
    inner = p
    if r > 0:
        e = unit(np.roll(p, -1, 0) - p)
        out = np.stack([e[:, 1], -e[:, 0]], 1)
        prev = np.roll(out, 1, 0)
        half = unit(out + prev)
        inner = p - half * (r / np.maximum((half * out).sum(1), 0.5))[:, None]
    h = depth / 2
    rings = [(inner, -h), (p, -h + r), (p, h - r), (inner, h)] if r > 0 else [(p, -h), (p, h)]
    verts = np.concatenate([np.stack([q[:, 0], np.full(n, y), q[:, 1]], 1) for q, y in rings])
    faces = []
    for k in range(len(rings) - 1):
        for i in range(n):
            j = (i + 1) % n
            faces.append([k * n + i, k * n + j, (k + 1) * n + j, (k + 1) * n + i])
    last = (len(rings) - 1) * n
    for t in _ears(p):
        faces.append(list(t)[::-1])
        faces.append([last + i for i in t])
    return Shape(verts, faces, angle=angle).move(at, turn)


def loft(rings, close=True, angle=40):
    """Skin over rings that all have the same number of points."""
    n = len(rings[0])
    verts = np.concatenate([np.asarray(r, float) for r in rings])
    faces = []
    for k in range(len(rings) - 1):
        for i in range(n):
            j = (i + 1) % n
            faces.append([k * n + i, k * n + j, (k + 1) * n + j, (k + 1) * n + i])
    if close:
        faces.append(list(range(n))[::-1])
        faces.append([(len(rings) - 1) * n + i for i in range(n)])
    return Shape(verts, faces, angle=angle)


def card(w, h, uv, at=(0, 0, 0), turn=None, normals=None, both=False, cut=1, bend=0.0):
    """A flat picture facing -Y, centred on `at`. uv = (u0, v0, u1, v1), v up."""
    verts, uvs = [], []
    for j in range(cut + 1):
        for i in range(2):
            t = j / cut
            verts.append((w * (i - 0.5), bend * t * t, h * (t - 0.5)))
            uvs.append((uv[0] + (uv[2] - uv[0]) * i, uv[1] + (uv[3] - uv[1]) * t))
    faces = [[2 * j, 2 * j + 1, 2 * j + 3, 2 * j + 2] for j in range(cut)]
    uvs = np.array(uvs)
    n = [np.tile((0.0, -1.0, 0.0), (4, 1)) for _ in faces]
    shape = Shape(verts, faces, n, [uvs[f] for f in faces])
    if both:
        k = len(faces)
        shape.f += [f[::-1] for f in shape.f[:k]]
        shape.n += [-m[::-1] for m in shape.n[:k]]
        shape.uv += [u[::-1] for u in shape.uv[:k]]
    return shape.move(at, turn)


class Prop:
    """collide: "box", "hull", "exact" or "none"."""

    def __init__(self, id, collide="box"):
        self.id, self.collide, self.parts = id, collide, {}

    def add(self, surface, colour, *shapes, clear=0.0, glow=False):
        key = (surface, tuple(colour), clear, glow)
        self.parts.setdefault(key, []).extend(shapes)
        return self

    def merged(self):
        """[(key, verts, faces, corner normals, corner uvs or None)]"""
        out = []
        for key, shapes in self.parts.items():
            v, f, n, uv, base = [], [], [], [], 0
            has_uv = any(s.uv for s in shapes)
            for s in shapes:
                v.append(s.v)
                f += [[i + base for i in face] for face in s.f]
                n += s.n
                if has_uv:
                    uv += s.uv
                base += len(s.v)
            out.append((key, np.concatenate(v), f, n, uv if has_uv else None))
        return out

    def bounds(self):
        v = np.concatenate([s.v for shapes in self.parts.values() for s in shapes])
        return v.min(0), v.max(0)

    def triangles(self):
        return sum(len(f) - 2 for shapes in self.parts.values() for s in shapes for f in s.f)
