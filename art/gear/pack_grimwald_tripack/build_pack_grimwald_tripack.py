"""Grimwald Tri-Day | blender -b -t 6 -P build_pack_grimwald_tripack.py"""
from pathlib import Path
import bpy,bmesh,sys,json
import numpy as np
from math import *
from mathutils import Vector
root=Path(__file__).resolve().parent
key=root.name
bpy.ops.wm.read_factory_settings(use_empty=True)
sc=bpy.context.scene
parts={}
pack_points=[]
harness=False
charts=[]
def arc(P):
    return np.r_[0,np.cumsum(np.linalg.norm(np.diff(P,axis=0),axis=-1).reshape(len(P)-1,-1).mean(1))]
def loft(mat,R,caps=True):
    R=np.array(R,float)
    if not harness:pack_points.extend(R.reshape(-1,3))
    m,n,_=R.shape
    V,F=parts.setdefault(mat,([],[]))
    ids=np.arange(m*n).reshape(m,n)+len(V)
    V.extend(R.reshape(-1,3))
    G=np.concatenate([R,R[:,:1]],1)
    u,v=arc(G.transpose(1,0,2)),arc(G)
    chart=[mat,u[-1],v[-1],[],None]
    charts.append(chart)
    for i in range(m-1):
        for j in range(n):
            k=(j+1)%n
            F.append([ids[i,j],ids[i,k],ids[i+1,k],ids[i+1,j]])
            chart[3].append((len(F)-1,[(u[j],v[i]),(u[j+1],v[i]),(u[j+1],v[i+1]),(u[j],v[i+1])]))
    if mat=='Cordura':chart[4]=(u,v,G)
    if caps:
        for i in (0,-1):
            P=R[i]
            A=P[1]-P[0];A/=np.linalg.norm(A)
            B=np.cross(A,P[n//2]-P[0]);B=np.cross(B,A);B/=np.linalg.norm(B)
            uv=P@np.array([A,B]).T
            uv-=uv.min(0)
            F.append(ids[i].tolist())
            charts.append([mat,*uv.max(0),[(len(F)-1,uv)],(A,B,P[0]-uv[0]@np.array([A,B])) if mat=='Cordura' else None])
def outline(w,b,t,r,h,N=5):
    return [(x+rad*cos(a),z+rad*sin(a)) for i,(x,z,rad) in enumerate([(w-h,t-h,h),(-w+h,t-h,h),(-w+r,b+r,r),(w-r,b+r,r)]) for a in np.linspace(i*pi/2,(i+1)*pi/2,N+1)]
def panel(w,b,t,r,h,layers,sl=0,mat='Cordura',N=5):
    loft(mat,[[(x,y,z+sl*x*max(0,(t-z)/(t-b))) for x,z in outline(w-d,b+d,t-d,r-d,h-d,N)] for y,d in layers])
panel(.671,-1.052,.79,.162,.484,[(.514,.095),(.534,.042),(.58,.009),(.64,0),(.87,0),(.955,.019),(1.014,.078),(1.034,.137)])
panel(.678,-1.061,-.716,.115,.098,[(.538,.074),(.6,.012),(.74,0),(.964,.005),(1.086,.034),(1.123,.078)])
panel(.583,-.775,.672,.103,.38,[(.945,.065),(1,.008),(1.106,0),(1.18,.012),(1.22,.041),(1.232,.089)])
panel(.559, .013,.651,.121,.389,[(1.161,.06),(1.224,0),(1.265,.019),(1.297,.062),(1.314,.111)],.2)
def tube(mat,path,r,N=7,axis=(0,1,0),caps=True):
    R=[]
    for p,d in zip(path,np.gradient(np.array(path,float),axis=0)):
        a=np.cross(d,axis);a/=np.linalg.norm(a)
        b=np.cross(a,d);b/=np.linalg.norm(b)
        R.append([p+r*(a*cos(i*tau/N)+b*sin(i*tau/N)) for i in range(N)])
    loft(mat,R,caps)
for w,b,t,r,h,y in [(.671,-.82,.79,.14,.484,.722),(.583,-.706,.672,.11,.38,1.083),(.56,-.014,.65,.116,.389,1.227)]:
    path=outline(w,b,t,r,h,8)
    path=path[-1:]+path[:19]
    for dy,rad,mat in [(0,.018,'Zip'),(-.023,.013,'Binding'),(.023,.013,'Binding')]:
        tube(mat,[(x,y+dy,z) for x,z in path],rad)
tube('Binding',[(x,1.266,.042+.20*x) for x in [-.512,-.493,-.45,-.4,0,.4,.45,.493,.512]],.012)
def bar(mat,p,d,r=.005,N=2):
    # Bevelled extrusion along longest axis
    i=int(np.argmax(d));j=(i+1)%3;k=(i+2)%3
    r=min(r,min(d)*.44)
    def row(a,e):
        return [np.roll([a,x,z],i)+p for x,z in outline(d[j]/2-e,-d[k]/2+e,d[k]/2-e,r-e,r-e,N)]
    l=d[i]/2
    loft(mat,[row(-l,r*.85),row(-l+r,0),row(l-r,0),row(l,r*.85)])
bar('Loop',(0,1.323,.533),(.316,.024,.155),.011)
for z in [.478,.588]:bar('Tape',(0,1.336,z),(.302,.003,.004),.001,1)
for row,z in enumerate([-.64,-.441,-.242,-.043]):
    start=.096 if row==3 else -.536
    end=.536
    n=2 if row==3 else 6
    R=[]
    for i in range(n*4+1):
        x=start+(end-start)*i/(n*4)
        y=1.242+.009*sin(pi*i/4)**2-.013*(abs(x)/.536)**18
        R.append([(x,y+a,z+b) for a,b in outline(.009,-.054,.054,.006,.006,1)])
        if i%4==0 and 0<i<n*4:bar('Tape',(x,y+.009,z),(.009,.004,.103),.001,1)
    loft('Webbing',R)
for s in [-1,1]:
    for z in [.084,-.526]:
        loft('Webbing',[[(s*(x+a),y,z+b) for a,b in outline(.011,-.055,.055,.006,.006,1)] for x,y in [(.615,.542),(.675,.596),(.685,.65),(.685,.92),(.669,.98),(.605,1.048),(.576,1.054)]])
        def buckle(y,dz,l,h,x=.709,w=.047,mat='Acetal'):
            bar(mat,(s*x,y+.088,z+dz),(w,l,h),.009,1)
        for y in [.663,.849]:
            buckle(y,0,.022,.146)
            for k in [-1,1]:buckle(y+(.023 if y<.7 else -.023),k*.063,.061,.02)
        buckle(.738,0,.072,.135)
        buckle(.789,0,.06,.065)
        for k in [-1,1]:
            buckle(.785,k*.049,.043,.023,.704,.032,'Zip')
            buckle(.786,k*.056,.031,.019,.724,.015)
    harness=True
    # Shoulder pads and narrow return
    path=[(.727,.44),(.652,.67),(.625,.749),(.548,.804),(.526,.828),(.49,.835),(.43,.842),(-.43,.842),(-.49,.835),(-.525,.828),(-.535,.805),(-.542,.758),(-.542,.58),(-.542,.16),(-.542,-.13)]
    def sling(path,width,thick,mat):
        R=[]
        for (y,z),(dy,dz) in zip(path,np.gradient(np.array(path),axis=0)):
            L=hypot(dy,dz)
            x=.758 if z>.6 else max(.567,.758-.21*(.6-z))
            if y>.51 and mat=="Cordura":x-=min(.31,max(0,y-.61)*3)
            R.append([(s*x+a,y+b*dz/L,z-b*dy/L) for a,b in outline(width,-thick,thick,thick*.78,thick*.78,2)])
        loft(mat,R)
    sling(path,.108,.026,'Cordura')
    sling([(-.568,.50),(-.568,.14),(-.568,-.14),(-.526,-.24),(-.526,-1.18),(-.513,-1.222),(-.47,-1.23),(.466,-1.23),(.526,-1.215),(.616,-1.041),(.649,-.96)],.059,.01,'Webbing')
    for z in [-.069,-.145]:bar('Acetal',(s*.61,-.584,z),(.176,.032,.022))
    for k in [-1,1]:bar('Acetal',(s*.61+k*.078,-.584,-.107),(.021,.032,.092))
    harness=False
# Twin knotted pull loops
for x,y,z in [(-.39,1.242,.592),(-.34,1.245,.624),(.204,.73,.789),(.254,.73,.787)]:
    bar('Alloy',(x,y,z),(.042,.065,.028))
    tube('Zip',[(x+dx,y+dy,z+dz) for dx,dy,dz in [(-.012,0,0),(-.006,.052,-.026),(.018,.077,-.078),(.032,.077,-.085),(.04,.073,-.077),(.019,.046,-.024),(.011,0,0)]],.008,6,(1,0,0))
    bar('Acetal',(x+.026,y+.078,z-.079),(.039,.032,.031))
size=1024
def pack(scale):
    shelves=[]
    for c in sorted(charts,key=lambda c:-min(c[1:3])):
        w,h=[max(2,ceil(d*scale)) for d in c[1:3]]
        if w<h:w,h=h,w
        if w+6>size:return False
        for shelf in shelves:
            if shelf[0]+w+6<=size and h<=shelf[2]:break
        else:
            y=sum(s[2]+6 for s in shelves)
            if y+h+6>size:return False
            shelf=[0,y,h];shelves.append(shelf)
        c[5:]=[shelf[0]+3,shelf[1]+3,w,h]
        shelf[0]+=w+6
    return True
scale=260
while not pack(scale):scale-=2
print('scale',scale,flush=True)
rng=np.random.default_rng(92)
Y,X=np.indices((size,size))
base=np.zeros((size,size,3))
rough=np.full(X.shape,195.)
metal=X*0.
height=rng.normal(0,.055,X.shape)
field=rng.uniform(-1,1,(64,64,64))
def noise(x,y,z):
    a,b,c=np.floor([x,y,z]).astype(int)
    i,j,k=x-a,y-b,z-c
    def f(t):
        return (field[a%64,b%64,t%64]*(1-i)+field[(a+1)%64,b%64,t%64]*i)*(1-j)+(field[a%64,(b+1)%64,t%64]*(1-i)+field[(a+1)%64,(b+1)%64,t%64]*i)*j
    return f(c)*(1-k)+f(c+1)*k
def camo(P):
    x,y,z=P.transpose(2,0,1)*5
    z=z*2.18-x*.59
    def layer(q,t):
        return noise(q*x+t,y*q,z*q)+.48*noise(x*q*2.35,y*q*2,z*q*2.35+t)+.22*noise(x*q*6,y*q*5+t,z*q*6)+.11*noise(x*15*q+t,y*15*q,z*15*q)
    a=layer(1,8); b=layer(1.37,20); c=layer(2.6,32)
    idx=np.where(a<-.32,0,np.where(a<.14,1,2))
    idx[b>.34]=3;idx[b<-.55]=4;idx[c>.68]=5;idx[c<-.715]=6
    return np.array([[93,78,59],[132,118,92],[106,114,72],[83,94,58],[155,142,107],[218,208,173],[53,40,36]])[idx]+a[:,:,None]*9
palette=dict(Webbing='a09068',Tape='847553',Binding='726748',Acetal='786448',Zip='41392e',Alloy='655c49',Loop='aa9767')
uvs={m:{} for m in parts}
for mat,W,H,faces,data,x,y,w,h in charts:
    for idx,uv in faces:
        p=np.array(uv)/[W,H]
        if W<H:p=p[:,::-1]
        uvs[mat][idx]=(p*[w,h]+[x,y])/size
    S=np.s_[y-3:y+h+3,x-3:x+w+3]
    U,V=(X[S]-x+.5)/w,(Y[S]-y+.5)/h
    if W<H:U,V=V,U
    u,v=U*W,V*H
    if data:
        A,B,G=data
        if G.ndim==1:P=G+u[:,:,None]*A+v[:,:,None]*B
        else:
            i,j=np.clip(np.searchsorted(A,u)-1,0,len(A)-2),np.clip(np.searchsorted(B,v)-1,0,len(B)-2)
            a,b=((u-A[i])/(A[i+1]-A[i]))[:,:,None],((v-B[j])/(B[j+1]-B[j]))[:,:,None]
            P=(G[j,i]*(1-a)+G[j,i+1]*a)*(1-b)+(G[j+1,i]*(1-a)+G[j+1,i+1]*a)*b
        base[S]=camo(P)
    else:base[S]=list(bytes.fromhex(palette[mat]))
    fiber=(-1.)**(X[S]+Y[S])
    if mat in ['Acetal','Alloy']:
        rough[S]=119
        height[S]*=.24
        if mat=='Alloy':metal[S]=255
    elif mat=='Webbing':
        rib=np.cos(v*scale*2.55)
        stitch=(np.abs(np.abs(u-.064)-.042)<.004)*(np.sin(v*340)>.1)
        height[S]+=.16*rib+.24*stitch
        base[S]+=(rib*9+stitch*19)[:,:,None]
    else:
        height[S]+=.12*fiber
        if mat=='Loop':height[S]*=2
        base[S]+=(fiber*5)[:,:,None]
tex=root/'textures_pbr';tex.mkdir(exist_ok=True)
dy,dx=np.gradient(height)
N=np.stack([-dx,-dy,np.ones_like(dx)],2)
N/=np.linalg.norm(N,axis=2,keepdims=True)
paths={}
shared=bpy.data.materials.new('Fabric')
shared.use_nodes=True
tree=shared.node_tree
bs=tree.nodes.get('Principled BSDF')
for name,M,target in [('BaseColor',base+rng.normal(0,6,(*X.shape,1)),'Base Color'),('Normal',127.5*(N+1),'Normal'),('Roughness',rough+height*57,'Roughness'),('Metalness',metal,'Metallic')]:
    p=tex/f'{key}_{name}.png'
    paths[name]=p.relative_to(root).as_posix()
    img=bpy.data.images.new(name,size,size,alpha=False)
    img.colorspace_settings.name='Non-Color'
    rgba=np.ones((size,size,4),np.float32)
    rgba[:,:,:3]=np.clip(M if M.ndim==3 else M[:,:,None],0,255)/255
    img.pixels.foreach_set(rgba.ravel());img.filepath_raw=str(p);img.file_format='PNG';img.save()
    node=tree.nodes.new('ShaderNodeTexImage');node.image=bpy.data.images.load(str(p))
    if name!='BaseColor':node.image.colorspace_settings.name='Non-Color'
    out=node.outputs[0]
    if name=='Normal':
        normal=tree.nodes.new('ShaderNodeNormalMap')
        tree.links.new(out,normal.inputs[1]);out=normal.outputs[0]
    tree.links.new(out,bs.inputs[target])
obs=[]
for mat,(V,F) in parts.items():
    me=bpy.data.meshes.new(mat)
    me.from_pydata(np.array(V)*[.28,-.28,.28],[],F)
    uv=me.uv_layers.new()
    for f in me.polygons:
        for i,p in zip(f.loop_indices,uvs[mat][f.index]):uv.data[i].uv=p
        f.use_smooth=len(f.vertices)==4
    bm=bmesh.new();bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    for e in bm.edges:
        if e.calc_face_angle(0)>.87:e.smooth=False
    bmesh.ops.triangulate(bm,faces=list(bm.faces))
    bm.to_mesh(me);bm.free()
    ob=bpy.data.objects.new('UpperTorso_'+mat,me);obs.append(ob)
    sc.collection.objects.link(ob)
    me.materials.append(shared.copy());me.materials[0].name=mat
    print(mat,len(me.polygons),flush=True)
fbx=str(root/(key+'.fbx'))
bpy.ops.export_scene.fbx(filepath=fbx,object_types={'MESH'},apply_unit_scale=True,axis_forward='-Z',axis_up='Y',use_tspace=True,path_mode='RELATIVE')

bpy.ops.object.select_all(action='SELECT')
bpy.ops.object.delete()
bpy.ops.import_scene.fbx(filepath=fbx,use_custom_normals=True)
obs=list(sc.objects)
rig=dict(item=key,units='m',studM=.28,axes='roblox: +X character right, +Y up, +Z back (front -Z)',bodyCentres={'UpperTorso':[0,0,0]},meshes={})
rear=np.array(pack_points)[:,[0,2,1]];alluv=[];allpoints=[];total=0
gaps=np.full(3,10.)
for ob in obs:
    me=ob.data
    assert np.allclose(np.array(ob.matrix_world),np.eye(4),atol=1e-6) and len(me.uv_layers)==1
    P=np.array([v.co for v in me.vertices])[:,[0,2,1]]*[1,1,-1]
    allpoints.extend(P/.28)
    T=P[np.array([f.vertices[:] for f in me.polygons])]/.28
    for i,(center,extent) in enumerate([([0,-.2,0],[1,1,.5]),([0,1.4,0],[.6,.6,.6]),([1.5,-.2,0],[.5,1,.5]),([-1.5,-.2,0],[.5,1,.5])]):
        Q=T-center
        gap=np.linalg.norm(np.maximum(0,np.maximum(Q.min(1),-Q.max(1))-extent),axis=1).min()
        gaps[min(i,2)]=min(gap,gaps[min(i,2)])
        if gap<.001:print('contact',ob.name,i,T[np.linalg.norm(np.maximum(0,np.maximum(Q.min(1),-Q.max(1))-extent),axis=1).argmin()])
    alluv.extend([v.uv[:] for v in me.uv_layers.active.data])
    total+=len(T)
    rig['meshes'][ob.name]=dict(part='UpperTorso',min=P.min(0).tolist(),max=P.max(0).tolist(),tris=len(T))
uv=np.array(alluv).reshape(-1,3,2)
edge=np.roll(uv,1,1)-uv
axis=edge[:,:,[1,0]]*[1,-1]
axis/=np.linalg.norm(axis,axis=2,keepdims=True)
lo,hi=uv.min(1),uv.max(1)
ids=lo[:,0].argsort()
pairs=[]
for i,a in enumerate(ids):
    b=ids[i+1:np.searchsorted(lo[ids,0],hi[a,0])]
    b=b[(lo[b,1]<hi[a,1])&(hi[b,1]>lo[a,1])]
    pairs.extend((a,j) for j in b)
a,b=np.array(pairs).T
def sep(a,b):
    A=uv[a]@axis[a].transpose(0,2,1);B=uv[b]@axis[a].transpose(0,2,1)
    return ((A.max(1)<=B.min(1)+1e-9)|(B.max(1)<=A.min(1)+1e-9)).any(1)
hits=np.count_nonzero(~(sep(a,b)|sep(b,a)))
P=np.array(allpoints)
print('verification',gaps,total,hits,P.min(0),P.max(0),flush=True)
assert total<15000 and not hits and min(gaps)>0 and uv.min()>0 and uv.max()<1
for f,data in [('rig',rig),('pbr',{o.name:paths for o in obs})]:
    (root/(f+'.json')).write_text(json.dumps(data,indent=2)+'\n')
def dims(points):return ' x '.join('%.4f'%d for d in np.ptp(points,axis=0))
(root/'CHECKS.md').write_text(f"""# Grimwald Tri-Day checks

Blender {bpy.app.version_string} FBX readback at 0.28 m per stud. Dimensions are width x height x depth in studs.

Full assembly including harness {dims(P)}. Source pack envelope excluding harness {dims(rear)}.

| Neutral proxy | Guaranteed minimum clearance (studs) | Intersections |
|---|---:|---:|
| Torso | {floor(gaps[0]*1e5)/1e5:.5f} | 0 |
| Head | {gaps[1]:.5f} | 0 |
| Arms | {floor(gaps[2]*1e5)/1e5:.5f} | 0 |

Clearances use the minimum distance from each triangle's bounding box to the full sharp-cornered proxy boxes. Rounded edges give at least this much clearance. The torso centre is 0.2 studs below UpperTorso. Checks cover the supplied neutral torso, head and arms only.

| Mesh | Triangles |
|---|---:|
"""+''.join(f"| {k} | {v['tris']} |\n" for k,v in rig['meshes'].items())+f"""| Total | {total} |

Identity transforms and one UV set per mesh. Zero overlaps across the shared atlas by triangle separating-axis test. Four 1024 x 1024 maps.
""")

def block(p,d,color,r=.075):
    bpy.ops.mesh.primitive_cube_add(location=np.array(p)*.28)
    o=bpy.context.object;o.dimensions=np.array(d)*.28
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    b=o.modifiers.new('Radius','BEVEL');b.width=r*.28;b.segments=8
    o.modifiers.new('Normals','WEIGHTED_NORMAL')
    m=bpy.data.materials.new('Proxy');m.use_nodes=True;m.node_tree.nodes.get("Principled BSDF").inputs[0].default_value=(*color,1)
    o.data.materials.append(m)
green=(.075,.095,.068)
block((0,0,-.2),(2,1,2),green)
for s in [-1,1]:block((1.5*s,0,-.2),(1,1,2),green)
block((0,0,1.4),(1.2,)*3,(.86,.57,.41),.18)
sc.view_settings.exposure=-2.08
sc.render.engine='CYCLES'
sc.cycles.samples=10
sc.cycles.use_denoising=True
sc.cycles.max_bounces=3
sc.render.resolution_x=sc.render.resolution_y=800
sc.render.resolution_percentage=100
sc.world=bpy.data.worlds.new('Studio')
sc.world.color=(.24,.26,.29)
def aim(o,target):o.rotation_euler=(Vector(target)-o.location).to_track_quat('-Z','Y').to_euler()
for pos,power,r in [((-.65,-.85,1.55),48,.95),((1,-.4,.85),22,.72),((.15,1,1.28),58,.65),((0,-.8,.31),11,.55),((-.85,-.44,.02),13,.72)]:
    bpy.ops.object.light_add(type='AREA',location=pos)
    l=bpy.context.object;l.data.energy=power;l.data.shape='DISK';l.data.size=r
    aim(l,(0,0,0))
bpy.ops.object.camera_add()
cam=sc.camera=bpy.context.object
cam.data.type='ORTHO'
(root/'previews').mkdir(exist_ok=True)
for view,vec,target,scale in [('34',(-.57,-1,.16),(-.157,-.9,-.15),2.34),('back',(0,-1,0),(0,0,.03),3.22),('left',(-1,0,0),(0,-.35,.2),3.78),('front',(0,1,0),(0,0,.21),4.15),('closeup',(.45,-1,.34),(0,-.87,-.13),2.27)]:
    if view=='closeup':
        for ob in sc.objects:
            if ob.type=='MESH' and ob not in obs:ob.hide_render=True
    target=Vector(target)*.28
    cam.data.ortho_scale=scale*.28
    cam.location=target+Vector(vec)*2
    aim(cam,target)
    sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
    bpy.ops.render.render(write_still=True)
    if '--draft' in sys.argv:break

