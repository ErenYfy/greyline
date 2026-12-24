"""Saves every prop as an FBX, ready for the day uploads are allowed.

    python tools/map/export.py <out folder>

One mesh per surface and colour, named <surface>_<n>. props.json says which
surface, colour and see-through each mesh has, and how the prop blocks. FBX axes
are +Y up and front to -Z, in studs: half around from how the game wants them,
because Roblox turns every mesh back when it takes the file (as in
tools/upload/export.py). Nothing is uploaded from here.
"""
import json
import sys
from pathlib import Path

import bpy
import numpy as np

from props import PROPS

AROUND = np.array([-1.0, -1.0, 1.0])
out = Path(sys.argv[1])
out.mkdir(parents=True, exist_ok=True)
listed = {}
for id, p in PROPS.items():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    parts = []
    for i, ((surface, colour, clear, glow), v, f, n, uv) in enumerate(p.merged()):
        name = f"{surface}_{i}"
        me = bpy.data.meshes.new(name)
        me.from_pydata((np.asarray(v) * AROUND).tolist(), [], f)
        if uv:
            me.uv_layers.new(name="UVMap").data.foreach_set("uv", np.concatenate(uv).astype(np.float32).ravel())
        me.polygons.foreach_set("use_smooth", np.ones(len(f), bool))
        me.normals_split_custom_set((np.concatenate(n) * AROUND).tolist())
        bpy.context.scene.collection.objects.link(bpy.data.objects.new(name, me))
        parts.append({"name": name, "surface": surface, "colour": colour, "clear": clear, "glow": glow})
    bpy.ops.export_scene.fbx(
        filepath=str(out / f"{id}.fbx"), bake_space_transform=True, axis_forward="-Z", axis_up="Y",
        apply_unit_scale=False, global_scale=0.01, mesh_smooth_type="OFF", bake_anim=False,
    )
    listed[id] = {"collide": p.collide, "triangles": p.triangles(), "parts": parts}
    worst = max(sum(len(face) - 2 for face in m[2]) for m in p.merged())
    assert worst < 20000, f"{id} has a mesh of {worst} triangles; Roblox allows 20,000"
(out / "props.json").write_text(json.dumps(listed, indent=1))
print(len(listed), "props,", sum(v["triangles"] for v in listed.values()), "triangles")
