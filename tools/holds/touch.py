"""Measures whether the hands really touch what they hold, for every gun,
grenade, melee weapon and item to use, in first person and on the soldier.

    python tools/holds/touch.py <claude-items> <out folder> [id ...]

Runs frames.luau for the poses (so lune must be on the PATH) and puts the real
models in them. Writes holds.json with every number and holds.md with the worst
ones first. Everything is in studs; a stud is 28 cm.

    gap    air between the hand and the nearest point of the item
    middle how far the item is from the middle of the hand: 0 goes right through
           it, 1 is flush with its side, more is only its edge or air
    inside share of the item that is hidden inside the hand and forearm

The soldier's elbows are bent the way Roblox most likely does it, so its numbers
are good to about 0.1 stud. First person is exact.
"""

import json
import os
import subprocess
import sys
from collections import defaultdict
from concurrent.futures import ProcessPoolExecutor

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "../upload"))
import export  # noqa: E402

gear = export.gear
STEP = 0.05  # studs between the points a model is measured by
HAND = {"first person": 0.35, "soldier": 0.45}  # length of the arm's end that is the hand
FLOATS = 0.04  # a gap this wide can be seen
# Further from the middle, it leans on the edge instead of being held. The soldier's
# hand is a big block with the gun lying on top, or it would hide the gun.
EDGE = {"first person": 0.5, "soldier": 0.85}
HIDDEN = 0.6  # share of an item inside the arm that makes it hard to see


def points_on(tri):
    """Points all over a surface, no further apart than STEP."""
    points = [tri.reshape(-1, 3)]
    while len(tri):
        sides = np.linalg.norm(tri - np.roll(tri, -1, axis=1), axis=2)
        longest = sides.argmax(1)
        big = sides.max(1) > STEP
        tri, longest = tri[big], longest[big]
        row = np.arange(len(tri))
        a, b, c = tri[row, longest], tri[row, (longest + 1) % 3], tri[row, (longest + 2) % 3]
        middle = (a + b) / 2
        points.append(middle)
        tri = np.concatenate([np.stack([a, middle, c], 1), np.stack([middle, b, c], 1)])
    points = np.concatenate(points)
    # One point per tiny cell is enough.
    _, keep = np.unique((points / (STEP / 3)).round().astype(int), axis=0, return_index=True)
    return points[keep]


def triangles(folder, id):
    """{piece: (n, 3, 3)} in the item's own space, or None when there is no model."""
    name = f"{id}_v2" if os.path.isdir(f"{folder}/{id}_v2") else id
    path = f"{folder}/{name}"
    if not os.path.exists(f"{path}/rig.json"):
        return None
    if "meshes" in json.load(open(f"{path}/rig.json")):
        pieces = gear.read(folder, name)[0]
    else:
        pieces = export.gun_pieces(folder, name)
    return {piece: mesh["tri"] for piece, mesh in pieces.items()}


def load(job):
    folder, id = job
    pieces = triangles(folder, id)
    return id, pieces and {piece: points_on(tri) for piece, tri in pieces.items()}


def stands(frame, piece):
    """The steps that take a piece to where it is in a pose, or None while it is away."""
    if frame["kind"] == "gun" and frame["view"] == "first person":
        if piece == "Magazine":
            return [frame["magazine"]] if "magazine" in frame else None
        if piece in frame["parts"]:
            return [frame["parts"][piece], frame["item"]]
    if piece in frame.get("pieces", {}):
        # It came off, so it has a place of its own, or it's gone.
        return [frame["pieces"][piece]] if frame["pieces"][piece] else None
    return [frame["item"]]


def moved(cframe, points):
    c = np.array(cframe)
    return points @ c[3:].reshape(3, 3).T + c[:3]


def measure(points, hand, view):
    """How a hand meets some points: gap, middle and what is inside the whole arm."""
    c = np.array(hand["cframe"])
    local = (points - c[:3]) @ c[3:].reshape(3, 3)
    half = np.array(hand["size"]) / 2
    inside = float((np.abs(local) < half).all(1).mean())
    # The hand is the front end of the block, and -Z is its front.
    length = min(HAND[view], hand["size"][2])
    local[:, 2] += half[2] - length / 2
    out = np.maximum(np.abs(local) - [half[0], half[1], length / 2], 0)
    away = np.linalg.norm(out, axis=1)
    line = np.maximum(np.abs(local) - [0, 0, length / 2], 0)
    middle = float(np.linalg.norm(line, axis=1).min() / half[0])
    return round(float(away.min()), 3), round(middle, 2), round(inside, 2)


def check(args):
    """All poses with one item."""
    pieces, frames = args
    rows = []
    for frame in frames:
        placed = {}
        for piece, points in pieces.items():
            steps = stands(frame, piece)
            if steps is None:
                continue
            points = points * frame.get("scale", 1)
            for cframe in steps:
                points = moved(cframe, points)
            placed[piece] = points
        for hand in frame["hands"]:
            on = hand.get("on")
            chosen = [placed[on]] if on in placed else list(placed.values())
            gap, middle, inside = measure(np.concatenate(chosen), hand, frame["view"])
            rows.append(
                {k: frame[k] for k in ("kind", "id", "view", "name")}
                | {"hand": hand["side"], "on": on, "gap": gap, "middle": middle, "inside": inside}
                | ({"missing": True} if on and on not in placed else {})
            )
    return rows


