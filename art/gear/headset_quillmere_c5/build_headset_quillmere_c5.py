"""Quillmere Comline V. Local design coordinates in mm, front -Y."""
from pathlib import Path
import bpy,bmesh,json,sys
import numpy as np
import OpenImageIO as oi
from math import pi,sin,cos
from mathutils import Vector
from io_scene_fbx import parse_fbx
root=Path(__file__).resolve().parent
item=root.name
bpy.ops.wm.read_factory_settings(use_empty=True)
groups={}
charts=[]
def chart(w,h,c):
    charts.append((w,h,c))
    return len(charts)-1

# Cross section lofts. Each mantle unfolds to a rectangular grid with
# monotone arc lengths. Planar ends use independent convex projections.
def loft(group,c,rows,loop=False):
    vs,fs,uv=groups.setdefault('Head_'+group,([],[],[]))
    r=np.array(rows,float)
    m,n,_=r.shape
    base=len(vs)
    vs.extend(r.reshape(-1,3))
    def lengths(d):
        return np.r_[0,np.cumsum(np.linalg.norm(d,axis=2).mean(axis=1))]
    u=lengths((np.roll(r,-1,1)-r).transpose(1,0,2))
    v=lengths(np.diff(np.vstack((r,r[:1])) if loop else r,axis=0))
    k=chart(u[-1],v[-1],c)
    def face(ids,coords,k,smooth=True):
        fs.append([base+i for i in ids])
        uv.append((k,np.array(coords),smooth))
    for j in range(len(v)-1):
        for i in range(n):
            ids=[(b%m)*n+a%n for a,b in [(i,j),(i+1,j),(i+1,j+1),(i,j+1)]]
            p=[(u[i],v[j]),(u[i+1],v[j]),(u[i+1],v[j+1]),(u[i],v[j+1])]
            for t in ((0,1,2),(0,2,3)):face([ids[l] for l in t],[p[l] for l in t],k)
    if loop:return
    for j in [0,m-1]:
        a=r[j]-r[j].mean(0)
        p=a@np.linalg.svd(a,full_matrices=False)[2][:2].T
        if c=='badge':p=a[:,1:]
        p-=p.min(0)
        k=chart(*p.max(0),'mark' if c=='badge' and j else c)
        for i in range(1,n-1):
            t=[0,i,i+1]
            face([j*n+l for l in t],p[t],k,False)

def tube(g,c,path,r,n=8):
    rows=[]
    for i,p in enumerate(path):
        t=(Vector(path[min(len(path)-1,i+1)])-Vector(path[max(0,i-1)])).normalized()
        if not i:b=t.orthogonal()
        a=b.cross(t).normalized()
        b=t.cross(a).normalized()
        rad=r[i] if isinstance(r,list) else r
        rows.append([Vector(p)+rad*(a*cos(w)+b*sin(w)) for w in np.arange(n)*2*pi/n])
    loft(g,c,rows)

def oval(s,x,y,z,w,h,n=24,egg=0,power=1):
    def f(a):return np.sign(a)*abs(a)**power
    return [(s*x,y+w*f(cos(a))*(1-egg*sin(a)),z+h*f(sin(a))) for a in np.arange(n)*2*pi/n]

