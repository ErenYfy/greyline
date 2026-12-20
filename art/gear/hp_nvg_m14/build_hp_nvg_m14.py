"""Blender 5.3 -b -t 8 -P build_hp_nvg_m14.py. Design coordinates: mm, right/forward/up."""
import bpy, json, sys
import numpy as np
from pathlib import Path
from math import *
from mathutils import Vector
from io_scene_fbx import parse_fbx
root=Path(__file__).resolve().parent
item=root.name
for d in ['textures_pbr','previews']:(root/d).mkdir(exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
V=Vector
X,Y,Z=map(V,[(1,0,0),(0,1,0),(0,0,1)])
pivot=V((0,266,125))
angle=162
def rotate(v,a):
    x,y,z=v-pivot
    t=radians(a)
    return pivot+V((x,y*cos(t)-z*sin(t),z*cos(t)+y*sin(t)))
def world(p):return (-p.x*.001,-p.y*.001,(392+p.z)*.001)
pal=[
 ('26292E',.47,0),('181B20',.55,0),('303237',.5,0),
 ('27292C',.46,.35),('20232A',.37,.68),('42454A',.35,.8),
 ('111317',.67,0),('184589',.095,.56),('183048',.14,.42),('96958D',.39,0),('191B1E',.5,0)]
groups={}
charts=[]
group='Base'
# Each mantle unwraps to one strip; caps use planar projections.
def loft(rows,m,smooth=True,caps=True):
    verts,faces,shade=groups.setdefault(group,[[],[],[]])
    n=len(rows[0])
    ids=[]
    for row in rows:
        ids.append(list(range(len(verts),len(verts)+n)))
        verts.extend([p for p in row])
    width=max(sum((p-r[j-1]).length for j,p in enumerate(r)) for r in rows)
    def face(idx,uv,sm):
        faces.append(idx);shade.append(sm)
        return (group,len(faces)-1,uv)
    patch=[];v=0
    for i,(r,s) in enumerate(zip(rows,rows[1:])):
        d=max((b-a).length for a,b in zip(r,s))
        for j in range(n):
            k=(j+1)%n
            u=j*width/n;w=(j+1)*width/n
            patch.append(face([ids[i][j],ids[i][k],ids[i+1][k],ids[i+1][j]],[(u,v),(w,v),(w,v+d),(u,v+d)],smooth))
        v+=d
    charts.append((width,v,m,patch))
    if not caps:return
    for i in [0,-1]:
        r=rows[i]
        a=(r[1]-r[0]).normalized()
        b=(r[n//2]-r[0]);b=(b-a*b.dot(a)).normalized()
        uv=np.array([[(p-r[0]).dot(t) for t in (a,b)] for p in r])
        uv-=uv.min(0)
        step=1 if i else -1
        charts.append((*uv.max(0),m,[face(ids[i][::step],uv[::step],False)]))
def turned(p,axis,profile,m,n=20,flute=0,caps=True):
    axis=axis.normalized()
    a=Z if abs(axis.z)<.95 else X
    b=axis.cross(a).normalized();a=b.cross(axis)
    rows=[]
    for h,r in profile:
        rows.append([V(p)+axis*h+(a*cos(j*tau/n)+b*sin(j*tau/n))*(r-flute*(j%2)) for j in range(n)])
    loft(rows,m,not flute,caps)
def box(p,d,m,c=2,tilt=0,yaw=0):
    x,y,z=[i/2 for i in d];c=min(x*.7,y*.7,z*.7,c)
    a=X*cos(yaw)-Y*sin(yaw);f=X*sin(yaw)+Y*cos(yaw)
    b=f*cos(tilt)+Z*sin(tilt);up=a.cross(b)
    rows=[]
    for h,e in [(-z,c*.55),(-z+c*.55,0),(z-c*.55,0),(z,c*.55)]:
        u=x-e;v=y-e;k=c-e*.6
        rows.append([V(p)+a*i+b*j+up*h for i,j in [(-u+k,-v),(u-k,-v),(u,-v+k),(u,v-k),(u-k,v),(-u+k,v),(-u,v-k),(-u,-v+k)]])
    loft(rows,m,False)
# Socket plate parallel to Caiman receiver
pitch=atan(.29)
box((0,226,121),(30,12,43),4,2,pitch)
box((0,235,121),(54,13,65),0,3,pitch)
box((0,248,99),(49,12,10),4,2,pitch)
for s in [-1,1]:
    box((s*23,248,125),(11,43,29),0,4,.09)
    turned(pivot,s*X,[(17,15),(28,15),(31,12),(31,8),(32,8)],4,16)
    turned(pivot,s*X,[(32,6),(33,6)],5,10)
    turned(pivot,s*X,[(33,3),(33.5,3)],6,6)
group='Link'
turned(pivot,X,[(-18,14),(18,14)],4)
# Open fork, latch and fore-aft carriage
for s in [-1,1]:
    box((s*14,266,96),(7,22,60),0,3)
    turned((0,266,69),s*X,[(12,11),(20,11),(22,9)],4,12)
    turned((0,266,69),s*X,[(22,5),(23,5)],5,6)
    box((s*21,291,66),(6,84,17),0,2)
    turned((s*20,291,75),Y,[(-40,4),(40,4)],5,10)
    for y in (254,328):box((s*20,y,74),(10,9,13),4,1)
box((0,270,77),(26,16,34),4,3)
box((0,283,85),(25,12,8),0,2)
box((0,293,62),(41,82,10),4)
box((0,306,54),(37,42,10),6)
box((0,306,48),(43,38,7),0)
group='JArm'
# Arm curves around the inner side of the monocular
def beam(a,b,w):
    a,b=V(a),V(b);v=b-a
    box((a+b)/2,(w,26,v.length+8),0,3,tilt=0)
beam((0,306,46),(0,306,12),21)
turned((0,306,33),Y,[(-19,12),(16,12),(18,10)],4,16)
turned((0,306,33),Y,[(18,9),(24,9)],1,24,1.3)
turned((0,306,33),Y,[(24,5),(25,5)],5,8)
box((9,306,8),(33,26,22),0,4)
turned((0,306,8),X,[(-15,13),(24,13)],4,16)
turned((0,306,8),X,[(-23,15),(-14,15)],1,32,1.8)
turned((0,306,8),X,[(-25,8),(-23,8)],5,12)
box((-25,306,8),(3,12,3),6,.5)
group='Housing'
C=V((-61,0,-1))
def tube(prof,m,n=24,f=0,caps=True):turned(C,Y,prof,m,n,f,caps)
tube([(261,34),(265,38),(272,38),(275,36),(338,36),(343,33),(350,33)],0)
box((-61,307,-16),(73,66,45),0,8)
box((-61,307,-35),(71,68,8),1,3)
for i in range(-2,3):
    t=i*.38
    turned(C+36*(Z*cos(t)+X*sin(t)),Y,[(282,1.6),(330,1.6)],0,7)
for x in (-94,-28):
    for y in (278,336):
        turned((x,y,-41),Z,[(0,5),(55,5),(59,3)],0,10)
        turned((x,y,-41),-Z,[(0,3),(1,3)],5,8)
for x in (-97, -25):
    turned((x,306,7),X,[(-3,14),(3,14)],1,16)
# Flat identification plate
loft([[V((x,y,z)) for y,z in [(285,-25),(328,-25),(328,-8),(285,-8)]] for x in (-99,-97)],10,False)
group='Power'
box((-61,307,-46),(64,64,21),0,6)
B=V((-74,0,-55))
turned(B,Y,[(260,14),(265,18),(336,18),(342,19)],0,20)
turned(B,Y,[(341,17),(345,19),(365,19),(368,16)],1,40,1.35)
turned(B,Y,[(367,15),(369,14),(369,6),(371,5)],0,16)
box((-74,371,-55),(7,1.5,2),6,.4)
for y,s in [(339,1),(275,-1)]:
    p=V((-43,y,-49))
    turned(p,s*Y,[(0,10),(6,10),(7,8)],4,14)
    turned(p,s*Y,[(7,9),(20,9),(21,8)],1,24,1.1)
    box(p+s*Y*21,(2,1,7),9,.4)
for x in [-82,-93]:
    turned((x,340,-26),Y,[(0,5),(4,5),(5,4)],6,12)
    turned((x,345,-26),Y,[(0,3),(1,2)],8,10)
# Retaining line anchored at the housing and cap eyelet
turned((-94,285,-40),-Z,[(0,2.4),(9,2.4)],5,8)
turned((-74,370,-55),Y,[(0,3),(4,3)],4,10)
ps=list(map(V,[(-94,285,-47),(-97,298,-60),(-98,319,-72),(-96,345,-78),(-90,363,-77),(-82,373,-68),(-74,373,-55)]))
rows=[]
for i,p in enumerate(ps):
    t=(ps[min(i+1,len(ps)-1)]-ps[max(i-1,0)]).normalized()
    a=X.cross(t).normalized();b=t.cross(a)
    rows.append([p+1.15*(a*cos(j*pi/3)+b*sin(j*pi/3)) for j in range(6)])
loft(rows,6)
turned((-100,306,7),-X,[(0,8),(2,8)],4,12)
turned((-102,306,7),-X,[(0,5),(1,5)],6,8)
group='Focus'
tube([(349,32),(355,32),(357,30),(368,30)],4)
tube([(363,30),(366,34),(393,34),(396,31),(396,27),(390,26)],1,32,0,False)
for i in range(16):
    t=tau*i/16
    for y in (373,387):
        radial=Z*cos(t)+X*sin(t)
        side=X*cos(t)-Z*sin(t)
        loft([[C+Y*(y+j)+radial*r+side*i for i,j in [(-4,-5),(4,-5),(4,5),(-4,5)]] for r in (33,35.6)],0,False)
tube([(385,27),(391,27),(391,24),(388,23)],6,24,0,False)
tube([(240,32),(243,36),(257,36),(260,33)],1,48,1.8)
tube([(232,33),(235,36),(240,36),(241,32)],4)
group='Optics'
tube([(384,24),(388,23),(390,17),(391,9)],7)
tube([(231,17),(234,25),(237,25)],8)
group='Eyecup'
# Sculpted rubber lip with a deep cutaway under the helmet rim
rows=[]
for y,r,k in [(235,34,0),(230,35,0),(226,30,0),(218,30,0),(214,35,0),(208,36,0),(201,41,1),(186,46,1),(182,45,1),(182,42,1),(202,37,1),(210,31,0),(216,26,0),(236,26,0)]:
    row=[]
    for i in range(24):
        t=tau*i/24
        row.append(C+Y*(y+k*(7-7*cos(t))+max(0,-sin(t)-.27)*max(0,229-y)*1.32)+X*r*cos(t)-Z*r*sin(t))
    rows.append(row)
loft(rows[::-1],6,True,False)
print('triangles',[(k,sum(len(f)-2 for f in g[1])) for k,g in groups.items()],flush=True)
# Pack independent chart rectangles with two pixels of bleed on each side.
charts=[(w*3,h*3,m,[(g,i,np.array(u)*3) for g,i,u in patch]) if m==10 and len(patch)==1 else (w,h,m,patch) for w,h,m,patch in charts]
charts.sort(key=lambda c:-c[1])
for scale in np.arange(2,.2,-.025):
    x=y=row=0;slots=[]
    for w,h,m,patch in charts:
        W,H=ceil(w*scale)+5,ceil(h*scale)+5
        if x+W>1024:y+=row;x=row=0
        if y+H>1024 or W>1024:break
        slots.append((x,y,W,H));x+=W;row=max(row,H)
    else:break
assert len(slots)==len(charts)
mask=np.full((1024,1024),-1,int)
uvs={}
for (w,h,m,patch),(x,y,W,H) in zip(charts,slots):
    region=mask[y:y+H,x:x+W]
    assert (region==-1).all()
    region[:]=m
    for g,i,u in patch:uvs[g,i]=(np.array(u)*scale+[x+2.5,y+2.5])/1024
# Bold sans lettering on the outboard cap, with dedicated texel density
glyphs=[
[24,24,24,24,24,24,31],[0,0,27,27,27,27,15],
[0,0,126,107,107,107,107],[3,0,3,3,3,3,3],
[0,0,27,27,27,14,4],[0,0,14,3,15,27,15],
[0,0,30,27,27,27,27],[0,0,14,27,31,24,15]]
word=np.zeros((7,47),bool)
col=0
for glyph in glyphs:
    width=max(glyph).bit_length()
    for j,line in enumerate(glyph):
        for i in range(width): word[6-j,col+i]=line>>(width-1-i)&1
    col+=width+1
for (w,h,m,patch),(x,y,W,H) in zip(charts,slots):
    if m==10 and len(patch)==1:
        size=max(1,int(w*scale*.82/col))
        ink=np.repeat(np.repeat(word[:,:col][:,::-1],size,0),size,1)
        u=x+(W-ink.shape[1])//2
        v=y+(H-ink.shape[0])//2
        mask[v:v+ink.shape[0],u:u+ink.shape[1]][ink]=9
mask[mask<0]=1
rng=np.random.default_rng(18)
noise=rng.normal(size=mask.shape)
grain=noise+np.roll(noise,1,0)*.32+np.roll(noise,1,1)*.32
rgb=np.array([list(bytes.fromhex(c)) for c,r,m in pal])[mask]/255
rough=np.array([r for c,r,m in pal])[mask]
metal=np.array([m for c,r,m in pal])[mask]
amp=np.where(mask<3,1,.42)*np.where((mask==7)|(mask==8),.05,1)
normal=np.stack([.5+amp*t*.018 for t in np.gradient(grain)]+[np.ones_like(noise)],2)
paths={}
for key,data in [('BaseColor',rgb+(grain*amp*.012)[:,:,None]),('Normal',normal),('Roughness',rough+grain*amp*.032),('Metalness',metal)]:
    path='textures_pbr/'+item+'_'+key+'.png'
    paths[key]=path
    im=bpy.data.images.new(key,1024,1024,alpha=False)
    im.colorspace_settings.name='Non-Color'
    rgba=np.ones((1024,1024,4),np.float32)
    rgba[:,:,:3]=np.clip(data if data.ndim==3 else data[:,:,None],0,1)
    im.pixels.foreach_set(rgba.ravel());im.filepath_raw=str(root/path);im.save()
def material(o,folder,files):
    mat=bpy.data.materials.new(o.name)
    mat.use_nodes=True
    nt=mat.node_tree;bs=nt.nodes.get('Principled BSDF')
    for key,path in files.items():
        n=nt.nodes.new('ShaderNodeTexImage')
        n.image=bpy.data.images.load(str(folder/path),check_existing=True)
        n.image.colorspace_settings.name='sRGB' if key=='BaseColor' else 'Non-Color'
        out=n.outputs[0]
        if key=='Normal':
            nm=nt.nodes.new('ShaderNodeNormalMap')
            nt.links.new(out,nm.inputs['Color']);out=nm.outputs[0]
        nt.links.new(out,bs.inputs[{'BaseColor':'Base Color','Metalness':'Metallic'}.get(key,key)])
    o.data.materials.clear();o.data.materials.append(mat)
def pose(g,a):
    return [rotate(p,a) if g!='Base' else p for p in groups[g][0]]
obs={}
for g,(verts,faces,shade) in groups.items():
    name='Head_'+g
    me=bpy.data.meshes.new(name)
    me.from_pydata([world(p) for p in pose(g,angle)],[],faces)
    layer=me.uv_layers.new()
    for i,f in enumerate(me.polygons):
        f.use_smooth=shade[i]
        for j,u in zip(f.loop_indices,uvs[g,i]):layer.data[j].uv=u
    me.update()
    o=obs[g]=bpy.data.objects.new(name,me)
    bpy.context.collection.objects.link(o);o.select_set(True)
    material(o,root,paths)
file=str(root/(item+'.fbx'))
bpy.ops.export_scene.fbx(filepath=file,axis_forward='-Z',axis_up='Y',use_space_transform=True,bake_space_transform=True,apply_unit_scale=False,global_scale=.0357142857,use_triangles=True,bake_anim=False,object_types={'MESH'},use_selection=True,path_mode='STRIP')
def children(n,key):return [e for e in n.elems if e.id==key]
records=children(parse_fbx.parse(file)[0],b'Objects')[0]
for model in children(records,b'Model'):
    for p in children(children(model,b'Properties70')[0],b'P'):
        if p.props[0].startswith(b'Lcl '):assert np.allclose(p.props[4:],float(p.props[0]==b'Lcl Scaling'),atol=1e-6)
meshes={}
uvtri=[]
for geo in children(records,b'Geometry'):
    assert len(children(geo,b'LayerElementUV'))==1
    a=np.array(children(geo,b'Vertices')[0].props[0]).reshape(-1,3)*.28
    g=next(k for k in groups if len(groups[k][0])==len(a) and np.allclose(a,[(x,z,-y) for x,y,z in map(world,pose(k,angle))],atol=1e-6))
    r=a*[-1,1,-1]-[0,.392,0]
    ix=np.array(children(geo,b'PolygonVertexIndex')[0].props[0]).reshape(-1,3)
    assert (ix[:,2]<0).all() and (ix[:,:2]>=0).all()
    layer=children(geo,b'LayerElementUV')[0]
    tex=np.array(children(layer,b'UV')[0].props[0]).reshape(-1,2)
    uvtri.extend(tex[np.array(children(layer,b'UVIndex')[0].props[0]).reshape(-1,3)])
    meshes['Head_'+g]=dict(part='Head',min=r.min(0).tolist(),max=r.max(0).tolist(),tris=len(ix))
assert len(meshes)==len(groups)
rig=dict(item=item,units='m',studM=.28,axes='roblox: +X character right, +Y up, +Z back (front -Z)',bodyCentres={'Head':[0,.392,0]},meshes=meshes,hinge=dict(pivot=[0,.125,-.266],space='Head local metres',axis=[1,0,0],upDegrees=angle,downDegrees=0,exportPose='up',moving=[o.name for g,o in obs.items() if g!='Base']))
for key,obj in [('rig',rig),('pbr',{n:paths for n in meshes})]:(root/(key+'.json')).write_text(json.dumps(obj,indent=2)+'\n')
total=sum(m['tris'] for m in meshes.values())
print('TOTAL',total,flush=True)
# Check triangle interiors in the serialized atlas using separating axes.
uv=np.array(uvtri)*1024
assert uv.min()>=0 and uv.max()<=1024
low=uv.min(1);high=uv.max(1)
pairs=[]
for i in low[:,0].argsort():
    j=np.where((low[:,0]<high[i,0])&(high[:,0]>low[i,0])&(low[:,1]<high[i,1])&(high[:,1]>low[i,1])&(np.arange(total)>i))[0]
    pairs.extend((i,k) for k in j)
overlap=0
for start in range(0,len(pairs),10000):
    a,b=uv[np.array(pairs[start:start+10000]).T]
    edges=np.concatenate([t-np.roll(t,1,1) for t in (a,b)],1)
    axes=edges[:,:,::-1]*[1,-1]
    axes/=np.linalg.norm(axes,axis=2,keepdims=True)
    u,v=[t@axes.transpose(0,2,1) for t in (a,b)]
    overlap+=np.all(np.minimum(u.max(1),v.max(1))-np.maximum(u.min(1),v.min(1))>1e-6,axis=1).sum()
print('UV overlaps',overlap,flush=True)
assert overlap==0
assert total<8000
# The support plane normal of the closest point gives a lower bound for
# every vertex and therefore for every triangle. Iterate to contact.
lines=['# Lumivane M-14 checks','', 'Head-local bounds in studs, including the receiver.', '',
'Pose | Width | Height | Depth | Minimum head gap (mm)','---|---:|---:|---:|---:']
for label,a in [('Up',angle),('Down',0)]:
    pts=np.array([list(p) for g in groups for p in pose(g,a)])
    # Search the YZ projection for a supporting plane tangent to
    # the upper front corner of the core. Verify an actual mesh witness.
    q=pts[pts[:,1].argmin()].copy()
    lo=1e6
    for part in groups:
        sub=np.array([list(p) for p in pose(part,a)])
        A,B=0,pi/2
        for _ in range(60):
            t=(A+B)/2
            n=np.array([0,cos(t),sin(t)])
            dot=sub@n
            q=sub[dot.argmin()]
            if (q[2]-96)*cos(t)>(q[1]-96)*sin(t):A=t
            else:B=t
        lo=min(lo,dot.min()-96*abs(n).sum())
    hi=1e6
    for g,o in obs.items():
        vs=np.array([list(p) for p in pose(g,a)])
        for edge in o.data.edges:
            u,v=vs[list(edge.vertices)]
            d=v-u
            target=np.array([0,96,96])
            p=u+d*np.clip((target-u)@d/(d@d),0,1)
            hi=min(hi,np.linalg.norm(p-np.clip(p,-96,96)))
    print('gap bounds',label,lo,hi,flush=True)
    assert hi-lo<.005 and lo>72
    w,d,h=np.ptp(pts,axis=0)/280
    lines.append(f'{label} | {w:.4f} | {h:.4f} | {d:.4f} | {lo-72:.2f}')
lines+=['','Zero body intersections. The 336 mm rounded head is a 192 mm core plus a 72 mm radius. A supporting plane bounds the gap to within 0.005 mm. The torso ends at head-local height -168 mm, farther away in both poses.','', 'FBX mesh | Triangles','---|---:']+[f"{k} | {m['tris']}" for k,m in meshes.items()]+[f'**Total** | **{total}**','','Identity FBX transforms and one UV set per mesh. Zero UV overlaps across the atlas (separating-axis test on exported triangles). Each chart has a unique padded rectangle. Mantle strips use successive intervals and planar end caps have separate charts.']
(root/'README.md').write_text("""# Lumivane M-14 Monocular

A single black PVS-14-style monocular hangs from a J-arm and sliding carriage on a forked flip mount. The molded body carries a ribbed objective focus ring, blue-coated optics, a diopter collar, a contoured rubber eyecup and an integral battery housing with a tethered cap. The side plate carries the baked Lumivane wordmark.

The raised FBX attaches to Head. Keep Head_Base fixed and rotate the moving meshes listed in rig.json by -162 degrees about the Head-local X hinge to deploy over the left eye. The optical axis is 61 mm left and 1 mm below head centre. Divide metre values by 0.28 for studs.

Run Blender 5.3 with `-b -t 8 -P build_hp_nvg_m14.py`. The Wrenfold Caiman FBX and mannequin are preview and fit references only. Proportions are estimated from product photos and scaled for R15. The hinge angle and eyecup cutaway are fitted to this helmet.
""")
sc=bpy.context.scene
sc.view_settings.exposure=-1.22
sc.render.engine='CYCLES'
sc.cycles.samples=12
sc.cycles.use_denoising=True
sc.cycles.max_bounces=3
sc.render.resolution_x=sc.render.resolution_y=800
sc.render.resolution_percentage=100
sc.world=bpy.data.worlds.new('Studio')
sc.world.color=(.24,.26,.29)
def aim(o,target):o.rotation_euler=(V(target)-o.location).to_track_quat('-Z','Y').to_euler()
for pos,power,r in [((-.65,-.85,1.55),48,.95),((1,-.4,.85),22,.72),((.15,1,1.28),58,.65),((0,-.8,.31),11,.55)]:
    bpy.ops.object.light_add(type='AREA',location=pos)
    l=bpy.context.object
    l.data.energy=power;l.data.shape='DISK';l.data.size=r
    aim(l,(0,0,.413))
bpy.ops.object.camera_add()
cam=sc.camera=bpy.context.object
cam.data.type='ORTHO'
def render(view,vec,target,scale):
    cam.data.ortho_scale=scale
    cam.location=V(target)+V(vec)*(1.47 if view=='34' else 2)
    aim(cam,target)
    if view=='closeup':cam.rotation_euler.rotate_axis('Z',pi)
    sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
    bpy.ops.render.render(write_still=True)
render('closeup',(1,.64,.65),(.039,-.299,.603),.352)
helmet=root.parent/'helmet_wrenfold_caiman_bump'
if not helmet.exists():helmet=root.parent/'helmet_bump_tn'
maps=json.loads((helmet/'pbr.json').read_text())
bpy.ops.import_scene.fbx(filepath=str(helmet/(helmet.name+'.fbx')),use_image_search=False)
parts=list(bpy.context.selected_objects)
shell=next(o for o in parts if o.name=='Head_Shell')
factor=.406/shell.dimensions.x
for o in parts:
    o.scale*=factor;o.location*=factor
    material(o,helmet,maps[o.name])
from mathutils.bvhtree import BVHTree
bpy.context.view_layer.update()
# For disjoint triangles the minimum occurs on a vertex/face or edge/edge pair.
def surface(o,vs):
    me=o.data
    me.calc_loop_triangles()
    faces=[t.vertices[:] for t in me.loop_triangles]
    edges=np.unique(np.sort(np.array(faces)[:,[[0,1],[1,2],[2,0]]].reshape(-1,2),1),axis=0)
    return BVHTree.FromPolygons(vs,faces,all_triangles=True),vs,np.array(vs)[edges]
def distance(A,B):
    t,p,e=A
    u,q,f=B
    assert not t.overlap(u)
    best=min(min(t.find_nearest(v)[3] for v in q),min(u.find_nearest(v)[3] for v in p))
    lower,upper=f.min(1),f.max(1)
    e=e[((e.max(1)+best>=lower.min(0))&(e.min(1)-best<=upper.max(0))).all(1)]
    for x,y in e:
        candidates=f[((lower<=np.maximum(x,y)+best)&(upper>=np.minimum(x,y)-best)).all(1)]
        if not len(candidates):continue
        a=y-x;b=candidates[:,1]-candidates[:,0];w=x-candidates[:,0]
        n=np.cross(a,b)
        den=(n*n).sum(1)
        s=(np.cross(b,w)*n).sum(1)
        r=(np.cross(a,w)*n).sum(1)
        k=(s>0)&(s<den)&(r>0)&(r<den)
        if k.any():best=min(best,(abs((w[k]*n[k]).sum(1))/np.sqrt(den[k])).min())
    return best*1000
helm=[surface(o,[o.matrix_world@v.co for v in o.data.vertices]) for o in parts]
lines+=['','Wrenfold Caiman clearance in mm from triangulated surfaces, including edge pairs. No helmet intersections in either pose.','','Pose | Fixed receiver | Moving assembly','---|---:|---:']
for label,a in [('Up',angle),('Down',0)]:
    gaps={}
    for g,o in obs.items():
        model=surface(o,[V(world(p)) for p in pose(g,a)])
        gaps[g]=min(distance(model,h) for h in helm)
    print('FIT',label,gaps,flush=True)
    base=gaps.pop('Base')
    lines.append(f'{label} | {base:.3f} | {min(gaps.values()):.3f}')
(root/'CHECKS.md').write_text('\n'.join(lines)+'\n')
def proxy(p,d,r,color,eye=False):
    if eye:bpy.ops.mesh.primitive_uv_sphere_add(segments=24,ring_count=12,location=p)
    else:bpy.ops.mesh.primitive_cube_add(size=1,location=p)
    o=bpy.context.object;o.dimensions=d
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    if r:
        mod=o.modifiers.new('Round','BEVEL');mod.width=r;mod.segments=16
        o.modifiers.new('Normals','WEIGHTED_NORMAL')
    m=bpy.data.materials.new('Proxy');m.use_nodes=True;m.node_tree.nodes.get('Principled BSDF').inputs['Base Color'].default_value=(*color,1)
    o.data.materials.append(m)
proxy((0,0,.392),(.336,)*3,.072,(.86,.57,.41))
proxy((0,0,0),(.56,.28,.448),.026,(.075,.095,.068))
ink=(.052,.029,.022)
for s in [-1,1]:
    proxy((s*.061,-.1682,.391),(.024,.002,.028),0,ink,True)
    proxy((s*.061,-.1686,.414),(.059,.002,.006),.0009,ink)
proxy((0,-.1682,.307),(.074,.002,.007),0,ink,True)
cam.data.type='PERSP'
cam.data.lens=89
render('34',(.62,-1,.18),(0,-.112,.46),.58)
cam.data.type='ORTHO'
render('left',(1,0,0),(0,-.11,.46),.735)
render('front',(0,-1,0),(0,0,.485),.593)
render('back',(0,1,0),(0,0,.485),.593)
for g,o in obs.items():
    for v,p in zip(o.data.vertices,pose(g,0)):v.co=world(p)
    o.data.update()
render('down',(.55,-1,.13),(0,-.09,.423),.575)



