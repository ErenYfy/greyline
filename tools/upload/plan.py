"""Packs everything the game needs from Roblox into one folder to upload from.

    python tools/upload/plan.py <export> <out> --items <claude-items> --sounds <sounds> --icons <icons> --effects <pictures> [--first <list>]

<export> is what tools/upload/export.py wrote. Nothing is uploaded from here.
Writes <out>/plan.json and <out>/parts/*.zip, small enough to move one by one.
plan.json holds

    files    every file to upload, in order: guns and their pictures first, so
             that a stop halfway leaves whole models. `kind` is Model, Image or Audio
    models   what each uploaded model must turn into: size, place and look of
             every mesh. tools/upload/assemble.luau builds them from it
    surfaces the map's tiling surfaces, and `overlays` its see-through pictures

With --first only what tools/upload/first.luau lists is packed: the smallest
thing worth looking at, to go up before everything else.

A picture that is all black where metal would be is not uploaded: Roblox takes
no picture as "no metal".

Inventory pictures are made as small as the stash shows them. Roblox doesn't do
that for pictures on a screen by itself, and a full stash shows hundreds.
"""

import argparse
import errno
import hashlib
import io
import json
import os
import re
import subprocess
import sys
import time
import wave
import zipfile
from concurrent.futures import ProcessPoolExecutor, ThreadPoolExecutor

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "../wear"))
import gear  # noqa: E402

LARGEST = 20_000_000  # bytes Roblox takes in one file
PART = 24_000_000  # bytes in one zip
AT_ONCE = 24  # files read at the same time; they lie on a slow shared drive
SHELVES = ("Guns", "GunParts", "Wear", "Items", "Props", "GunsLite", "GunPartsLite", "WearLite")
# Pixels for one cell of the stash, which is 54 on a full HD screen and 108 on 4K,
# and the least: what is worn is shown bigger than its cells.
CELL, SMALLEST = 96, 192
# Heard in every raid. If the month's sound uploads run out, these are in.
FIRST_SOUNDS = ("guns/ar556/", "guns/handling/", "steps/", "impacts/", "combat/", "guns/")
SOUNDS = {"guns": "guns/", "world": "", "combat": "combat/"}
PLAIN = {"flame", "glass", "glow"}  # map surfaces that are only a Roblox material
KINDS = {".fbx": "Model", ".png": "Image", ".wav": "Audio", ".ogg": "Audio", ".mp3": "Audio"}


def shrink(job):
    """Saves a picture with its longest side as long as it needs."""
    source, target, longest = job
    picture = Image.open(source).convert("RGBA")
    share = longest / max(picture.size)
    if share < 1:
        size = [max(1, round(side * share)) for side in picture.size]
        # With the colours weighed by how solid they are, no dark edge comes in.
        picture = picture.convert("RGBa").resize(size, Image.LANCZOS).convert("RGBA")
    picture.save(target)
    return target


def icons_of(folder, out):
    """The inventory pictures in the size the stash shows them, by item."""
    cells = json.loads(subprocess.run(["lune", "run", f"{HERE}/cells.luau"], capture_output=True, check=True, text=True).stdout)
    names = [f[:-4] for f in sorted(os.listdir(folder)) if f.endswith(".png")]
    os.makedirs(f"{out}/icons", exist_ok=True)
    jobs = [(f"{folder}/{n}.png", f"{out}/icons/{n}.png", max(SMALLEST, CELL * cells.get(n, 1))) for n in names]
    with ThreadPoolExecutor(AT_ONCE) as pool:
        return dict(zip(names, pool.map(shrink, jobs)))


def boxes(path):
    """Centre and size of every mesh in a file, in studs. The files hold them
    turned half around, because Roblox turns them back (export.py)."""
    out = {}
    for name, (low, high) in gear.boxes(path).items():
        out[name] = {"at": ((low + high) / 2 * (-1, 1, -1)).round(5).tolist(), "size": (high - low).round(5).tolist()}
    return out


def content(path):
    """The shared drive refuses a read now and then, and takes it a moment later."""
    for wait in (1, 4, 15, None):
        try:
            with open(path, "rb") as file:
                return file.read()
        except OSError as problem:
            if wait is None or problem.errno != errno.EIO:
                raise
            time.sleep(wait)


def drawing(path):
    return Image.open(io.BytesIO(content(path)))


def black(path):
    return max(high for _, high in np.atleast_2d(drawing(path).convert("RGB").getextrema())) <= 2


