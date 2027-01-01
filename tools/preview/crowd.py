"""Films enemies in peace: at a burning drum at night, on a round for two, at a cupboard, or
the Foreman with his shift. PART=2/3 in the environment draws only the second third.
Usage: crowd.py <item models> <out folder> <a name in SHOTS> <seconds> [seed] [every] [WxH]
Needs lune, node with playwright, and three.js in $THREE."""
import json, os, subprocess, sys
import numpy as np
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, "../wear")]
import moves, soldiers

SHOTS = dict(
    fire=[dict(**{"from": 0}, at=[46, 5, -34], look=[4, 3, 3], to=[38, 5, -28], then=[0, 3, 1], time=8, fov=26),
          dict(**{"from": 8}, at=[-12.5, 5.4, -4.5], look=[.8, 3.1, .3], to=[-13, 5.2, .5], then=[.8, 3.1, .3], time=11, fov=36),
          dict(**{"from": 18}, at=[-24, 6, -22], look=[-3, 3, 1], fov=30)],
    night=[dict(**{"from": 0}, at=[-4.2, 3.9, -5.6], look=[1.6, 2.2, -.4], to=[-5, 4.6, -4.4], then=[1.4, 2, 0], time=5, fov=44),
           dict(**{"from": 5}, at=[-6, 7.5, -6], look=[.9, 1.6, .3], to=[-7, 7.6, -4.6], then=[.9, 1.6, .5], time=3, fov=36),
           dict(**{"from": 8}, at=[-11, 4.4, 7.5], look=[-5, 3.2, 16], to=[-10.4, 4.2, 7], then=[-5, 3.2, 16], time=4, fov=50),
           dict(**{"from": 12}, at=[-11.5, 3.9, 19.5], look=[-3, 3.6, 12], to=[-12, 3.9, 18.8], then=[-3, 3.6, 12], time=5, fov=44),
           dict(**{"from": 17}, at=[16.8, 4.8, -15.6], look=[10.4, 3.6, -7.8], to=[16.2, 4.6, -16.4], then=[10.6, 3.6, -8.2], time=4.4, fov=46),
           dict(**{"from": 21.4}, at=[5.4, 4.5, -2.6], look=[11.1, 3.7, -8.8], to=[5, 4.5, -3.2], then=[10.4, 3.7, -9.2], time=3.1, fov=46),
           dict(**{"from": 24.5}, at=[-6.5, 5.2, -11], look=[.6, 2.4, 1], to=[-7, 5, -10], then=[.6, 2.8, 0], time=4, fov=42),
           dict(**{"from": 28.5}, at=[9, 6.5, 14], look=[-6, 2.6, -14], to=[8, 6, 13], then=[-6, 2.8, -14], time=5, fov=50)],
    round=[dict(**{"from": 0}, at=[-6, 5, -30], look=[31, 3, -2], then=[1, 3, -2], time=4.6, fov=30),
           dict(**{"from": 4.6}, at=[-34, 4.4, -9], look=[0, 3.2, -3.4], fov=28)],
    foreman=[dict(**{"from": 0}, at=[-6.6, 5, .1], look=[1.2, 3.9, 1.7], to=[-5, 4.7, .2], then=[.6, 4, 1.5], time=7.5, fov=46),
             dict(**{"from": 7.6}, follow=3, at=[-9, .5, -11], to=[-7, .2, -9], time=6.6, fov=34),
             dict(**{"from": 14.2}, at=[4, 6, -27], look=[7, 3.6, 0], to=[7, 5.2, -29], then=[19, 3.6, -3], time=4, fov=44),
             dict(**{"from": 24.1}, at=[14, 4.4, -97], look=[16.5, 4.4, 0], to=[14.6, 4.2, -98], then=[16, 3.9, -80], time=4.7, fov=30)],
    search=[dict(**{"from": 0}, at=[-8, 6.4, -10.5], look=[1.2, 2.7, -2.6], to=[-7.4, 5.6, -8.6], time=11, fov=46)],
)

SHOTS["clash"] = [
    dict(**{"from": 0}, at=[-66, 5.2, -16], look=[-86, 3.2, 7], to=[-65, 5, -14], then=[-76, 3.2, 6], time=5, fov=34),
    dict(**{"from": 5}, at=[-24, 5.4, -16], look=[-44, 3, 6], to=[-20, 5, -15], then=[-32, 3, 4], time=4, fov=42),
    dict(**{"from": 9}, at=[2, 4.6, -18], look=[-9, 2.6, 0], to=[0, 4.4, -17], then=[-11, 1.8, -1], time=3.5, fov=42),
    dict(**{"from": 12.5}, at=[36, 5.6, -10], look=[22, 2.8, 8], to=[34, 5.2, -9], then=[23, 1.8, 8], time=3.5, fov=42),
    dict(**{"from": 16}, at=[97, 5, -6], look=[72, 3, 9], to=[96, 4.8, -5], then=[74, 2.4, 10], time=5, fov=42),
    dict(**{"from": 21}, at=[66, 5.6, -5], look=[79, 1.8, 11], to=[67.5, 5, -3], then=[79, 1.6, 11], time=7.5, fov=42)]

