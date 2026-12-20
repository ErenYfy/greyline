"""Blender 5.3 -b -t 8 -P build_hp_light_duo.py. Design coordinates: mm, right/forward/up."""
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
def world(p):return (-p.x*.001,-p.y*.001,(392+p.z)*.001)
pal=[('292B2E',.44,0),('1B1C1F',.59,0),('36383A',.53,0),
 ('101114',.52,0),('25272C',.29,.82),('17191D',.31,.53),
 ('46484B',.39,0),('C71421',.14,.24),('DAE5EC',.13,.37),('585C60',.27,.85)]
groups={}
charts=[]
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
# Rail slide, backplate, and snap tab
group='Clip'
box((-210.5,26,97),(4.8,29,12),1,.8)
box((-215,26,97),(5.7,35,39),0,2.4)
box((-218,26,97),(3,37,35),3,1)
box((-216,6,97),(5,8,18),1,1)
for y in [4,6,8]:box((-218.6,y,97),(.8,.85,13),2,.25)
C=V((-219,26,97))
out=-X
# Rounded battery enclosure and four mounting ears
group='Body'
def shell(profile,m):
    rows=[]
    for h,w,r in profile:
        rows.append([C+out*h-Y*((w-r)*sx+r*cos(t))+Z*((w-r)*sz+r*sin(t))
          for k,(sx,sz) in enumerate([(1,1),(-1,1),(-1,-1),(1,-1)])
          for t in [(k+j/6)*pi/2 for j in range(7)]])
    loft(rows,m)
shell([(-1,19,8),(0,21,10),(4,22,11),(5,21.6,11)],1)
shell([(4.9,21.1,10),(5.6,21.1,10)],3)
shell([(5.55,21.7,11),(7,22,11),(13,21.8,11),(16,20.8,10),(17,19,9)],0)
for s in (-1,1):
    for t in (-1,1):
        p=C+s*15.25*Y+t*13.9*Z
        turned(p,out,[(12,5.25),(17,4.7),(18,4.15),(18,3.35),(17.2,3.05)],0,16, caps=False)
        turned(p,out,[(16.94,3.25),(17.4,3.2)],3,16)
        turned(p,out,[(17.3,2.68),(17.8,2.6),(18.12,2.16),(18.12,1.35)],4,16)
        turned(p,out,[(18.11,1.34),(18.16,1.28)],3,6)
turned(C,out,[(16,19),(18,19),(19,18.55),(19.6,17.8),(19.6,16.9),(19,16.3),(17,16.3)],0,48,caps=False)
turned(C,out,[(16.9,16.6),(18,16.45)],3,40)
turned(C,out,[(17.9,15.85),(18.6,15.65)],1,40)
# Scalloped pressure pad
rows=[]
for h,r in [(18.5,15.6),(19.9,15.55),(20.55,14.95)]:
    rows.append([C+h*out-Y*(r*cos(t))+Z*(r*sin(t)*(1-.32*abs(sin(t))**8)) for t in np.arange(48)*tau/48])
loft(rows,2)
logo_face=charts[-1][3][0][:2]
turned(C+10*out,Y,[(17,9),(22,9),(26,8),(30,5.6),(31,5.2)],0,24)
turned(C+10*out,Y,[(30.9,4.45),(32,4.2)],3,20)
# Corrugated jacket, blended tangents at each end
group='Neck'
def path(t):return V((-229-6*sin(pi*t*.8)**2-3*t*t,57+68*t,97+4*sin(pi*t)**2-10*t*t))
rows=[]
for j in range(124):
    t=j/123
    axis=(path(t+.001)-path(t-.001)).normalized()
    a=axis.cross(Z).normalized();b=axis.cross(a)
    r=[3.04,3.41,3.43][j%3]
    rows.append([path(t)+r*(a*cos(u)+b*sin(u)) for u in np.arange(10)*tau/10])
loft(rows,5)
length=sum((path(i/123)-path((i-1)/123)).length for i in range(1,124))
group='Bezel'
P=path(1)
turned(P,axis,[(-1,4.05),(0,4.32),(2,4.44)],1,20)
# Paired lobes with a shallow waist and a thin mould joint
def hood(profile,m):
    rows=[]
    for h,r,d in profile:
        rows.append([P+h*axis+a*(r*cos(t)*(1-.24*max(0,-s*sin(t)/.471)**3))+b*(s*d+r*sin(t)) for s in (1,-1)
          for t in np.linspace((1-s)*pi/2-.49,(1-s)*pi/2+pi+.49,14)])
    loft(rows,m)
