"""Reads worn items exactly as they will be imported, in the game's space.

Every item folder has an FBX and a rig.json. The FBX is in studs with the
soldier facing +Z; the game faces -Z, so x and z change sign. That one turn is
right for every item. Vertices are given relative to the centre of the body
part the mesh is worn on.

Rigs and packs go over other gear, which is thicker or thinner each time. They
are cut into a front, a middle and a back piece, so the front and back can move
out without being stretched and only the plain straps in between get longer.
"""

import json
import os

import bpy
import numpy as np
from io_scene_fbx import parse_fbx

STUD = 0.28  # metres
CUT = 0.36  # studs in front of and behind the middle of the body
CLEAR = 0.2  # how solid a Head_Lens is when its rig.json does not say
CUT_KINDS = ("rig", "pack")
KINDS = (
    "helmet", "hat", "hp", "headset", "eyes", "face", "head",
    "armor", "vest", "carrier", "rig", "pack", "daypack", "uniform", "armband",
)


def kind_of(item):
    kind = item.split("_")[0]
    return {"vest": "armor", "daypack": "pack"}.get(kind, kind)


def worn_items(folder):
    return sorted(
        name
        for name in os.listdir(folder)
        if name.split("_")[0] in KINDS and os.path.exists(f"{folder}/{name}/rig.json")
    )


def _layer(geometry, name, data, index):
    for elem in geometry.elems:
        if elem.id == name:
            parts = {e.id: e.props[0] for e in elem.elems if e.props}
            values = np.array(parts[data])
            how = parts[b"MappingInformationType"]
            found = parts.get(index)
            return values, how, None if found is None else np.array(found)
    return None


def _per_corner(layer, width, corners):
    values, how, index = layer
    values = values.reshape(-1, width)
    if index is not None:
        values = values[index]
    return values[corners] if how == b"ByVertice" else values


def fbx(folder, lite=False):
    """The model in an item's folder, or its light version, or None."""
    files = sorted(
        f for f in os.listdir(folder) if f.endswith(".fbx") and f.endswith("_lite.fbx") == lite
    )
    return f"{folder}/{files[0]}" if files else None


def geometry(path):
    """Every mesh in a file: its name, its data and where its object stands."""
    root = parse_fbx.parse(path)[0]
    tops = {e.id: e for e in root.elems}
    objects, links = tops[b"Objects"], tops[b"Connections"]
    models = {}
    for model in objects.elems:
        if model.id != b"Model":
            continue
        place = {"at": np.zeros(3), "scale": np.ones(3), "turn": np.zeros(3)}
        for list_ in (e for e in model.elems if e.id == b"Properties70"):
            for prop in list_.elems:
                if prop.props[0] == b"Lcl Translation":
                    place["at"] = np.array(prop.props[4:7], dtype=float)
                elif prop.props[0] == b"Lcl Scaling":
                    place["scale"] = np.array(prop.props[4:7], dtype=float)
                elif prop.props[0] == b"Lcl Rotation":
                    place["turn"] = np.array(prop.props[4:7], dtype=float)
        models[model.props[0]] = (model.props[1].split(b"\0")[0].decode(), place)
    for mesh in objects.elems:
        if mesh.id == b"Geometry":
            name, place = next(
                models[e.props[2]]
                for e in links.elems
                if e.props[1] == mesh.props[0] and e.props[2] in models
            )
            yield name, mesh, place


def corners(mesh):
    """Points, and for every corner of every triangle its point, UV and normal."""
    arrays = {e.id: e.props[0] for e in mesh.elems if e.props}
    points = np.array(arrays[b"Vertices"]).reshape(-1, 3)
    index = np.array(arrays[b"PolygonVertexIndex"])
    assert (index[2::3] < 0).all() and (index < 0).sum() * 3 == len(index), "not triangles"
    index = np.where(index < 0, ~index, index)
    uv = _layer(mesh, b"LayerElementUV", b"UV", b"UVIndex")
    normal = _layer(mesh, b"LayerElementNormal", b"Normals", b"NormalsIndex")
    return points, index, _per_corner(uv, 2, index), _per_corner(normal, 3, index)


def boxes(path):
    """{mesh name: [lowest corner, highest corner]} as the file has them."""
    out = {}
    for name, mesh, _ in geometry(path):
        points = next(e.props[0] for e in mesh.elems if e.id == b"Vertices")
        points = np.array(points).reshape(-1, 3)
        out[name] = np.array([points.min(0), points.max(0)])
    return out


