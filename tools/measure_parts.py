"""Measures the models of guns and gun parts, for tools/gunsmith_data.py.

    python -I tools/measure_parts.py <attachments folder> <items folder>

Needs Blender's Python module (bpy). Writes measured.json next to the list. The
rig.json of a model says where its points are, but not how long a rail is or
where a stock ends without its pad. All in millimetres: forward, left, up.

    meshes  every mesh and its box: [[back, right, bottom], [front, left, top]]
    foot    how far back and forward it touches the rail it sits on
    rail    the stretches at the height of its rail, by mesh
"""
import json, os, sys

import numpy as np

STUDS = 3.57
MM = 1000 / STUDS
FOOT = 5  # this close above the rail, a part takes up room on it
SAME = 2.5  # as high as the rail
GAP = 16  # the slots across a rail are narrower than this


def load(path):
    import bpy

    bpy.ops.wm.read_factory_settings(use_empty=True)
    with bpy.data.libraries.load(path) as (there, here):
        here.objects = there.objects
    scene = bpy.context.scene.collection
    for o in here.objects:
        if o is not None and o.type == "MESH" and not o.name.startswith("Body_"):
            scene.objects.link(o)
    bpy.context.view_layer.update()
    graph, found = bpy.context.evaluated_depsgraph_get(), {}
    for o in list(scene.objects):
        mesh = o.evaluated_get(graph).to_mesh()
        mesh.calc_loop_triangles()
        v = np.array([o.matrix_world @ x.co for x in mesh.vertices]).reshape(-1, 3) * MM
        t = np.array([x.vertices for x in mesh.loop_triangles]).reshape(-1, 3)
        found[o.name.split(".")[0]] = (v, t)
    return found


def joined(spans, gap):
    out = []
    for a, b in sorted(spans):
        if out and a - out[-1][1] <= gap:
            out[-1][1] = max(out[-1][1], b)
        else:
            out.append([a, b])
    return out


def facts(meshes, rail_top=None):
    """`meshes`: name -> corners (forward, left, up in mm) and triangles."""
    out = {"meshes": {n: [v.min(0).round(1).tolist(), v.max(0).round(1).tolist()] for n, (v, _) in meshes.items() if len(v)}}
    every = np.concatenate([v for v, _ in meshes.values() if len(v)])
    low = every[(every[:, 2] < FOOT) & (abs(every[:, 1]) < 25)]
    if len(low):
        out["foot"] = [round(float(low[:, 0].min()), 1), round(float(low[:, 0].max()), 1)]
    if rail_top is not None:
        _, left, height = (c * 1000 for c in rail_top)
        rail = {}
        for name, (v, t) in meshes.items():
            c = v[t]
            flat = (abs(c[:, :, 2] - height) < SAME).all(1) & (c[:, :, 1].min(1) < left + 6) & (c[:, :, 1].max(1) > left - 6)
            spans = joined(list(zip(c[flat][:, :, 0].min(1).tolist(), c[flat][:, :, 0].max(1).tolist())), GAP)
            spans = [[round(a, 1), round(b, 1)] for a, b in spans if b - a > 20]
            if spans:
                rail[name] = spans
        out["rail"] = rail
    return out


if __name__ == "__main__":
    folder, items = sys.argv[1], sys.argv[2]
    data = json.load(open(os.path.join(folder, "attachments.json")))
    result = {}
    for one, name in [(p["id"], p["id"]) for p in data["parts"]] + [(g["id"], g["id"] + "_v2") for g in data["guns"]]:
        blend, rig = os.path.join(items, name, one + ".blend"), os.path.join(items, name, "rig.json")
        if os.path.exists(blend) and os.path.exists(rig):
            points = json.load(open(rig))["points"]
            optic = points.get("Mount_optic") or points.get("Rail") or points.get("Rail_top")
            result[one] = facts(load(blend), optic)
    json.dump(result, open(os.path.join(folder, "measured.json"), "w"), separators=(",", ":"))
    print(len(result), "models measured")
