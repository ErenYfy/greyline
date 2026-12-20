"""Blender 5.3 -b -t 8 -P build_hp_light_surge.py. Design coordinates: mm, outward/back/up."""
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

import site
sys.path.append(site.getusersitepackages())
from PIL import Image,ImageFont,ImageDraw,ImageFilter
def world(p):return ((p.x+225)*.001,(p.y-29)*.001,(392+97+p.z)*.001)
pal=[('B49A7B',.46,0),('A3896D',.52,0),('93795E',.5,0),('725D46',.49,0),
 ('262427',.45,0),('413A33',.42,.65),('19171A',.61,0),('ABBDCC',.12,.34),
 ('303643',.16,.45),('DACFB5',.2,.32),('B49A7B',.46,0)]
groups={}
charts=[]
group='Clip'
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

# Key fits the clear channel forward of the rail stop.
box((-14,0,0),(5.4,29,12),3,1)
box((-10.5,0,0),(3.8,32,28),2,1.6)
turned((-9,0,0),X,[(-1,13),(1,14),(3,14)],3,24)
group='Case'
def panel(p,w,h,r,profile,m):
    rows=[]
    for depth,inset in profile:
        ring=[]
        for i in range(4):
            for j in range(5):
                t=(i+j/4)*pi/2
                ring.append(V(p)+X*depth+Y*(copysign(w/2-r,cos(i*pi/2+.5))+(r-inset)*cos(t))+Z*(copysign(h/2-r,sin(i*pi/2+.5))+(r-inset)*sin(t)))
        rows.append(ring)
    loft(rows,m)
panel((0,-5,-5),42,29,6,[(-8,2),(-6,0),(4,0),(6,2)],0)
panel((0,-5,-5),41,28,5,[(5,1),(6.1,1)],3)
panel((0,-5,-5),41,28,5,[(6,1),(6.6,.6),(7.4,1.4)],1)
# Battery compartment
p=V((1,0,10))
turned(p,Y,[(-31,5.6),(-30,7.2),(-28,8.5),(-26,8.8)],0,24)
turned(p,Y,[(-26,8.8),(14,8.8)],10,32)
turned(p,Y,[(14,8.8),(16,8.8),(17,8)],2,24)
turned(p,Y,[(16.8,7.6),(18,7.6)],6,24)
turned(p,Y,[(17.6,8),(18.3,8.7),(26,8.7),(27,8)],4,32)
for j in range(12):
    a=j*tau/12
    turned(p+8.5*(X*cos(a)+Z*sin(a)),Y,[(19,.5),(25,.5)],4,6)
turned(p,Y,[(27,6.6),(29,6.6),(29,7.4),(30.6,7.4),(31,7)],4)
turned(p,Y,[(27,7.3),(27.3,7.8),(28.7,7.8),(29,7.3)],1)
# Flexible retaining strap
turned((6,10,2),X,[(0,3.3),(3.8,3.3),(4.5,2.7)],2,16)
turned((10.7,10,2),X,[(-.5,1.35),(.7,1.35),(.85,1.1)],3,12)
box((1,-31,10),(11.3,.16,.26),2,.05)
box((1,-31,10),(.25,.16,10.8),2,.05)
rows=[]
for i in range(15):
    t=i/14
    q=V((10.4-3*t**5,10+18*t,2+14*t-6*t*t))
    a=V((0,12*t-14,18)).normalized()
    rows.append([q+X*u+a*v for u,v in [(-.65,-1.7),(-.65,1.7),(.65,1.7),(.65,-1.7)]])
loft(rows,1)
for i in [2,5,8,11]:
    turned(sum(rows[i],V((0,0,0)))/4,X,[(.5,1),(.9,.85)],1,10)
# Side control bridge and protected rear paddle
panel((0,-7,-5),19,30,3,[(7,.5),(9,0),(10,.9)],0)
panel((0,-7,-5),15,27,2,[(9.9,.4),(10.2,.4)],3)
panel((0,-7,-5),14,26,2,[(10,.3),(10.6,.7)],1)
for y in [-16,2]:
    box((9.7,y,-5),(2,1.1,29),0,.45)
for z in [-15,-1]:
    panel((0,10,z),17,6,2,[(7,.4),(10,0),(10.4,.4)],1)
    turned((10.4,16,z),X,[(0,1.5),(.2,1.25)],2,12)
turned((3,18,-8),X,[(-6,6),(4,6),(5,5.5)],3,20)
for j in range(-4,5):
    box((8,18+j*1.1,-8),(1,.54,2*sqrt(29-(j*1.1)**2)),2,.22)
group='Controls'
turned((10.5,-7,-4),X,[(0,5),(.6,5),(1.4,4.4),(1.8,3.8)],3)
for j in range(-3,4):
    l=sqrt(12-j*j)*2
    box((12.35,-7+j,-4),(.38,.33,l),2,.1)
    box((12.35,-7,-4+j),(.38,l,.33),2,.1)
turned((-1,-20,17),Z,[(-1,5),(1.8,5),(2.3,4.5)],2)
turned((-1,-20,19),Z,[(0,4),(1,4),(1.7,3.3)],4)
for j in [-1,0,1]:box((-1,-20+j*1.5,20.7),(5,.6,.4),4,.18)
group='Bezel'
# Vertical stack
box((0,-26.5,-7),(14.6,5.4,24),2,2.4)
for z in [-14,-7,0]:
    q=V((0,-29,z))
    turned(q,-Y,[(0,3.5),(.9,3.45),(1.45,3.1),(1.45,2.75),(.8,2.5)],3,18,caps=False)
    turned(q,-Y,[(.1,2.74),(1,2.74),(1,2.35),(.55,2.1)],6,18,caps=False)
    group='Glass'
    turned(q,-Y,[(.25,2.29),(.85,2.29),(1.25,1.85),(1.5,1),(1.55,.55)],7,18)
    group='Bezel'