def faults(row):
    if row["gap"] > FLOATS:
        return "floats"
    if row["middle"] > EDGE[row["view"]]:
        return "edge"
    # A handle or a ring is small enough to go into the fist.
    if row["inside"] > HIDDEN and row["on"] in (None, "Magazine"):
        return "hidden"
    return None


def report(rows, missing):
    lines = ["# Do the hands touch what they hold?", ""]
    bad = [r for r in rows if faults(r)]
    lines += [
        f"{len(rows)} hands checked in {len({(r['id'], r['view'], r['name']) for r in rows})} poses, "
        f"{len(bad)} with a fault. Lengths in studs (1 stud = 28 cm).",
        "",
        "| What | View | Hands | Float | Only the edge | Item hidden in the arm |",
        "|---|---|---|---|---|---|",
    ]
    groups = defaultdict(list)
    for r in rows:
        groups[r["kind"], r["view"]].append(r)
    for (kind, view), some in sorted(groups.items()):
        count = [sum(faults(r) == f for r in some) for f in ("floats", "edge", "hidden")]
        lines.append(f"| {kind} | {view} | {len(some)} | {count[0]} | {count[1]} | {count[2]} |")
    lines += ["", "## By pose, worst first", ""]
    lines += ["| What | View | Pose | Hand | Float | Edge | Of | Usual gap | Widest gap |", "|---|---|---|---|---|---|---|---|---|"]
    poses = defaultdict(list)
    for r in rows:
        poses[r["kind"], r["view"], r["name"], r["hand"]].append(r)
    table = []
    for key, some in poses.items():
        found = [faults(r) for r in some]
        floats, edge = found.count("floats"), found.count("edge")
        if floats or edge:
            gaps = sorted(r["gap"] for r in some)
            worst = max(some, key=lambda r: r["gap"])
            widest = f"{worst['gap']:.2f} {worst['id']}" if floats else ""
            cells = [*key, floats, edge, len(some), f"{gaps[len(gaps) // 2]:.2f}", widest]
            table.append((-sum(r["middle"] for r in some if faults(r)), cells))
    lines += ["| " + " | ".join(map(str, cells)) + " |" for _, cells in sorted(table)]
    lines += ["", "## By item, worst first", ""]
    lines += ["| Item | Float | Edge | Of | Widest gap | Where |", "|---|---|---|---|---|---|"]
    items = defaultdict(list)
    for r in rows:
        items[r["id"]].append(r)
    ranked = sorted(items.items(), key=lambda i: -sum(r["middle"] for r in i[1] if faults(r)) / len(i[1]))
    for id, some in ranked:
        found = [faults(r) for r in some]
        w = max(some, key=lambda r: r["gap"])
        where = f"{w['view']}, {w['name']}, {w['hand']} hand" if w["gap"] > FLOATS else ""
        if any(found):
            cells = [id, found.count("floats"), found.count("edge"), len(some), f"{w['gap']:.2f}", where]
            lines.append("| " + " | ".join(map(str, cells)) + " |")
    if missing:
        lines += ["", "No model: " + ", ".join(sorted(missing))]
    return "\n".join(lines) + "\n"


def main():
    folder, out, only = sys.argv[1], sys.argv[2], set(sys.argv[3:])
    os.makedirs(out, exist_ok=True)
    script = os.path.join(HERE, "frames.luau")

    def frames(shapes):
        json.dump(shapes, open(f"{out}/shapes.json", "w"))
        subprocess.run(["lune", "run", script, f"{out}/shapes.json", f"{out}/frames.json"], check=True)
        return json.load(open(f"{out}/frames.json"))

    ids = {f["id"] for f in frames({})}
    ids = ids & only if only else ids
    with ProcessPoolExecutor() as pool:
        models = {i: m for i, m in pool.map(load, [(folder, i) for i in sorted(ids)]) if m}
        shapes = {}
        for id, pieces in models.items():
            points = np.concatenate(list(pieces.values()))
            shapes[id] = {
                "size": np.ptp(points, axis=0).tolist(),
                "pieces": {
                    name: {
                        "size": np.ptp(some, axis=0).tolist(),
                        "middle": ((some.max(0) + some.min(0)) / 2).tolist(),
                    }
                    for name, some in pieces.items()
                },
            }
        wanted = defaultdict(list)
        for frame in frames(shapes):
            if frame["id"] in models:
                wanted[frame["id"]].append(frame)
        rows = [r for some in pool.map(check, [(models[id], f) for id, f in wanted.items()]) for r in some]
    json.dump(rows, open(f"{out}/holds.json", "w"), indent=0)
    with open(f"{out}/holds.md", "w") as file:
        file.write(report(rows, ids - set(models)))
    print(report(rows, ids - set(models)))


if __name__ == "__main__":
    main()
