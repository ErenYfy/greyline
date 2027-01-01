"""Saves every model the way the game needs it, ready for the day uploads are
allowed. Nothing is uploaded from here.

    python tools/upload/export.py <claude-items> <out> [--ids game_ids.json] [id ...]

Writes <out>/<shelf>/<id>/<id>.fbx in studs, in the space the game's code
expects, where the shelf is its folder in ServerStorage.Assets:

    Wear      worn gear, with rigs and packs cut in front, middle and back pieces
    Items     anything held or lying about, also melee weapons and grenades
    Guns      guns, muzzle to -Z
    GunParts  what goes on them, around the point where it mounts
    GunsLite, GunPartsLite, WearLite   light versions, for guns in other hands and on the
              ground (<name>_lite.fbx and pbr_lite.json in the same folder)
    Props     the map's props (made by tools/map/export.py)

manifest.json next to them says how big every mesh is and which textures it
takes, and lists the pictures once each, because many models share them. A
picture sharper than anyone can see is saved smaller in <out>/pictures, the rest
stay where they are. Every file is read back and compared before it counts as
done. A model with a problem is left out and named at the end; the command then
fails.

Run tools/upload/check.luau on the manifest to compare it with the game's items.

`--ids` is the list of game ids for gun parts. Without it they are left out.
"""

import hashlib
import json
import os
import re
import struct
import subprocess
import sys
from concurrent.futures import ProcessPoolExecutor

import bpy
import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "../wear"))
import gear  # noqa: E402

TRIANGLES = 20000  # Roblox's limit for one mesh
PIXELS = 4096  # and for a picture
UNPAINTED = 0.1  # share of a model on empty texture that means a mix-up
# How many pixels of a picture on one stud of the model are worth having. On a
# full HD screen a stud has 770 pixels one stud away and 250 from three studs.
SHARP = {"Guns": 700, "GunParts": 700, "Items": 500, "Wear": 250, "GunsLite": 200, "GunPartsLite": 200, "WearLite": 250}
SHARP_UNIFORM = 500  # also on the player's own arms
SOFT = {"Roughness", "Metalness"}  # half of that does for how it shines
SMALLEST = 64
GUN_STUDS = 3.57  # studs in a metre for guns and their parts
# Roblox turns every mesh half around when it takes an FBX (seen on the first
# upload, 24 December 2026), so the files hold them turned the other way.
AROUND = np.array([-1.0, 1.0, -1.0])
OWNER = {}  # pieces cut out of another one take its pictures: {piece: other}


def gun_pieces(folder, name, lite=False):
    """A gun or a part, turned from +X ahead to -Z ahead."""
    rig = json.load(open(f"{folder}/{name}/rig.json"))
    meshes = {}
    for mesh, geometry, place in gear.geometry(gear.fbx(f"{folder}/{name}", lite)):
        points, corners, uv, normal = gear.corners(geometry)
        assert not place["turn"].any(), f"{mesh} is turned, apply its rotation in Blender"
        points = (points * place["scale"] + place["at"]) / 100
        turn = lambda v: v[..., [2, 1, 0]] * (1, 1, -1)  # noqa: E731
        meshes[mesh] = {
            "tri": turn(points)[corners].reshape(-1, 3, 3),
            "uv": uv.reshape(-1, 3, 2),
            "normal": turn(normal).reshape(-1, 3, 3),
        }
    a, b = (np.array(rig[k])[[1, 2, 0]] * (-1, 1, -1) * GUN_STUDS for k in ("bboxMin", "bboxMax"))
    points = np.concatenate([m["tri"].reshape(-1, 3) for m in meshes.values()])
    off = np.abs(np.array([points.min(0), points.max(0)]) - [np.minimum(a, b), np.maximum(a, b)]).max()
    assert off < (0.05 if lite else 0.02), f"{off:.3f} studs away from its rig.json"
    return meshes


def build(name, mesh):
    corners = mesh["tri"].reshape(-1, 3)
    points, index = np.unique(corners.round(6), axis=0, return_inverse=True)
    index = index.reshape(-1, 3)
    # Cutting can leave slivers with no surface.
    a, b, c = index.T
    good = (a != b) & (b != c) & (a != c)
    index = index[good]
    assert len(index) <= TRIANGLES, f"{name} has {len(index)} triangles"
    data = bpy.data.meshes.new(name)
    # The exporter turns Blender's (x, y, z) into (x, z, -y).
    points = points * AROUND
    data.from_pydata((points[:, [0, 2, 1]] * (1, -1, 1)).tolist(), [], index.tolist())
    assert len(data.polygons) == len(index), name
    data.uv_layers.new().data.foreach_set("uv", mesh["uv"][good].astype("f4").ravel())
    normal = (mesh["normal"][good].reshape(-1, 3) * AROUND)[:, [0, 2, 1]] * (1, -1, 1)
    length = np.linalg.norm(normal, axis=1, keepdims=True)
    data.normals_split_custom_set((normal / np.maximum(length, 1e-9)).tolist())
    bpy.context.collection.objects.link(bpy.data.objects.new(name, data))
    return len(index)


