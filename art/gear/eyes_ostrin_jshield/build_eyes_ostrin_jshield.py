import bpy,bmesh,json,sys
import numpy as np
from pathlib import Path
from mathutils import Vector
from math import hypot
root=Path(__file__).parent
item=root.name
bpy.ops.wm.read_factory_settings(use_empty=True)
groups={}
# Millimetres in Blender, with front at negative Y. Each section runs
# from the outside wall over the crown and around to the underside.
palette={'Frame':('5a4a44',.43,0),'Lens':('e8c4b0',.12,0),'Grip':('493a37',.64,0),'Plate':('65514b',.36,0),'Pin':('403733',.31,1)}
def sweep(group,rows,rect,bevel=.16):
    verts,faces,uvs=groups.setdefault(group,([],[],[]))
    base=len(verts)
    x,y,w,h=rect
    b=bevel
    ring=[(0,b),(0,1-b),(b,1),(1-b,1),(1,1-b),(1,b),(1-b,0),(b,0)]
    def face(ids,coords):
        faces.append([base+i for i in ids])
        uvs.append([(u/1024,v/1024) for u,v in coords])
    path=np.array([r[0] for r in rows])
    lengths=np.r_[0,np.cumsum(np.linalg.norm(np.diff(path,axis=0),axis=1))]
    us=x+w*lengths/lengths[-1]
    vs=y+h*np.array([0,.36,.39,.47,.5,.86,.89,.97,1])
    for i,(p,d,z) in enumerate(rows):
        for a,c in ring:
            verts.append(np.array(p)+(a-.5)*np.array(d)+(c-.5)*np.array(z))
        if i:
            for j in range(8):
                k=(j+1)%8
                face([(i-1)*8+j,i*8+j,i*8+k,(i-1)*8+k],[(us[i-1],vs[j]),(us[i],vs[j]),(us[i],vs[j+1]),(us[i-1],vs[j+1])])
    for n,i in enumerate([0,len(rows)-1]):
        face([8*i+j for j in range(8)],[(x+w+5+15*n+a*11,y+c*14) for a,c in ring])
def mirror(rows):
    return [tuple([(-x,y,z),(-a,b,c),(-u,v,w)]) for (x,y,z),(a,b,c),(u,v,w) in rows[:0:-1]]+rows
# Horizontal stations, curved returns and angular cheek facets.
stations=[(0,-195,30,1),(5,-195,30,-1),(10,-194.98,30,-6),(16,-194.9,30,-15),(25,-194.7,30,-32),(34,-194.4,30.5,-47),(39,-194.2,31,-50),(64,-192.8,31.8,-47),(90,-190,31,-43),(114,-185,29,-39),(132,-178,27,-35),(145,-170,25,-31),(152,-163,24,-29),(157,-156,23,-22),(161,-148,22,-14),(164,-140,22,2),(166,-132,22,15)]
def section(x,y,z,dx,dy,t,h):
    return ((x,y,z),(t*dy,-t*dx,0),(0,0,h))
lens=[];rail=[]
for i,(x,y,z,low) in enumerate(stations):
    dx,dy=np.subtract(stations[min(i+1,len(stations)-1)][:2],stations[max(0,i-1)][:2]) if i else (1,0)
    dx,dy=np.array([dx,dy])/hypot(dx,dy)
    if i<=13:
        low-=min(7,x*.19)
        if i==12:low=-21
        if i==13:low=18
        lens.append(section(x,y,(z+low)/2,dx,dy,2.1,z-low))
    rail.append(section(x,y,z,dx,dy,8,10.3+max(i-10,0)*.62))
sweep('Lens',mirror(lens),(7,7,973,368),.014)
sweep('Frame',mirror(rail),(7,384,973,93))
# Centre retainer and soft fork. Sections follow the pad incline.
def front(x,y,z,t,h,slope=0):
    return ((x,y,z),(0,t,0),(h*slope,0,h))
