"""Light models of worn things, for people a few steps away (shelf WearLite).

    python tools/wear/light.py <items> <out> [--share .2] [--off .035] [--list Light.luau] [id ...]

Writes <out>/<id>/<id>_lite.fbx and pbr_lite.json. They go beside the full
<id>.fbx, which stays as it is. --list src/shared/Wear/Light.luau writes the
game's list as well (then give no ids, or it lists only those). Things with the
very same full mesh (colours of one thing) share one light model. A folder that
has a light model already keeps it. Run it on the folder that gets uploaded: a
light model fits only the full one it was made from, or the pictures sit wrong.

The light one has the same pieces with the same names, middles and outer sizes
and the SAME pictures, so nothing but meshes has to be uploaded. Every piece gets
as few triangles as it can, but never fewer than --share of them, and no surface
may move more than --off studs: that is one pixel on a soldier where the switch
happens at the earliest (Speed, `full`, 160 pixels). Then both are looked at from
ten sides at that distance, and a part that looks different gets more triangles. Needs bpy and meshoptimizer.
"""

import argparse
import collections
import ctypes as C
import hashlib
import json
import os
import sys
from concurrent.futures import ProcessPoolExecutor

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gear

FEW = 260  # triangles: a piece this small stays as it is
WORTH = 0.8  # of the triangles: a light model above this isn't worth having
SMALL = 800  # triangles: nor is one of a thing this simple
SHARP = 29  # pixels for a stud, as sharp as anybody ever sees a light model
WRONG, OFTEN = 36, 0.02  # of 255: a pixel is another colour; so many of them may be
LOOKS = [(0, 0), (45, 20), (90, 0), (135, 20), (180, 0), (225, 20), (270, 0), (315, 20), (0, 70), (180, -50)]
PRUNE = 8  # meshoptimizer: a stitch or a bolt too small to see may go as a whole
# How much a shifted picture and a turned surface count. Which goes better is different
# for every piece, so both are tried before it gets more triangles.
WEIGHTS = [(4, 1), (1.5, 0.35)]
MORE = [1, 1.4, 2, 2.8, 3.8]  # times --share, until it looks the same


def simplifier():
    from meshoptimizer import simplifier as it

    f = it.lib.meshopt_simplifyWithAttributes  # the package forgets to say what it takes
    u, fl, n = C.POINTER(C.c_uint), C.POINTER(C.c_float), C.c_size_t
    f.argtypes = [u, u, n, fl, n, n, fl, n, fl, n, C.POINTER(C.c_ubyte), n, C.c_float, C.c_uint, fl]
    f.restype = n
    return it.simplify_with_attributes


def spread(tri, n, seed):
    """n points all over a surface."""
    r = np.random.default_rng(seed)
    area = np.linalg.norm(np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]), axis=1)
    j = r.choice(len(tri), n, p=area / area.sum())
    u = r.random((n, 2))
    over = u.sum(1) > 1
    u[over] = 1 - u[over]
    return tri[j, 0] + (tri[j, 1] - tri[j, 0]) * u[:, :1] + (tri[j, 2] - tri[j, 0]) * u[:, 1:]


def apart(a, b):
    """How far two surfaces are from each other, for all but the worst 1 in 200 points."""
    from scipy.spatial import cKDTree

    n = int(min(60000, max(4000, len(a) * 8)))
    p, q = spread(a, n, 1), spread(b, n, 2)
    # Points that lie thinly are never on top of each other, not even on the same surface.
    bare = np.percentile(cKDTree(spread(a, n, 3)).query(p)[0], 99.5)
    far = max(np.percentile(cKDTree(q).query(p)[0], 99.5), np.percentile(cKDTree(p).query(q)[0], 99.5))
    return max(0.0, far - bare)


def same_size(full, light):
    if len(light) == 0:
        return False
    light = light.reshape(-1, 3)
    return max(abs(full.min(0) - light.min(0)).max(), abs(full.max(0) - light.max(0)).max()) < 0.005


