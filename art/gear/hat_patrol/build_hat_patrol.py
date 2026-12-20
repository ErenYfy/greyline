"""Patrol cap. Draft in millimetres around the head centre, +Z up."""
import bpy, json, sys
import numpy as np
from math import sin, cos, pi, sqrt
from pathlib import Path
from mathutils import Vector
from io_scene_fbx import parse_fbx

root=Path(__file__).resolve().parent
bpy.ops.wm.read_factory_settings(use_empty=True)
(root/'textures_pbr').mkdir(exist_ok=True)
V,F,U=[],[],[]
obs=[]
def vertex(x,y,z):
    V.append((x*.001,y*.001,.392+z*.001))
    return len(V)-1

def face(ids,uv,reverse=False):
    for tri in ([(0,1,2),(0,2,3)] if len(ids)==4 else [(0,1,2)]):
        if reverse: tri=tri[::-1]
        F.append(tuple(ids[i] for i in tri))
        U.extend(uv[i] for i in tri)

def finish(group):
    mesh=bpy.data.meshes.new('Head_'+group)
    mesh.from_pydata(V,[],F)
    mesh.update()
    mesh.uv_layers.new().data.foreach_set('uv',(np.array(U,dtype='f')/1024).ravel())
    for p in mesh.polygons:p.use_smooth=True
    obj=bpy.data.objects.new(mesh.name,mesh)
    bpy.context.collection.objects.link(obj)
    obs.append(obj)
    V.clear(); F.clear(); U.clear()

def strip(rows,ys,reverse=False):
    n=len(rows[0])
    for a,b,y,z in zip(rows,rows[1:],ys,ys[1:]):
        for i in range(n):
            j=(i+1)%n
            l,r=12+1000*i/n,12+1000*(i+1)/n
            face([a[i],a[j],b[j],b[i]],[(l,y),(r,y),(r,z),(l,z)],reverse)

# Eight straight spans and eight curved spans per quadrant.
def contour(i):
    q,k=divmod(i,16)
    t=max(0,k-8)*pi/16
    x,y=min(k,8)*24-96,-96
    for _ in range(q):x,y=-y,x
    return x,y,sin(t+q*pi/2),-cos(t+q*pi/2)

def ring(z,r,loft=0):
    row=[]
    for i in range(64):
        x,y,n,m=contour((i+32)%64)
        a=i*pi/32
        f=loft*(1.55*sin(11*a+z*.028)+.85*cos(17*a-z*.05)+1.2*sin(5*a))
        # The lower edge drops gently toward the nape.
        h=z-(y+m*r)*.036*max(0,(165-z)/120)-max(0,y+m*r+140)*.048*max(0,(168-z)/125)+loft*.75*sin(6*a)
        row.append(vertex(x+n*(r+f),y+m*(r+f),h))
    return row

outer=[(45,74),(43,75),(43,78),(45,79),(52,79,.22),(72,78,.32),
       (76,78,.2),(77,76,.2),(79,76,.3),(81,78,.45),(88,78,.8),
       (102,77,1),(123,76,1),(143,73,.9),(155,70,.8),(164,66,.65),
       (170,62,.55),(173,58,.38),(174,54,.25),(173,52,.16),(174,49,.15)]
rows=[ring(*p) for p in outer]
strip(rows,[12,14,17,19,26,46,50,52,54,57,64,78,98,118,130,139,145,151,155,157,160])
inner=[rows[0]]+[ring(*p) for p in [(76,74),(96,74),(121,72),(142,67),(155,63),(164,58),(169,53),(170,49)]]
strip(inner,[178,206,222,242,260,271,280,287,291],True)
for row,cx,rev,z in [(rows[-1],250,False,174),(inner[-1],774,True,170)]:
    def uv(i):
        x,y,_=V[i]
        return cx+x*1280,501+y*1280
    for s in [.94,.77,.48,.22]:
        nxt=[vertex(V[i][0]*1000*s,V[i][1]*1000*s,z+(1-s)*2+.75*s*sin(k*pi/8)) for k,i in enumerate(row)]
        for k in range(64):
            ids=[row[k-1],row[k],nxt[k],nxt[k-1]]
            face(ids,list(map(uv,ids)),rev)
        row=nxt
    c=vertex(0,0,z+2)
    for k in range(64):
        ids=[row[k-1],row[k],c]
        face(ids,list(map(uv,ids)),rev)
