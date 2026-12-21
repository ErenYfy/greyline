from pathlib import Path
import bpy,bmesh,json,sys
import numpy as np
from math import *
from mathutils import Vector as V
root=Path(__file__).resolve().parent
key=root.name
bpy.ops.wm.read_factory_settings(use_empty=True)
data={}
tiles=[]
def unit(v):return V(v).normalized()
X,Y,Z=V((1,0,0)),V((0,1,0)),V((0,0,1))
def loft(group,col,rows,loop=False,smooth=True):
    vs,fs,uv,sm=data.setdefault('Head_'+group,([],[],[],[]))
    n=len(rows[0]); m=len(rows)
    base=len(vs)
    vs.extend(tuple(p) for row in rows for p in row)
    def ix(i,j):return base+i%m*n+j%n
    def face(ids,t,coords):
        fs.append(ids);uv.append((t,coords));sm.append(smooth)
    a=np.array(rows)
    def lengths(d,closed):
        l=np.linalg.norm(np.diff(a,axis=d,append=np.take(a,[0],axis=d) if closed else np.take(a,[],axis=d)),axis=2).mean(axis=1-d)
        l=np.r_[0,np.cumsum(np.maximum(l,0.2))]
        return l/l[-1],l[-1]
    u,w=lengths(1,True);v,h=lengths(0,loop)
    t=[w,h,col];tiles.append(t)
    for i in range(len(v)-1):
        for j in range(n):
            pair=[(i,j),(i,j+1),(i+1,j+1),(i+1,j)]
            face([ix(k,l) for k,l in pair],t,[(u[l],v[k]) for k,l in pair])
    if not loop:
        for i in [0,m-1]:
            r=np.max(np.ptp(a[i],axis=0))
            t=[r,r,col];tiles.append(t)
            c=len(vs);vs.append(tuple(a[i].mean(axis=0)))
            def circ(j):return (.5+.5*cos(2*pi*j/n),.5+.5*sin(2*pi*j/n))
            for j in range(n):face([c,ix(i,j),ix(i,j+1)],t,[(.5,.5),circ(j),circ(j+1)])
def rect(w,h,r):
    if min(w,h)<=2.1 or (w<=36 and min(w,h)<=7):return [(w/2,h/2),(-w/2,h/2),(-w/2,-h/2),(w/2,-h/2)]
    a=w/2;b=h/2;r=min(r,a*.8,b*.8)
    return [(a-r,b),(-a+r,b),(-a,b-r),(-a,-b+r),(-a+r,-b),(a-r,-b),(a,-b+r),(a,b-r)]
def tape(g,c,path,width,thick,axis,r=1,smooth=False):
    path=list(map(V,path)); rows=[]
    for i,p in enumerate(path):
        d=unit(path[min(i+1,len(path)-1)]-path[max(0,i-1)])
        b=unit(d.cross(axis));a=b.cross(d)
        rows.append([p+x*a+y*b for x,y in rect(width,thick,r)])
    loft(g,c,rows,smooth=smooth)
def block(g,c,p,w,h,d,A=X,B=Z,r=2):
    N=A.cross(B)
    loft(g,c,[[V(p)+x*A+y*B+z*N for x,y in rect(w,h,r)] for z in (-d/2,d/2)],smooth=False)
def stud(g,c,p,N,r,h,n=12):
    N=unit(N);a=unit(N.cross(X if abs(N.x)<.8 else Y));b=N.cross(a)
    loft(g,c,[[V(p)+z*N+s*r*(a*cos(j*tau/n)+b*sin(j*tau/n)) for j in range(n)] for z,s in [(0,1),(.72*h,1),(h,.78)]])
def sat(x):return min(1,max(0,x))
def ease(x):
    t=sat(x);return t*t*(3-2*t)
def rim(t):
    a=degrees(acos(cos(t)))
    return 40+4*sin(t)**2-81*ease((a-47)/25)+83*ease((a-108)/70)
def point(t,z,off=0):
    a=degrees(acos(cos(t)))
    f=max(0,(z-65)/172)
    rad=sqrt(max(.00001,1-f**2.48))
    n=3.24-1.24*f**3
    k=(abs(sin(t))**n+abs(cos(t))**n)**(-1/n)
    ear=ease((a-47)/23)*ease((142-a)/29)*ease((54-z)/22)
    return V(((194*rad+off+18*ear)*sin(t)*k,-(207*rad+off+5*ear)*cos(t)*k,z))
