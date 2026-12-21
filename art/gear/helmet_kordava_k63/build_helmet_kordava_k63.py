"""Kordava K-63 Helmet. Run in background with factory settings."""
import bpy,bmesh,numpy as np,sys,json,site
from pathlib import Path
from math import *
from mathutils import Vector
sys.path.append(site.getusersitepackages())
from PIL import Image,ImageDraw
root=Path(__file__).resolve().parent
key=root.name
bpy.ops.wm.read_factory_settings(use_empty=True)
groups={}
def part(k):
    global bm
    bm=groups.setdefault('Head_'+k,bmesh.new())
def loft(rows,cycle=False,smooth=True):
    rings=[[bm.verts.new((x*.001,y*.001,.392+z*.001)) for x,y,z in row] for row in rows]
    if not cycle:
        for r in (rings[0],rings[-1]):bm.faces.new(r)
    for a,b in zip(rings,rings[1:]+rings[:int(cycle)]):
        for j in range(len(a)):
            bm.faces.new([a[j-1],a[j],b[j],b[j-1]]).smooth=smooth
N=64
def section(i,r,z,n=2.85):
    a=2*pi*i/N
    x,y=sin(a),-cos(a)
    k=r/(abs(x)**n+abs(y)**n)**(1/n)
    return (x*k,y*k*1.044,z)
def row(r,z,n=2.85):return [section(i,r,z,n) for i in range(N)]
def hem(i):
    return np.interp(min(i,N-i),[0,5,7,8,9,10,11,12,14,17,22,32],
        [36,35,34,32,21,-58,-87,-96,-101,-103,-100,-97])
def edge(d,h):
    return [section(i,207+d,h+hem(i)) for i in range(N)]
part('Shell')
loft([row(24,192,2.2),row(106,184,3),row(150,164,3.3),row(178,132,3.5),row(184,94,3.5),
      edge(-20,5),edge(-4,2),edge(-1,15),row(204,61)]+
     [row(*v) for v in [(201,86,2.85),(196,111,2.83),(188,134,2.8),(177,156,2.75),
      (163,176,2.64),(145,194,2.54),(124,209,2.43),(103,220,2.32),(78,228,2.2),(51,233,2.1),(25,236,2),(9,236.7,2)]])
part('Trim')
# Offset along the skirt as well as vertically through the steep cheek bend.
def lip(d,h):
    arr=[]
    for i in range(N):
        slope=(hem((i+1)%N)-hem((i-1)%N))/40
        f=h/hypot(1,slope)
        arr.append(section(i-f*slope/20,207+d,hem(i)+f))
    return arr
loft([lip(*v) for v in [(-20,4),(-18,0),(1,0),(4,3),(4,15),(2,18),(-3,18)]],True)
def turn(s,y,z,profile,n=20):
    loft([[(s*x,y+r*cos(j*tau/n),z+r*sin(j*tau/n)) for j in range(n)] for x,r in profile])
def block(s,x,y,z,w,l,h,b=2):
    loft([[(s*xx,y+a*(l/2-t),z+c*(h/2-t)) for a,c in [(-1,-1),(1,-1),(1,1),(-1,1)]]
        for xx,t in [(x-w/2,0),(x+w/2-b,0),(x+w/2,b)]],smooth=False)
for s in (-1,1):
    part('Pivots')
    turn(s,-48,31,[(196,28),(208,28),(210,26),(210,21)])
    turn(s,-48,31,[(209,17),(214,17),(215,22),(219,22),(221,20),(221,14)])
    part('Fasteners')
    turn(s,-48,31,[(220,11),(223,11),(224,9)],12)
    part('Trim')
    block(s,224,-48,31,1,14,2,.3)
    for y,z in [(7,-51),(103,-44)]:
        x=206 if y==7 else 196
        part('Pivots')
        turn(s,y,z,[(x-7,8),(x+1,8),(x+3,6)],12)
        part('Fasteners')
        turn(s,y,z,[(x+2,4),(x+4,3)],8)
    part('Harness')
    for path in [[(-92,-15),(-98,-88),(-102,-119)],[(87,-35),(58,-77),(-61,-110),(-103,-118)]]:
        rows=[]
        for i,(y,z) in enumerate(path):
            dy,dz=np.subtract(path[min(i+1,len(path)-1)],path[max(i-1,0)])
            a=13/hypot(dy,dz)
            rows.append([(s*(176+d),y+t*a*dz,z-t*a*dy) for t,d in [(-1,-3),(1,-3),(1,3),(-1,3)]])
        loft(rows,smooth=False)
    for y,z in [(-92,-20),(87,-39)]:
        block(s,183,y,z,18,31,24)
    part('Buckles')
    block(s,178,-100,-115,13,39,34,3)
    part('Harness')
    block(s,185,-100,-115,4,22,22,1)
    part('Fasteners')
    block(s,188,-100,-115,3,28,5,1)
