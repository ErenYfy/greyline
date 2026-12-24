"""Runs a place in Studio without anybody at the keyboard and reads what went wrong.

    python tools/studio/play.py raid|hideout|look <out> [--players 2] [--seconds 120] [--assets <folder>]
    python tools/studio/play.py raid <out> --only-build

Builds the place from a copy of the game with a player in it that plays by itself
(client.luau, server.luau), opens it in Studio, presses Play through a temporary
plugin (run.luau) and collects Studio's log. Nothing is uploaded or published,
nothing in this repository changes, and only the Studio it started is closed.
--assets takes the stand-ins of blank.luau instead of the models in assets.

Needs Rojo, and Windows with Studio signed in. Standard library only.
"""

import argparse
import collections
import glob
import json
import os
import re
import shutil
import subprocess
import time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "../..")
ROBLOX = os.path.join(os.environ.get("LOCALAPPDATA", ""), "Roblox")
PLUGIN = "GameWatch.lua"
PLAYING = 700_000  # KB that Roblox takes only in a game
LEAST = 1500  # MB that stay free; several players start several Studios
# The copy gets a way in where players use keys and the mouse.
KEYS = """_G.WatchKeys = {
	press = function(action: any)
		if menu and action ~= menu then
			return
		end
		held[action] = true
		for _, callback in pressed[action] or {} do
			callback()
		end
	end,
	hold = function(action: any, on: boolean)
		held[action] = on or nil
	end,
}

return Input
"""
# What tryFire looks at, so the test can say why no shot comes.
GUN = """_G.WatchGun = function(): string
	local h = held
	if h == nil then
		return "no gun in the hands"
	end
	local who = {}
	for name in stowing do
		table.insert(who, name)
	end
	return `{h.gun.id} {GunState.fireMode(h.gun, h.state)}, {h.state.mag} left, `
		.. `blocked {GunState.blocked(h.gun, h.state, os.clock())}, whole {h.whole}, `
		.. `stowed {math.round(stowed * 100) / 100} by {table.concat(who, "+")}, wall {math.round(wall * 100) / 100}, `
		.. `checking {math.round(checking * 100) / 100}, sprint {math.round(sprint * 100) / 100}, shots {shots}`
end

return GunController
"""
# Every enemy's way, so the test can see who stands still, and paths refused
# because they go over a railing.
WALK = """local walkers = setmetatable({}, { __mode = "k" })
local make, falls = Walker.new, Walker.falls
local counts = { falls = 0 }
Walker.new = function(humanoid: Humanoid, root: BasePart): Walker
	local w = make(humanoid, root)
	walkers[w :: any] = true
	return w
end
Walker.falls = function(points: { PathWaypoint }): boolean
	local yes = falls(points)
	counts.falls += if yes then 1 else 0
	return yes
end
_G.WatchWalkers, _G.WatchPaths = walkers, counts

return Walker
"""
LOBBY = """	_G.WatchLobby = {
		go = go,
		sheet = function()
			return sheet
		end,
		click = function(action: any)
			if page == nil or action.name == "go" then
				go(action.arg)
			elseif PAGES[page].click(action) == false then
				leave()
			end
		end,
	}
end

return LobbyScreen
"""


def replace(path, old, new):
    with open(path, encoding="utf-8") as file:
        text = file.read()
    assert text.endswith(old), f"{path} ends differently now"
    with open(path, "w", encoding="utf-8", newline="\n") as file:
        file.write(text[: -len(old)] + new)


def merge(into, more):
    for name, value in more.items():
        if isinstance(value, dict) and isinstance(into.get(name), dict):
            merge(into[name], value)
        else:
            into[name] = value
    return into


def tree_of(folder, name):
    """The tree of a project, with that of the project it starts from inside it."""
    with open(f"{folder}/{name}", encoding="utf-8") as file:
        tree = json.load(file)["tree"]
    if str(tree.get("$path")).endswith(".project.json"):
        return merge(tree_of(folder, tree.pop("$path")), tree)
    return tree


def build(place, out, players, seconds, assets):
    copy = os.path.abspath(f"{out}/{place}")
    shutil.rmtree(copy, ignore_errors=True)
    for name in ("src", "vendor", "assets", "surfaces"):
        if os.path.isdir(f"{ROOT}/{name}"):
            shutil.copytree(f"{ROOT}/{name}", f"{copy}/{name}")
    if assets:
        shutil.rmtree(f"{copy}/assets", ignore_errors=True)
        shutil.copytree(assets, f"{copy}/assets")
    for path in glob.glob(f"{ROOT}/*.project.json"):
        shutil.copy(path, copy)
    os.makedirs(f"{copy}/watch")
    shutil.copy(f"{HERE}/server.luau", f"{copy}/watch/server.server.luau")
    shutil.copy(f"{HERE}/client.luau", f"{copy}/watch/client.client.luau")
    replace(f"{copy}/src/client/Input.luau", "return Input\n", KEYS)
    replace(f"{copy}/src/client/GunController.luau", "return GunController\n", GUN)
    replace(f"{copy}/src/server/Ai/Walker.luau", "return Walker\n", WALK)
    replace(f"{copy}/src/client/LobbyScreen.luau", "end\n\nreturn LobbyScreen\n", LOBBY)
    # Into the game's own tree: next to a "$path" to its project Rojo would make a
    # second StarterPlayer and Workspace, without the settings of the first.
    test = {
        "Workspace": {
            "$attributes": {"WatchPlayers": players, "WatchSeconds": seconds, "WatchRaid": place != "hideout"}
        },
        "ServerScriptService": {"Watch": {"$path": "watch/server.server.luau"}},
        "StarterPlayer": {"StarterPlayerScripts": {"Watch": {"$path": "watch/client.client.luau"}}},
    }
    project = {"name": f"Watch-{place}", "tree": merge(tree_of(copy, f"{place}.project.json"), test)}
    with open(f"{copy}/watch.project.json", "w", encoding="utf-8") as file:
        json.dump(project, file)
    built = f"{os.path.abspath(out)}/Watch-{place}.rbxl"
    subprocess.run(["rojo", "build", f"{copy}/watch.project.json", "-o", built], check=True)
    return built


