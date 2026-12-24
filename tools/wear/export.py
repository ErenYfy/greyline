"""Saves worn items the way the game needs them, ready to upload.

    python tools/wear/export.py <folder with the items> <out folder> [item ...]

Writes <out>/<item>/<item>.fbx, in studs and facing the game's way, with rigs
and packs cut in their front, middle and back pieces, and pbr.json with the
textures of every piece. The mesh names are the ones in shared/Wear/Shapes.
Every file is read back and compared before it counts as done.
"""

import json
import os
import sys

import bpy
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gear  # noqa: E402

LIMIT = 20000  # triangles Roblox takes in one mesh


def build(name, mesh):
    corners = mesh["tri"].reshape(-1, 3)
    points, index = np.unique(corners.round(6), axis=0, return_inverse=True)
    index = index.reshape(-1, 3)
    # Cutting can leave slivers with no surface.
    a, b, c = index.T
    good = (a != b) & (b != c) & (a != c)
    index = index[good]
    assert len(index) <= LIMIT, f"{name}: {len(index)} triangles"
    data = bpy.data.meshes.new(name)
    # The exporter turns Blender's (x, y, z) into (x, z, -y).
    data.from_pydata((points[:, [0, 2, 1]] * (1, -1, 1)).tolist(), [], index.tolist())
    assert len(data.polygons) == len(index), name
    data.uv_layers.new().data.foreach_set("uv", mesh["uv"][good].astype("f4").ravel())
    normal = mesh["normal"][good].reshape(-1, 3)[:, [0, 2, 1]] * (1, -1, 1)
    length = np.linalg.norm(normal, axis=1, keepdims=True)
    data.normals_split_custom_set((normal / np.maximum(length, 1e-9)).tolist())
    thing = bpy.data.objects.new(name, data)
    bpy.context.collection.objects.link(thing)
    return len(index)


def export(folder, out, item):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    pieces, rig = gear.pieces(folder, item)
    triangles = sum(build(name, mesh) for name, mesh in pieces.items())
    os.makedirs(f"{out}/{item}", exist_ok=True)
    path = f"{out}/{item}/{item}.fbx"
    bpy.ops.export_scene.fbx(
        filepath=path, bake_space_transform=True, axis_forward="-Z", axis_up="Y",
        apply_unit_scale=False, global_scale=0.01, use_mesh_modifiers=False,
        mesh_smooth_type="OFF", add_leaf_bones=False, bake_anim=False,
    )
    saved = gear.boxes(path)
    assert set(saved) == set(pieces), f"{item}: pieces are missing from the file"
    for name, mesh in pieces.items():
        points = mesh["tri"].reshape(-1, 3)
        off = np.abs(saved[name] - np.array([points.min(0), points.max(0)])).max()
        assert off < 0.001, f"{item} {name}: {off:.4f} studs off in the file"
    source = json.load(open(f"{folder}/{item}/pbr.json"))
    textures = {}
    for name, mesh in pieces.items():
        files = source[mesh.get("source", name)]
        textures[name] = {kind: f"{item}/{file}" for kind, file in files.items() if file}
        for file in textures[name].values():
            assert os.path.exists(f"{folder}/{file}"), f"{item}: no {file}"
    with open(f"{out}/{item}/pbr.json", "w") as file:
        json.dump(textures, file, indent=1)
    print(f"{item}: {len(pieces)} pieces, {triangles} triangles", flush=True)


if __name__ == "__main__":
    folder, out = sys.argv[1:3]
    for item in sys.argv[3:] or gear.worn_items(folder):
        export(folder, out, item)
