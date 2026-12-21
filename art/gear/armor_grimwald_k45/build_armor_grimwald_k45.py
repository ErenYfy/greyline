"""Grimwald K-45. Design coordinates in studs, Z up, shoulder line +1."""
import bpy, bmesh, json, struct, zlib
import numpy as np
from pathlib import Path
from math import *
from mathutils import Vector
from collections import defaultdict

root=Path(__file__).resolve().parent
item=root.name
for d in ('textures_pbr','previews'):
    (root/d).mkdir(exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
groups=defaultdict(lambda:([],[],[]))
charts=[]
def chart(w,h,style):
    c=[w,h,style]
    charts.append(c)
    return c

def rounded(w,h,r,n=2):
    return np.array([(sx*(w/2-r)+r*cos(t),sy*(h/2-r)+r*sin(t))
        for k,(sx,sy) in enumerate([(1,1),(-1,1),(-1,-1),(1,-1)])
        for t in np.linspace(k*pi/2,(k+1)*pi/2,n+1)])

def sweep(group,rings,profile,style='cloth',density=1,closed=False):
    vs,fs,uv=groups[group]
    rings=np.array(rings)
    count,n,_=rings.shape
    base=len(vs)
    vs.extend(rings.reshape(-1,3))
    def face(ids,coords,c):
        fs.append([base+i for i in ids])
        uv.append((np.array(coords),c))
    def lengths(a):
        return np.r_[0,np.cumsum(np.linalg.norm(np.diff(a,axis=0),axis=-1).mean(axis=1))]
    a=np.concatenate([rings,rings[:1]]) if closed else rings
    x=lengths(a)
    y=lengths(np.swapaxes(np.concatenate([rings,rings[:,:1]],1),0,1))
    c=chart(min(x[-1],5.35)*density,y[-1]*density,style)
    x/=x[-1]
    y/=y[-1]
    for i in range(len(x)-1):
        for j in range(n):
            k=(j+1)%n
            p=i*n
            q=(i+1)%count*n
            face([p+j,p+k,q+k,q+j],[(x[i],y[j]),(x[i],y[j+1]),(x[i+1],y[j+1]),(x[i+1],y[j])],c)
    if closed:return
    size=np.ptp(profile,axis=0)
    for i in [0,count-1]:
        ids=list(range(n))
        if not i:ids.reverse()
        face([i*n+j for j in ids],(profile[ids]-profile.min(0))/size,
             chart(*(size*density),style if style!='molle' else 'tape'))

def strip(group,path,w,h,r,style='cloth',n=1,axis=(0,0,1),density=1,scales=None,closed=False):
    prof=rounded(w,h,r,n)
    path=np.array(path)
    rings=[]
    for i,p in enumerate(path):
        t=path[(i+1)%len(path) if closed else min(i+1,len(path)-1)]-path[i-1 if closed else max(i-1,0)]
        a=np.cross(axis,t)
        a/=np.linalg.norm(a)
        b=np.array(axis,dtype=float)
        rings.append(p+(np.outer(prof[:,0],a)+np.outer(prof[:,1],b))*(1 if scales is None else scales[i]))
    sweep(group,rings,prof,style,density,closed)

def slab(group,x,y,z,w,h,d,r,style='cloth',side=False,n=3):
    prof=rounded(w,h,r,n)
    rings=[]
    e=min(r*.48,d*.23)
    for offset,inset in [(-d/2,e),(-d/2+e,0),(d/2-e,0),(d/2,e)]:
        coords=rounded(w-2*inset,h-2*inset,r-inset,n)
        rings.append([(x+offset,y+u,z+v) if side else (x+u,y-offset,z+v) for u,v in coords])
    sweep(group,rings,prof,style)

def belt(path,h=.128,style='molle'):
    strip('Webbing',path,.024,h,.0055,style,1)

for s in [-1,1]:
    # Soft plate bag, bound perimeter and sewn ladder.
    slab('Panels',0,s*.627,-.052,1.71,2.076,.218,.193,n=6)
    outline=rounded(1.662,2.029,.17,6)
    strip('Binding',[(u,s*.734,v-.052) for u,v in outline],.038,.029,.009,'edge',1,(0,1,0),closed=True)
    for j in range(7):
        z=.621-j*.253
        if j==5:continue
        width=[1.25,1.584,1.584,1.584,1.584,0,1.16][j]
        belt([(-width/2,s*.748,z),(width/2,s*.748,z)])
    for sign in [-1,1]:
        belt([(sign*.449,s*.747,.86),(sign*.766,s*.747,.766)],.065,'edge')
    if s==1:
        strip('Webbing',[(-.37,.747,.87),(-.28,.815,.9),(.28,.815,.9),(.37,.747,.87)],.037,.091,.012,'tape')
        belt([(-.82,.748,-.644),(.82,.748,-.644)])
    # Side wings return behind plate edges.
    path=[(s*x,y,-.374) for x,y in [(.79,-.593),(.969,-.593),(1.034,-.572),(1.05,-.524),(1.05,.524),(1.034,.572),(.969,.593),(.79,.593)]]
    strip('Wings',path,.069,1.04,.032,n=4)
    for z in [-.154,-.404,-.654]:
        belt([(s*x,y,z) for x,y in [( .95,-.632),(1.079,-.585),(1.096,-.53),(1.096,.53),(1.079,.585),(.95,.632)]])
    slab('Webbing',s*1.115,.29,-.775,.104,.351,.019,.012,'tape',True)
    # Shoulder bridge and bent padded rolls.
    strip('Yoke',[(s*.802,y,z+.03) for y,z in [(-.68,.735),(-.68,.941),(-.61,1.07),(-.47,1.097),(.47,1.097),(.61,1.07),(.68,.941),(.68,.735)]],.165,.337,.072,n=3,axis=(1,0,0))
    roll=[(-.667,.522),(-.667,.54),(-.667,.578),(-.667,.941),(-.632,1.044),(-.56,1.107),(-.46,1.137),(.46,1.137),(.56,1.107),(.632,1.044),(.667,.941),(.667,.578),(.667,.54),(.667,.522)]
    strip('Rolls',[(s*.978,y,z) for y,z in roll],.224,.209,.101,'roll',n=4,axis=(1,0,0),scales=[.65,.89]+[1]*10+[.89,.65])
    for f in [-1,1]:
        strip('Binding',[(s*.978+.105*cos(t),f*.667+.112*sin(t),.586) for t in np.arange(20)*pi/10],.009,.017,.004,'edge',closed=True)
    # Slotted acetal side release with recessed catches.
    def clip(x,z,w,h,d=.054,y=-.746):
        slab('Clips',s*x,y,z,w,h,d,min(.009,w*.3,h*.3),'poly',n=1)
    for x in [.861,1.033]:
        for dz in [-.064,.064]:clip(x,-.644+dz,.083,.018)
        clip(x+(.033 if x>1 else -.033),-.644,.021,.131)
    clip(.942,-.644,.102,.093,.069)
    clip(.981,-.644,.036,.145,.064)
    clip(.906,-.644,.032,.145,.064)
    for dz in [-.052,.052]:clip(.946,-.644+dz,.051,.019,.025,-.753)
    belt([(s*1.038,-.745,-.644),(s*1.091,-.735,-.644),(s*1.107,-.688,-.644),(s*1.107,-.53,-.644)],.112,'tape')
belt([(-.859,-.75,-.644),(.859,-.75,-.644)])
# Collar flares at the rim. Keep the square inner aperture clear of the head.
prof=rounded(.141,.35,.052,4)
rings=[]
outline=rounded(1.50,1.50,.139,7)
for x,y in [p for a,b in zip(outline,np.roll(outline,-1,0)) for p in np.linspace(a,b,13 if abs(a[0]-b[0])>1 else 1,endpoint=False)]:
    normal=np.array([x,y])-np.clip([x,y],-.611,.611)
    normal/=np.linalg.norm(normal)
    front=max(0,-y/.716)*(1-(x/.73)**2)
    rings.append([(x+normal[0]*(a+.139*b),y+normal[1]*(a+.139*b),1.189+b-max(0,(y-.611)/.139)*.054*(.5-b/.35)-front*(.116+.13*b)) for a,b in prof])
sweep('Collar',rings,prof,closed=True)
# Pack rectangular charts with a two-texel gutter on every boundary.
for scale in range(225,50,-1):
    x=y=row=0
    for c in sorted(charts,key=lambda c:-min(c[:2])):
        w,h=[max(3,ceil(a*scale)) for a in c[:2]]
        rot=h>w
        if rot:w,h=h,w
        if x+w+4>1024:
            y+=row
            row=x=0
        if y+h+4>1024 or w+4>1024:break
        c[3:]=[x+2,y+2,w,h,rot]
        x+=w+4
        row=max(row,h+4)
    else:break
print('density',scale)
rng=np.random.default_rng(45)
Y,X=np.indices((1024,1024))
def noise(block):
    return rng.standard_normal((1024//block,)*2)[Y//block,X//block]
field=.46*noise(16)+.42*noise(8)+.46*noise(4)+.49*noise(2)+.68*noise(1)
colors=np.array([[30,34,25],[90,64,48],[53,74,46],[78,106,62],[138,160,106],[163,172,124]])
rgb=colors[np.digitize(field,[-1.58,-1.16,-.31,1.08,2.18])].astype(float)
rough=np.full(X.shape,201.)
height=.093*np.sin(X*2.7+Y*.64)+.09*np.cos(Y*2.78-X*.57)+.07*noise(1)
for W,H,style,x,y,w,h,rot in charts:
    if style=='cloth':continue
    ix=np.s_[y-2:y+h+2,x-2:x+w+2]
    u,v=(X[ix]-x+.5)/w,(Y[ix]-y+.5)/h
    if rot:u,v=v,u
    if style=='roll':
        rgb[ix]=rgb[ix]*.67+[9,15,12]
        continue
    if style=='poly':
        rgb[ix]=[48,60,43]
        height[ix]*=.17
        rough[ix]=126
        continue
    rib=np.cos(u*W*scale*2.65)
    rgb[ix]=np.array([75,91,70] if style=='molle' else [55,72,53])+rib[:,:,None]*5
    height[ix]+=.13*rib
    edge=(abs((v*2+.09)%1-.18)<.042)&((u*W*38)%1<.61)
    if style=='molle':
        seam=abs((u*round(W/.199)+.5)%1-.5)
        edge|=(seam<.049)&(((v*H*58+u*W*40)%1)<.78)
        rgb[ix]-=(seam<.072)[:,:,None]*10
    height[ix]+=edge*.24
    rgb[ix]+=edge[:,:,None]*23
rgb*=np.array([.88,.91,.94])
rgb+=height[:,:,None]*32
rough+=noise(1)*7
dy,dx=np.gradient(height)
normal=np.stack([-dx,-dy,np.ones_like(dx)],2)
normal=127.5+127.5*normal/np.linalg.norm(normal,axis=2,keepdims=True)
maps={}
def png(k,a):
    def chunk(t,data):
        return struct.pack('>I',len(data))+t+data+struct.pack('>I',zlib.crc32(t+data))
    buf=b''.join(b'\0'+row.tobytes() for row in a[::-1].clip(0,255).astype('uint8'))
    path='textures_pbr/'+item+'_'+k+'.png'
    maps[k]=path
    (root/path).write_bytes(b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',1024,1024,8,2 if a.ndim==3 else 0,0,0,0))+chunk(b'IDAT',zlib.compress(buf))+chunk(b'IEND',b''))
for k,a in [('BaseColor',rgb),('Normal',normal),('Roughness',rough),('Metalness',X*0)]:png(k,a)
rig=dict(item=item,units='m',studM=.28,axes='roblox: +X character right, +Y up, +Z back (front -Z)',bodyCentres={'UpperTorso':[0,0,0]},meshes={})
objects=[]
triangles=[]
for group,(vs,fs,uv) in groups.items():
    name='UpperTorso_'+group
    m=bpy.data.meshes.new(name)
    vs=np.array(vs)
    if group in ('Webbing','Wings'):
        x,y,z=vs.T
        mask=(abs(x)>1)&(abs(y)<.59)
        x[mask]=np.sign(x[mask])*(1.003+.14*(abs(x[mask])-1))
    m.from_pydata((np.array(vs)-[0,0,.2])*.28,[],fs)
    layer=m.uv_layers.new()
    for f,(coords,(_,_,_,x,y,w,h,rot)) in zip(m.polygons,uv):
        if rot:coords=coords[:,::-1]
        for j,p in zip(f.loop_indices,coords):
            layer.data[j].uv=([x,y]+p*[w,h])/1024
    bm=bmesh.new()
    bm.from_mesh(m)
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    for f in bm.faces:f.smooth=True
    for e in bm.edges:e.smooth=e.calc_face_angle()<.72
    bmesh.ops.triangulate(bm,faces=list(bm.faces))
    bm.to_mesh(m)
    bm.free()
    ob=bpy.data.objects.new(name,m)
    bpy.context.collection.objects.link(ob)
    ob.select_set(True)
    objects.append(ob)
    mat=bpy.data.materials.new(group)
    m.materials.append(mat)
    verts=np.array([v.co[:] for v in m.vertices])
    triangles.extend(verts[[f.vertices[:] for f in m.polygons]])
    r=verts[:,[0,2,1]]*[-1,1,1]
    rig['meshes'][name]=dict(part='UpperTorso',min=r.min(0).tolist(),max=r.max(0).tolist(),tris=len(m.polygons))
bpy.context.view_layer.objects.active=objects[0]
print('tris',len(triangles))
assert len(triangles)<15000
# Separating axes for every triangle and each complete sharp-edged box.
T=np.array(triangles)/.28+[0,0,.2]
edges=T-np.roll(T,1,axis=1)
axes=np.concatenate([np.broadcast_to(np.eye(3),edges.shape),np.cross(edges[:,0],edges[:,1])[:,None],*[np.cross(edges,v) for v in np.eye(3)]],1)
axes/=np.maximum(1e-14,np.linalg.norm(axes,axis=2,keepdims=True))
def clearance(center,radius):
    dots=np.einsum('tij,tkj->tik',axes,T-center)
    ds=(np.maximum(dots.min(2),-dots.max(2))-abs(axes)@radius).max(1)

    return ds.min()
gaps=[clearance((0,0,0),(1,.5,1)),clearance((0,0,1.6),(.6,)*3),min(clearance((s*1.525,0,0),(.5,.5,1)) for s in [-1,1])]
print('clearance',gaps)
if min(gaps)<0:
    for name,m in rig['meshes'].items():
        print('clearance',name,T[:m['tris']].min((0,1)))
        T=T[m['tris']:]
assert min(gaps)>0
bpy.ops.object.mode_set(mode='EDIT')
bpy.ops.mesh.select_all(action='SELECT')
bpy.context.scene.tool_settings.use_uv_select_sync=False
bpy.ops.uv.select_all(action='DESELECT')
bpy.ops.uv.select_overlap(extend=False)

bpy.ops.object.mode_set(mode='OBJECT')
# Test UV triangles across all groups, allowing shared edges.
U=np.array([l.uv[:] for o in objects for l in o.data.uv_layers.active.data]).reshape(-1,3,2)*1024
lo,hi=U.min(1),U.max(1)
order=lo[:,0].argsort()
pairs=[]
for i,a in enumerate(order):
    b=order[i+1:np.searchsorted(lo[order,0],hi[a,0])]
    pairs.extend((a,j) for j in b[(lo[b,1]<hi[a,1])&(hi[b,1]>lo[a,1])])
A,B=U[np.array(pairs).T]
D=np.concatenate([a-np.roll(a,1,1) for a in (A,B)],1)
N=D[:,:,::-1]*[1,-1]
P,Q=[N@a.transpose(0,2,1) for a in (A,B)]
overlap=np.sum((np.minimum(P.max(2),Q.max(2))-np.maximum(P.min(2),Q.min(2))>1e-10).all(1))
print('overlap',overlap)
assert not overlap
bpy.ops.export_scene.fbx(filepath=str(root/(item+'.fbx')),axis_forward='-Z',axis_up='Y',bake_space_transform=True,apply_unit_scale=False,global_scale=.0357142857,use_triangles=True,bake_anim=False,object_types={'MESH'},use_selection=True)
for path,data in [('pbr',{o.name:maps for o in objects}),('rig',rig)]:
    (root/(path+'.json')).write_text(json.dumps(data,indent=2)+'\n')
w,d,h=np.ptp(T.reshape(-1,3),0)
checks=f"""# Grimwald K-45 checks

Overall width {w:.4f}, height {h:.4f}, depth {d:.4f} studs including hardware and collar.
Each plate bag is 0.218 deep. UpperTorso origin is 0.2 above the torso midpoint.

All triangles tested against full sharp boxes. Minimum separating distances in studs
(conservative lower bounds for rounded proxies) are {gaps[0]:.5f} torso, {gaps[1]:.5f} head and {gaps[2]:.5f} arms.
Zero intersections in this pose. Torso 2 x 2 x 1, head 1.2 cube, arms 1 x 2 x 1
at X +/-1.525. Flush arms at +/-1.5 would intersect the side panels.

One UV set per mesh. Triangle separating-axis test across all meshes found zero overlaps.
Identity transforms. Shared atlas at {scale} pixels per stud.

| Mesh | Triangles |
|---|---:|
"""
for name,m in rig['meshes'].items():checks+=f"| {name} | {m['tris']} |\n"
(root/'CHECKS.md').write_text(checks+f'| Total | {len(T)} |\n')




# Read back with FBX centimetre conversion undone to recover stud coordinates.
bpy.ops.object.select_all(action='DESELECT')
bpy.ops.import_scene.fbx(filepath=str(root/(item+'.fbx')),global_scale=100,bake_space_transform=True)
copies=list(bpy.context.selected_objects)
assert len(copies)==len(objects)
for o in copies:
    original=bpy.data.objects[o.name.split('.')[0]]
    assert np.allclose(np.array(o.matrix_world),np.eye(4),atol=1e-6)
    assert len(o.data.uv_layers)==1 and len(o.data.polygons)==len(original.data.polygons)
    assert np.allclose([v.co[:] for v in o.data.vertices],np.array([v.co[:] for v in original.data.vertices])/.28,atol=1e-6)
    bpy.data.objects.remove(o,do_unlink=True)
with (root/'CHECKS.md').open('a') as report:
    report.write('\nFBX reimport verified vertex coordinates in studs, triangle counts, identity transforms within 1e-6 and one UV set per mesh.\n')
# Preview materials use the same maps as the game.
images={k:bpy.data.images.load(str(root/v)) for k,v in maps.items()}
for ob in objects:
    mat=ob.active_material
    mat.use_nodes=True
    nodes=mat.node_tree.nodes
    link=mat.node_tree.links.new
    shader=nodes.get('Principled BSDF')
    for key,socket in zip(('BaseColor','Roughness','Metalness','Normal'),('Base Color','Roughness','Metallic','Normal')):
        node=nodes.new('ShaderNodeTexImage')
        node.image=images[key]
        if key!='BaseColor':node.image.colorspace_settings.name='Non-Color'
        if key=='Normal':
            normal=nodes.new('ShaderNodeNormalMap')
            link(node.outputs[0],normal.inputs['Color'])
            node=normal
        link(node.outputs[0],shader.inputs[socket])

def pt(x,y,z):return Vector((x,y,z-.2))*.28
def block(p,size,r,color):
    bpy.ops.mesh.primitive_cube_add(size=1,location=pt(*p))
    o=bpy.context.object
    o.dimensions=Vector(size)*.28
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    mod=o.modifiers.new('Edges','BEVEL')
    mod.width=r*.28
    mod.segments=6
    m=bpy.data.materials.new('Proxy')
    m.use_nodes=True
    m.node_tree.nodes.get('Principled BSDF').inputs['Base Color'].default_value=(*color,1)
    o.data.materials.append(m)
    return o
def wearer():
    cloth=(.16,.205,.17)
    block((0,0,0),(2,1,2),.08,cloth)
    for s in (-1,1):
        arm=block((s*1.525,0,0),(1,1,2),.075,cloth)
        if s==1:arm.name='NearArm'
    block((0,0,-1.47),(1.96,.98,.94),.07,(.055,.084,.112))
    block((0,0,1.6),(1.2,)*3,.22,(.85,.56,.39))
    ink=(.048,.027,.02)
    for s in (-1,1):
        block((s*.22,-.601,1.65),(.068,.015,.096),.007,ink)
        block((s*.22,-.601,1.77),(.19,.012,.02),.005,ink)
    block((0,-.601,1.32),(.19,.014,.021),.006,ink)
sc=bpy.context.scene
sc.render.engine='CYCLES'
sc.cycles.samples=12
sc.cycles.max_bounces=3
sc.cycles.use_denoising=True
sc.view_settings.exposure=-1.67
sc.render.resolution_x=sc.render.resolution_y=900
sc.render.resolution_percentage=100
sc.world=bpy.data.worlds.new('Studio')
sc.world.color=(.24,.26,.29)
def aim(o,p):o.rotation_euler=(p-o.location).to_track_quat('-Z','Y').to_euler()
for pos,power,r in [((-.65,-.85,1.15),48,.95),((1,-.4,.35),27,.72),((.15,1,.88),58,.65),((0,-.8,-.09),11,.55),((1.1,.12,-.18),12,.78)]:
    bpy.ops.object.light_add(type='AREA',location=pos)
    l=bpy.context.object
    l.data.energy=power
    l.data.shape='DISK'
    l.data.size=r
    aim(l,pt(0,0,.1))
bpy.ops.object.camera_add()
cam=sc.camera=bpy.context.object
cam.data.type='ORTHO'
for view,vec,span,z in [('34',(.51,-1,.265),2.81,.105),('front',(0,-1,0),3.12,.31),('back',(0,1,0),3.12,.31),('left',(1,0,0),3.12,.31),('closeup',(.61,-1,.55),3.36,.135)]:
    if view=='34':wearer()
    arm=bpy.data.objects['NearArm']
    raised=view in ('34','left')
    arm.rotation_euler.y=1.57 if raised else 0
    arm.location=pt(2.12 if raised else 1.525,0,1.15 if raised else 0)
    if view=='closeup':
        for o in sc.objects:
            if o.type=='MESH' and o not in objects:o.hide_render=True
    target=pt(0,0,z)
    cam.location=target+Vector(vec)*2
    cam.data.ortho_scale=span*.28
    aim(cam,target)
    sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
    bpy.ops.render.render(write_still=True)



