"""Draws every picture the effects use: smoke, flames, holes, blood.

    python tools/effects/pictures.py <out folder> [name ...]

Writes one PNG for each name in shared/Effects/Pictures, all from noise and
plain shapes, so they are ours alone. Pictures with several frames are grids
that Roblox plays as flipbooks. A particle's colour comes from its recipe, so
most of these are white and grey. Needs numpy, scipy and pillow.
"""
import math
import sys
import zlib
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, map_coordinates

CELL = 256


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def noise(r, size, power=1.8, low=1.0):
    """Cloudy noise from 0 to 1 that tiles; a higher power is softer."""
    f = np.fft.fftfreq(size) * size
    d = np.hypot(*np.meshgrid(f, f))
    d[0, 0] = 1
    spec = np.fft.fft2(r.normal(size=(size, size))) / np.maximum(d, low) ** power
    spec[0, 0] = 0
    out = np.fft.ifft2(spec).real
    out = (out - out.mean()) / out.std()
    return np.clip(0.5 + out / 5, 0, 1)


def grid(size):
    """x right and y up, from -1 to 1."""
    a = (np.arange(size) + 0.5) / size * 2 - 1
    x, y = np.meshgrid(a, -a)
    return x, y


def rgba(rgb, alpha):
    alpha = np.clip(alpha, 0, 1)
    rgb = np.broadcast_to(np.asarray(rgb, float), (*alpha.shape, 3)) if np.ndim(rgb) == 1 else np.asarray(rgb, float)
    return np.dstack([np.clip(rgb, 0, 1), alpha])


def ring(x, y, r, points, rough, sharp=1.0):
    """How far out an uneven outline lies in each direction, about 1."""
    turn = np.arctan2(y, x)
    out = np.zeros_like(x)
    for k in range(1, points + 1):
        out += np.cos(k * turn + r.uniform(0, 2 * math.pi)) * r.normal() / k**sharp
    return 1 + rough * out


def frames(cells, across):
    """Joins frames to a grid, first one top left, clear at every edge."""
    x, y = grid(cells[0].shape[0])
    edge = smooth(1.0, 0.93, np.maximum(abs(x), abs(y)))
    for c in cells:
        c[..., 3] *= edge
    rows = [np.concatenate(cells[i : i + across], 1) for i in range(0, len(cells), across)]
    return np.concatenate(rows)


# --- Smoke and dust ------------------------------------------------------------


def billows(r, thick, grain, bits):
    """16 frames of a puff that opens up, thins out and tears."""
    x, y = grid(CELL)
    d = np.hypot(x, y)
    count = 26
    a, far = r.uniform(0, 2 * math.pi, count), np.sqrt(r.uniform(0, 1, count))
    bx, by, size = np.cos(a) * far, np.sin(a) * far, r.uniform(0.22, 0.46, count)
    wx, wy, wx2, wy2 = (noise(r, CELL, 1.9, 1.5) for _ in range(4))
    fine, holes = noise(r, CELL, grain, 2), noise(r, CELL, 1.55, 2)
    row, col = np.mgrid[0:CELL, 0:CELL].astype(float)
    cells = []
    for i in range(16):
        t = i / 15
        # The noise turns over while the puff grows, so no two frames look alike.
        near = lambda n, k: map_coordinates(n, [row * (1 - 0.3 * t) + k * t * 60, col * (1 - 0.3 * t) - k * t * 34], order=1, mode="wrap")  # noqa: E731
        twist = 0.75 + 0.5 * t
        u = x + ((near(wx, 1) - 0.5) + 0.5 * (near(wx2, -1.6) - 0.5)) * twist
        v = y + ((near(wy, -1) - 0.5) + 0.5 * (near(wy2, 1.4) - 0.5)) * twist
        spread = 0.42 + 0.22 * t
        high, dense = np.zeros_like(x), np.zeros_like(x)
        for k in range(count):
            q = ((u - bx[k] * spread) ** 2 + (v - by[k] * spread) ** 2) / (size[k] * (0.92 + 0.3 * t)) ** 2
            ball = np.exp(-2.2 * q)
            dense += ball * 0.5
            high = np.maximum(high, ball * size[k])
        high = gaussian_filter(high, 3) + (near(fine, 1) - 0.5) * bits
        gy, gx = np.gradient(high, 2 / CELL)
        lit = gaussian_filter((gy * 0.8 - gx * 0.45) / np.sqrt(1 + gx**2 + gy**2), 7)
        tone = np.clip(0.84 + 0.2 * lit + 0.09 * v + (near(holes, 1) - 0.5) * 0.16, 0.5, 1)
        body = 1 - np.exp(-1.5 * dense)
        torn = body - (0.1 + 0.75 * t) * smooth(0.25, 0.85, 1 - near(holes, 1)) * 0.95 - (near(fine, 1) - 0.5) * bits * 1.6
        alpha = gaussian_filter(smooth(0.0, 1.05, torn), 2.5) * thick * smooth(1, 0.35, d) * (1 - 0.3 * t)
        cells.append(rgba(np.dstack([tone] * 3), alpha))
    return frames(cells, 4)


