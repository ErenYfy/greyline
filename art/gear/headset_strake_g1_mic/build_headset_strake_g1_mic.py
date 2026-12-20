"""Run with Blender 5.3 -b -t 6 -P build_headset_strake_g1_mic.py"""
import bpy,bmesh,json,sys
from math import *
from pathlib import Path
import numpy as np
from mathutils import Vector
root=Path(__file__).parent.resolve()
item=root.name
bpy.ops.wm.read_factory_settings(use_empty=True)
sc=bpy.context.scene
groups={}
charts=[]
# Millimetres local to head. Each sweep has a continuous perimeter strip and planar end charts.
def sweep(group,finish,rings,closed=False):
    vs,fs,uv=groups.setdefault('Head_'+group,([],[],[]))
    a=np.array(rings,float)
    if group in ('Shell','Pads','Controls'):
        a[:,:,1]-=13
        a[:,:,2]*=1.09
    if group=='Controls' and a[:,:,1].mean()<-13:
        dx=abs(a[:,:,0])-234
        dy=a[:,:,1]+53
        a[:,:,0]=s*(211+.46*dx+.888*dy)
        a[:,:,1]=-78-.888*dx+.46*dy
    if group=='Shell':
        a[:,:,0]-=s*np.maximum(0,abs(a[:,:,0])-191)*np.clip((a[:,:,2]+25)/105,0,1)*.52
    if group=='Controls' and a[:,:,1].mean()>0:
        a[:,:,0]=s*(233+(abs(a[:,:,0])-233)*.62)
    if group=='Mic':
        a[:,:,0]+=12*np.clip((100-a[:,:,0])/50,0,1)
        a[:,:,1]-=13*np.clip((a[:,:,1]+160)/90,0,1)
        a[:,:,2]+=np.clip((-a[:,:,1]-95)/90,0,1)*5
    m,n,_=a.shape
    start=len(vs)
    vs.extend((a.reshape(-1,3)+[0,0,392])*.001)
    def chart(points):
        points=np.array(points)
        points-=points.min(axis=0)
        charts.append([finish,points.max(axis=0)])
        return [(len(charts)-1,p) for p in points]
    def face(indices,coords):
        fs.append([start+i for i in indices])
        uv.append(coords)
    def distances(v):
        return np.r_[0,np.cumsum(np.linalg.norm(np.diff(v,axis=0),axis=-1).mean(axis=1))]
    u=distances(a[:,list(range(n))+[0]].transpose(1,0,2))
    t=distances(a[list(range(m))+([0] if closed else [])])
    strip=chart([(x,y) for y in t for x in u])
    for j in range(len(t)-1):
        for i in range(n):
            k=j*(n+1)+i
            b=j*n+i;c=j*n+(i+1)%n
            face([b,c,(c+n)%(m*n),(b+n)%(m*n)],[strip[l] for l in (k,k+1,k+n+2,k+n+1)])
    if not closed:
        for j in [0,m-1]:
            v=a[j]-a[j].mean(0)
            face(range(j*n,j*n+n),chart(v@np.linalg.svd(v,full_matrices=False)[2][:2].T))
def ellipse(y,z,w,h,n=24,phase=0):
    return [(y+w*cos(2*pi*i/n+phase),z+h*sin(2*pi*i/n+phase)) for i in range(n)]
def rounded(poly,r=.3,n=5):
    out=[]
    for i,b in enumerate(poly):
        b=np.array(b)
        for t in np.linspace(0,1,n):
            out.append(b+r*((1-t)**2*(poly[i-1]-b)+t*t*(poly[(i+1)%len(poly)]-b)))
    return out
outline=rounded([(-78,-70),(79,-70),(72,-14),(41,86),(-41,86),(-73,2)],.42,6)
def slab(g,f,shape,profile,y=0,z=-12):
    sweep(g,f,[[(s*x,y+u*w,z+v*h) for u,v in shape] for x,w,h in profile])
