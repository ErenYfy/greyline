"""Calder CB Bump Helmet. Dimensions in millimetres from Head centre."""
import bpy,bmesh,json,sys
import numpy as np
from math import *
from mathutils import Vector
from pathlib import Path
from collections import defaultdict
root=Path(__file__).resolve().parent
key='helmet_calder_cb'
bpy.ops.wm.read_factory_settings(use_empty=True)
groups=defaultdict(list)
V=Vector
def face(points,c,smooth=False):
    groups[G].append(([tuple(p) for p in points],c,smooth))
def join(a,b,c,sm=False):
    for i in range(len(a)):
        face([a[i-1],a[i],b[i],b[i-1]],c,sm)
def solid(rings,c,sm=False,end=None):
    face(rings[0],c)
    for a,b in zip(rings,rings[1:]):join(a,b,c,sm)
    face(rings[-1],end or c)
def oval(x,y,w,h,n=12):
    return [(x+w*cos(t*tau/n),y+h*sin(t*tau/n)) for t in range(n)]
def rect(x,y,w,h,r=0):
    return [(x+i*w/2,y+j*h/2) for i,j in [(-1,-1),(1,-1),(1,1),(-1,1)]] if not r else [(x+i*(w/2-u*r),y+j*(h/2-v*r)) for i,j,u,v in [(-1,-1,1,0),(1,-1,1,0),(1,-1,0,1),(1,1,0,1),(1,1,1,0),(-1,1,1,0),(-1,1,0,1),(-1,-1,0,1)]]
def plate(f,p,a,b,c='poly',bevel=0,sm=False,end=None):
    x,y=np.mean(p,axis=0)
    rings=[[f(u,v,d) for u,v in p] for d in [a,b-bevel]]
    if bevel:rings.append([f(x+(u-x)*.94,y+(v-y)*.94,b) for u,v in p])
    solid(rings,c,sm,end)
def rod(points,r,c='edge',n=6):
    rings=[]
    for i,p in enumerate(points):
        t=(V(points[min(i+1,len(points)-1)])-V(points[max(i-1,0)])).normalized()
        a=(t.orthogonal() if i==0 else a-t*a.dot(t)).normalized()
        rings.append([V(p)+a*u+t.cross(a)*v for u,v in oval(0,0,r,r,n)])
    solid(rings,c,True)
def ribbon(points,w,axis,c='web',thick=4):
    R=[]
    for i,p in enumerate(points):
        t=V(points[min(i+1,len(points)-1)])-V(points[max(i-1,0)])
        a=t.cross(V(axis)).normalized()
        b=a.cross(t).normalized()
        R.append([V(p)+b*u+a*v for u,v in rect(0,0,w,thick)])
    solid(R,c)
G='Shell'
N=44
P=3.11
def rad(z):return max(0,1-(max(0,z-67)/169)**2.32)**(1/2.32)
def height(x,y):return 67+169*max(0,1-((abs(x)/193)**P+(abs(y)/200)**P)**(2.32/P))**(1/2.32)
def side(y,z):return 193*max(0,rad(z)**P-(abs(y)/200)**P)**(1/P)
def back(x,z):return side(x*200/193,z)*200/193
def ring(z,d=0):
    out=[]
    for i in range(N):
        k=min(i,N-i)
        a=tau*i/N
        rim=np.interp(k,[0,4,5,6,7,8,9,10,12,13,14,15,16,17,19,22],[36,36,35,29,18,34,48,53,52,46,19,3,7,26,55,72])
        h=rim+z if z<10 else z
        r=(rad(h)+d/193)/(abs(sin(a))**P+abs(cos(a))**P)**(1/P)
        out.append((193*r*sin(a),-200*r*cos(a)-max(0,1-k/6)*max(0,1-(h-36)/60)*9,h))
    return out