def smoke(r):
    return billows(r, 1.0, 1.5, 0.12)


def dust(r):
    return billows(r, 1.0, 1.15, 0.3)


def fire(r):
    """16 frames of flames that start over without a jump."""
    x, y = grid(CELL)
    up = (y + 1) / 2
    size = CELL
    big, small = noise(r, size, 1.6, 2), noise(r, size, 1.25, 4)
    lean = noise(r, size, 1.9)
    row, col = np.mgrid[0:size, 0:size].astype(float)
    cells = []
    for i in range(16):
        t = i / 16
        roll = lambda n, k, wide: map_coordinates(n, [row * 0.75 + t * size * k, col * wide], order=1, mode="wrap")  # noqa: E731
        a, b = roll(big, 1, 1.0), roll(small, 2, 1.25)
        bend = (roll(lean, 1, 0.5) - 0.5) * up * 1.1
        wide = 0.6 * (1 - up) ** 0.55 * smooth(0.0, 0.16, up) + 0.02
        body = 1 - np.abs(x + bend) / wide
        heat = body * 1.05 + (a - 0.5) * 2.5 * (0.35 + up) + (b - 0.5) * 1.1 - up * 0.75 + 0.18
        heat = np.where(np.abs(x + bend) < wide * 1.9, heat, -1) * smooth(1.0, 0.72, np.hypot(x, y * 0.98))
        alpha = smooth(0.0, 0.5, heat)
        r_ = smooth(-0.1, 0.35, heat)
        g_ = 0.18 + 0.72 * smooth(0.15, 0.95, heat)
        b_ = 0.04 + 0.6 * smooth(0.55, 1.3, heat)
        cells.append(rgba(np.dstack([0.55 + 0.45 * r_, g_, b_]), alpha))
    return frames(cells, 4)


# --- Shots ---------------------------------------------------------------------


def burning(heat):
    """White in the middle, orange at the edge."""
    return np.dstack([np.ones_like(heat), 0.66 + 0.34 * smooth(0.05, 0.5, heat), 0.36 + 0.64 * smooth(0.15, 0.8, heat)])


def flash(r):
    cells = []
    for _ in range(4):
        x, y = grid(CELL)
        d, turn = np.hypot(x, y), np.arctan2(y, x)
        rough, fine = noise(r, CELL, 1.5, 2), noise(r, CELL, 1.1, 5)
        reach = np.full_like(x, 0.46)
        for _ in range(r.integers(5, 8)):  # tongues of different length
            at, wide, long = r.uniform(-math.pi, math.pi), r.uniform(0.2, 0.5), r.uniform(0.04, 0.3)
            off = np.abs((turn - at + math.pi) % (2 * math.pi) - math.pi)
            reach += long * np.exp(-((off / wide) ** 2))
        heat = 1 - d / (reach * (0.8 + 0.7 * (rough - 0.35)))
        heat = gaussian_filter(heat + (fine - 0.5) * 0.4 * smooth(0.12, 0.5, d), 2.2)
        glow = np.exp(-((d / 0.42) ** 2)) * 0.35
        cells.append(rgba(burning(heat), smooth(0, 0.8, heat) + glow * smooth(1, 0.7, d)))
    return frames(cells, 2)