def picture(pieces, paints, turn, tilt, frame, seed):
    """What is seen of some pieces from one side, without their back faces: colours and whether anything is there.

    The body underneath is left out: it has the colour of the cloth (`tint`), so a gap isn't seen."""
    low, size = frame
    a, b = np.radians((turn, tilt))
    spin = np.array([[np.cos(a), 0, np.sin(a)], [0, 1, 0], [-np.sin(a), 0, np.cos(a)]])
    spin = np.array([[1, 0, 0], [0, np.cos(b), -np.sin(b)], [0, np.sin(b), np.cos(b)]]) @ spin
    fine = SHARP * 3
    wide = (size * fine).astype(int) + 3
    near = np.full(wide[0] * wide[1], -1e9)
    colour = np.zeros((wide[0] * wide[1], 3))
    r = np.random.default_rng(seed)
    for name, (tri, uv, normal) in pieces.items():
        t = tri @ spin.T
        cross = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0])
        front = cross[:, 2] > 0
        if not front.any():
            continue
        t, uv, normal, flat = t[front], uv[front], normal[front] @ spin.T, cross[front, 2] / 2
        many = r.poisson(flat * fine**2 * 4) + 1
        j = np.repeat(np.arange(len(t)), many)
        u = r.random((len(j), 2))
        over = u.sum(1) > 1
        u[over] = 1 - u[over]
        w = np.column_stack([1 - u.sum(1), u])[:, :, None]
        at, spot, n = (t[j] * w).sum(1), (uv[j] * w).sum(1), (normal[j] * w).sum(1)
        paint = paints[name]
        high, across = paint.shape[:2]
        seen = paint[((1 - spot[:, 1]) * high).astype(int) % high, (spot[:, 0] * across).astype(int) % across]
        light = 0.55 + 0.45 * np.clip(n @ (0.3, 0.6, 0.74), 0, 1)
        cell = ((at[:, :2] - low) * fine).astype(int).clip(0, wide - 1)
        cell = cell[:, 0] * wide[1] + cell[:, 1]
        order = np.lexsort((at[:, 2], cell))
        last = order[np.append(cell[order][1:] != cell[order][:-1], True)]  # the nearest in every pixel
        last = last[at[last, 2] > near[cell[last]]]
        near[cell[last]] = at[last, 2]
        colour[cell[last]] = seen[last] * light[last, None]
    there = (near > -1e8).astype(float)
    cut = wide // 3 * 3
    small = lambda v: v.reshape(*wide, -1)[: cut[0], : cut[1]].reshape(cut[0] // 3, 3, cut[1] // 3, 3, -1).mean((1, 3))  # noqa: E731
    return small(colour), small(there)[:, :, 0]


def unlike(full, light, paints):
    """The share of the pixels that look different, from the side where it is most."""
    worst = 0.0
    points = np.concatenate([tri.reshape(-1, 3) for tri, _, _ in full.values()])
    reach = np.linalg.norm(points - points.mean(0), axis=1).max()
    for turn, tilt in LOOKS:
        a, b = np.radians((turn, tilt))
        middle = points.mean(0)
        x = middle[0] * np.cos(a) + middle[2] * np.sin(a)
        z = -middle[0] * np.sin(a) + middle[2] * np.cos(a)
        y = middle[1] * np.cos(b) - z * np.sin(b)
        frame = (np.array([x, y]) - reach, np.array([2 * reach] * 2))
        one, there = picture(full, paints, turn, tilt, frame, 1)
        two, also = picture(light, paints, turn, tilt, frame, 2)
        wrong = (np.abs(one - two).mean(2) > WRONG) | (np.abs(there - also) > 0.6)
        worst = max(worst, wrong.sum() / max(1, (there > 0.5).sum()))
    return worst


def paint(path):
    from PIL import Image

    with Image.open(path) as image:
        image = image.convert("RGB")
        image.thumbnail((512, 512))
        return np.asarray(image, dtype=np.float32)


def lighten(mesh, share, off, weights):
    """(points, faces, uv and normal of every corner, triangles before, how far off)"""
    points, index, uv, normal = gear.corners(mesh)
    points = points.astype(np.float32)
    key = np.hstack([np.round(points[index], 5), np.round(uv, 5), np.round(normal, 1)])
    _, first, inverse = np.unique(key, axis=0, return_index=True, return_inverse=True)
    p = np.ascontiguousarray(points[index][first])
    u, n = uv[first], normal[first]
    i = inverse.ravel().astype(np.uint32)
    before = len(i) // 3
    hold = np.zeros(len(p), np.uint8)  # the outermost points stay: the same size to the hair
    for a in range(3):
        hold[(p[:, a] - p[:, a].min() < 1e-6) | (p[:, a].max() - p[:, a] < 1e-6)] = 1
    both = np.ascontiguousarray(np.hstack([u, n]).astype(np.float32))
    weight = np.array([weights[0]] * 2 + [weights[1]] * 3, np.float32)
    simplify = simplifier()
    rows, far = i.reshape(-1, 3), 0.0
    for ways in (PRUNE, 0):  # without stitches, or with them if one of them holds the size
        part = share
        while (want := max(FEW, int(before * part))) < before * 0.9:
            to = np.zeros(len(i), np.uint32)
            count = simplify(
                to, i, p, both, weight, target_index_count=want * 3, target_error=0.08, vertex_lock=hold, options=ways
            )
            new = to[:count].reshape(-1, 3)
            if len(new) < len(rows) and same_size(p, p[new]):
                off_by = apart(p[i].reshape(-1, 3, 3), p[new])
                if off_by <= off:
                    rows, far = new, off_by
                    break
            part *= 1.3
    # One point for each place, so the surface is closed.
    places, at = np.unique(np.round(p, 6), axis=0, return_inverse=True)
    faces = at.ravel()[rows]
    a, b, c = faces.T
    good = (a != b) & (b != c) & (a != c)
    faces, rows = faces[good], rows[good]
    _, first = np.unique(np.sort(faces, axis=1), axis=0, return_index=True)
    first.sort()
    faces, rows = faces[first], rows[first]
    used, faces = np.unique(faces, return_inverse=True)
    return places[used], faces.reshape(-1, 3), u[rows], n[rows], before, far


def make(job):
    folder, out, item, share, off = job
    import bpy

    bpy.ops.wm.read_factory_settings(use_empty=True)
    turn = lambda v: np.stack([v[..., 0], -v[..., 2], v[..., 1]], axis=-1)  # noqa: E731
    with open(f"{folder}/{item}/rig.json") as file:
        rig = json.load(file)["meshes"]
    with open(f"{folder}/{item}/pbr.json") as file:
        looks = {name: look["BaseColor"] for name, look in json.load(file).items()}
    paints = {file: paint(f"{folder}/{item}/{file}") for file in set(looks.values())}
    paints = {name: paints[file] for name, file in looks.items()}
    parts = collections.defaultdict(list)  # what sits on one part of the body is looked at together
    for name, mesh, place in gear.geometry(f"{folder}/{item}/{item}.fbx"):
        parts[rig[name]["part"]].append((name, mesh, place))
    before = after = 0
    worst, done = (0.0, ""), []
    for part, meshes in parts.items():
        full = {}
        for name, mesh, _ in meshes:
            points, index, uv, normal = gear.corners(mesh)
            full[name] = [v.reshape(len(index) // 3, 3, -1) for v in (points[index], uv, normal)]
        best = None
        for more in MORE:
            for weights in WEIGHTS:
                light = {name: lighten(mesh, share * more, off, weights) for name, mesh, _ in meshes}
                wrong = unlike(full, {n: (v[0][v[1]], v[2], v[3]) for n, v in light.items()}, paints)
                count = sum(len(v[1]) for v in light.values())
                if wrong <= OFTEN and (best is None or count < best[0]):
                    best = count, wrong, light
            if best:
                break
        if best is None:  # nothing looks the same: this part stays as it is
            best = 0, 0.0, {name: lighten(mesh, 1, off, WEIGHTS[0]) for name, mesh, _ in meshes}
        worst = max(worst, (best[1], part))
        done += [(name, place, best[2][name]) for name, _, place in meshes]
    for name, place, (points, faces, uv, normal, n, _) in done:
        before, after = before + n, after + len(faces)
        new = bpy.data.meshes.new(name)
        new.from_pydata(turn(points).tolist(), [], faces.tolist())
        assert len(new.polygons) == len(faces), f"{item} {name}: faces lost"
        new.materials.append(bpy.data.materials.get(item) or bpy.data.materials.new(item))
        new.uv_layers.new(name="UVMap").data.foreach_set("uv", uv.ravel())
        new.polygons.foreach_set("use_smooth", [True] * len(faces))
        lines = turn(normal.reshape(-1, 3))
        new.normals_split_custom_set((lines / np.maximum(np.linalg.norm(lines, axis=1)[:, None], 1e-6)).tolist())
        one = bpy.data.objects.new(name, new)
        one.location = turn(place["at"]).tolist()
        bpy.context.scene.collection.objects.link(one)
    if after > before * WORTH or before < SMALL:
        return item, before, before, worst
    os.makedirs(f"{out}/{item}", exist_ok=True)
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.fbx(
        filepath=f"{out}/{item}/{item}_lite.fbx",
        use_selection=True,
        bake_space_transform=True,
        axis_forward="-Z",
        axis_up="Y",
        apply_unit_scale=False,
        global_scale=0.01,
        mesh_smooth_type="FACE",
        add_leaf_bones=False,
        bake_anim=False,
        path_mode="RELATIVE",
    )
    with open(f"{folder}/{item}/pbr.json") as full, open(f"{out}/{item}/pbr_lite.json", "w") as light:
        json.dump(json.load(full), light, indent=2)
    return item, before, after, worst


def shape(job):
    """The same for two things exactly when their full meshes are."""
    folder, item = job
    mark = hashlib.md5()
    for name, mesh, _ in sorted(gear.geometry(f"{folder}/{item}/{item}.fbx"), key=lambda one: one[0]):
        points, index, uv, _ = gear.corners(mesh)
        mark.update(name.encode() + (np.round(points[index], 4) + 0.0).tobytes() + (np.round(uv, 4) + 0.0).tobytes())
    return mark.hexdigest()


def write_list(path, light):
    lines = [
        "--!strict",
        "-- Generated by tools/wear/light.py. Do not edit.",
        "-- Worn things that also have a light model on the shelf WearLite, and which: the same",
        "-- pieces, size and pictures with about a third of the triangles. Colours of one thing",
        "-- share it. Somebody a few steps away wears that one (client/Nearby), up close",
        "-- everybody has the full one.",
        "local LIGHT: { [string]: string } = {",
        *(f'\t{item} = "{light[item]}",' for item in sorted(light)),
        "}",
        "",
        "return LIGHT",
        "",
    ]
    with open(path, "w") as file:
        file.write("\n".join(lines))


def main():
    it = argparse.ArgumentParser()
    it.add_argument("folder")
    it.add_argument("out")
    it.add_argument("ids", nargs="*")
    it.add_argument("--share", type=float, default=0.2)
    it.add_argument("--off", type=float, default=0.035)
    it.add_argument("--list")
    args = it.parse_args()
    ids = args.ids or sorted(i for i in os.listdir(args.folder) if os.path.exists(f"{args.folder}/{i}/{i}.fbx"))
    light, before, after = {}, 0, 0
    with ProcessPoolExecutor(os.cpu_count()) as pool:
        same = collections.defaultdict(list)
        for item, mark in zip(ids, pool.map(shape, [(args.folder, i) for i in ids], chunksize=4)):
            same[mark].append(item)
        heads = {}
        for items in same.values():
            made = [i for i in items if os.path.exists(f"{args.folder}/{i}/{i}_lite.fbx")]
            heads[(made or sorted(items, key=lambda i: (len(i), i)))[0]] = items
            if made:
                light |= {i: made[0] for i in items}
        todo = sorted(set(heads) - set(light))
        for item, a, b, (wrong, part) in pool.map(
            make, [(args.folder, args.out, i, args.share, args.off) for i in todo], chunksize=2
        ):
            before, after = before + a, after + b
            print(f"{item}: {a:,} -> {b:,} triangles, {wrong:.1%} looks different at most ({part})")
            if a == b:
                print(f"{item}: a light one isn't worth it")
            else:
                light |= {i: item for i in heads[item]}
    print(f"{len(todo)} new light models for {len(light)} things, {before:,} -> {after:,} triangles")
    if args.list:
        write_list(args.list, light)


if __name__ == "__main__":
    main()
