"""Writes src/shared/Wear/Shapes/*.luau: everything the fitting rule needs to
know about each worn item, measured from its model.

    python tools/wear/shapes.py <folder with the items>

Needs the bpy package. Run it again when an item is added or changed; never
edit the output by hand.
"""

import json
import os
import sys
from concurrent.futures import ProcessPoolExecutor

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy  # noqa: E402,F401  (makes io_scene_fbx importable)
import gear  # noqa: E402

OUT = "src/shared/Wear/Shapes"
FILES = {
    "Helmets": ("helmet",),
    "HelmetParts": ("hp",),
    "Head": ("hat", "headset", "eyes", "face"),
    "Armor": ("armor",),
    "Carriers": ("carrier",),
    "Rigs": ("rig",),
    "Packs": ("pack",),
    "Uniforms": ("uniform", "armband"),
}

# Surface maps: how far out an item sticks and how close to the body it starts,
# seen from the front, the back and the top. The numbers here are repeated in
# src/shared/Wear/Surface.luau.
CODES = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz!#$%&()*+,-/:;<=>?@^_{|}~"
BASE, STEP = 0.40, 0.02
CELL, FINE = 0.15, 3  # studs, and small cells per side of a cell
WIDE, HIGH, DEEP = (-1.05, 14), (-1.5, 18), (-0.45, 6)


def sample(triangles, gap=0.03):
    longest = np.max(
        [np.linalg.norm(triangles[:, a] - triangles[:, b], axis=1) for a, b in ((0, 1), (1, 2), (2, 0))],
        axis=0,
    )
    steps = np.clip(np.ceil(longest / gap).astype(int), 1, 60)
    out = []
    for s in np.unique(steps):
        t = triangles[steps == s]
        i, j = np.meshgrid(np.arange(s + 1), np.arange(s + 1))
        keep = i + j <= s
        a, b = (i[keep] / s)[None, :, None], (j[keep] / s)[None, :, None]
        out.append((a * t[:, None, 0] + b * t[:, None, 1] + (1 - a - b) * t[:, None, 2]).reshape(-1, 3))
    return np.concatenate(out)


def surface(points, height, across, along):
    """Outermost and innermost height per cell, ignoring single stray points."""
    small = CELL / FINE
    n, m = across[1] * FINE, along[1] * FINE
    i = np.floor((points[0] - across[0]) / small).astype(int)
    j = np.floor((points[1] - along[0]) / small).astype(int)
    keep = (i >= 0) & (i < n) & (j >= 0) & (j < m)
    outer, inner = np.full((n, m), np.nan), np.full((n, m), np.nan)
    np.fmax.at(outer, (i[keep], j[keep]), height[keep])
    np.fmin.at(inner, (i[keep], j[keep]), height[keep])
    text = []
    for grid, share in ((outer, 80), (inner, 20)):
        blocks = grid.reshape(across[1], FINE, along[1], FINE).swapaxes(1, 2).reshape(across[1], along[1], -1)
        letters = []
        for row in blocks:
            for cell in row:
                cell = cell[~np.isnan(cell)]
                if len(cell) < 3:
                    letters.append(".")
                    continue
                code = round((np.percentile(cell, share) - BASE) / STEP)
                letters.append(CODES[min(max(code, 0), len(CODES) - 1)])
        text.append("".join(letters))
    return text


def surfaces(pieces):
    p = np.concatenate([sample(m["tri"]) for m in pieces.values() if m["part"] == "UpperTorso"])
    seen = np.abs(p[:, 0]) < 0.98  # the arms hide the rest
    front, back = p[seen & (p[:, 2] < -0.4)].T, p[seen & (p[:, 2] > 0.4)].T
    top = p[seen & (p[:, 1] > 0.6)].T
    return {
        "front": surface((front[0], front[1]), -front[2], WIDE, HIGH),
        "back": surface((back[0], back[1]), back[2], WIDE, HIGH),
        "top": surface((top[0], top[2]), top[1], WIDE, DEEP),
    }


# Over or around the head there are too many combinations to look at them all, so
# what is in the way of what is measured too.
SOFT = ("Harness", "Strap", "Webbing", "Padding")
CLASHES = {
    "headset": "headset",
    "facewear": "face",
    "face shield": "hp_faceshield_clear",
    "mandible": "hp_mandible",
    "night vision mount": "hp_strake_g24",
}


