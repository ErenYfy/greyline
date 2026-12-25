"""Everything that needs Studio's plugins folder. Runs on the computer with Studio.

    python tools/upload/ids.py plugin <pack> [--to <plugins folder>]
    python tools/upload/ids.py read <pack> [--logs <logs folder>]
    python tools/upload/ids.py packs <pack> [--most 20]
    python tools/upload/ids.py packs-read <pack>
    python tools/upload/ids.py finish
    python tools/upload/ids.py clean

`plugin` puts read_meshes.luau, with the ids of every model that isn't read yet,
into Studio's plugins folder. Start Studio with any place: the plugin does the
rest and says "GLMESH done". `read` takes the lines out of Studio's logs, adds
them to <pack>/meshes.json and removes the plugin when nothing is left.

`packs` does the same with make_packs.luau: Studio uploads one texture pack for
every look (<pack>/looks.json, from assemble.luau) that has none yet, slowly.
Open an EMPTY place for that and wait for "GLPACK done". `packs-read` writes them
to <pack>/packs.json; run assemble.luau again after it. It needs Lune.

`finish` puts finish_place.luau there: it gets Raid.rbxl and Hideout.rbxl ready
to publish as soon as they are opened. `clean` takes all plugins out again.

Standard library only.
"""

import argparse
import glob
import json
import os
import shutil
import subprocess
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
STUDIO = os.path.join(os.environ.get("LOCALAPPDATA", ""), "Roblox")
NAME = "GameMeshes.lua"
FINISH = "GameFinish.lua"
PACKS = "GamePacks.lua"


def uploaded(pack):
    """{key: asset id} of everything that is up in its present version."""
    with open(f"{pack}/plan.json", encoding="utf-8") as file:
        files = {(f["key"], f["sha"]) for f in json.load(file)["files"]}
    assets = {}
    if os.path.exists(f"{pack}/journal.jsonl"):
        with open(f"{pack}/journal.jsonl", encoding="utf-8") as lines:
            for line in lines:
                try:
                    row = json.loads(line)
                except ValueError:
                    continue
                if "asset" in row and (row["key"], row["sha"]) in files:
                    assets[row["key"]] = row["asset"]
    return assets


def known(pack, name="meshes.json"):
    path = f"{pack}/{name}"
    if not os.path.exists(path):
        return {}
    with open(path, encoding="utf-8") as file:
        return json.load(file)


def missing(pack):
    have = known(pack)
    return {
        key: asset
        for key, asset in uploaded(pack).items()
        if key.startswith("model/") and have.get(key, {}).get("asset") != asset
    }


def plugin(pack, folder):
    todo = missing(pack)
    with open(f"{HERE}/read_meshes.luau", encoding="utf-8") as file:
        source = file.read()
    rows = "".join(f'\n\t["{key}"] = {asset},' for key, asset in sorted(todo.items()))
    assert "{} --[[MODELS]]" in source
    os.makedirs(folder, exist_ok=True)
    with open(f"{folder}/{NAME}", "w", encoding="utf-8") as file:
        file.write(source.replace("{} --[[MODELS]]", f"{{{rows}\n}}"))
    print(f"{len(todo)} models to read. The plugin is in {folder}.")


def read(pack, logs, folder):
    have, up, problems, pieces = known(pack), uploaded(pack), {}, {}
    for path in sorted(glob.glob(f"{logs}/*.log"), key=os.path.getmtime):
        with open(path, encoding="utf-8", errors="replace") as lines:
            for line in lines:
                if "GLMESH {" not in line:
                    continue
                try:
                    row = json.loads(line[line.index("GLMESH {") + 7 :])
                except ValueError:
                    continue
                key = row["key"]
                if up.get(key) != row["asset"]:
                    continue  # from an older upload
                if row.get("meshes"):
                    # Studio cuts long lines off, so a big model comes in pieces.
                    got = pieces.setdefault((path, key), {})
                    got[row.get("piece", 1)] = row["meshes"]
                    if len(got) < row.get("of", 1):
                        problems[key] = "not all of its meshes are in the logs"
                        continue
                    meshes = [mesh for _, piece in sorted(got.items()) for mesh in piece]
                    have[key] = {"asset": row["asset"], "meshes": meshes}
                    problems.pop(key, None)
                else:
                    problems[key] = row.get("problem", "no meshes in it")
    with open(f"{pack}/meshes.json", "w", encoding="utf-8") as file:
        json.dump(have, file, indent=1, sort_keys=True)
    left = missing(pack)
    for key in sorted(left)[:40]:
        print(f"{key}: {problems.get(key, 'not in the logs')}")
    print(f"{len(have)} models read, {len(left)} left.")
    if not left and os.path.exists(f"{folder}/{NAME}"):
        os.remove(f"{folder}/{NAME}")
        print("The plugin is removed.")
    return not left