SHOTS["beds"] = [
    dict(**{"from": 0}, at=[-13.6, 6.2, 132.4], look=[-9.4, 2.9, 135], to=[-13.7, 6, 132.6], then=[-9, 1.9, 136.6], time=6, fov=60),
    dict(**{"from": 8}, at=[-4.6, 5, 123], look=[-10.2, 3.2, 128.5], to=[-5, 4.9, 122.6], time=5, fov=52),
    dict(**{"from": 13}, at=[-13.5, 7, 141.6], look=[-10, 2.6, 134.5], to=[-13.3, 6.7, 141], time=10, fov=62),
    dict(**{"from": 24.5}, at=[-13.6, 6.2, 132.4], look=[-9.2, 2.2, 136], to=[-13.7, 6, 132.6], then=[-10, 3, 134.6], time=3, fov=60)]

SHOTS["signs"] = [
    dict(**{"from": 0}, at=[-21, 5.2, -4], look=[0, 3.4, 4.2], to=[-20, 5, -3.6], then=[-3, 3.4, 5.5], time=5, fov=40),
    dict(**{"from": 5}, at=[-62, 5, -1], look=[-46, 3.4, 5], to=[-61.4, 4.9, -.6], then=[-50, 3.6, 6], time=2.6, fov=42),
    dict(**{"from": 9.5}, at=[-60, 5.2, 9], look=[-87, 3.3, 24], to=[-57, 5, 9], then=[-77, 3.3, 20], time=5, fov=32)]

SHOTS["crew"] = [
    dict(**{"from": 0}, at=[10, 4.8, -53], look=[-3, 3, -66], to=[9, 4.7, -54], time=2.8, fov=46),
    dict(**{"from": 2.8}, at=[6.2, 5.6, -74.5], look=[-1, 3.6, -48], to=[5.6, 5.5, -74], then=[1, 3.4, -40], time=2.4, fov=50),
    dict(**{"from": 5.2}, at=[21, 5.2, 0], look=[1, 3.4, -44], to=[27, 5, 1], then=[9, 3.2, -18], time=3, fov=40)]
SHOTS["around"] = [
    dict(**{"from": 0}, at=[6, 5.6, -69], look=[-6, 3, -44], to=[5, 5.4, -67.5], then=[-11, 3, -38], time=2.4, fov=48),
    dict(**{"from": 2.4}, at=[-19, 4.8, 8.6], look=[-16, 3.4, -30], to=[-20, 4.8, 8.8], then=[-26, 3.2, -2], time=2.7, fov=46),
    dict(**{"from": 5.1}, at=[-19, 4.9, -5], look=[-28.3, 3.4, 2], to=[-18.6, 4.8, -5.4], then=[-28, 3.3, 2], time=3, fov=44)]
SHOTS["wary"] = [dict(**{"from": 0}, at=[15, 5, 10], look=[4, 3.4, -58], to=[4.6, 5, -82], then=[5, 3.4, -100], time=7.8, fov=26)]

SHOTS["bomb"] = [dict(**{"from": 0}, at=[6.4, 3.9, -46.5], look=[-1, 2.7, -68], to=[6, 4.4, -45], then=[0, 2.5, -66], time=7.5, fov=50)]
SHOTS["toss"] = [
    dict(**{"from": 0}, at=[-4, 5, -49], look=[4, 3.6, -58], to=[-3.4, 4.9, -48.4], then=[4, 3.9, -57.5], time=2.6, fov=42),
    dict(**{"from": 2.6}, at=[13.6, 4.6, 9], look=[13.6, 3.6, -14], to=[13.6, 4.6, 8], then=[13.6, 1.2, -3], time=1.4, fov=44),
    dict(**{"from": 4}, at=[13.6, 4.6, 8], look=[13.6, 1.2, -3], to=[-7, 4.6, 7.4], then=[13.6, 2, 0], time=1.9, fov=58),
    dict(**{"from": 5.9}, at=[-7, 4.6, 7.4], look=[13.6, 2, 0], to=[-8, 4.5, 7.4], then=[13.6, 3, 0], time=2, fov=58)]

SHOTS["pinned"] = [
    dict(**{"from": 0}, at=[30, 5.4, -58], look=[15, 3.2, -78], to=[29, 5.2, -60], then=[17, 2.6, -74], time=6.5, fov=40),
    dict(**{"from": 6.5}, at=[2, 8, -90], look=[18, 3, -73], to=[6, 7.6, -88], then=[28, 2.6, -50], time=6.5, fov=46),
    dict(**{"from": 13}, at=[43, 6, -60], look=[29, 2.8, -46], to=[41, 5.6, -61], time=6.5, fov=40)]