turned((10.5,-7,-13),X,[(0,3),(.6,3),(.9,2.6)],0,16)
turned((11.3,-7,-13),X,[(0,2.25),(.4,2.25)],6,16)
group='Glass'
turned((11.6,-7,-13),X,[(0,1.9),(.6,1.65),(.9,1)],8,16)
print('triangles',[(k,sum(len(f)-2 for f in g[1])) for k,g in groups.items()],flush=True)
# Pack independent chart rectangles with two pixels of bleed on each side.
charts.sort(key=lambda c:-c[1])
for scale in np.arange(10,1,-.05):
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
    if m==10 and len(patch)>1:logo=(x+2.5+(w/4-4.4)*scale,y+2.5+19*scale)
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
# Moulded relief on the outward quadrant of the battery door.
font=ImageFont.truetype('C:/Windows/Fonts/arialbd.ttf',150)
stamp=Image.new('L',(900,220))
ImageDraw.Draw(stamp).text((4,4),'Lumivane',font=font,fill=255,anchor='lt')
stamp=stamp.crop(stamp.getbbox()).resize((round(21*scale),round(3.8*scale)),Image.Resampling.LANCZOS).transpose(Image.Transpose.TRANSPOSE)
canvas=Image.new('L',(1024,1024))
canvas.paste(stamp,tuple(round(c-d/2) for c,d in zip(logo,stamp.size)))
relief=np.asarray(canvas.filter(ImageFilter.GaussianBlur(.62)),float)/255
dy,dx=np.gradient(relief)
normal[:,:,:2]-=np.stack([dx,dy],2)*.72
rgb+=((dy-dx)*.14+relief*.028)[:,:,None]
rough-=relief*.06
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
obs={}
for g,(verts,faces,shade) in groups.items():
    name='Head_'+g
    me=bpy.data.meshes.new(name)
    me.from_pydata([world(p) for p in verts],[],faces)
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
    g=next(k for k in groups if len(groups[k][0])==len(a) and np.allclose(a,[(x,z,-y) for x,y,z in map(world,groups[k][0])],atol=1e-6))
    r=a*[-1,1,-1]-[0,.392,0]
    ix=np.array(children(geo,b'PolygonVertexIndex')[0].props[0]).reshape(-1,3)
    assert (ix[:,2]<0).all() and (ix[:,:2]>=0).all()
    layer=children(geo,b'LayerElementUV')[0]
    tex=np.array(children(layer,b'UV')[0].props[0]).reshape(-1,2)
    uvtri.extend(tex[np.array(children(layer,b'UVIndex')[0].props[0]).reshape(-1,3)])
    meshes['Head_'+g]=dict(part='Head',min=r.min(0).tolist(),max=r.max(0).tolist(),tris=len(ix))
assert len(meshes)==len(groups)
rig=dict(item=item,units='m',studM=.28,axes='roblox: +X character right, +Y up, +Z back (front -Z)',bodyCentres={'Head':[0,.392,0]},meshes=meshes,railAttach=dict(helmet='helmet_wrenfold_caiman_bump',side='left',space='Head local metres',point=[-.208,.097,-.029],forward=[0,0,-1]))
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
sc=bpy.context.scene
sc.view_settings.exposure=-1.22
sc.render.engine='CYCLES'
sc.cycles.samples=16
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
render('closeup',(1,-.78,.41),(.225,-.029,.489),.085)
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
    return BVHTree.FromPolygons([o.matrix_world@v.co for v in o.data.vertices],[p.vertices[:] for p in o.data.polygons])
bpy.context.view_layer.update()
gap=1
for part in parts:
    bvh=tree(part)
    for o in obs.values():
        assert not bvh.overlap(tree(o)),part.name
        gap=min(gap,min(bvh.find_nearest(v.co)[3] for v in o.data.vertices))
pts=np.array([list(v.co) for o in obs.values() for v in o.data.vertices])*1000-[0,0,392]
head=np.linalg.norm(pts-np.clip(pts,-96,96),axis=1).min()-72
print('GAPS',head,gap*1000,flush=True)
w,d,h=np.ptp(pts,axis=0)
(root/'CHECKS.md').write_text(f"""# Surge verification

Length x height x thickness including clip and controls
{d:.2f} x {h:.2f} x {w:.2f} mm ({d/280:.4f} x {h/280:.4f} x {w/280:.4f} studs).

* Head clearance {head:.2f} mm. The innermost shoe reaches its minimum X over the flat side of the 336 mm head with 72 mm corner radius.
* Helmet clearance {gap*1000:.2f} mm at the shoe. Vertex to imported surface distance, zero triangle intersections by BVH.
* {total} exported triangles. Identity transforms, one UV set per mesh, {overlap} overlapping triangle pairs across all groups by separating axis test.

""" + ''.join(f"- {k}  {v['tris']} triangles\n" for k,v in meshes.items()))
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
cam.data.lens=111
render('34',(.75,-1,.3),(0,-.04,.42),.58)
cam.data.type='ORTHO'
render('left',(1,0,0),(0,0,.427),.53)
render('front',(0,-1,0),(0,0,.46),.565)
render('back',(0,1,0),(0,0,.46),.565)