for s in [-1,1]:
    def cup(g,c,profile,loop=False):
        loft(g,c,[oval(s,x,0,-34,w,h,28,.125,.88) for x,w,h in profile],loop)
    cup('Seals','vinyl',[(170,60,85),(169,53,78),(169,46,71),(173,41,66),(189,41,66),(194,48,74),(194,67,92),(190,70,95),(178,70,95),(173,67,92)],True)
    cup('Seals','liner',[(188,49,74),(195,50,75)])
    cup('Trim','edge',[(191,68,93),(193,71,96),(197,71,96),(199,68,93)])
    cup('Housing','shell',[(197,68,93),(201,70,95),(207,70,94),(212,68,92),(225,62,88),(232,58,83),(236,52,78),(238,43,69),(239,30,54)])
    def panel(g,c,y,z,w,h,profile,n=16,p=.4):
        loft(g,c,[oval(s,x,y,z,w*d,h*d,n,0,p) for x,d in profile])
    # Lower battery door, inset elastomer strip and end catches
    panel('Trim','edge',0,-78,63,18,[(211,.92),(223,1),(239,.94),(242,.85)])
    panel('Housing','shell',0,-78,61,15,[(225,1),(241,.96),(245,.85)])
    panel('Trim','rubber',0,-78,47,10,[(244,1),(246,.95)])
    for d in [-1,1]:
        panel('Trim','edge',d*51,-78,8,14,[(233,1),(244,.94),(247,.73)],12)
        panel('Trim','rubber',d*61,-49,14,18,[(205,1),(224,.99),(228,.8)],16,.95)
        panel('Housing','shell',d*61,-49,10,11,[(226,1),(231,.93)],12,1)
        panel('Hardware','steel',d*61,-49,4,4,[(231,1),(232,.87)],8,1)
        # Double return spring with sliding ferrule
        def rail(c,pts,r,g='Hardware'):
            tube(g,c,[(s*x,d*y,z) for x,y,z in pts],r)
        rail('wire',[(204,65,-49),(199,75,31),(196,74,45),(185,26,79),(182,20,89),(181,20,107)],2)
        rail('steel',[(181,19,104),(187,19,82),(190,15,76),(190,8,76),(186,6,82),(181,6,104)],1.9)
        rail('rubber',[(204,66,-49),(204,68,-45),(200,75,14),(199,75,20)], [6,5,4,4],'Trim')
        rail('edge',[(200,74,7),(199,75,9),(199,75,19),(199,75,21)],[4,6,6,4],'Trim')
        panel('Trim','edge',d*69,-46,8,12,[(196,.82),(206,1),(211,.8)],12,.65)
    panel('Trim','edge',0,91,26,10,[(172,.85),(180,1),(185,.92)],12)
    if s==1:
        panel('Housing','badge',0,13,16,11,[(237,1),(239.7,.98),(240,.91)],16,.58)
    for y in [-12,12]:
        panel('Trim','edge',y,-37,3,4,[(238,1),(240,.86)],8,1)
    # strain relief and communication cable
    tube('Trim','rubber',[(s*x,y,z) for x,y,z in [(180,23,100),(184,33,81),(192,47,70),(198,55,53),(200,54,35),(201,42,19)]],3)
# Padded arch with rolled binding
half=[(0,202),(36,200),(65,195),(86,186),(96,183)]+[(96+79*sin(t),96+79*cos(t)+8*cos(t)**4-10*sin(t)*cos(t)**3) for t in np.linspace(.16,pi/2,10)]
path=[(-x,z) for x,z in half[:0:-1]]+half
def arch(y,d):
    row=[]
    for i,(x,z) in enumerate(path):
        a,b=path[max(i-1,0)]
        e,f=path[min(i+1,len(path)-1)]
        l=np.hypot(e-a,f-b)
        row.append((x+d*(b-f)/l,y,z+d*(e-a)/l))
    return row
loft('Band','cloth',list(zip(*(arch(y,d) for y,d in [(-23,-2),(-21,-5),(21,-5),(23,-2),(23,5),(21,8),(13,10),(-13,10),(-21,8),(-23,5)]))))
for d in [-1,1]:
    tube('Band','binding',arch(d*22,5),2.6)
# Soft underside follows the head across the crown.
pad=[]
for i in range(3,len(path)-3):
    x,z=path[i]
    floor=170 if abs(x)<=96 else 96+np.sqrt(max(0,74**2-(abs(x)-96)**2))
    if abs(x)>110:continue
    pad.append([(x,y,h) for y,h in [(-17,z),(-19,z-4),(-18,floor+4),(-14,floor),(14,floor),(18,floor+4),(19,z-4),(17,z)]])
