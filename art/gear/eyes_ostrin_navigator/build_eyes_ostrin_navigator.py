"""Blender 5.3. Design coordinates in studs, Z up, face towards -Y."""
import bpy, bmesh, json, sys
import numpy as np
from pathlib import Path
from math import sin,cos,pi
from mathutils import Vector as V
from io_scene_fbx import parse_fbx

root=Path(__file__).resolve().parent
item=root.name
for d in ['textures_pbr','previews']:
    (root/d).mkdir(exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
sc=bpy.context.scene
groups={k:([],[],[]) for k in ['Frame','Pads','Tips','Lens']}
rows=470
caps=0
# Disjoint strip charts for the walls, planar islands for end faces.
def loft(group,rings,closed=False):
    global rows,caps
    verts,faces,charts=groups[group]
    start=len(verts)
    n,m=len(rings),len(rings[0])
    for ring in rings:
        verts.extend([V(p)*.28+V((0,0,.392)) for p in ring])
    steps=n if closed else n-1
    length=np.cumsum([0]+[sum((V(a)-V(b)).length for a,b in zip(rings[i],rings[(i+1)%n]))/m for i in range(steps)])
    h=48 if closed else 16
    y=rows+5
    rows+=h+10
    for i in range(steps):
        for j in range(m):
            ij=[(i,j),(i+1,j),(i+1,j+1),(i,j+1)]
            faces.append([start+a%n*m+b%m for a,b in ij])
            charts.append([(6+1012*length[a]/length[-1],y+h*b/m) for a,b in ij])
    if closed:return
    for i in [0,n-1]:
        ids=list(range(start+i*m,start+(i+1)*m))
        points=np.array([verts[k] for k in ids])
        if group=='Lens':
            uv=points[:,[0,2]]
            y=caps//2*235
            x=caps%2*300
            caps+=1
            size=256
        else:
            c=small[0]
            small[0]+=1
            x,y,size=608+c%8*51,c//8*51,40
            p=points-points.mean(0)
            uv=p@np.linalg.svd(p,full_matrices=False)[2][:2].T
        uv=uv-uv.min(0)
        uv=uv*(size/uv.max())+[x+6,y+6]
        assert uv[:,1].max()<470
        faces.append(ids)
        charts.append(uv.tolist())

small=[0]
def tube(path,r,w=None,axis=(0,0,1),closed=False,group='Frame',m=8,scale=None):
    points=list(map(V,path))
    rings=[]
    for i,p in enumerate(points):
        a=points[i-1] if i or closed else p
        b=points[(i+1)%len(points)] if closed or i<len(points)-1 else p
        t=((p-a).normalized()+(b-p).normalized()).normalized()
        u=t.cross(V(axis)).normalized()
        v=u.cross(t)
        f=scale[i] if scale else 1
        rings.append([p+f*(u*r*cos(q)+v*(w or r)*sin(q)) for q in [(j+.5)*2*pi/m for j in range(m)]])
    loft(group,rings,closed)

# Cubic outline from the upper nasal radius around the temporal edge.
outline=[]
p=V((.141,.163))
for a,b,c,n in [
 ((.22,.169),(.342,.167),(.383,.151),6),
 ((.43,.137),(.441,.114),(.441,.047),6),
 ((.441,-.041),(.406,-.114),(.343,-.131),8),
 ((.294,-.142),(.17,-.141),(.128,-.117),6),
 ((.089,-.096),(.052,.031),(.058,.093),8),
 ((.061,.137),(.094,.159),(.141,.163),6)]:
    for t in np.arange(n)/n:
        outline.append(p*(1-t)**3+V(a)*3*t*(1-t)**2+V(b)*3*t*t*(1-t)+V(c)*t**3)
    p=V(c)
def depth(x):return -.681+.086*(x-.058)
for s in [-1,1]:
    def rim(d):return [(s*(.058+.925*(x-.058)),depth(x)+d,z+.025) for x,z in outline]
    tube(rim(0),.0086,.009,axis=(-s*.086,1,0),closed=True)
    # Thin clear blanks captured by the eyewire.
    # Ring order here is independent of outward normals.
    # Lens walls occupy their own strip.
    # Temples flare past the corners before running parallel to the skull.
    tube([(s*x,y,z) for x,y,z in [(.407,-.648,.093),(.435,-.646,.093),(.459,-.636,.093),(.482,-.613,.096),(.542,-.539,.099),(.593,-.46,.102),(.612,-.411,.104),(.617,-.37,.105),(.617,.144,.107)]],
         .0068,.0125,scale=[1.35,1.35,1.32,1.1,1,1,1,1,.82])
    tube([(s*.457,-.636,z) for z in [.078,.08,.105,.107]],.011,m=12,axis=(1,0,0),scale=[.82,1,1,.82])
    tube([(s*.457,-.636,z) for z in [.106,.1085]],.005,m=10,axis=(1,0,0))
    tube([(s*.618,y,z+.029+.05*(y-.124)) for y,z in [(.124,.078),(.13,.078),(.18,.076),(.28,.071),(.352,.066),(.377,.064),(.389,.063),(.395,.063)]],.009,.017,group='Tips',scale=[.68,.78,.85,1,1.08,1,.7,.25])
    tube([(s*x,y,z) for x,y,z in [(.065,-.678,.038),(.051,-.668,.035),(.046,-.655,.028),(.054,-.64,.018),(.064,-.633,.011)]],.0048)
    pad=[]
    for z,f in [(-1,.22),(-.91,.65),(-.7,.93),(-.39,1),(.39,1),(.7,.93),(.91,.65),(1,.22)]:
        pad.append([(s*(.062-.016*z+.016*f*cos(t)), -.632+.022*f*sin(t),.012+.043*z) for t in np.arange(12)*pi/6])
    loft('Pads',pad)
    loft('Lens',[rim(-.003),rim(.003)])
tube([(-.171,-.672,.195),(-.14,-.678,.195),(.14,-.678,.195),(.171,-.672,.195)],.0064)
tube([(x,-.682,.139-.011*(x/.065)**2) for x in np.linspace(-.065,.065,13)],.0078)
print('atlas',rows,small)
assert rows<=1024
rng=np.random.default_rng(42)
grain=rng.normal(size=(1024,1024))
maps={}
for name in ['BaseColor','Normal','Metalness','Roughness']:
    data=np.ones((1024,1024,4),np.float32)
    for k,(vs,fs,uvs) in groups.items():
        rgb,metal,rough,amp={
        'Frame':([110,100,96],224,103,1.35),'Pads':([119,100,92],0,121,.7),
        'Tips':([57,51,50],0,106,1.4),'Lens':([229,240,246],0,22,0)}[k]
        base=np.array(dict(BaseColor=rgb,Normal=[128,128,255],Metalness=[metal]*3,Roughness=[rough]*3)[name])
        for chart in uvs:
            a=np.array(chart)
            x,y=np.floor(a.min(0)).astype(int)-4
            X,Y=np.ceil(a.max(0)).astype(int)+4
            g=grain[y:Y,x:X,None]*amp
            delta={'BaseColor':g,'Normal':np.concatenate([g,np.roll(g,1,0),g*0],2),'Roughness':g*2,'Metalness':0}[name]
            data[y:Y,x:X,:3]=np.clip((base+delta)/255,0,1)
    im=bpy.data.images.new(name,1024,1024,alpha=False)
    im.colorspace_settings.name='Non-Color'
    im.pixels.foreach_set(data.ravel())
    maps[name]=f'textures_pbr/{item}_{name}.png'
    im.filepath_raw=str(root/maps[name])
    im.file_format='PNG'
    im.save()
    bpy.data.images.remove(im)

def material(name,color):
    mat=bpy.data.materials.new(name)
    mat.use_nodes=True
    shader=mat.node_tree.nodes.get('Principled BSDF')
    shader.inputs['Base Color'].default_value=(*color,1)
    return mat,shader
objects=[]
for k,(vs,fs,charts) in groups.items():
    me=bpy.data.meshes.new('Head_'+k)
    me.from_pydata(vs,[],fs)
    layer=me.uv_layers.new()
    for poly,chart in zip(me.polygons,charts):
        poly.use_smooth=len(chart)==4
        for i,(x,y) in zip(poly.loop_indices,chart):
            layer.data[i].uv=(x/1024,y/1024)
    bm=bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    assert all(e.is_manifold for e in bm.edges)
    bmesh.ops.triangulate(bm,faces=list(bm.faces))
    bm.to_mesh(me)
    bm.free()
    ob=bpy.data.objects.new(me.name,me)
    sc.collection.objects.link(ob)
    ob.select_set(True)
    objects.append(ob)
    mat,bs=material(k,(.2,)*3)
    me.materials.append(mat)
    tree=mat.node_tree
    for name,file in maps.items():
        tex=tree.nodes.new('ShaderNodeTexImage')
        tex.image=bpy.data.images.load(str(root/file),check_existing=True)
        if name!='BaseColor':tex.image.colorspace_settings.name='Non-Color'
        out=tex.outputs[0]
        if name=='Normal':
            node=tree.nodes.new('ShaderNodeNormalMap')
            tree.links.new(out,node.inputs['Color'])
            out=node.outputs[0]
        tree.links.new(out,bs.inputs[{'Metalness':'Metallic','BaseColor':'Base Color'}.get(name,name)])
    if k=='Lens':
        mix=tree.nodes.new('ShaderNodeMixShader')
        mix.inputs[0].default_value=.008
        tree.links.new(tree.nodes.new('ShaderNodeBsdfTransparent').outputs[0],mix.inputs[1])
        tree.links.new(bs.outputs[0],mix.inputs[2])
        tree.links.new(mix.outputs[0],tree.nodes.get('Material Output').inputs[0])

file=str(root/(item+'.fbx'))
bpy.ops.export_scene.fbx(filepath=file,axis_forward='-Z',axis_up='Y',bake_space_transform=True,
    apply_unit_scale=False,global_scale=1/28,use_triangles=True,bake_anim=False,object_types={'MESH'})
doc,_=parse_fbx.parse(file)
def nodes(n,key):return [e for e in n.elems if e.id==key]
def first(n,key):return nodes(n,key)[0]
records=first(doc,b'Objects')
meshes={}
gaps={}
uvs=[]
for model in nodes(records,b'Model'):
    key=model.props[1].split(b'\0')[0].decode()
    for p in nodes(first(model,b'Properties70'),b'P'):
        if p.props[0] in (b'Lcl Translation',b'Lcl Rotation',b'Lcl Scaling'):
            assert np.allclose(p.props[4:],int(p.props[0]==b'Lcl Scaling'),atol=1e-6)
    links=[e.props[1] for e in nodes(first(doc,b'Connections'),b'C') if e.props[2]==model.props[0]]
    geo=next(g for g in nodes(records,b'Geometry') if g.props[0] in links)
    pos=np.array(first(geo,b'Vertices').props[0]).reshape(-1,3)
    assert np.allclose(pos*.28,[(x,z,-y) for x,y,z in (v.co for v in bpy.data.objects[key].data.vertices)],atol=1e-6)
    pos=pos*[-.28,.28,-.28]-[0,.392,0]
    idx=np.array(first(geo,b'PolygonVertexIndex').props[0]).reshape(-1,3)
    idx[:,2]=~idx[:,2]
    meshes[key]=dict(part='Head',min=pos.min(0).tolist(),max=pos.max(0).tolist(),tris=len(idx))
    tris=pos[idx]
    c=tris.mean(1)
    n=c-c.clip(-.096,.096)
    n/=np.linalg.norm(n,axis=1)[:,None]
    gaps[key]=1000*((tris*n[:,None,:]).sum(2).min(1)-.096*abs(n).sum(1)-.072).min()
    assert gaps[key]>0
    assert len(nodes(geo,b'LayerElementUV'))==1
    layer=first(geo,b'LayerElementUV')
    uvs.extend(np.array(first(layer,b'UV').props[0]).reshape(-1,2)[np.array(first(layer,b'UVIndex').props[0])].reshape(-1,3,2))
# Strict triangle separating-axis test with shared edges allowed.
uv=np.array(uvs)
lo,hi=uv.min(1),uv.max(1)
assert uv.min()>=0 and uv.max()<=1
for i,t in enumerate(uv):
    candidates=uv[:i][((lo[:i]<hi[i])&(hi[:i]>lo[i])).all(1)]
    if not len(candidates):continue
    edges=np.concatenate([np.broadcast_to(t,candidates.shape),candidates],1)
    axes=(edges-edges[:,[1,2,0,4,5,3]])[:,:,::-1]*[1,-1]
    proj=edges@axes.transpose(0,2,1)
    a,b=proj[:,:3],proj[:,3:]
    assert ((a.max(1)<=b.min(1)+1e-12)|(b.max(1)<=a.min(1)+1e-12)).any(1).all(),i
assert len(uv)<6000
rig=dict(item=item,units='m',studM=.28,axes='roblox: +X character right, +Y up, +Z back (front -Z)',bodyCentres={'Head':[0,.392,0]},meshes=meshes)
for name,value in [('rig',rig),('pbr',{k:maps for k in meshes})]:
    (root/(name+'.json')).write_text(json.dumps(value,indent=2)+'\n')
dims=(np.max([v['max'] for v in meshes.values()],0)-np.min([v['min'] for v in meshes.values()],0))/.28
report=f"""# Ostrin Navigator

FBX readback in Head space at 280 mm per stud. Overall width {dims[0]:.4f}, height {dims[1]:.4f}, depth {dims[2]:.4f} studs.

| Mesh | Triangles | Minimum guaranteed head gap (mm) |
|---|---:|---:|
"""
for k,v in meshes.items():report+=f"| {k} | {v['tris']} | {gaps[k]:.3f} |\n"
report+=f"""| Total | {len(uv)} | {min(gaps.values()):.3f} |

Zero head intersections. Each triangle clears a supporting plane of the 336 mm cube rounded by 72 mm, using the direction from the inner cube to the triangle centroid. All parts lie above the torso in neutral pose. Identity transforms, one UV set per mesh, zero UV overlaps across the atlas by triangle separation test.
"""
(root/'CHECKS.md').write_text(report)
print(report)

def block(loc,size,r,color):
    bpy.ops.mesh.primitive_cube_add(size=1,location=loc)
    ob=bpy.context.object
    ob.dimensions=size
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    bevel=ob.modifiers.new('Round','BEVEL')
    bevel.width=r
    bevel.segments=16
    ob.modifiers.new('Normals','WEIGHTED_NORMAL')
    for p in ob.data.polygons:p.use_smooth=True
    ob.data.materials.append(material('Stand',color)[0])
def face():
    block((0,0,.392),(.336,)*3,.072,(.86,.57,.41))
    block((0,0,0),(.56,.28,.448),.026,(.075,.095,.068))
    block((0,0,.214),(.171,.19,.09),.025,(.74,.47,.33))
    ink=material('Face',(.018,.007,.006))[0]
    for s in [-1,1]:
        block((s*.054,-.1687,.423),(.067,.002,.006),.00095,(.026,.012,.01))
        for w,h,y,mat in [(.028,.012,-.1682,material('White',(.79,.83,.88))[0]),(.011,.013,-.1693,ink)]:
            bpy.ops.mesh.primitive_uv_sphere_add(location=(s*.054,y,.4))
            ob=bpy.context.object
            ob.scale=(w,.0012,h)
            ob.data.materials.append(mat)
    block((0,-.1686,.298),(.059,.002,.005),.0009,(.14,.056,.031))

sc.view_settings.exposure=-.94
sc.render.engine='CYCLES'
sc.cycles.samples=10
sc.cycles.use_denoising=True
sc.cycles.max_bounces=4
sc.render.resolution_x=sc.render.resolution_y=800
sc.render.resolution_percentage=100
sc.world=bpy.data.worlds.new('Studio')
sc.world.color=(.24,.26,.29)
def aim(o,target):o.rotation_euler=(V(target)-o.location).to_track_quat('-Z','Y').to_euler()
for pos,power,r in [((-.65,-.85,1.55),48,.95),((1,-.4,.85),22,.72),((.15,1,1.28),58,.65),((0,-.8,.31),11,.55)]:
    bpy.ops.object.light_add(type='AREA',location=pos)
    l=bpy.context.object
    l.data.energy=power
    l.data.shape='DISK'
    l.data.size=r
    aim(l,(0,0,.392))
bpy.ops.object.camera_add()
cam=sc.camera=bpy.context.object
for view,vec in [('closeup',(.54,-1,.49)),('34',(.52,-1,.148)),('front',(0,-1,0)),('left',(1,0,0)),('back',(0,1,0))]:
    if view=='34':face()
    target=(.021,-.037,.402) if view=='closeup' else (0,0,.379)
    cam.data.type='ORTHO'
    cam.data.ortho_scale=.489 if view=='closeup' else .432 if view=='34' else .412
    if view=='34':
        target=(-.034,-.018,.352)
        cam.data.type='PERSP'
        cam.data.lens=65
    cam.location=V(target)+V(vec)*(.79 if view=='34' else 2)
    aim(cam,target)
    sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
    bpy.ops.render.render(write_still=True)