def write(path, pieces):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    triangles = {name: build(name, mesh) for name, mesh in pieces.items()}
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.export_scene.fbx(
        filepath=path, bake_space_transform=True, axis_forward="-Z", axis_up="Y",
        apply_unit_scale=False, global_scale=0.01, use_mesh_modifiers=False,
        mesh_smooth_type="OFF", add_leaf_bones=False, bake_anim=False,
    )
    saved = gear.boxes(path)
    assert set(saved) == set(pieces), "pieces are missing from the file"
    for name, mesh in pieces.items():
        points = mesh["tri"].reshape(-1, 3) * AROUND
        off = np.abs(saved[name] - np.array([points.min(0), points.max(0)])).max()
        assert off < 0.001, f"{name} is {off:.4f} studs off in the file"
    return triangles


def picture(path):
    """Checks a texture and returns its fingerprint and its size."""
    with open(path, "rb") as file:
        data = file.read()
    assert data[:4] == b"\x89PNG", f"{os.path.basename(path)} is no PNG"
    wide, high = struct.unpack(">II", data[16:24])
    assert max(wide, high) <= PIXELS, f"{os.path.basename(path)} is {wide} x {high}"
    # Colours of one item share most of their pictures, saved at another time.
    # Only the drawing counts, not the date in the file.
    drawing, at = hashlib.sha256(), 8
    while at < len(data):
        length, chunk = struct.unpack(">I4s", data[at : at + 8])
        if chunk in (b"IHDR", b"PLTE", b"tRNS", b"IDAT"):
            drawing.update(data[at + 8 : at + 8 + length])
        at += 12 + length
    return drawing.hexdigest()[:16], max(wide, high)


def spread(mesh):
    """How much surface a mesh has, in studs and on its picture."""
    a, b = mesh["tri"][:, 1] - mesh["tri"][:, 0], mesh["tri"][:, 2] - mesh["tri"][:, 0]
    c, d = mesh["uv"][:, 1] - mesh["uv"][:, 0], mesh["uv"][:, 2] - mesh["uv"][:, 0]
    return np.array([
        np.linalg.norm(np.cross(a, b), axis=1).sum(), np.abs(c[:, 0] * d[:, 1] - c[:, 1] * d[:, 0]).sum(),
    ])