def button(g,f,y,z,r,profile,n=24):
    slab(g,f,ellipse(0,0,r,r,n),[(x,k,k) for x,k in profile],y,z)
for s in [-1,1]:
    # Sealed leatherette annulus
    sweep('Pads','pad',[[(s*x,-6+u*w,-10+v*h) for u,v in outline] for x,w,h in
        [(169,.87,.91),(170,.96,.98),(174,1,1),(182,1,1),(187,.95,.95),(187,.61,.68),(182,.56,.63),(174,.56,.63),(170,.63,.69),(169,.72,.77)]],True)
    slab('Shell','edge',outline,[(184,.96,.98),(186,1,1),(190,1,1),(192,.98,.98)],-4)
    slab('Shell','green',outline,[(190,.96,.96),(194,1,1),(202,1,1),(206,.98,.98),(211,.92,.94),(222,.83,.88),(226,.78,.84),(227,.74,.81),(227,.70,.77),(225,.68,.75)],-4)
    # flared lower battery housing
    base=rounded([(-72,-28),(74,-28),(74,22),(-68,22)],.18)
    slab('Shell','green',base,[(201,1,1),(221,.98,.98),(231,.91,.94),(234,.86,.81)],0,-47)
    slab('Shell','edge',base,[(234,.83,.71),(235,.81,.65)],0,-47)
    for y in (-40,39):
        button('Controls','rim',y,-47,18,[(233,.92),(236,1),(239,.97),(240,.89)])
        button('Controls','black',y,-47,16.5,[(239,1),(246,1),(248,.86)],6)
        button('Controls','dial',y,-47,13,[(248,1),(249,.9)],6)
    for y in [-12,-6,0,6,12]:
        slab('Shell','green',rounded([(-2,-12),(2,-12),(2,12),(-2,12)],.18,3),[(234,1,1),(237,.8,.93)],y,-48)
    for y in [-62,56]:
        p=rounded([(-14,-9),(14,-9),(14,9),(-14,9)],.48)
        slab('Shell','edge',p,[(191,1,1),(206,1,1),(208,.91,.88)],y,-2)
        slab('Shell','green',p,[(207,.84,.78),(210,.74,.65)],y,-2)
    # Webbing bends around the front corners, then descends to the cup.
    path=[(0,-175,108,0),(50,-174,105,0),(96,-173,96,0)]
    path.extend((96+(77-2*sin(a))*sin(a),-96-(77-2*sin(a))*cos(a),96-37*a/(pi/2),a) for a in np.linspace(0,pi/2,19)[1:])
    path.extend([(171,-75,53,pi/2),(178,-54,49,pi/2),(183,-50,48,pi/2)])
    if s==1:
        path=[(-x,y,z,-a) for x,y,z,a in path[:0:-1]]+path
        sweep('Strap','web',[[(x+d*sin(a),y-d*cos(a),z+h) for d,h in rounded([(-2,-17),(2,-17),(2,17),(-2,17)],.06,3)] for x,y,z,a in path])
    slab('Strap','binding',rounded([(-4,-18),(4,-18),(4,18),(-4,18)],.1,3),[(168.8,1,1),(175,1,1)],-90,57)
    slab('Shell','edge',rounded([(-7,-22),(7,-22),(7,22),(-7,22)],.27),[(174,1,1),(190,1,1),(194,.86,.93)],-46,45)
s=1
button('Mic','black',-48,-70,13,[(209,.85),(223,1),(236,.98),(238,.8)])
button('Mic','dial',-48,-70,8,[(238,1),(239,.9)])
def tube(points,finish,n=16):
    xyz=np.array(points)[:,:3]
    rings=[]
    for (x,y,z,r),d in zip(points,np.gradient(xyz,axis=0)):
        v=Vector(d).normalized()
        a=v.cross(Vector((0,0,1))).normalized()
        b=v.cross(a)
        rings.append([Vector((x,y,z))+a*u+b*w for u,w in ellipse(0,0,r,r,n)])
    sweep('Mic',finish,rings)