finish('Crown')

# Buckram bill with a bowed cross section and a cloth-bound edge.
edges=[]
for bottom in [False,True]:
    grid=[]
    for j in range(13):
        v=j/12
        line=[]
        for i in range(41):
            u=(i-20)/20
            x=u*(165+v*3-14*v**5)
            root_y=-96-sqrt(76**2-max(0,abs(165*u)-96)**2)
            y=root_y*(1-v)+v*(-251+17*u*u+29*u**8)
            z=58-4*u*u-v*(16+16*u*u)-4*bottom
            line.append(vertex(x,y,z))
        grid.append(line)
    def billuv(i,j):return (16+512*bottom+12*i,884-13*j)
    for j in range(12):
        for i in range(40):
            ij=[(i,j),(i+1,j),(i+1,j+1),(i,j+1)]
            face([grid[b][a] for a,b in ij],[billuv(*p) for p in ij],not bottom)
    edges.append(grid[0][::-1]+[l[0] for l in grid[1:-1]]+grid[-1]+[l[-1] for l in grid[-2:0:-1]])
strip(edges,[917,925],True)
finish('Visor')

# Print layers on a woven twill. Noise grids are bilinearly interpolated.
rng=np.random.default_rng(349)
y,x=np.mgrid[:1024,:1024].astype('f')+.5
def noise(w,h):
    a=rng.standard_normal((int(1024/h)+3,int(1024/w)+3)).astype('f')
    i,j=(x/w).astype(int),(y/h).astype(int)
    s,t=x/w-i,y/h-j
    return (a[j,i]*(1-s)+a[j,i+1]*s)*(1-t)+(a[j+1,i]*(1-s)+a[j+1,i+1]*s)*t
def field(k):
    return sum(weight*noise(k*w,k*h) for weight,w,h in [(1,64,32),(.47,27,15),(.23,12,7),(.12,5,3),(.055,2,2)])
def blend(a,b,t):return a+(np.array(b)-a)*np.clip(t,0,1)[...,None]
rgb=blend(np.array([77,82,64]),[112,100,75],field(1.7)*.55+.45)
for color,k,cut in [([64,77,64],1.32,-.06),([127,116,78],.98,1.03),([99,77,65],1.12,.68),([53,44,40],.64,1.26),([185,178,156],.54,1.61)]:
    rgb=blend(rgb,color,(field(k)-cut)*8+.5)
bill=(y>707)&(x<512)
rgb[bill]=blend(rgb[bill],[85,59,48],(field(.86)[bill]+.54)*.64)
rgb[bill]=blend(rgb[bill],[175,166,145],(field(.52)[bill]-1.51)*6)
grain=rng.normal(size=x.shape)
weave=np.sin(x*2.35+y*.68)*np.cos(y*2.5)+.6*np.cos((x-y)*1.45)
rip=(np.cos(x*.52)**28+np.cos(y*.52)**28)
height=.085*weave+.054*grain+.07*rip
rgb*= (1+.045*grain+.044*weave+.023*rip+.04*noise(4,4))[...,None]
def seam(d,s,mask=True):
    global height,rgb
    groove=np.exp(-d*d*.85)*mask
    thread=np.exp(-((abs(d)-3)**2)*1.75)*np.clip(1.4*np.cos(s*1.52)+.62,0,1)*mask
    height+=thread*.52-groove*.55
    rgb=blend(rgb*(1-.32*groove[...,None]),[164,149,113],thread*.65)
for h in (19,53,156):seam(y-h,x)
seam((x-74.5+125)%250-125,y,(y>54)&(y<155))
for d in [0,6,12,18]:
    seam(y-729-d,x,(y<866))
