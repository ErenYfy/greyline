"""Kordava Z-12 Helmet. Construction coordinates in head-local mm."""
from pathlib import Path
import bpy,bmesh,json,sys
import numpy as np
from math import sin,cos,pi,sqrt
from mathutils import Vector
from io_scene_fbx import parse_fbx
root=Path(__file__).resolve().parent
item=root.name
bpy.ops.wm.read_factory_settings(use_empty=True)
groups={}
def surface(rows,closed=False,smooth=True):
    bm=groups.setdefault(group,bmesh.new())
    rings=[[bm.verts.new((x*.001,y*.001,(392+z)*.001)) for x,y,z in row] for row in rows]
    if not closed:
        for r in [rings[0],rings[-1]]:bm.faces.new(r)
    for a,b in zip(rings,rings[1:]+rings[:int(closed)]):
        for j in range(len(a)):
            bm.faces.new([a[j-1],a[j],b[j],b[j-1]]).smooth=smooth

N=72
def radial(i,w,n,elong=1.054):
    t=i*2*pi/N
    r=w/(abs(sin(t))**n+abs(cos(t))**n)**(1/n)
    return np.array([r*sin(t),-elong*r*cos(t),0])
Z=np.array([0,0,1.])
def edge(i):
    k=min(i,N-i)
    z=np.interp(k,[0,4,6,7,8,9,10,11,12,13,14,16,19,23,29,36],
                  [40,39,37,32,21,-4,-48,-80,-93,-99,-101,-99,-92,-77,-58,-51])
    p=radial(i,205,2.57)
    p[1]-=10*max(0,1-(k/9)**2)
    return p+Z*z
def unit(a):return a/np.linalg.norm(a)
def offset(i,d,h):
    p=edge(i)
    a=unit(p*[1,1,0])
    tangent=unit(edge((i+1)%N)-edge((i-1)%N))
    b=unit(np.cross(a,tangent))
    return p+d*a+h*b
def circle(w,n,z):
    return [radial(i,w,n)+Z*z for i in range(N)]
group='Shell'
outer=[(205,2.6,69),(203,2.65,96),(198,2.69,120),(190,2.72,143),
       (179,2.68,164),(164,2.6,183),(145,2.48,199),(123,2.36,212),
       (99,2.22,222),(72,2.21,229),(44,2.08,233),(18,2,235),(6,2,235.4)]
surface([circle(w,n,z) for w,n,z in [(62,2.4,209),(120,3,196),(157,2.86,172),(180,2.9,141),(190,2.8,103),(192,2.72,66)]]
    +[[offset(i,d,0)+Z*6 for i in range(N)] for d in (-10,0)]
    +[circle(*r) for r in outer])
group='Trim'
surface([[offset(i,d,h) for i in range(N)] for d,h in
         [(-11,13),(-12,10),(-12,1),(-10,-2),(0,-2),(4,1),(4,11),(2,14),(-3,14)]],True)
def turn(s,y,z,profile,n=20):
    surface([[(s*x,y+r*cos(j*2*pi/n),z+r*sin(j*2*pi/n)) for j in range(n)] for x,r in profile])
def slab(s,x,y,z,l,w,h,b=2,angle=0):
    def row(dx,e):
        u,v=w/2-e,h/2-e
        return [(s*(x+dx),y+a*cos(angle)-c*sin(angle),z+a*sin(angle)+c*cos(angle))
          for a,c in [(u-b,v),(-u+b,v),(-u,v-b),(-u,-v+b),(-u+b,-v),(u-b,-v),(u,-v+b),(u,v-b)]]
    surface([row(t,e) for t,e in [(-l/2,1),(1-l/2,0),(l/2-1,0),(l/2,1)]],smooth=False)