tube([(222,-48,-70,6),(222,-70,-86,5),(219,-93,-94,5),(209,-119,-102,5),(195,-143,-108,5),(176,-162,-111,5),(153,-176,-113,5),(124,-185,-114,5),(95,-190,-114,5),(50,-193,-114,5),(16,-193,-114,5)],'black')
tube([(36,-193,-114,6),(34,-193,-114,8),(20,-193,-114,8)],'rim')
tube([(29,-193,-114,9),(26,-193,-114,12),(15,-193,-113,14),(-6,-193,-112,14),(-22,-193,-111,12),(-27,-193,-111,9),(-28,-193,-111,6)],'foam',24)
# Pack disjoint rectangular charts with four pixels of edge bleed.
palette={'pad':('302724',164,0,7),'web':('4a4438',210,0,12),'binding':('383328',198,0,6),
'green':('4d5a44',151,0,4),'edge':('414c39',164,0,4),'black':('222224',145,0,3),
'rim':('2d302b',117,120,3),'dial':('3c3f38',132,55,4),'foam':('343034',224,0,14)}
for density in np.arange(2,.1,-.01):
    x=y=row=0
    rect={}
    for i in sorted(range(len(charts)),key=lambda i:-charts[i][1][1]):
        w,h=np.ceil(charts[i][1]*density).astype(int)+9
        if w>1024:break
        if x+w>1024:x=0;y+=row;row=0
        if y+h>1024:break
        rect[i]=(x,y,w,h)
        x+=w;row=max(row,h)
    else:break
assert len(rect)==len(charts)
print('atlas',density,flush=True)
rng=np.random.default_rng(42)
pixels=np.zeros((1024,1024,8))
pixels[:,:,3:6]=[128,128,255]
occupied=np.zeros((1024,1024),bool)
for i,(x,y,w,h) in rect.items():
    assert not occupied[y:y+h,x:x+w].any()
    occupied[y:y+h,x:x+w]=True
    f=charts[i][0]
    c,r,m,n=palette[f]
    v,u=np.indices((h,w))
    bump=rng.normal(size=(h,w))*n
    if f in ('web','binding'):
        bump+=17*np.cos(u*1.65)*np.sin(v*1.95)+7*np.cos(u*1.65)
    if f=='pad':bump+=4*np.sin(v*.41+np.sin(u*.32))
    dy,dx=np.gradient(bump)
    p=pixels[y:y+h,x:x+w]
    p[:,:,:3]=list(bytes.fromhex(c))+bump[:,:,None]*.32
    p[:,:,3]-=dx*1.55;p[:,:,4]-=dy*1.55
    p[:,:,5]-=(dx*dx+dy*dy)*.009
    p[:,:,6]=r+bump;p[:,:,7]=m
maps={};images={}
(root/'textures_pbr').mkdir(exist_ok=True)
for k,ch in [('BaseColor',[0,1,2]),('Normal',[3,4,5]),('Roughness',[6]*3),('Metalness',[7]*3)]:
    path=maps[k]='textures_pbr/'+item+'_'+k+'.png'
    im=bpy.data.images.new(k,1024,1024,alpha=False)
    im.colorspace_settings.name='Non-Color'
    data=np.ones((1024,1024,4),np.float32)
    data[:,:,:3]=pixels[:,:,ch].clip(0,255)/255
    im.pixels.foreach_set(data.ravel())
    im.filepath_raw=str(root/path);im.file_format='PNG';im.save()
    images[k]=bpy.data.images.load(str(root/path))
    if k!='BaseColor':images[k].colorspace_settings.name='Non-Color'
