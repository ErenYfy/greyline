"""Blender 5.3 -b --factory-startup --python-use-system-env -P this_file.py [-- external_directory]"""
from pathlib import Path
import shutil
import sys
import json
import bpy
import numpy as np
from mathutils import Vector
from PIL import Image
from io_scene_fbx import parse_fbx

root = Path(__file__).resolve().parent
key = root.name
base_dir = root.with_name(key.removesuffix('_tn'))
src = base_dir.name
source = (base_dir / f'build_{src}.py').read_text(encoding='utf-8-sig')
file = str(root / f'{key}.fbx')
shutil.copyfile(base_dir / f'{src}.fbx', file)
shutil.copyfile(base_dir / 'rig.json', root / 'rig.json')
pbr = (base_dir / 'pbr.json').read_text().replace(src, key)
(root / 'pbr.json').write_text(pbr)
maps = next(iter(json.loads(pbr).values()))
(root / 'textures_pbr').mkdir(exist_ok=True)
for channel, path in maps.items():
    approved = base_dir / path.replace(key, src)
    if channel == 'BaseColor':
        original = np.asarray(Image.open(approved))[::-1].astype(float)
    else:
        shutil.copyfile(approved, root/path)
roughness = np.asarray(Image.open(root/maps['Roughness']))[::-1].astype(float)
atlas = np.zeros_like(original)
palette = dict(Cordura=[168,148,108], Binding=[144,122,87], Elastic=[154,132,94],
               Webbing=[151,128,89], Hardware=[138,108,70], Pull=[39,34,29], Loop=[162,142,104])

# Each approved island occupies a separate padded rectangle. Recover the
# original loom coordinates and derive grain from the seeded roughness bake.
def dye(style, uv, points):
    lo = uv.min(0)
    x,y = np.rint(lo-2.5).astype(int)
    span = np.ptp(uv,axis=0)
    w,h = np.ceil(span-0.0001).astype(int)+5
    rgb = atlas[y:y+h,x:x+w]
    old = original[y:y+h,x:x+w]
    if style == 'Label':
        rgb[:] = old  # Retain the woven dark tab and pale Hollowmere lettering.
        return
    rgb[:] = palette[style]
    if style in ('Hardware','Pull'):
        rgb += old-old.mean((0,1))
        return
    axes = sorted(np.argsort(np.ptp(points,axis=0))[-2:])
    flip = abs(np.corrcoef(uv[:,0],points[:,axes[1]])[0,1]) > .9
    U,V = np.meshgrid(np.arange(w)-2,np.arange(h)-2)
    a,b = span
    if flip:
        U,V,a,b = V,U,b,a
    loop = style == 'Loop'
    weave = np.sin(2.65*U+np.sin(V*1.6))*np.cos(V*2.7)
    if style == 'Elastic':
        weave = np.cos(U*2.4)*np.cos(V*1.42)
    strength = 12 if loop else 8
    grain = (roughness[y:y+h,x:x+w]+.5-(215 if loop else 201)-weave*strength)/5
    d = np.minimum.reduce([U,V,a-U,b-V])
    detail = grain*strength*.69 + weave*(8 if loop else 12)-15*np.exp(-np.maximum(d,0))
    if min(a,b)>8:
        seam = abs(d-2)
        phase = np.where(np.minimum(U,a-U)<np.minimum(V,b-V),V,U)
        if (loop or style=='Webbing') and a>45 and b<25:
            seam = np.minimum(seam,abs((U+a/8)%(a/4)-a/8))
        if loop and a>60 and b>65 and points[:,1].mean()<0:
            seam = np.minimum(seam,np.minimum(abs(V-b*.31),abs(abs(U-a/2)*b/a-abs(V-b/2))*.82))
        detail += 43*((seam<.58)&(phase%3<2))-31*np.exp(-seam**2/1.44)
    rgb += detail[:,:,None]

# Read the approved triangles directly, with no modelling, packing or export.
bpy.ops.wm.read_factory_settings(use_empty=True)
exec(source[source.index('def nodes('):source.index('records={}')])
objects = []
for c in nodes(one(data,'Connections'),'C'):
    if c.props[1] not in geo:
        continue
    g = geo[c.props[1]]
    name = models[c.props[2]].props[1].split(b'\0')[0].decode()
    style = name.split('_')[-1]
    v = array(g,'Vertices').reshape(-1,3)[:,[0,2,1]]*[.28,-.28,.28]
    ix = array(g,'PolygonVertexIndex').reshape(-1,3)
    ix[:,2] = ~ix[:,2]
    u = one(g,'LayerElementUV')
    uv = array(u,'UV').reshape(-1,2)[array(u,'UVIndex')]
    mesh = bpy.data.meshes.new(style)
    mesh.from_pydata(v.tolist(),[],ix.tolist())
    mesh.uv_layers.new().data.foreach_set('uv',uv.astype('f').ravel())
    mesh.materials.append(bpy.data.materials.new(style))
    obj = bpy.data.objects.new(name,mesh)
    bpy.context.collection.objects.link(obj)
    objects.append(obj)
    islands = {}
    for i, face in enumerate(uv.reshape(-1,3,2)):
        keys = list(map(tuple,face))
        group = {i}
        for k in keys:
            group.update(islands.get(k,()))
        for j in group:
            for k in uv[3*j:3*j+3]:
                islands[tuple(k)] = group
    for group in {tuple(sorted(s)) for s in islands.values()}:
        ids = list(group)
        dye(style,uv.reshape(-1,3,2)[ids].reshape(-1,2)*1024,v[ix[ids]].reshape(-1,3))
Image.fromarray(atlas[::-1].clip(0,255).astype('uint8')).save(root/maps['BaseColor'])
studio = source[source.index('for o in objects:\n    o.location.z'):source.index("    if '--' in sys.argv")]
exec(studio)

if '--' in sys.argv:
    refs = Path(sys.argv[sys.argv.index('--')+1]).resolve()
    assert not refs.is_relative_to(root.parents[2])
    sheet = Image.new('RGB', (4500, 900))
    pictures = [base_dir / 'previews/preview_34.png']
    pictures.extend(prev / f'preview_{v}.png' for v in ('34','front','left','back'))
    for i, path in enumerate(pictures):
        sheet.paste(Image.open(path).convert('RGB'), (900*i, 0))
    sheet.save(refs / f'compare_{key}.png')

