"""Ostrin Roamer. Parametric geometry in Head-local millimetres."""
import bpy, bmesh, json, sys
import numpy as np
from math import sin,cos,pi
from pathlib import Path
from mathutils import Vector
root=Path(__file__).resolve().parent
item='eyes_ostrin_roamer'
bpy.ops.wm.read_factory_settings(use_empty=True)
groups={k:([],[]) for k in ('Frame','Lens','Hardware')}

def loft(group,rows,closed=False):
    v,f=groups[group]
    start=len(v)
    n=len(rows[0])
    for row in rows:
        v.extend(row)
    for i in range(len(rows)-int(not closed)):
        a=start+i*n
        b=start+(i+1)%len(rows)*n
        for j in range(n):
            k=(j+1)%n
            f.append((a+j,a+k,b+k,b+j))
    if not closed:
        f.extend([list(range(start,start+n)),list(range(len(v)-n,len(v)))])

def spline(points,steps):
    p=np.array(points,float)
    for i in range(len(p)):
        a,b,c,d=p[(np.arange(4)+i-1)%len(p)]
        for t in np.arange(steps)/steps:
            yield b+.5*t*(c-a+t*(2*a-5*b+4*c-d+t*(3*(b-c)+d-a)))

# Matched outer and aperture contours, starting at nasal brow
profile=list(spline([
(7,29,18,24),(16,39,26,32),(62,43,62,35),(112,42,106,34),
(132,35,121,28),(134,9,124,9),(129,-22,120,-19),
(116,-37,110,-32),(78,-44,78,-40),(42,-39,47,-34),
(23,-22,33,-19),(11,6,21,6)],4))
def wrap(x):
    return -185+.00105*x*x+.004*max(0,x-90)**2

def rect(a,b,r):
    return [(a-r,b),(-a+r,b),(-a,b-r),(-a,-b+r),(-a+r,-b),(a-r,-b),(a,-b+r),(a,b-r)]

temple_uv={}
for s in (-1,1):
    rows=[]
    for u,y in [(0,-3.6),(.12,-5),(.86,-5),(1,-3.8),(1,3.8),(.86,5),(.12,5),(0,3.6)]:
        row=[]
        for x,z,h,k in profile:
            X=x+u*(h-x)
            row.append((s*X,wrap(X)+y,z+u*(k-z)))
        rows.append(row)
    loft('Frame',rows,True)
    # Shallow cylindrical lens with a buried edge
    rows=[]
    for y,scales in [(-1.35,[.24,.5,.75,1.016]),(1.35,[1.016,.75,.5,.24])]:
        for r in scales:
            row=[]
            for _,_,x,z in profile:
                X=71+r*(x-71)
                row.append((s*X,wrap(X)+y,r*z))
            rows.append(row)
    loft('Lens',rows)
    # Swept arms, with a flat hinge block and gently dropped ends
    path=[(125,-165,25,11,5),(132,-160,25,12,5),(144,-152,25,12,5),
          (155,-142,25,12,5),(165,-130,25,11.8,5),(171.5,-116,25,11.5,5),
          (174.4,-101,25,11,4.7),(174.2,-85,25,10.8,4.5),(174,-48,25,10.4,4),
          (174,-6,25,9.7,3.8),(174,25,22,8.6,3.8),(174,41,20,7.7,3.8),
          (174,52,16,7,3.8),(174,62,10,6.6,3.8),(174,71,1,6.4,3.8),
          (174,78,-9,6.3,3.8),(174,82,-16,5.9,3.7),(174,84,-20,4.4,3.2),(174,85,-22,2,2)]
    rows=[]
    for i,(x,y,z,h,w) in enumerate(path):
        t=np.subtract(path[min(i+1,len(path)-1)][:3],path[max(0,i-1)][:3])
        d=np.array([t[1],-t[0],0.])
        d/=np.linalg.norm(d)
        up=np.cross(d,t/np.linalg.norm(t))
        rows.append([((x,y,z)+a*d+b*up)*[s,1,1] for a,b in rect(w,h,1.15)])
    # Reserve separate atlas islands for the outer hinge faces only.
    # Measure distance along the curve to keep the emblem undistorted.
    start=len(groups['Frame'][0])
    arc=np.r_[0,np.cumsum(np.linalg.norm(np.diff(np.array(rows)[:,0],axis=0),axis=1))]
    for j in range(4,8):
        for k in (6,7):
            temple_uv[start+8*j+k]=(512+245*s+5*s*(arc[j]-arc[6]),
                                    626+5*(rows[j][k][2]-25))
    loft('Frame',rows)
    # Two flush hinge rivets on each end piece
    for z in (20,29):
        loft('Hardware',[[(s*(132+.68*l+.733*r*cos(t)),-160-.733*l+.68*r*cos(t),z+r*sin(t))
                          for t in np.arange(12)*pi/6] for l,r in [(3,2.1),(5.4,2.1),(5.8,1.7)]])
