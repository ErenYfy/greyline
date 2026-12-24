"""Makes the map's tiling surfaces: colour, normal and roughness, all our own.

    python tools/map/textures.py <out folder> [name ...]

Every surface is worked out from a height field that wraps at the edges, so it
tiles with no seam. Colours are kept light and near neutral where the game
tints the surface with a part's own colour (see src/shared/Map/Materials.luau).
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage
from scipy.spatial import cKDTree

N = 1024
Y, X = np.mgrid[0:N, 0:N] / N


def rng(seed):
    return np.random.default_rng(seed)


def noise(seed, scale, power=1.0, aspect=(1.0, 1.0)):
    """Smooth random field, mean 0, spread 1. scale = bumps across the tile."""
    f = np.fft.fft2(rng(seed).standard_normal((N, N)))
    fy = np.fft.fftfreq(N)[:, None] * N * aspect[1]
    fx = np.fft.fftfreq(N)[None, :] * N * aspect[0]
    d = np.sqrt(fx * fx + fy * fy)
    keep = np.exp(-((d / scale) ** 2)) if power == 1 else 1 / (1 + (d / scale) ** power)
    keep[0, 0] = 0
    out = np.fft.ifft2(f * keep).real
    return out / out.std()


def cloud(seed, scale=3):
    """Uneven patches at every size, 0 to 1."""
    n = noise(seed, scale, 2.2)
    return np.clip(0.5 + n * 0.2, 0, 1)


def cells(seed, count, jitter=1.0, stretch=1.0):
    """Nearest and second nearest distance to scattered points, and which one."""
    r = rng(seed)
    side = int(round(count ** 0.5))
    g = (np.stack(np.meshgrid(np.arange(side), np.arange(side)), -1).reshape(-1, 2) + 0.5) / side
    p = (g + r.uniform(-0.5, 0.5, g.shape) * jitter / side) % 1
    tiled = np.concatenate([p + (i, j) for i in (-1, 0, 1) for j in (-1, 0, 1)])
    ids = np.tile(np.arange(len(p)), 9)
    near = np.all((tiled > -0.2) & (tiled < 1.2), axis=1)
    tiled, ids = tiled[near], ids[near]
    d, i = cKDTree(tiled * (1, stretch)).query(np.stack([X.ravel(), Y.ravel() * stretch], 1), k=2, workers=-1)
    return d[:, 0].reshape(N, N) * side, d[:, 1].reshape(N, N) * side, ids[i[:, 0]].reshape(N, N)


def smooth(a, lo, hi):
    t = np.clip((a - lo) / (hi - lo), 0, 1)
    return t * t * (3 - 2 * t)


def blur(a, s):
    return ndimage.gaussian_filter(a, s, mode="wrap")


def colour(rgb):
    return np.array(rgb, float)[None, None] / 255


def mix(a, b, t):
    return a + (b - a) * t[..., None]


def bricks(rows, cols, gap, seed, offset=0.5, soft=0.004):
    """Mask (1 inside a brick), a random number for each brick."""
    y = Y * rows
    row = np.floor(y).astype(int)
    x = X * cols + (row % 2) * offset
    col = np.floor(x).astype(int) % cols
    dx = np.minimum(x % 1, 1 - x % 1) / cols
    dy = np.minimum(y % 1, 1 - y % 1) / rows
    wob = noise(seed + 9, 60) * gap * 0.12
    inside = smooth(np.minimum(dx, dy) + wob, gap / 2 - soft, gap / 2 + soft)
    pick = rng(seed).random((rows, cols, 3))
    return inside, pick[row, col]


SURFACES = {}


def surface(name, bump):
    def add(f):
        SURFACES[name] = (f, bump)
        return f
    return add


def stones(seed, layers):
    h = np.zeros((N, N))
    tone = np.full((N, N), 0.5)
    for i, (count, size, lift) in enumerate(layers):
        d, _, k = cells(seed + i, count)
        r = rng(seed + 50 + i)
        rad = r.uniform(0.35, 1, count + 400)[k] * size
        dome = np.sqrt(np.clip(1 - (d / rad) ** 2, 0, 1))
        top = dome * lift * rad / size
        over = top > h
        h = np.where(over, top, h)
        tone = np.where(over & (dome > 0), r.random(count + 400)[k], tone)
    return h, tone


@surface("asphalt", 2.2)
def asphalt():
    h, tone = stones(1, [(22500, 0.55, 0.5), (10000, 0.5, 0.75), (3600, 0.42, 1.0)])
    base = mix(colour((74, 73, 72)), colour((128, 125, 120)), np.clip(h * 0.9 * (0.4 + tone * 0.8), 0, 1))
    wear = cloud(4, 2.5)
    base = base * (0.84 + 0.28 * wear)[..., None]
    return h + noise(5, 90) * 0.06, base, 0.9 - 0.08 * wear


@surface("concrete", 1.6)
def concrete():
    fine = noise(11, 260)
    big = cloud(12, 2)
    d, _, k = cells(13, 2500)
    pit = smooth(d, 0.05, 0.16) * 1.0
    holes = np.where(rng(14).random(2900)[k] > 0.8, 1 - pit, 0)
    h = fine * 0.08 + big * 0.5 - holes * 0.8 + noise(15, 40) * 0.05
    c = mix(colour((176, 173, 166)), colour((205, 203, 197)), big)
    c = c * (1 + fine * 0.022 + noise(16, 25) * 0.018)[..., None] * (1 - holes * 0.35)[..., None]
    return h, c, 0.86 - 0.1 * big


@surface("screed", 1.5)
def screed():
    """Worn floor of a works hall: matt, sawn joints, trowel marks, stains and hairline cracks."""
    joint, pick = bricks(2, 2, 0.0045, 301, offset=0, soft=0.0012)
    fine, grit = noise(302, 330), noise(303, 120)
    patch, stain = cloud(304, 3), cloud(305, 6)
    # Trowel marks: short arcs that follow each other round scattered middles.
    d, d2, k = cells(306, 150)
    arcs = np.sin(d * 34 + rng(307).random(500)[k] * 6.3) * smooth(1.1 - d, 0, 0.7)
    # Cracks run where two wide cells meet, but only in places.
    a, b, _ = cells(308, 12)
    wander = [np.arange(N)[:, None] + noise(309, 14) * 7 + noise(313, 60) * 1.6, np.arange(N)[None] + noise(314, 14) * 7 + noise(315, 60) * 1.6]
    split = ndimage.map_coordinates(b - a, np.broadcast_arrays(*wander), order=1, mode="grid-wrap")
    crack = (1 - smooth(split, 0.004, 0.014)) * smooth(cloud(310, 4), 0.46, 0.6) * joint
    # Grains of the gravel worn free.
    g, _, n = cells(311, 9000)
    grain = np.where(rng(312).random(9400)[n] > 0.72, 1 - smooth(g, 0.12, 0.3), 0) * smooth(patch, 0.45, 0.7)
    c = mix(colour((150, 147, 140)), colour((186, 183, 174)), patch)
    c = c * (1 + fine * 0.03 + grit * 0.022 + arcs * 0.022)[..., None]
    c = c * (0.93 + 0.1 * pick[..., :1])
    c = mix(c, colour((112, 106, 96)), smooth(stain + fine * 0.02, 0.45, 0.95) * 0.35)
    c = mix(c, colour((206, 200, 188)), grain * 0.35)
    c = mix(c, colour((74, 71, 66)), np.clip((1 - joint) * 0.8 + crack * 0.75, 0, 1))
    h = fine * 0.05 + grit * 0.04 + arcs * 0.03 + grain * 0.1 + joint * 0.9 - crack * 0.6
    return h, c, 0.93 - 0.05 * patch


@surface("slabs", 2.5)
def slabs():
    """Cast concrete paving, 4 slabs across the tile."""
    inside, pick = bricks(4, 4, 0.010, 21, offset=0, soft=0.0022)
    h0, c, r = concrete()
    d, _, _ = cells(23, 900)
    moss = smooth(cloud(22, 5), 0.46, 0.72) * (1 - inside)
    c = c * (0.86 + 0.2 * pick[..., :1]) * (0.42 + 0.58 * inside)[..., None]
    edge = blur(inside, 7)
    c = c * (0.78 + 0.22 * edge)[..., None]
    c = mix(c, colour((78, 88, 48)), moss * 0.7)
    return h0 * 0.35 + inside * 1.4 + pick[..., 1] * 0.15, c, r


@surface("plaster", 0.6)
def plaster():
    """Painted render: fine sand grain and trowel swirls."""
    grain = noise(31, 200)
    trowel = noise(32, 26, aspect=(1, 2.2)) + noise(33, 40, aspect=(2.4, 1))
    big = cloud(34, 2)
    drip = blur(noise(35, 60, aspect=(1, 16)), 2)
    h = grain * 0.13 + trowel * 0.09
    c = colour((226, 223, 215)) * (0.95 + 0.08 * big + grain * 0.009 + np.clip(drip, -2, 2) * 0.008)[..., None]
    return h, np.repeat(c, 1, 2), 0.88 - 0.06 * big


@surface("brick", 3.2)
def brick():
    """Running bond, 12 courses and 4 bricks across the tile."""
    inside, pick = bricks(12, 4, 0.0125, 41)
    grain, big = noise(42, 170), noise(43, 30)
    chips = smooth(noise(44, 45), 1.7, 2.3) * inside
    face = mix(colour((176, 168, 160)), colour((226, 220, 214)), pick[..., 0])
    face = face * (1 + grain * 0.045 + big * 0.03)[..., None]
    mortar = colour((158, 152, 143)) * (1 + grain * 0.05)[..., None]
    c = mix(mortar, face, inside)
    c = c * (0.9 + 0.1 * blur(inside, 5))[..., None]
    h = inside * (1.2 + pick[..., 1] * 0.25) + grain * 0.09 - chips * 0.5
    return h, c, 0.9 - 0.05 * inside


@surface("tiles", 2.2)
def tiles():
    """Glazed wall tiles, 8 x 8."""
    inside, pick = bricks(8, 8, 0.009, 51, offset=0, soft=0.002)
    c = mix(colour((150, 146, 138)), colour((232, 231, 226)), inside) * (0.965 + 0.05 * pick[..., :1])
    tilt = (X * 8 % 1 - 0.5) * (pick[..., 1] - 0.5) + (Y * 8 % 1 - 0.5) * (pick[..., 2] - 0.5)
    return inside * 0.9 + tilt * 0.35, c, 0.85 - 0.68 * inside


@surface("floor", 1.4)
def floor():
    """Worn vinyl tiles in two greys, 4 x 4, laid as a checker."""
    inside, pick = bricks(4, 4, 0.003, 61, offset=0, soft=0.0012)
    check = ((np.floor(X * 4) + np.floor(Y * 4)) % 2)[..., None]
    c = colour((206, 201, 188)) * (1 - check) + colour((150, 152, 146)) * check
    fleck = smooth(noise(62, 240), 0.9, 1.7) - smooth(-noise(63, 240), 0.9, 1.7)
    streak = noise(64, 160, aspect=(1, 12)) + noise(65, 160, aspect=(12, 1))
    dirt = cloud(66, 4)
    c = c * (0.97 + 0.05 * pick[..., :1] + fleck[..., None] * 0.05)
    c = c * (0.84 + 0.2 * dirt)[..., None] * (0.55 + 0.45 * inside)[..., None]
    return inside * 0.7 + streak * 0.012, c, np.clip(0.36 + (1 - dirt) * 0.35 + streak * 0.02, 0.1, 1)


@surface("ceiling", 1.4)
def ceiling():
    """Mineral ceiling tiles in a white grid, 2 x 2."""
    e = np.minimum(np.minimum(X * 2 % 1, 1 - X * 2 % 1), np.minimum(Y * 2 % 1, 1 - Y * 2 % 1)) / 2
    rail = 1 - smooth(e, 0.009, 0.011)
    d, _, k = cells(71, 8100)
    hole = (1 - smooth(d, 0.12, 0.3)) * (rng(72).random(9000)[k] > 0.35) * (1 - rail)
    big = cloud(73, 2)
    c = colour((214, 210, 198)) * (0.93 + 0.09 * big - hole * 0.42)[..., None]
    c = mix(c, colour((226, 225, 220)), rail)
    return rail * 1.3 - hole * 0.6 + noise(74, 120) * 0.05 * (1 - rail), c, 0.93 - 0.4 * rail


@surface("ribbed", 9.0)
def ribbed():
    """Profiled steel sheet, 8 ribs across the tile, running up."""
    p = X * 8 % 1
    h = smooth(p, 0.12, 0.24) * (1 - smooth(p, 0.62, 0.74))
    h = h + 0.05 * np.sin(p * 2 * np.pi * 4) * (h < 0.02)
    big = cloud(81, 3)
    streak = blur(noise(82, 50, aspect=(1, 14)), 1)
    c = colour((222, 222, 219)) * (0.93 + 0.08 * big + streak * 0.012)[..., None]
    shade = np.clip(1 - 0.25 * np.exp(-((p - 0.12) / 0.05) ** 2) - 0.25 * np.exp(-((p - 0.74) / 0.05) ** 2), 0, 1)
    return h, c * shade[..., None], 0.46 + 0.1 * (1 - big) + streak * 0.01


@surface("paint", 0.7)
def paint():
    """Smooth painted steel: faint orange peel and handling marks."""
    peel, big = noise(91, 110), cloud(92, 3)
    scratch = np.clip(noise(93, 300, aspect=(1, 30)) - 2.6, 0, 1)
    c = colour((225, 225, 223)) * (0.95 + 0.06 * big - scratch * 0.12)[..., None]
    return peel * 0.05, c, np.clip(0.4 + (1 - big) * 0.2 + scratch * 0.2, 0, 1)


@surface("steel", 0.8)
def steel():
    """Galvanised steel: big flat crystals."""
    _, _, k = cells(101, 1600)
    v = rng(102).random(1900)[k]
    brush = noise(103, 260, aspect=(1, 10))
    c = colour((158, 162, 164)) * (0.9 + 0.17 * v + brush * 0.012)[..., None]
    return brush * 0.03, c, 0.38 + 0.18 * v


@surface("rust", 2.0)
def rust():
    big, mid, fine = cloud(111, 4), noise(112, 40, 2), noise(113, 230)
    c = mix(colour((96, 50, 29)), colour((158, 90, 48)), np.clip(big + mid * 0.16, 0, 1))
    c = mix(c, colour((62, 40, 32)), smooth(noise(114, 16, 2.5), 0.6, 1.8) * 0.8)
    return mid * 0.25 + fine * 0.13, c * (1 + fine * 0.06)[..., None], 0.88 + fine * 0.02


@surface("planks", 2.6)
def planks():
    """Sawn boards, 6 to the tile, running up."""
    p = X * 6
    k = np.floor(p).astype(int)
    r = rng(121)
    e = np.minimum(p % 1, 1 - p % 1) / 6
    inside = smooth(e, 0.0015, 0.005)
    shift = r.integers(0, N, 6)[k]
    warp = noise(122, 5, aspect=(1, 3)) * 0.012
    yi = (np.arange(N)[:, None] + shift) % N
    xi = ((X + warp) * N).astype(int) % N
    grain = noise(123, 160, aspect=(1, 26))[yi, xi]
    bands = noise(124, 40, aspect=(1, 18))[yi, xi]
    c = colour((186, 160, 126)) * (0.9 + 0.18 * r.random(6)[k] + grain * 0.045 + bands * 0.055)[..., None]
    c = c * (0.35 + 0.65 * inside)[..., None]
    return inside * 1.0 + grain * 0.07 + r.random(6)[k] * 0.2, c, 0.8 + grain * 0.02


@surface("roofing", 1.6)
def roofing():
    """Mineral felt with one lapped seam."""
    grit = noise(131, 300)
    seam = smooth(Y, 0.0, 0.006) * (1 - smooth(Y, 0.06, 0.066))
    big = cloud(132, 3)
    c = colour((112, 113, 112)) * (0.86 + 0.24 * big + grit * 0.07 - seam * 0.07)[..., None]
    return grit * 0.14 + seam * 1.1, c, 0.93 - 0.05 * big


@surface("rooftile", 7.0)
def rooftile():
    """Clay pantiles, 10 rows of 8, each row lapping over the one below."""
    rows, cols = 10, 8
    y = Y * rows
    _, pick = bricks(rows, cols, 0.004, 91, offset=0)
    across, down = X * cols % 1, y % 1
    wave = 0.5 - 0.5 * np.cos(across * 2 * np.pi)
    lap = down * 0.5
    gap = smooth(down, 0.0, 0.07) * smooth(1 - down, 0.0, 0.03)
    big, grain = cloud(92, 4), noise(93, 180)
    c = mix(colour((176, 96, 70)), colour((206, 128, 92)), pick[..., 0])
    c = mix(c, colour((112, 84, 70)), smooth(pick[..., 1], 0.86, 0.95) * 0.7)
    moss = smooth(cloud(94, 7), 0.55, 0.75) * (1 - wave * 0.7)
    c = mix(c, colour((98, 100, 66)), moss * 0.75)
    c = c * (0.86 + 0.16 * big + grain * 0.02)[..., None] * (0.5 + 0.5 * gap)[..., None] * (0.72 + 0.28 * smooth(wave, 0, 0.5))[..., None]
    return wave * 0.8 + lap + pick[..., 2] * 0.12, c, 0.86 - 0.05 * wave


@surface("cobble", 5.0)
def cobble():
    """Small granite setts with sand and grass between them."""
    inside, pick = bricks(14, 14, 0.013, 95, offset=0.5, soft=0.006)
    grain, big = noise(96, 170), cloud(97, 4)
    face = mix(colour((126, 124, 122)), colour((172, 168, 162)), pick[..., 0])
    face = mix(face, colour((150, 132, 118)), smooth(pick[..., 1], 0.8, 0.9) * 0.6)
    joint = mix(colour((104, 96, 80)), colour((86, 94, 54)), smooth(cloud(98, 9), 0.45, 0.6))
    c = mix(joint, face, inside) * (0.84 + 0.2 * big + grain * 0.035)[..., None]
    c = c * (0.72 + 0.28 * blur(inside, 6))[..., None]
    return blur(inside, 6) * 1.1 + pick[..., 2] * 0.2 + grain * 0.03, c, 0.8 + 0.08 * (1 - inside)


@surface("rubber", 0.9)
def rubber():
    g = noise(141, 260)
    c = colour((52, 52, 53)) * (1 + 0.1 * noise(142, 5, 2) + g * 0.03)[..., None]
    return g * 0.09, np.clip(c, 0, 1), 0.82 + g * 0.01


@surface("plastic", 0.6)
def plastic():
    g = noise(151, 240)
    c = colour((228, 228, 226)) * (0.97 + 0.03 * cloud(152, 3))[..., None]
    return g * 0.05, np.repeat(c, 1, 2), 0.5 + g * 0.01


@surface("glaze", 0.4)
def glaze():
    """Smooth glazed china."""
    c = colour((240, 240, 236)) * (0.98 + 0.03 * cloud(155, 2))[..., None]
    return cloud(156, 4) * 0.1, np.repeat(c, 1, 2), 0.14 + 0 * X


@surface("card", 0.9)
def card():
    flute = np.sin(X * 2 * np.pi * 96) * 0.05
    g = noise(161, 200, aspect=(1, 3))
    c = colour((190, 156, 116)) * (0.95 + 0.08 * cloud(162, 3) + g * 0.025 + flute * 0.12)[..., None]
    return flute + g * 0.05, c, 0.9 + g * 0.01


@surface("gravel", 3.4)
def gravel():
    h, tone = stones(171, [(12100, 0.6, 0.35), (4900, 0.62, 0.6), (1600, 0.6, 1.0)])
    c = mix(colour((92, 84, 72)), colour((168, 160, 148)), tone * 0.75 + 0.2)
    c = c * (0.35 + 0.65 * np.clip(h * 1.5, 0, 1))[..., None] * (1 + noise(175, 220) * 0.05)[..., None]
    return h, c, 0.92 + 0 * h


@surface("soil", 2.6)
def soil():
    h, tone = stones(181, [(10000, 0.5, 0.35), (2500, 0.32, 0.8)])
    lump, fine = noise(184, 24, 2.4), noise(185, 200)
    c = mix(colour((82, 66, 47)), colour((116, 97, 72)), cloud(186, 5)) * (1 + fine * 0.07 + lump * 0.05)[..., None]
    c = mix(c, colour((140, 132, 120)) * (0.7 + 0.4 * tone)[..., None], smooth(h, 0.3, 0.55) * 0.8)
    return h * 0.7 + lump * 0.3 + fine * 0.1, c, 0.95 + 0 * h


@surface("turf", 3.0)
def turf():
    """Short grass from above: thousands of drawn blades over soil."""
    h, c, _ = soil()
    h, c = h * 0.2, c * 0.62
    r = rng(191)
    count = 26000
    px, py, a = r.random(count) * N, r.random(count) * N, r.random(count) * 2 * np.pi
    length, bend = r.uniform(14, 44, count), r.normal(0, 0.5, count)
    dry = cloud(192, 4)[py.astype(int), px.astype(int)] + r.normal(0, 0.13, count)
    green, straw = np.array((92, 104, 48)) / 255, np.array((158, 142, 88)) / 255
    tint = green + (straw - green) * np.clip((dry - 0.42) * 2.2, 0, 1)[:, None]
    tint = tint * r.uniform(0.55, 1.15, count)[:, None]
    level = np.sort(r.random(count))
    for s in np.linspace(0, 1, 46):
        ang = a + bend * s
        x, y = px + np.cos(ang) * length * s, py + np.sin(ang) * length * s
        wide = 1.5 * (1 - s) + 0.4
        for o in (-1, 0, 1):
            xi = (x - np.sin(ang) * o * wide).astype(int) % N
            yi = (y + np.cos(ang) * o * wide).astype(int) % N
            top = level * 0.7 + 0.35 * np.sin(s * np.pi) + 0.3
            over = top > h[yi, xi]
            h[yi[over], xi[over]] = top[over]
            c[yi[over], xi[over]] = (tint * (0.5 + 0.62 * s) * (0.92 + 0.1 * o))[over]
    return h, c, 0.86 + 0 * h


@surface("bark", 4.0)
def bark():
    """Spruce bark: long broken plates."""
    d1, d2, k = cells(201, 900, stretch=0.3)
    crack = smooth(d2 - d1 + noise(202, 70) * 0.09, 0.02, 0.2)
    g = noise(203, 150, aspect=(1, 5))
    c = mix(colour((52, 42, 35)), colour((128, 110, 95)), crack * (0.55 + 0.45 * rng(204).random(1000)[k]))
    return crack + g * 0.12, c * (1 + g * 0.08)[..., None], 0.95 + 0 * g


@surface("birch", 1.6)
def birch():
    g, big = noise(211, 120, aspect=(4, 1)), cloud(212, 4)
    line = smooth(noise(213, 60, aspect=(1, 5)), 1.55, 1.95)
    dark = smooth(noise(214, 9, 2.8), 1.5, 2.0)
    c = colour((222, 217, 207)) * (0.88 + 0.14 * big + g * 0.02)[..., None]
    c = mix(c, colour((44, 39, 36)), np.clip(line * 0.8 + dark, 0, 1))
    return -line * 0.4 - dark * 0.9 + g * 0.08, c, 0.82 + 0 * g


@surface("cloth", 1.4)
def cloth():
    w = np.sin(X * 2 * np.pi * 128) * np.sin(Y * 2 * np.pi * 128)
    c = colour((206, 204, 198)) * (0.95 + 0.08 * cloud(221, 4) + w * 0.05)[..., None]
    return w * 0.2, c, 0.95 + 0 * w


def save(folder, name):
    make, bump = SURFACES[name]
    h, c, r = make()
    # Slopes are per tile width, so a bump looks the same at any resolution.
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * bump
    gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * bump
    n = np.stack([-gx, gy, np.ones_like(h)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    def put(kind, a, mode):
        Image.fromarray(np.clip(a * 255 + 0.5, 0, 255).astype(np.uint8), mode).save(folder / f"{name}_{kind}.png")
    put("Color", np.broadcast_to(c, (N, N, 3)), "RGB")
    put("Normal", n * 0.5 + 0.5, "RGB")
    put("Roughness", np.broadcast_to(r, (N, N)), "L")


if __name__ == "__main__":
    folder = Path(sys.argv[1])
    folder.mkdir(parents=True, exist_ok=True)
    for name in sys.argv[2:] or SURFACES:
        save(folder, name)
        print(name, flush=True)