def read(folder, item, lite=False):
    """{mesh name: {part, tri (n,3,3), uv (n,3,2), normal (n,3,3)}} and rig.json"""
    rig = json.load(open(f"{folder}/{item}/rig.json"))
    turn = np.array([-1.0, 1.0, -1.0])
    meshes = {}
    for name, mesh, _ in geometry(f"{folder}/{item}/{item}{'_lite' if lite else ''}.fbx"):
        points, index, uv, normal = corners(mesh)
        points = points * turn
        info = rig["meshes"][name]
        box = np.array([info["min"], info["max"]]) / STUD
        # Some files keep the body part's place on the soldier, some don't.
        centre = np.array(rig["bodyCentres"][info["part"]]) / STUD
        if np.abs(np.array([points.min(0), points.max(0)]) - box).max() > 0.02:
            points = points - centre
        off = np.abs(np.array([points.min(0), points.max(0)]) - box).max()
        assert off < 0.02, f"{item} {name}: {off:.3f} studs away from its rig.json"
        meshes[name] = {
            "part": info["part"],
            "tri": points[index].reshape(-1, 3, 3),
            "uv": uv.reshape(-1, 3, 2),
            "normal": (normal * turn).reshape(-1, 3, 3),
        }
    assert set(meshes) == set(rig["meshes"]), f"{item}: meshes differ from its rig.json"
    return meshes, rig


def _clip(rows, limit, sign):
    """Keeps the part of the triangles where sign * z >= sign * limit."""
    side = sign * (rows[:, :, 2] - limit)
    whole = (side >= 0).all(1)
    kept = [rows[whole]]
    new = []
    for row, s in zip(rows[~whole & (side > 0).any(1)], side[~whole & (side > 0).any(1)]):
        shape = []
        for i in range(3):
            j = (i + 1) % 3
            if s[i] >= 0:
                shape.append(row[i])
            if (s[i] >= 0) != (s[j] >= 0):
                shape.append(row[i] + (row[j] - row[i]) * (s[i] / (s[i] - s[j])))
        for k in range(1, len(shape) - 1):
            new.append([shape[0], shape[k], shape[k + 1]])
    if new:
        kept.append(np.array(new))
    return np.concatenate(kept)


def pieces(folder, item, lite=False):
    """What gets imported: like read(), with rigs and packs cut in three."""
    meshes, rig = read(folder, item, lite)
    if kind_of(item) not in CUT_KINDS:
        return meshes, rig
    out = {}
    for name, mesh in meshes.items():
        rows = np.concatenate([mesh["tri"], mesh["uv"], mesh["normal"]], axis=2)
        middle = _clip(_clip(rows, -CUT, 1), CUT, -1)
        for end, part in (
            ("Front", _clip(rows, -CUT, -1)),
            ("Middle", middle),
            ("Back", _clip(rows, CUT, 1)),
        ):
            if len(part):
                out[f"{name}_{end}"] = {
                    "part": mesh["part"],
                    "source": name,
                    "tri": part[:, :, :3],
                    "uv": part[:, :, 3:5],
                    "normal": part[:, :, 5:],
                }
    return out, rig


def unpainted(folder, item, pieces, pictures="pbr.json"):
    """Share of the surface that lands on empty texture: UVs from another export."""
    files = json.load(open(f"{folder}/{item}/{pictures}"))
    images, empty, whole = {}, 0, 0
    for name, mesh in pieces.items():
        path = files[mesh.get("source", name)]["BaseColor"]
        if path not in images:
            image = bpy.data.images.load(f"{folder}/{item}/{path}")
            pixels = np.empty(len(image.pixels), dtype="f4")
            image.pixels.foreach_get(pixels)
            images[path] = pixels.reshape(image.size[1], image.size[0], -1)
            bpy.data.images.remove(image)
        height, width = images[path].shape[:2]
        x, y = (mesh["uv"].mean(1) * (width, height)).astype(int).T
        colour = images[path][np.clip(y, 0, height - 1), np.clip(x, 0, width - 1), :3]
        a, b, c = mesh["tri"].swapaxes(0, 1)
        area = np.linalg.norm(np.cross(b - a, c - a), axis=1)
        empty += area[colour.max(1) < 0.004].sum()
        whole += area.sum()
    return empty / whole