R=[ring(z) for z in [0,80,103,127,148,166,182,196,208,218,226,232,235]]
for a,b in zip(R,R[1:]):join(a,b,'carbon',True)
face(R[-1],'carbon',True)
I=[[(x*.977,y*.977,z-4*max(0,(z-80)/156)) for x,y,z in r] for r in R[::2]]
for a,b in zip(I,I[1:]):join(a,b,'lining',True)
face(I[-1],'lining',True)
join(R[0],I[0],'edge')
G='Trim'
T=[ring(-2,-6),ring(-2,1),ring(1,2),ring(6,1),ring(7,-6)]
for a,b in zip(T,T[1:]+T[:1]):join(a,b,'edge',True)
def slot(f,x,y,l,w,slope):
    p=[(-1,0),(-.91,-.6),(.36,-1),(.94,-.66),(1,0),(.82,.78),(-.46,.75),(-.93,.44)]
    def row(k,h):return [f(x+u*l*k,y+(v*w+u*slope)*k,h) for u,v in p]
    a,b,c,d=row(1.32,-3),row(1.13,1.9),row(1,2.6),row(.92,1.1)
    join(a,b,'carbon',True);join(b,c,'poly',True);join(c,d,'pit')
    for i in range(len(d)):face([d[i-1],d[i],f(x,y,1)],'pit')
for s in [-1,1]:
    def top(x,y,d):return (s*x,y,height(x,y)+d)
    def rear(x,z,d):return (s*x,back(x,z)+d,z)
    for y in [-86,-8,70]:slot(top,111,y,19,6,-14)
    for z in [130,161]:slot(rear,96,z,21,5,10)
    slot(lambda x,z,d:(s*x,-back(x,z)-d,z),112,113,26,6,-4)
G='Panels'
def pad(f,rows,cols):
    grid=[[f(x+j*w,y,4.1) for j in np.linspace(-1,1,cols+1)] for y,x,w in rows]
    for a,b in zip(grid,grid[1:]):
        for i in range(cols):face([a[i],a[i+1],b[i+1],b[i]],'loop',True)
    rim=grid[0]+[r[-1] for r in grid[1:-1]]+grid[-1][::-1]+[r[0] for r in grid[-2:0:-1]]
    inside=[V(v)*.95 for v in rim]
    join(rim,inside,'felt',True)
    stitches.extend(zip(rim,rim[1:]+rim[:1]))
stitches=[]
pad(lambda x,y,d:(x,y,height(x,y)+d),[(y,0,w) for y,w in [(-155,12),(-146,27),(-122,43),(-90,45),(-50,45),(0,45),(45,45),(85,45),(119,45),(144,42),(153,33)]],4)
pad(lambda x,z,d:(x,back(x,z)+d,z),[(z,0,w) for z,w in [(77,95),(81,105),(104,124),(114,120),(117,114)]],10)
for s in [-1,1]:
    def flank(y,z,d):return (s*(side(y,z)+d),y,z)
    pad(flank,[(z,4,w) for z,w in [(109,61),(116,72),(134,72),(151,70),(166,64),(175,54),(179,39)]],6)
    def badge(y,z,d):return flank(y,z,d+5.4)
    B=[[badge(y,z,d) for y,z in oval(5,149,61*k,26*k,24)] for k,d in [(1,-6),(1,2),(.94,3),(.89,3),(.84,2)]]
    for a,b,c in zip(B,B[1:],['edge','alloy','ink','edge']):join(a,b,c,True)
    for i in range(12):face([badge(5,149,2),B[-1][2*i-1],B[-1][2*i],B[-1][2*i+1]],'badge',True)
def bolt(f,x,y,d,r=8):
    plate(f,oval(x,y,r,r,10),d-2,d+2,'metal',1,True)
    plate(f,oval(x,y,r*.47,r*.47,6),d+1.85,d+2.55,'pit')
