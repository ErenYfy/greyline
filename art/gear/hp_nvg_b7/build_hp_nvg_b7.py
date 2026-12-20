"""Blender 5.3 -b -t 8 -P build_hp_nvg_b7.py. Design coordinates: mm, right/forward/up."""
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
pivot=V((0,277,149))
angle=155
def rotate(v,a):
    x,y,z=v-pivot
    t=radians(a)
    return pivot+V((x,y*cos(t)-z*sin(t),z*cos(t)+y*sin(t)))
def world(p):return (-p.x*.001,-p.y*.001,(392+p.z)*.001)
pal=[
 ('25272B',.49,0),('1D1F24',.52,0),('17191E',.68,0),
 ('303339',.43,.44),('202228',.4,.65),('393D44',.38,.73),
 ('0F1014',.59,0),('142036',.11,.48),('151D2B',.16,.41)]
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
        verts.extend([p+42*Y if group not in ('Base','Link') else p for p in row])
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
# Socket plate parallel to Caiman shroud
box((0,233.5,121),(54,10,77),4,3,.282)
box((0,248,119),(42,23,56),1,5,.282)
box((0,250,101),(35,10,10),3)
for s in (-1,1):
    box((s*21,255,143),(11,52,32),4,3,.2)
    turned(pivot,s*X,[(15,15),(27,15),(30,12),(30,9),(31,9)],5,16)
    turned(pivot,s*X,[(31,6),(32,6)],6,6)
group='Link'
turned(pivot,X,[(-16,15),(16,15)],1,16)
for s in (-1,1):
    box((s*12,285,112),(9,22,82),4,3,.22)
    turned((0,294,78),s*X,[(12,10),(18,10),(19,8)],5,12)
    turned((0,279,78),s*X,[(19,5),(20,5)],6,6)
box((0,303,76),(42,53,19),1,4)
box((0,324,65),(56,88,10),4,3)
box((0,337,54),(46,62,15),3,3)
for s in (-1,1):
    turned((s*25,324,69),Y,[(-44,4),(-42,6),(42,6),(44,4)],5,12)
    box((s*25,326,69),(14,26,16),4)
    turned((0,340,58),s*X,[(21,7),(30,7),(31,5)],5,10)
box((-37,334,60),(11,41,7),1)
box((0,285,109),(22,15,37),1,3,.22)
turned((0,293,81),X,[(-22,8),(22,8)],4,12)
for s in (-1,1):
    for y in (291,302,345,356):
        turned((s*25,y,69),Y,[(-1,6.6),(1,6.6)],3,10)
    turned((0,285,110),s*X,[(15,6),(18,6),(19,4)],5,10)
group='Housing'
# Octagonal shoulder casting, perimeter gasket and rear cover
def body(profile,m):
    loft([[V((x*k,y,z*k)) for x,z in [(-77,42),(77,42),(100,22),(100,-21),(79,-42),(-79,-42),(-100,-21),(-100,22)]] for y,k in profile],m,False)
body([(267,.94),(272,1),(287,1)],0)
body([(286,1.012),(290,1.012)],6)
body([(290,1),(326,1),(337,.84)],0)
box((0,299,42),(64,56,15),1,4)
for s in (-1,1):
    box((s*100,300,0),(12,26,25),1,4)
    turned((s*105,300,0),s*X,[(0,9),(4,9)],4,12)
    turned((s*109,300,0),s*X,[(0,5),(1,5)],6,6)
    for z in (-31,31):
        turned((s*77,270,z),-Y,[(0,6),(6,6),(7,4)],3,10)
        turned((s*77,263,z),-Y,[(0,3),(1,3)],6,6)
# Lower transverse AA compartment and stepped end plug
p=V((0,310,-44))
turned(p,X,[(-99,15),(-95,20),(-88,20),(-85,18),(82,18),(85,21),(92,21)],0,16)
turned(p,X,[(92,19),(96,19),(98,23),(113,23),(116,20)],1,24,1.6)
turned(p,X,[(116,17),(118,15)],4,16)
turned(p,-X,[(98,13),(101,13),(102,10)],3,12)
for x in (-65,60):
    box((x,305,-39),(12,39,26),0,3)
# IR window, sensor and rotary switch
for x,z,r in [(-65,8,14),(-67,-19,8),(68,0,19)]:
    p=V((x,332,z))
    turned(p,Y,[(-5,r),(10,r),(13,r-2)],1,14)
    if x<0:
        turned(p,Y,[(13,r*.7),(14,r*.59)],8,12)
    else:
        turned(p,Y,[(12,13),(22,13),(24,17),(35,17),(37,15)],4,20,1.2)
        box((x,370,0),(9,8,30),1)