# Which seconds of a long night the film shows.
CUTS = dict(around=[(10.8, 17.1), (18, 19.7)], bomb=[(.8, 7.7)], toss=[(5.6, 13.4)], crew=[(8.4, 16.5)], wary=[(1, 11)], signs=[(1.5, 6.5), (11.5, 16), (79.5, 84.5)], beds=[(0, 8), (19.5, 24.5), (81.5, 93), (189, 193)], clash=[(3, 8), (13, 20.5), (40, 43.5), (57, 62), (65.3, 72.8)], night=[(16, 24), (70.2, 74.2), (77.3, 82.3), (118.5, 126), (163.5, 172)])

def cut(data, cuts):
    """Keeps only these seconds, one after the other."""
    fps, start, times = data["fps"], 0, []
    def pick(frames):
        return [f for a, b in cuts for f in frames[int(a * fps):int(b * fps)]]
    for p in data["people"]:
        p["frames"] = pick(p["frames"])
    for k in ("doors", "swings", "bombs"):
        data[k] = pick(data[k])
    for a, b in cuts:
        times.append((a, b, start - a))
        start += b - a
    def moved(t):
        return next((t + by for a, b, by in times if a <= t < b), None)
    data["foe"] = [t for t in map(moved, data["foe"]) if t is not None]
    data["bangs"] = [[moved(t), at] for t, at in data["bangs"] if moved(t) is not None]
    data["said"] = [[moved(s[0]), *s[1:]] for s in data["said"] if moved(s[0]) is not None]
    data["shots"] = [[t, gun] for t, gun in ((moved(s[0]), s[1]) for s in data["shots"]) if t is not None]

def drop(data, out):
    """Lets everybody who died fall (falls.py), from the frame on in which he did."""
    json.dump({k: data[k] for k in ("falls", "body", "limits", "stiff", "rests", "pull", "heavy")}, open(out + "/falls.json", "w"))
    subprocess.run([sys.executable, os.path.join(HERE, "falls.py"), out + "/falls.json", out + "/fell.json", "--seconds", "3"], check=True)
    for fall, frames in zip(data["falls"], json.load(open(out + "/fell.json"))):
        root, person = fall["root"], data["people"][fall["who"]]
        at, turn = np.array(root[:3]), np.array(root[3:]).reshape(3, 3)
        def world(cf):
            return [*(at + turn @ np.array(cf[:3])).tolist(), *(turn @ np.array(cf[3:]).reshape(3, 3)).flatten().tolist()]
        for n in range(fall["from"], len(person["frames"])):
            fell, frame = frames[min(n - fall["from"], len(frames) - 1)], person["frames"][n]
            frame["body"] = {part: world(cf) for part, cf in fell["body"].items()}
            frame["gun"] = world(fell["gun"])
            g = np.array(frame["gun"][3:]).reshape(3, 3)
            frame["magazine"] = [*(np.array(frame["gun"][:3]) + g @ np.array(person["pivot"]) * 1).tolist(), *frame["gun"][3:]]

def main():
    items, out, scene, seconds = sys.argv[1:5]
    seed, every, size = (sys.argv[5:] + ["1", "0", "1280x720"][len(sys.argv) - 5:])[:3]
    os.makedirs(out, exist_ok=True)
    subprocess.run(["lune", "run", os.path.join(HERE, "crowd.luau"), out + "/frames.json", scene, seconds, seed], check=True)
    data = json.load(open(out + "/frames.json"))
    data["body"]["HumanoidRootPart"] = [2, 2, 1]
    if data.get("falls"):
        drop(data, out)
    data["body"].pop("HumanoidRootPart")
    if scene in CUTS:
        cut(data, CUTS[scene])
    data["shots"] = SHOTS[scene]
    worn = {i: soldiers.worn(items, i, out) for i in {w for p in data["people"] for w in p["wears"]}}
    for p in data["people"]:
        p["worn"] = list(p["worn"]) if isinstance(p["worn"], list) else list(p["worn"].values())
        for h in (w for w in p["wears"] if w.startswith("head_")):
            p["worn"].append(dict(item=h, name=worn[h][0]["name"], body="Head", cframe=[0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1], size=[1.2] * 3))
    guns = {g: moves.model(items, soldiers.newest(items, g), out) for g in {p["gun"] for p in data["people"]}}
    json.dump(data, open(out + "/frames.json", "w"))
    held = dict(foreman="melee_ram30", night="stew_can", bomb="grenade_frag", toss="grenade_frag").get(scene)
    items_ = dict(held=moves.model(items, held, out)) if held else {}
    json.dump(dict(guns=guns, worn=worn, items=items_), open(out + "/model.json", "w"))
    subprocess.run(["node", HERE + "/moves.js", out, size, every, "crowd_scene.js"], check=True, cwd=HERE)

main()