for s in [-1,1]:
    G='Rails'
    def rail(y,z,d):
        y=y*1.07+3
        return (s*(193-.0000075*abs(y)**3+d),y,75+(z-75)*1.07)
    plate(rail,[(-125,89),(-121,63),(-99,18),(-78,18),(-60,47),(-31,57),(29,57),(58,45),(89,-1),(129,21),(84,91),(65,96),(44,89)],-6,7,'poly',2)
    plate(rail,[(-119,86),(-114,69),(-99,49),(-70,49),(-44,64),(48,64),(79,45),(95,13),(120,25),(79,88)],7,8,'lining')
    plate(rail,[(-49,83),(-39,106),(9,106),(18,87),(12,84),(4,98),(-33,98),(-42,83)],1,12,'poly',1)
    plate(rail,rect(-15,93,35,9),1,3,'pit')
    plate(rail,[(-121,89),(70,89),(75,81),(-114,80)],6,15,'poly',1)
    plate(rail,[(-110,64),(37,64),(56,57),(61,64),(39,71),(-110,71)],6,15,'poly',1)
    plate(rail,rect(-12,76,94,29,3),9,17,'poly',2)
    for y in [-98,-85,-72]:plate(rail,rect(y,76,9,34,2),8,20,'poly',2)
    for y in [-42,19]:bolt(rail,y,76,17,7)
    plate(rail,oval(-12,76,14,6),17,17.8,'alloy')
    plate(rail,oval(-12,76,12,5),17.8,18.3,'badge')
    plate(rail,[(56,87),(71,96),(84,91),(130,21),(119,14),(78,78),(68,78),(36,74),(36,81)],7,15,'poly',1)
    plate(rail,[(65,75),(76,78),(113,16),(90,4),(60,44),(40,53),(41,59),(66,53),(86,24),(96,29)],7,15,'poly',1)
    plate(rail,[(59,49),(81,61),(95,38),(74,26)],8,17,'poly',1)
    bolt(rail,77,44,17);bolt(rail,72,86,15)
    G='Harness'
    ribbon([(s*181,-92,39),(s*174,-94,-7),(s*174,-100,-64),(s*174,-108,-112),(s*167,-127,-133)],22,(0,1,0))
    ribbon([(s*117,175,74),(s*145,169,-15),(s*170,144,-63),(s*176,118,-82),(s*174,98,-94),(s*174,38,-110),(s*174,-48,-118),(s*174,-110,-114)],24,(0,0,1))
    def buckle(y,z,d):return (s*(174+d),y,z)
    for y,z,w,h in [(-94,-12,32,28),(-43,-117,39,33),(-99,-114,28,30)]:
        plate(buckle,rect(y,z,w,h,4),-2,7,'poly',1)
        plate(buckle,rect(y,z,w-9,h-7),7,8,'lining')
        plate(buckle,rect(y,z,6,h-2),8,10,'poly')
    for z in [-22,-3]:plate(buckle,rect(-94,z,33,4),6,11,'metal')
    for y in [-104,-84]:plate(buckle,rect(y,-11,3,14),9,12,'poly')
    for y in [-53,-33]:plate(buckle,rect(y,-117,4,22),8,11,'metal')
    G='Trim'
    rod([(s*x,back(x,z)+d,z) for x,z,d in [(89,157,2),(77,134,6),(62,117,9),(36,92,10),(8,73,9),(2,67,6)]],2.7,'web')
G='Harness'
for z,width in [(-112,24),(-143,14)]:
    path=[]
    for a in range(-90,91,15):
        t=radians(a)
        r=(78 if z==-112 else 69+8*abs(sin(t))**4)
        path.append(((97+r*abs(sin(t)))*(-1 if a<0 else 1),-98-r*cos(t),z+(abs(a)/90)**2*(-3 if z==-112 else 19)))
    ribbon(path,width,(0,0,1),'web',5)
def nape(x,z,d):return (x,175+d,z)
plate(nape,[(-115,83),(-102,12),(-40,-20),(40,-20),(102,12),(115,83)],-4,9,'lining',2)
plate(nape,oval(0,16,42,38,16),7,17,'poly',2,True)
plate(nape,oval(0,16,30,30,24),16,29,'edge',2,True)
plate(nape,oval(0,16,23,23,16),29,31,'poly',1,True)
for a in range(0,360,30):
    t=radians(a)
    plate(nape,[(x*cos(t)-y*sin(t),16+x*sin(t)+y*cos(t)) for x,y in rect(0,29,5,5)],17,28,'poly')