def covered(pieces, direction, width=0.25):
    """Share of the head that hard parts cover around one direction."""
    p = np.concatenate([sample(m["tri"]) for n, m in pieces.items() if not any(s in n for s in SOFT)])
    p = p / np.linalg.norm(p, axis=1)[:, None]
    ahead = p @ np.array(direction)
    side = np.cross(direction, [0, 1, 0])
    u, v = (p @ side)[ahead > 0.8], p[ahead > 0.8][:, 1]
    cells = set(zip(np.floor((u + width) / width * 3).astype(int), np.floor((v + width) / width * 3).astype(int)))
    return sum((i, j) in cells for i in range(6) for j in range(6)) / 36


def head_facts(kind, pieces, rig):
    lines = []
    front = min(m["tri"][:, :, 2].min() for m in pieces.values())
    if kind == "helmet" and covered(pieces, (1, 0, 0)) > 0.5:
        lines.append("\t\tears = true,")
    visor = kind == "hp" and "hinge" in rig and "attachTo" not in rig and "slides" not in rig
    if visor or (kind == "helmet" and ("hinge" in rig or covered(pieces, (0, 0, -1)) > 0.5)):
        lines.append("\t\tface = true,")
    if kind == "face" and front < -0.9:
        lines.append("\t\tsticksOut = true,")
    if kind == "face" and "Head_Lens" in pieces:
        lines.append('\t\tclashes = { "eyes" },')
    if "conflicts" in rig:
        lines.append("\t\tclashes = { " + ", ".join(f'"{CLASHES[c]}"' for c in rig["conflicts"]) + " },")
    return lines


EYE = (0, 0, -0.35)  # studs, from the centre of the head


def window(pieces, hinge):
    """How many degrees up and down one sees through a visor that is down."""
    pivot = np.array([v / gear.STUD for v in hinge["pivot"]])
    turn = np.radians(-hinge["upDegrees"])
    c, s = np.cos(turn), np.sin(turn)
    down = np.array([[1, 0, 0], [0, c, -s], [0, s, c]])
    solid = [pieces[n]["tri"] for n in hinge["moving"] if n != "Head_Lens" and n in pieces]
    points = sample((np.concatenate(solid) - pivot) @ down.T + pivot, 0.02) - EYE
    ahead = points[(np.abs(points[:, 0]) < 0.12) & (points[:, 2] < 0)]
    angles = np.sort(np.degrees(np.arctan2(ahead[:, 1], -ahead[:, 2])))
    angles = np.concatenate([[-60], angles[np.abs(angles) < 60], [60]])
    return np.diff(angles).max()


def tint(folder, item, pieces):
    """Main colour of the cloth on each body part, for the body underneath."""
    files = json.load(open(f"{folder}/{item}/pbr.json"))
    found = {}
    for path in {files[n]["BaseColor"] for n in pieces}:
        image = bpy.data.images.load(f"{folder}/{item}/{path}")
        image.scale(64, 64)
        pixels = np.array(image.pixels).reshape(-1, 4)[:, :3]
        lit = pixels[pixels.sum(1) > 0.15]
        found[path] = "".join(f"{round(c * 255):02x}" for c in np.median(lit, axis=0))
    return [f'{n} = "{found[files[n]["BaseColor"]]}"' for n in sorted(pieces)]


def unpainted(folder, item, pieces):
    """Share of the surface that lands on empty texture: UVs from another export."""
    files = json.load(open(f"{folder}/{item}/pbr.json"))
    images, empty, whole = {}, 0, 0
    for name, mesh in pieces.items():
        path = files[mesh.get("source", name)]["BaseColor"]
        if path not in images:
            image = bpy.data.images.load(f"{folder}/{item}/{path}")
            images[path] = np.array(image.pixels, dtype="f4").reshape(image.size[1], image.size[0], -1)
            bpy.data.images.remove(image)
        height, width = images[path].shape[:2]
        x, y = (mesh["uv"].mean(1) * (width, height)).astype(int).T
        colour = images[path][np.clip(y, 0, height - 1), np.clip(x, 0, width - 1), :3]
        a, b, c = mesh["tri"].swapaxes(0, 1)
        area = np.linalg.norm(np.cross(b - a, c - a), axis=1)
        empty += area[colour.max(1) < 0.004].sum()
        whole += area.sum()
    return empty / whole


def number(n):
    text = f"{n:.4f}".rstrip("0").rstrip(".")
    return "0" if text in ("-0", "") else text


def vector(v):
    return f"Vector3.new({number(v[0])}, {number(v[1])}, {number(v[2])})"