sweep('Frame',mirror([front(x,-196,z,t,h) for x,z,t,h in [(0,28,12,20),(4,29,12,18),(10,32,11,12),(12,34,9,7)]]),(7,800,154,107))
pad=[front(x,-197,z,t,h,k) for x,z,t,h,k in [(0,1,7,12,0),(4,.3,7,12,.26),(8,-2,7,10,.64),(13,-8,7,8,.95),(18,-16,8,7,1.3),(21,-21,10,8,1.4),(24,-27,11,8,1.5),(26,-36,10,7,1.42),(26.8,-39,8,5,1.4)]]
sweep('Grip',mirror(pad),(206,800,322,107))
for n,s in enumerate([-1,1]):
    def side(y,x,z,t,h):return ((s*x,y,z),(-s*t,0,0),(0,0,h))
    arm=[side(*r) for r in [(-134,165.8,22,7,12),(-126,170.5,22,8,16),(-116,173.6,22,8,19),(-90,174,22,7,19),(-79,173.7,22,7,16),(-70,174,22,6,14),(-25,174,21,6,12),(22,174,19,6,11),(64,174,15,6,11),(89,174,10,6,10),(102,174,6,5,8),(105,174,5,4,5)]]
    arm=[((x,y,z+max(0,y+25)*.132),d,h) for (x,y,z),d,h in arm]
    sweep('Frame',arm,(7,486+n*110,973,100))
    sweep('Plate',[side(y,x,22,t,h) for y,x,t,h in [(-134,169.6,2,13),(-119,177,3,18),(-86,178,3,18),(-78,178,2,12)]],(7+303*n,917,257,100))
    sweep('Grip',[side(y,x,z+(y+25)*.132,t,h) for y,x,z,t,h in [(32,174,18,6.6,11.3),(37,174,17.6,7,12),(64,174,15,7,12),(89,174,10,7,11),(102,174,6,6,9),(106,174,5,5,6),(107,174,5,4,3)]],(7+n*485,706,437,85))
    sweep('Pin',[((s*166,-132,z),(s*4,0,0),(0,4,0)) for z in (15,29)],(610+155*n,802,110,70),.293)
# Shared atlas. Micrograin changes roughness and tangent normals.
rng=np.random.default_rng(42)
Y,X=np.mgrid[:1024,:1024]
rgb=np.empty((1024,1024,3));rough=np.zeros_like(X,float);metal=rough.copy()
for group,mask in [('Lens',Y<380),('Frame',(Y>=380)&(Y<702)),('Grip',(Y>=702)&(Y<796)),('Frame',(Y>=796)&(X<200)),('Grip',(Y>=796)&(X>=200)),('Pin',(Y>=796)&(X>=590)),('Plate',Y>=912)]:
    col,r,m=palette[group]
    rgb[mask]=list(bytes.fromhex(col));rough[mask]=255*r;metal[mask]=255*m
# Split mountain emblem on both outward plate faces
u=(X-7)%303-128
v=935-Y
distance=np.maximum(abs(v-abs(u)*.32+10)-3,abs(u)-34)
logo=(distance<=0)&(X<580)&(abs(u)>2)
rgb[logo]=[78,61,55];rough[logo]=68
grain=rng.normal(size=X.shape)*(Y>=380)
height=grain*.023+logo*.32
gy,gx=np.gradient(height)
normal=np.stack([128-127*gx,128-127*gy,np.full_like(gx,255)],2)
maps={}
(root/'textures_pbr').mkdir(exist_ok=True)
for channel,data in [('BaseColor',rgb+grain[:,:,None]*1.65),('Normal',normal),('Roughness',rough+grain*5),('Metalness',metal)]:
    path='textures_pbr/'+item+'_'+channel+'.png'
    maps[channel]=path
    im=bpy.data.images.new(channel,1024,1024,alpha=False)
    if channel!='BaseColor':im.colorspace_settings.name='Non-Color'
    rgba=np.ones((1024,1024,4),np.float32)
    rgba[:,:,:3]=np.clip(data if data.ndim==3 else data[:,:,None],0,255)/255
    im.pixels.foreach_set(rgba.ravel());im.filepath_raw=str(root/path);im.save()