G='Shroud'
def nose(x,z,d):return (x,-206+.142*(z-51)+.00115*x*x-d,z)
plate(nose,[(-31,47),(-86,73),(-86,94),(-38,133),(-18,159),(18,159),(38,133),(86,94),(86,73),(31,47)],-11,4,'poly',2)
plate(nose,rect(0,91,71,91,7),3,13,'metal',2)
plate(nose,rect(0,91,54,71,4),13,14,'pit')
plate(nose,rect(0,91,44,62,3),14,15,'lining')
for s in [-1,1]:
    def wing(x,z,d):return nose(s*x,z,d)
    for p in [[(39,90),(61,100),(39,120)],[(39,61),(59,72),(39,86)],[(19,136),(28,136),(16,153)]]:
        plate(wing,p,4,5,'pit')
    for p in [[(32,47),(86,73),(81,79),(32,56)],[(32,128),(34,139),(86,94),(84,86)],[(32,87),(35,94),(67,75),(62,69)],[(28,56),(37,58),(37,129),(28,128)]]:
        plate(wing,p,4,14,'poly',1.5)
    plate(wing,rect(73,84,27,25,5),4,12,'poly',2)
    bolt(wing,72,84,12,9)
    plate(wing,rect(23,91,6,60,2),14,18,'metal',1)
for z in [55,129]:plate(nose,rect(0,z,62,13,3),12,21,'poly',2)
plate(nose,rect(0,54,35,7,2),21,22,'lining')
bolt(nose,0,146,6,10)
plate(nose,oval(0,110,11,11),15,17,'metal',1,True)
plate(nose,oval(0,110,9,9),17,17.5,'badge')
for s in [-1,1]:
    for z in [70,112]:plate(nose,oval(s*23,z,2,2,6),18,19,'alloy')
obs=[]
colors=list(dict.fromkeys(c for g in groups.values() for _,c,_ in g))
for name,fs in groups.items():
    verts={}
    polys=[[verts.setdefault(v,len(verts)) for v in vs] for vs,c,sm in fs]
    me=bpy.data.meshes.new('Head_'+name)
    me.from_pydata([tuple(q*.001 for q in v) for v in verts],[],polys)
    ob=bpy.data.objects.new(me.name,me)
    bpy.context.collection.objects.link(ob)
    obs.append(ob)
    for p,(_,c,sm) in zip(me.polygons,fs):p.material_index=colors.index(c);p.use_smooth=sm
    bm=bmesh.new();bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    bmesh.ops.triangulate(bm,faces=list(bm.faces))
    bm.to_mesh(me);bm.free()
    ob.select_set(True)
    print(name,len(me.polygons),flush=True)
def points(ob):return np.array([v.co[:] for v in ob.data.vertices])*1000
def clearance(ob):
    tri=points(ob)[np.array([p.vertices[:] for p in ob.data.polygons])]
    p=tri.mean(1)
    for i in range(600):
        n=p-p.clip(-96,96)
        gap=(tri*n[:,None,:]).sum(2)
        lo=gap.min(1)/np.maximum(np.linalg.norm(n,axis=1),1e-10)-96*np.abs(n).sum(1)/np.maximum(np.linalg.norm(n,axis=1),1e-10)
        if np.linalg.norm(n,axis=1).min()-lo.min()<.0001:break
        d=tri[np.arange(len(p)),gap.argmin(1)]-p
        p+=d*(-(n*d).sum(1)/np.maximum((d*d).sum(1),1e-15)).clip(0,1)[:,None]
    print(ob.name,lo.min(),np.linalg.norm(n,axis=1).min(),p[lo.argmin()],flush=True)
    return lo.min()-72
clear=[clearance(o) for o in obs]
print('total',sum(len(o.data.polygons) for o in obs),flush=True)
bpy.context.view_layer.objects.active=obs[0]
bpy.ops.object.mode_set(mode='EDIT')
bpy.ops.mesh.select_all(action='SELECT')
bpy.ops.uv.smart_project(angle_limit=0.79,island_margin=0)
bpy.ops.uv.select_all(action='SELECT')
bpy.ops.uv.pack_islands(shape_method='AABB',rotate=True,margin=.00165,margin_method='FRACTION')
bpy.ops.object.mode_set(mode='OBJECT')
print('packed',flush=True)
A=1024
uvs=[];xyz=[];ids=[]
for ob in obs:
    me=ob.data
    uvs.extend([[me.uv_layers.active.data[i].uv[:] for i in p.loop_indices] for p in me.polygons])
    xyz.extend(points(ob)[np.array([p.vertices[:] for p in me.polygons])])
    ids.extend([p.material_index for p in me.polygons])