loft('Frame',[[(x,-185+y,26+z) for y,z in rect(4.8,h,1.3)]
              for x,h in [(-14,12),(-8,10),(-5,9),(5,9),(8,10),(14,12)]])

tex=root/'textures_pbr'
tex.mkdir(exist_ok=True)
rng=np.random.default_rng(42)
grain=rng.normal(size=(1024,1024))
base=np.zeros((1024,1024,3))
rough=base.copy()
metal=base.copy()
normal=base.copy()
normal[:]=[128,128,255]
bands=[0,700,955,1024]
for i,(color,r,g) in enumerate([((74,62,56),127,1.65),((232,220,208),26,.12),((143,131,119),89,1)]):
    sl=slice(bands[i],bands[i+1])
    noise=grain[sl,:,None]*g
    base[sl]=color+noise
    rough[sl]=r+noise*3
    metal[sl]=255*(i==2)
    for axis in (0,1):
        normal[sl,:,axis]=128+np.gradient(noise[:,:,0],axis=1-axis)*2
# Ostrin insignia, a faceted O with a diagonal opening in the upper rim.
# Both arms use the same upright design when viewed from outside.
for cx in (267,757):
    patch=np.s_[596:656,cx-45:cx+45]
    y,x=np.mgrid[-30:30,-45:45]+.5
    x=x-.36*y
    radius=np.maximum(abs(x)/31+abs(y)/32,abs(y)/17)
    mask=np.clip(np.minimum(1-radius,radius-.53)*18+.5,0,1)
    mask*=np.clip(np.maximum(abs(x-6)-3, -y)+.5,0,1)
    a=mask[:,:,None]
    base[patch]+=a*([161,155,148]-base[patch])
    rough[patch]+=a*(92-rough[patch])
    metal[patch]=a*190
    dy,dx=np.gradient(mask)
    normal[patch]+=a*([128,128,255]-normal[patch])
    normal[patch][:,:,:2]-=np.stack((dx,dy),axis=2)*32
maps={}
for name,data in zip(['BaseColor','Roughness','Metalness','Normal'],[base,rough,metal,normal]):
    img=bpy.data.images.new(name,1024,1024,alpha=False)
    img.colorspace_settings.name='Non-Color'
    rgba=np.ones((1024,1024,4),np.float32)
    rgba[:,:,:3]=np.clip(data.round()/255,0,1)
    img.pixels.foreach_set(rgba.ravel())
    img.filepath_raw=str(tex/f'{item}_{name}.png')
    img.file_format='PNG'
    img.save()
    maps[name]='textures_pbr/'+Path(img.filepath_raw).name

def material(key):
    m=bpy.data.materials.new(key)
    m.use_nodes=True
    nt=m.node_tree
    bs=nt.nodes.get('Principled BSDF')
    for name,file in maps.items():
        n=nt.nodes.new('ShaderNodeTexImage')
        n.image=bpy.data.images.load(str(root/file),check_existing=False)
        if name!='BaseColor': n.image.colorspace_settings.name='Non-Color'
        out=n.outputs[0]
        if name=='Normal':
            node=nt.nodes.new('ShaderNodeNormalMap')
            nt.links.new(out,node.inputs['Color'])
            out=node.outputs[0]
        nt.links.new(out,bs.inputs[{'BaseColor':'Base Color','Metalness':'Metallic'}.get(name,name)])
    if key=='Lens':bs.inputs['Alpha'].default_value=.078
    return m