# Two contoured bands joined by a dished pad.
def wrap(span,angle,half,radius):
    rows=[]
    for j in range(-span,span+1):
        a=max(0,abs(j)-5)*pi/16
        b=angle*(1-.64*(j/span)**4) if span>5 else angle
        line=[]
        profile=[(-1,-2),(-1,2),(1,2),(1,-2)]
        if span<6:
            profile=[(-1,-4),(-1,0),(-.92,2),(-.8,2),(-.76,1),(-.38,2),(0,2.4),(.38,2),(.76,1),(.8,2),(.92,2),(1,0),(1,-4),(.5,-4),(0,-4),(-.5,-4)]
        for t,d in profile:
            k=b+half*t*(1-.19*(j/span)**6 if span<6 else 1)
            r=(radius+d)*cos(k)
            line.append((copysign(min(96,abs(j)*19.2)+r*sin(a),j),-96-r*cos(a),-96-(radius+d)*sin(k)))
        rows.append(line)
    loft(rows)
part('Harness')
wrap(13,.25,.145,82)
wrap(13,.77,.108,82)
part('Cup')
wrap(4,.50,.386,87)
obs=[]
for name,b in groups.items():
    bmesh.ops.triangulate(b,faces=list(b.faces))
    bmesh.ops.recalc_face_normals(b,faces=list(b.faces))
    m=bpy.data.meshes.new(name)
    b.to_mesh(m)
    o=bpy.data.objects.new(name,m)
    bpy.context.collection.objects.link(o)
    o.select_set(True)
    obs.append(o)
bpy.context.view_layer.objects.active=o
def uvs(o):
    m=o.data
    return np.array([l.uv[:] for l in m.uv_layers.active.data]).reshape(-1,3,2)
def overlaps(t):
    lo,hi=t.min(1),t.max(1)
    pairs=[]
    for i in range(len(t)):
        hit=np.flatnonzero(((hi[i+1:]>lo[i])&(lo[i+1:]<hi[i])).all(1))
        pairs.extend((i,i+1+j) for j in hit)
    a,b=t[np.array(pairs).T]
    def apart(a,b):
        e=np.roll(a,1,1)-a
        n=np.stack((-e[:,:,1],e[:,:,0]),2)
        p=a@n.transpose(0,2,1)
        q=b@n.transpose(0,2,1)
        return ((p.max(1)<=q.min(1)+1e-13)|(q.max(1)<=p.min(1)+1e-13)).any(1)
    return np.array(pairs)[~(apart(a,b)|apart(b,a))]
for ang in [58,42,30,18]:
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=radians(ang),island_margin=.002,margin_method='FRACTION')
    bpy.ops.object.mode_set(mode='OBJECT')
    uv=np.concatenate([uvs(o) for o in obs])
    bad=overlaps(uv)
    print('UV',ang,len(bad),flush=True)
    if not len(bad):break
assert not len(bad)
rig=dict(item=key,units='m',studM=.28,axes='+X character right, +Y up, +Z back (front -Z)',bodyCentres={'Head':[0,.392,0]},meshes={})
def coords(o):
    return np.array([v.co[:] for v in o.data.vertices])[:,[0,2,1]]-[0,.392,0]