hood([(1,4.65,2.28),(4,5.15,3),(12,7.35,5.14),(13,7.38,5.15)],0)
hood([(12.98,7.18,5.1),(13.42,7.18,5.1)],3)
hood([(13.4,7.38,5.15),(20,7.13,5.12),(22,6.6,5.1),(22.55,6,5)],0)
for s in (-1,1):
    p=P+s*5.2*b
    turned(p,axis,[(22.48,5.14),(22.95,4.91),(23,4.37),(22.69,4.08)],1,24,caps=False)
    turned(p,axis,[(22.5,4.28),(22.77,4.16)],3,24)
    group='Lenses'
    turned(p,axis,[(22.7,3.78),(23.15,3.72),(24,3.18),(24.65,2.1),(24.91,.95)],7 if s<0 else 8,24)
    group='Bezel'
# Pack independent chart rectangles with two pixels of bleed on each side.
charts.sort(key=lambda c:-c[1])
for scale in np.arange(8,.2,-.05):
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
# Small bold sans relief in the pad atlas, registered by face coordinates
# Embedded raster of Lumivane in Arial Bold
import base64,tempfile
with tempfile.TemporaryDirectory() as tmp:
    mark=Path(tmp)/'mark.png'
    mark.write_bytes(base64.b64decode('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'))
    stamp=bpy.data.images.load(str(mark))
    bits=np.array(stamp.pixels[:]).reshape(70,280,4)[:,:,0]
    bpy.data.images.remove(stamp)
    yy,xx=np.where(bits>.1)
    bits=bits[yy.min():yy.max()+1,xx.min():xx.max()+1]
g,i=logo_face
pos=np.array([list(groups[g][0][k]) for k in groups[g][1][i]])
uv=uvs[g,i]*1024
A=np.linalg.lstsq(np.c_[uv,np.ones(len(uv))],np.c_[26-pos[:,1],pos[:,2]-97],rcond=None)[0]
yy,xx=np.where(mask==2)
u,v=(np.c_[xx+.5,yy+.5,np.ones(len(xx))]@A).T
inside=(xx>=uv[:,0].min())&(xx<=uv[:,0].max())&(yy>=uv[:,1].min())&(yy<=uv[:,1].max())
ink=np.zeros_like(grain)
h,w=bits.shape
inside&=(abs(u)<10.3)&(abs(v)<1.9)
ink[yy[inside],xx[inside]]=bits[((v[inside]/3.8+.5)*h).astype(int),((u[inside]/20.6+.5)*w).astype(int)]
rgb+=ink[:,:,None]*.074
normal[:,:,:2]-=.27*np.stack(np.gradient(ink)[::-1],2)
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
rig=dict(item=item,units='m',studM=.28,axes='roblox: +X character right, +Y up, +Z back (front -Z)',bodyCentres={'Head':[0,.392,0]},meshes=meshes,railAttach=dict(space='Head local metres',side='left',position=[-.208,.097,-.026],normal=[-1,0,0]))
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
sc.cycles.samples=18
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
render('closeup',(1,-.85,.29),(.229,-.074,.480),.148)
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
# Verify plane separation and witness points on the imported rail
from mathutils.bvhtree import BVHTree
def tree(objects):
    vs=[];fs=[]
    for o in objects:
        fs.extend([[len(vs)+i for i in f.vertices] for f in o.data.polygons])
        vs.extend([o.matrix_world@v.co for v in o.data.vertices])
    return BVHTree.FromPolygons(vs,fs),vs
bpy.context.view_layer.update()
ht,hv=tree(parts)
lt,lv=tree(obs.values())
assert not ht.overlap(lt)
pts=np.array([list(p) for p in lv])*1000
gap=pts[:,0].min()-168
assert gap>0 and any(abs(y)<96 and abs(z-392)<96 for x,y,z in pts if x==pts[:,0].min())
clear=min(ht.find_nearest(p)[3] for p in lv)*1000
print('CLEAR',clear,gap,flush=True)
sizes=np.ptp(pts,axis=0)[[0,2,1]]
lines=['# Lumivane Duo checks','', 'Width x height x depth in head axes', ' x '.join(f'{v:.2f}' for v in sizes)+' mm', ' x '.join(f'{v/280:.4f}' for v in sizes)+' studs','',
f'Jacket centreline {length:.2f} mm ({length/280:.3f} studs).',
f'Rounded 336 mm head with 72 mm edges, minimum clearance {gap:.2f} mm by lateral support plane with a witness on the flat cheek.',
f'Caiman FBX, zero triangle intersections, nearest accessory vertex to helmet surface {clear:.3f} mm.',
'','FBX mesh | Triangles','---|---:']+[f"{k} | {m['tris']}" for k,m in meshes.items()]+[f'**Total** | **{total}**','','Identity transforms, one UV set per mesh. Zero overlapping UV triangle pairs across all groups by separating-axis test on the serialized FBX.']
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
cam.data.lens=107
render('34',(.66,-1,.255),(.018,-.042,.415),.58)
cam.data.type='ORTHO'
render('left',(1,0,0),(0,0,.415),.545)
render('front',(0,-1,0),(0,0,.415),.545)
render('back',(0,1,0),(0,0,.415),.545)


