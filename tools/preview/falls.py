"""Lets the bodies of falls.luau fall, with MuJoCo standing in for Roblox's physics.

    python tools/preview/falls.py <falls.json> <out.json> [--fps 30] [--seconds 2.6]

Same sizes, weights, gravity, joint limits and friction as in the game; as there,
the parts of a body don't touch each other. A joint's twist is only limited
together with its bend, so read it as the kind of fall, not the exact one. Writes
the frames in soldiers.luau's format and prints how each came to rest. Needs
`pip install mujoco numpy`.
"""

import json
import sys

import mujoco
import numpy as np

ORDER = ["Waist", "Neck"] + [
    side + joint for side in ("Left", "Right")
    for joint in ("Shoulder", "Elbow", "Wrist", "Hip", "Knee", "Ankle")
]
STEP = 0.001
DENSITY = 0.7


def split(cf):
    return np.array(cf[:3]), np.array(cf[3:]).reshape(3, 3)


def quat(matrix):
    q = np.zeros(4)
    mujoco.mju_mat2Quat(q, matrix.flatten())
    return q


def bent(degrees):
    a = np.radians(degrees)
    return np.array([[1, 0, 0], [0, np.cos(a), -np.sin(a)], [0, np.sin(a), np.cos(a)]])


def numbers(values):
    return " ".join(f"{v:.6f}" for v in values)


def model(data, fall):
    kinds = {name: data["limits"][name.replace("Left", "").replace("Right", "")] for name in ORDER}

    def box(part, at):
        half = np.array(data["body"][part]) / 2
        touches = "0" if part == "HumanoidRootPart" else "1"
        return (f'<geom name="{part}" type="box" size="{numbers(half)}" pos="{numbers(at)}" '
                f'density="{DENSITY}" contype="0" conaffinity="{touches}"/>')

    def branch(part, origin):
        inside = box(part, origin)
        for name in ORDER:
            joint = fall["joints"][name]
            if joint["upper"] != part:
                continue
            limits = kinds[name]
            place = np.array(joint["from"]) + origin
            inside += (f'<body name="{joint["lower"]}" gravcomp="0.5" pos="{numbers(place)}" quat="{numbers(quat(bent(limits["middle"])))}">'
                       f'<joint name="{name}" type="ball" limited="true" range="0 {limits["cone"]}" '
                       f'frictionloss="{data["stiff"]}" damping="1"/>'
                       + branch(joint["lower"], -np.array(joint["to"])) + "</body>")
        return inside

    root = fall["joints"]["Root"]
    hips = np.array(root["from"]) - np.array(root["to"])
    gun = ""
    if fall.get("gun"):
        gun = ('<body name="gun"><freejoint/><geom type="box" size="0.12 0.3 1.6" density="0.7" '
               'contype="0" conaffinity="1"/></body>')
    return f"""<mujoco><compiler angle="degree"/><option gravity="0 -196.2 0" timestep="{STEP}" integrator="implicitfast" cone="elliptic"/>
      <worldbody><geom type="plane" size="200 200 1" pos="0 -3 0" zaxis="0 1 0" contype="1" conaffinity="0" friction="0.6 0.01 0.001"/>
      <body name="HumanoidRootPart" gravcomp="0.5"><freejoint/>{box("HumanoidRootPart", np.zeros(3))}{branch("LowerTorso", hips)}</body>{gun}
      </worldbody></mujoco>"""