def fitted(folder, path, out, sharp, surface):
    """A texture as the game gets it: {fingerprint: where and how big}, halved for
    as long as nobody can see that."""
    mark, pixels = picture(f"{folder}/{path}")
    studs, painted = surface
    enough = sharp * (studs / max(painted, 1e-9)) ** 0.5
    size = pixels
    while size / 2 >= max(enough, SMALLEST):
        size //= 2
    if size == pixels:
        return mark, {"path": path, "pixels": pixels}
    mark = f"{mark}_{size}"
    small = f"pictures/{mark}.png"
    if not os.path.exists(f"{out}/{small}"):
        os.makedirs(f"{out}/pictures", exist_ok=True)
        with Image.open(f"{folder}/{path}") as image:
            assert image.mode in ("L", "RGB", "RGBA"), f"{path} is {image.mode}"
            # Another process may be making the same one.
            draft = f"{out}/{small}.{os.getpid()}"
            image.reduce(pixels // size).save(draft, "PNG")
        os.replace(draft, f"{out}/{small}")
    return mark, {"path": small, "pixels": size, "made": True}


def export(job):
    folder, out, shelf, id, name = job
    lite = shelf.endswith("Lite")
    try:
        if shelf in ("Wear", "WearLite"):
            pieces = gear.pieces(folder, name, lite)[0]
        elif shelf == "Items" and "meshes" in json.load(open(f"{folder}/{name}/rig.json")):
            pieces = gear.read(folder, name)[0]
        else:
            pieces = gun_pieces(folder, name, lite)
        if lite:
            full = {mesh for mesh, _, _ in gear.geometry(gear.fbx(f"{folder}/{name}"))}
            sources = {mesh.get("source", piece) for piece, mesh in pieces.items()}
            assert sources == full, f"other meshes than the full one: {sorted(full ^ sources)}"
        paint = "pbr_lite.json" if lite else "pbr.json"
        source = json.load(open(f"{folder}/{name}/{paint}"))
        empty = gear.unpainted(folder, name, pieces, paint)
        assert empty < UNPAINTED, f"{empty:.0%} of it has no texture, export it again"
        triangles = write(f"{out}/{shelf}/{id}/{id}.fbx", pieces)
        sharp = SHARP_UNIFORM if gear.kind_of(name) == "uniform" else SHARP[shelf]
        surface = {}
        for piece, mesh in pieces.items():
            for file in source[mesh.get("source", piece)].values():
                surface[file] = surface.get(file, 0) + spread(mesh)
        meshes, pictures = {}, {}
        for piece, mesh in pieces.items():
            files = source[mesh.get("source", piece)]
            points = mesh["tri"].reshape(-1, 3)
            size = (points.max(0) - points.min(0)).round(4).tolist()
            meshes[piece] = {"triangles": triangles[piece], "size": size, "textures": {}}
            for kind, file in files.items():
                if file:
                    if file not in pictures:
                        pictures[file] = fitted(
                            folder, f"{name}/{file}", out, sharp / 2 if kind in SOFT else sharp, surface[file]
                        )
                    meshes[piece]["textures"][kind] = pictures[file][0]
        return job, None, meshes, dict(pictures.values())
    except Exception as problem:  # noqa: BLE001  (named at the end, the rest goes on)
        return job, f"{type(problem).__name__}: {problem}", None, None


def jobs(folder, out, ids):
    """Which folder is which id on which shelf."""
    found, unknown = [], []
    names = sorted(
        n for n in os.listdir(folder) if n[0] != "_" and os.path.isdir(f"{folder}/{n}")
    )
    for name in names:
        if f"{name}_v2" in names:
            continue  # the newer one counts
        id = name.removesuffix("_v2")
        if not (os.path.exists(f"{folder}/{name}/rig.json") and gear.fbx(f"{folder}/{name}")):
            unknown.append(f"{name}: no rig.json or FBX yet")
        elif gear.kind_of(name) in gear.KINDS:
            found.append((folder, out, "Wear", id, name))
        elif name in ids:
            found.append((folder, out, "GunParts", ids[name], name))
        elif "meshes" in json.load(open(f"{folder}/{name}/rig.json")) or name.startswith("melee_"):
            found.append((folder, out, "Items", id, name))
        elif os.path.exists(f"src/shared/Guns/{id}.luau") or name.endswith("_v2") or "Port" in json.load(
            open(f"{folder}/{name}/rig.json")
        ).get("points", {}):
            found.append((folder, out, "Guns", id, name))
        else:
            unknown.append(f"{name}: not in the list of ids")
    found += [
        (folder, out, f"{shelf}Lite", id, name)
        for folder, out, shelf, id, name in found
        if shelf in ("Guns", "GunParts", "Wear") and gear.fbx(f"{folder}/{name}", lite=True)
    ]
    return found, unknown


def props(out):
    """The map draws its own signs and surfaces first, then its props."""
    pictures = f"{out}/pictures"
    env = {**os.environ, "MAP_PICTURES": pictures}
    maps = os.path.join(HERE, "../map")
    # Every script that draws a sheet of signs for the props, whatever it is called.
    labels = [
        file[:-3]
        for file in sorted(os.listdir(maps))
        if file.endswith(".py") and all(word in open(f"{maps}/{file}").read() for word in ("Sheet(", "__main__"))
    ]
    for tool, to in (*((name, pictures) for name in labels), ("textures", f"{out}/surfaces"), ("export", out)):
        os.makedirs(to, exist_ok=True)
        command = [sys.executable, f"{maps}/{tool}.py", to]
        subprocess.run(command, env=env, check=True, capture_output=True, text=True)
    drawn = sorted(
        os.path.relpath(os.path.join(at, file), out)
        for part in ("pictures", "surfaces")
        for at, _, files in os.walk(f"{out}/{part}")
        for file in files
        if file.endswith((".png", ".jpg"))
    )
    return json.load(open(f"{out}/props.json")), drawn


def main():
    args = sys.argv[1:]
    ids = {}
    if "--ids" in args:
        at = args.index("--ids")
        ids = json.load(open(args[at + 1]))["ids"]
        del args[at : at + 2]
    folder, out, only = args[0], args[1], set(args[2:])
    todo, unknown = jobs(folder, out, ids)
    seen = {}
    for job in todo:
        assert seen.setdefault(job[2:4], job) is job, f"two models are {job[2]}/{job[3]}"
    todo = [job for job in todo if not only or job[3] in only or job[4] in only]
    manifest, problems = {"models": {}, "pictures": {}, "props": {}, "surfaces": []}, []
    with ProcessPoolExecutor(os.cpu_count()) as pool:
        for job, problem, meshes, pictures in pool.map(export, todo, chunksize=4):
            if problem:
                problems.append(f"{job[2]}/{job[3]}: {problem}")
                continue
            manifest["models"].setdefault(job[2], {})[job[3]] = meshes
            manifest["pictures"].update(pictures)
    if not only or "props" in only:
        try:
            manifest["props"], manifest["surfaces"] = props(f"{out}/Props")
        except subprocess.CalledProcessError as problem:
            problems.append("Props: " + problem.stderr.strip().splitlines()[-1])
    with open(f"{out}/manifest.json", "w") as file:
        json.dump(manifest, file, indent=1, sort_keys=True)
    for shelf, models in manifest["models"].items():
        meshes = [m for model in models.values() for m in model.values()]
        print(f"{shelf}: {len(models)} models, {len(meshes)} meshes, {sum(m['triangles'] for m in meshes):,} triangles")
    print(f"Props: {len(manifest['props'])} models")
    print(f"{len(manifest['pictures'])} different pictures, and {len(manifest['surfaces'])} of the map")
    if not only:
        for line in unknown:
            print("left out", line)
    for line in problems:
        print("PROBLEM", line)
    sys.exit(1 if problems else 0)


if __name__ == "__main__":
    main()
