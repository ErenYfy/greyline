"""Ostrin Lowline. Run with Blender in background mode. Head-local mm."""
import bpy, bmesh, json, sys
import numpy as np
from pathlib import Path
from math import sin,cos,pi,sqrt
from mathutils import Vector
from io_scene_fbx import parse_fbx
root=Path(__file__).resolve().parent
item=root.name
bpy.ops.wm.read_factory_settings(use_empty=True)
obs=[]
def finish(o,name):
    for vertex in o.data.vertices:
        vertex.co.z=.408+(vertex.co.z-.392)*1.055
    o.name=o.data.name='Head_'+name
    obs.append(o)
    bm=bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    for e in bm.edges:e.smooth=e.calc_face_angle(0)<.77 if name=='Frame' else e.calc_face_angle(0)<.91
    for f in bm.faces:f.smooth=True
    bmesh.ops.triangulate(bm,faces=list(bm.faces))
    bm.to_mesh(o.data)
    bm.free()
    o.data.update()

# Sweep one continuous UV chart. Duplicate UVs only along the cut.
def grid(name,rows,rect,loop=True,tube=True):
    a=np.array(rows,float)
    n,m=a.shape[:2]
    x,y,w,h=rect
    b=np.concatenate([a,a[:1]]) if loop else a
    u=np.r_[0,np.cumsum(np.linalg.norm(np.diff(b,axis=0),axis=2).mean(1))]
    c=np.concatenate([a,a[:,:1]],axis=1) if tube else a
    v=np.r_[0,np.cumsum(np.linalg.norm(np.diff(c,axis=1),axis=2).mean(0))]
    u=x+w*u/u[-1]
    v=y+h*v/v[-1]
    faces=[]; uv=[]
    for i in range(len(u)-1):
        for j in range(len(v)-1):
            q=[(i,j),(i+1,j),(i+1,j+1),(i,j+1)]
            faces.append([r%n*m+t%m for r,t in q])
            uv.extend([(u[r]/1024,v[t]/1024) for r,t in q])
    me=bpy.data.meshes.new(name)
    me.from_pydata((a.reshape(-1,3)+[0,0,392])*.001,[],faces)
    me.uv_layers.new().data.foreach_set('uv',np.array(uv,dtype='f').ravel())
    o=bpy.data.objects.new(name,me)
    bpy.context.collection.objects.link(o)
    finish(o,name)
    return u,v