ops=bpy.ops
obs=[]
for i,(key,(v,f)) in enumerate(groups.items()):
    m=bpy.data.meshes.new('Head_'+key)
    m.from_pydata([(x*.001,(y-10)*.001,.392+z*.001) for x,y,z in v],[],f)
    bm=bmesh.new()
    bm.from_mesh(m)
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    for e in bm.edges:e.smooth=e.calc_face_angle(0)<1.02
    for face in bm.faces:face.smooth=True
    bmesh.ops.triangulate(bm,faces=list(bm.faces))
    bm.to_mesh(m)
    bm.free()
    o=bpy.data.objects.new(m.name,m)
    bpy.context.collection.objects.link(o)
    obs.append(o)
    ops.object.select_all(action='DESELECT')
    bpy.context.view_layer.objects.active=o
    o.select_set(True)
    ops.object.mode_set(mode='EDIT')
    ops.mesh.select_all(action='SELECT')
    ops.uv.smart_project(angle_limit=.95,island_margin=.004,scale_to_bounds=True)
    ops.object.mode_set(mode='OBJECT')
    for loop in m.uv_layers.active.data:
        u,v=loop.uv
        height=545 if key=='Frame' else bands[i+1]-bands[i]-10
        loop.uv=((5+1014*u)/1024,(bands[i]+5+height*v)/1024)
    if key=='Frame':
        branded=[p for p in m.polygons if all(j in temple_uv for j in p.vertices)]
        assert len(branded)==12
        assert all(abs(p.normal.x)>.75 for p in branded)
        for p in branded:
            for l in p.loop_indices:
                m.uv_layers.active.data[l].uv=np.array(temple_uv[m.loops[l].vertex_index])/1024
    m.materials.append(material(key))
ops.object.select_all(action='SELECT')
fbx=str(root/(item+'.fbx'))
ops.export_scene.fbx(filepath=fbx,use_selection=True,object_types={'MESH'},bake_anim=False,path_mode='RELATIVE',axis_forward='-Z',axis_up='Y')
(root/'pbr.json').write_text(json.dumps({o.name:maps for o in obs},indent=2))
for o in obs:o.hide_render=True
ops.import_scene.fbx(filepath=fbx,use_custom_normals=True)
rig=dict(item=item,units='m',studM=.28,axes='roblox: +X character right, +Y up, +Z back (front -Z)',bodyCentres={'Head':[0,.392,0]},meshes={})
uv=[]
points=[]
gaps={}
for o in list(bpy.context.selected_objects):
    name=o.name.split('.')[0]
    m=o.data
    print(name,o.matrix_world,len(m.uv_layers),flush=True)
    assert np.allclose(o.matrix_world,np.eye(4),atol=1e-6) and len(m.uv_layers)==1
    v=np.array([(p.co.x,p.co.z-.392,p.co.y) for p in m.vertices])
    points.extend(v)
    t=v[[list(p.vertices) for p in m.polygons]]*1000
    rig['meshes'][name]=dict(part='Head',min=v.min(0).tolist(),max=v.max(0).tolist(),tris=len(t))
    uv.extend(np.array([l.uv[:] for l in m.uv_layers.active.data]).reshape(-1,3,2))
    c=t.mean(1)
    n=np.maximum(abs(c)-96,0)*np.sign(c)
    n/=np.linalg.norm(n,axis=1)[:,None]
    support=(t*n[:,None]).sum(2).min(1)-96*abs(n).sum(1)-72
    gaps[name]=support.min()
    # Tighten conservative bounds by projecting onto each triangle and inner cube.
    from mathutils.geometry import closest_point_on_tri
    for j in np.where(support<3)[0]:
        p=c[j]
        tri=list(map(Vector,t[j]))
        for _ in range(60):
            q=np.clip(p,-96,96)
            p=np.array(closest_point_on_tri(Vector(q),*tri))
        axis=p-np.clip(p,-96,96)
        axis/=np.linalg.norm(axis)
        support[j]=max(support[j],(t[j]@axis).min()-96*abs(axis).sum()-72)
    gaps[name]=support.min()
    print('min triangle',t[support.argmin()])
    print(name,len(t),support.min(),flush=True)
    bpy.data.objects.remove(o,do_unlink=True)
