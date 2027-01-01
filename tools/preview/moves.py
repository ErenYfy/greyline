"""Films a gun's moves with the real model, without Studio.

    python tools/preview/moves.py <claude-items> <out folder> <gun or item id>:<act,act,...> ...
        [--fps 30] [--size 960x540] [--every n]
        [--sounds <guns/parts>] [--uniform <item id>] [--sleeves <sleeves pack>] [--behind <picture>]
        [--art <part id>=<its folder>,...]

A gun can get parts: `bg50_colossus:aim:optic=optic_8x_long`. Name their folders with --art
(or a JSON file with them). `:typical3` is a build a player might make, another one for each number.

Runs moves.luau for the frames, or uses.luau for anything but a gun (lune must be on the PATH) and draws them with
three.js in Chromium (set THREE to a folder with three installed). Writes
<gun id>.mp4, with the sounds when their folder is given, or with --every a sheet <gun id>.jpg with every n-th frame.
Needs the bpy package, playwright for node, and ffmpeg.
"""

import base64
import glob
import json
import os
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "../upload"))
import export  # noqa: E402

PICTURE = 1024  # pixels, enough for a video
KEYS = ("BaseColor", "Normal", "Roughness", "Metalness")


def packed(array):
    return base64.b64encode(np.asarray(array, "<f4").tobytes()).decode()


def model(folder, name, out, boxed=False):
    """The meshes and pictures of one gun or round, small enough for a browser."""
    path = f"{folder}/{name}"
    looks = json.load(open(f"{path}/pbr.json"))
    pictures, meshes = {}, []

    def picture(file):
        if file not in pictures:
            to = f"{name}_{len(pictures)}.png"
            with Image.open(f"{path}/{file}") as image:
                image = image.convert("RGB")
                image.thumbnail((PICTURE, PICTURE))
                image.save(f"{out}/{to}")
            pictures[file] = to
        return pictures[file]

    if "meshes" in json.load(open(f"{path}/rig.json")):
        pieces = export.gear.read(folder, name)[0]
    else:
        pieces = export.gun_pieces(folder, name)
    for piece, mesh in pieces.items():
        if boxed:
            # A box of one stud: a size is a scale.
            low, high = mesh["tri"].min((0, 1)), mesh["tri"].max((0, 1))
            mesh["tri"] = (mesh["tri"] - (low + high) / 2) / (high - low)
            mesh["normal"] = mesh["normal"] * (high - low)
        look = looks.get(piece) or looks.get(export.OWNER.get(piece, "")) or next(iter(looks.values()))
        meshes.append(
            {
                "name": piece,
                "points": packed(mesh["tri"].reshape(-1)),
                "normals": packed(mesh["normal"].reshape(-1)),
                "uv": packed(mesh["uv"].reshape(-1)),
                "look": {key: picture(look[key]) for key in KEYS if key in look},
            }
        )
    return meshes


def sleeves(pack, uniform, out):
    """The arms from a sleeves pack (sleeves.json and Roblox meshes), boxed as the scene wants them."""
    meshes = []
    for piece in json.load(open(f"{pack}/sleeves.json"))[uniform]:
        raw = open(f"{pack}/content/{piece['mesh']}.mesh", "rb").read()
        at = raw.index(b"\n") + 1
        header, stride = int.from_bytes(raw[at : at + 2], "little"), raw[at + 2]
        count, faces = np.frombuffer(raw, "<u4", 2, at + 4)
        at += header
        points = np.frombuffer(raw, np.uint8, count * stride, at).reshape(count, stride)
        points = points[:, :32].copy().view("<f4")
        order = np.frombuffer(raw, "<u4", faces * 3, at + count * stride)
        tri = points[order]
        low, high = tri[:, :3].min(0), tri[:, :3].max(0)
        with Image.open(f"{pack}/content/{piece['picture']}") as image:
            image.convert("RGB").save(f"{out}/{piece['picture']}.png")
        meshes.append(
            {
                "name": piece["name"],
                "points": packed(((tri[:, :3] - (low + high) / 2) / (high - low)).reshape(-1)),
                "normals": packed((tri[:, 3:6] * (high - low)).reshape(-1)),
                "uv": packed((tri[:, 6:8] * (1, -1) + (0, 1)).reshape(-1)),
                "look": {"BaseColor": f"{piece['picture']}.png"},
            }
        )
    return meshes


