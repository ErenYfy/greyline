"""Films enemies in peace: at a burning drum at night, on a round for two, at a cupboard, or
the Foreman with his shift. PART=2/3 in the environment draws only the second third.
Usage: crowd.py <item models> <out folder> <fire|round|search|foreman> <seconds> [seed] [every] [WxH]
Needs lune, node with playwright, and three.js in $THREE."""
import json, os, subprocess, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, "../wear")]
import moves, soldiers

SHOTS = dict(
    fire=[dict(**{"from": 0}, at=[46, 5, -34], look=[4, 3, 3], to=[38, 5, -28], then=[0, 3, 1], time=8, fov=26),
          dict(**{"from": 8}, at=[-12.5, 5.4, -4.5], look=[.8, 3.1, .3], to=[-13, 5.2, .5], then=[.8, 3.1, .3], time=11, fov=36),
          dict(**{"from": 18}, at=[-24, 6, -22], look=[-3, 3, 1], fov=30)],
    round=[dict(**{"from": 0}, at=[-6, 5, -30], look=[31, 3, -2], then=[1, 3, -2], time=4.6, fov=30),
           dict(**{"from": 4.6}, at=[-34, 4.4, -9], look=[0, 3.2, -3.4], fov=28)],
    foreman=[dict(**{"from": 0}, at=[-6.6, 5, .1], look=[1.2, 3.9, 1.7], to=[-5, 4.7, .2], then=[.6, 4, 1.5], time=7.5, fov=46),
             dict(**{"from": 7.6}, follow=3, at=[-9, .5, -11], to=[-7, .2, -9], time=6.6, fov=34),
             dict(**{"from": 14.2}, at=[4, 6, -27], look=[7, 3.6, 0], to=[7, 5.2, -29], then=[19, 3.6, -3], time=4, fov=44),
             dict(**{"from": 24.1}, at=[14, 4.4, -97], look=[16.5, 4.4, 0], to=[14.6, 4.2, -98], then=[16, 3.9, -80], time=4.7, fov=30)],
    search=[dict(**{"from": 0}, at=[-8, 6.4, -10.5], look=[1.2, 2.7, -2.6], to=[-7.4, 5.6, -8.6], time=11, fov=46)],
)

def main():
    items, out, scene, seconds = sys.argv[1:5]
    seed, every, size = (sys.argv[5:] + ["1", "0", "1280x720"][len(sys.argv) - 5:])[:3]
    os.makedirs(out, exist_ok=True)
    subprocess.run(["lune", "run", os.path.join(HERE, "crowd.luau"), out + "/frames.json", scene, seconds, seed], check=True)
    data = json.load(open(out + "/frames.json"))
    data["shots"] = SHOTS[scene]
    worn = {i: soldiers.worn(items, i, out) for i in {w for p in data["people"] for w in p["wears"]}}
    for p in data["people"]:
        p["worn"] = list(p["worn"]) if isinstance(p["worn"], list) else list(p["worn"].values())
        for h in (w for w in p["wears"] if w.startswith("head_")):
            p["worn"].append(dict(item=h, name=worn[h][0]["name"], body="Head", cframe=[0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1], size=[1.2] * 3))
    guns = {g: moves.model(items, soldiers.newest(items, g), out) for g in {p["gun"] for p in data["people"]}}
    json.dump(data, open(out + "/frames.json", "w"))
    items_ = dict(hammer=moves.model(items, "melee_ram30", out)) if scene == "foreman" else {}
    json.dump(dict(guns=guns, worn=worn, items=items_), open(out + "/model.json", "w"))
    subprocess.run(["node", HERE + "/moves.js", out, size, every, "crowd_scene.js"], check=True, cwd=HERE)

main()
