"""Lumivane K1. Head-local mm in Blender axes, +X left, -Y forward."""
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
def world(p):return (p.x*.001,p.y*.001,(392+p.z)*.001)
pal=[('B5B1AC',.38,.49),('A09684',.46,.32),('C1BEB9',.35,.55),
     ('524B40',.48,.22),('242326',.52,.04),('39393B',.34,.73),
     ('111216',.55,0),('617887',.13,.53),('C8D6DE',.18,.88),('F6E2AB',.27,.28)]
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
        verts.extend([V(p) for p in row])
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

# Pivot shoe, opposing jaws, recessed hex drives and ball socket
group='Clamp'
box((216,0,97),(6,34,25),3,3)
for sign in [-1,1]:
    box((215.7,0,97+sign*11.4),(5.4,31,4.4),5,1)
    box((216.5,0,97+sign*14),(7,32,4),3,1)
    q=V((219,sign*11,97))
    turned(q,X,[(-1,4.4),(.5,4.4),(1,3.8)],4)
    turned(q,X,[(.9,3.4),(1.6,3.4),(2,3)],5,16)
    turned(q,X,[(2,1.8),(2.08,1.8)],6,6)
    box((220,sign*6,106),(6,4,14),3,1,sign*.28)
turned((218,0,98),X,[(-1,9),(3,9),(5,7.8),(5.6,6.6)],3,24)
turned((223,0,98),X,[(.5,5),(1,5),(1.5,4.5)],5)
turned((224,0,98),X,[(.5,2.7),(.6,2.7)],6,6)
group='Swivel'
turned((221.5,0,104),Z,[(0,7),(6,8.5),(9,8.5),(10,7.7)],3,24)
turned((221.5,0,114),Z,[(7*sin(t*pi/16),7*cos(t*pi/16)) for t in range(-6,7)],5,24)
turned((221.5,0,117),Z,[(0,4.8),(5,4.8),(8,8),(10,8)],3)
# Coaxial light, dimensions along the barrel from the bezel
P=V((221.5,-48,137))
def ring(profile,m,n=32,flute=0,caps=True):turned(P,Y,profile,m,n,flute,caps)
group='Body'
ring([(28,12),(30,14),(33,14),(34,13.2),(59,13.2),(60,12),(66,12)],1)
ring([(39,13),(40,15),(41,15.4),(54,15.4),(55,15),(56,13)],1)
for y in [40,54]:ring([(y,15),(y+.6,15.55),(y+1,15)],5)
ring([(59,12),(59.3,12.6),(60,12.6),(60.3,12)],4)
group='Bezel'
# Open lip, internal return and machined shoulders
ring([(4,13.4),(.7,13.4),(0,14.1),(0,15.1),(.9,16),(4,16),(4.5,15.5),(5,15.5),(5.5,16),(9,16),(10,15),(11,15),(12,15.6),(30,15.6),(32,14)],0,40,0,False)
label=charts[-1]
ring([(5,15.6),(5.8,16.5),(9,16.5),(9.8,15.6)],2,80,.75)
ring([(30.8,14),(31.4,14.7),(32,14.7),(32.4,14)],4)
group='Optics'
ring([(5,11.9),(3,12.4),(2.5,13.5),(4,13.7)],6,40,0,False)
ring([(10,3),(8,7),(5,10.8),(3.1,12.4),(4,12.8)],8,40,0,False)
ring([(9,3.3),(10,3.3)],9)
ring([(2.8,12.25),(3.1,12.3)],7,40)
lens=charts[-2]
group='Tail'
ring([(64,11.8),(65,13.2),(68,13.2),(69,12.6),(77,12.6),(79,11),(80,9)],0)
ring([(68,12.5),(69,13.6),(76,13.6),(77,12.5)],2,64,.85)
ring([(79,8.7),(81,8.7),(83.5,7.6),(84,6)],4)
for r in [3,5]:ring([(83.9,r-.4),(84.1,r),(83.9,r+.4)],6,24,0,False)
# Index the clamp on the second tooth forward of rail centre.
for verts,_,_ in groups.values():
    for v in verts:v.y-=25