gaps=[]
for o in obs:
    p=coords(o)
    t=p[np.array([f.vertices[:] for f in o.data.polygons])]*1000
    rig['meshes'][o.name]=dict(part='Head',min=p.min(0).tolist(),max=p.max(0).tolist(),tris=len(t))
    # Convex distance via successive supporting planes and exact segment minimization.
    q=t.mean(1)
    lower=np.full(len(q),-1e4)
    for it in range(90):
        n=q-q.clip(-96,96)
        n/=np.linalg.norm(n,axis=1)[:,None]
        j=(t*n[:,None]).sum(2).argmin(1)
        v=t[np.arange(len(t)),j]
        lower=np.maximum(lower,(v*n).sum(1)-96*abs(n).sum(1)-72)
        d=v-q
        l,h=np.zeros(len(q)),np.ones(len(q))
        for _ in range(14):
            mid=(l+h)/2
            x=q+mid[:,None]*d
            mask=((x-x.clip(-96,96))*d).sum(1)<0
            l,h=np.where(mask,mid,l),np.where(mask,h,mid)
        q+=l[:,None]*d
        upper=np.linalg.norm(q-q.clip(-96,96),axis=1)-72
        if upper.min()-lower.min()<.0001:break
    print(o.name,len(t),lower.min(),upper.min(),t[lower.argmin()].mean(0),flush=True)
    gaps.append(lower.min())
assert min(gaps)>0
p=np.concatenate([coords(o) for o in obs])*1000
print('size',np.ptp(p,0),p.min(0),p.max(0),len(uv),flush=True)
assert len(uv)<10000
(root/'rig.json').write_text(json.dumps(rig,indent=2))
# Dilate material masks into island gutters.
S=1024
mask=Image.new('L',(S,S),255)
draw=ImageDraw.Draw(mask)
for o in obs:
    for tri in uvs(o):
        draw.polygon([tuple(pt) for pt in tri*[S,-S]+[0,S]],fill=obs.index(o))
idx=np.array(mask)
for _ in range(6):
    for axis in (0,1):
        for d in (-1,1):idx=np.where(idx==255,np.roll(idx,d,axis),idx)
idx[idx==255]=0
rng=np.random.default_rng(763)
grain=rng.normal(size=idx.shape)
y,x=np.indices(idx.shape)
web=idx==4
cloth=web|(idx==0)
weave=np.sin(x*2.7+.3*np.sin(y))*np.cos(y*2.45)
rgb=np.array([[66,66,67],[42,43,44],[51,53,54],[105,106,103],[46,45,48],[32,33,35],[35,35,38]])[idx]
rgb=rgb+(grain*np.where(cloth,4,1)+cloth*weave*5)[:,:,None]
xy=rng.normal(size=(*idx.shape,2))*np.where(cloth,8,2)[:,:,None]
xy+=np.stack([np.cos(x*2.7)*np.cos(y*2.45),-weave],2)*cloth[:,:,None]*13
normal=np.dstack((128+xy,128+np.sqrt(127**2-(xy**2).sum(2))))
rough=np.array([184,157,122,105,214,155,172])[idx]+grain*4
paths={}
mat=bpy.data.materials.new('Kordava')
mat.use_nodes=True
nodes=mat.node_tree.nodes
link=mat.node_tree.links.new
shader=nodes.get('Principled BSDF')
(root/'textures_pbr').mkdir(exist_ok=True)
for channel,data,socket in [('BaseColor',rgb,'Base Color'),('Metalness',(idx==3)*202,'Metallic'),('Normal',normal,'Normal'),('Roughness',rough,'Roughness')]:
    paths[channel]=f'textures_pbr/{key}_{channel}.png'
    file=root/paths[channel]
    Image.fromarray(data.clip(0,255).astype('uint8')).save(file)
    tex=nodes.new('ShaderNodeTexImage')
    tex.image=bpy.data.images.load(str(file))
    if channel!='BaseColor':tex.image.colorspace_settings.name='Non-Color'
    out=tex.outputs[0]
    if channel=='Normal':
        nm=nodes.new('ShaderNodeNormalMap')
        link(out,nm.inputs['Color'])
        out=nm.outputs[0]
    link(out,shader.inputs[socket])
for o in obs:o.data.materials.append(mat)
(root/'pbr.json').write_text(json.dumps({o.name:paths for o in obs},indent=2))
file=str(root/(key+'.fbx'))
bpy.ops.export_scene.fbx(filepath=file,use_selection=True,bake_space_transform=True,apply_scale_options='FBX_SCALE_ALL',bake_anim=False,path_mode='RELATIVE')
bpy.ops.object.select_all(action='DESELECT')
bpy.ops.import_scene.fbx(filepath=file,bake_space_transform=True,use_custom_normals=True)
read=list(bpy.context.selected_objects)
for ob in read:
    src=next(o for o in obs if o.name==ob.name.split('.')[0])
    assert np.allclose(ob.matrix_world,np.eye(4),atol=1e-6) and len(ob.data.uv_layers)==1
    assert np.allclose(coords(ob),coords(src),atol=1e-6)
    assert len(ob.data.polygons)==len(src.data.polygons)