obs=[]
for group,(verts,faces,uvs) in groups.items():
    name='Head_'+group
    me=bpy.data.meshes.new(name)
    me.from_pydata([(x/280,y/280,1.4+(z+9)/280) for x,y,z in verts],[],faces)
    uv=me.uv_layers.new()
    for f,coords in zip(me.polygons,uvs):
        for j,c in zip(f.loop_indices,coords):uv.data[j].uv=c
    bm=bmesh.new();bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    for f in bm.faces:f.smooth=len(f.verts)==4
    for e in bm.edges:e.smooth=e.calc_face_angle()<.65
    bmesh.ops.triangulate(bm,faces=list(bm.faces))
    bm.to_mesh(me);bm.free();me.update()
    o=bpy.data.objects.new(name,me);bpy.context.collection.objects.link(o);obs.append(o)
    mat=bpy.data.materials.new(group);mat.use_nodes=True
    tree=mat.node_tree;bs=tree.nodes.get('Principled BSDF')
    for ch,socket in zip(maps,['Base Color','Normal','Roughness','Metallic']):
        tex=tree.nodes.new('ShaderNodeTexImage');tex.image=bpy.data.images[ch]
        out=tex.outputs[0]
        if ch=='Normal':
            nm=tree.nodes.new('ShaderNodeNormalMap');tree.links.new(out,nm.inputs[1]);out=nm.outputs[0]
        tree.links.new(out,bs.inputs[socket])
    if group=='Lens':
        bs.inputs['Alpha'].default_value=.16334
        bs.inputs['Specular IOR Level'].default_value=.18
    me.materials.append(mat)
fbx=str(root/(item+'.fbx'))
bpy.context.scene.unit_settings.scale_length=.01
bpy.ops.export_scene.fbx(filepath=fbx,apply_unit_scale=True,bake_space_transform=True,add_leaf_bones=False,path_mode='STRIP')
bpy.context.scene.unit_settings.scale_length=1
for o in obs:o.hide_render=True
bpy.ops.import_scene.fbx(filepath=fbx,global_scale=100,bake_space_transform=True)
rig=dict(item=item,units='m',studM=.28,axes='roblox: +X character right, +Y up, +Z back (front -Z)',bodyCentres={'Head':[0,.392,0]},meshes={})
bounds=[];gaps=[];charts=[]
for o in bpy.context.selected_objects:
    name=o.name.split('.')[0];me=o.data
    
    assert np.allclose(o.matrix_world,np.eye(4),atol=1e-5) and len(me.uv_layers)==1
    v=np.array([p.co[:] for p in me.vertices])*280-[0,0,392]
    src=np.array(groups[name[5:]][0])+[0,0,9]
    print(src[0],v[0],flush=True)
    assert np.allclose(np.sort(src,0),np.sort(v,0),atol=.001)
    t=v[[list(f.vertices) for f in me.polygons]]
    p=t.mean(1);d=p-p.clip(-96,96);d/=np.linalg.norm(d,axis=1)[:,None]
    gap=np.maximum((t*d[:,None]).sum(2).min(1)-96*abs(d).sum(1)-72, np.maximum(t.min(1),-t.max(1)).max(1)-168).min()
    gaps.append(gap);bounds.extend(v)
    print('gap',gap,flush=True)
    assert gap>0
    q=v[:,[0,2,1]]*[.001,.001,-.001]
    rig['meshes'][name]=dict(part='Head',min=q.min(0).tolist(),max=q.max(0).tolist(),tris=len(t))
    charts.extend([list(a.uv) for a in me.uv_layers.active.data])
    bpy.data.objects.remove(o,do_unlink=True)
# Strict separating axes test for positive UV intersection.
uv=np.array(charts).reshape(-1,3,2)
assert uv.min()>=0 and uv.max()<=1
lo,hi=uv.min(1),uv.max(1)
axes=(np.roll(uv,1,1)-uv)[:,:,::-1]*[1,-1]
for i,a in enumerate(uv):
    for j in np.where(((hi[:i]>lo[i])&(lo[:i]<hi[i])).all(1))[0]:
        mat=np.vstack([axes[i],axes[j]]).T
        l,r=a@mat,uv[j]@mat
        assert (np.minimum(l.max(0),r.max(0))-np.maximum(l.min(0),r.min(0))<1e-13).any()