T=[tau*i/48 for i in range(48)]
levels=[66,91,117,141,161,179,195,209,220,229,235,236.98]
def row(t):
    low=rim(t)
    zs=[low+(66-low)*q for q in (0,.28,.54,.67,.77,.88)]+levels
    return [point(t,z) for z in zs]+[point(t,z,-10*min(1,(237-z)/28))-Z*(10*sat((z-100)/100)) for z in reversed(zs)]
rings=list(zip(*(row(t) for t in T)))
loft('Shell',0,rings[18:]+rings[:18])
# Binding wraps around both faces of the lower edge
loft('Trim',1,[[point(t,rim(t)+z,o) for o,z in [(3,9),(3,0),(1,-3),(-11,-3),(-13,0),(-13,9),(-10,11),(0,11)]] for t in T],True)
def band(z,h,o,d,c):
    loft('Elastic',c,[[point(t,z+y,o+x) for x,y in (rect(d,h,.7) if d>2 else [(d/2,h/2),(-d/2,h/2),(-d/2,-h/2),(d/2,-h/2)])] for t in T],True,False)
band(99,41,3,5,2)
for z in (81,117):band(z,2,6,1.8,3)
for s in [-1,1]:
    for ang,z in [(51,60),(149,52)]:
        t=radians(ang*s);p=point(t,z)
        n=unit((point(t+.001,z)-point(t-.001,z)).cross(Z))
        stud('Fittings',4,p-2*n,n,11,4)
        stud('Fittings',5,p+n,n,8,5)
        block('Fittings',2,p+6*n,10,1.6,.6,Z.cross(n),Z,.4)
# Webbing over the crown
path=[]
for t in (0,pi):
    line=[point(t,z,9 if z<=117 else 3)+Z*(3*sat((z-135)/80)) for z in [79,118,141,161,179,195,209,220,229,235,236.98]]
    path+=line[::-1] if t else line
tape('Webbing',6,path,37,5,X,1,True)
for s in (-1,1):
    tape('Webbing',7,[p+s*15*X for p in path],2,6,X,.4,True)
# Front stamped shoe
def plate(x,z,w,h,d,y,c=4,r=3):
    block('Plate',c,(x,-y,z),w,h,d,X,Z,r)
plate(0,94,83,102,9,221,4,12)
plate(0,94,72,76,4,227,4,4)
for s in (-1,1):
    plate(s*36,96,7,65,8,230)
    plate(s*38,109,8,14,9,231)
    plate(0,94+s*31,66,8,10,232,5)
    plate(0,94+s*42,48,5,3,226,2)
    plate(0,94+s*45,53,4,5,228)
for s in (-1,1):
    for k in (-1,1):
        stud('Plate',4,(s*23,-229,94+17*k),-Y,5,2,8)
        stud('Plate',2,(s*23,-231,94+17*k),-Y,3,.6,8)
    plate(s*21,94,22,3,3,230,5,1)
plate(0,95,21,30,3,230,2,9)
stud('Plate',5,(0,-231,94),-Y,8,5)
plate(0,94,10,2,1,236,2)
plate(0,45,56,12,24,214,4)
plate(0,39,56,6,32,210,4)
block('Fittings',4,(0,217,73),51,61,9,X,Z,6)
for z in (52,81,98):block('Fittings',5,(0,224,z),51,7,8)
block('Fittings',4,(0,207,43),49,8,30)
G='Harness'
for s in (-1,1):
    A=s*X
    tape(G,6,[(s*177,y,z) for y,z in [(-112,39),(-116,12),(-101,-50),(-88,-91),(-96,-126)]],26,6,Y)
    tape(G,6,[(s*176,y,z) for y,z in [(109,36),(96,-12),(75,-52),(2,-77),(-89,-103)]],25,6,unit(Y-Z))
    for y,z,angle in [(-104,-45,.18),(49,-61,.32),(-91,-85,0)]:
        a=Y*cos(angle)+Z*sin(angle);b=A.cross(a)
        p=A*182+y*Y+z*Z
        for sign in (-1,1):
            block('Fittings',8,p+sign*16*a,5,34,10,a,b)
            block('Fittings',8,p+sign*14*b,30,6,10,a,b)
        block('Fittings',8,p,30,6,11,a,b)
    block('Fittings',8,A*181-Y*92-Z*110,35,27,13,Y,Z,5)
    for k in range(3):block('Fittings',4,A*188-Y*92-Z*(104+5*k),21,2,2,Y,Z,.5)
    tape(G,6,[(s*x,y,-11) for x,y in [(177,100),(169,137),(141,167),(111,178),(64,180)]],28,6,Z)
