"""Lumivane GK-50. Run with Blender 5.3 -b -P. Construction in Head-local mm."""
from pathlib import Path
import json, sys
import bpy, bmesh, numpy as np
from math import sin, cos, pi
from mathutils import Vector
from io_scene_fbx import parse_fbx
root=Path(__file__).resolve().parent
item='eyes_lumivane_gk50'
bpy.ops.wm.read_factory_settings(use_empty=True)
groups={}
def surface(key,rows,rect,loop=True,wrap=True,caps=False):
    vs,fs,uv=groups.setdefault('Head_'+key,([],[],[]))
    rows=np.asarray(rows)
    n,m=rows.shape[:2]
    base=len(vs)
    vs.extend(rows.reshape(-1,3))
    x,y,w,h=rect
    ni,nj=n-1+loop,m-1+wrap
    def distances(a,closed):
        if closed:a=np.concatenate([a,a[:1]])
        d=np.linalg.norm(np.diff(a,axis=0),axis=-1).mean(axis=1).cumsum()
        return np.r_[0,d/d[-1]]
    u=x+w*distances(rows,loop)
    v=y+h*distances(rows.transpose(1,0,2),wrap)
    for i in range(ni):
        for j in range(nj):
            corners=[(i,j),(i+1,j),(i+1,j+1),(i,j+1)]
            fs.append([base+a%n*m+b%m for a,b in corners])
            uv.extend([(u[a],v[b]) for a,b in corners])
    if caps:
        for i,k in enumerate([0,n-1]):
            fs.append([base+k*m+j for j in range(m)])
            uv.extend([(x+w+12+18*i+7*cos(j*2*pi/m),y+9+7*sin(j*2*pi/m)) for j in range(m)])
# Clockwise brow, outer cheek and nasal cutout. Heights relative to optical centre.
half=[(0,70),(26,69.6),(54,68.6),(81,67),(105,65),(120,63),(132,59),(142,52),(149,38),(154,25),(157,10),(158,-4),(156,-19),(151,-33),(142,-46),(130,-57),(115,-65),(98,-69),(81,-70),(66,-69),(54,-63),(43,-53),(32,-42),(21,-29),(13,-18),(7,-14),(0,-12)]
outline=np.array(half+[(-x,z) for x,z in half[-2:0:-1]],float)
def bow(x):return -201+9*(x/158)**2+20*(x/158)**6
def skin(x):return -96-np.sqrt(72**2-max(abs(x)-96,0)**2)
def section(profile):
    rows=[]
    for i,(x,z) in enumerate(outline):
        t=outline[(i+1)%len(outline)]-outline[i-1]
        a,b=np.array([t[1],-t[0]])/np.linalg.norm(t)
        row=[]
        for inset,depth in profile:
            X=x+a*inset
            Y=bow(X)+depth if depth<50 else skin(X)-depth+50
            row.append((X,Y,z+10+b*inset))
        rows.append(row)
    return rows
surface('Frame',section([(0,6),(.6,3),(2,1),(5,0),(12,0),(15,1),(16,3),(16,7),(14,9),(14,55),(11,54),(3,54),(1,56),(1,13)]),(6,6,1012,195))
surface('Seal',section([(2,57),(13,57),(14,54),(13,52.5),(11,52.1),(4,52.1),(2,52.5)]),(6,211,1012,82))
# Single shield seated inside the moulded lip. Sample vertical chords of its perimeter.
rim=np.array(section([(13,6)]))[:,0,:][:len(half)]
idx=rim[:,0].argmax()
xs=np.unique(np.round(rim[:,0],3))
xs=xs[np.r_[True,np.diff(xs)>.65]]
xs[-1]-=.18
lens=[]
for x in np.r_[-xs[:0:-1],xs]:
    lo,hi=[np.interp(abs(x),p[:,0],p[:,2]) for p in (rim[:idx-1:-1],rim[:idx+1])]
    lens.append([(x,bow(x)+6,z) for z in np.linspace(lo,hi,5)])
surface('Lens',lens,(6,305,660,239),False,False)
# Elastic with rolled selvedges, tangent to the head across the back corners.
def rounded(w,h,r):
    return [(a*(w/2-r)+r*cos(i*pi/2+t),b*(h/2-r)+r*sin(i*pi/2+t))
            for i,(a,b) in enumerate([(1,1),(-1,1),(-1,-1),(1,-1)]) for t in (0,pi/4,pi/2)]
