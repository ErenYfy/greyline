"""What the views of the town cost at each graphics level, and what joining downloads.

    python tools/speed/town.py <parts.json> <folder with the .mesh files and pictures> [fog in studs]

Looks in eight directions from every named point of the town. Walls hide nothing here,
so the real numbers are lower; compare them only with each other. The levels are read
from src/shared/Speed.luau, the rules of what is left out are those of client/Clutter.
"""
import collections, json, math, os, re, struct, sys

import numpy as np

FOV, WIDE = 70, 16 / 9
NEAR = 100  # studs around a start that have to be there first
TRIANGLE, PIXEL = 15, 0.9  # bytes to send, as in join.luau
HELD = 1.33  # bytes a pixel keeps in memory


def levels():
    here = os.path.dirname(os.path.abspath(__file__))
    with open(os.path.join(here, "../../src/shared/Speed.luau")) as f:
        block = f.read().split("Speed.LEVELS = {")[1].split("} :: { Level }")[0]
    return [{k: float(v) for k, v in re.findall(r"(\w+) = ([\d.]+)", part)} for part in re.findall(r"\{([^{}]*)\}", block)]


class Files:
    def __init__(self, folder):
        self.folder, self.known = folder, {}

    def triangles(self, name):
        if name not in self.known:
            try:
                with open(os.path.join(self.folder, name), "rb") as f:
                    head = f.read(64)
                self.known[name] = struct.unpack_from("<HBBII", head, head.index(b"\n") + 1)[4]
            except (OSError, ValueError, struct.error):
                self.known[name] = 0
        return self.known[name]

    def pixels(self, name):
        from PIL import Image

        if name not in self.known:
            try:
                w, h = Image.open(os.path.join(self.folder, name)).size
                self.known[name] = w * h
            except OSError:
                self.known[name] = 0
        return self.known[name]


def pictures(part):
    names = {part["tx"]} if part.get("tx") else set()
    if part.get("look"):
        names |= {f"{part['look']}_{kind}.jpg" for kind in (part.get("maps") or "").split(",") if kind}
    if part.get("leaf"):
        names.add(part["leaf"] + "_Color.png")
    return names


def main():
    data, files = json.load(open(sys.argv[1])), Files(sys.argv[2])
    fog = float(sys.argv[3]) if len(sys.argv) > 3 else 400
    hidden = ("Solid", "Points", "Lamps")
    town = [p for p in data["parts"] if p["n"].startswith("Workspace.") and p["n"].split(".")[1] not in hidden and (p["t"] < 1 or p.get("leaf"))]
    eyes = [(p["n"].split(".")[2], np.array(p["p"]) + (0, 5, 0)) for p in data["parts"] if p["n"].startswith("Workspace.Points")]
    tri = np.array([files.triangles(p["m"]) if p.get("m") else 12 for p in town])
    at = np.array([p["p"] for p in town])
    size = np.sort(np.array([p["s"] for p in town]), axis=1)
    round_ = np.linalg.norm(size, axis=1) / 2
    casts = np.array([p["sh"] for p in town])
    leaf = np.array([bool(p.get("leaf")) for p in town])
    inside = np.array([bool(re.search(r"(Folds|Packing)$", p["n"])) for p in town])
    slight = (size[:, 2] <= 2.5) & (size[:, 1] < 1.2) & ~leaf
    half = math.tan(math.radians(FOV / 2))
    down, side = math.atan(half), math.atan(half * WIDE)

    def view(eye, yaw):
        v = at - eye
        z = v @ (math.sin(yaw), 0, math.cos(yaw))
        x, y = np.abs(v @ (math.cos(yaw), 0, -math.sin(yaw))), np.abs(v[:, 1])
        return (
            (z + round_ > 0)
            & (x * math.cos(side) - z * math.sin(side) < round_)
            & (y * math.cos(down) - z * math.sin(down) < round_)
        )

    lamps = np.array([l["p"] for l in data["lights"] if l["sh"]])
    reach = np.array([l["r"] for l in data["lights"] if l["sh"]])
    print(f"the town: {len(town)} pieces, {tri.sum() / 1e6:.2f} million triangles, {len(data['lights'])} lamps")
    print("millions of triangles and pieces; sun = all that throws a shadow within 300 studs, lamps = drawn again for lamps at night")
    before = {"pixels": 0, "small": 0, "casts": 0, "shadows": 8}
    for name, level in [("as it was", before), *zip(("Low", "Medium", "High"), levels())]:
        rows = []
        for where, eye in eyes:
            away = np.linalg.norm(at - eye, axis=1)
            shown = away - round_ < fog
            thrown = casts & (size[:, 2] >= level["casts"])
            if level is not before:
                shown &= ~inside & ~(slight & (size[:, 2] * 540 < level["small"] * away * half))
                thrown &= ~inside
            sun = thrown & (away < 300)
            order = np.argsort(np.linalg.norm(lamps - eye, axis=1))[: int(level["shadows"]) if level is before else max(1, int(level["shadows"]))]
            lit = sum((tri * (thrown & (np.linalg.norm(at - lamps[i], axis=1) - round_ < reach[i]))).sum() for i in order)
            for k in range(8):
                ok = shown & view(eye, k * math.pi / 4)
                rows.append((tri[ok].sum(), ok.sum(), tri[sun].sum(), sun.sum(), lit, where, k * 45))
        rows.sort(key=lambda r: -r[0])
        a = np.array([r[:5] for r in rows], float)
        print(f"{name:10} heaviest {a[0, 0] / 1e6:.2f} ({int(a[0, 1])}) at {rows[0][5]}, {rows[0][6]} degrees; usual {np.median(a[:, 0]) / 1e6:.2f} ({int(np.median(a[:, 1]))}); sun {np.median(a[:, 2]) / 1e6:.2f} ({int(np.median(a[:, 3]))}); lamps {np.median(a[:, 4]) / 1e6:.2f}")

    def load(chosen):
        mesh = {p["m"] for p in chosen if p.get("m")}
        look = set().union(*(pictures(p) for p in chosen))
        t, px = sum(files.triangles(m) for m in mesh), sum(files.pixels(n) for n in look)
        return t * TRIANGLE / 1e6, px * PIXEL / 1e6, px * HELD / 1e6

    near = [load([p for p, d in zip(town, np.linalg.norm(at - eye, axis=1)) if d < NEAR]) for _, eye in eyes[:: max(1, len(eyes) // 40)]]
    a, whole = np.array(near), load(town)
    print(f"to download before one can play: {np.median(a[:, 0] + a[:, 1]):.0f} MB, at most {(a[:, 0] + a[:, 1]).max():.0f}; the whole town {whole[0] + whole[1]:.0f} MB; its pictures keep {whole[2]:.0f} MB")


if __name__ == "__main__":
    main()