print('triangles',[(k,sum(len(f)-2 for f in g[1])) for k,g in groups.items()],flush=True)
# Pack independent chart rectangles with two pixels of bleed on each side.
# Reserve extra texel density for the engraving and coated optic.
for index,c in enumerate(charts):
    if c is label or c is lens:
        w,h,m,patch=c
        k=2.1
        charts[index]=(w*k,h*k,m,[(g,i,np.array(u)*k) for g,i,u in patch])
charts.sort(key=lambda c:-c[1])
for scale in np.arange(6,.2,-.025):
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

import base64,zlib
# Arial Bold raster embedded for reproducible builds without OS font dependencies.
logo=np.frombuffer(zlib.decompress(base64.b64decode("eJytlH9IXlUYx7/n3Pu+6mhs2ExJZO/mvLqm0QiSas4/CmWwMcqyLVdCRVAMKmKFhWVFjWirjE0J+yOIlbWtUZDU2DDYIOaCZFZDy017J9jQ6Uo33x/3fHvOfVN8LfYa9Pxxn+fcc57nc597vue0kT+EoLBYU/jG95vhLjphnrX9Z1Y3+cr/wVJa63nePpXjuo6yLiROVn4yMvIMQlqr2QwbaJl23SB3flZqicTB1CL70rNdXXN6oVfzYr2QleN5a1wZXed5q+VdxCuFqm/fVyfvNu3teHKZXVhYUpKLNZ63XEm3yPO8InGRJ97t2P/cels+XOIVI2tH+776oK7G0ofe27+rfEFfDqrJyzcihDoyGoZzlrE7vqDYkeLA/bxaOThOvopvyY+glVLfkbuBRybsNP3d2kFpjH1lPXbYfb1SGlUDNp55U+l01kZy3LLuJc8L60de/oW9Q/Q5xmivifMzEcVRy2okx3JlcHOSsQrcJcUGTw3TcAvgTfP8AE//xhjfQUitmySHe2bsJ12T9RONeRB5fZJ2ZAVa6Y+ugGW1IG+U3K6y0ULT7eC1ER7IRW6X77cK6yr5Zw1uOGH8QVfhK5rPC3D3WDJxSwYWOxHGHianVgGVhle9gPUS8D7NIVFfL/k4HFVQaSXaSn5sWYZNyMZ95KV8rJ0x40ul9vPknkysZ3W2aibPyo8vj9G/aZa10edEIW73OV4Aq/qKxo4zxufhVF8bdFhtkL2PoIEmWltTWys/4EQm1qPIQhN5UvRUNkN/3d8s1z1DPoa9thNBbe2JWwEkeUhYV8j1UqNSWKuwiwmmdGOG/p1VP8dqTLG6ZXI+Kxsv0Hzp9pObVRhbpdbE0aYPjYjHsvwKqXFbwGqeZZFT/2BNFol4GjOxwiiZ5tA9CZ5bAuX2MXEwEuxJZ8BKls+xdtIMlFeUVxQXlXiWNXu5adxJxlc6OXgxEyuk0WVivUm+JVULRQ2lWIL2lDbSWDXkxRypXVydrywrSzs6MJQmDRuA/H6TgeW6qkGOnfFvlUNWMG24Ayi74PPTdNZKLIv6fAPI6uP0221MxC9ErQ1FtyB7kImJ15t+lV3OwFJY/rscu1P27nC+Z3Ky5eVRyepKZxUBTzNhDuw85jMm52tu77gNeDgVdV7kuWuzZNzGGT4VRJsCFfLrKfZnoTSN5egPUiWnH4Bl+YHF/ftlxbbTsfFj2yN/cDATS1UbMxWx97fG5pNXJo/XhYcZr8LadBbQ2H0pNnq4Cs5fbgno9Q==")),np.uint8).reshape(18,108)/255
for (w,h,m,patch),(x,y,W,H) in zip(charts,slots):
    u,v=np.meshgrid((np.arange(W)-2)/scale/2.1,(np.arange(H)-2)/scale/2.1)
    region=np.s_[y:y+H,x:x+W]
    if m==0 and patch[0][0]=='Bezel' and len(patch)>400:
        a=(u-w/2.1/4)/2.95
        b=(v-h/2.1+12)/15
        ink=logo[np.clip(((a+.5)*18).astype(int),0,17),np.clip(((b+.5)*108).astype(int),0,107)]
        ink*=((abs(a)<.5)&(abs(b)<.5))
        rgb[region]*=1-.91*ink[:,:,None]
        metal[region]*=1-ink
    if m==7 and len(patch)==1 and patch[0][1]==lens[3][0][1]:
        a=u/12.25-1;b=v/12.25-1
        r=np.hypot(a,b)
        glow=.14+.66*np.exp(-2.8*r*r)+.24*np.exp(-100*(r-.87)**2)+.18*np.exp(-16*((a+.3)**2+(b-.35)**2))
        rgb[region]=glow[:,:,None]*[.85,.94,1.04]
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
rig=dict(item=item,units='m',studM=.28,axes='roblox: +X character right, +Y up, +Z back (front -Z)',bodyCentres={'Head':[0,.392,0]},meshes=meshes,railAttach=dict(part='Head',side='left',helmet='helmet_wrenfold_caiman_bump',space='Head local metres',point=[-.212,.113,-.025],forward=[0,0,-1],ballCentre=[-.2215,.114,-.025]))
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
pts=np.array([list(v) for vs,_,_ in groups.values() for v in vs])
w,d,h=np.ptp(pts,axis=0)
gap=pts[:,0].min()-168
assert gap>0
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

