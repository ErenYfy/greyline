"""Boonie hat. Modelling coordinates in mm, head centred."""
import bpy,numpy as np,json,sys
from pathlib import Path
from math import *
from mathutils import Vector
from io_scene_fbx import parse_fbx
root=Path(__file__).resolve().parent
item='hat_boonie'
bpy.ops.wm.read_factory_settings(use_empty=True)
groups={}
def face(g,pts,uv):
    v,f,u=groups.setdefault(g,({},[],[]))
    f.append([v.setdefault(tuple(round(a,5) for a in p),len(v)) for p in pts])
    u.extend(uv)
def strip(g,rows,rect,rev=False,levels=None):
    x,y,w,h=rect
    n=len(rows[0])
    for j in range(len(rows)-1):
        for i in range(n):
            ij=[(i,j),(i+1,j),(i+1,j+1),(i,j+1)][::(-1 if rev else 1)]
            face(g,[rows[b][a%n] for a,b in ij],[(x+w*a/n,y+h*(levels[b] if levels else b/(len(rows)-1))) for a,b in ij])
N=64
angles=[tau*i/N for i in range(N)]
C='Canvas'
# Radial intersection with the straight panels and circular corners
def panel(t,r,c):
    a,b=sin(t),-cos(t)
    h=max(abs(a),abs(b))
    d=r/h
    if d*min(abs(a),abs(b))>c:
        p=c*(abs(a)+abs(b))
        d=p+sqrt(p*p-2*c*c+(r-c)**2)
    return a*d,b*d
def cloth(t,z,r,c,amp):
    fold=1.65*sin(10*t+.035*z)+1.2*sin(17*t-.041*z)+.8*cos(7*t+.08*z)
    lift=2*sin(4*t+.45)+1.25*cos(9*t)+.85*sin(13*t+.04*z)
    x,y=panel(t,r+amp*fold,c)
    return x,y,z+amp*lift
def rings(section):
    return [[cloth(t,*row) for t in angles] for row in section]
# Turned lower seam, compression above tape, gathered sides and top piping
wall=rings([(51,184,80,1),(57,180,83,.9),(65,177,86,.5),(93,175,88,.45),
            (99,177,88,.85),(102,178,88,.9),(104,175,89,1),
            (111,174,90,1.35),(118,171,91,1.3),(130,172,90,.95),
            (137,167,89,.85),(149,157,90,1),(154,152,91,1),
            (156,154,90,.9),(158,150,90,.9),(160,143,90,.85),(173,126,78,.65)])
strip(C,[r[32:]+r[:32] for r in wall],(5,5,1014,144),
      levels=[0,.05,.11,.32,.36,.38,.4,.45,.5,.59,.64,.73,.77,.79,.81,.84,1])
def cap(rows,center,scale,origin,inside=False):
    for j,row in enumerate(rows):
        for i in range(N):
            ps=[row[i-1],row[i]]+([rows[j+1][i],rows[j+1][i-1]] if j+1<len(rows) else [center])
            if inside:ps.reverse()
            face(C,ps,[(origin[0]+x*scale,origin[1]+y*scale) for x,y,z in ps])
cap([wall[-1]]+rings([(180,106,65,.75),(185,77,39,.9),(188,40,18,.5)]),(1,-4,189),1.27,(171,851))
# Bias-bound brim. The outer edge rolls up independently of the crown.
def edge(i,a,d):
    t=angles[i]
    x,y,z=wall[0][i]
    X,Y=panel(t,262+3*cos(5*t-.3),75)
    wave=-14*cos(5*t+.3)+6*sin(8*t-.5)+4*cos(11*t)+6*cos(t)-14*exp(-10*(1-cos(t+.97)))+13*exp(-10*(1-cos(t-2.27)))-8*exp(-16*(1-cos(t-1.29)))
    return (x+a*(X-x),y+a*(Y-y),z-14*a+wave*a**1.6+6*a**6+d)
section=[(0,0),(.21,-1),(.48,-1),(.72,0),(.9,0),(.94,1),(1,0),(1.004,-2),(1,-5),(.93,-5),(.72,-5),(.48,-6),(.21,-6),(0,-5)]
br=[[edge(i,*row) for i in range(N)] for row in section]
for j,(lo,hi) in enumerate([(0,7),(7,13)]):
    for s in range(2):
        for k in range(hi-lo):
            for i in range(32):
                order=[(i,k),(i,k+1),(i+1,k+1),(i+1,k)]
                face(C,[br[m+lo][(l+32*s-16)%64] for l,m in order],[(5+l*1014/32,160+129*(s+2*j)+m*118/(hi-lo)) for l,m in order])