# Outer and aperture splines sampled together from brow to bridge.
half=[
(0,63,0,43),(18,63,17,44),(51,63,49,47),(97,62,94,47),
(125,60,120,45),(140,56,132,42),(151,49,139,37),(156,41,142,30),
(157,31,143,23),(157,-10,143,-8),(155,-22,141,-16),
(150,-32,136,-23),(142,-40,127,-30),(122,-52,111,-38),
(96,-63,92,-46),(78,-68,76,-50),(63,-69,64,-51),
(50,-67,53,-49),(41,-62,45,-43),(33,-53,37,-33),
(21,-35,26,-18),(14,-26,18,-10),(7,-21,9,-5),(0,-20,0,-3)]
path=np.array(half+ [(-a,b,-c,d) for a,b,c,d in half[-2:0:-1]])
path=np.roll(path,len(path)//2,axis=0)
def front(x):return -209+42*(x/157)**4
def seat(x):return -96-sqrt(76**2-max(abs(x)-96,0)**2)
def sweep(profile):
    rows=[]
    for a,b,c,d in path:
        row=[]
        for t,k in profile:
            x=a+t*(c-a)
            f=front(x)
            y=f+k if k>=0 else seat(x)+k
            row.append((x,y,b+t*(d-b)))
        rows.append(row)
    return rows
u,v=grid('Frame',sweep([(0,4),(.025,1.6),(.12,0),(.88,0),(.97,1.4),(1,3),
 (1,7),(.91,9),(1.21,-11),(.94,-9),(.18,-9),(.1,-11),(.1,13),(.02,11),(0,9)]),(6,6,1012,218))
grid('Foam',sweep([(.09,-9),(.2,-12),(1.19,-12),(1.49,-9),(1.52,-3),(1.33,-.25),(.22,-.25),(.09,-3)]),(6,236,1012,99))
# Shield follows the brow curvature, seated inside the retaining lip.
def edge(seq,x):
    return np.interp(x,[p[2] for p in seq],[p[3] for p in seq])
lens=[]
for x in sorted({s*p[2] for p in half for s in (-1,1)}|set(range(-140,141,10))|{-144,144}):
    lens.append([(x,front(x)+6,z) for z in (edge(half[:9],abs(x))+1,edge(half[9:][::-1],abs(x))-1)])
grid('Lens',lens[::-1],(6,562,421,196),False,False)

# Elastic follows the offset rounded square, with rolled selvages.
route=[(171,-122,1,0),(171,0,1,0)]
for j in range(13):
    t=j*pi/24
    route.append((96+75*cos(t),96+75*sin(t),cos(t),sin(t)))
route+= [(-x,y,-a,b) for x,y,a,b in route[::-1]]
strap=[]
for x,y,a,b in route:
    z=4+(y+122)*.062
    strap.append([(x+a*r,y+b*r,z+h) for r,h in [(3,-28),(3,28),(2,29),(0,29),(-1,28),(-1,-28),(0,-29),(2,-29)]])
grid('Strap',strap,(6,347,1012,202),False)

# Tapered side wings, three through slots and two rear slide adjusters.
pieces=[]
def block(x,y,z,w,l,h,r=1.3,tilt=0):
    bpy.ops.mesh.primitive_cube_add(size=1,location=(x,y,z+392))
    o=bpy.context.object
    o.dimensions=w,l,h
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    o.rotation_euler.z=tilt
    mod=o.modifiers.new('Fillet','BEVEL')
    mod.width=r;mod.segments=2
    bpy.ops.object.modifier_apply(modifier=mod.name)
    pieces.append(o)
for s in (-1,1):
    block(165*s,-144,4,12,56,78,3,-s*.36)
    block(174*s,-113,4,9,12,76,2)
    block(174*s,-96,4,8,8,74,2)
    for z in (-30,-7,15,38):block(174*s,-103,z,8,14,6,1)
    for y in (68,94):block(176*s,y,17,6,7,67,1.5)
    for z in (-14,48):block(174*s,81,z,10,27,6)
    block(175*s,81,17,5,6,58)
bpy.ops.object.select_all(action='DESELECT')
for o in pieces:o.select_set(True)
bpy.ops.object.join()
o=bpy.context.object
bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
for p in o.data.vertices:p.co*=.001
bpy.ops.object.mode_set(mode='EDIT')
bpy.ops.mesh.select_all(action='SELECT')
bpy.ops.uv.smart_project(angle_limit=.95,island_margin=.004)
bpy.ops.object.mode_set(mode='OBJECT')
for p in o.data.uv_layers.active.data:p.uv=(.43+.56*p.uv.x,.55+.44*p.uv.y)
finish(o,'Hardware')


# Atlas, in display RGB. Height gradients generate tangent-space normals.
Y,X=np.mgrid[:1024,:1024]
rng=np.random.default_rng(42)
noise=rng.normal(size=X.shape)
base=np.full(X.shape,42.)
rough=np.full(X.shape,148.)
height=noise*.017
foam=(Y>=230)&(Y<341)
base[foam]=27+noise[foam]*4
height[foam]=noise[foam]*.12
rough[foam]=221
web=(Y>=341)&(Y<556)
warp=np.sin(X*2.85+.65*np.cos(Y*1.6))
weft=np.cos(Y*2.25)*np.sin(X*1.42)
rib=np.cos(Y*.72)
thread=warp+weft+.6*rib
base[web]=34+5*thread[web]+noise[web]*1.6
height[web]=thread[web]*.095
rough[web]=196+thread[web]*8
glass=(Y>=556)&(X<435)
base[glass]=236
height[glass]=0
rough[glass]=31
# Tonal moulded maker's stamp. U runs towards the wearer's left.
letters=['0e11111111110e','00000f100e011e','08081e08080906','00001619080808','04000c0404040e','00001e11111111']
mask=np.zeros((7,36))
for i,glyph in enumerate(letters):
    for j,row in enumerate(bytes.fromhex(glyph)):
        for k in range(5):mask[j,6*i+k]=(row>>(4-k))&1
ix=np.floor((X-512)/1.32+18).astype(int)
iy=np.floor((Y-(v[2]+v[3])/2)/2.3+3.5).astype(int)
stamp=mask[iy.clip(0,6),ix.clip(0,35)]*((ix>=0)&(ix<36)&(iy>=0)&(iy<7))
base-=stamp*13
height+=stamp*.28
dy,dx=np.gradient(height)
N=np.stack([-dx,-dy,np.ones_like(dx)],2)
N/=np.linalg.norm(N,axis=2,keepdims=True)
rgb=base[:,:,None]+np.array([0,0,2])+noise[:,:,None]*.85
maps={}
images={}
(root/'textures_pbr').mkdir(exist_ok=True)
for key,data in [('BaseColor',rgb),('Normal',127.5*(N+1)),('Roughness',rough+noise*2),('Metalness',X*0)]:
    path='textures_pbr/'+item+'_'+key+'.png'
    maps[key]=path
    im=bpy.data.images.new(key,1024,1024,alpha=False)
    im.colorspace_settings.name='Non-Color'
    rgba=np.ones((1024,1024,4),'f')
    rgba[:,:,:3]=(data if data.ndim==3 else data[:,:,None]).clip(0,255)/255
    im.pixels.foreach_set(rgba.ravel())
    im.filepath_raw=str(root/path)
    im.file_format='PNG';im.save()
    images[key]=bpy.data.images.load(str(root/path))
    if key!='BaseColor':images[key].colorspace_settings.name='Non-Color'
for o in obs:
    mat=bpy.data.materials.new(o.name[5:])
    mat.use_nodes=True
    o.data.materials.append(mat)
    nodes=mat.node_tree.nodes; link=mat.node_tree.links.new
    bs=nodes.get('Principled BSDF')
    for key,socket in [('BaseColor','Base Color'),('Roughness','Roughness'),('Normal','Normal')]:
        tex=nodes.new('ShaderNodeTexImage');tex.image=images[key]
        pin=tex.outputs[0]
        if key=='Normal':
            nm=nodes.new('ShaderNodeNormalMap')
            link(pin,nm.inputs['Color']);pin=nm.outputs[0]
        link(pin,bs.inputs[socket])
    if o.name=='Head_Lens':
        bs.inputs['Alpha'].default_value=.023

    o.select_set(True)
(root/'pbr.json').write_text(json.dumps({o.name:maps for o in obs},indent=2))
file=str(root/(item+'.fbx'))
bpy.ops.export_scene.fbx(filepath=file,axis_forward='-Z',axis_up='Y',bake_space_transform=True,
    apply_unit_scale=False,global_scale=1/28,use_triangles=True,bake_anim=False,object_types={'MESH'},use_selection=True)
data,_=parse_fbx.parse(file)
def children(n,key):return [e for e in n.elems if e.id==key]
records=children(data,b'Objects')[0]
models={m.props[0]:m for m in children(records,b'Model')}
geo={m.props[0]:m for m in children(records,b'Geometry')}
meshes={}; points=[]; gaps=[]; charts=[]
for c in children(children(data,b'Connections')[0],b'C'):
    if c.props[1] not in geo:continue
    g=geo[c.props[1]];m=models[c.props[2]]
    name=m.props[1].split(b'\0')[0].decode()
    props={e.props[0]:e.props[4:] for e in children(children(m,b'Properties70')[0],b'P')}
    for k,val in [(b'Lcl Translation',0),(b'Lcl Rotation',0),(b'Lcl Scaling',1)]:
        assert np.allclose(props.get(k,[val]*3),val,atol=1e-6)
    a=np.array(children(g,b'Vertices')[0].props[0]).reshape(-1,3)*.28
    assert np.allclose(a,[(x,z,-y) for x,y,z in (p.co for p in bpy.data.objects[name].data.vertices)],atol=1e-6)
    idx=np.array(children(g,b'PolygonVertexIndex')[0].props[0]).reshape(-1,3)
    assert (idx[:,2]<0).all() and len(children(g,b'LayerElementUV'))==1
    idx[:,2]=~idx[:,2]
    layer=children(g,b'LayerElementUV')[0]
    uv=np.array(children(layer,b'UV')[0].props[0]).reshape(-1,2)
    charts.append(uv[np.array(children(layer,b'UVIndex')[0].props[0])].reshape(-1,3,2))
    r=a*[-1,1,-1]-[0,.392,0]
    points.extend(r*1000)
    meshes[name]=dict(part='Head',min=r.min(0).tolist(),max=r.max(0).tolist(),tris=len(idx))
    t=r[idx]*1000
    p=t.mean(1)
    d=p-p.clip(-96,96)
    d/=np.linalg.norm(d,axis=1)[:,None]
    gap=((t*d[:,None]).sum(2).min(1)-96*abs(d).sum(1)-72).min()
    bounds=(t*d[:,None]).sum(2).min(1)-96*abs(d).sum(1)-72
    for theta in np.linspace(.0,pi/2,91):
        axis=np.sign(p)*[cos(theta),0,sin(theta)]
        bounds=np.maximum(bounds,(t*axis[:,None]).sum(2).min(1)-96*abs(axis).sum(1)-72)
    gap=bounds.min()
    print(name,len(idx),gap,flush=True)
    gaps.append(gap)

assert len(meshes)==5 and min(gaps)>0
rig=dict(item=item,units='m',studM=.28,axes='roblox: +X character right, +Y up, +Z back (front -Z)',bodyCentres={'Head':[0,.392,0]},meshes=meshes)
(root/'rig.json').write_text(json.dumps(rig,indent=2))
# Strict positive-area triangle intersection by separating axes.
T=np.concatenate(charts)
assert len(T)<6000 and T.min()>=0 and T.max()<=1
lo=T.min(1);hi=T.max(1)
axes=(T-np.roll(T,1,1))[:,:,::-1]*[1,-1]
axes/=np.linalg.norm(axes,axis=2)[:,:,None]
for i,t in enumerate(T):
    j=np.where(((lo[:i]<hi[i])&(hi[:i]>lo[i])).all(1))[0]
    if not len(j):continue
    A=np.concatenate([np.broadcast_to(axes[i],axes[j].shape),axes[j]],1).transpose(0,2,1)
    l=t@A;r=T[j]@A
    assert ((np.minimum(l.max(1),r.max(1))-np.maximum(l.min(1),r.min(1))).min(1)<1e-9).all(),i
w,h,d=np.ptp(points,axis=0)
reach=-np.min(points,axis=0)[2]-168
report='# Ostrin Lowline verification\n\n| Measurement | mm | studs |\n|---|---:|---:|\n'
for k,val in [('Overall width',w),('Height',h),('Depth including strap',d),('Front projection',reach),('Minimum guaranteed head clearance',min(gaps))]:
    report+=f'| {k} | {val:.3f} | {val/280:.5f} |\n'
report+='\nFBX readback in neutral Head space. Every triangle clears a supporting plane of the 336 mm rounded cube (72 mm radius). Zero head intersections. Identity transforms, one UV set per mesh, zero positive-area UV overlaps across the atlas.\n\n| Mesh | Triangles |\n|---|---:|\n'
for k,m in meshes.items():report+=f"| {k} | {m['tris']} |\n"
(root/'CHECKS.md').write_text(report+f'| Total | {len(T)} |\n')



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
    block((0,0,.392),(.336,)*3,.072,(.91,.54,.36))
    block((0,0,0),(.56,.28,.448),.026,(.075,.095,.068))
    ink=bpy.data.materials.new('Face')
    ink.use_nodes=True
    ink.node_tree.nodes.get('Principled BSDF').inputs['Base Color'].default_value=(.024,.013,.012,1)
    def mark(x,z,w,h,ang=0):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=24,ring_count=12,location=(x,-.1682,.392+z))
        ob=bpy.context.object
        ob.scale=(w,.001,h)
        ob.rotation_euler.y=ang
        ob.data.materials.append(ink)
    for s in (-1,1):
        mark(s*.061,.012,.012,.014)
        block((s*.061,-.1686,.432),(.059,.002,.006),.0009,(.016,.009,.007))
    mark(0,-.085,.037,.0035)
def previews(root,obs,center,scale,detail,size=870):
    sc=bpy.context.scene
    sc.view_settings.exposure=-.87
    sc.render.engine='CYCLES'
    sc.cycles.samples=12
    sc.cycles.use_denoising=True
    sc.cycles.max_bounces=3
    sc.render.resolution_x=size
    sc.render.resolution_y=720
    sc.render.resolution_percentage=100
    sc.world=bpy.data.worlds.new('Studio')
    sc.world.color=(.029,.039,.061)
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
    for view,vec in [('closeup',detail[2]),('34',(.38,-1,.101)),('front',(0,-1,0)),('back',(0,1,0)),('left',(1,0,0))]:
        if view=='34':mannequin()
        target,cam.data.ortho_scale=detail[:2] if view=='closeup' else (center,scale)
        cam.location=Vector(target)+Vector(vec)*2
        aim(cam,target)
        sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
        bpy.ops.render.render(write_still=True)


previews(root,obs,(0,0,.395),.483,((0,-.021,.409),.495,(.48,-1,.48)))