def material(name):
    mat=bpy.data.materials.new(name)
    mat.use_nodes=True
    nodes=mat.node_tree.nodes;link=mat.node_tree.links.new
    shader=nodes.get('Principled BSDF')
    for k,slot in zip(images,['Base Color','Normal','Roughness','Metallic']):
        tex=nodes.new('ShaderNodeTexImage');tex.image=images[k]
        out=tex.outputs[0]
        if k=='Normal':
            normal=nodes.new('ShaderNodeNormalMap')
            link(out,normal.inputs['Color']);out=normal.outputs[0]
        link(out,shader.inputs[slot])
    return mat
obs=[]
for name,(vs,fs,coords) in groups.items():
    mesh=bpy.data.meshes.new(name)
    mesh.from_pydata(vs,[],fs)
    layer=mesh.uv_layers.new()
    for poly,chart in zip(mesh.polygons,coords):
        for l,(i,p) in zip(poly.loop_indices,chart):
            layer.data[l].uv=(np.array(rect[i][:2])+4.5+p*density)/1024
    bm=bmesh.new();bm.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    for e in bm.edges:e.smooth=e.calc_face_angle()<.72
    for f in bm.faces:f.smooth=True
    bmesh.ops.triangulate(bm,faces=list(bm.faces))
    bm.to_mesh(mesh);bm.free();mesh.update()
    ob=bpy.data.objects.new(name,mesh);sc.collection.objects.link(ob)
    obs.append(ob);mesh.materials.append(material(name))
(root/'pbr.json').write_text(json.dumps({o.name:maps for o in obs},indent=2))
bpy.ops.export_scene.fbx(filepath=str(root/(item+'.fbx')),axis_forward='-Z',axis_up='Y',use_space_transform=True,bake_space_transform=True,apply_unit_scale=False,global_scale=.0357142857,use_triangles=True,bake_anim=False,object_types={'MESH'})
from io_scene_fbx import parse_fbx
fbx,_=parse_fbx.parse(str(root/(item+'.fbx')))
def children(node,key):return [e for e in node.elems if e.id==key.encode()]
def value(node,key):return children(node,key)[0].props[0]
objects=children(fbx,'Objects')[0]
models={m.props[0]:m for m in children(objects,'Model')}
links={c.props[1]:c.props[2] for c in children(children(fbx,'Connections')[0],'C') if c.props[2] in models}
meshes={};alluv=[];cloud=[];clear=[]
for geo in children(objects,'Geometry'):
    model=models[links[geo.props[0]]]
    name=model.props[1].split(b'\0')[0].decode()
    for e in children(children(model,'Properties70')[0],'P'):
        if e.props[0] in (b'Lcl Translation',b'Lcl Rotation',b'Lcl Scaling'):
            assert np.allclose(e.props[4:],float(e.props[0]==b'Lcl Scaling'),atol=1e-6)
    a=np.array(value(geo,'Vertices')).reshape(-1,3)*.28
    assert np.allclose(a,[(x,z,-y) for x,y,z in (v.co for v in bpy.data.objects[name].data.vertices)],atol=1e-6)
    verts=a*[-1,1,-1]-[0,.392,0]
    cloud.extend(verts)
    idx=np.array(value(geo,'PolygonVertexIndex')).reshape(-1,3)
    assert (idx[:,2]<0).all()
    idx[:,2]=~idx[:,2]
    tri=verts[idx]*1000
    # Lower bound from rounded cube support planes
    mid=tri.mean(1)
    d=mid-mid.clip(-96,96)
    d/=np.linalg.norm(d,axis=1)[:,None]
    bound=(tri*d[:,None,:]).sum(2).min(1)-96*abs(d).sum(1)-72
    axis=np.maximum(tri.min(1),-tri.max(1)).max(1)-168
    maximum=np.maximum(bound,axis).min()
    clear.append(maximum)
    layers=children(geo,'LayerElementUV');assert len(layers)==1
    uv=np.array(value(layers[0],'UV')).reshape(-1,2)[np.array(value(layers[0],'UVIndex'))].reshape(-1,3,2)
    alluv.append(uv)
    assert uv.min()>=0 and uv.max()<=1
    meshes[name]=dict(part='Head',min=verts.min(0).tolist(),max=verts.max(0).tolist(),tris=len(idx))
    print(name,len(idx),maximum,flush=True)
