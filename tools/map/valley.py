"""What the map of the valley (src/shared/Map/Valley.luau) takes from the plan of
the new Halvard: height lines and woods, in as few pieces as will do.

    python tools/map/valley.py <folder with plan_data.py>

prints them as Luau, to be put in place of the old ones."""

import sys

import numpy as np
from PIL import Image, ImageFilter

sys.path.insert(0, sys.argv[1])
import plan_data as plan  # noqa: E402

X0, Z0, X1, Z1 = -1890, -1330, 1730, 1060  # the paper
STEP, METRE = 10, 3.57
APART = 30  # metres between two height lines
SHORTEST = 700  # studs, what is shorter is only noise
OVER = 70  # studs the woods reach over the edge of the map
MOST, TREES = 40, 16
STRAIGHT = 20  # studs a simplified line may be off

xs, zs = np.arange(X0, X1 + STEP, STEP), np.arange(Z0, Z1 + STEP, STEP)
X, Z = np.meshgrid(xs.astype(float), zs.astype(float))


def soft(field, reach):
    low, high = field.min(), field.max()
    n = max(1, int(reach / STEP))
    kernel = np.exp(-0.5 * (np.arange(-3 * n, 3 * n + 1) / n) ** 2)
    kernel /= kernel.sum()
    wide = np.pad((field - low) / (high - low), 3 * n, mode="edge")
    wide = np.apply_along_axis(np.convolve, 0, wide, kernel, "valid")
    return np.apply_along_axis(np.convolve, 1, wide, kernel, "valid") * (high - low) + low


def rings(field, level):
    """Lines of one height, walked from square to square."""
    ends = {}
    rows, columns = field.shape

    def cross(a, b):
        (i, j), (k, m) = a, b
        t = (level - field[i, j]) / (field[k, m] - field[i, j])
        return (xs[j] + t * (xs[m] - xs[j]), zs[i] + t * (zs[k] - zs[i]))

    def link(a, b):
        ends.setdefault(a, []).append(b)
        ends.setdefault(b, []).append(a)

    points = {}
    for i in range(rows - 1):
        for j in range(columns - 1):
            corners = [(i, j), (i, j + 1), (i + 1, j + 1), (i + 1, j)]
            cut = []
            for a, b in zip(corners, corners[1:] + corners[:1]):
                if (field[a] > level) != (field[b] > level):
                    edge = (min(a, b), max(a, b))
                    points[edge] = cross(*edge)
                    cut.append(edge)
            for a, b in zip(cut[::2], cut[1::2]):
                link(a, b)
    seen = set()
    for start in sorted(ends, key=lambda e: len(ends[e])):
        if start in seen:
            continue
        way, at = [start], start
        seen.add(start)
        while True:
            onward = [e for e in ends[at] if e not in seen]
            if not onward:
                break
            at = onward[0]
            seen.add(at)
            way.append(at)
        if len(way) > 2 and start in ends[way[-1]]:
            way.append(start)
        yield np.array([points[e] for e in way])


def simple(line, off):
    if len(line) < 3:
        return line
    a, b = line[0], line[-1]
    if np.allclose(a, b):  # a ring: in two halves
        half = len(line) // 2
        return np.vstack([simple(line[: half + 1], off)[:-1], simple(line[half:], off)])
    way = (b - a) / np.hypot(*(b - a))
    far = np.abs((line[:, 0] - a[0]) * way[1] - (line[:, 1] - a[1]) * way[0])
    i = int(far.argmax())
    if far[i] <= off:
        return np.array([a, b])
    return np.vstack([simple(line[: i + 1], off)[:-1], simple(line[i:], off)])


def heights():
    ground = soft(plan.height(X, Z, STEP), 45)
    count = 0
    print("\theights = { -- metres above the river, then x, z, x, z")
    for metres in range(APART, 200, APART):
        for line in rings(ground, metres * METRE):
            if np.hypot(*np.diff(line, axis=0).T).sum() < SHORTEST:
                continue
            line = simple(line, STRAIGHT)
            count += len(line) - 1
            print(f"\t\t{{ {metres}, " + ", ".join(str(round(v)) for v in line.flatten()) + " },")
    print("\t},")
    print("height lines:", count, "pieces", file=sys.stderr)