def jet(r):
    """A tongue from the middle upwards: particles sit with their middle on the muzzle."""
    cells = []
    for _ in range(4):
        x, y = grid(CELL)
        rough, fine = noise(r, CELL, 1.5, 2), noise(r, CELL, 1.1, 5)
        along = np.clip((y + 0.1) / 1.02, 0, 1)
        wide = 0.03 + 0.17 * np.sin(along**0.7 * math.pi) ** 0.9
        side = np.abs(x + (rough - 0.5) * 0.3 * along) / wide
        heat = (1 - side) * 0.9 + (rough - 0.5) * 1.2 * along + (fine - 0.5) * 0.5 - along * 0.32 + 0.12
        heat = gaussian_filter(np.where(side < 1.7, heat, 0) * smooth(1.0, 0.8, along) * smooth(0.0, 0.14, along), 2.2)
        cells.append(rgba(burning(heat), smooth(0, 0.6, heat)))
    return frames(cells, 2)


def glow(r):
    x, y = grid(128)
    d = np.hypot(x, y)
    return rgba((1, 1, 1), np.exp(-((d / 0.28) ** 2)) * 0.7 + np.exp(-((d / 0.5) ** 2)) * 0.3 * smooth(1, 0.6, d))


def spark(r):
    """A thin line along its flight, brighter at the front."""
    x, y = grid(128)
    line = np.exp(-((x / (0.05 + 0.02 * y)) ** 2)) * smooth(-0.95, 0.6, y) * smooth(0.98, 0.8, y)
    halo = np.exp(-((x / 0.16) ** 2)) * smooth(-0.9, 0.7, y) * smooth(0.98, 0.7, y) * 0.22
    return rgba((1, 1, 1), line + halo)


def mote(r):
    x, y = grid(64)
    return rgba((1, 1, 1), smooth(0.9, 0.1, np.hypot(x, y)))


# --- Bits that fly ---------------------------------------------------------------


def shard(r, long, wide, corners):
    """One broken piece: a rough polygon with a light and a dark side."""
    x, y = grid(CELL)
    turn = r.uniform(0, math.pi)
    u, v = (x * math.cos(turn) + y * math.sin(turn)) / long, (-x * math.sin(turn) + y * math.cos(turn)) / wide
    inside = np.full_like(x, 1.0)
    for k in range(corners):
        a = 2 * math.pi * (k + r.uniform(-0.3, 0.3)) / corners
        inside = np.minimum(inside, r.uniform(0.6, 0.95) - (u * math.cos(a) + v * math.sin(a)))
    inside += (noise(r, CELL, 1.3, 4) - 0.5) * 0.25
    split = u * r.normal() + v * r.normal() > r.uniform(-0.2, 0.2)
    tone = np.where(split, 1.0, 0.72) * (0.85 + 0.3 * (noise(r, CELL, 0.9, 3) - 0.5))
    return rgba(np.dstack([gaussian_filter(tone, 1.5)] * 3), smooth(0, 0.06, inside))


def chips(r):
    return frames([shard(r, r.uniform(0.7, 0.95), r.uniform(0.5, 0.8), int(r.integers(4, 7))) for _ in range(4)], 2)


def splinters(r):
    return frames([shard(r, 0.98, r.uniform(0.09, 0.17), int(r.integers(4, 6))) for _ in range(4)], 2)


def shards(r):
    """Slivers of window glass: clear in the middle, bright along the broken edges."""
    cells = []
    for _ in range(4):
        x, y = grid(CELL)
        turn, thin = r.uniform(0, math.pi), r.uniform(0.35, 0.7)
        u, v = (x * math.cos(turn) + y * math.sin(turn)) / 0.7, (-x * math.sin(turn) + y * math.cos(turn)) / thin
        inside = np.full_like(x, 1.0)
        for k in range(int(r.integers(3, 5))):
            a = 2 * math.pi * (k + r.uniform(-0.2, 0.2)) / 3.5
            inside = np.minimum(inside, r.uniform(0.45, 0.7) - (u * math.cos(a) + v * math.sin(a)))
        edge = np.exp(-((inside / 0.05) ** 2))
        glint = np.exp(-(((u - v * 0.6 - r.uniform(-0.2, 0.2)) / 0.12) ** 2))
        cells.append(rgba(np.dstack([0.7 + 0.3 * edge] * 3), smooth(0, 0.03, inside) * np.clip(0.22 + 0.7 * edge + 0.5 * glint, 0, 1)))
    return frames(cells, 2)


