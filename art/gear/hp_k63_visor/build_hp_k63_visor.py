"""Build the K-63 Armoured Visor in background mode."""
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
pivot=V((0,48,31))
angle=59
def rotate(v,a):
    x,y,z=v-pivot
    t=radians(a)
    return pivot+V((x,y*cos(t)-z*sin(t),z*cos(t)+y*sin(t)))
def world(p):return (-p.x*.001,-p.y*.001,(392+p.z)*.001)
pal=[('40462F',.48,.06),('393F29',.53,.04),('191C17',.72,0),
 ('484B36',.41,.4),('575944',.38,.55),('626551',.35,.67),('181A14',.6,0),('354848',.105,.28)]
groups={}
charts=[]
group='Plate'
# Each mantle unwraps to one strip; caps use planar projections.
def loft(rows,m,smooth=True,caps=True):
    verts,faces,shade=groups.setdefault(group,[[],[],[]])
    n=len(rows[0])
    ids=[]
    for row in rows:
        ids.append(list(range(len(verts),len(verts)+n)))
        verts.extend(row)
    bounds=np.cumsum([0]+[max(1.7,max((r[(j+1)%n]-r[j]).length for r in rows)) for j in range(n)])
    width=bounds[-1]
    def face(idx,uv,sm):
        faces.append(idx);shade.append(sm)
        return (group,len(faces)-1,uv)
    patch=[];v=0
    for i,(r,s) in enumerate(zip(rows,rows[1:])):
        d=max((b-a).length for a,b in zip(r,s))
        for j in range(n):
            k=(j+1)%n
            u,w=bounds[j:j+2]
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
# Millimetres in the deployed position. Each station gives the inner bend
# and the local outward normal. The straight returns continue to the hinge.
arc=[]
for j in range(25):
    t=j*pi/48
    arc.append((226*sin(t),118+141*cos(t),atan2(141*sin(t),226*cos(t))))
def mirror(path):
    return [(-x,y,-a) for x,y,a in path[:0:-1]]+path
def point(st,d,z):
    x,y,a=st
    return V((x+d*sin(a),y+d*cos(a),z))
def strip(path,l,h,b,t,m,c=1):
    rows=[]
    for st in path:
        low=b(st) if callable(b) else b
        high=t(st) if callable(t) else t
        rows.append([point(st,d,z) for d,z in [(l+c,low),(h-c,low),(h,low+c),(h,high-c),(h-c,high),(l+c,high),(l,high-c),(l,low+c)]])
    loft(rows,m,True)
    # Split the broad lands from the edge bevels.
    shade=groups[group][2]
    off=len(shade)-2-8*(len(rows)-1)
    for i in range(len(rows)-1):
        for j in (1,3,5,7):shade[off+i*8+j]=False
def side(y):return (226,y,pi/2)
def hand(path,s):
    return path if s>0 else [(-x,y,-a) for x,y,a in path[::-1]]
group='Plate'
window=mirror(arc[:15])
strip(window,0,6,33,76,0)
strip(window,0,6,-151,-65,0)
for s in [-1,1]:
    def lower(st):
        y=st[1]
        return -151 if y>=124 else -103-sqrt(max(0,48**2-(124-y)**2))
    strip(hand(arc[14:]+[side(y) for y in [110,100,91,84,79,77,76]],s),0,6,lower,lambda st:61+15*min(1,(st[1]-76)/42),0)
    # Rounded ear with a concave transition to the cheek.
    ys=[76,75,73,70,66,61,56,48,41,34,28,23,20,19.2]
    def bottom(st):
        y=st[1]
        return -14+sqrt(max(0,30**2-(y-46)**2)) if y>=48 else 16+15*(1-sqrt(max(0,1-((48-y)/29)**2)))
    def top(st):
        y=st[1]
        return 61 if y>=48 else 31+30*sqrt(max(0,1-((48-y)/29)**2))
    strip(hand([side(y) for y in ys],s),0,6,bottom,top,0,.7)
group='Frame'
rim=mirror(arc+[side(112)])
for z in [33,-82]:
    strip(rim,5,31,z,z+17,1,1.7)
for s in [-1,1]:
    strip(hand(arc[14:]+[side(112)],s),5,31,-65,33,1,1.4)
group='Seal'
for z in [-65,29]:strip(window,9,28,z,z+4,2,.75)
for s in [-1,1]:strip(hand([tuple(.32*a+.68*b for a,b in zip(arc[13],arc[14])),arc[14]],s),8,28,-62,30,2,1)
group='Glass'
strip(window,10,26,-62,30,7,1)
group='Hardware'
for s in [-1,1]:
    turned(pivot,s*X,[(225.2,17),(232,17),(233,14),(234,11)],3,24)
    turned(pivot,s*X,[(234,8),(236,8),(237,6)],4,16)
    turned(pivot,s*X,[(237,3.8),(237.3,3.8)],6,6)
    for z in [-49,17]:
        p=V((0,134,z))
        turned(p,s*X,[(253,8),(257,8),(258,6.6)],3,16)
        turned(p,s*X,[(258,5),(259,4)],5,12)
        turned(p,s*X,[(259,2.7),(259.2,2.7)],6,6)
    p=V((s*10,0,59))
    turned(p,Y,[(263,4.2),(266,4.2),(267,3)],3,12)
    turned(p,Y,[(267,1.7),(267.2,1.7)],6,6)
    # Spring catch beneath the ear.
    turned((0,85,-11),s*X,[(232,9),(235,9),(236,7)],3,16)
    box((s*235,78,-23),(4,12,32),1,1,-.48)
    box((s*239,71,-36),(12,14,5),3,1,-.48)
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
    if not mat.use_nodes:mat.use_nodes=True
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
    return [rotate(p,a) for p in groups[g][0]]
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
obs['Glass'].active_material.node_tree.nodes.get('Principled BSDF').inputs['Alpha'].default_value=.32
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
rig=dict(item=item,units='m',studM=.28,axes='+X character right, +Y up, +Z back (front -Z)',bodyCentres={'Head':[0,.392,0]},meshes=meshes,hinge=dict(pivot=[0,.031,-.048],space='Head local metres',axis=[1,0,0],upDegrees=angle,downDegrees=0,exportPose='up',moving=[o.name for g,o in obs.items()]))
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
lines=['# K-63 Armoured Visor checks','', 'Pose | Width (mm) | Height (mm) | Depth (mm)','---|---:|---:|---:']
for label,a in [('Up',angle),('Down',0)]:
    w,d,h=np.ptp(np.array([list(p) for g in groups for p in pose(g,a)]),axis=0)
    lines.append(f'{label} | {w:.2f} | {h:.2f} | {d:.2f}')