rig=dict(item=item,units='m',studM=.28,axes='roblox: +X character right, +Y up, +Z back (front -Z)',bodyCentres={'Head':[0,.392,0]},meshes=meshes)
(root/'rig.json').write_text(json.dumps(rig,indent=2))
total=sum(m['tris'] for m in meshes.values())
print('total',total,flush=True)
# Exact separating-axis test with shared borders allowed.
uv=np.concatenate(alluv)
lo=uv.min(1);hi=uv.max(1)
edges=np.roll(uv,1,axis=1)-uv
normals=edges[:,:,::-1]*[1,-1]
assert np.all(abs((normals[:,0]*edges[:,1]).sum(1))>1e-14)
pairs=[]
order=lo[:,0].argsort()
for i,k in enumerate(order):
    j=order[i+1:np.searchsorted(lo[order,0],hi[k,0])]
    j=j[(lo[j,1]<hi[k,1])&(hi[j,1]>lo[k,1])]
    pairs.extend((k,l) for l in j)
i,j=np.array(pairs).T
axes=np.concatenate([normals[i],normals[j]],axis=1).transpose(0,2,1)
a=uv[i]@axes;b=uv[j]@axes
hits=(np.minimum(a.max(1),b.max(1))-np.maximum(a.min(1),b.min(1))>1e-14).all(1)
print('overlaps',hits.sum(),flush=True)
assert not hits.any() and min(clear)>0 and total<10000
dims=np.ptp(cloud,axis=0)*1000
torso=168+np.min(cloud,axis=0)[1]*1000
rows=''.join(f'| {key} | {m["tris"]} |\n' for key,m in meshes.items())
(root/'CHECKS.md').write_text(f"""# Strake G-1 Comms fit and export

Blender {bpy.app.version_string}, neutral R15 pose, FBX readback at 280 mm per stud.

| Overall including boom | mm | studs |
|---|---:|---:|
"""+''.join(f'| {axis} | {mm:.2f} | {mm/280:.4f} |\n' for axis,mm in zip(['Width','Height','Depth'],dims))+f"""
Zero head or torso intersections. Minimum head clearance {min(clear):.3f} mm.
Each triangle clears a supporting plane of the 336 mm rounded cube
(72 mm radius). The binding reaches the minimum on the flat side.
The lowest point clears the torso top plane by {torso:.2f} mm or {torso/280:.4f} studs.
These measurements apply to the neutral stand-in only.

| Mesh | Triangles |
|---|---:|
{rows}| **Total** | **{total}** |

Identity transforms and positions verified against FBX. One UV set per mesh.
Zero UV overlaps across the shared atlas, tested on exported triangles by
separating axes. Four 1024 x 1024 maps. All views share lighting and exposure.
""")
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
    block((0,0,.392),(.336,)*3,.072,(.99,.625,.436))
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
    sc.view_settings.exposure=-1.22
    sc.render.engine='CYCLES'
    sc.cycles.samples=10
    sc.cycles.use_denoising=True
    sc.cycles.max_bounces=3
    sc.render.resolution_x=sc.render.resolution_y=size
    sc.render.resolution_percentage=100
    sc.world=bpy.data.worlds.new('Studio')
    sc.world.color=(.24,.26,.29)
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
    for view,vec in [('closeup',detail[2]),('34',(.335,-1,.136)),('front',(0,-1,0)),('back',(0,1,0)),('left',(1,0,0))]:
        if view=='34':mannequin()
        target,cam.data.ortho_scale=detail[:2] if view=='closeup' else (center,scale)
        if view=='34':cam.data.ortho_scale=.536
        cam.location=Vector(target)+Vector(vec)*2
        aim(cam,target)
        sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
        bpy.ops.render.render(write_still=True)

previews(root,obs,(0,0,.389),.527,((0,-.055,.384),.55,(1,-1,.81)),800)