def film(job):
    folder, out, id, acts, fps, size, every, sounds, uniform, behind, pack, art = job
    acts, _, on = acts.partition(":")
    here = f"{out}/{id}"
    os.makedirs(here, exist_ok=True)
    name = f"{id}_v2" if os.path.isdir(f"{folder}/{id}_v2") else id
    frames = f"{here}/frames.json"
    if "meshes" in json.load(open(f"{folder}/{name}/rig.json")) or id.startswith("melee_"):
        # Not a gun: something for the bare hands.
        command = [os.path.join(HERE, "uses.luau"), id, f"{folder}/{name}/rig.json"]
    else:
        command = [os.path.join(HERE, "moves.luau"), id]
    subprocess.run(["lune", "run", *command, frames, acts, str(fps), uniform, on], check=True)
    data = json.load(open(frames))
    if not os.path.exists(f"{here}/model.json"):
        rounds = {"357": "ammo_357_fmj", "12": "ammo_12_buck", "762x54": "ammo_762x54_fmj"}
        clips = {"r357_lantern": "loader_r357", "vm91_ploughman": "clip_mosin"}
        round, clip = rounds.get(data.get("caliber")), clips.get(id)
        everything = {
            "gun": model(folder, name, here),
            "round": model(folder, round, here) if round else [],
            "clip": model(folder, clip, here) if clip else [],
        }
        # What comes out of a bag or a box.
        others = sorted({f["given"]["id"] for f in data["frames"] if f.get("given")})
        everything["given"] = {other: model(folder, other, here) for other in others}
        everything["fitted"] = {
            part["id"]: model(folder, art.get(part["id"], part["id"]), here) for part in data.get("fitted", [])
        }
        if pack:
            everything["sleeves"] = sleeves(pack, uniform, here)
        elif uniform:
            arms = model(folder, uniform, here, True)
            everything["sleeves"] = [mesh for mesh in arms if any(limb in mesh["name"] for limb in ("Arm", "Hand", "LeftLowerLeg", "LeftFoot"))]
        json.dump(everything, open(f"{here}/model.json", "w"))
    if behind:
        with Image.open(behind) as image:
            image.convert("RGB").save(f"{here}/behind.png")
    subprocess.run(
        ["node", os.path.join(HERE, "moves.js"), here, size, str(every)], check=True, cwd=HERE
    )
    if every:
        return
    command = ["ffmpeg", "-y", "-loglevel", "error", "-framerate", str(fps), "-i", f"{here}/%05d.jpg"]
    if sounds:
        command += track(data, sounds)
    command += ["-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "20", f"{out}/{id}.mp4"]
    subprocess.run(command, check=True)


def track(data, folder):
    """What ffmpeg needs to put every sound where it starts."""
    files, mixed, length = [], [], len(data["frames"]) / data["fps"]
    for i, sound in enumerate(data["sounds"]):
        found = sorted(glob.glob(f"{folder}/{sound['file']}.wav") + glob.glob(f"{folder}/{sound['file']}_*.wav"))
        if found:
            files += ["-i", found[i % len(found)]]
            wait = round(sound["at"] * 1000)
            how = f"volume={sound.get('volume', 1)},asetrate={round(44100 * sound.get('pitch', 1))}"
            mixed.append(f"[{len(mixed) + 1}:a]aresample=44100,{how},aresample=44100,adelay={wait}:all=1[s{len(mixed)}]")
        else:
            print(f"no sound {sound['file']}")
    if not mixed:
        return []
    names = "".join(f"[s{i}]" for i in range(len(mixed)))
    mix = f"{names}amix=inputs={len(mixed)}:normalize=0,alimiter=limit=0.9,apad=whole_dur={length}[mix]"
    chain = ";".join([*mixed, mix])
    return [*files, "-filter_complex", chain, "-map", "0:v", "-map", "[mix]", "-t", str(length), "-ac", "2"]


def main():
    args = sys.argv[1:]
    options = {"--fps": "30", "--size": "960x540", "--every": "0", "--sounds": "", "--uniform": "", "--behind": "", "--sleeves": "", "--art": ""}
    for key in options:
        if key in args:
            at = args.index(key)
            options[key] = args[at + 1]
            del args[at : at + 2]
    folder, out = args[:2]
    jobs = [
        (folder, os.path.abspath(out), *job.split(":", 1), int(options["--fps"]), options["--size"], int(options["--every"]), options["--sounds"], options["--uniform"], options["--behind"], options["--sleeves"], json.load(open(options["--art"])) if options["--art"].endswith(".json") else dict(pair.split("=") for pair in options["--art"].split(",") if pair))
        for job in args[2:]
    ]
    with ThreadPoolExecutor(2) as pool:
        list(pool.map(film, jobs))


if __name__ == "__main__":
    main()