lines+=['','Mesh | Triangles','---|---:']+[f"{k} | {m['tris']}" for k,m in meshes.items()]+[f'**Total** | **{total}**','','Identity transforms and one UV set per mesh. Zero UV overlaps across the atlas, tested by separating axes on exported triangles.','']
sc=bpy.context.scene
sc.view_settings.exposure=-1.22
sc.render.engine='CYCLES'
sc.cycles.samples=14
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
    if power==11:l.visible_glossy=False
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
def deploy(a):
    for g,o in obs.items():
        for v,p in zip(o.data.vertices,pose(g,a)):v.co=world(p)
        o.data.update()
# Transmission for the studio glass. The packed maps retain a smoked tint.
bs=obs['Glass'].active_material.node_tree.nodes.get('Principled BSDF')
bs.inputs['Transmission Weight'].default_value=.85
nt=obs['Glass'].active_material.node_tree
nt.links.remove(bs.inputs['Base Color'].links[0])
bs.inputs['Base Color'].default_value=(.68,.79,.78,1)
bs.inputs['Alpha'].default_value=1
mix=nt.nodes.new('ShaderNodeMixShader')
mix.inputs[0].default_value=.83
transparent=nt.nodes.new('ShaderNodeBsdfTransparent')
transparent.inputs[0].default_value=(.88,.94,.93,1)
nt.links.new(bs.outputs[0],mix.inputs[1])
nt.links.new(transparent.outputs[0],mix.inputs[2])
nt.links.new(mix.outputs[0],nt.nodes.get('Material Output').inputs[0])
sc.cycles.max_bounces=7
if '--test' not in sys.argv:
    deploy(0)
    render('closeup',(.86,-1,.38),(0,-.165,.35),.662)
    deploy(angle)
helmet=root.parent/'helmet_kordava_k63'
maps=json.loads((helmet/'pbr.json').read_text())
bpy.ops.import_scene.fbx(filepath=str(helmet/(helmet.name+'.fbx')),use_image_search=False)
parts=list(bpy.context.selected_objects)
shell=next(o for o in parts if o.name=='Head_Shell')
factor=.412/shell.dimensions.x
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
for deg in range(1,angle):
    _,tree=surface(obs.values(),deg)
    assert not tree.overlap(hb),deg
lines.append('No helmet crossings at one-degree intervals between stops.\n')
for label,a in [('Up',angle),('Down',0)]:
    av,ab=surface(obs.values(),a)
    for g,o in obs.items():
        vs,b=surface([o],a)
        print(g,len(b.overlap(hb)),min((hb.find_nearest(v)[3],tuple(v)) for v in vs),flush=True)
    count=len(ab.overlap(hb))
    dist=min(min(b.find_nearest(v)[3] for v in vs) for vs,b in [(hv,ab),(av,hb)])
    print(label,'helmet',count,dist,flush=True)
    assert count==0 and abs(dist-.7)<.001
    # Lower bound from each triangle's enclosing box versus rounded head.
    tris=[]
    for g,o in obs.items():
        vs=np.array([list(p) for p in pose(g,a)])
        tris.extend(vs[[list(t.vertices) for t in o.data.loop_triangles]])
    tris=np.array(tris)
    delta=np.maximum(0,np.maximum(tris.min(1),-tris.max(1))-96)
    gap=np.linalg.norm(delta,axis=1).min()-72
    torso=tris[:,:,2].min()+168
    assert min(gap,torso)>0
    lines.append(f'{label} head clearance at least {gap:.2f} mm, torso clearance at least {torso:.2f} mm. Zero body intersections.\n')
    lines.append(f'{label} helmet clearance {dist:.3f} mm. {count} crossing triangle pairs.\n')
lines.append('Head bounds use each triangle box against a 192 mm cube with a 72 mm round offset. Torso top is 168 mm below head centre. Helmet tested by triangle intersection and bidirectional vertex-to-surface distance. The limiting interface is the flat hinge seat at 225.2 mm against the stub end at 224.5 mm.')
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
render('34',(.77,-1,.32),(0,-.053,.429),.70)
render('left',(1,0,0),(0,-.055,.429),.70)
render('front',(0,-1,0),(0,0,.429),.70)
render('back',(0,1,0),(0,0,.429),.70)
deploy(0)
render('down',(.59,-1,.14),(0,-.05,.41),.69)