def chin(z):
    return [(s*x,y,z+dz) for s in (-1,1) for x,y,dz in ([(176,-96,15),(168,-135,10),(144,-163,4),(113,-174,0),(62,-175,0)] if s<0 else [(62,-175,0),(113,-174,0),(144,-163,4),(168,-135,10),(176,-96,15)])]
for side in [-1,1]:
    def arc(extra):
        return [(x,y,z+side*(extra+14*ease((151-abs(x))/62))) for x,y,z in chin(-138)]
    tape(G,6,arc(0)[1:-1],16,6,Z)
    tape(G,9,arc(0)[2:-2],20,8,Z,1,True)
    tape(G,7,arc(6)[2:-2],1.7,9,Z,.4)
    if side<0:continue
    for s in [-1,1]:tape(G,6,[(s*176,-94,-120),(s*168,-135,-128),(s*144,-163,-134),(s*128,-170,-136)],22,6,Z)
    for x in [-129,129]:
        a=unit(X+copysign(.34,x)*Y)
        block(G,6,(x,-169,-135),25,34,11,a,Z,4)
block(G,9,(0,181,-10),202,68,14,X,Z,17)
block(G,6,(0,189,-10),190,56,4,X,Z,15)
for s in [-1,1]:
    block(G,7,(0,192,-10+s*23),155,2,2)
    tape(G,6,[(s*68,181,-33),(s*77,180,9),(s*92,177,62)],23,6,X)
    block(G,8,(s*74,195,-10),24,57,6)
# Shelf packing with independent borders
def pack(scale):
    x=y=line=0
    for t in sorted(tiles,key=lambda t:-min(t[:2])):
        w,h=sorted([max(4,ceil(d*scale))+6 for d in t[:2]],reverse=True)
        if x+w>1024:y+=line;x=line=0
        if w>1024 or y+h>1024:return False
        t[3:]=[x,y,w,h]
        x+=w;line=max(line,h)
    return True
scale=1
while not pack(scale):scale*=.98
print('density',scale,flush=True)
colors=[(112,117,95),(83,88,73),(29,30,29),(47,47,44),(51,53,51),(78,80,76),(128,123,95),(164,151,117),(74,77,64),(99,103,84)]
rng=np.random.default_rng(42)
maps=np.zeros((4,1024,1024,4),np.float32)
maps[:,:,:,3]=1
maps[2,:,:,:3]=(.5,.5,1)
for _,__,c,x,y,w,h in tiles:
    yy,xx=np.indices((h,w))
    noise=rng.normal(size=(h,w))
    weave=c in (2,3,6,7,9)
    detail=noise*(4 if c==0 or weave else 1.8)
    if weave:detail+=4*np.cos(xx*2.7)+3*np.sin(yy*2.2+xx*.36)
    dst=maps[:,y:y+h,x:x+w,:3]
    dst[0]=np.clip((colors[c]+detail[:,:,None])/255,0,1)
    dst[1]=.64 if c in (4,5) else 0
    dx,dy=np.gradient(detail)
    normal=np.stack([-dx,-dy,np.full_like(dx,23 if c==0 else 35)],2)
    dst[2]=.5+.5*normal/np.linalg.norm(normal,axis=2,keepdims=True)
    dst[3]=(.84 if weave else .45 if c in (4,5) else .68)+noise[:,:,None]*.035
(root/'textures_pbr').mkdir(exist_ok=True)
paths={}
mat=bpy.data.materials.new('Eldmark AC')
mat.use_nodes=True
nodes=mat.node_tree.nodes
link=mat.node_tree.links.new
shader=nodes.get('Principled BSDF')
for pixels,name,socket in zip(maps,['BaseColor','Metalness','Normal','Roughness'],['Base Color','Metallic','Normal','Roughness']):
    paths[name]=f'textures_pbr/{key}_{name}.png'
    img=bpy.data.images.new(name,1024,1024,alpha=False)
    img.colorspace_settings.name='Non-Color'
    img.pixels.foreach_set(pixels.ravel())
    img.filepath_raw=str(root/paths[name]);img.file_format='PNG';img.save()
    if name=='BaseColor':img.colorspace_settings.name='sRGB';img.reload()
    tex=nodes.new('ShaderNodeTexImage');tex.image=img
    out=tex.outputs[0]
    if name=='Normal':
        bump=nodes.new('ShaderNodeNormalMap');link(out,bump.inputs[1]);out=bump.outputs[0]
    link(out,shader.inputs[socket])
