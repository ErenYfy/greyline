"""Films soldiers the way others see them, with the real guns and gear, without Studio.

    python tools/preview/soldiers.py <claude-items> <out folder> <name>
        <gun id>:<worn item+worn item>:<act,act,...>[:<view in degrees>] ...
        [--fps 30] [--size 960x540] [--every n] [--art <json: part id to its folder>]
        [--views <degrees>,<studs>,<field of view>/...]

One soldier for every line, side by side. Runs soldiers.luau for the frames (it
lists the acts; lune must be on the PATH) and draws them like moves.py does.
Writes <name>.mp4, or with --every a sheet <name>.jpg with every n-th frame.
"""

import json
import os
import subprocess
import sys

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, "../wear")]
import gear  # noqa: E402
import moves  # noqa: E402


def newest(folder, id):
    return f"{id}_v2" if os.path.isdir(f"{folder}/{id}_v2") else id


def worn(folder, item, out):
    """The pieces a worn item is cut into for the soldier."""
    pieces, _ = gear.pieces(folder, item)
    looks = json.load(open(f"{folder}/{item}/pbr.json"))
    pictures, meshes = {}, []

    def picture(file):
        if file not in pictures:
            pictures[file] = f"{item}_{len(pictures)}.png"
            with Image.open(f"{folder}/{item}/{file}") as image:
                image = image.convert("RGB")
                image.thumbnail((512, 512))
                image.save(f"{out}/{pictures[file]}")
        return pictures[file]

    for name, piece in pieces.items():
        look = looks[piece.get("source", name)]
        meshes.append(
            {
                "name": name,
                "points": moves.packed(piece["tri"].reshape(-1)),
                "normals": moves.packed(piece["normal"].reshape(-1)),
                "uv": moves.packed(piece["uv"].reshape(-1)),
                "look": {key: picture(look[key]) for key in moves.KEYS if key in look},
            }
        )
    return meshes


def main():
    args = sys.argv[1:]
    options = {"--fps": "30", "--size": "960x540", "--every": "0", "--art": "", "--views": ""}
    for key in options:
        if key in args:
            at = args.index(key)
            options[key] = args[at + 1]
            del args[at : at + 2]
    folder, out, name, *lines = args
    here = os.path.abspath(f"{out}/{name}")
    os.makedirs(here, exist_ok=True)
    frames = f"{here}/frames.json"
    jobs = [line.split(":") for line in lines]
    script = os.path.join(HERE, "soldiers.luau")
    subprocess.run(["lune", "run", script, frames, options["--fps"], *(":".join(job[:3]) for job in jobs)], check=True)
    data = json.load(open(frames))
    for film, job in zip(data["films"], jobs):
        if len(job) > 3:
            film["view"] = float(job[3])
    json.dump(data, open(frames, "w"))

    art = json.load(open(options["--art"])) if options["--art"] else {}
    data["views"] = [[float(n) for n in view.split(",")] for view in options["--views"].split("/") if view]
    json.dump(data, open(frames, "w"))
    models = {"guns": {}, "items": {}, "worn": {}}
    for film in data["films"]:
        gun = film.get("gun")
        if gun and gun not in models["guns"]:
            models["guns"][gun] = moves.model(folder, newest(folder, gun), here)
        for part in film["fitted"]:
            if part["id"] not in models["items"]:
                models["items"][part["id"]] = moves.model(folder, art.get(part["id"], part["id"]), here)
        for spare in film["hung"]:
            if spare["gun"] not in models["guns"]:
                models["guns"][spare["gun"]] = moves.model(folder, newest(folder, spare["gun"]), here)
        for placed in film["worn"]:
            if placed["item"] not in models["worn"]:
                models["worn"][placed["item"]] = worn(folder, placed["item"], here)
        for frame in film["frames"]:
            item = frame.get("item")
            if item and item["id"] not in models["items"]:
                models["items"][item["id"]] = moves.model(folder, newest(folder, item["id"]), here)
    json.dump(models, open(f"{here}/model.json", "w"))

    every = options["--every"]
    command = ["node", os.path.join(HERE, "moves.js"), here, options["--size"], every, "soldiers_scene.js"]
    subprocess.run(command, check=True, cwd=HERE)
    pictures = sorted(f for f in os.listdir(here) if f.endswith(".jpg"))
    if every != "0":
        shown = [Image.open(f"{here}/{file}") for file in pictures]
        wide, high = shown[0].size
        across = max(1, 1920 // wide)
        sheet = Image.new("RGB", (wide * across, high * -(-len(shown) // across)))
        for i, image in enumerate(shown):
            sheet.paste(image, (i % across * wide, i // across * high))
        sheet.save(f"{out}/{name}.jpg", quality=88)
        return
    subprocess.run(
        ["ffmpeg", "-y", "-loglevel", "error", "-framerate", options["--fps"], "-i", f"{here}/%05d.jpg",
         "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "20", f"{out}/{name}.mp4"],
        check=True,
    )


if __name__ == "__main__":
    main()