for s in [-1,1]:
    group='Hardware'
    turn(s,-65,12,[(197,22),(205,22),(207,20),(207.5,17)])
    turn(s,-65,12,[(207,14),(211,14),(212,11),(217,11),(218,10)])
    turn(s,-65,12,[(218,8),(221,8),(222,7)],6)
    turn(s,-65,12,[(222,4),(223,3)],12)
    for y,z in [(-90,28),(-42,32)]:
        turn(s,y,z,[(192,6),(203,6),(205,5),(206,3)],12)
    group='Harness'
    for path in [[(-92,0,192),(-96,-64,179),(-100,-118,175)],[(64,-30,193),(42,-81,178),(-70,-124,174),(-100,-127,174)]]:
        rows=[]
        for j,(y,z,x) in enumerate(path):
            a,b,_=path[max(0,j-1)]
            c,d,_=path[min(len(path)-1,j+1)]
            t=unit(np.array([0,d-b,a-c]))
            rows.append([np.array([s*(x+f),y,z])+t*w for w,f in [(-13,-2),(-13,2),(13,2),(13,-2)]])
        surface(rows,smooth=False)
    group='Clasps'
    slab(s,177,-100,-120,12,39,39,5,-.14)
    slab(s,184,-101,-120,5,29,23,3,-.14)
    slab(s,176,-53,-117,9,15,34,2,.36)
    group='Harness'
    slab(s,187,-101,-120,4,21,13,2,-.14)
# Centre span is straight across the front of the jaw.
def jaw(i,f,r):
    if abs(i)<=8:
        return (i*12,-96-r*cos(f-.43),-96+r*sin(f-.43))
    a=(abs(i)-8)*pi/16
    return (np.sign(i)*(96+r*cos(f-.43)*sin(a)),-96-r*cos(f-.43)*cos(a),-96+r*sin(f-.43))
surface([[jaw(i,f,r) for f,r in [(-.16,77),(-.16,82),(.16,82),(.16,77)]] for i in range(-16,17)],smooth=False)
group='Cup'
surface([[jaw(i,f*(1-.46*(abs(i)/7)**3),r) for f,r in [(-.36,82),(-.36,85),(-.32,88),(-.18,89),(.18,89),(.32,88),(.36,85),(.36,82)]] for i in range(-7,8)])
for sign in [-1,1]:
    surface([[jaw(i,sign*(.28+f)*(1-.46*(abs(i)/7)**3),r) for f,r in [(-.02,86),(-.02,89),(.02,90),(.02,86)]] for i in range(-7,8)])

obs=[]
for name,bm in groups.items():
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    bmesh.ops.triangulate(bm,faces=list(bm.faces))
    m=bpy.data.meshes.new('Head_'+name)
    bm.to_mesh(m)
    bm.free()
    o=bpy.data.objects.new(m.name,m)
    bpy.context.collection.objects.link(o)
    obs.append(o)
    o.select_set(True)
    bpy.context.view_layer.objects.active=o
counts={o.name:len(o.data.polygons) for o in obs}
print(counts,sum(counts.values()),flush=True)
assert sum(counts.values())<10000
bpy.ops.object.mode_set(mode='EDIT')
bpy.ops.mesh.select_all(action='SELECT')
bpy.ops.uv.smart_project(angle_limit=.85,island_margin=.002)
bpy.ops.uv.select_all(action='SELECT')
bpy.ops.uv.pack_islands(shape_method='CONVEX',margin_method='ADD',margin=.003,rotate_method='CARDINAL')
bpy.ops.object.mode_set(mode='OBJECT')
def uvcheck(uv):
    lo,hi=uv.min(1),uv.max(1)
    bins={}
    pairs=set()
    for i,(l,h) in enumerate(zip((lo*36).astype(int),(hi*36).astype(int))):
        for x in range(l[0],h[0]+1):
            for y in range(l[1],h[1]+1):
                cell=bins.setdefault((x,y),[])
                pairs.update((i,j) for j in cell)
                cell.append(i)
    p,q=np.array(list(pairs)).T
    k=(np.minimum(hi[p],hi[q])-np.maximum(lo[p],lo[q])>0).all(1)
    a,b=uv[p[k]],uv[q[k]]
    edges=np.diff(np.concatenate([a,a[:,:1]],1),axis=1)
    dirs=np.concatenate([edges,np.roll(b,-1,1)-b],1)[:,:,::-1]*[1,-1]
    A=a@dirs.transpose(0,2,1)
    B=b@dirs.transpose(0,2,1)
    bad=(np.minimum(A.max(1),B.max(1))-np.maximum(A.min(1),B.min(1))>1e-12).all(1)
    print('UV overlaps',bad.sum(),flush=True)
    assert not bad.any()