rig=dict(item=key,units='m',studM=.28,axes='+X right, +Y up, +Z back',bodyCentres={'Head':[0,.392,0]},meshes={})
bounds=[];counts={};clear={}
for name,(vs,fs,uv,sm) in data.items():
    v=np.array(vs)
    m=bpy.data.meshes.new(name)
    m.from_pydata((v+[0,0,392])*.001,[],fs)
    layer=m.uv_layers.new()
    for poly,(tile,coords),smooth in zip(m.polygons,uv,sm):
        poly.use_smooth=smooth
        a,b,c,x,y,w,h=tile
        for j,(u,q) in zip(poly.loop_indices,coords):
            if a<b:u,q=q,1-u
            layer.data[j].uv=((x+3+u*(w-6))/1024,(y+3+q*(h-6))/1024)
    bm=bmesh.new();bm.from_mesh(m)
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    bmesh.ops.triangulate(bm,faces=list(bm.faces))
    if name=='Head_Elastic':
        bm.normal_update()
        for f in bm.faces:f.smooth=True
        for e in bm.edges:e.smooth=e.calc_face_angle(0)<.5
    bm.to_mesh(m);bm.free();m.update()
    ob=bpy.data.objects.new(name,m);bpy.context.collection.objects.link(ob)
    ob.select_set(True);m.materials.append(mat)
    tri=v[[list(p.vertices) for p in m.polygons]]
    # Closest point to the inner cube by conditional gradient with a support bound
    p=tri.mean(axis=1)
    best=np.full(len(p),-1e6)
    for j in range(120):
        n=p-np.clip(p,-96,96)
        n/=np.maximum(1e-8,np.linalg.norm(n,axis=1,keepdims=True))
        dot=(tri*n[:,None,:]).sum(2)
        best=np.maximum(best,dot.min(1)-96*abs(n).sum(1)-72)
        d=tri[np.arange(len(p)),dot.argmin(1)]-p
        lo=np.zeros((len(p),1));hi=lo+1
        for k in range(12):
            mid=(lo+hi)/2;q=p+mid*d
            neg=((q-np.clip(q,-96,96))*d).sum(1,keepdims=True)<0
            lo=np.where(neg,mid,lo);hi=np.where(neg,hi,mid)
        p+=lo*d
        if j>3 and best.min()>0:break
    clear[name]=best.min()
    counts[name]=len(tri)
    print(name,len(tri),best.min(),p[best.argmin()],flush=True)
    bounds.extend([v.min(0),v.max(0)])
    rv=v[:,[0,2,1]]*.001
    rig['meshes'][name]=dict(part='Head',min=rv.min(0).tolist(),max=rv.max(0).tolist(),tris=len(tri))
print(sum(counts.values()),np.ptp(bounds,axis=0),flush=True)
(root/'rig.json').write_text(json.dumps(rig,indent=2))
(root/'pbr.json').write_text(json.dumps(dict.fromkeys(counts,paths),indent=2))
bpy.ops.export_scene.fbx(filepath=str(root/(key+'.fbx')),axis_forward='-Z',axis_up='Y',use_space_transform=True,bake_space_transform=True,apply_unit_scale=False,global_scale=.0357142857,use_triangles=True,bake_anim=False,object_types={'MESH'},use_selection=True)
# Read back the exchange file and check every chart, including cap fans
from io_scene_fbx import parse_fbx
tree,_=parse_fbx.parse(str(root/(key+'.fbx')))
objects=next(n for n in tree.elems if n.id==b'Objects')
for model in objects.elems:
    if model.id!=b'Model':continue
    for props in model.elems:
        if props.id!=b'Properties70':continue
        for prop in props.elems:
            if prop.props[0] in (b'Lcl Translation',b'Lcl Rotation',b'Lcl Scaling'):
                assert np.allclose(prop.props[-3:],1 if prop.props[0]==b'Lcl Scaling' else 0)