lining=[br[-1]]+rings([(52,177,87,.4),(95,172,94,.25),(130,165,96,.2),(150,150,96,.2),(165,129,96,.15),(171,106,90,.1)])
cap(lining,(0,0,174),.29,(891,963),True)
band=rings([(64,176,86,.42),(63,182,86,.42),(65,185,86,.42),(91,182,86,.42),(93,180,86,.42),(92,175,86,.42),(64,176,86,.42)])
strip('Webbing',band,(352,686,665,65),levels=[0,.11,.17,.81,.87,.97,1])
def revolve(g,o,A,B,pr,n,rect):
    A,B=Vector(A),Vector(B)
    D=A.cross(B)
    strip(g,[[Vector(o)+D*z+r*(A*cos(t*tau/n)+B*sin(t*tau/n)) for t in range(n)] for r,z in pr],rect)
for j in range(4):
    s=(-1,1)[j//2]
    y=(-1,1)[j%2]*72
    A=(0,s,0)
    B=(-.22*s,0,.975)
    o=(s*174,y,129)
    revolve('Eyelets',o,A,B,[(12,-5),(12,2),(11,4),(9,4),(8,2),(8,-2)],16,(355+j*164,763,150,42))
    revolve('Mesh',o,A,B,[(8.6,2.1),(.12,2.1)],16,(355+j*164,816,150,32))
def tube(name,path,r,n,rect):
    path=list(map(Vector,path))
    rings=[]
    B=Vector((0,1,0))
    for i,p in enumerate(path):
        D=(path[min(len(path)-1,i+1)]-path[max(i-1,0)]).normalized()
        A=B.cross(D).normalized()
        B=D.cross(A)
        rings.append([p+r*(A*cos(t*tau/n)+B*sin(t*tau/n)) for t in range(n)])
    strip(name,rings,rect)
side=[(178,-51,70),(182,-51,49),(181,-57,20),(178,-68,-15),(175,-87,-51),(174,-109,-83),(166,-126,-109),(150,-144,-130),(126,-155,-145),(91,-160,-157),(62,-162,-165),(33,-164,-171)]
tube('Cord',[(-x,y,z) for x,y,z in side]+[(0,-166,-175)]+side[::-1],2.65,8,(355,860,654,38))
revolve('Lock',(0,-166,-178),(1,0,0),(0,1,0),[(.1,-6),(10,-6),(13,-4),(13,4),(10,6),(.1,6)],16,(355,911,205,98))
tube('Cord',[(-4,-166,-180),(-6,-167,-192),(-4,-167,-198),(0,-167,-200),(4,-167,-198),(6,-167,-192),(4,-166,-180)],1.65,7,(574,912,183,91))

# Fabric atlas, in pixel coordinates from lower left
Y,X=np.mgrid[:1024,:1024]+.5
rng=np.random.default_rng(42)
def noise(s):
    x,y=X/(s*1.52),Y/(s*.92)
    a,b=x.astype(int),y.astype(int)
    q=rng.normal(size=(b.max()+2,a.max()+2))
    x-=a;y-=b
    x=x*x*(3-2*x);y=y*y*(3-2*y)
    return ((1-x)*q[b,a]+x*q[b,a+1])*(1-y)+((1-x)*q[b+1,a]+x*q[b+1,a+1])*y
def rgb(h):return np.array(list(bytes.fromhex(h)))/255
def field(s):return noise(s)+.43*noise(s*.43)+.19*noise(s*.15)+.09*noise(3)
def mix(a,b,v):return a+(b-a)*np.clip(v,0,1)[:,:,None]
base=mix(rgb('657047'),rgb('ab9668'),.52+field(92)*.55)
for col,s,t in [('607949',55,.04),('886647',68,.47),('485435',43,.95),('392b2d',36,1.04),('fffce5',23,1.46)]:
    base=mix(base,rgb(col),(field(s)-t)*9)
pale=field(11)*.19+np.exp(-((X-573)/26)**2-((Y-102+.42*(X-573))/9)**2)+np.exp(-((X-596)/18)**2-((Y-93)/9)**2)
base=mix(base,rgb('fffde8'),(pale-.54)*8)
web=(Y>678)&(Y<757)&(X>345)
metal=(Y>=757)&(Y<810)&(X>345)
mesh=(Y>=810)&(Y<854)&(X>345)
cord=(Y>=854)&(X>345)&((X<770)|(Y<905))
lock=cord&(Y>905)&(X<567)
for mask,col in [(web,'9a8058'),(metal,'74613b'),(mesh,'18181a'),(cord,'937854'),(lock,'645431')]:base[mask]=rgb(col)
grain=rng.normal(size=X.shape)
weave=np.sin(2.5*X)*np.sin(2.4*Y)
grid=((X%15<1)|(Y%15<1))&~(web|metal|cord|mesh)
height=.085*weave+.035*grain+.058*grid
bars=abs(((X-352)*16/665+.5)%1-.5)*665/16
height[web]=(.14*np.sin(X*2.15)+.06*weave+.1*np.cos(Y*2.6))[web]
stitch=web&((bars<1.4)|((abs(Y-718)<19)&(abs(Y-718)>17)&(X%4<3)))
height[stitch]+=.25
base[stitch]*=1.19
base[web&(bars>1.4)&(bars<2.6)]*=.78
for j in range(4):
    v=Y-160-j*129
    line=(abs(v-(83 if j<2 else 18))<1)|(abs(v-(100 if j<2 else 8))<1)
    height[line]-=.19
    base[line]*=.73
    base[line&(X%6<4)]*=1.33
height[metal|lock]*=.13
base[~(metal|mesh|lock|cord|web)]*=np.array([.765,.785,.776])
base[web]*=.735
base[(Y<150)&((abs(Y-121)<1.4)|(abs(Y-58)<1.2))]*=.65
base*=1+(.029*grain+.04*weave+.035*grid+.066*np.sin(X*2.15)*web)[:,:,None]
dy,dx=np.gradient(height)
normal=np.stack([-dx,-dy,np.ones_like(X)],2)
normal=.5+.5*normal/np.linalg.norm(normal,axis=2,keepdims=True)
maps={}
(root/'textures_pbr').mkdir(exist_ok=True)
for key,data in dict(BaseColor=base,Roughness=.82-.41*metal-.23*lock+.035*grain,Normal=normal,Metalness=.85*metal).items():
    im=bpy.data.images.new(key,1024,1024,alpha=False)
    im.colorspace_settings.name='Non-Color'
    rgba=np.ones((1024,1024,4),np.float32)
    rgba[:,:,:3]=data if data.ndim==3 else data[:,:,None]
    im.pixels.foreach_set(rgba.ravel())
    maps[key]=f'textures_pbr/{item}_{key}.png'
    im.filepath_raw=str(root/maps[key])
    im.file_format='PNG'
    im.save()
    if key=='BaseColor':im.colorspace_settings.name='sRGB'
    im.reload()
obs=[]
for g,(verts,faces,uvs) in groups.items():
    name='Head_'+g
    m=bpy.data.meshes.new(name)
    m.from_pydata(np.array(list(verts))*.001+[0,0,.392],[],faces)
    m.uv_layers.new().data.foreach_set('uv',(np.array(uvs,dtype='f')/1024).ravel())
    for p in m.polygons:p.use_smooth=True
    m.update()
    o=bpy.data.objects.new(name,m)
    bpy.context.collection.objects.link(o)
    obs.append(o)
    o.select_set(True)
    mat=bpy.data.materials.new(g)
    mat.use_nodes=True
    m.materials.append(mat)
    nt=mat.node_tree
    bs=nt.nodes.get('Principled BSDF')
    for key in maps:
        tex=nt.nodes.new('ShaderNodeTexImage')
        tex.image=bpy.data.images[key]
        out=tex.outputs[0]
        if key=='Normal':
            node=nt.nodes.new('ShaderNodeNormalMap')
            nt.links.new(out,node.inputs['Color'])
            out=node.outputs[0]
        nt.links.new(out,bs.inputs[dict(BaseColor='Base Color',Metalness='Metallic').get(key,key)])
(root/'pbr.json').write_text(json.dumps({o.name:maps for o in obs},indent=2))
file=str(root/(item+'.fbx'))
bpy.ops.export_scene.fbx(filepath=file,axis_forward='-Z',axis_up='Y',use_space_transform=True,bake_space_transform=True,apply_unit_scale=False,global_scale=.0357142857,use_triangles=True,bake_anim=False,object_types={'MESH'},use_selection=True)
def get(n,k):return [e for e in n.elems if e.id==k]
data=parse_fbx.parse(file)[0]
records=get(data,b'Objects')[0]
links={c.props[1]:c.props[2] for c in get(get(data,b'Connections')[0],b'C')}
models={m.props[0]:m for m in get(records,b'Model')}
rig=dict(item=item,units='m',studM=.28,axes='roblox: +X character right, +Y up, +Z back (front -Z)',bodyCentres={'Head':[0,.392,0]},meshes={})
alluv=[];alltri=[]
for geo in get(records,b'Geometry'):
    name=models[links[geo.props[0]]].props[1].split(b'\0')[0].decode()
    xyz=np.array(get(geo,b'Vertices')[0].props[0]).reshape(-1,3)*[-280,280,-280]-[0,392,0]
    idx=np.array(get(geo,b'PolygonVertexIndex')[0].props[0]).reshape(-1,3)
    idx[:,2]=~idx[:,2]
    alltri.extend(xyz[idx])
    rig['meshes'][name]=dict(part='Head',min=(xyz.min(0)/1000).tolist(),max=(xyz.max(0)/1000).tolist(),tris=len(idx))
    layer,=get(geo,b'LayerElementUV')
    alluv.extend(np.array(get(layer,b'UV')[0].props[0]).reshape(-1,2)[np.array(get(layer,b'UVIndex')[0].props[0]).reshape(-1,3)])
for m in models.values():
    p={e.props[0]:e.props[4:] for e in get(get(m,b'Properties70')[0],b'P')}
    for k,v in [(b'Lcl Translation',0),(b'Lcl Rotation',0),(b'Lcl Scaling',1)]:assert np.allclose(p.get(k,[v]*3),v,atol=1e-6)
(root/'rig.json').write_text(json.dumps(rig,indent=2))
tri=np.array(alltri)
print(rig,len(tri),np.ptp(tri.reshape(-1,3),0),flush=True)
# Supporting planes to rounded box. Refine near-contact triangles by subdivision.
def distance(t,c,r):
    for j in range(10):
        p=t.mean(1)
        n=np.maximum(abs(p)-c,0)*np.sign(p)
        n/=np.linalg.norm(n,axis=1)[:,None]
        lo=(t*n[:,None,:]).sum(2).min(1)-(abs(n)*c).sum(1)-r
        hi=np.linalg.norm(np.maximum(abs(t)-c,0),axis=2).min()-r
        if hi-lo.min()<.0001:break
        t=t[lo<=hi+.00001]
        a,b,d=t.transpose(1,0,2)
        e,f,h=(a+b)/2,(b+d)/2,(d+a)/2
        t=np.array([[a,e,h],[b,f,e],[d,h,f],[e,f,h]]).transpose(0,2,1,3).reshape(-1,3,3)
    print('gap',lo.min(),hi,t[lo.argmin()],flush=True)
    return lo.min()
head=distance(tri,96,72)
torso=distance(tri+[0,392,0],[254,198,114],26)
assert min(head,torso)>0 and len(tri)<8000
# Global triangle SAT with bounding box pruning
u=np.array(alluv)
low,high=u.min(1),u.max(1)
assert u.min()>0 and u.max()<1
for i,a in enumerate(u):
    b=u[:i][((high[:i]>low[i])&(low[:i]<high[i])).all(1)]
    if not len(b):continue
    axes=np.concatenate([np.broadcast_to(a,b.shape),b],1)
    axes=(axes-axes[:,[1,2,0,4,5,3]])[:,:,::-1]*[1,-1]
    aa=a@axes.transpose(0,2,1)
    bb=b@axes.transpose(0,2,1)
    assert ((np.minimum(aa.max(1),bb.max(1))-np.maximum(aa.min(1),bb.min(1)))<1e-12).any(1).all(),i
print('UV passed',flush=True)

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
    for view,vec in [('closeup',detail[2]),('34',(.69,-1,.121)),('front',(0,-1,0)),('back',(0,1,0)),('left',(1,0,0))]:
        if view=='34':mannequin()
        sc.render.resolution_y=660 if view=='34' else size
        target,cam.data.ortho_scale=detail[:2] if view=='closeup' else (center,scale)
        cam.location=Vector(target)+Vector(vec)*2
        aim(cam,target)
        sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
        bpy.ops.render.render(write_still=True)
        if 'test' in sys.argv and view=='34':break

previews(root,obs,(0,0,.390),.619,((0,0,.395),.66,(.73,-1,.69)))