def see_through(path):
    picture = drawing(path)
    return picture.mode in ("RGBA", "LA") and picture.getchannel("A").getextrema()[0] < 250


def picture_of(surface, props):
    """The file of a surface whose picture is laid on by hand, not tiled."""
    name = surface.removeprefix("leaf_")
    path = f"{props}/pictures/{'leaves/' if surface != name else ''}{name}.png"
    assert os.path.exists(path), f"no picture for the surface {surface}"
    return path


class Plan:
    def __init__(self):
        self.files, self.known, self.paths = [], {}, {}

    def add(self, key, path):
        if key in self.known:
            return key
        kind = KINDS[os.path.splitext(path)[1].lower()]
        size = os.path.getsize(path)
        assert 0 < size <= LARGEST, f"{key} is {size:,} bytes"
        self.known[key] = {"key": key, "kind": kind, "file": f"{len(self.files):05}{os.path.splitext(path)[1].lower()}"}
        self.paths[key] = path
        self.files.append(self.known[key])
        return key

    def pack(self, out):
        """Pictures and sounds don't shrink, so the zips only hold them together."""
        os.makedirs(f"{out}/parts", exist_ok=True)
        part, number, full = None, 0, 0
        for at in range(0, len(self.files), AT_ONCE):
            files = self.files[at : at + AT_ONCE]
            with ThreadPoolExecutor(AT_ONCE) as pool:
                contents = list(pool.map(content, [self.paths[file["key"]] for file in files]))
            for file, data in zip(files, contents):
                if part is None or full + len(data) > PART:
                    if part:
                        part.close()
                    number, full = number + 1, 0
                    part = zipfile.ZipFile(f"{out}/parts/{number:03}.zip", "w", zipfile.ZIP_STORED)
                file["part"] = f"{number:03}.zip"
                file["sha"] = hashlib.sha256(data).hexdigest()
                part.writestr(file["file"], data)
                full += len(data)
        part.close()
        return number


