"""Standalone folded watch cap. Cross sections in millimetres, Z up."""
from pathlib import Path
from math import sin,cos,pi,sqrt,exp
import bpy, json, numpy as np
from mathutils import Vector

root=Path(__file__).parent
item=root.name
bpy.ops.wm.read_factory_settings(use_empty=True)
scene=bpy.context.scene
N=80
# half width, corner centre, height and forward lift
outer=[
(171,96,31,40),(173,96,28,40),(178,96,26,40),(184,95,27,40),
(189,94,31,40),(191,93,37,40),(192,92,48,40),(192,91,64,40),
(191,90,73,40),(189,90,77,40),(186,90,79,40),(182,91,78,40),
(180,92,76,40),(179,93,79,40),(180,93,85,39),(181,93,94,37),
(181,93,107,33),(179,93,122,28),(175,93,137,21),(168,92,152,14),
(159,86,166,8),(147,77,179,4),(132,65,191,2),(113,51,202,0),
(91,44,211,0),(68,27,217,0),(46,13,221,0),(25,4,223,0),(10,1,224,0)]
inner=[outer[0],(170,96,39,56),(170,96,56,46),(170,96,84,25),
(170,96,106,7),(167,96,118,0),(162,96,129,0),(156,96,140,0),
(148,96,150,0),(137,96,159,0),(124,94,167,0),(108,85,178,0),
(87,62,191,0),(65,40,200,0),(42,20,206,0),(19,5,209,0)]
verts=[]
faces=[]
uvs=[]
def ring(w,a,z,lift,soft):
    ids=[]
    for i in range(N):
        t=2*pi*i/N
        x,y=sin(t),cos(t)
        d=w/max(abs(x),abs(y))
        if min(abs(x),abs(y))*d>a:
            b=a*(abs(x)+abs(y))
            d=b+sqrt(b*b+(w-a)**2-2*a*a)
        front=-y*.83-y*d/w*.17
        h=z+lift*front
        if soft or z==31 and w==171:
            h+=lift/40*(16*front-2)
            d-=max(0,front)**2*min(1,max(0,(z-60)/40))*min(1,max(0,(210-z)/55))*7
            d-=max(0,front)**2*min(1,max(0,(z-79)/38))*min(1,max(0,(203-z)/50))*10
        # Shallow compression above the fold and four shaped crown seams
        seam=exp(-110*sin(2*t)**2)
        f=min(1,w/50)*soft
        d+=f*(.85*sin(7*t+h*.02)+.52*cos(13*t-h*.033)+
              1.25*sin(5*t+h*.09)*exp(-((z-98)/26)**2)-1.4*seam*min(1,max(0,(z-90)/65)))
        h+=f*(1.15*sin(3*t+.4)+.48*cos(8*t)-2*seam*max(0,(z-165)/59))
        ids.append(len(verts))
        verts.append((x*d,y*d,h))
    return ids
def triangle(ids,uv,reverse):
    faces.append(ids[::-1] if reverse else ids)
    uvs.extend(uv[::-1] if reverse else uv)