assert len(read)==len(obs) and not len(overlaps(np.concatenate([uvs(o) for o in read])))
bpy.ops.object.delete()
print('Verified',flush=True)
def mannequin():
    def block(pos,dims,r,color):
        bpy.ops.mesh.primitive_cube_add(size=1,location=pos)
        o=bpy.context.object
        o.dimensions=dims
        bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
        m=o.modifiers.new('Round','BEVEL')
        m.width=r
        m.segments=16
        o.modifiers.new('Normals','WEIGHTED_NORMAL')
        mat=bpy.data.materials.new('Stand-in')
        mat.use_nodes=True
        mat.node_tree.nodes.get('Principled BSDF').inputs['Base Color'].default_value=(*color,1)
        o.data.materials.append(mat)
    block((0,0,.392),(.336,)*3,.072,(.86,.57,.41))
    block((0,0,0),(.56,.28,.448),.026,(.075,.095,.068))
    ink=bpy.data.materials.new('Face')
    ink.use_nodes=True
    ink.node_tree.nodes.get('Principled BSDF').inputs['Base Color'].default_value=(.065,.038,.033,1)
    def mark(x,z,w,h,ang=0):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=24,ring_count=12,location=(x,-.1682,.392+z))
        ob=bpy.context.object
        ob.scale=(w,.001,h)
        ob.rotation_euler.y=ang
        ob.data.materials.append(ink)
    for s in (-1,1):
        mark(s*.061,-.001,.012,.014)
        block((s*.061,-.1686,.414),(.059,.002,.006),.0009,(.036,.019,.016))
    mark(0,-.085,.037,.0035)
def previews(root,obs,center,scale,detail,size=800):
    sc=bpy.context.scene
    sc.view_settings.exposure=-1.72
    sc.render.engine='CYCLES'
    sc.cycles.samples=16
    sc.cycles.use_denoising=True
    sc.cycles.max_bounces=3
    sc.render.resolution_x=sc.render.resolution_y=size
    sc.render.resolution_percentage=100
    sc.world=bpy.data.worlds.new('Studio')
    sc.world.color=(.09,.13,.19)
    def aim(o,target):o.rotation_euler=(Vector(target)-o.location).to_track_quat('-Z','Y').to_euler()
    for pos,power,r in [((-.65,-.85,1.55),48,.95),((1,-.4,.85),22,.72),((.15,1,1.28),58,.65),((0,-.8,.31),11,.55)]:
        bpy.ops.object.light_add(type='AREA',location=pos)
        l=bpy.context.object
        l.data.energy=power
        l.data.shape='DISK'
        l.data.size=r
        aim(l,center)
    bpy.ops.object.camera_add()
    cam=sc.camera=bpy.context.object
    cam.data.type='ORTHO'
    (root/'previews').mkdir(exist_ok=True)
    for view,vec in [('closeup',detail[2]),('34',(.77,-1,.18)),('front',(0,-1,0)),('back',(0,1,0)),('left',(1,0,0))]:
        if view=='34':mannequin()
        target,cam.data.ortho_scale=detail[:2] if view=='closeup' else (center,scale)
        cam.location=Vector(target)+Vector(vec)*2
        aim(cam,target)
        if view=="34":cam.rotation_euler.rotate_axis("Z",.087)
        sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
        bpy.ops.render.render(write_still=True)

previews(root,obs,(0,0,.405),.597,((0,0,.43),.56,(.73,-1,.49)))


dest=root.parents[2].parent/'gear-refs'
if dest.is_dir():
    images=[Image.open(root/'previews'/f'preview_{v}.png') for v in ['34','front','left','back']]
    w=images[0].width
    comp=Image.new('RGB',(4*w,w))
    for i,im in enumerate(images):comp.paste(im,(w*i,0))
    comp.save(dest/f'compare_{key}.png')