def bare(pack):
    """The looks that have no texture pack yet."""
    with open(f"{pack}/looks.json", encoding="utf-8") as file:
        looks = json.load(file)
    have = known(pack, "packs.json")
    return {key: look for key, look in looks.items() if key not in have}


def make_packs(pack, folder, most=None):
    todo = dict(sorted(bare(pack).items())[:most])
    with open(f"{HERE}/make_packs.luau", encoding="utf-8") as file:
        source = file.read()
    rows = []
    for key, look in todo.items():
        maps = ", ".join(f'{name} = "{uri}"' for name, uri in sorted(look["maps"].items()))
        clear = "true" if look.get("clear") else "false"
        rows.append(f'\n\t["{key}"] = {{ class = "{look["class"]}", clear = {clear}, maps = {{ {maps} }} }},')
    assert "{} --[[LOOKS]]" in source
    os.makedirs(folder, exist_ok=True)
    with open(f"{folder}/{PACKS}", "w", encoding="utf-8") as file:
        file.write(source.replace("{} --[[LOOKS]]", f"{{{''.join(rows)}\n}}"))
    print(f"{len(todo)} looks to bundle. The plugin is in {folder}. Open an empty place.")


def read_packs(pack, logs, folder):
    pieces, texts = {}, []
    for path in sorted(glob.glob(f"{logs}/*.log"), key=os.path.getmtime):
        with open(path, encoding="utf-8", errors="replace") as lines:
            for line in lines:
                if "GLPACK {" not in line:
                    continue
                try:
                    row = json.loads(line[line.index("GLPACK {") + 7 :])
                except ValueError:
                    continue
                got = pieces.setdefault((path, row["go"]), {})
                got[row["piece"]] = row["data"]
                if len(got) == row["of"]:
                    texts.append("".join(data for _, data in sorted(got.items())))
    with tempfile.TemporaryDirectory() as place:
        with open(f"{place}/texts.json", "w", encoding="utf-8") as file:
            json.dump(texts, file)
        done = subprocess.run(
            ["lune", "run", f"{HERE}/read_packs.luau", f"{place}/texts.json"], capture_output=True, check=True, text=True
        )
    # Looks from an older upload stay in the file and do no harm.
    have = known(pack, "packs.json") | dict(json.loads(done.stdout) or {})
    with open(f"{pack}/packs.json", "w", encoding="utf-8") as file:
        json.dump(have, file, indent=1, sort_keys=True)
    left = bare(pack)
    print(f"{len(have)} texture packs, {len(left)} looks without one.")
    if os.path.exists(f"{folder}/{PACKS}"):
        os.remove(f"{folder}/{PACKS}")
        print("The plugin is removed.")
    return not left


def main():
    args = argparse.ArgumentParser()
    args.add_argument("what", choices=("plugin", "read", "packs", "packs-read", "finish", "clean"))
    args.add_argument("pack", nargs="?")
    args.add_argument("--to", default=f"{STUDIO}/Plugins")
    args.add_argument("--logs", default=f"{STUDIO}/logs")
    args.add_argument("--most", type=int, help="packs: at most this many looks, to try it")
    args = args.parse_args()
    if args.what == "finish":
        os.makedirs(args.to, exist_ok=True)
        shutil.copyfile(f"{HERE}/finish_place.luau", f"{args.to}/{FINISH}")
        print(f"The plugin is in {args.to}.")
    elif args.what == "clean":
        for name in (NAME, FINISH, PACKS):
            if os.path.exists(f"{args.to}/{name}"):
                os.remove(f"{args.to}/{name}")
        print("All plugins are removed.")
    elif not args.pack:
        raise SystemExit("Which pack?")
    elif args.what == "plugin":
        plugin(args.pack, args.to)
    elif args.what == "packs":
        make_packs(args.pack, args.to, args.most)
    elif args.what == "packs-read":
        raise SystemExit(0 if read_packs(args.pack, args.logs, args.to) else 2)
    else:
        raise SystemExit(0 if read(args.pack, args.logs, args.to) else 2)


if __name__ == "__main__":
    main()