loft('Band','vinyl',pad)
# Left swivel, gooseneck, socket, windscreen
tube('Trim','edge',[(209,-63,-64),(214,-74,-74),(218,-79,-82)],[14,14,10],16)
boom=[(218,-78,-81),(215,-99,-86),(199,-128,-91),(176,-151,-96),(150,-173,-108),(111,-190,-118),(77,-197,-120),(46,-197,-120)]
tube('Trim','rubber',boom,4.7,12)
tube('Trim','edge',boom[:2],[8,6],12)
tube('Trim','edge',[(x+20,-197,-120) for x in [46,44,40,31,29]],[6,14,16,16,13],16)
tube('Foam','foam',[(x+20,-197,-120) for x in [33,30,23,13,6,2]],[11,15,18,18,15,9],20)
print('counts',[(k,len(v[1])) for k,v in groups.items()],flush=True)
# Pack padded charts by decreasing height.
def pack(scale):
    layout={}
    shelves=[]
    for i in sorted(range(len(charts)),key=lambda i:-min(charts[i][:2])):
        w,h,c=charts[i]
        a,b=[max(3,int(np.ceil(scale*l)))+6 for l in sorted((w,h),reverse=True)]
        if a>1024:return
        for shelf in shelves:
            if shelf[0]+a<=1024:break
        else:
            shelf=[0,sum(t[2] for t in shelves),b]
            if shelf[1]+b>1024:return
            shelves.append(shelf)
        layout[i]=(shelf[0],shelf[1],a,b,w<h)
        shelf[0]+=a
    return layout
for scale in np.arange(2,.1,-.01):
    layout=pack(scale)
    if layout:break
print('scale',scale,flush=True)
colors={'shell':'2a2b2d','edge':'202124','rubber':'191a1d','vinyl':'202023','foam':'242326','wire':'65666b','steel':'858589','cloth':'29292c','binding':'1c1c20','badge':'303135','mark':'303135','liner':'111114'}
maps=np.zeros((1024,1024,8),np.float32)
maps[:]=[34,34,36,128,128,255,170,0]
rng=np.random.default_rng(1284)
occupied=np.zeros((1024,1024),bool)
for i,(x,y,a,b,rot) in layout.items():
    w,h,c=charts[i]
    assert not occupied[y:y+b,x:x+a].any()
    occupied[y:y+b,x:x+a]=True
    v,u=np.mgrid[:b,:a]
    u=(u-2.5)/(a-6)
    v=(v-2.5)/(b-6)
    if rot:u,v=v,u
    m=maps[y:y+b,x:x+a]
    noise=rng.normal(size=u.shape)
    metal=c in ('wire','steel')
    amp={'foam':10,'cloth':5,'vinyl':3,'liner':6}.get(c,1.65)
    height=noise*amp
    if c=='cloth':
        weave=np.sin(u*w*2.7)*np.sin(v*h*2.6)
        height+=weave*6-18*((abs(u-.5)>.26)&(abs(u-.5)<.28)&((v*h)%6<4))
    if c=='mark':
        X=(u-.5)*w
        Y=(v-.5)*h
        q=(abs(np.hypot(X,Y)-5.9)<1.55)|((abs(Y+X)<2)&(X>1)&(X<9))
        height+=q*39
    m[:,:,:3]=np.array(list(bytes.fromhex(colors[c])))+height[:,:,None]
    dv,du=np.gradient(height)
    normals=np.stack([-du,-dv,np.full_like(du,48)],axis=-1)
    m[:,:,3:6]=128+127*normals/np.linalg.norm(normals,axis=-1,keepdims=True)
    m[:,:,6]={'vinyl':131,'cloth':210,'foam':234,'wire':99,'steel':86,'rubber':184}.get(c,160)+height*.98
    m[:,:,7]=255 if metal else 0