def dots(r, count, small, big, wide, tail=0.0):
    x, y = grid(CELL)
    out = np.zeros_like(x)
    for _ in range(count):
        a, d = r.uniform(0, 2 * math.pi), abs(r.normal()) * wide
        cx, cy, s = math.cos(a) * d, math.sin(a) * d, r.uniform(small, big)
        dx, dy = x - cx, y - cy
        away, across = dx * math.cos(a) + dy * math.sin(a), -dx * math.sin(a) + dy * math.cos(a)
        away = np.where(away < 0, away / (1 + tail * d), away)
        out = np.maximum(out, smooth(s, s * 0.6, np.hypot(away, across)))
    return out


def mist(r):
    cells = []
    for _ in range(4):
        x, y = grid(CELL)
        cloud, d = noise(r, CELL, 1.4, 2), np.hypot(x, y)
        haze = smooth(0.38, 0.78, cloud + 0.32 * (1 - d * 1.35)) * smooth(0.95, 0.3, d)
        grains = np.maximum(dots(r, 130, 0.008, 0.03, 0.36), dots(r, 16, 0.012, 0.032, 0.3))
        cells.append(rgba((1, 1, 1), haze * 0.85 + grains * 0.8 * smooth(0.98, 0.8, d)))
    return frames(cells, 2)


def drops(r):
    cells = []
    for _ in range(4):
        a = dots(r, 6, 0.07, 0.24, 0.32, 2.5)
        gy, gx = np.gradient(gaussian_filter(a, 6))
        cells.append(rgba(np.dstack([np.clip(0.85 + 9 * (gx + gy), 0.55, 1.25)] * 3), a))
    return frames(cells, 2)


def ripple(r):
    x, y = grid(CELL)
    d = np.hypot(x, y)
    cells = []
    for i in range(16):
        t = (i + 1) / 16
        out = 0.12 + 0.8 * t**0.7
        a = np.exp(-(((d - out) / 0.045) ** 2)) + 0.5 * np.exp(-(((d - out * 0.62) / 0.05) ** 2)) * (t > 0.2)
        light = 0.75 + 0.25 * y / np.maximum(d, 0.05)
        cells.append(rgba(np.dstack([light] * 3), a * (1 - t) ** 0.7))
    return frames(cells, 4)


# --- Marks ---------------------------------------------------------------------


def layer(under, rgb, alpha):
    """Paints a colour over what is there already."""
    a = np.clip(alpha, 0, 1)[..., None]
    rest = under[..., 3:] * (1 - a)
    total = a + rest
    rgb = np.broadcast_to(np.asarray(rgb, float), under[..., :3].shape)
    mixed = (rgb * a + under[..., :3] * rest) / np.maximum(total, 1e-6)
    return np.dstack([mixed, total[..., 0]])


def shaded(rgb, high, strong):
    """Light from the upper left on a surface of this height."""
    gy, gx = np.gradient(high, 2 / high.shape[0])
    return np.clip(np.asarray(rgb)[None, None] * (1 + strong * (-gx * 0.6 + gy * 0.8))[..., None], 0, 1)


def cracks(r, x, y, count, start, reach, thin):
    out = np.zeros_like(x)
    for _ in range(count):
        a, far = r.uniform(0, 2 * math.pi), reach * r.uniform(0.5, 1)
        px, py = math.cos(a) * start, math.sin(a) * start
        steps = 7
        for k in range(steps):
            a += r.normal() * 0.3
            qx, qy = px + math.cos(a) * (far - start) / steps, py + math.sin(a) * (far - start) / steps
            t = np.clip(((x - px) * (qx - px) + (y - py) * (qy - py)) / ((qx - px) ** 2 + (qy - py) ** 2), 0, 1)
            d = np.hypot(x - px - t * (qx - px), y - py - t * (qy - py))
            out = np.maximum(out, smooth(thin * (1.3 - k / steps), thin * 0.2, d) * (1 - k / steps * 0.7))
            px, py = qx, qy
    return out