original=set(bpy.context.scene.objects)
bpy.ops.wm.fbx_import(filepath=str(root/(key+'.fbx')))
uvs=[]
for ob in set(bpy.context.scene.objects)-original:
    m=ob.data
    print('readback',ob.name,tuple(ob.dimensions),tuple(ob.scale),flush=True)
    assert len(m.uv_layers)==1 and len(m.polygons)==counts[ob.name.split(".")[0]]

    uvs.extend([[tuple(m.uv_layers.active.data[j].uv) for j in p.loop_indices] for p in m.polygons])
for ob in set(bpy.context.scene.objects)-original:bpy.data.objects.remove(ob,do_unlink=True)
u=np.array(uvs)
assert u.min()>0 and u.max()<1 and len(u)<10000 and min(clear.values())>0
low=u.min(1);high=u.max(1)
edges=np.roll(u,1,axis=1)-u
axes=edges[:,:,::-1]*[1,-1]
axes/=np.linalg.norm(axes,axis=2,keepdims=True)
overlaps=0
for i in range(0,len(u),128):
    a,b=np.where(((low[i:i+128,None,:]<high)&(high[i:i+128,None,:]>low)).all(2))
    a+=i
    mask=a<b
    a,b=a[mask],b[mask]
    ax=np.concatenate([axes[a],axes[b]],axis=1).transpose(0,2,1)
    l=u[a]@ax;r=u[b]@ax
    overlaps+=int(((l.min(1)<r.max(1)-1e-10)&(r.min(1)<l.max(1)-1e-10)).all(1).sum())
print('UV overlaps',overlaps,flush=True)
assert overlaps==0
def dummy():
    def add(p,sz,r,color,eye=False):
        if eye:
            bpy.ops.mesh.primitive_uv_sphere_add(location=p)
            bpy.context.object.scale=sz
        else:
            bpy.ops.mesh.primitive_cube_add(size=1,location=p)
            bpy.context.object.dimensions=sz
            bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
            b=bpy.context.object.modifiers.new('Round','BEVEL');b.width=r;b.segments=16
            bpy.context.object.modifiers.new('Smooth','WEIGHTED_NORMAL')
        m=bpy.data.materials.new('Studio');m.use_nodes=True;m.node_tree.nodes.get('Principled BSDF').inputs['Base Color'].default_value=(*color,1)
        bpy.context.object.data.materials.append(m)
    skin=(.62,.37,.22);dark=(.044,.022,.015)
    add((0,0,.392),(.336,)*3,.072,skin)
    add((0,0,.04),(.56,.28,.34),.043,(.17,.2,.22))
    add((0,0,.212),(.17,.17,.08),.02,skin)
    for x in [-.061,.061]:
        add((x,-.1682,.391),(.012,.001,.014),0,dark,True)
        add((x,-.1686,.414),(.059,.002,.006),.0009,dark)
    add((0,-.1682,.307),(.037,.001,.0035),0,dark,True)
sc=bpy.context.scene
sc.view_settings.exposure=-1.72
sc.render.engine='CYCLES'
quick='quick' in sys.argv
sc.cycles.samples=4 if quick else 16
sc.cycles.use_denoising=True
sc.cycles.max_bounces=3
sc.render.resolution_x=sc.render.resolution_y=480 if quick else 800
sc.render.resolution_percentage=100
sc.world=bpy.data.worlds.new('Studio')
sc.world.color=(.09,.13,.19)
def aim(o,target):o.rotation_euler=(V(target)-o.location).to_track_quat('-Z','Y').to_euler()
for pos,power,r in [((-.65,-.85,1.55),48,.95),((1,-.4,.85),22,.72),((.15,1,1.28),58,.65),((0,-.8,.31),11,.55)]:
    bpy.ops.object.light_add(type='AREA',location=pos)
    l=bpy.context.object
    l.data.energy=power;l.data.shape='DISK';l.data.size=r
    aim(l,(0,0,.405))
bpy.ops.object.camera_add()
cam=sc.camera=bpy.context.object
cam.data.type='ORTHO'
(root/'previews').mkdir(exist_ok=True)
for view,vec in [('closeup',(.73,-1,.49)),('34',(.77,-1,.18)),('left',(1,0,0)),('front',(0,-1,0)),('back',(0,1,0))]:
    if quick and view not in ('34','left'):continue
    if view=='34':dummy()
    target=(0,0,.43 if view=='closeup' else .405)
    cam.data.ortho_scale=.56 if view=='closeup' else .597
    cam.location=V(target)+V(vec)*2
    aim(cam,target)
    sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
    bpy.ops.render.render(write_still=True)

