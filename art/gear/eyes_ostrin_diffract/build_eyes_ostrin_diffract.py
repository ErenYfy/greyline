"""Run with Blender -b -t 6 -P build_eyes_ostrin_diffract.py. Design coordinates in mm."""
import bpy, bmesh, json, math, sys
from pathlib import Path
import numpy as np
from mathutils import Vector
from math import sin, cos, pi

root=Path(__file__).resolve().parent
key=root.name
for sub in ['textures_pbr','previews']:
    (root/sub).mkdir(exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
sc=bpy.context.scene
groups={}
def group(name):
    global verts,faces,uvs
    verts,faces,uvs=groups.setdefault('Head_'+name,([],[],[]))
def point(x,y,z):
    verts.append((x*.001,y*.001,.394+z*.00107))
    return len(verts)-1
def face(ids,coords):
    for j in range(1,len(ids)-1):
        faces.append([ids[k] for k in (0,j,j+1)])
        uvs.extend([coords[k] for k in (0,j,j+1)])
def sheet(rows,u,v):
    for j in range(len(rows)-1):
        for i in range(len(u)-1):
            pairs=[(j,i),(j,i+1),(j+1,i+1),(j+1,i)]
            face([rows[a][b%len(rows[a])] for a,b in pairs],[(u[b],v[a]) for a,b in pairs])
def distances(path):
    return np.cumsum([0]+[math.dist(a,b) for a,b in zip(path,path[1:]+path[:1])])
# Developed front, blending the shallow optical curve into a tight side return.
def wrap(s,z,d):
    d*=.71
    a=.17
    if s<100:
        t=a*s/100
        x=100*sin(t)/a
        y=-200+100*(1-cos(t))/a
    else:
        t=a+(s-100)/104
        x=100*sin(a)/a+104*(sin(t)-sin(a))
        y=-200+100*(1-cos(a))/a+104*(cos(a)-cos(t))
    return point(sign*(x-d*sin(t)),y+d*cos(t)+.037*(30-z),z)
inner=[(18,18),(20,22),(25,25),(36,26.5),(57,28),(83,28.5),(109,28),(128,27),(139,25),(145,21),(148,15),(148,4),(147,-10),(145,-21),(141,-27),(134,-30),(121,-32),(100,-33),(75,-33.5),(52,-33),(44,-31),(39,-27),(34,-19),(27,-6),(21,7),(18,14)]
outer=[(6,23),(8,28),(15,31),(32,34),(56,36),(83,36.5),(111,36),(145,34),(174,32),(194,32),(202,30),(206,16),(209,-3),(207,-16),(200,-28),(185,-33),(150,-36),(106,-38),(75,-38.5),(48,-38),(36,-36),(29,-32),(23,-23),(16,-10),(10,2),(6,7)]
inner=[(18+(x-18)*.94,z) for x,z in inner]
# Cross section around the aperture. Radiused front and rear lips.
for n,sign in enumerate([-1,1]):
    group('Frame')
    rows=[]
    for f,d in [(0,2),(.04,.65),(.16,0),(.38,0),(.62,0),(.84,0),(.96,.65),(1,2),(1,10),(.96,11.35),(.84,12),(.62,12),(.38,12),(.16,12),(.04,11.35),(0,10)]:
        rows.append([wrap(x,z,d) for x,z in np.array(inner)*(1-f)+np.array(outer)*f])
    u=distances(outer)
    sheet(rows+[rows[0]],10+1000*u/u[-1],np.array([0,4,10,25,42,57,63,67,86,90,96,108,120,132,138,142,161])+10+n*176)
    group('Lens')
    # Single optical surface, tessellated radially to follow the wrap.
    def lenspt(x,z):
        return wrap(x,z,5)
    center=np.array([82,-2])
    outline=center+(np.array(inner)-center)*1.018
    hub=lenspt(*center)
    prev=None
    def uv(p):
        return (10+n*342+(p[0]-12)*2.35,838+(p[1]+38)*2.35)
    for k in range(1,8):
        ps=center+(outline-center)*k/7
        ring=[lenspt(*p) for p in ps]
        for i in range(len(ps)):
            ids=[ring[i-1],ring[i]]
            tex=[uv(ps[i-1]),uv(ps[i])]
            if prev is None: face(ids+[hub],tex+[uv(center)])
            else: face(ids+[prev[i],prev[i-1]],tex+[uv(last[i]),uv(last[i-1])])
        prev,last=ring,ps

# Rounded rectangular lofts. Exterior wall uses the first interval of the UV strip.
def loft(sections,make,us,vs,capx,capy):
    rows=[]
    for section in sections:
        row=[]
        for p,q in profile:
            row.append(make(section,p,q))
        rows.append(row)
    start=len(uvs)
    sheet(rows,vs,us)
    uvs[start:]=[(b,a) for a,b in uvs[start:]]
    for i,j in enumerate([0,-1]):
        face(rows[j],[(capx+i*72+60*p,capy+60*q) for p,q in profile])
profile=[(1,.1),(1,.9),(.96,.97),(.84,1),(.16,1),(.04,.97),(0,.9),(0,.1),(.04,.03),(.16,0),(.84,0),(.96,.03)]
group('Frame')
bridge=[(-14,30,1),(-10,30,5),(-6,30,5),(0,30,6),(6,30,8),(10,30,6),(14,30,1)]
loft(bridge,lambda a,p,q:point(a[0],-200.2+10*(1-p)+.035*(1-q)*25,a[2]+q*(a[1]-a[2])),np.linspace(706,854,7),830+np.array([0,55,60,65,86,91,96,143,148,153,174,179,184]),868,845)
# y at midline, top, lower edge, outer x, thickness, hinge rake
arms=[(-133,23,1,175,5,7),(-126,25,0,178,6,9),(-125,30,-6,179,9,10),(-121,30,-7,180,10,9),(-103,29,-7,182,10,4),(-80,28,-6,181,10,0),(-57,27,-4,180,10,0),(-25,26,-2,179,9,0),(20,24,1,178,8,0),(61,24,4,178,8,0),(95,23,4,178,8,0),(119,21,3,178,8,0),(135,18,1,177,7,0),(142,15,2,176,6,0),(146,12,6,175,4,0),(147,10,8,174,2,0)]
def armpt(a,p,q):
    y,t,b,x,w,r=a
    return point(sign*(x+1.5-w*(1-p)),y+r*(.5-q),b+(t-b)*q)
for n,sign in enumerate([-1,1]):
    group('Temple')
    loft(arms,armpt,12+(np.array(arms)[:,0]+133)*3,365+226*n+np.array([0,74,79,84,105,110,115,187,192,197,212,217,222])*.95,870,390+n*226)

objects=[]
for name,(verts,faces,uvs) in groups.items():
    me=bpy.data.meshes.new(name)
    me.from_pydata(verts,[],faces)
    layer=me.uv_layers.new()
    layer.data.foreach_set('uv',(np.array(uvs,dtype='f')/1024).ravel())
    bm=bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    for f in bm.faces:f.smooth=True
    for e in bm.edges:e.smooth=e.calc_face_angle(0)<1.02
    bm.to_mesh(me)
    bm.free()
    ob=bpy.data.objects.new(name,me)
    sc.collection.objects.link(ob)
    objects.append(ob)
    mat=bpy.data.materials.new(name[5:])
    me.materials.append(mat)
    if name=='Head_Lens':mat.diffuse_color=(.8,.9,1,.09)
    else:mat.diffuse_color=(.051,.04,.037,1)
    ob.select_set(True)
bpy.ops.export_scene.fbx(filepath=str(root/(key+'.fbx')),use_selection=True,axis_forward='-Z',axis_up='Y',bake_space_transform=True,add_leaf_bones=False,bake_anim=False)
# Read back the FBX, including UVs. Test separating axes in texture space.
bpy.ops.object.delete()
bpy.ops.import_scene.fbx(filepath=str(root/(key+'.fbx')),bake_space_transform=True)
objects=list(sc.objects)
rig=dict(item=key,units='m',studM=.28,axes='roblox: +X character right, +Y up, +Z back (front -Z)',bodyCentres={'Head':[0,.392,0]},meshes={})
atlas=[]
bounds=[]
clear={}
actual={}
for ob in objects:
    me=ob.data
    print(ob.name,ob.matrix_world,flush=True)
    assert len(me.uv_layers)==1 and np.allclose(ob.matrix_world,np.eye(4),atol=1e-6)
    xyz=np.array([(v.co.x,v.co.z-.392,-v.co.y) for v in me.vertices])
    bounds.extend(xyz)
    rig['meshes'][ob.name]=dict(part='Head',min=xyz.min(0).tolist(),max=xyz.max(0).tolist(),tris=len(me.polygons))
    tri=xyz[np.array([p.vertices[:] for p in me.polygons])]*1000
    c=tri.mean(1)
    normal=c-c.clip(-96,96)
    normal/=np.linalg.norm(normal,axis=1)[:,None]
    gap=(tri*normal[:,None]).sum(2).min(1)-96*abs(normal).sum(1)-72
    clear[ob.name]=gap.min()
    # Minimise squared edge distance to inner box by convex bisection.
    assert abs(tri[:,:,1]).max()<96
    delta=np.roll(tri,-1,axis=1)-tri
    low,high=np.zeros_like(tri[:,:,:1]),np.ones_like(tri[:,:,:1])
    for _ in range(40):
        mid=(low+high)*.5
        pos=tri+delta*mid
        residual=pos-pos.clip(-96,96)
        rising=(delta*residual).sum(2,keepdims=True)>0
        high=np.where(rising,mid,high)
        low=np.where(rising,low,mid)
    actual[ob.name]=np.linalg.norm(residual,axis=2).min()-72
    atlas.extend(np.array([l.uv[:] for l in me.uv_layers.active.data]).reshape(-1,3,2)*1024)
print(clear,flush=True)
assert min(clear.values())>0 and len(atlas)<6000
A=np.array(atlas)
lo,hi=A.min(1),A.max(1)
assert A.min()>0 and A.max()<1024
axes=np.diff(A[:,[0,1,2,0]],axis=1)[:,:,::-1]*[1,-1]
for i,t in enumerate(A):
    js=np.where(((lo<hi[i])&(hi>lo[i])).all(1)&(np.arange(len(A))>i))[0]
    if not len(js):continue
    ax=np.concatenate([np.broadcast_to(axes[i],axes[js].shape),axes[js]],axis=1).transpose(0,2,1)
    p,q=t@ax,A[js]@ax
    bad=((p.max(1)>q.min(1)+1e-5)&(q.max(1)>p.min(1)+1e-5)).all(1)
    assert not bad.any(),(i,t,js[bad],A[js[bad]][:2])
w,h,d=np.ptp(bounds,axis=0)/.28
(root/'rig.json').write_text(json.dumps(rig,indent=2))
(root/'CHECKS.md').write_text(f"""# Ostrin Diffract | FBX readback

Width {w:.4f}, height {h:.4f}, depth {d:.4f} studs at 280 mm/stud.

| Mesh | Triangles | Minimum guaranteed clearance (mm) |
|---|---:|---:|
"""+''.join(f"| {k} | {v['tris']} | {clear[k]:.3f} |\n" for k,v in rig['meshes'].items())+f"""
Total {len(A)} triangles. Zero head intersections. Each triangle lies outside a supporting plane of the 336 mm rounded cube (72 mm radius), using the direction from the inner cube to its centroid. Measured minimum {min(actual.values()):.3f} mm by edge minimisation against the inner box less the corner radius. All vertices are in the straight vertical section, so the closest projected point lies on a triangle edge. Lens clearance {actual['Head_Lens']:.3f} mm. Neutral pose only.

Identity transforms, one UV layer per mesh. Zero positive-area UV overlaps across the shared atlas by triangle separating-axis test.
""")
# Raw PNG encoding keeps data maps free from display colour transforms.
import struct,zlib
def png(path,arr):
    def chunk(tag,data):
        return struct.pack('>I',len(data))+tag+data+struct.pack('>I',zlib.crc32(tag+data))
    buf=b''.join(b'\0'+row.tobytes() for row in arr[::-1].clip(0,255).round().astype('uint8'))
    path.write_bytes(b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',1024,1024,8,2,0,0,0))+chunk(b'IDAT',zlib.compress(buf))+chunk(b'IEND',b''))
y,x=np.indices((1024,1024))+.5
glass=(y>818)&(x<692)
rng=np.random.default_rng(108)
grain=rng.normal(size=x.shape)
# Ostrin split lozenge, satin pewter transfer
logo=np.zeros_like(x)
for mid in (400,626):
    a,b=(x-119)/39,(y-mid)/16
    dist=abs(a-.26*b)+abs(b)
    logo=np.maximum(logo,np.clip(np.minimum(1-dist,dist-.57)*15+.5,0,1)*np.clip(abs(a+.12*b)*30-1,0,1))
color=np.where(glass[:,:,None],[231,241,245],[64,56,54]+grain[:,:,None]*1.65)
color+=logo[:,:,None]*[83,87,91]
rough=np.where(glass,18,137+grain*5-51*logo)
dy,dx=np.gradient(grain*3+logo*17)
normal=np.stack([128-dx,128-dy,255+0*x],2)
normal[glass]=[128,128,255]
maps={}
for name,data in dict(BaseColor=color,Normal=normal,Roughness=rough,Metalness=logo*154).items():
    maps[name]=f'textures_pbr/{key}_{name}.png'
    png(root/maps[name],data if data.ndim==3 else np.repeat(data[:,:,None],3,2))
(root/'pbr.json').write_text(json.dumps(dict.fromkeys(groups,maps),indent=2))
for ob in objects:
    mat=ob.data.materials[0]
    mat.use_nodes=True
    nodes=mat.node_tree.nodes
    link=mat.node_tree.links.new
    bs=nodes.get('Principled BSDF')
    for ch,socket in zip(maps,['Base Color','Normal','Roughness','Metallic']):
        tex=nodes.new('ShaderNodeTexImage')
        tex.image=bpy.data.images.load(str(root/maps[ch]),check_existing=True)
        if ch!='BaseColor':tex.image.colorspace_settings.name='Non-Color'
        out=tex.outputs[0]
        if ch=='Normal':
            nm=nodes.new('ShaderNodeNormalMap')
            link(out,nm.inputs['Color'])
            out=nm.outputs[0]
        link(out,bs.inputs[socket])
    if ob.name=='Head_Lens':
        mix=nodes.new('ShaderNodeMixShader')
        tr=nodes.new('ShaderNodeBsdfTransparent')
        mix.inputs[0].default_value=.032
        link(tr.outputs[0],mix.inputs[1])
        link(bs.outputs[0],mix.inputs[2])
        link(mix.outputs[0],nodes.get('Material Output').inputs[0])
def mannequin():
    def block(pos,dims,r,color):
        bpy.ops.mesh.primitive_cube_add(size=1,location=pos)
        o=bpy.context.object
        o.dimensions=dims
        bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
        m=o.modifiers.new('Round','BEVEL')
        m.width=r
        m.segments=16
        o.modifiers.new('Normals','WEIGHTED_NORMAL')
        mat=bpy.data.materials.new('Stand-in')
        mat.use_nodes=True
        mat.node_tree.nodes.get('Principled BSDF').inputs['Base Color'].default_value=(*color,1)
        o.data.materials.append(mat)
    block((0,0,.392),(.336,)*3,.072,(.86,.57,.41))
    block((0,0,0),(.56,.28,.448),.026,(.075,.095,.068))
    ink=bpy.data.materials.new('Face')
    ink.use_nodes=True
    ink.node_tree.nodes.get('Principled BSDF').inputs['Base Color'].default_value=(.065,.038,.033,1)
    def mark(x,z,w,h,ang=0):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=24,ring_count=12,location=(x,-.1682,.392+z))
        ob=bpy.context.object
        ob.scale=(w,.001,h)
        ob.rotation_euler.y=ang
        ob.data.materials.append(ink)
    for s in (-1,1):
        mark(s*.061,-.001,.012,.014)
        block((s*.061,-.1686,.412),(.066,.002,.006),.0009,(.036,.019,.016))
        bpy.context.object.rotation_euler.y=s*.065
    mark(0,-.099,.037,.0035)
def previews(root,obs,center,scale,detail,size=800):
    sc=bpy.context.scene
    sc.view_settings.exposure=-.80
    sc.render.engine='CYCLES'
    sc.cycles.samples=12
    sc.cycles.use_denoising=True
    sc.cycles.max_bounces=3
    sc.render.resolution_x=sc.render.resolution_y=size
    sc.render.resolution_percentage=100
    sc.world=bpy.data.worlds.new('Studio')
    sc.world.color=(.24,.26,.29)
    def aim(o,target):o.rotation_euler=(Vector(target)-o.location).to_track_quat('-Z','Y').to_euler()
    for pos,power,r in [((-.65,-.85,1.55),48,.95),((1,-.4,.85),22,.72),((.15,1,1.28),58,.65),((0,-.8,.31),11,.55)]:
        bpy.ops.object.light_add(type='AREA',location=pos)
        l=bpy.context.object
        l.data.energy=power
        l.data.color=(1,.865,.80)
        l.data.shape='DISK'
        l.data.size=r
        aim(l,center)
    bpy.ops.object.camera_add()
    cam=sc.camera=bpy.context.object
    cam.data.type='ORTHO'
    (root/'previews').mkdir(exist_ok=True)
    for view,vec in [('closeup',detail[2]),('34',(.43,-1,.082)),('front',(0,-1,0)),('back',(0,1,0)),('left',(1,0,0))]:
        if view=='34':mannequin()
        target,cam.data.ortho_scale=detail[:2] if view=='closeup' else (center,scale)
        if view=='34':target=(-.011,0,.380)
        cam.location=Vector(target)+Vector(vec)*2
        aim(cam,target)
        sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
        bpy.ops.render.render(write_still=True)

previews(root,objects,(0,0,.372),.469,((0,-.008,.39),.536,(.62,-1,.51)))