def crater(r, inner, outer, bare, deep, soot=0.35, lines=5):
    """A hole with a chipped edge that shows what is under the surface."""
    x, y = grid(CELL)
    d, fine = np.hypot(x, y), noise(r, CELL, 1.2, 3)
    edge = d / (outer * ring(x, y, r, 9, 0.2)) + (fine - 0.5) * 0.5
    hole = d / (inner * ring(x, y, r, 6, 0.12)) + (fine - 0.5) * 0.2
    out = np.zeros((CELL, CELL, 4))
    out[..., :3] = 0.1
    out = layer(out, (0.13, 0.12, 0.11), soot * smooth(0.9, 0.15, d) * (0.5 + fine * 0.7))
    out = layer(out, (0.12, 0.11, 0.1), cracks(r, x, y, lines, outer * 0.6, 0.85, 0.014) * 0.7)
    high = gaussian_filter(-smooth(1.05, 0.2, edge) * 0.32 + (fine - 0.5) * 0.16, 1.6)
    out = layer(out, shaded(bare, high, 0.085), smooth(1.04, 0.94, edge))
    out = layer(out, deep, smooth(1.35, 0.75, hole))
    return out


def hole_stone(r):
    return crater(r, 0.15, 0.4, (0.62, 0.6, 0.57), (0.07, 0.07, 0.065))


def hole_brick(r):
    return crater(r, 0.16, 0.42, (0.72, 0.42, 0.31), (0.12, 0.06, 0.045), 0.25, 4)


def hole_plaster(r):
    out = crater(r, 0.12, 0.6, (0.84, 0.82, 0.77), (0.1, 0.09, 0.08), 0.18, 6)
    x, y = grid(CELL)
    core = np.hypot(x, y) / (0.32 * ring(x, y, r, 8, 0.2))
    out = layer(out, (0.6, 0.55, 0.49), smooth(1.05, 0.9, core) * smooth(0.36, 0.42, core) * 0.8)
    return out


def hole_soil(r):
    x, y = grid(CELL)
    d, fine = np.hypot(x, y), noise(r, CELL, 1.0, 3)
    e = d / (0.6 * ring(x, y, r, 7, 0.14)) + (fine - 0.5) * 0.7
    out = np.zeros((CELL, CELL, 4))
    high = gaussian_filter(np.exp(-(((e - 0.75) / 0.25) ** 2)) * 0.2 + (fine - 0.5) * 0.3, 1.5)
    out = layer(out, shaded((0.33, 0.27, 0.2), high, 0.07), smooth(1.25, 0.6, e) * 0.85)
    return layer(out, (0.1, 0.08, 0.06), smooth(0.62, 0.1, e) * 0.9)


def hole_wood(r):
    x, y = grid(CELL)
    fine = noise(r, CELL, 1.2, 3)
    grain = gaussian_filter(r.normal(size=(CELL, CELL)), (22, 1.3))
    grain /= grain.std()
    d = np.hypot(x / 0.17, y / 0.2)
    torn = np.hypot(x / 0.27, y / 0.62) + grain * 0.16
    out = np.zeros((CELL, CELL, 4))
    out = layer(out, (0.1, 0.075, 0.05), smooth(1.4, 0.6, np.hypot(x / 0.36, y / 0.62)) * 0.35)
    tone = np.clip(1 + grain * 0.14, 0.6, 1.4)[..., None] * np.array([0.72, 0.55, 0.36])
    out = layer(out, np.clip(tone, 0, 1), smooth(1.05, 0.85, torn))
    return layer(out, (0.055, 0.04, 0.03), smooth(1.15, 0.85, d + (fine - 0.5) * 0.35 + grain * 0.05))