assert len(uv)<6000
for key,obj in [('rig',rig),('pbr',{n:maps for n in rig['meshes']})]:
    (root/(key+'.json')).write_text(json.dumps(obj,indent=2))
dims=np.ptp(bounds,0)[[0,2,1]]
checks='# Ostrin J-Shield | FBX checks\n\n| Overall | mm | studs |\n|---|---:|---:|\n'
for k,d in zip(['Width','Height','Depth','Minimum head clearance (lower bound)'],[*dims,min(gaps)]):
    checks+=f'| {k} | {d:.3f} | {d/280:.5f} |\n'
checks+='\n| Mesh | Triangles |\n|---|---:|\n'
for name,m in rig['meshes'].items():checks+=f"| {name} | {m['tris']} |\n"
checks+=f'| Total | {len(uv)} |\n\nZero intersections. Each triangle clears a supporting plane of the 336 mm rounded head with 72 mm radius. Neutral pose, 280 mm per stud. FBX readback matches source positions with identity transforms after axis conversion. One UV set per mesh, zero UV overlaps across all meshes by triangle separating axes.\n'
(root/'CHECKS.md').write_text(checks)
print(checks,flush=True)
for o in obs:
    o.hide_render=False
    for p in o.data.vertices:p.co*=.28
# Model the rose filter with one 30% tinted layer shared by two surfaces.
mat=next(o for o in obs if o.name=='Head_Lens').data.materials[0]
tree=mat.node_tree
trans=tree.nodes.new('ShaderNodeBsdfTransparent')
trans.inputs[0].default_value=(.977,.93,.91,1)
mix=tree.nodes.new('ShaderNodeMixShader')
mix.inputs[0].default_value=.038
bs=tree.nodes.get('Principled BSDF')
bs.inputs['Alpha'].default_value=1
tree.links.new(trans.outputs[0],mix.inputs[1])
tree.links.new(bs.outputs[0],mix.inputs[2])
tree.links.new(mix.outputs[0],tree.nodes.get('Material Output').inputs[0])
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
    block((0,0,.392),(.336,)*3,.072,(.98,.65,.49))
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
        mark(s*.052,.009,.012,.014)
        block((s*.052,-.1686,.421),(.059,.002,.006),.0009,(.036,.019,.016))
    mark(0,-.085,.037,.0035)
def previews(root,obs,center,scale,detail,size=800):
    sc=bpy.context.scene
    sc.view_settings.exposure=-.54
    sc.render.engine='CYCLES'
    sc.cycles.samples=18
    sc.cycles.use_denoising=True
    sc.cycles.max_bounces=3
    sc.render.resolution_x=sc.render.resolution_y=size
    sc.render.resolution_percentage=100
    sc.world=bpy.data.worlds.new('Studio')
    sc.world.color=(.14,.18,.28)
    def aim(o,target):o.rotation_euler=(Vector(target)-o.location).to_track_quat('-Z','Y').to_euler()
    for pos,power,r in [((-.65,-.85,1.55),48,.95),((1,-.4,.85),22,.72),((.15,1,1.28),58,.65),((0,-.8,.31),11,.55)]:
        bpy.ops.object.light_add(type='AREA',location=pos)
        l=bpy.context.object
        l.data.energy=power
        l.data.shape='DISK'
        l.data.size=r
        aim(l,center)
    bpy.ops.object.camera_add()
    cam=sc.camera=bpy.context.object
    cam.data.type='ORTHO'
    (root/'previews').mkdir(exist_ok=True)
    for view,vec in [('closeup',detail[2]),('34',(.427,-1,.053)),('front',(0,-1,0)),('back',(0,1,0)),('left',(1,0,0))]:
        if view=='34':mannequin()
        if 'draft' in sys.argv and view!='34':continue
        target,cam.data.ortho_scale=detail[:2] if view=='closeup' else (center,scale)
        cam.location=Vector(target)+Vector(vec)*2
        aim(cam,target)
        sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
        bpy.ops.render.render(write_still=True)

previews(root,obs,(0,0,.389),.446,((0,-.045,.39),.495,(.41,-1,.66)))