rgb[(y>170)&(y<301)]*=.72
gy,gx=np.gradient(height)
normal=np.stack([-gx,-gy,np.ones_like(gx)],axis=-1)
normal=.5+.5*normal/np.linalg.norm(normal,axis=2,keepdims=True)
paths={}
images={}
for channel,data in [('BaseColor',rgb/255),('Normal',normal),('Roughness',.79+.043*grain+.035*weave),('Metalness',x*0)]:
    path=paths[channel]='textures_pbr/hat_patrol_'+channel+'.png'
    img=bpy.data.images.new(channel,1024,1024,alpha=False)
    if channel!='BaseColor':img.colorspace_settings.name='Non-Color'
    rgba=np.ones((1024,1024,4),'f')
    rgba[:,:,:3]=np.clip(data if data.ndim==3 else data[...,None],0,1)
    img.pixels.foreach_set(rgba.ravel())
    img.filepath_raw=str(root/path)
    img.file_format='PNG'
    img.save()
    images[channel]=img
for ob in obs:
    mat=bpy.data.materials.new(ob.name[5:])
    mat.use_nodes=True
    ob.data.materials.append(mat)
    ob.select_set(True)
    tree=mat.node_tree
    shader=tree.nodes.get('Principled BSDF')
    for key,socket in zip(images,['Base Color','Normal','Roughness','Metallic']):
        tex=tree.nodes.new('ShaderNodeTexImage')
        tex.image=images[key]
        out=tex.outputs[0]
        if key=='Normal':
            node=tree.nodes.new('ShaderNodeNormalMap')
            tree.links.new(out,node.inputs['Color'])
            out=node.outputs[0]
        tree.links.new(out,shader.inputs[socket])
file=str(root/'hat_patrol.fbx')
bpy.ops.export_scene.fbx(filepath=file,axis_forward='-Z',axis_up='Y',bake_space_transform=True,
    apply_unit_scale=False,global_scale=1/28,use_triangles=True,bake_anim=False,object_types={'MESH'},use_selection=True)
def children(node,key):return [e for e in node.elems if e.id==key]
def one(node,key):return children(node,key)[0]
records=one(parse_fbx.parse(file)[0],b'Objects')
meshes={}
uvs=[]
triangles=[]
for model in children(records,b'Model'):
    props={p.props[0]:p.props[4:] for p in children(one(model,b'Properties70'),b'P')}
    for k,v in [(b'Lcl Translation',0),(b'Lcl Rotation',0),(b'Lcl Scaling',1)]:
        assert np.allclose(props.get(k,[v]*3),v,atol=1e-6)
for geo in children(records,b'Geometry'):
    name=geo.props[1].split(b'\0')[0].decode().split('.')[0]
    pts=np.array(one(geo,b'Vertices').props[0]).reshape(-1,3)*.28
    assert np.allclose(pts,[(x,z,-y) for x,y,z in (v.co for v in bpy.data.objects[name].data.vertices)],atol=1e-6)
    pts=pts*[-1,1,-1]-[0,.392,0]
    idx=np.array(one(geo,b'PolygonVertexIndex').props[0]).reshape(-1,3)
    assert (idx[:,2]<0).all()
    idx[:,2]=~idx[:,2]
    triangles.extend(pts[idx]*1000)
    meshes[name]=dict(part='Head',min=pts.min(0).tolist(),max=pts.max(0).tolist(),tris=len(idx))
    layer,=children(geo,b'LayerElementUV')
    coords=np.array(one(layer,b'UV').props[0]).reshape(-1,2)
    uvs.extend(coords[np.array(one(layer,b'UVIndex').props[0])].reshape(-1,3,2))
assert len(meshes)==2 and len(triangles)<8000
# Sweep atlas bounds then test all candidate pairs on six separating axes.
uv=np.array(uvs)*1024
lo,hi=uv.min(1),uv.max(1)
assert lo.min()>0 and hi.max()<1024
edges=np.roll(uv,1,1)-uv
assert (abs(np.linalg.det(edges[:,:2]))>1e-6).all()
pairs=[]
active=[]
for i in lo[:,0].argsort():
    active=[j for j in active if hi[j,0]>lo[i,0]]
    pairs.extend((i,j) for j in active if lo[j,1]<hi[i,1] and hi[j,1]>lo[i,1])
    active.append(i)