path=[(156,-160,.91,-.415),(166,-136,.93,-.37),(171,-115,.978,-.205),(172,-96,1,0),(172,0,1,0)]
for t in np.linspace(0,pi/2,17):path.append((96+76*cos(t),96+76*sin(t),cos(t),sin(t)))
path+= [(-x,y,-a,b) for x,y,a,b in path[::-1]]
def sweep(path,profile):
    return [[(x+a*d,y+b*d,10+z) for d,z in profile] for x,y,a,b in path]
surface('Strap',sweep(path,rounded(4,30,1.55)),(6,560,1012,148),False,True)
# Two mirrored slide assemblies, raised centre bars and folded webbing.
count=0
for s in (1,-1):
    def bar(key,start,end,d,z,w,h,r):
        global count
        track=[(s*(160+.395*t+.919*d),-151+.919*t-.395*d,s*.919,-.395) for t in (start,end)]
        rows=np.array(sweep(track,rounded(w,h,r)))
        rows[:,:,2]+=z
        surface(key,rows,(6+168*(count%6),720+100*(count//6),119,88),False,True,True)
        count+=1
    for z in (-18,18):bar('Slider',-3,33,1,z,8,4,1.7)
    for t in (0,30):bar('Slider',t-3,t+3,1,0,8,37,2)
    bar('Bar',12,17,2,0,6,36,1.6)
    bar('Fold',16,27,4,0,4,30,1.5)
    bar('Slider',-10,-3,1,0,10,32,2)
    bar('Bar',-8,-5,6,0,2,23,.8)
# Atlas in pixel coordinates. Rib knit with alternating picks and compact edge cords.
rng=np.random.default_rng(50)
rgb=np.zeros((1024,1024,3))
rough=np.zeros((1024,1024))
metal=rough.copy()
height=rough.copy()
def fill(x,y,w,h,col,r,grain,weave=False):
    sl=np.s_[y:y+h,x:x+w]
    Y,X=np.mgrid[:h,:w]
    noise=rng.normal(size=(h,w))
    relief=noise*grain
    if weave:
        edge=np.minimum(abs(Y-30),abs(Y-87))
        rib=np.cos(X*2*pi/4+.48*np.sin(Y*1.35))
        relief+=.19*rib+.14*np.sin(Y*1.7)*np.sin(X*pi/4)+.2*np.exp(-edge**2/6)
    rgb[sl]=np.array(list(bytes.fromhex(col)))*(1+relief[...,None]*.32)
    rough[sl]=r+noise*grain*.25-relief*.08
    height[sl]=relief
    if col=='514944':metal[sl]=.83
fill(0,0,1024,206,'3e3632',.52,.055)
fill(0,206,1024,93,'292526',.78,.13)
fill(0,299,1024,253,'b8c4cc',.118,0)
fill(0,552,1024,162,'6b6a48',.74,.07,True)
for i in range(count):
    k=i%8
    fill(i%6*168,714+i//6*100,168,100,['453832','514944','6b6a48'][2 if k==5 else int(k in (4,7))],.44 if k!=5 else .73,.046,k==5)
dy,dx=np.gradient(height)
norm=np.stack([-dx,-dy,np.ones_like(dx)],2)
norm=norm/np.linalg.norm(norm,axis=2,keepdims=True)*.5+.5
maps={}
textures={}
(root/'textures_pbr').mkdir(exist_ok=True)
for label,p in [('BaseColor',rgb/255),('Metalness',metal),('Roughness',rough),('Normal',norm)]:
    path='textures_pbr/'+item+'_'+label+'.png'
    maps[label]=path
    im=bpy.data.images.new(label,1024,1024,alpha=False)
    im.colorspace_settings.name='Non-Color'
    rgba=np.ones((1024,1024,4),np.float32)
    rgba[:,:,:3]=p if p.ndim==3 else p[:,:,None]
    im.pixels.foreach_set(rgba.ravel())
    im.filepath_raw=str(root/path)
    im.file_format='PNG'
    im.save()
    tex=textures[label]=bpy.data.images.load(str(root/path))
    if label!='BaseColor':tex.colorspace_settings.name='Non-Color'
obs=[]
for name,(vs,fs,uv) in groups.items():
    mesh=bpy.data.meshes.new(name)
    mesh.from_pydata(np.array(vs)*.001+[0,0,.392],[],fs)
    mesh.uv_layers.new().data.foreach_set('uv',(np.array(uv,dtype=np.float32)/1024).ravel())
    bm=bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    for f in bm.faces:f.smooth=True
    for e in bm.edges:
        if e.calc_face_angle(0)>1.03:e.smooth=False
    bmesh.ops.triangulate(bm,faces=list(bm.faces))
    bm.to_mesh(mesh)
    bm.free()
    ob=bpy.data.objects.new(name,mesh)
    bpy.context.collection.objects.link(ob)
    obs.append(ob)
    ob.select_set(True)
    mat=bpy.data.materials.new(name)
    mat.use_nodes=True
    mesh.materials.append(mat)
    nodes=mat.node_tree.nodes
    link=mat.node_tree.links.new
    shader=nodes.get('Principled BSDF')
    for label,socket in zip(textures,['Base Color','Metallic','Roughness','Normal']):
        node=nodes.new('ShaderNodeTexImage')
        node.image=textures[label]
        if label=='Normal':
            normal=nodes.new('ShaderNodeNormalMap')
            link(node.outputs[0],normal.inputs['Color'])
            node=normal
        link(node.outputs[0],shader.inputs[socket])
    if name.endswith('Lens'):
        shader.inputs['Alpha'].default_value=.088
        shader.inputs['Specular IOR Level'].default_value=.75
bpy.context.view_layer.objects.active=obs[0]
file=str(root/(item+'.fbx'))
bpy.ops.export_scene.fbx(filepath=file,axis_forward='-Z',axis_up='Y',use_space_transform=True,
    bake_space_transform=True,apply_unit_scale=False,global_scale=.0357142857,
    use_triangles=True,bake_anim=False,object_types={'MESH'},use_selection=True,path_mode='STRIP')
def children(o,key):return [e for e in o.elems if e.id==key]
data=parse_fbx.parse(file)[0]
objects=children(data,b'Objects')[0]
models={o.props[0]:o for o in children(objects,b'Model')}
geo={o.props[0]:o for o in children(objects,b'Geometry')}
rig=dict(item=item,units='m',studM=.28,axes='roblox: +X character right, +Y up, +Z back (front -Z)',bodyCentres={'Head':[0,.392,0]},meshes={})
points=[]
charts=[]
gaps={}
for conn in children(children(data,b'Connections')[0],b'C'):
    if conn.props[1] not in geo:continue
    g=geo[conn.props[1]]
    model=models[conn.props[2]]
    name=model.props[1].split(b'\0')[0].decode()
    for prop in children(children(model,b'Properties70')[0],b'P'):
        if prop.props[0].startswith(b'Lcl '):assert np.allclose(prop.props[4:],1 if prop.props[0]==b'Lcl Scaling' else 0)
    def values(node,key):return np.array(children(node,key)[0].props[0])
    v=values(g,b'Vertices').reshape(-1,3)*.28
    assert np.allclose(v,[(x,z,-y) for x,y,z in (p.co for p in bpy.data.objects[name].data.vertices)],atol=1e-6)
    v-=[0,.392,0]
    points.extend(v)
    ix=values(g,b'PolygonVertexIndex').reshape(-1,3)
    assert (ix[:,2]<0).all()
    ix[:,2]=~ix[:,2]
    layer,=children(g,b'LayerElementUV')
    charts.extend(values(layer,b'UV').reshape(-1,2)[values(layer,b'UVIndex')].reshape(-1,3,2))
    t=v[ix]*1000
    q=t.mean(axis=1)
    n=q-np.clip(q,-96,96)
    n/=np.linalg.norm(n,axis=1,keepdims=True)
    gap=(t*n[:,None,:]).sum(2).min(1)-96*abs(n).sum(1)-72
    assert gap.min()>0 and np.abs(t[:,:,1]).max()<96
    # In this height range the body is a rounded square extruded vertically.
    # Closest pair is a projected vertex to square or a square corner to edge.
    a=t[:,:,[0,2]]
    e=np.roll(a,1,1)-a
    dist=np.linalg.norm(a-np.clip(a,-96,96),axis=2).min()
    for corner in [(-96,-96),(-96,96),(96,-96),(96,96)]:
        r=corner-a
        u=np.clip((e*r).sum(2)/np.maximum((e*e).sum(2),1e-20),0,1)
        dist=min(dist,np.linalg.norm(r-u[:,:,None]*e,axis=2).min())
    gaps[name]=dist-72
    print(name,len(t),gaps[name],flush=True)
    rig['meshes'][name]=dict(part='Head',min=v.min(0).tolist(),max=v.max(0).tolist(),tris=len(t))
assert min(gaps.values())>0 and len(charts)<6000 and len(gaps)==len(groups)
# Strict separating axis test between all candidate pairs, including different meshes.
charts=np.asarray(charts)
assert charts.min()>0 and charts.max()<1
edges=np.roll(charts,1,1)-charts
axes=edges[:,:,[1,0]]*[1,-1]
lo,hi=charts.min(1),charts.max(1)
for i,a in enumerate(charts):
    ids=np.where(((hi>lo[i])&(lo<hi[i])).all(1))[0]
    ids=ids[ids>i]
    if not len(ids):continue
    ax=np.concatenate([np.broadcast_to(axes[i],axes[ids].shape),axes[ids]],axis=1).transpose(0,2,1)
    p=a@ax
    q=charts[ids]@ax
    assert ((p.max(1)<=q.min(1)+1e-12)|(q.max(1)<=p.min(1)+1e-12)).any(1).all(),i
for label,obj in [('rig',rig),('pbr',{k:maps for k in gaps})]:
    (root/(label+'.json')).write_text(json.dumps(obj,indent=2)+'\n')
w,h,d=np.ptp(points,axis=0)/.28
report=f"""# GK-50 export checks

FBX readback in Head space, 280 mm/stud. Overall width {w:.4f}, height {h:.4f}, depth {d:.4f} studs.
The rim spans 316 mm. Shield centre sits 27 mm off the face.

| Mesh | Triangles | Minimum clearance (mm) |
|---|---:|---:|
"""
for k,gap in gaps.items():report+=f"| {k} | {rig['meshes'][k]['tris']} | {gap:.4f} |\n"
report+=f"""
Total {len(charts)} triangles. Minimum clearance {min(gaps.values()):.4f} mm.
Each triangle clears a supporting plane of the 336 mm rounded cube (72 mm radius).
All triangles lie within the vertical straight section. Minimum distances use projected
triangle edges and vertices against the 192 mm inner square, less the rounding radius.
Zero head intersections. All vertices above the torso. Neutral pose only.

Identity transforms, one UV set per mesh. Zero positive-area UV overlaps across the shared atlas
by triangle separating-axis tests. Four 1024 x 1024 PNGs.
"""
(root/'CHECKS.md').write_text(report)
sc=bpy.context.scene
sc.render.engine='CYCLES'
sc.cycles.samples=16
sc.cycles.use_denoising=True
sc.cycles.max_bounces=4
sc.view_settings.exposure=-.72
sc.render.resolution_percentage=100
sc.render.resolution_x=sc.render.resolution_y=800
sc.world=bpy.data.worlds.new('Studio')
sc.world.color=(.24,.26,.29)
def pose(o,v,target=(0,0,.392)):
    o.location=Vector(target)+Vector(v)
    o.rotation_euler=(-Vector(v)).to_track_quat('-Z','Y').to_euler()
for v,p,r in [((-.65,-.85,1.16),48,.95),((1,-.4,.46),22,.72),((.15,1,.89),58,.65),((0,-.8,-.08),11,.55)]:
    bpy.ops.object.light_add(type='AREA')
    o=bpy.context.object
    pose(o,v)
    o.data.energy=p
    o.data.shape='DISK'
    o.data.size=r
bpy.ops.object.camera_add()
cam=sc.camera=bpy.context.object
cam.data.type='ORTHO'
def proxy(pos,dims,color,r=0):
    if r:
        bpy.ops.mesh.primitive_cube_add(size=1,location=pos)
    else:bpy.ops.mesh.primitive_uv_sphere_add(radius=.5,location=pos)
    o=bpy.context.object
    o.dimensions=dims
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    if r:
        bevel=o.modifiers.new('Edges','BEVEL')
        bevel.width=r
        bevel.segments=24
        o.modifiers.new('Normals','WEIGHTED_NORMAL')
    m=bpy.data.materials.new('Proxy')
    m.use_nodes=True
    m.node_tree.nodes.get('Principled BSDF').inputs['Base Color'].default_value=(*color,1)
    o.data.materials.append(m)
def stand():
    proxy((0,0,.392),(.336,)*3,(.86,.57,.41),.072)
    proxy((0,0,0),(.56,.28,.448),(.075,.095,.068),.026)
    ink=(.046,.026,.023)
    for s in (-1,1):
        proxy((s*.062,-.1682,.399),(.069,.002,.025),(.88,.9,.92))
        proxy((s*.062,-.169,.399),(.023,.002,.024),ink)
        proxy((s*.062,-.1686,.423),(.071,.002,.006),ink,.00095)
        bpy.context.object.rotation_euler.y=s*.055
    proxy((0,-.1682,.295),(.065,.002,.005),ink)
(root/'previews').mkdir(exist_ok=True)
for view,vec in [('closeup',(.68,-1,.49)),('34',(.52,-1,.084)),('front',(0,-1,0)),('left',(1,0,0)),('back',(0,1,0))]:
    if view=='34':stand()
    cam.data.ortho_scale=.469 if view=='closeup' else (.467 if view=='34' else .439)
    pose(cam,vec,(0,-.021,.395) if view=='closeup' else ((-.009,0,.394) if view=="34" else (0,0,.392)))
    sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
    bpy.ops.render.render(write_still=True)