for o in obs:o.hide_render=False
(root/'rig.json').write_text(json.dumps(rig,indent=2))
# Strict triangle interior intersection using separating axes
uv=np.array(uv)
lo,hi=uv.min(1),uv.max(1)
idx,jdx=np.where(np.triu((lo[:,None,0]<hi[:,0])&(lo[:,0]<hi[:,None,0])&(lo[:,None,1]<hi[:,1])&(lo[:,1]<hi[:,None,1]),1))
a,b=uv[idx],uv[jdx]
edge=np.roll(uv,1,axis=1)-uv
axis=np.concatenate((edge[idx],edge[jdx]),axis=1)[:,:,::-1]*[1,-1]
axis/=np.linalg.norm(axis,axis=2)[:,:,None]
pa,pb=[q@axis.transpose(0,2,1) for q in (a,b)]
bad=(np.minimum(pa.max(1),pb.max(1))-np.maximum(pa.min(1),pb.min(1))>1e-9).all(1)
print('overlaps',bad.sum(),idx[bad][:10],flush=True)
size=np.ptp(points,axis=0)/.28
total=len(uv)
gap=min(gaps.values())
print('size',size,total,flush=True)
if not bad.any() and gap>0 and total<6000:
    (root/'CHECKS.md').write_text(f"""# Ostrin Roamer fit and export

Blender FBX readback in neutral Head space, 280 mm per stud.

| Mesh | Triangles | Minimum guaranteed gap (mm) |
|---|---:|---:|
"""+''.join(f"| {k} | {v['tris']} | {gaps[k]:.3f} |\n" for k,v in rig['meshes'].items())+f"""
Total {total} triangles. Width {size[0]:.4f}, height {size[1]:.4f}, depth {size[2]:.4f} studs.
Minimum clearance {gap:.3f} mm ({gap/280:.5f} studs). Zero head intersections.
Each triangle clears a supporting plane of the 336 mm cube with 72 mm roundovers.
The minimum occurs along the inside of a temple. The torso is below the head.
Identity transforms and one UV set per mesh. Zero UV overlaps across the atlas
by pairwise triangle separating axis test. Four shared 1024 x 1024 maps.
Two dedicated outer temple islands carry the satin Ostrin emblem, six triangles each.
""")
def solid(color):
    m=bpy.data.materials.new('Studio')
    m.use_nodes=True
    m.node_tree.nodes.get('Principled BSDF').inputs['Base Color'].default_value=(*color,1)
    return m
def block(p,d,r,m):
    ops.mesh.primitive_cube_add(size=1,location=p)
    o=bpy.context.object
    o.dimensions=d
    ops.object.transform_apply(location=False,rotation=False,scale=True)
    mod=o.modifiers.new('Round','BEVEL')
    mod.width=r
    mod.segments=20
    o.modifiers.new('Normals','WEIGHTED_NORMAL')
    o.data.materials.append(m)
    return o
def mannequin():
    block((0,0,.392),(.336,)*3,.072,solid((.86,.57,.41)))
    block((0,0,0),(.56,.28,.448),.026,solid((.074,.095,.068)))
    ink=solid((.056,.029,.023))
    white=solid((.79,.82,.86))
    def dot(x,y,z,w,h,m):
        ops.mesh.primitive_uv_sphere_add(location=(x,y,.392+z))
        o=bpy.context.object
        o.scale=(w,.001,h)
        o.data.materials.append(m)
        ops.object.shade_smooth()
    for s in (-1,1):
        dot(.062*s,-.1682,.001,.037,.013,white)
        dot(.062*s,-.169,.001,.012,.012,ink)
        block((.062*s,-.169,.417),(.074,.002,.006),.00095,ink).rotation_euler.y=.05*s
    dot(0,-.1683,-.102,.034,.003,ink)
sc=bpy.context.scene
sc.render.engine='CYCLES'
sc.cycles.samples=16
sc.cycles.use_denoising=True
sc.cycles.max_bounces=4
sc.view_settings.view_transform='Khronos PBR Neutral'
sc.view_settings.exposure=-1.22
sc.render.resolution_x=sc.render.resolution_y=800
sc.render.resolution_percentage=100
sc.world=bpy.data.worlds.new('Grey')
sc.world.color=(.24,.26,.29)
target=Vector((0,0,.392))
def aim(o,p):
    o.rotation_euler=(p-o.location).to_track_quat('-Z','Y').to_euler()
for pos,power,r in [((-.65,-.85,1.55),48,.95),((1,-.4,.85),22,.72),((.15,1,1.28),58,.65),((0,-.8,.31),11,.55)]:
    ops.object.light_add(type='AREA',location=pos)
    light=bpy.context.object
    light.data.energy=power
    light.data.shape='DISK'
    light.data.size=r
    aim(light,target)
ops.object.camera_add()
cam=sc.camera=bpy.context.object
(root/'previews').mkdir(exist_ok=True)
for view,direction in [('closeup',(.49,-1,.58)),('34',(.47,-1,.055)),('front',(0,-1,0)),('left',(1,0,0)),('back',(0,1,0))]:
    if view=='34':mannequin()
    if 'draft' in sys.argv and view!='34':continue
    center=Vector((0,-.064,.392)) if view=='closeup' else target
    cam.data.type='ORTHO'
    cam.data.ortho_scale=.482 if view=='closeup' else (.495 if view=='34' else .43)
    cam.location=center+Vector(direction)*2
    if view=='34':
        cam.data.type='PERSP'
        cam.data.lens=110
        cam.location=center+Vector(direction).normalized()*1.55
        center.z-=.015
    aim(cam,center)
    sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
    ops.render.render(write_still=True)
assert not bad.any() and gap>0 and total<6000