render('closeup',(1,-.72,.35),(.219,-.031,.516),.106)
helmet=root.parent/'helmet_wrenfold_caiman_bump'
maps=json.loads((helmet/'pbr.json').read_text())
bpy.ops.import_scene.fbx(filepath=str(helmet/(helmet.name+'.fbx')),use_image_search=False)
parts=list(bpy.context.selected_objects)
shell=next(o for o in parts if o.name=='Head_Shell')
factor=.406/shell.dimensions.x
for o in parts:
    o.scale*=factor;o.location*=factor
    material(o,helmet,maps[o.name])

bpy.context.view_layer.update()
limit=max((o.matrix_world@v.co).x for o in parts for v in o.data.vertices)*1000
railgap=213-limit
for part in parts:
    vs=np.array([list(part.matrix_world@v.co) for v in part.data.vertices])*1000-[0,0,392]
    for g,(vertices,_,_) in groups.items():
        delta=np.min(np.array([list(v) for v in vertices]),0)-vs.max(0)
        assert delta.max()>=railgap-.001,(part.name,g,delta)
print('GAPS',gap,railgap,limit,flush=True)
assert 0<railgap<.3
(root/'CHECKS.md').write_text(f"""# Lumivane K1 checks

Width x height x depth in Head space is {w:.2f} x {h:.2f} x {d:.2f} mm ({w/280:.4f} x {h/280:.4f} x {d/280:.4f} studs).
The 336 mm rounded head has at least {gap:.2f} mm clearance. The imported Caiman has at least {railgap:.2f} mm clearance at the clamp. Each accessory and helmet mesh pair is separated laterally or vertically by at least this distance.

Mesh | Triangles
---|---:
"""+''.join(f"{n} | {m['tris']}\n" for n,m in meshes.items())+f"""
Total {total} triangles. FBX identity transforms, one UV set per mesh, {overlap} UV overlaps by triangle separating-axis test across the full atlas.
""")
(root/'README.md').write_text("""# Lumivane K1 Helmet Light

The pale grey-tan lamp has a fluted selector, recessed coated lens, turned barrel and ribbed push-button tail. A dark collar and ball joint connect to a two-screw clamp on the left Caiman rail. The forward pose is fixed. The scale follows the requested R15 dimensions. Hidden hardware and mark size are inferred.

Run Blender 5.3 with -b -t 8 -P build_hp_light_k1.py. The helmet and mannequin appear only in mounted renders.
""")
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
cam.data.lens=127
render('34',(.71,-1,.46),(.022,-.025,.467),.58)
cam.data.type='ORTHO'
render('left',(1,0,0),(0,0,.433),.56)
render('front',(0,-1,0),(0,0,.433),.56)
render('back',(0,1,0),(0,0,.433),.56)