def fit(t):
    # Projected gradient in barycentric coordinates against rounded box core.
    a=t[:,0]
    e=t[:,1:]-a[:,None]
    step=1/np.square(e).sum((1,2))
    w=np.full((len(t),2),1/3)
    v=w
    for j in range(250):
        p=a+(v[:,:,None]*e).sum(1)
        delta=p-p.clip(-96,96)
        u=v-step[:,None]*(e*delta[:,None]).sum(2)
        x=((1+u[:,0]-u[:,1])/2).clip(0,1)
        u=np.where((u.clip(0).sum(1)>1)[:,None],np.c_[x,1-x],u.clip(0))
        v=u+(u-w)*j/(j+3)
        w=u
    p=a+(w[:,:,None]*e).sum(1)
    d=p-p.clip(-96,96)
    n=np.linalg.norm(d,axis=1)
    lower=n+((t-p[:,None])*d[:,None]).sum(2).min(1)/n
    print('gap',lower.min()-72,n.min()-72,t[n.argmin()],flush=True)
    assert lower.min()>72 and n.min()-lower.min()<.01
    return n.min()-72
uvs=[]
for o in obs:
    m=o.data
    uv=np.array([v.uv[:] for v in m.uv_layers.active.data]).reshape(-1,3,2)
    uvs.append(uv)
    t=np.array([v.co[:] for v in m.vertices])[np.array([p.vertices[:] for p in m.polygons])]*1000-[0,0,392]
    print(o.name)
    fit(t)
uvcheck(np.concatenate(uvs))

S=1024
mask=np.zeros((S,S),np.int32)
seam=np.zeros((S,S))
for k,arr in enumerate(uvs,1):
    m=obs[k-1].data
    points=np.array([v.co[:] for v in m.vertices])[np.array([p.vertices[:] for p in m.polygons])]*1000-[0,0,392]
    for tri,pos in zip(arr*S-.5,points):
        (x,y),(u,v)=np.floor([tri.min(0),tri.max(0)]).astype(int)
        Y,X=np.ogrid[y:v+1,x:u+1]
        d=np.array([(X-a)*(h-b)-(Y-b)*(g-a) for (a,b),(g,h) in zip(tri,np.roll(tri,1,0))])
        inside=(d>=0).all(0)|(d<=0).all(0)
        mask[y:v+1,x:u+1][inside]=k
        if k==1 and inside.any():
            A,B,C=(np.roll(d[ :,inside],1,0).T@pos/d[:,inside].sum(0)[:,None]).T
            arch=np.hypot(B+37,np.maximum(C+22,0)*.89)-130
            dist=np.minimum(abs(abs(A)-69),np.where(abs(A)>134,abs(arch),500))
            wave=np.sin(.78*(B+C))
            seam[y:v+1,x:u+1][inside]=-17*np.exp(-dist**2/3)+np.exp(-((dist-3)/1.7)**2)*(8+4*wave)+np.exp(-dist/12)*3*np.sin(.39*(B-C))
for _ in range(5):
    m=mask.copy()
    for axis in (0,1):
        for j in (-1,1):
            mask=np.where(mask,mask,np.roll(m,j,axis))
rng=np.random.default_rng(128)
Y,X=np.indices(mask.shape)
grain=rng.normal(size=mask.shape)
cloth=(mask==1)|(mask==4)
warp=2*pi*X/3.15+.22*grain
weft=2*pi*Y/3.62+.19*grain
weave=np.sin(warp)*np.sin(weft)
rgb=np.array([[30,31,34],[37,39,43],[19,20,22],[41,42,44],[29,30,33],[24,25,27],[26,27,30]])[mask]
rgb=rgb+seam[:,:,None]+(grain*np.where(cloth,3.8,1.3)+cloth*3*weave)[:,:,None]
rough=np.array([170,194,149,102,211,137,156])[mask]+grain*4+cloth*8*weave
metal=(mask==3)*205
n=rng.normal(size=(S,S,2))*np.where(cloth,9,2.4)[:,:,None]
n+=cloth[:,:,None]*14*np.stack([np.cos(warp)*np.sin(weft),np.cos(weft)*np.sin(warp)],2)
n-=np.stack(np.gradient(seam)[::-1],2)*2.6
normal=np.dstack([128+n,128+np.sqrt(127**2-(n**2).sum(2))])
paths={}
mat=bpy.data.materials.new('Kordava Z-12 Helmet')
mat.use_nodes=True
tree=mat.node_tree
shader=tree.nodes.get('Principled BSDF')
(root/'textures_pbr').mkdir(exist_ok=True)
for k,values,slot in [('BaseColor',rgb,'Base Color'),('Roughness',rough,'Roughness'),('Normal',normal,'Normal'),('Metalness',metal,'Metallic')]:
    paths[k]=f'textures_pbr/{item}_{k}.png'
    img=bpy.data.images.new(k,S,S,alpha=False)
    img.colorspace_settings.name='Non-Color'
    data=np.ones((S,S,4),np.float32)
    data[:,:,:3]=(values if values.ndim==3 else values[:,:,None]).clip(0,255)/255
    img.pixels.foreach_set(data.ravel())
    img.filepath_raw=str(root/paths[k])
    img.file_format='PNG'
    img.save()
    node=tree.nodes.new('ShaderNodeTexImage')
    node.image=bpy.data.images.load(img.filepath_raw,check_existing=False)
    if k!='BaseColor':node.image.colorspace_settings.name='Non-Color'
    out=node.outputs[0]
    if k=='Normal':
        nm=tree.nodes.new('ShaderNodeNormalMap')
        tree.links.new(out,nm.inputs['Color'])
        out=nm.outputs[0]
    tree.links.new(out,shader.inputs[slot])
