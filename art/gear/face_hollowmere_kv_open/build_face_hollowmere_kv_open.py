"""Blender 5.3 -b --factory-startup -P build_face_hollowmere_kv_open.py"""
import bpy, json, sys
import numpy as np
from pathlib import Path
from math import *
from mathutils import Vector
from io_scene_fbx import parse_fbx
root=Path(__file__).resolve().parent
item=root.name
tex=root/'textures_pbr'
prev=root/'previews'
for folder in (tex,prev): folder.mkdir(exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
# Work in head-centred mm. Each quadrant has a straight section and two half corners.
R=84
L=192+R*pi/2
def arc(i):
    q,j=divmod(i+8,16)
    return q*L+(j-8)*19.2 if abs(j-8)<=5 else q*L+copysign(96+(abs(j-8)-5)*R*pi/12,j-8)
def point(s,z,r=R):
    q=floor(s/L+.5)
    d=s-q*L
    a=max(0,abs(d)-96)/R
    x=copysign(min(96,abs(d))+r*sin(a),d)
    y=-96-r*cos(a)
    return [(x,y,z),(-y,x,z),(-x,-y,z),(y,-x,z)][q%4]
groups={}
def face(g,*corners):
    verts,faces,uv=groups.setdefault('Head_'+g,({},[],[]))
    for k in range(1,len(corners)-1):
        tri=[corners[j] for j in (0,k,k+1)]
        ids=[verts.setdefault(tuple(round(v,6) for v in p),len(verts)) for p,t in tri]
        if len(set(ids))==3:
            faces.append(ids)
            uv.extend(t for p,t in tri)
# Meridian distances keep the fabric grain aligned around the sides.
rows=[(-162,37,0),(-165,39,4),(-165,41,8)]
for k in range(4,-1,-1):
    a=k*pi/12
    rows.append((max(-165,-96-R*sin(a)),R*cos(a),11+(5-k)*22))
for z in [-78,-56,-39,-22,-5,12,29,46,63,80,96]:
    rows.append((z,R,121+z+96))
for k in range(1,7):
    a=k*pi/12
    rows.append((96+R*sin(a),R*cos(a),313+k*22))
def uv(s,t,half=0):
    return (512+(s-half*2*L)*1.52,8+half*370+t*.79)
for i in range(-16,48):
    h=int(i>=16)
    def grid(j,row):
        z,r,t=rows[row]
        return point(arc(j),z,r),uv(arc(j),t,h)
    for k,(z,r,t) in enumerate(rows[:-1]):
        if -8<=i<8 and -56<=z<80: continue
        face('Rib' if z<-56 else 'Jersey',grid(i,k),grid(i+1,k),grid(i+1,k+1),grid(i,k+1))
    def cap(j):
        x,y,z=point(arc(j),180,0)
        return (x,y,z),(150+x*1.3,883+y*1.3)
    face('Jersey',((0,0,180),(150,883)),cap(i),cap(i+1))
# Clockwise when seen from inside. Map the rectangular boundary to shaped concentric welt loops.
boundary=([(i,-4) for i in range(-8,8)]+[(8,j) for j in range(-4,4)]
          +[(i,4) for i in range(8,-8,-1)]+[(-8,j) for j in range(4,-4,-1)])
def loop(i,j,k):
    s,z=arc(i),12+17*j
    u,v=i/8,j/4
    f=(abs(u)**3+abs(v)**3)**(-1/3)
    x,y=u*f,v*f
    # Lower rim lifts slightly over the nose, brow line dips in a soft W.
    def profile(b):
        return (x*(144+b),18+y*(50+b)-exp(-(x/.235)**2)*(21 if y>0 else -4))
    if k==0: return point(s,z),uv(s,217+z)
    b,r=[None,(11,84),(9,85),(6,87),(2,86),(0,82),(0,77),(2,76)][k]
    s,z=profile(b)
    if k<5: t=uv(s,217+z)
    else: 
        a,c=profile((0,-4,-7)[k-5])
        t=uv(a,217+c)
    return point(s,z,r),t
for i,p in enumerate(boundary):
    q=boundary[(i+1)%len(boundary)]
    for k in range(7):
        face('Jersey' if k<2 else 'Welt',loop(*p,k),loop(*q,k),loop(*q,k+1),loop(*p,k+1))
# Yarn relief, alternating stitch legs, paired rib columns and tonal fibre noise.
Y,X=np.mgrid[:1024,:1024]+.5
rng=np.random.default_rng(413)
grain=rng.normal(size=X.shape)
v=(Y-8)%370/.79-217
rib=np.clip((-v-52)/24,0,1)*(Y<740)
U=(X-512)/(L*1.52)*64
V=v/4.2
U=np.where(Y>740,X/6.5,U)
V=np.where(Y>740,Y/5.5,V)
phase=2*pi*(U+.19*np.cos(2*pi*V)*np.sin(pi*U))
stitch=np.cos(phase)*.7+np.cos(2*pi*(V-.42*np.abs(np.sin(pi*U))))*.45
groove=np.cos(pi*U)*.5+.5
h=.19*stitch+.075*grain+rib*(0.85*groove-.42*(1-groove)**5)
dy,dx=np.gradient(h)
normal=np.stack([-dx,-dy,np.ones_like(h)],2)
normal/=np.linalg.norm(normal,axis=2,keepdims=True)
tone=1+.048*stitch+.033*grain+rib*(groove-.5)*.11
color=(np.array([74,82,72])-rib[:,:,None]*[12,12,10])*tone[:,:,None]/255
paths={}
for name,data in dict(BaseColor=color,Normal=.5+normal*.5,Roughness=.86+.024*grain-.025*stitch,Metalness=X*0).items():
    path=tex/f'{item}_{name}.png'
    paths[name]=path.relative_to(root).as_posix()
    img=bpy.data.images.new(name,1024,1024,alpha=False)
    img.colorspace_settings.name='Non-Color'
    rgba=np.ones((1024,1024,4),np.float32)
    rgba[:,:,:3]=data if data.ndim==3 else data[:,:,None]
    img.pixels.foreach_set(rgba.ravel())
    img.filepath_raw=str(path)
    img.file_format='PNG'
    img.save()
    bpy.data.images.remove(img)
obs=[]
for name,(verts,faces,uvs) in groups.items():
    m=bpy.data.meshes.new(name)
    m.from_pydata(np.array(list(verts))*.001+[0,0,.392],[],faces)
    m.update()
    m.uv_layers.new().data.foreach_set('uv',(np.array(uvs,np.float32)/1024).ravel())
    m.polygons.foreach_set('use_smooth',[True]*len(faces))
    ob=bpy.data.objects.new(name,m)
    bpy.context.collection.objects.link(ob)
    ob.select_set(True)
    obs.append(ob)
    mat=bpy.data.materials.new(name[5:])
    mat.diffuse_color=(.055,.067,.05,1)
    m.materials.append(mat)
bpy.ops.export_scene.fbx(filepath=str(root/(item+'.fbx')),use_selection=True,
    axis_forward='-Z',axis_up='Y',bake_space_transform=True,apply_unit_scale=False,
    global_scale=1/28,use_triangles=True,bake_anim=False,object_types={'MESH'})
(root/'pbr.json').write_text(json.dumps(dict.fromkeys(groups,paths),indent=2)+'\n')
# Read back the FBX, including the actual triangulation and UV indices.
tree,_=parse_fbx.parse(str(root/(item+'.fbx')))
def children(n,key): return [x for x in n.elems if x.id==key]
def one(n,key): return children(n,key)[0]
objects=one(tree,b'Objects')
records={}
triangles=[]
atlas=[]
for model in children(objects,b'Model'):
    props={p.props[0]:p.props[4:] for p in children(one(model,b'Properties70'),b'P')}
    for key,default in [(b'Lcl Translation',0),(b'Lcl Rotation',0),(b'Lcl Scaling',1)]:
        assert np.allclose(props.get(key,[default]*3),default,atol=1e-6)
for geo in children(objects,b'Geometry'):
    links={c.props[1]:c.props[2] for c in children(one(tree,b'Connections'),b'C')}
    name=next(m for m in children(objects,b'Model') if m.props[0]==links[geo.props[0]]).props[1].split(b'\0')[0].decode()
    pts=np.array(one(geo,b'Vertices').props[0]).reshape(-1,3)*.28
    local=pts*[-1,1,-1]-[0,.392,0]
    idx=np.array(one(geo,b'PolygonVertexIndex').props[0]).reshape(-1,3)
    assert (idx[:,2]<0).all() and (idx[:,:2]>=0).all()
    idx[:,2]=~idx[:,2]
    triangles.extend(local[idx]*1000)
    records[name]=dict(part='Head',min=local.min(0).tolist(),max=local.max(0).tolist(),tris=len(idx))
    layer,=children(geo,b'LayerElementUV')
    coords=np.array(one(layer,b'UV').props[0]).reshape(-1,2)
    atlas.extend(coords[np.array(one(layer,b'UVIndex').props[0])].reshape(-1,3,2))
assert set(records)==set(groups)
rig=dict(item=item,units='m',studM=.28,axes='roblox: +X character right, +Y up, +Z back (front -Z)',bodyCentres={'Head':[0,.392,0]},meshes=records)
(root/'rig.json').write_text(json.dumps(rig,indent=2)+'\n')
# Strict separating axes in UV space. Shared edges and vertices are allowed.
A=np.array(atlas)*1024
lo,hi=A.min(1),A.max(1)
assert A.min()>0 and A.max()<1024
edges=np.roll(A,-1,axis=1)-A
area=edges[:,0,0]*edges[:,1,1]-edges[:,0,1]*edges[:,1,0]
print('uv area',area.min(),area.max())
pairs=[]
for i in range(len(A)):
    j=np.where(((hi[i+1:]>lo[i])&(lo[i+1:]<hi[i])).all(1))[0]+i+1
    pairs.extend((i,k) for k in j)
a,b=np.array(pairs).T
axes=np.concatenate([edges[a],edges[b]],1)[:,:,::-1]*[1,-1]
pa=axes@A[a].transpose(0,2,1)
pb=axes@A[b].transpose(0,2,1)
bad=((pa.max(2)>pb.min(2)+1e-8)&(pb.max(2)>pa.min(2)+1e-8)).all(1)
print('overlaps',bad.sum(),a[bad][:10])
assert not bad.any() and min(abs(area))>1e-6
# Each triangle lies beyond a supporting plane of the rounded cube.
# A vertex provides an independent upper bound on the minimum.
T=np.array(triangles)
cent=T.mean(1)
D=cent-cent.clip(-96,96)
N=D/np.linalg.norm(D,axis=1)[:,None]
gap=(T*N[:,None,:]).sum(2).min(1)-96*abs(N).sum(1)-72
upper=np.linalg.norm(T-T.clip(-96,96),axis=2).min()-72
# Refine the closest support by alternating projections on triangle and core box.
for tri in T[gap<upper]:
    p=tri.mean(0)
    e=np.roll(tri,-1,axis=0)-tri
    inv=np.linalg.pinv((tri[1:]-tri[0]).T)
    for it in range(500):
        q=p.clip(-96,96)
        d=p-q
        n=d/np.linalg.norm(d)
        lower=(tri@n).min()-96*abs(n).sum()-72
        upper=min(upper,np.linalg.norm(d)-72)
        if lower>=upper-.00001: break
        w=inv@(q-tri[0])
        if min(w)>=0 and w.sum()<=1:
            p=tri[0]+w@(tri[1:]-tri[0])
        else:
            t=(((q-tri)*e).sum(1)/(e*e).sum(1)).clip(0,1)
            pts=tri+e*t[:,None]
            p=pts[np.linalg.norm(pts-q,axis=1).argmin()]
    assert lower>=upper-.00001
torso=T[:,:,1].min()+168
print('fit',gap.min(),upper,torso,len(T))
assert gap.min()>0 and torso>0 and len(T)<6000
size=np.ptp(T.reshape(-1,3),axis=0)
report=['# Hollowmere KV Hood (open)','','Measured from the triangulated FBX in Head coordinates.','',
    '| Dimension | mm | studs |','|---|---:|---:|']
for label,val in zip(['Width','Height','Depth','Minimum head clearance','Torso clearance'],[*size,upper,torso]):
    report.append(f'| {label} | {val:.3f} | {val/280:.5f} |')
report+=['',f'Zero intersections. Each face was tested against a supporting plane of the 336 mm cube with 72 mm fillets. Closest surface (refined by alternating projections) {upper:.3f} mm. Torso top at Head Y = −168 mm.','','| Mesh | Triangles |','|---|---:|']
report += [f"| {key} | {r['tris']} |" for key,r in records.items()]
report += [f'| Total | {len(T)} |','','Identity transforms. One UV set per mesh. Zero positive-area UV overlaps across the atlas (triangle separating-axis test).']
(root/'CHECKS.md').write_text('\n'.join(report)+'\n',encoding='utf8')
for ob in obs:
    mat=ob.data.materials[0]
    mat.use_nodes=True
    nodes=mat.node_tree.nodes
    link=mat.node_tree.links.new
    bs=nodes.get('Principled BSDF')
    bs.inputs['Specular IOR Level'].default_value=.21
    for key,path in paths.items():
        n=nodes.new('ShaderNodeTexImage')
        n.image=bpy.data.images.load(str(root/path),check_existing=True)
        if key!='BaseColor': n.image.colorspace_settings.name='Non-Color'
        if key=='Normal':
            bump=nodes.new('ShaderNodeNormalMap')
            bump.inputs['Strength'].default_value=.63
            link(n.outputs[0],bump.inputs['Color'])
            n=bump
        link(n.outputs[0],bs.inputs[{'Metalness':'Metallic','BaseColor':'Base Color'}.get(key,key)])
def mannequin():
    def block(pos,dims,r,c,angle=0):
        bpy.ops.mesh.primitive_cube_add(size=1,location=Vector(pos)*.001+Vector((0,0,.392)))
        o=bpy.context.object
        o.dimensions=Vector(dims)*.001
        bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
        o.rotation_euler.y=angle
        mod=o.modifiers.new('Round','BEVEL')
        mod.width=r*.001
        mod.segments=16
        o.modifiers.new('Normals','WEIGHTED_NORMAL')
        mat=bpy.data.materials.new('Stand')
        mat.use_nodes=True
        mat.diffuse_color=(*c,1)
        mat.node_tree.nodes.get('Principled BSDF').inputs['Base Color'].default_value=(*c,1)
        o.data.materials.append(mat)
        return mat
    dark=(.035,.015,.011)
    block((0,0,0),(336,)*3,72,(1,.68,.49))
    block((0,0,-278),(560,280,220),36,(.075,.09,.07))
    block((0,0,-169),(208,212,32),12,(.045,.055,.04))
    for sign in (-1,1):
        block((sign*52,-160,8),(77,26,32),12,(.92,.94,1))
        ink=block((sign*52,-168,34),(70,5,7),2,dark,-sign*.06)
        bpy.ops.mesh.primitive_uv_sphere_add(location=(sign*.052,-.173,.400))
        eye=bpy.context.object
        eye.scale=(.012,.002,.013)
        eye.data.materials.append(ink)
    block((0,-168,-68),(65,4,6),2,dark)
def aim(o,t): o.rotation_euler=(Vector(t)-o.location).to_track_quat('-Z','Y').to_euler()
sc=bpy.context.scene
sc.render.engine='CYCLES'
sc.cycles.samples=10
sc.cycles.max_bounces=3
sc.cycles.use_denoising=True
sc.view_settings.exposure=-1.52
sc.render.resolution_x=sc.render.resolution_y=480 if 'test' in sys.argv else 800
sc.render.resolution_percentage=100
sc.world=bpy.data.worlds.new('Studio')
sc.world.color=(.24,.26,.29)
center=(0,0,.387)
for pos,power,r in [((-.65,-.85,1.55),48,.95),((1,-.4,.85),22,.72),((.15,1,1.28),58,.65),((0,-.8,.31),11,.55)]:
    bpy.ops.object.light_add(type='AREA',location=pos)
    o=bpy.context.object
    o.data.color=(.83,.92,1)
    o.data.energy=power
    o.data.shape='DISK'
    o.data.size=r
    aim(o,center)
bpy.ops.object.camera_add()
cam=sc.camera=bpy.context.object
cam.data.type='ORTHO'
for view,vec in [('closeup',(.38,-1,.19)),('34',(.48,-1,.14)),('front',(0,-1,0)),('left',(1,0,0)),('back',(0,1,0))]:
    if 'test' in sys.argv and view!='34':continue
    if view=='34':mannequin()
    t=(.046,-.142,.39) if view=='closeup' else center
    cam.data.ortho_scale=.294 if view=='closeup' else .467 if view=='34' else .437
    cam.location=Vector(t)+Vector(vec)*2
    aim(cam,t)
    sc.render.filepath=str(prev/f'preview_{view}.png')
    bpy.ops.render.render(write_still=True)
# Keep comparison images outside the asset repository.
refs=root.parents[3]/'gear-refs'
source=refs/'queue/refs/facewear/face-1.png'
if source.exists() and 'test' not in sys.argv:
    panels=[]
    for path in [source]+[prev/f'preview_{v}.png' for v in ('34','front','left','back')]:
        im=bpy.data.images.load(str(path))
        w,h=im.size
        im.scale(660,round(660*h/w))
        panel=np.zeros((660,660,4),np.float32)
        panel[:,:,3]=1
        start=(660-im.size[1])//2
        panel[start:start+im.size[1]]=np.array(im.pixels[:]).reshape(-1,660,4)
        panels.append(panel)
    sheet=bpy.data.images.new('Compare',3300,660,alpha=False,float_buffer=False)
    sheet.colorspace_settings.name='Non-Color'
    sheet.pixels.foreach_set(np.concatenate(panels,axis=1).ravel())
    sheet.filepath_raw=str(refs/f'compare_{item}.png')
    sheet.file_format='PNG'
    sheet.save()