def hole_metal(r):
    x, y = grid(CELL)
    d, fine = np.hypot(x, y), noise(r, CELL, 1.1, 3)
    out = np.zeros((CELL, CELL, 4))
    # Paint flaked off a dent, bare metal pushed in round a clean hole.
    flake = d / (0.55 * ring(x, y, r, 11, 0.24, 0.8)) + (fine - 0.5) * 0.3
    out = layer(out, (0.12, 0.11, 0.1), smooth(1.0, 0.4, d) * 0.25)
    high = gaussian_filter(-0.5 * np.exp(-((d / 0.42) ** 2)) + (fine - 0.5) * 0.03, 1.5)
    out = layer(out, shaded((0.52, 0.52, 0.53), high, 0.6), smooth(1.02, 0.93, flake))
    lip = np.exp(-(((d - 0.25 * ring(x, y, r, 5, 0.05)) / 0.045) ** 2))
    out = layer(out, shaded((0.72, 0.72, 0.73), high, 0.7), lip * 0.9)
    return layer(out, (0.03, 0.03, 0.03), smooth(1.06, 0.92, d / (0.21 * ring(x, y, r, 5, 0.07))))


def hole_cloth(r):
    x, y = grid(CELL)
    d, fine = np.hypot(x, y), noise(r, CELL, 0.9, 6)
    e = d / (0.3 * ring(x, y, r, 9, 0.1, 0.8)) + (fine - 0.5) * 0.8
    out = layer(np.zeros((CELL, CELL, 4)), (0.2, 0.18, 0.16), smooth(1.7, 0.9, e) * 0.5)
    return layer(out, (0.05, 0.045, 0.04), smooth(1.1, 0.8, e))


def hole_tile(r):
    out = crater(r, 0.14, 0.33, (0.8, 0.78, 0.74), (0.1, 0.1, 0.1), 0.1, 0)
    x, y = grid(CELL)
    lines = cracks(r, x, y, 9, 0.2, 0.95, 0.016)
    under = layer(np.zeros((CELL, CELL, 4)), (0.93, 0.93, 0.92), gaussian_filter(lines, 1.6) * 0.5)
    under = layer(under, (0.13, 0.13, 0.13), lines * 0.85)
    return layer(under, out[..., :3], out[..., 3])


def scorch(r):
    n = CELL * 2
    x, y = grid(n)
    d, turn = np.hypot(x, y), np.arctan2(y, x)
    soft, fine = noise(r, n, 1.5, 2), noise(r, n, 1.0, 4)
    rays = np.zeros_like(x)
    for _ in range(46):
        a, w = r.uniform(-math.pi, math.pi), r.uniform(0.012, 0.06)
        off = np.abs((turn - a + math.pi) % (2 * math.pi) - math.pi)
        rays += np.exp(-((off / w) ** 2)) * r.uniform(0.2, 0.7) * smooth(r.uniform(0.6, 1.0), 0.2, d)
    dark = smooth(0.62, 0.0, d + (soft - 0.5) * 1.0) * 0.95 + rays * 0.16 * smooth(0.98, 0.6, d)
    alpha = np.clip(dark * (0.55 + fine * 0.8), 0, 0.92) * smooth(1, 0.8, d)
    return rgba((0.055, 0.05, 0.046), alpha)


def blood(alpha, r):
    """Dark, darker still where it is thick, with a wet edge."""
    n = alpha.shape[0]
    deep = gaussian_filter(alpha, n / 40)
    gy, gx = np.gradient(gaussian_filter(alpha, 2.2))
    shine = np.clip((-gx * 0.6 + gy * 0.8) * 5, 0, 0.4)
    tone = 1 - 0.45 * deep + (noise(r, n, 1.4, 2) - 0.5) * 0.3
    rgb = np.dstack([0.32 * tone + shine * 0.5, 0.035 * tone + shine * 0.36, 0.03 * tone + shine * 0.34])
    return rgba(rgb, alpha * (0.72 + 0.24 * deep))


def blood_drops(r):
    x, y = grid(CELL)
    out = np.zeros_like(x)
    for _ in range(r.integers(4, 8)):
        cx, cy, s = r.uniform(-0.62, 0.62), r.uniform(-0.62, 0.62), r.uniform(0.05, 0.17)
        dx, dy = x - cx, y - cy
        out = np.maximum(out, smooth(1.03, 0.93, np.hypot(dx, dy) / (s * ring(dx, dy, r, 7, 0.05, 0.6))))
    return blood(out, r)


# --- Rain on windows ---------------------------------------------------------------

SHEET = 512