def let_fall(data, fall, fps, seconds):
    data = {**data, "limits": {**data["limits"], **fall["limits"][0]}}
    m = mujoco.MjModel.from_xml_string(model(data, fall))
    pull = data.get("pull", 1)
    for name in data["body"]:
        m.body_gravcomp[m.geom(name).bodyid[0]] = 1 - pull
    d = mujoco.MjData(m)
    # The hips lean in the pose; the root part goes with them here.
    at, turned = split(fall["parts"]["LowerTorso"])
    root = fall["joints"]["Root"]
    d.qpos[:3] = at - turned @ (np.array(root["from"]) - np.array(root["to"]))
    d.qpos[3:7] = quat(turned)
    spin = {part: np.array(start["spin"]) for part, start in fall["starts"].items()}
    speed = np.array(fall["starts"]["LowerTorso"]["speed"])
    arm = d.qpos[:3] - at
    d.qvel[:3] = speed + np.cross(spin["LowerTorso"], arm)
    d.qvel[3:6] = turned.T @ spin["LowerTorso"]
    for name in ORDER:
        joint = fall["joints"][name]
        upper, lower = split(fall["parts"][joint["upper"]])[1], split(fall["parts"][joint["lower"]])[1]
        limits = data["limits"][name.replace("Left", "").replace("Right", "")]
        j = m.joint(name)
        d.qpos[j.qposadr[0]: j.qposadr[0] + 4] = quat(bent(limits["middle"]).T @ upper.T @ lower)
        if name not in fall["stiff"]:
            d.qvel[j.dofadr[0]: j.dofadr[0] + 3] = lower.T @ (spin[joint["lower"]] - spin[joint["upper"]])
        else:
            m.dof_frictionloss[j.dofadr[0]: j.dofadr[0] + 3] = 1e5
    if fall.get("gun"):
        place, way = split(fall["gun"])
        g = m.body("gun").jntadr[0]
        a, v = m.jnt_qposadr[g], m.jnt_dofadr[g]
        d.qpos[a: a + 3], d.qpos[a + 3: a + 7] = place, quat(way)
        d.qvel[v: v + 3] = np.array(fall["starts"]["UpperTorso"]["speed"]) * [1, 0.2, 1]
        d.qvel[v + 3: v + 6] = [1.5, 0.5, 2]
    mujoco.mj_forward(m, d)
    zones = {"head": "Head", "thorax": "UpperTorso", "stomach": "LowerTorso", "leftArm": "LeftUpperArm",
             "rightArm": "RightUpperArm", "leftLeg": "LeftUpperLeg", "rightLeg": "RightUpperLeg"}
    struck = zones.get(fall.get("struck") or "")
    if struck:
        weight = np.prod(data["body"][struck]) * DENSITY
        body = m.geom(struck).bodyid[0]
        d.xfrc_applied[body, :3] = np.array(fall["push"]) * 6 * weight / STEP
    frames, still, lowest, resting = [], None, 0, 0
    for n in range(int(seconds / STEP)):
        now = n * STEP
        if n == 1:
            d.xfrc_applied[:] = 0
        for name, after in fall["stiff"].items():
            if n == int(after / STEP):
                j = m.joint(name)
                m.dof_frictionloss[j.dofadr[0]: j.dofadr[0] + 3] = data["stiff"]
        slot = int(round(now / 0.05, 6))
        if n % round(0.05 / STEP) == 0 and 0 < slot < len(fall["limits"]):
            for name in ORDER:
                kind = name.replace("Left", "").replace("Right", "")
                if kind in fall["limits"][slot]:
                    was, to = fall["limits"][slot - 1][kind], fall["limits"][slot][kind]
                    joint = fall["joints"][name]
                    j, body = m.joint(name), m.body(joint["lower"]).id
                    m.body_quat[body] = quat(bent(to["middle"]))
                    a = j.qposadr[0]
                    turn = np.zeros(9)
                    mujoco.mju_quat2Mat(turn, d.qpos[a: a + 4])
                    d.qpos[a: a + 4] = quat(bent(to["middle"]).T @ bent(was["middle"]) @ turn.reshape(3, 3))
                    m.jnt_range[j.id] = [0, np.radians(to["cone"])]
        if n == int(data["rests"] / STEP):
            m.body_gravcomp[:] = 0
            for name in ORDER:
                j = m.joint(name)
                m.dof_frictionloss[j.dofadr[0]: j.dofadr[0] + 3] = data["heavy"]
        if n % int(1 / fps / STEP) == 0:
            parts = {}
            for part in data["body"]:
                g = m.geom(part).id
                turn = d.geom_xmat[g]
                parts[part] = [*map(float, d.geom_xpos[g]), *map(float, turn)]
                half = np.array(data["body"][part]) / 2
                low = d.geom_xpos[g][1] - np.abs(turn.reshape(3, 3)[1]) @ half
                if part != "HumanoidRootPart":
                    lowest = min(lowest, low + 3)
            frame = {"name": fall["name"], "body": parts, "ground": [0, 0], "height": 0, "flash": False}
            if fall.get("gun"):
                b = m.body("gun").id
                frame["gun"] = [*map(float, d.xpos[b]), *map(float, d.xmat[b])]
            frames.append(frame)
            fastest = np.abs(d.cvel[1: 1 + 15, 3:]).max()
            still = still if fastest < 1.0 and still is not None else (now if fastest < 1.0 else None)
        mujoco.mj_step(m, d)
    up = d.geom_xpos[m.geom("UpperTorso").id][1] + 3
    way = frames[-1]["body"]["UpperTorso"]
    head, feet = np.array(frames[-1]["body"]["Head"][:3]), [np.array(frames[-1]["body"][f"{k}Foot"][:3]) for k in ("Left", "Right")]
    stretched = np.linalg.norm((head - sum(feet) / 2)[[0, 2]])
    print(f"{fall['name']:8} {stretched:.1f} from head to feet, still after {still} s, deepest {lowest:.2f}, chest {up:.2f} high, "
          f"{way[0]:.1f} right {-way[2]:.1f} ahead, faces up {-way[3 + 5]:.1f}")
    return frames


def main():
    args = sys.argv[1:]
    options = {"--fps": "30", "--seconds": "2.6"}
    for key in options:
        if key in args:
            at = args.index(key)
            options[key] = args[at + 1]
            del args[at: at + 2]
    data = json.load(open(args[0]))
    films = [let_fall(data, fall, int(options["--fps"]), float(options["--seconds"])) for fall in data["falls"]]
    json.dump(films, open(args[1], "w"))


if __name__ == "__main__":
    main()
