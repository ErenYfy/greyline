"""Blender 5.3 -b -t 8 -P build_hp_quad18_nvg.py. Design coordinates: mm, right/forward/up."""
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
pivot=V((0,246,119))
angle=126
def rotate(v,a):
    x,y,z=v-pivot
    t=radians(a)
    return pivot+V((x,y*cos(t)-z*sin(t),z*cos(t)+y*sin(t)))
def world(p):return (-p.x*.001,-p.y*.001,(392+p.z)*.001)
pal=[
 ('B8A888',.48,0),('A18F70',.54,0),('B6A480',.47,0),
 ('665840',.46,.35),('191B20',.39,.76),('343841',.35,.8),
 ('101117',.62,0),('2A3A9A',.14,.42),('1B286F',.18,.44),('565760',.29,.87)]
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
        verts.extend([p+20*Y if group in ('Bridge','Housing','Optics') else p for p in row])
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
def cable(points):
    ps=list(map(V,points));rows=[]
    for i,p in enumerate(ps):
        t=(ps[min(i+1,len(ps)-1)]-ps[max(i-1,0)]).normalized()
        a=X.cross(t).normalized();b=t.cross(a)
        rows.append([p+2.2*(a*cos(j*pi/4)+b*sin(j*pi/4)) for j in range(8)])
    loft(rows,6)
# Receiver and stationary knuckles
box((0,215,114),(30,30,52),4,3,.30)
box((0,229,111),(54,14,44),5,4,.30)
box((0,239,94),(49,13,9),4,2,.30)
for s in [-1,1]:
    box((s*24,239,123),(10,22,25),4,2)
    turned(pivot,s*X,[(18,13),(29,13),(31,11),(31,7),(32,7)],5,16)
    turned(pivot,s*X,[(32,5),(33,5)],6,10)
group='Link'
turned(pivot,X,[(-18,14),(18,14)],4)
box((0,248,88),(31,24,74),4,4,-.08)
for s in [-1,1]:
    box((s*15,248,89),(5,26,57),5,2,-.08)
    turned((s*17,250,65),s*X,[(0,8),(3,8),(4,6)],5,12)
    turned((s*21,250,65),s*X,[(0,4),(1,4)],6,6)
box((0,266,58),(43,66,15),5,3)
box((0,277,49),(38,49,9),6,2)
box((0,280,44),(45,39,7),4,2)
group='Bridge'
box((0,252,31),(144,38,29),1,6)
box((0,252,41),(118,35,14),0,3)
box((0,247,48),(33,29,6),3,2)
box((0,254,12),(44,46,36),0,6)
turned((0,252,38),X,[(-79,10),(79,10)],3,16)
for s in [-1,1]:
    turned((0,252,38),s*X,[(60,14),(73,14),(76,11),(104,11),(106,9)],0,16)
    turned((0,252,38),s*X,[(106,7),(107,7)],1,12)
    box((s*51,252,26),(31,45,19),0,4)
    cable([(s*12,269,29),(s*16,282,29),(s*25,288,26),(s*38,287,25),(s*48,278,24),(s*49,269,23)])
# Paired eyepiece pods and canted objective barrels
for s in [-1,1]:
    group='Housing'
    
    # Common ocular window with a shallow waist between the two lobes.
    def ocular(profile,m):
        rows=[]
        for y,r in profile:
            ring=[]
            for j in range(32):
                t=tau*j/32
                u=cos(t);v=-sin(t)
                ring.append(V((s*76+u*r*1.85,y,v*r*(1.14-.32*exp(-20*u*u))*(1-.18*s*u))))
            rows.append(ring)
        loft(rows,m)
    ocular([(192,34),(196,36),(218,36),(239,37),(253,37)],0)
    ocular([(190,32),(191,34),(193,34)],3)
    ocular([(228,36),(231,40),(238,40),(241,37)],1)
    ocular([(233,40.3),(238,40.3)],0)
    group='Optics'
    ocular([(187,24),(188,29),(190,31)],7)
    group='Housing'
    for outer in [0,1]:
        t=s*radians(22)*outer
        axis=Y*cos(t)+X*sin(t)
        # 98 mm from barrel root to glass. The two roots merge into one pod.
        p=V((s*(42+66*outer),247,0))
        turned(p,axis,[(-6,37),(4,38),(9,35),(39,35),(43,40),(51,40),(53,38),(64,38),(67,32)],0,24)
        for side in [-1,1]:
            box(p+axis*24+Z*side*35,(8,39,4),0,1,yaw=t)
        turned(p,axis,[(66,31),(70,31)],3,20)
        turned(p,axis,[(69,29),(71,31),(86,31),(89,29)],1,40,1.55)
        turned(p,axis,[(88,29),(91,27),(91,22)],0,20)
        turned(p,axis,[(90,21),(91.5,21)],6,20)
        group='Optics'
        turned(p,axis,[(91.5,19),(92,14)],8,20)
        group='Housing'
    box((s*68,199,-33),(19,21,9),1,2)
    box((s*68,196,-38),(11,8,3),6,1)
    box((s*68,196,-40),(6,4,1),2,.4)