def beads(r, count, small, big, long=1.0):
    """Drops on glass that tile: `cover` and how high the water stands."""
    y, x = np.mgrid[0:SHEET, 0:SHEET] / SHEET
    high = np.zeros((SHEET, SHEET))
    for _ in range(count):
        cx, cy, s = r.uniform(), r.uniform(), small + (big - small) * r.uniform() ** 3
        dx, dy = (x - cx + 0.5) % 1 - 0.5, (y - cy + 0.5) % 1 - 0.5
        dx = dx + s * 0.25 * np.sin(dy / s * 1.7 + cx * 9)
        d = np.hypot(dx, dy / np.where(dy < 0, long, 1))
        high = np.maximum(high, np.sqrt(np.clip(1 - (d / s) ** 2, 0, 1)) * s)
    return high


def water(high):
    """Water shows the world upside down: bright at the bottom of a drop, dark at the top."""
    wrap = lambda a, s: gaussian_filter(a, s, mode="wrap")
    slope = np.gradient(wrap(high, 1.2) * SHEET, axis=0)
    tone = np.clip(0.62 - 0.55 * np.tanh(slope * 0.9), 0.12, 1)
    cover = smooth(0, 0.004, wrap(high, 0.8))
    return rgba(np.dstack([tone * 0.95, tone * 0.98, tone]), cover * np.clip(0.35 + 0.5 * np.abs(np.tanh(slope)), 0, 0.85))


def pane_drops(r):
    return water(np.maximum(beads(r, 330, 0.002, 0.008), beads(r, 70, 0.005, 0.016, 1.25)))


def pane_runs(r):
    y, x = np.mgrid[0:SHEET, 0:SHEET] / SHEET
    high = beads(r, 14, 0.008, 0.013, 1.6)
    for _ in range(11):  # the trail a drop leaves: thin, wavy, broken up
        cx, start, long, s = r.uniform(), r.uniform(), r.uniform(0.3, 0.8), r.uniform(0.003, 0.006)
        down = (y - start) % 1
        way = cx + 0.012 * np.sin(2 * math.pi * (down * 2 + r.uniform())) * smooth(0, 0.2, down)
        dx = (x - way + 0.5) % 1 - 0.5
        thick = s * smooth(0, 0.35, down / long) * (down < long) * (0.65 + 0.35 * np.sin(down * r.uniform(40, 80)))
        high = np.maximum(high, np.sqrt(np.clip(1 - (dx / np.maximum(thick, 1e-5)) ** 2, 0, 1)) * thick)
        dy, wide = down - long, s * 2
        head = np.hypot(dx, dy / 1.7)
        high = np.maximum(high, np.sqrt(np.clip(1 - (head / wide) ** 2, 0, 1)) * wide)
    return water(high)


def relief(value):
    """Only light and shadow, laid over cloth of any colour: below 0 darker, above 0 lighter."""
    return rgba(np.where(value[..., None] > 0, 1.0, 0.03) * np.ones(3), np.clip(np.abs(value), 0, 0.85))


def folds(r, along, across, strong):
    """Soft creases, repeating along x, which is the way round the arm."""
    grain = r.normal(size=(SHEET, SHEET))
    soft = gaussian_filter(grain, (across, along), mode=("reflect", "wrap"))
    return soft / np.abs(soft).max() * strong


def edges(y, wide):
    """The two woven edges of a strip: a raised line and the shadow beside it."""
    d = np.minimum(y, 1 - y)
    return 0.16 * np.exp(-((d - wide * 0.5) / (wide * 0.3)) ** 2) - 0.34 * np.exp(-((d - wide * 1.5) / (wide * 0.4)) ** 2)


def cloth_weave(r):
    y, x = np.mgrid[0:SHEET, 0:SHEET] / SHEET
    y = y + folds(r, 60, 60, 0.006)
    n = 64  # threads
    over = (np.floor(x * n) + np.floor(y * n)) % 2
    thread = np.abs(np.sin(math.pi * x * n)) * over + np.abs(np.sin(math.pi * y * n)) * (1 - over)
    holes = np.abs(np.sin(math.pi * x * n)) * np.abs(np.sin(math.pi * y * n))
    value = 0.22 * (thread - 0.75) - 0.2 * (1 - holes) ** 4
    value += folds(r, 70, 7, 0.3) + folds(r, 24, 40, 0.14)
    return relief(value + edges(np.clip(y, 0, 1), 0.018) - 0.03)


