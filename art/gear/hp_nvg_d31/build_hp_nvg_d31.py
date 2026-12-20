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
pivot=V((0,254,125))
angle=124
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
        verts.extend(row)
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
# Socket plate parallel to Caiman's lower shroud face
box((0,234,125),(57,13,57),4,4,.282)
box((0,226,125),(28,10,42),6,2,.282)
for s in [-1,1]:
    box((s*22,244,125),(12,27,24),4,3)
    turned(pivot,s*X,[(17,14),(30,14),(32,12),(32,8),(34,8)],5,16)
    turned(pivot,s*X,[(34,5),(35,5)],6,8)
group='Link'
turned(pivot,X,[(-17,14),(17,14)],4,16)
box((0,267,110),(31,25,48),4,3,.68)
box((0,289,94),(42,71,13),5,3)
box((0,302,85),(39,50,10),6,2)
box((0,302,79),(44,39,7),4,2)
for s in [-1,1]:
    box((s*18,290,95),(5,66,6),4,1)
    turned((0,276,104),s*X,[(14,9),(22,9),(23,7)],5,12)
    turned((0,276,104),s*X,[(23,4),(24,4)],6,6)
group='Bridge'
box((0,302,54),(46,53,47),0,7)
box((0,304,42),(54,62,15),1,4)
box((0,301,55),(107,29,17),0,5)
turned((0,0,14),Y,[(259,13),(264,17),(335,17),(339,15)],1,16)
box((0,306,30),(32,50,26),0,5)
turned((0,0,14),Y,[(337,17),(340,19),(361,19),(363,17)],4,32,1.3)
turned((0,0,14),Y,[(362,16),(365,16),(365,13),(364,12)],6,16)
box((0,366,14),(5,5,30),5,2)
turned((0,0,57),Y,[(274,14),(280,19),(337,19),(340,16)],0,16)
turned((0,0,57),Y,[(339,11),(344,13),(358,13)],4,24,1.7)
turned((0,0,57),Y,[(357,10),(360,9),(360,6),(359,5)],6,12)
for s in [-1,1]:
    p=V((61*s,0,0))
    h=V((47*s,0,55))
    turned(h,Y,[(274,8),(277,10),(326,10),(329,8)],1,16)
    turned(h,Y,[(329,6),(330,6)],5,10)
    turned(h,Y,[(286,10.4),(288,10.4)],3,16)
    box((s*50,302,42),(21,26,34),1,4)
    turned((s*57,303,49),X*s,[(1,7),(14,8),(17,6)],4,20,1)
    group='Housing'
    box((61*s,302,29),(34,43,23),0,4)
    turned((77*s,302,32),s*X,[(0,5),(2,5)],5,12)
    turned((79*s,302,32),s*X,[(0,3),(.5,3)],6,6)
    turned(p,Y,[(239,29),(243,31),(279,31),(281,34),(284,35),(336,35),(339,36),(355,36),(359,33)],0,24)
    turned(p,Y,[(335,35),(338,36.3)],1,24)
    for k in [-1,1]:box((61*s+k*30,261,0),(4,36,5),0,1)
    turned(p,Y,[(226,30),(229,33),(242,33),(245,31)],1,24)
    turned(p,Y,[(245,31.5),(247,31.5)],3,20)
    group='Rings'
    turned(p,Y,[(222,25),(218,27),(218,31),(222,33),(228,33),(230,32)],6,24)
    turned(p,Y,[(358,32),(362,32),(365,29)],6,24)
    turned(p,Y,[(364,28),(367,30),(400,30),(402,28)],5,48,1.35)
    turned(p,Y,[(400,29),(403,31),(408,31),(411,28),(411,24),(404,22)],6,24)
    group='Optics'
    turned(p,Y,[(219,14),(220,22),(223,26)],7,24)
    turned(p,Y,[(404,22),(406,17),(407,10)],8,24)
    group='Bridge'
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
# Dark perimeter coating on the lenses and transverse slots on the focus grips
for (w,h,m,patch),(x,y,W,H) in zip(charts,slots):
    sy,sx=np.mgrid[:H,:W]
    field=rgb[y:y+H,x:x+W]
    if m in [7,8]:
        if len(patch)==1:
            radius=np.hypot((sx-W/2)/(W-5),(sy-H/2)/(H-5))
            field*=np.clip(1.22-radius,.65,1.2)[:,:,None]
        else:
            t=sy/H if m==7 else 1-sy/H
            field*=np.clip(1-t,.18,.77)[:,:,None]
    if m==5 and len(patch)==144:
        slot=(abs(sy-H*.5)<1.6)&(((sx-2.5)*24/(W-5))%1<.68)
        field[slot]*=.33
        normal[y:y+H,x:x+W,1]+=np.gradient(slot.astype(float),axis=0)*.44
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
rig=dict(item=item,units='m',studM=.28,axes='roblox: +X character right, +Y up, +Z back (front -Z)',bodyCentres={'Head':[0,.392,0]},meshes=meshes,hinge=dict(pivot=[0,.125,-.254],space='Head local metres',axis=[1,0,0],upDegrees=angle,downDegrees=0,exportPose='up',moving=[o.name for g,o in obs.items() if g!='Base']))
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
lines=['# D-31 checks','', 'Head-local bounds in studs, including the receiver.', '',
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
(root/'README.md').write_text("""# Lumivane D-31 Binocular

Two FDE pods carry blue-coated objectives, fluted black focus rings and fixed oculars. The bridge has twin articulation joints, a gain dial and an internal battery compartment with a slotted cap. A black shoe, hinged arm and receiver connect the bridge to the Caiman Bump shroud.

The [product sheet](https://www.l3harris.com/sites/default/files/2020-09/cs-ivs-an-pvs-31a-bnvd-datasheet_0.pdf) shows no clear maker mark in the product view. The finish is unmarked. Dimensions are adapted for R15 with 122 mm eye spacing. Hidden details and hinge travel are estimated.

Attach to Head. The FBX is raised. Keep Head_Base fixed and rotate the moving meshes listed in rig.json together by -124 degrees about the local X hinge to deploy. Divide metre values by 0.28 for studs. The pod joints are modeled in the parallel position.

Rebuild with Blender 5.3 using `-b -t 10 --python-exit-code 1 -P build_hp_nvg_d31.py`. The four 1024 px maps are shared. Helmet and mannequin are preview-only.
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
    sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
    bpy.ops.render.render(write_still=True)
render('closeup',(.76,.64,1.25),(0,-.315,.595),.34)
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
def tree(o):
    return BVHTree.FromPolygons([o.matrix_world@v.co for v in o.data.vertices],[f.vertices[:] for f in o.data.polygons])
bpy.context.view_layer.update()
# For disjoint triangles the minimum occurs at vertex-face or edge-edge.
def edges(o,vs):
    return np.array(vs)[np.array([e.vertices[:] for e in o.data.edges])]
def edgegap(A,B,best):
    low=B.min(1);high=B.max(1)
    for p,q in A:
        idx=((low<np.maximum(p,q)+best)&(high>np.minimum(p,q)-best)).all(1)
        if not idx.any():continue
        r,s=B[idx].transpose(1,0,2)
        u=q-p;v=s-r
        n=np.cross(u,v)
        den=(n*n).sum(1)
        den[den<1e-24]=np.inf
        a=(np.cross(r-p,v)*n).sum(1)/den
        b=(np.cross(r-p,u)*n).sum(1)/den
        ok=(a>0)&(a<1)&(b>0)&(b<1)
        if ok.any():best=min(best,np.linalg.norm((p+a[:,None]*u-r-b[:,None]*v)[ok],axis=1).min())
    return best
best=.010
for a in [angle,0]:
    for g,o in obs.items():
        vs=[world(p) for p in pose(g,a)]
        t=BVHTree.FromPolygons(vs,groups[g][1])
        for b in parts:
            bh=tree(b)
            assert not t.overlap(bh),(g,b.name)
            if g!='Base' or b.name!='Head_Shroud':continue
            bv=[b.matrix_world@v.co for v in b.data.vertices]
            best=min(best,min(bh.find_nearest(v)[3] for v in vs),min(t.find_nearest(v)[3] for v in bv))
            best=edgegap(edges(o,vs),edges(b,bv),best)
print('Shroud gap',best*1000,flush=True)
lines+=['',f'Caiman Bump FBX at 406 mm shell width. Receiver to shroud clearance {best*1000:.2f} mm (vertex to face and edge to edge). Zero helmet triangle intersections in both endpoint poses.']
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
cam.data.lens=96
render('34',(.60,-1,.128),(0,-.112,.469),.58)
cam.data.type='ORTHO'
render('left',(1,0,0),(0,-.11,.46),.665)
render('front',(0,-1,0),(0,0,.46),.60)
render('back',(0,1,0),(0,0,.46),.60)
for g,o in obs.items():
    for v,p in zip(o.data.vertices,pose(g,0)):v.co=world(p)
    o.data.update()
render('down',(.55,-1,.13),(0,-.09,.423),.575)