tex=root/'textures_pbr'
tex.mkdir(exist_ok=True)
files={}
images={}
for k,start,end in [('BaseColor',0,3),('Normal',3,6),('Roughness',6,7),('Metalness',7,8)]:
    f=tex/(item+'_'+k+'.png')
    files[k]=f.relative_to(root).as_posix()
    out=oi.ImageOutput.create(str(f))
    out.open(str(f),oi.ImageSpec(1024,1024,end-start,oi.UINT8))
    assert out.write_image(np.ascontiguousarray(maps[::-1,:,start:end].clip(0,255).round().astype('uint8')))
    out.close()
    images[k]=bpy.data.images.load(str(f))
    if k!='BaseColor':images[k].colorspace_settings.name='Non-Color'
obs=[]
for name,(vs,fs,tags) in groups.items():
    mesh=bpy.data.meshes.new(name)
    mesh.from_pydata(np.array(vs)*.001+[0,0,.392],[],fs)
    layer=mesh.uv_layers.new()
    for face,(k,p,smooth) in zip(mesh.polygons,tags):
        face.use_smooth=smooth
        x,y,a,b,rot=layout[k]
        p=p/charts[k][:2]
        if rot:p=p[:,::-1]
        for j,t in zip(face.loop_indices,(p*[a-6,b-6]+[x+3,y+3])/1024):layer.data[j].uv=t
    bm=bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    bm.to_mesh(mesh)
    bm.free()
    ob=bpy.data.objects.new(name,mesh)
    bpy.context.collection.objects.link(ob)
    obs.append(ob)
    mat=bpy.data.materials.new(name)
    mat.use_nodes=True
    nodes=mat.node_tree.nodes
    link=mat.node_tree.links.new
    for i,(k,target) in enumerate(zip(images,['Base Color','Normal','Roughness','Metallic'])):
        node=nodes.new('ShaderNodeTexImage')
        node.image=images[k]
        node.location=(-800,400-300*i)
        socket=node.outputs[0]
        if k=='Normal':
            nm=nodes.new('ShaderNodeNormalMap')
            nm.location=(-470,60)
            link(socket,nm.inputs['Color'])
            socket=nm.outputs[0]
        link(socket,nodes['Principled BSDF'].inputs[target])
    mesh.materials.append(mat)
    ob.select_set(True)
fbx=str(root/(item+'.fbx'))
bpy.ops.export_scene.fbx(filepath=fbx,axis_forward='-Z',axis_up='Y',bake_space_transform=True,apply_unit_scale=False,global_scale=1/28,use_triangles=True,bake_anim=False,use_selection=True,path_mode='RELATIVE')
def children(e,key):return [t for t in e.elems if t.id==key]
tree=parse_fbx.parse(fbx)[0]
objects=children(tree,b'Objects')[0]
links={p.props[1]:p.props[2] for p in children(children(tree,b'Connections')[0],b'C') if p.props[0]==b'OO'}
models={e.props[0]:e for e in children(objects,b'Model')}
rig=dict(item=item,units='m',studM=.28,axes='roblox: +X character right, +Y up, +Z back (front -Z)',bodyCentres={'Head':[0,.392,0]},meshes={})
allv=[]
lower=[]
upper=[]
atlas=[]
for geo in children(objects,b'Geometry'):
    model=models[links[geo.props[0]]]
    name=model.props[1].split(b'\0')[0].decode()
    for prop in children(children(model,b'Properties70')[0],b'P'):
        if prop.props[0] in [b'Lcl Translation',b'Lcl Rotation',b'Lcl Scaling']:
            assert np.allclose(prop.props[4:],float(prop.props[0]==b'Lcl Scaling'))
    assert len(children(geo,b'LayerElementUV'))==1
    layer=children(geo,b'LayerElementUV')[0]
    coords=np.array(children(layer,b'UV')[0].props[0]).reshape(-1,2)
    atlas.extend(coords[np.array(children(layer,b'UVIndex')[0].props[0]).reshape(-1,3)])
    v=np.array(children(geo,b'Vertices')[0].props[0]).reshape(-1,3)*280-[0,392,0]
    allv.extend(v)
    ix=np.array(children(geo,b'PolygonVertexIndex')[0].props[0]).reshape(-1,3)
    ix[:,2]=~ix[:,2]
    rig['meshes'][name]=dict(part='Head',min=(v.min(0)/1000).tolist(),max=(v.max(0)/1000).tolist(),tris=len(ix))
    # Supporting plane lower bound at each triangle's centroid
    t=v[ix]
    p=t.mean(1)
    d=np.sign(p)*np.maximum(abs(p)-96,0)
    n=d/np.linalg.norm(d,axis=1)[:,None]
    gap=(t*n[:,None]).sum(2).min(1)-96*abs(n).sum(1)-72
    gap=np.maximum(gap,np.maximum(t.min(1),-t.max(1)).max(1)-168)
    lower.append(gap.min())
    upper.append(np.linalg.norm(np.maximum(abs(v)-96,0),axis=1).min()-72)
    print(name,len(ix),gap.min(),flush=True)