def cloth_web(r):
    y, x = np.mgrid[0:SHEET, 0:SHEET] / SHEET
    rib = np.sin(math.pi * y * 26) ** 2
    twill = np.sin(2 * math.pi * (x * 40 + np.where(np.floor(y * 26) % 2 > 0, 1, -1) * y * 20))
    value = 0.3 * (rib - 0.6) + 0.12 * twill + folds(r, 60, 30, 0.1)
    return relief(value + edges(y, 0.03))


def cloth_foam(r):
    """A padded splint: fine pores, dents where it was bent, and its printed ruler and name."""
    from PIL import ImageDraw, ImageFont

    y, x = np.mgrid[0:SHEET, 0:SHEET] / SHEET
    pores = gaussian_filter(r.normal(size=(SHEET, SHEET)), 1.0, mode="wrap")
    value = 0.05 * pores / pores.std() + folds(r, 14, 90, 0.3)
    for at in r.uniform(size=4):  # creased across where it was bent
        d = (x - at - 0.012 * np.sin(y * 7 + at * 9) + 0.5) % 1 - 0.5
        value += -0.3 * np.exp(-((d / 0.006) ** 2)) + 0.16 * np.exp(-(((d - 0.014) / 0.008) ** 2))
    d = np.minimum(y, 1 - y)
    value -= 0.35 * np.exp(-((d / 0.02) ** 2))
    print_ = Image.new("L", (SHEET, SHEET), 0)
    pen = ImageDraw.Draw(print_)
    unit = SHEET / 32
    for i in range(32):
        long = 0.075 if i % 4 == 0 else 0.045
        pen.rectangle([i * unit, SHEET * (0.965 - long), i * unit + SHEET * 0.005, SHEET * 0.965], fill=255)
    font = ImageFont.load_default(size=SHEET * 0.12)
    small = ImageFont.load_default(size=SHEET * 0.055)
    pen.text((SHEET * 0.08, SHEET * 0.12), "SPLINT", font=font, fill=255)
    pen.text((SHEET * 0.08, SHEET * 0.27), "PADDED ALUMINIUM  90 cm", font=small, fill=255)
    ink = np.asarray(print_, float) / 255 * (0.8 + 0.2 * np.tanh(pores / pores.std()))
    return relief(value * (1 - ink) - 0.75 * ink)


SHEETS = [pane_drops, pane_runs, cloth_weave, cloth_web, cloth_foam]
PUFFS = [flash, jet, glow, smoke, dust, fire, spark, chips, splinters, shards, mist, drops, ripple, mote]
MARKS = {
    hole_stone: 3, hole_brick: 2, hole_plaster: 2, hole_wood: 3, hole_metal: 3, hole_soil: 2,
    hole_cloth: 2, hole_tile: 2, scorch: 2, blood_drops: 3,
}  # fmt: skip


def jobs():
    all_ = {f.__name__: f for f in PUFFS + SHEETS}
    for f, count in MARKS.items():
        all_ |= {f"{f.__name__}_{i + 1}": f for i in range(count)}
    return all_


def draw(job):
    out, name = job
    picture = jobs()[name](np.random.default_rng(zlib.crc32(name.encode())))
    # Clear pixels keep the colour next to them, or edges would look dark in the game.
    solid = picture[..., 3] > 0.02
    if solid.any() and not solid.all():
        w = gaussian_filter(solid.astype(float), 6) + 1e-6
        near = np.dstack([gaussian_filter(picture[..., c] * solid, 6) / w for c in range(3)])
        near = np.where(w[..., None] > 1e-3, near, picture[..., :3][solid].mean(0))
        picture[..., :3] = np.where(solid[..., None], picture[..., :3], near)
    Image.fromarray((np.clip(picture, 0, 1) * 255 + 0.5).astype(np.uint8)).save(Path(out) / f"{name}.png")
    return name


if __name__ == "__main__":
    folder = Path(sys.argv[1])
    folder.mkdir(parents=True, exist_ok=True)
    names = sys.argv[2:] or list(jobs())
    with ProcessPoolExecutor() as pool:
        print(len(list(pool.map(draw, [(str(folder), n) for n in names]))), "pictures")