uv=np.array(uvs)*A
print(colors,set(ids),flush=True)
def overlaps():
    low=uv.min(1);high=uv.max(1)
    pairs=[]
    for i in np.argsort(low[:,0]):
        ids=np.flatnonzero((high[:,0]>low[i,0])&(high[:,1]>low[i,1])&(low[:,0]<high[i,0])&(low[:,1]<high[i,1])&(np.arange(len(uv))<i))
        pairs.extend((i,j) for j in ids)
    count=0
    for start in range(0,len(pairs),8000):
        a,b=uv[np.array(pairs[start:start+8000]).T]
        e=np.concatenate([q-np.roll(q,1,1) for q in (a,b)],1)
        axes=e[:,:,::-1]*[1,-1]
        axes/=np.maximum(np.linalg.norm(axes,axis=2,keepdims=True),1e-12)
        x=a@axes.transpose(0,2,1);y=b@axes.transpose(0,2,1)
        hit=(np.minimum(x.max(1),y.max(1))-np.maximum(x.min(1),y.min(1))>1e-5).all(1)
        count+=hit.sum()
        if hit.any():print('pair',np.array(pairs[start:start+8000])[hit][:3])
    return count
hits=overlaps()
print('overlap',hits,flush=True)
assert hits==0 and min(clear)>0 and len(ids)<10000
# Rasterise surface coordinates, extending colours across island gutters.
index=np.full((A,A),-1)
score=np.full((A,A),-10.)
pos=np.zeros((A,A,3))
for tri,pts,code in zip(uv,np.array(xyz),ids):
    x,y=np.maximum(0,np.floor(tri.min(0)-2).astype(int))
    X,Y=np.minimum(A,np.ceil(tri.max(0)+2).astype(int))
    v,u=np.mgrid[y:Y,x:X]
    m=np.linalg.inv(np.column_stack((tri,np.ones(3))))
    weights=np.stack((u+.5,v+.5,np.ones_like(u)),2)@m
    dist=(weights/np.linalg.norm(m[:2],axis=0)).min(2)
    keep=dist>score[v,u]
    v,u=v[keep],u[keep]
    score[v,u]=dist[keep];index[v,u]=code;pos[v,u]=weights[keep]@pts
rng=np.random.default_rng(42)
noise=rng.standard_normal(index.shape)
base=np.zeros((A,A,3));rough=np.zeros_like(score);metal=np.zeros_like(score);relief=np.zeros_like(score)
for name,value,r,m,strength in [
    ('carbon',28,.525,0,.4),('lining',21,.79,0,1),('edge',31,.59,0,.9),
    ('poly',40,.51,0,1),('pit',6,.95,0,0),('web',34,.77,0,2),
    ('loop',34,.91,0,4),('felt',28,.86,0,3),('alloy',99,.48,.35,.3),
    ('ink',107,.54,0,.4),('badge',39,.61,0,.6),('metal',34,.38,.6,.4)]:
    mask=index==colors.index(name)
    x,y,z=pos[mask].T
    n=noise[mask]
    val=value+n*strength*2
    h=n*strength*.024
    if name=='carbon':
        a=(x+.48*z+y*.42)/3.7;b=(y-.42*x-.68*z)/3.7
        twill=(np.floor(a)-np.floor(b))%4<2
        weave=np.where(twill,1,-1)*3-2*np.cos(tau*np.where(twill,a,b))
        val+=weave;h+=weave*.006
    if name=='loop':
        val+=2*np.sin(x*.31+y*.12+z*.48)+2*np.cos(z*.27+y*.31)
        for p,q in stitches:
            d=np.subtract(q,p);l=np.linalg.norm(d)
            offset=pos[mask]-p
            t=np.clip((offset*d).sum(1)/l,0,l)
            seam=np.linalg.norm(offset-t[:,None]*d,axis=1)
            sew=(seam<3.6)&(seam>1.3)&(t%7<4.2)
            val[sew]+=29;h[sew]+=.12
    if name=='web':
        rib=np.sin((x+y+z)*1.95)
        val+=rib*8;h+=rib*.085
    if name=='badge':
        # Swept, open oval with a small inset chevron.
        u=np.where(y<-175,-x/7,np.where(z<90,(y+12)/10,(y-5)/39))
        v=np.where(y<-175,(z-110)/7,np.where(z<90,(z-76)/4,(z-149)/15))
        k=np.hypot(u,v)
        emblem=((k>.66)&(k<1)&((u>0)|(abs(v)>.44)))|((abs(v)<.45)&(abs(u+.36-.7*abs(v))<.17))
        val[emblem]=100;h[emblem]+=.12
    base[mask]=val[:,None]*[.97,.991,1.035]
    rough[mask]=r+n*.024;metal[mask]=m;relief[mask]=h