def turned(x, z, box, turn):
    """What is in a box with round ends, turned around its middle."""
    x0, z0, x1, z1 = box
    c, s = np.cos(np.radians(turn)), np.sin(np.radians(turn))
    x, z = x - (x0 + x1) / 2, z - (z0 + z1) / 2
    x, z = np.abs(x * c + z * s), np.abs(z * c - x * s)
    r = min(x1 - x0, z1 - z0) / 2
    dx, dz = np.maximum(x - (x1 - x0) / 2 + r, 0), np.maximum(z - (z1 - z0) / 2 + r, 0)
    return dx * dx + dz * dz < r * r


def woods():
    """Boxes with round corners, always the one that covers most of what is left."""
    thick = soft(plan.forest(X, Z, STEP), 26) > 0.5
    # A road through a wood doesn't cut it in two on paper.
    shape = Image.fromarray((thick * 255).astype("u1"))
    for reach in (ImageFilter.MaxFilter(11), ImageFilter.MinFilter(17), ImageFilter.MaxFilter(7)):
        shape = shape.filter(reach)
    thick = np.asarray(shape) > 127
    pad = OVER // STEP
    wood = np.pad(thick, pad, mode="edge")
    gx, gz = np.arange(wood.shape[1]) * STEP + X0 - OVER, np.arange(wood.shape[0]) * STEP + Z0 - OVER
    wood, gx, gz = wood[::2, ::2], gx[::2], gz[::2]  # fine enough, and four times as fast
    GX, GZ = np.meshgrid(gx, gz)
    left, total, found = wood.copy(), wood.sum(), []
    random = np.random.RandomState(4)
    sizes = (55, 75, 100, 135, 180, 240, 320)
    while left.sum() > total * 0.035 and len(found) < MOST:
        best, spots = None, np.argwhere(left)
        for i, j in spots[random.randint(len(spots), size=70)]:
            turn = random.randint(-40, 41)
            for a in sizes:
                for b in sizes:
                    if not 0.4 < a / b < 2.5:
                        continue
                    x0, x1, z0, z1 = gx[j] - a, gx[j] + a, gz[i] - b, gz[i] + b
                    shape = turned(GX, GZ, (x0, z0, x1, z1), turn)
                    out = np.hypot(a, b) * 0.86  # a turned one can't be cut at the paper's edge
                    if min(gx[j] - gx[0], gx[-1] - gx[j], gz[i] - gz[0], gz[-1] - gz[i]) < out:
                        x0, x1, z0, z1 = max(x0, gx[0]), min(x1, gx[-1]), max(z0, gz[0]), min(z1, gz[-1])
                        shape = turned(GX, GZ, (x0, z0, x1, z1), 0)
                        box = (x0, z0, x1, z1, 0)
                    else:
                        box = (x0, z0, x1, z1, turn)
                    over = (shape & ~wood).sum()
                    if over > shape.sum() * 0.09:
                        continue
                    gain = (shape & left).sum() - over * 1.5
                    if best is None or gain > best[0]:
                        best = (gain, box, shape)
        if best is None or best[0] < 4:
            break
        left &= ~best[2]
        found.append(best[1])
    print("\twoods = { -- x, z to x, z, degrees: round ends, one area together")
    for box in found:
        print("\t\t{ " + ", ".join(str(int(v)) for v in box) + " },")
    print("\t},")
    print("woods:", len(found), "pieces, left out", round(left.sum() / total, 3), file=sys.stderr)
    # A few signs of trees in it, clear of everything that is drawn there.
    free = soft(plan.forest(X, Z, STEP), 26) > 0.72
    for way in [plan.main_road] + plan.roads:
        free &= plan.dist_line(X, Z, way["pts"]) > 70
    for way in plan.tracks + [plan.rail, plan.siding]:
        free &= plan.dist_line(X, Z, way) > 60
    ground = soft(plan.height(X, Z, STEP), 45)
    for metres in range(APART, 200, APART):
        for line in rings(ground, metres * METRE):
            for x, z in line[::2]:
                free &= np.hypot(X - x, Z - z) > 34
    print("\ttrees = { -- signs in the woods")
    count = 0
    while free[4:-4, 6:-6].any() and count < TREES:
        spots = np.argwhere(free)
        i, j = spots[random.randint(len(spots))]
        free &= np.hypot(X - xs[j], Z - zs[i]) > 260
        if 70 < xs[j] - X0 and xs[j] < X1 - 70 and 50 < zs[i] - Z0 and zs[i] < Z1 - 50:
            count += 1
            print(f"\t\t{{ {xs[j]}, {zs[i]} }},")
    print("\t},")
    print("trees:", count, file=sys.stderr)


heights()
woods()