for o in obs:o.data.materials.append(mat)
file=str(root/(item+'.fbx'))
bpy.ops.export_scene.fbx(filepath=file,axis_forward='-Z',axis_up='Y',bake_space_transform=True,
    apply_unit_scale=False,global_scale=1/28,use_triangles=True,bake_anim=False,path_mode='RELATIVE',use_selection=True)
def children(e,key):return [a for a in e.elems if a.id==key]
records=children(parse_fbx.parse(file)[0],b'Objects')[0]
rig=dict(item=item,units='m',studM=.28,axes='+X character right, +Y up, +Z back (front -Z)',bodyCentres=dict(Head=[0,.392,0]),meshes={})
gaps={}
pts=[]
atlas=[]
for model in children(records,b'Model'):
    for p in children(children(model,b'Properties70')[0],b'P'):
        if p.props[0].startswith(b'Lcl '):
            assert np.allclose(p.props[-3:],int(p.props[0]==b'Lcl Scaling'))
for geo in children(records,b'Geometry'):
    name=geo.props[1].split(b'\0')[0].decode().split('.')[0]
    v=np.array(children(geo,b'Vertices')[0].props[0]).reshape(-1,3)*280-[0,392,0]
    idx=np.array(children(geo,b'PolygonVertexIndex')[0].props[0]).reshape(-1,3)
    idx[:,2]=~idx[:,2]
    assert len(idx)==counts[name]
    gaps[name]=fit(v[idx])
    pts.append(v)
    if name=='Head_Trim':
        print('brow gap',v[(abs(v[:,0])<97)&(v[:,2]>180),1].min()-25,'rear',v[(abs(v[:,0])<1)&(v[:,2]<-180),1].min())
    rig['meshes'][name]=dict(part='Head',min=(v.min(0)/1000).tolist(),max=(v.max(0)/1000).tolist(),tris=len(idx))
    layer,=children(geo,b'LayerElementUV')
    atlas.append(np.array(children(layer,b'UV')[0].props[0]).reshape(-1,2)[children(layer,b'UVIndex')[0].props[0]].reshape(-1,3,2))
uvcheck(np.concatenate(atlas))
for key,val in [('rig',rig),('pbr',{o.name:paths for o in obs})]:
    (root/(key+'.json')).write_text(json.dumps(val,indent=2)+'\n')
v=np.concatenate(pts)
print('bounds',v.min(0),v.max(0),np.ptp(v,0),gaps,flush=True)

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
    for view,vec in [('closeup',detail[2]),('34',(.77,-1,.125)),('front',(0,-1,0)),('back',(0,1,0)),('left',(1,0,0))]:
        if view=='34':mannequin()
        target,cam.data.ortho_scale=detail[:2] if view=='closeup' else (center,scale)
        cam.location=Vector(target)+Vector(vec)*2
        aim(cam,target)
        if view=="34":cam.rotation_euler.rotate_axis("Z",.087)
        sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
        bpy.ops.render.render(write_still=True)

previews(root,obs,(0,0,.405),.613,((0,0,.43),.575,(.83,-1,.35)))