def main():
    args = argparse.ArgumentParser()
    args.add_argument("export")
    args.add_argument("out")
    for name in ("items", "sounds", "icons", "effects"):
        args.add_argument(f"--{name}", required=True)
    args.add_argument("--first")
    args.add_argument("--clean", help="pictures to send in place of the drawn ones, <fingerprint>.png and icons/<item>.png")
    args = args.parse_args()
    first = json.load(open(args.first)) if args.first else None

    def packed(what, name):
        """Everything is, unless there is a list."""
        return first is None or (name.startswith(tuple(first[what])) if what == "sounds" else name in first[what])

    manifest = json.load(open(f"{args.export}/manifest.json"))
    # Where each texture is: made smaller by export.py, or as it was drawn.
    drawn = {
        mark: f"{args.export if picture.get('made') else args.items}/{picture['path']}"
        for mark, picture in manifest["pictures"].items()
    }
    # Square codes look like QR codes to Roblox, which cost us a blocked picture.
    # Barcodes are gone too, to be safe.
    for file in sorted(os.listdir(args.clean)) if args.clean else ():
        if not file.endswith(".png"):
            continue
        mark = os.path.splitext(file)[0]
        assert mark in drawn, f"{file} takes the place of no picture; was its item drawn again?"
        drawn[mark] = f"{args.clean}/{file}"
    props = f"{args.export}/Props"
    models = {**manifest["models"], "Props": manifest["props"]}
    plan, wanted = Plan(), {}

    jobs = [(shelf, id) for shelf in SHELVES for id in sorted(models.get(shelf, {}))
            if packed("props" if shelf == "Props" else "items", id)]
    if first:
        # The props need surfaces too.
        first["surfaces"] += [part["surface"] for id in first["props"] if id in models["Props"] for part in models["Props"][id]["parts"]]
        print("no model for", ", ".join(sorted({*first["items"], *first["props"]} - {id for _, id in jobs})))
    path = {job: f"{props}/{job[1]}.fbx" if job[0] == "Props" else "/".join((args.export, *job, job[1])) + ".fbx" for job in jobs}
    marks = {kind: sorted({m["textures"][kind] for shelf, id in jobs if shelf != "Props"
                           for m in models[shelf][id].values() if kind in m["textures"]}) for kind in ("Metalness", "BaseColor")}
    tiled = {os.path.basename(f).rsplit("_", 1)[0] for f in manifest["surfaces"] if f.startswith("surfaces/")}
    with ProcessPoolExecutor() as pool:
        found = dict(zip(jobs, pool.map(boxes, [path[job] for job in jobs], chunksize=16)))
    with ThreadPoolExecutor(AT_ONCE) as pool:

        def those(kind, test):
            files = [drawn[mark] for mark in marks[kind]]
            return {mark for mark, yes in zip(marks[kind], pool.map(test, files)) if yes}

        dull, clear = those("Metalness", black), those("BaseColor", see_through)

    for shelf, id in jobs:
        plan.add(f"model/{shelf}/{id}", path[shelf, id])
        meshes = found[shelf, id]
        if shelf == "Props":
            looks = {part["name"]: part for part in models[shelf][id]["parts"]}
            assert set(looks) == set(meshes), f"{id} has other meshes than its list"
            for name, mesh in meshes.items():
                look = looks[name]
                mesh |= {k: look[k] for k in ("surface", "colour", "clear", "glow")}
                if look["surface"] not in tiled | PLAIN:
                    file = picture_of(look["surface"], props)
                    mesh["textures"] = {"BaseColor": plan.add(f"map/{look['surface']}", file)}
                    mesh["see_through"] = see_through(file)
            wanted.setdefault(shelf, {})[id] = {"collide": models[shelf][id]["collide"], "meshes": meshes}
            continue
        for name, mesh in meshes.items():
            mesh["textures"] = {}
            mesh["see_through"] = models[shelf][id][name]["textures"].get("BaseColor") in clear
            for kind, mark in models[shelf][id][name]["textures"].items():
                if mark not in dull:
                    mesh["textures"][kind] = plan.add(f"picture/{mark}", drawn[mark])
        wanted.setdefault(shelf, {})[id] = {"meshes": meshes}

    surfaces, overlays = {}, {}
    for file in manifest["surfaces"]:
        folder, name = os.path.split(file)
        name = name.removesuffix(".png")
        if folder == "surfaces":
            surface, kind = name.rsplit("_", 1)
            if not packed("surfaces", surface):
                continue
            surfaces.setdefault(surface, {})[kind] = plan.add(f"map/{name}", f"{props}/{file}")
        elif folder == "pictures/overlays" and packed("overlays", name):
            overlays[name] = plan.add(f"map/overlay_{name}", f"{props}/{file}")

    drawings = icons_of(args.icons, args.out)
    # The same for the inventory pictures, already in the size the stash shows.
    tidy = f"{args.clean}/icons" if args.clean else ""
    for file in sorted(os.listdir(tidy)) if os.path.isdir(tidy) else ():
        name = os.path.splitext(file)[0]
        assert name in drawings, f"{file} takes the place of no inventory picture"
        drawings[name] = f"{tidy}/{file}"
    icons = {name: plan.add(f"icon/{name}", file) for name, file in drawings.items() if packed("items", name)}
    effects = {f[:-4]: plan.add(f"effect/{f[:-4]}", f"{args.effects}/{f}") for f in sorted(os.listdir(args.effects)) if f.endswith(".png")}

    sounds = {}
    for folder, start in SOUNDS.items():
        parts = f"{args.sounds}/{folder}/parts"
        for at, _, files in os.walk(parts):
            for file in files:
                name, ending = os.path.splitext(os.path.relpath(os.path.join(at, file), parts))
                if KINDS.get(ending) == "Audio" and packed("sounds", start + name):
                    assert start + name not in sounds, f"two files for the sound {start + name}"
                    sounds[start + name] = os.path.join(at, file)
    rank = lambda name: next((i for i, s in enumerate(FIRST_SOUNDS) if name.startswith(s)), len(FIRST_SOUNDS))  # noqa: E731
    for name in sorted(sounds, key=lambda n: (rank(n), n)):
        if sounds[name].endswith(".wav"):
            with wave.open(sounds[name]) as sound:
                assert sound.getnframes() > 0, f"{name} is empty"
        assert re.fullmatch(r"[\w/]+", name), name
        plan.add(f"sound/{name}", sounds[name])

    parts = plan.pack(args.out)
    with open(f"{args.out}/plan.json", "w") as file:
        json.dump({"files": plan.files, "models": wanted, "surfaces": surfaces, "overlays": overlays,
                   "icons": icons, "effects": effects, "sounds": {n: f"sound/{n}" for n in sorted(sounds)}}, file, indent=1)
    count = {kind: sum(f["kind"] == kind for f in plan.files) for kind in ("Model", "Image", "Audio")}
    print(f"{count['Model']} models, {count['Image']} pictures, {count['Audio']} sounds in {parts} parts")
    print(f"{len(dull)} pictures left out because there is no metal on them")


if __name__ == "__main__":
    main()