base=ring(*outer[0],0)
for inside,profile in enumerate([outer,inner]):
    rings=[base]+[ring(*row,0 if inside else min(1,j/4)) for j,row in enumerate(profile[1:],1)]
    pole=len(verts)
    verts.append((0,0,210 if inside else 224))
    length=np.r_[0,np.cumsum(np.linalg.norm(np.diff(np.array(profile)[:,[0,2]],axis=0),axis=1))]
    length=np.r_[length,length[-1]+profile[-1][0]]
    length/=length[-1]
    for i in range(N):
        n=(i+1)%N
        half=N if inside else N//2
        v0=.798 if inside else .01+.394*(i//half)
        def uv(k,j):
            width=max(.12,profile[min(j,len(profile)-1)][0]/193)
            return (.5+.98*width*(k/half-.5),v0+length[j]*(.19 if inside else .376))
        k=i%half
        for j,r in enumerate(rings):
            a,b=r[i],r[n]
            A,B=uv(k,j),uv(k+1,j)
            if j+1==len(rings):
                triangle([b,a,pole],[B,A,uv(k+.5,j+1)],inside)
            else:
                c,d=rings[j+1][i],rings[j+1][n]
                C,D=uv(k,j+1),uv(k+1,j+1)
                triangle([b,a,c],[B,A,C],inside)
                triangle([b,c,d],[B,C,D],inside)
mesh=bpy.data.meshes.new('WatchCap')
mesh.from_pydata(np.array(verts)*.001+[0,0,.392],[],faces)
obj=bpy.data.objects.new('Head_Knit',mesh)
scene.collection.objects.link(obj)
obj.select_set(True)
bpy.context.view_layer.objects.active=obj
layer=mesh.uv_layers.new()
layer.data.foreach_set('uv',np.float32(uvs).ravel())
for p in mesh.polygons:p.use_smooth=True
mat=bpy.data.materials.new('Coyote Knit')
mesh.materials.append(mat)
fbx=root/(item+'.fbx')
bpy.ops.export_scene.fbx(filepath=str(fbx),use_selection=True,bake_space_transform=True,add_leaf_bones=False,bake_anim=False)
bpy.data.objects.remove(obj,do_unlink=True)
bpy.ops.import_scene.fbx(filepath=str(fbx),bake_space_transform=True)
obj=list(scene.objects)[0]
mesh=obj.data
print(obj.matrix_world,obj.name,len(mesh.polygons),flush=True)
assert np.allclose(obj.matrix_world,np.eye(4),atol=1e-5) and len(mesh.uv_layers)==1
tri=np.array([v.co[:] for v in mesh.vertices])[[l.vertex_index for l in mesh.loops]].reshape(-1,3,3)*1000-[0,0,392]
p=tri.mean(1)
normal=p-np.clip(p,-96,96)
normal/=np.linalg.norm(normal,axis=1)[:,None]
gap=((tri*normal[:,None]).sum(2).min(1)-96*abs(normal).sum(1)-72)
print('gap',gap.min(),tri[gap.argmin()],tri.min((0,1)),tri.max((0,1)),flush=True)
assert gap.min()>0


from mathutils.bvhtree import BVHTree
tree=BVHTree.FromPolygons(verts,faces,all_triangles=True)
hits=[(i,j) for i,j in tree.overlap(tree) if i<j and not set(faces[i]).intersection(faces[j])]
print('crossings',len(hits),hits[:6],flush=True)
# Rib knit with paired loop legs, fine fibre noise and uneven yarn tension.
tex=root/'textures_pbr'
tex.mkdir(exist_ok=True)
y,x=np.mgrid[:1024,:1024]/1024
rng=np.random.default_rng(128)
noise=rng.normal(size=x.shape)
u=(x-.5)*113+.04*np.sin(52*y+32*x)+.025*noise
v=y*161+.06*np.sin(120*x)+.035*noise
rib=np.cos(2*pi*u)
legs=np.cos(2*pi*(v-1.42*abs((u+.5)%1-.5)))
loops=legs*(.58+.42*rib)
fibre=rng.normal(size=x.shape)
h=.39*rib+.24*loops-.095*np.cos(4*pi*u)+.085*fibre
dy,dx=np.gradient(h)
norm=np.stack([-dx,-dy,np.ones_like(h)],2)
norm/=np.linalg.norm(norm,axis=2,keepdims=True)
tone=1+.044*rib+.044*loops+.053*fibre+.035*noise+.018*np.sin(128*x+np.sin(43*y))
maps={'BaseColor':tone[:,:,None]*np.array([110,92,62])/255,
      'Normal':norm*.5+.5,'Metalness':np.zeros_like(x),'Roughness':.861-.045*rib+.045*fibre}
mat=mesh.materials[0]
mat.use_nodes=True
nodes=mat.node_tree.nodes
link=mat.node_tree.links.new
shader=nodes.get('Principled BSDF')
shader.inputs['Sheen Weight'].default_value=.008
shader.inputs['Specular IOR Level'].default_value=.13
paths={}
for key,data in maps.items():
    path=tex/f'{item}_{key}.png'
    paths[key]=path.relative_to(root).as_posix()
    img=bpy.data.images.new(key,1024,1024,alpha=False)
    img.colorspace_settings.name='Non-Color'
    rgba=np.ones((1024,1024,4),np.float32)
    rgba[:,:,:3]=np.clip(data if data.ndim==3 else data[:,:,None],0,1)
    img.pixels.foreach_set(rgba.ravel())
    img.filepath_raw=str(path)
    img.file_format='PNG'
    img.save()
    node=nodes.new('ShaderNodeTexImage')
    node.image=bpy.data.images.load(str(path))
    if key!='BaseColor':node.image.colorspace_settings.name='Non-Color'
    out=node.outputs[0]
    if key=='Normal':
        bump=nodes.new('ShaderNodeNormalMap')
        bump.inputs['Strength'].default_value=.29
        link(out,bump.inputs['Color'])
        out=bump.outputs[0]
    link(out,shader.inputs[{'BaseColor':'Base Color','Metalness':'Metallic'}.get(key,key)])
assert not hits and len(tri)<8000
# Separating-axis test on UV triangles with overlapping bounding boxes.
uv=np.array([l.uv[:] for l in mesh.uv_layers.active.data]).reshape(-1,3,2)
assert uv.min()>0 and uv.max()<1
lo,hi=uv.min(1),uv.max(1)
edges=np.roll(uv,1,axis=1)-uv
axes=edges[:,:,::-1]*[1,-1]
axes/=np.linalg.norm(axes,axis=2)[:,:,None]
pairs=[]
for i in range(len(uv)):
    idx=np.flatnonzero((lo[:i,0]<hi[i,0])&(hi[:i,0]>lo[i,0])&(lo[:i,1]<hi[i,1])&(hi[:i,1]>lo[i,1]))
    pairs.extend((i,j) for j in idx)
i,j=np.array(pairs).T
ax=np.concatenate([axes[i],axes[j]],1).transpose(0,2,1)
a,b=uv[i]@ax,uv[j]@ax
assert np.all((np.minimum(a.max(1),b.max(1))-np.maximum(a.min(1),b.min(1))).min(1)<1e-10)
# Tighten the clearance bound by projecting the inner cube onto each triangle.
def closest(points):
    delta=points-np.clip(points,-96,96)
    return np.linalg.norm(delta,axis=-1)-72
upper=closest(tri).min()
for _ in range(3000):
    if upper-gap.min()<.0001:break
    idx=np.where(gap<upper)[0]
    q=p[idx]
    t=tri[idx]
    delta=q-np.clip(q,-96,96)
    v=t[np.arange(len(t)),(t*delta[:,None]).sum(2).argmin(1)]
    step=v-q
    q+=step*np.clip(-(delta*step).sum(1)/((step*step).sum(1)+1e-16),0,1)[:,None]
    p[idx]=q
    normal=q-np.clip(q,-96,96)
    normal/=np.linalg.norm(normal,axis=1)[:,None]
    gap[idx]=np.maximum(gap[idx],(t*normal[:,None]).sum(2).min(1)-96*abs(normal).sum(1)-72)
    upper=min(upper,closest(q).min())
print('clearance bracket',gap.min(),upper,flush=True)
low,high=tri.min((0,1)),tri.max((0,1))
def roblox(v):
    return (v[[0,2,1]]*.001).tolist()
rig=dict(item=item,units='m',studM=.28,axes='roblox: +X character right, +Y up, +Z back (front -Z)',
         bodyCentres={'Head':[0,.392,0]},meshes={obj.name:dict(part='Head',min=roblox(low),max=roblox(high),tris=len(tri))})
for filename,data in [('rig',rig),('pbr',{obj.name:paths})]:
    (root/(filename+'.json')).write_text(json.dumps(data,indent=2)+'\n')
w,d,h=high-low
(root/'CHECKS.md').write_text(f"""# Watch Cap checks

Blender {bpy.app.version_string}, neutral Head space, 280 mm per stud. Bounds measured on the reimported FBX.

| Dimension | mm | studs |
|---|---:|---:|
| Width | {w:.2f} | {w/280:.4f} |
| Height | {h:.2f} | {h/280:.4f} |
| Depth | {d:.2f} | {d/280:.4f} |
| Rise above head | {high[2]-168:.2f} | {(high[2]-168)/280:.4f} |
| Minimum head clearance | {upper:.2f} | {upper/280:.4f} |
| Torso clearance, vertical | {168+low[2]:.2f} | {(168+low[2])/280:.4f} |

Zero head intersections. Each triangle clears a supporting plane of the 336 mm rounded cube (72 mm radius). The closest surface sample and supporting planes bracket the minimum between {gap.min():.6f} and {upper:.6f} mm. Torso top at Head-relative -168 mm.

| Mesh | Triangles | UV sets | UV overlaps | Transform |
|---|---:|---:|---:|---|
| Head_Knit | {len(tri)} | 1 | 0 | Identity |
| Total | {len(tri)} | | | |

Checked UV triangle interiors by separating axes in the unit tile. No non-adjacent triangle crossings in the source mesh. All four PBR maps are 1024 x 1024.
""")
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
        paint(o,color)
    def paint(o,color):
        m=bpy.data.materials.new('Studio')
        m.use_nodes=True
        m.node_tree.nodes.get('Principled BSDF').inputs['Base Color'].default_value=(*color,1)
        o.data.materials.append(m)
    skin=(.98,.68,.51)
    block((0,0,.392),(.336,)*3,.072,skin)
    block((0,0,.009),(.56,.29,.43),.036,(.075,.095,.068))
    bpy.ops.mesh.primitive_cylinder_add(vertices=64,radius=.109,depth=.104,location=(0,0,.188))
    paint(bpy.context.object,skin)
    ink=(.055,.025,.018)
    def mark(x,z,w,h,color=ink,y=-.1682):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=32,ring_count=16,location=(x,y,.392+z))
        ob=bpy.context.object
        ob.scale=(w,.001,h)
        paint(ob,color)
    for s in (-1,1):
        mark(s*.059,.004,.033,.013,(.94,.94,.94))
        mark(s*.059,.004,.012,.013,ink,-.1692)
        block((s*.059,-.1686,.424),(.072,.002,.006),.0009,ink)
    mark(0,-.106,.033,.003)
def previews():
    sc=scene
    sc.view_settings.exposure=-1.68
    sc.render.engine='CYCLES'
    sc.cycles.samples=12
    sc.cycles.use_denoising=True
    sc.cycles.max_bounces=3
    sc.render.resolution_x=sc.render.resolution_y=800
    sc.render.resolution_percentage=100
    sc.world=bpy.data.worlds.new('Studio')
    sc.world.color=(.24,.26,.29)
    center=(0,0,.400)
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
    cam.data.type='PERSP'
    (root/'previews').mkdir(exist_ok=True)
    for view,vec in [('34',(.77,-1,.063)),('front',(0,-1,0)),('back',(0,1,0)),('left',(1,0,0)),('closeup',(.73,-1,.69))]:
        if view=='34':mannequin()
        target=center
        cam.data.ortho_scale=.527
        if view=='closeup':
            for o in scene.objects:
                if o.type=='MESH' and o!=obj:o.hide_render=True
            target=(0,0,.509)
            cam.data.ortho_scale=.503
        cam.data.lens=145
        cam.location=Vector(target)+Vector(vec).normalized()*cam.data.ortho_scale*145/36
        aim(cam,target)
        sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
        bpy.ops.render.render(write_still=True)

previews()