group='Objective'
p=V((0,330,0))
turned(p,Y,[(-10,49),(9,49),(16,45),(44,45),(47,42)],0,24)
turned(p,Y,[(24,45),(25,47),(31,47),(32,45)],1,20)
turned(p,Y,[(46,40),(61,40)],4,20)
turned(p,Y,[(56,42),(59,46),(90,46),(93,43)],1,48,2.4)
turned(p,Y,[(92,42),(102,42),(105,39),(105,33),(101,32)],6,24,0,False)
group='Optics'
turned(p,Y,[(97,34),(101,32),(103,23),(104,12)],7,24)
for s in (-1,1):
    group='Oculars'
    p=V((s*60,270,0))
    turned(p,-Y,[(-6,39),(5,42),(13,42),(16,38),(33,38)],0,20)
    turned(p,-Y,[(17,39),(19,43),(30,43),(32,39)],1,32,1.5)
    turned(p,-Y,[(31,36),(38,36),(40,39)],4,16)
    # Flexible asymmetric eye shields, rolled lip and hollow inner wall
    rows=[]
    for d,r,f in [(37,38,0),(42,41,0),(50,40,.1),(72,49,1),(75,48,1),(74,44,1),(50,35,.1),(40,31,0)]:
        rows.append([p+V((r*cos(t),-d-16*s*cos(t)*f,r*sin(t))) for t in (tau*j/20 for j in range(20))])
    loft(rows,2,True,False)
    turned(p,-Y,[(36,32),(42,32),(44,28),(44,24)],6,20)
    group='Optics'
    turned(p,-Y,[(44,24),(46,20),(47,12)],8,20)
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
normal=np.stack([.5+amp*t*.021 for t in np.gradient(grain)]+[np.ones_like(noise)],2)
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
rig=dict(item=item,units='m',studM=.28,axes='roblox: +X character right, +Y up, +Z back (front -Z)',bodyCentres={'Head':[0,.392,0]},meshes=meshes,hinge=dict(pivot=[0,.149,-.277],space='Head local metres',axis=[1,0,0],upDegrees=angle,downDegrees=0,exportPose='up',moving=[o.name for g,o in obs.items() if g!='Base']))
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
lines=['# B-7 checks','', 'Head-local bounds in studs, including the receiver.', '',
'Pose | Width | Height | Depth | Guaranteed head gap lower bound (mm)','---|---:|---:|---:|---:']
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
    assert lo>72
    w,d,h=np.ptp(pts,axis=0)/280
    lines.append(f'{label} | {w:.4f} | {h:.4f} | {d:.4f} | {lo-72:.2f}')
lines+=['','Zero body intersections. The 336 mm rounded head is a 192 mm core plus a 72 mm radius. A supporting plane gives a conservative lower bound on the gap. The torso ends at head-local height -168 mm, farther away in both poses.','', 'FBX mesh | Triangles','---|---:']+[f"{k} | {m['tris']}" for k,m in meshes.items()]+[f'**Total** | **{total}**','','Identity FBX transforms and one UV set per mesh. Zero UV overlaps across the atlas (separating-axis test on exported triangles). Each chart has a unique padded rectangle. Mantle strips use successive intervals and planar end caps have separate charts.']
(root/'README.md').write_text("""# Lumivane B-7 NVG

A black biocular with a single ribbed focus barrel, twin diopter rings and flexible eyecups. The housing carries a transverse battery compartment, rotary switch, IR emitter and sensor. The sliding shoe rides on a forked flip mount fitted to the Wrenfold Caiman Bump.

The FBX contains only the raised accessory. Leave Head_Base fixed and rotate the moving meshes listed in rig.json by -155 degrees about the local X hinge to deploy. Divide metres by 0.28 for studs. The geometry is scaled to the R15 face. Hidden details and travel are inferred. No maker mark could be confirmed.

Run Blender 5.3 with -b -t 8 -P build_hp_nvg_b7.py to regenerate all files. The helmet and mannequin appear only in the mounted previews.
""")
sc=bpy.context.scene
sc.view_settings.exposure=-1.22
sc.render.engine='CYCLES'
sc.cycles.samples=8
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
    cam.location=V(target)+V(vec)*(1.03 if view=='34' else 2)
    aim(cam,target)
    sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
    bpy.ops.render.render(write_still=True)
render('closeup',(.78,-1,.49),(0,-.29,.635),.451)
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
bpy.context.view_layer.update()
from mathutils.bvhtree import BVHTree
def surface(objects,a=None):
    v=[];f=[]
    for o in objects:
        off=len(v)
        if a is None:v.extend([o.matrix_world@p.co*1000 for p in o.data.vertices])
        else:v.extend([V(world(p))*1000 for p in pose(o.name[5:],a)])
        o.data.calc_loop_triangles()
        f.extend([tuple(off+j for j in t.vertices) for t in o.data.loop_triangles])
    return v,BVHTree.FromPolygons(v,f,all_triangles=True)
hv,hb=surface(parts)
for label,a in [('Up',angle),('Down',0)]:
    av,ab=surface(obs.values(),a)
    for g,o in obs.items():
        vs,b=surface([o],a)
        print(g,len(b.overlap(hb)),min((hb.find_nearest(v)[3],tuple(v)) for v in vs),flush=True)
    count=len(ab.overlap(hb))
    dist=min(min(b.find_nearest(v)[3] for v in vs) for vs,b in [(hv,ab),(av,hb)])
    print(label,'helmet',count,dist,flush=True)
    lines.append(f'{label} helmet check against the imported Caiman Bump FBX yielded {count} crossing triangle pairs. Closest sampled vertex to opposing surface in either direction was {dist:.3f} mm.\n')
(root/'CHECKS.md').write_text('\n'.join(lines)+'\n')
if '--test' in sys.argv:sys.exit(0)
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
cam.data.lens=73
render('34',(.69,-1,.193),(0,-.145,.533),.58)
cam.data.type='ORTHO'
render('left',(1,0,0),(0,-.11,.46),.79)
render('front',(0,-1,0),(0,0,.498),.68)
render('back',(0,1,0),(0,0,.48),.641)
for g,o in obs.items():
    for v,p in zip(o.data.vertices,pose(g,0)):v.co=world(p)
    o.data.update()
render('down',(.55,-1,.13),(0,-.14,.418),.66)