def studio():
    found = glob.glob(f"{ROBLOX}/Versions/*/RobloxStudioBeta.exe")
    assert found, "no Studio in " + ROBLOX
    return max(found, key=os.path.getmtime)


def free_memory():
    from quiet import free_memory as free  # Windows only

    return free()


LOG = "==== "  # before the name of each log


def logs(since):
    """What every log written since then says, without the time in front."""
    lines = []
    for path in glob.glob(f"{ROBLOX}/logs/*.log"):
        if os.path.getmtime(path) >= since and "Studio" in os.path.basename(path):
            with open(path, encoding="utf-8", errors="replace") as file:
                lines += [f"{LOG}{os.path.basename(path)}", *file.read().splitlines()]
    return lines


def crowded():
    """Why this must not go on: somebody plays here, or the memory runs out."""
    # Roblox stays in the tray with little memory after a game is closed.
    asked = ["tasklist", "/FO", "CSV", "/NH", "/FI", "IMAGENAME eq RobloxPlayerBeta.exe"]
    for line in subprocess.run(asked, capture_output=True, text=True, check=False).stdout.splitlines():
        size = re.sub(r"\D", "", line.split('","')[-1]) if line.startswith('"') else ""
        if size and int(size) > PLAYING:
            return "somebody plays Roblox on this computer"
    if free_memory() < LEAST:
        return "too little memory left"
    return None


def play(built, seconds, several):
    from quiet import Quiet  # Windows only

    if several and crowded():
        print(f"Not started: {crowded()}")
        return []
    since, plugins = time.time(), f"{ROBLOX}/Plugins"
    os.makedirs(plugins, exist_ok=True)
    shutil.copy(f"{HERE}/run.luau", f"{plugins}/{PLUGIN}")
    ours = None
    try:
        ours = Quiet([studio(), built])
        print(f"Studio is process {ours.pid}", flush=True)
        last = time.time() + seconds + 240
        while time.time() < last and ours.running():
            time.sleep(5)
            if any("GLWATCH over" in line for line in logs(since)):
                break
            why = crowded() if several else None
            if why:
                print(f"Stopped early: {why}")
                break
        else:
            print(f"Studio never said it was over. Running: {ours.running()}, windows: {ours.windows()}")
        time.sleep(3)
    finally:
        if ours:
            ours.close()
        os.remove(f"{plugins}/{PLUGIN}")
    return logs(since)


def tell(lines):
    """Prints what scripts said and what the engine calls an error, each once.

    With several players the server and each client have a log of their own."""
    starts = [i for i, line in enumerate(lines) if line.startswith(LOG)]
    if len(starts) > 1:
        for start, end in zip(starts, [*starts[1:], len(lines)]):
            print(lines[start])
            tell(lines[start + 1 : end])
        return
    said, kind, bare = [], None, 0
    for line in lines:
        if re.match(r"(\d{4}-\d\d-\d\dT|\[FLog::)", line):
            found = re.search(r"\[FLog::(Creator\w+|Error)\] ?(.*)", line)
            kind = found and found.group(1).removeprefix("Creator")
            if found and "[Wear]" in line and line.endswith("has no texture"):
                bare, kind = bare + 1, None
            elif found and "Redundant Flag ID" not in line:
                said.append(f"{kind}: {found.group(2)}")
        elif kind and line.strip() and said:
            said[-1] += "\n        " + line  # the rest of a message or a stack
    for text, times in collections.Counter(said).items():
        print(f"{times:5} x {text}")
    print(f"{bare:5} x [Wear] ... has no texture")


def main():
    args = argparse.ArgumentParser()
    args.add_argument("place", choices=("raid", "hideout", "look"))
    args.add_argument("out")
    args.add_argument("--players", type=int, default=1)
    args.add_argument("--seconds", type=int, default=120)
    args.add_argument("--assets")
    args.add_argument("--only-build", action="store_true")
    args.add_argument("--read", action="store_true", help="tell again what the last log says")
    args = args.parse_args()
    if args.read:
        with open(f"{args.out}/{args.place}.log", encoding="utf-8") as file:
            tell(file.read().splitlines())
        return
    os.makedirs(args.out, exist_ok=True)
    built = build(args.place, args.out, args.players, args.seconds, args.assets)
    if args.only_build:
        return
    lines = play(built, args.seconds, args.players > 1)
    with open(f"{args.out}/{args.place}.log", "w", encoding="utf-8") as file:
        file.write("\n".join(lines))
    tell(lines)


if __name__ == "__main__":
    main()