p=np.array(pairs)
axes=(edges[p].reshape(-1,6,2)[:,:,::-1]*[1,-1]).transpose(0,2,1)
a,b=[uv[i]@axes for i in p.T]
assert np.all(((a.max(1)<=b.min(1)+1e-8)|(b.max(1)<=a.min(1)+1e-8)).any(1))
# Minimise distance to inner cube on each triangle. A tangent plane
# bounds the whole triangle from below, samples bound it from above.
t=np.array(triangles)
def delta(p):return p-np.clip(p,-96,96)
def bounds(t,p):
    d=delta(p)
    n=np.linalg.norm(d,axis=1)
    return ((t-p[:,None])*(d/n[:,None])[:,None]).sum(2).min(1)+n-72,n-72
p=t.mean(1)
lower,upper=bounds(t,p)
best=upper.min()
for step in range(500):
    keep=lower<best-.0001
    if not keep.any():break
    t,p=t[keep],p[keep]
    d=delta(p)
    v=t[np.arange(len(t)),(t*d[:,None]).sum(2).argmin(1)]-p
    p+=v*np.clip(-(v*d).sum(1)/((v*v).sum(1)+1e-16),0,1)[:,None]
    lower,upper=bounds(t,p)
    best=min(best,upper.min())
gap=min(best-.0001,lower.min())
print('FIT',gap,best,meshes,flush=True)
assert gap>0
xyz=np.array(triangles).reshape(-1,3)
dims=np.ptp(xyz,axis=0)
rig=dict(item='hat_patrol',units='m',studM=.28,axes='roblox: +X character right, +Y up, +Z back (front -Z)',bodyCentres={'Head':[0,.392,0]},meshes=meshes)
for key,data in [('rig',rig),('pbr',{n:paths for n in meshes})]:
    (root/(key+'.json')).write_text(json.dumps(data,indent=2)+'\n')
checks='# Patrol Cap | FBX checks\n\n| Dimension | mm | studs |\n|---|---:|---:|\n'
for key,value in zip(['Width','Height','Depth','Above head','Gap above torso'],[*dims,xyz[:,1].max()-168,xyz[:,1].min()+193]):
    checks+=f'| {key} | {value:.3f} | {value/280:.5f} |\n'
checks+=f"""
Minimum head clearance between {np.floor(gap*10000)/10000:.4f} and {np.ceil(best*10000)/10000:.4f} mm. Zero intersections in neutral pose. Each exported triangle was checked against a 336 mm cube with 72 mm edge radius using supporting planes and closest-point samples. Torso top is 193 mm below Head centre.

| Mesh | Triangles |
|---|---:|
"""
for name,m in meshes.items():checks+=f"| {name} | {m['tris']} |\n"
(root/'CHECKS.md').write_text(checks+f"""| Total | {len(triangles)} |

FBX readback verified identity transforms, vertex positions and one UV set per mesh. Zero UV overlaps across both meshes by triangle separating-axis test. Four shared 1024 x 1024 maps.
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
    block((0,0,.392),(.336,)*3,.072,(.86,.57,.41))
    block((0,0,-.025),(.56,.28,.448),.026,(.075,.095,.068))
    block((0,0,.209),(.19,.19,.076),.032,(.86,.57,.41))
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
    for view,vec in [('closeup',detail[2]),('34',(.61,-1,.115)),('front',(0,-1,0)),('back',(0,1,0)),('left',(1,0,0))]:
        if view=='34':mannequin()
        target,cam.data.ortho_scale=detail[:2] if view=='closeup' else (center,scale)
        cam.location=Vector(target)+Vector(vec)*2
        if view=='34':
            cam.data.type='PERSP'
            cam.location=Vector(target)+Vector(vec)*1.28
            cam.data.lens=36*((cam.location-Vector(target)).length-.055)/scale
        else:cam.data.type='ORTHO'
        aim(cam,target)
        sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
        bpy.ops.render.render(write_still=True)


previews(root,obs,(0,-.037,.371),.472,((0,-.034,.499),.54,(.73,-1,.69)))