dy,dx=np.gradient(relief)
normal=np.stack((-dx,-dy,np.ones_like(dx)),2)
normal=.5+.5*normal/np.linalg.norm(normal,axis=2,keepdims=True)
tex=root/'textures_pbr';tex.mkdir(exist_ok=True)
images={};paths={}
for name,data in dict(BaseColor=base/255,Normal=normal,Roughness=rough,Metalness=metal).items():
    path=tex/f'{key}_{name}.png'
    paths[name]=path.relative_to(root).as_posix()
    img=bpy.data.images.new(name,A,A,alpha=False)
    img.colorspace_settings.name='sRGB' if name=='BaseColor' else 'Non-Color'
    rgba=np.ones((A,A,4),np.float32)
    rgba[:,:,:3]=np.clip(data if data.ndim==3 else data[:,:,None],0,1)
    img.pixels.foreach_set(rgba.ravel());img.filepath_raw=str(path);img.file_format='PNG';img.save()
    images[name]=img
rig=dict(item=key,units='m',studM=.28,axes='+X character right, +Y up, +Z back (front -Z)',bodyCentres={'Head':[0,.392,0]},meshes={})
for ob in obs:
    v=points(ob)[:,[0,2,1]]/1000
    rig['meshes'][ob.name]=dict(part='Head',min=v.min(0).tolist(),max=v.max(0).tolist(),tris=len(ob.data.polygons))
    mat=bpy.data.materials.new(ob.name[5:]);mat.use_nodes=True
    nodes=mat.node_tree.nodes;link=mat.node_tree.links.new
    for name,pin in zip(images,['Base Color','Normal','Roughness','Metallic']):
        t=nodes.new('ShaderNodeTexImage');t.image=images[name]
        if pin=='Normal':
            b=nodes.new('ShaderNodeNormalMap');link(t.outputs[0],b.inputs[1]);t=b
        link(t.outputs[0],nodes.get('Principled BSDF').inputs[pin])
    ob.data.materials.append(mat)
    for p in ob.data.polygons:p.material_index=0
    ob.data.transform(__import__('mathutils').Matrix.Translation((0,0,.392)))
for name,data in [('pbr',{o.name:paths for o in obs}),('rig',rig)]:
    (root/(name+'.json')).write_text(json.dumps(data,indent=2)+'\n')
# Store coordinates in studs with the shared interchange unit convention.
from mathutils import Matrix
bpy.context.scene.unit_settings.scale_length=.01
for ob in obs:ob.data.transform(Matrix.Scale(1/.28,4))
bpy.ops.export_scene.fbx(filepath=str(root/(key+'.fbx')),use_selection=True,apply_scale_options='FBX_SCALE_UNITS',bake_anim=False,path_mode='RELATIVE',axis_forward='-Z',axis_up='Y',use_space_transform=True,bake_space_transform=True)
for ob in obs:ob.data.transform(Matrix.Scale(.28,4))
bpy.context.scene.unit_settings.scale_length=1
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
    sc.cycles.samples=16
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
    for view,vec in [('closeup',detail[2]),('34',(.60,-1,.215)),('front',(0,-1,0)),('back',(0,1,0)),('left',(1,0,0))]:
        if view=='34':mannequin()
        target,cam.data.ortho_scale=detail[:2] if view=='closeup' else (center,scale)
        cam.location=Vector(target)+Vector(vec)*2
        aim(cam,target)
        sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
        bpy.ops.render.render(write_still=True)

previews(root,obs,(0,0,.413),.55,((0,0,.43),.59,(.73,-1,.69)))