# Separating-axis tests on the actual FBX UV triangles, allowing shared edges.
atlas=np.array(atlas)
lo,hi=atlas.min(1),atlas.max(1)
assert lo.min()>0 and hi.max()<1
pairs=[]
for i in range(len(atlas)):
    ids=np.where((lo[:i,0]<hi[i,0])&(hi[:i,0]>lo[i,0])&(lo[:i,1]<hi[i,1])&(hi[:i,1]>lo[i,1]))[0]
    pairs.extend((i,j) for j in ids)
A,B=atlas[np.array(pairs).T]
axes=np.concatenate([np.roll(q,1,1)-q for q in (A,B)],axis=1)[:,:,::-1]*[1,-1]
pa,pb=[q@axes.transpose(0,2,1) for q in (A,B)]
assert not np.any((np.minimum(pa.max(1),pb.max(1))-np.maximum(pa.min(1),pb.min(1))>1e-13).all(1))
dims=np.ptp(allv,axis=0)
count=sum(t['tris'] for t in rig['meshes'].values())
print(dims,count,min(lower),min(upper),flush=True)
assert count<10000 and min(lower)>0
for k,data in [('pbr',{o.name:files for o in obs}),('rig',rig)]:
    (root/(k+'.json')).write_text(json.dumps(data,indent=2)+'\n')
checks='# Quillmere Comline V fit checks\n\nFBX bounds relative to Head at 280 mm per stud.\n\n|Dimension|mm|studs|\n|---|---:|---:|\n'
for k,d in zip(['Width','Height','Depth','Minimum head clearance'],[*dims,min(lower)]):
    checks+=f'|{k}|{d:.3f}|{d/280:.5f}|\n'
checks+=f'\nZero intersections with the 336 mm rounded cube (72 mm radius). Triangle supporting planes bound the minimum from below. Closest vertex {min(upper):.4f} mm. Torso top clearance {min(np.array(allv)[:,1])+168:.3f} mm.\n\n|Mesh|Triangles|\n|---|---:|\n'
for name,t in rig['meshes'].items():checks+=f"|{name}|{t['tris']}|\n"
checks+=f'|Total|{count}|\n\nIdentity transforms. One UV set per mesh. Zero overlaps across the atlas (FBX triangle separating-axis test). Disjoint padded chart rectangles with monotone strip grids and convex end fans.\n'
(root/'CHECKS.md').write_text(checks)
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
    for view,vec in [('closeup',detail[2]),('34',(.46,-1,.125)),('front',(0,-1,0)),('back',(0,1,0)),('left',(1,0,0))]:
        if view=='34':mannequin()
        if '--test' in sys.argv and view!='34':continue
        target,cam.data.ortho_scale=detail[:2] if view=='closeup' else (center,scale)
        cam.location=Vector(target)+Vector(vec)*2
        aim(cam,target)
        sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
        bpy.ops.render.render(write_still=True)

previews(root,obs,(0,0,.398),.532,((0,-.038,.419),.568,(.84,-1,.55)))