print('triangles',[(k,sum(len(f)-2 for f in g[1])) for k,g in groups.items()],flush=True)
# Pack independent chart rectangles with two pixels of bleed on each side.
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
mask[mask<0]=1
rng=np.random.default_rng(18)
noise=rng.normal(size=mask.shape)
grain=noise+np.roll(noise,1,0)*.32+np.roll(noise,1,1)*.32
rgb=np.array([list(bytes.fromhex(c)) for c,r,m in pal])[mask]/255
rough=np.array([r for c,r,m in pal])[mask]
metal=np.array([m for c,r,m in pal])[mask]
amp=np.where(mask<3,1,.42)*np.where((mask==7)|(mask==8),.05,1)
normal=np.stack([.5+amp*t*.033 for t in np.gradient(grain)]+[np.ones_like(noise)],2)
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
rig=dict(item=item,units='m',studM=.28,axes='roblox: +X character right, +Y up, +Z back (front -Z)',bodyCentres={'Head':[0,.392,0]},meshes=meshes,hinge=dict(pivot=[0,.119,-.246],space='Head local metres',axis=[1,0,0],upDegrees=angle,downDegrees=0,exportPose='up',moving=[o.name for g,o in obs.items() if g!='Base']))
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
assert total<10000
# The support plane normal of the closest point gives a lower bound for
# every vertex and therefore for every triangle. Iterate to contact.
lines=['# Quad-18 checks','', 'Head-local bounds in studs, including the receiver.', '',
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
lines.extend(['', 'The four barrels measure 98 mm along each axis, with 70 mm bodies and 80 mm flares. The shared eyecups extend behind the barrel roots.'])
(root/'CHECKS.md').write_text('\n'.join(lines)+'\n')
(root/'README.md').write_text("""# Quad-18 NVG with mount

The black receiver clips into the forehead shroud. A hinged arm and sliding shoe carry the tan power bridge and two shared blue eyecups. The inner barrels face forward and the outer pair angle out by 22 degrees. Each barrel runs 0.35 studs from its root to the glass. The ribbed focus grips span 0.22 studs, the body 0.25 and the flared shoulders 0.286.

The finish is clean molded polymer with fine grain. Product photos show an identification label on the bridge without a discernible maker logo, so the accessory is unbranded.

The FBX contains one raised accessory. Keep Head_Base fixed and rotate the four moving meshes in rig.json by -126 degrees around the Head-local X pivot to lower it. Divide metres by 0.28 for studs. All five meshes share four 1024 px maps in textures_pbr.

Run Blender 5.3 with `-b -t 8 -P build_hp_quad18_nvg.py` to regenerate the FBX, maps, metadata, documentation and six previews. The helmet and mannequin appear only in worn previews. The hinge travel and hidden surfaces are inferred.
""")
sc=bpy.context.scene
sc.view_settings.exposure=-1.22
sc.render.engine='CYCLES'
sc.cycles.samples=10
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
    sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
    bpy.ops.render.render(write_still=True)
render('closeup',(.65,-1,-.34),(0,-.302,.595),.424)
helmet=root.parent/'helmet_eldmark_ridgeback'
if not helmet.exists():helmet=root.parent/'helmet_bump_tn'
maps=json.loads((helmet/'pbr.json').read_text())
bpy.ops.import_scene.fbx(filepath=str(helmet/(helmet.name+'.fbx')),use_image_search=False)
parts=list(bpy.context.selected_objects)
shell=next(o for o in parts if o.name=='Head_Shell')
factor=.386/shell.dimensions.x
for o in parts:
    o.scale*=factor;o.location*=factor
    material(o,helmet,maps[o.name])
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
cam.data.lens=107
render('34',(.56,-1,.128),(0,-.112,.445),.58)
cam.data.type='ORTHO'
render('left',(1,0,0),(0,-.11,.46),.665)
render('front',(0,-1,0),(0,0,.46),.565)
render('back',(0,1,0),(0,0,.46),.565)
for g,o in obs.items():
    for v,p in zip(o.data.vertices,pose(g,0)):v.co=world(p)
    o.data.update()
render('down',(.55,-1,.13),(0,-.09,.423),.575)