def describe(folder, item):
    pieces, rig = gear.pieces(folder, item)
    share = unpainted(folder, item, pieces)
    if share > 0.1:
        print(f"{item}: {share:.0%} of it has no texture, export it again")
    kind = gear.kind_of(item)
    lines = [f'\t\tkind = "{kind}",', "\t\tpieces = {"]
    for name in sorted(pieces):
        mesh = pieces[name]
        points = mesh["tri"].reshape(-1, 3)
        low, high = points.min(0), points.max(0)
        lines.append(
            f'\t\t\t{{ name = "{name}", body = "{mesh["part"]}", '
            f"centre = {vector((low + high) / 2)}, size = {vector(high - low)} }},"
        )
    lines.append("\t\t},")
    if any(m["part"] == "Head" for m in pieces.values()):
        lines += head_facts(kind, pieces, rig)
    if kind == "uniform":
        lines.append("\t\ttint = { " + ", ".join(tint(folder, item, pieces)) + " },")
    if "colourOf" in rig:
        lines.append(f'\t\tcolourOf = "{rig["colourOf"]}",')
    if any(m["part"] == "UpperTorso" for m in pieces.values()):
        found = surfaces(pieces)
        lines.append("\t\tsurface = {")
        for face, (outer, inner) in found.items():
            if kind != "pack":
                lines.append(f'\t\t\t{face}Out = "{outer}",')
            if kind != "uniform":
                lines.append(f'\t\t\t{face}In = "{inner}",')
        lines.append("\t\t},")
    if "Head_Lens" in pieces:
        alpha = rig.get("lens", {}).get("alpha", gear.CLEAR)
        lines.append(f'\t\tlens = {{ name = "Head_Lens", alpha = {number(alpha)} }},')
    if "hinge" in rig:
        hinge = rig["hinge"]
        moving = ", ".join(f'"{n}"' for n in hinge["moving"])
        lines.append(
            f"\t\thinge = {{ pivot = {vector([v / gear.STUD for v in hinge['pivot']])}, "
            f"up = {number(hinge['upDegrees'])}, moving = {{ {moving} }} }},"
        )
        if "attachTo" not in rig and "slides" not in rig:
            lines.append(f"\t\twindow = {window(pieces, hinge):.0f},")
    if "slides" in rig:
        lines.append("\t\tslides = { " + ", ".join(f'"{n}"' for n in rig["slides"]) + " },")
    if "attachTo" in rig:
        lines.append(f'\t\tmount = "{rig["attachTo"]["mount"]}",')
    fits = {h: {} for h in rig.get("onlyFor", []) + rig.get("fitsHelmets", [])}
    fits.update(rig.get("helmetOffsetsStuds", {}))
    if fits:
        lines.append("\t\tfits = {")
        for helmet in sorted(fits):
            f = fits[helmet]
            move = (-f.get("out", 0), f["up"], f["back"]) if f else (0, 0, 0)
            line = f"\t\t\t{helmet} = {{ move = {vector(move)}"
            if f.get("scale", [1, 1, 1]) != [1, 1, 1]:
                line += f", scale = {vector(f['scale'])}"
            if f.get("shoeSlide"):
                line += f", slide = {number(f['shoeSlide'])}"
            lines.append(line + " },")
        lines.append("\t\t},")
    return item, "\n".join(lines)


def main():
    folder = sys.argv[1]
    items = gear.worn_items(folder)
    with ProcessPoolExecutor() as pool:
        described = dict(pool.map(describe, [folder] * len(items), items))
    os.makedirs(OUT, exist_ok=True)
    for name, kinds in FILES.items():
        first = {}  # colour versions share one model, so they share one entry
        lines = [
            "--!strict",
            "-- Generated by tools/wear/shapes.py from the item models. Do not edit.",
            'local Types = require("../Types")',
            "",
            "local shapes: { [string]: Types.Shape | string } = {",
        ]
        for item in sorted((i for i in items if gear.kind_of(i) in kinds), key=lambda i: (len(i), i)):
            text = described[item]
            if text in first:
                lines.append(f'\t{item} = "{first[text]}",')
                continue
            first[text] = item
            lines.append(f"\t{item} = {{\n{text}\n\t}},")
        lines += ["}", "", "return shapes", ""]
        with open(f"{OUT}/{name}.luau", "w") as file:
            file.write("\n".join(lines))
        print(name, len(first), "models,", sum(gear.kind_of(i) in kinds for i in items), "items")


if __name__ == "__main__":
    main()
