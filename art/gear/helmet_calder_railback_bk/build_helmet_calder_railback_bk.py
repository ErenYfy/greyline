"""Run in Blender 5.3 background mode with -P build_helmet_calder_railback_bk.py."""
from pathlib import Path
from shutil import copyfile

root = Path(__file__).resolve().parent
base = root.with_name('helmet_calder_railback')
assert root.name == base.name + '_bk'

# Reuse the approved in-memory scene and UV packing, skipping export and fit checks.
builder = base / f'build_{base.name}.py'
source = builder.read_text(encoding='utf-8-sig')
setup, bake, tail = source.partition('g.bake(root,obs,uv,palette,finish)')
_, start, views = tail.partition('def mannequin():')
assert bake and start
scene = {'__file__': __file__, '__name__': '__main__'}
exec(compile(setup, str(builder), 'exec'), scene)
# Shell, binding, loop, rails, webbing, clips, fasteners, recesses.
scene['palette'] = ['26282C', '222428', '26282C', '303237',
                    '34363B', '2D3034', '343439', '151619']
# Packing can vary between runs. Restore the exact FBX loop coordinates.
import numpy as np
data, _ = scene['g'].parse_fbx.parse(str(base / f'{base.name}.fbx'))
def child(node, key):
    return next(e for e in node.elems if e.id == key)

records = {e.props[0]: e for e in child(data, b'Objects').elems if e.props}
meshes = {}
for link in child(data, b'Connections').elems:
    geo = records.get(link.props[1])
    if geo and geo.id == b'Geometry':
        name = records[link.props[2]].props[1].split(b'\0')[0].decode()
        meshes[name] = geo

atlas = []
for obj in scene['obs']:
    geo = meshes[obj.name]
    indices = np.array(child(geo, b'PolygonVertexIndex').props[0])
    indices[indices < 0] = ~indices[indices < 0]
    verts = np.array(child(geo, b'Vertices').props[0]).reshape(-1, 3)[:, [0,2,1]] * [.28,-.28,.28]
    points = np.array([v.co[:] for v in obj.data.vertices])
    assert np.allclose(verts, points, atol=1e-6)
    # Triangle order can vary. Each disconnected component uses one finish.
    finishes = {}
    smooth = {}
    vertex_smooth = {}
    for face in obj.data.polygons:
        smooth[tuple(sorted(face.vertices))] = face.use_smooth
        for v in face.vertices:
            vertex_smooth[v] = face.use_smooth
            assert finishes.setdefault(v, face.material_index) == face.material_index
    mesh = obj.data
    mesh.clear_geometry()
    mesh.from_pydata(points.tolist(), [], indices.reshape(-1,3).tolist())
    for face in mesh.polygons:
        face.material_index = finishes[face.vertices[0]]
        face.use_smooth = smooth.get(tuple(sorted(face.vertices)), vertex_smooth[face.vertices[0]])
    mesh.uv_layers.new()
    layer = child(geo, b'LayerElementUV')
    coords = np.array(child(layer, b'UV').props[0]).reshape(-1, 2)
    uv = coords[list(child(layer, b'UVIndex').props[0])]
    obj.data.uv_layers.active.data.foreach_set('uv', uv.astype('f').ravel())
    atlas.append(uv.reshape(-1, 3, 2))
scene['uv'] = np.concatenate(atlas)
exec(bake, scene)
for channel in ('Normal', 'Roughness', 'Metalness'):
    def path(folder):
        return folder / 'textures_pbr' / f'{folder.name}_{channel}.png'
    if path(root).read_bytes() != path(base).read_bytes():
        raise RuntimeError(f'{channel} differs from approved atlas. Check Blender version.')
copyfile(base / f'{base.name}.fbx', root / f'{root.name}.fbx')
copyfile(base / 'rig.json', root / 'rig.json')
exec(start + views, scene)




