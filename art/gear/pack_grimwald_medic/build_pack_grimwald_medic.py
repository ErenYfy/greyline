"""Grimwald Medic Assault Pack. Blender 5.3, stud design coordinates."""
from pathlib import Path
from math import sin, cos, pi
import bpy, bmesh, json
import numpy as np
from mathutils import Vector

root=Path(__file__).resolve().parent
key=root.name
bpy.ops.wm.read_factory_settings(use_empty=True)
sc=bpy.context.scene
groups={}
charts=[]
def chart(w,h,kind,density=1):
    charts.append((w*density,h*density,kind))
    return len(charts)-1

def rounded(w,h,r,n):
    return np.array([(sx*(w/2-r)+r*cos(a),sy*(h/2-r)+r*sin(a))
        for k,(sx,sy) in enumerate([(1,1),(-1,1),(-1,-1),(1,-1)])
        for a in np.linspace(k*pi/2,(k+1)*pi/2,n+1)])

def loft(group,kind,rings,axes=(0,2,1),density=1,side=None):
    verts,faces,uvs=groups.setdefault(group,([],[],[]))
    base=len(verts)
    rings=np.array(rings)
    count,n,_=rings.shape
    verts.extend(rings.reshape(-1,3)[:,np.argsort(axes)])
    def face(ids,c,uv):
        faces.append([base+i for i in ids])
        uvs.append((c,uv))
    for j in [0,count-1]:
        p=rings[j][:,np.argsort(-np.ptp(rings[j],axis=0))[:2]] if side==kind else rings[j,:,:2]
        size=np.ptp(p,axis=0)
        face([j*n+i for i in range(n)],chart(*size,kind,density),(p-p.min(0))/size)
    u=np.r_[0,np.cumsum(np.linalg.norm(rings[count//2]-np.roll(rings[count//2],-1,axis=0),axis=1))]
    v=np.r_[0,np.cumsum(np.linalg.norm(np.diff(rings,axis=0),axis=2).mean(1))]
    c=chart(u[-1],v[-1],side or kind,density)
    u/=u[-1]
    v/=v[-1]
    for j in range(count-1):
        for i in range(n):
            a=j*n+i
            b=j*n+(i+1)%n
            face([a,b,b+n,a+n],c,[(u[i],v[j]),(u[i+1],v[j]),(u[i+1],v[j+1]),(u[i],v[j+1])])

def box(group,kind,pos,size,r=.008,b=.003,n=2,axes=(0,2,1),density=.75,side=None):
    x,z,y=np.array(pos)[list(axes)]
    w,h,d=np.array(size)[list(axes)]
    r=min(r,.46*w,.46*h)
    b=min(b,d*.49,r*.95)
    rings=[]
    for s in [-1,1]:
        for t in ([pi/2,pi/4,0] if s<0 else [0,pi/4,pi/2]):
            f=b*(1-cos(t))
            p=rounded(w-2*f,h-2*f,r-f,n)+[x,z]
            rings.append(np.c_[p,np.full(len(p),y+s*(d/2-b+b*sin(t)))])
    loft(group,kind,rings,axes,density,side)

# Clamshell, zip tape, teeth, bound lip and the two halves of the lower pod
for y,d,w,h,z,r,b,k in [
 (.686,.344,1.178,1.47,.247,.213,.064,'camo'),
 (.857,.048,1.167,1.455,.247,.209,.017,'dark'),
 (.86,.013,1.183,1.471,.247,.215,.005,'teeth'),
 (.896,.048,1.197,1.484,.247,.218,.019,'binding'),
 (.979,.169,1.187,1.475,.247,.214,.068,'camo'),
 (.779,.516,1.18,.427,-.697,.127,.078,'camo')]:
    box('Cordura',k,(0,y,z),(w,d,h),r,b,6,density=1.48 if y==.979 else .85)
for z,h,w,d,k in [(-.535,.224,1.201,.533,'camo'),(-.649,.032,1.18,.515,'dark'),(-.649,.012,1.19,.527,'teeth')]:
    box('Cordura',k,(0,.785,z),(w,d,h),.142,.035,5,(0,1,2),1)
# Sewn PALS strips with slight slack between bar tacks
for z in [.824,.593,.409,.225]:
    rings=[]
    for i in range(25):
        x=(i/24-.5)*.787
        p=rounded(.016,.097,.005,1)+[1.069+.004*sin(i*pi/4)**2,z]
        rings.append(np.c_[p,np.full(len(p),x)])
    loft('Webbing','tan',rings,(1,2,0),1.6,'pals')
box('Loop','edge',(0,1.073,-.147),(.309,.024,.223),.014,.006,density=1.6)
box('Loop','pile',(0,1.087,-.147),(.286,.012,.20),.009,.004,density=2)
def web(pos,size,k='tan',axes=(0,2,1)):
    box('Webbing',k,pos,size,.006,.003,1,axes,1)
def plastic(pos,size,k='plastic'):
    box('Buckles',k,pos,size,.009,.005,2)
def belt(path,width,thick,kind='strap',den=1):
    rings=[]
    for x,y,z,ny,nz in path:
        p=rounded(width,thick,min(thick*.32,.006),1)
        rings.append(np.array([(x+a,y+ny*b,z+nz*b) for a,b in p]))
    loft('Webbing',kind,rings,(0,1,2),den,kind)
for s in [-1,1]:
    for z in [.74,.56,.38,.20,.02,-.16,-.34]:
        web((s*.595,.706,z),(.029,.232,.091),'tan',(1,2,0))
    x=s*.336
    belt([(x,.702,-.891,0,-1),(x,.938,-.92,0,-1),(x,1.007,-.901,.57,-.82),
          (x,1.041,-.853,.94,-.34),(x,1.054,-.791,1,0),(x,1.077,-.63,1,0)],.093,.018)
    belt([(x,.966,-.423,0,1),(x,1.035,-.44,.45,.89),(x,1.067,-.47,.94,.33),(x,1.078,-.54,1,0)],.093,.018)
    def buckle(x,y,z):
        plastic((x,y,z),(.112,.04,.109))
        plastic((x,y+.018,z),(.082,.017,.104),'cap')
        for t in [-1,1]:
            plastic((x+t*.053,y+.005,z+.008),(.021,.029,.052),'dark')
            plastic((x+t*.053,y+.016,z+.008),(.016,.03,.037),'cap')
            plastic((x,y,z+t*.083),(.111,.032,.018))
            for a in [-1,1]:
                plastic((x+a*.049,y,z+t*.062),(.015,.028,.04))
    buckle(x,1.085,-.56)
    # Shoulder pads curve out from narrow rear anchors, then lie flat on chest
    belt([(s*a,y,z,ny,nz) for a,y,z,ny,nz in [
        (.46,.548,.68,1,0),(.72,.547,.935,1,0),(.73,.542,1.029,.71,.71),
        (.736,.479,1.04,0,1),(.746,-.47,1.04,0,1),(.746,-.548,1.032,-.707,.707),
        (.743,-.541,.474,-1,0),(.69,-.541,.21,-1,0),(.648,-.541,.04,-1,0)]],.205,.052,'camo',.92)
    for z in [.77,.36]:
        web((s*(.746 if z>.5 else .72),-.574,z),(.21,.02,.059),'strap')
    x=s*.65
    belt([(x,-.554,.17,-1,0),(x,-.533,-.96,-1,0),(x,-.525,-1.024,-.707,-.707),
        (x,-.46,-1.032,0,-1),(s*.45,.463,-1.032,0,-1),(s*.425,.53,-1.025,.707,-.707),
        (s*.41,.552,-.957,1,0),(s*.396,.564,-.799,1,0)] ,.105,.023)
    for z in [.095,.025,-.045]:
        plastic((x,-.576,z),(.154,.036,.023))
    for t in [-1,1]:
        plastic((x+t*.068,-.575,.025),(.021,.037,.146))
    web((x,-.59,-.106),(.104,.015,.236),'strap')
    # zipper sliders and pull tabs
    plastic((s*.189,.86,.993),(.078,.05,.03),'dark')
    web((s*.246,.856,1.006),(.107,.027,.014),'strap')

# Disjoint padded rectangles. Rotate long strips onto horizontal shelves.
N=1024
def pack(scale):
    slots={}
    shelves=[]
    for i,(w,h,k) in sorted(enumerate(charts),key=lambda q:-min(q[1][:2])):
        a,b=[max(3,round(t*scale))+6 for t in (max(w,h),min(w,h))]
        if a>N:return
        for row in shelves:
            if row[0]+a<=N and row[2]>=b:break
        else:
            y=sum(t[2] for t in shelves)
            if y+b>N:return
            row=[0,y,b]
            shelves.append(row)
        slots[i]=(row[0],row[1],a,b,h>w)
        row[0]+=a
    return slots
for scale in range(260,50,-1):
    slots=pack(scale)
    if slots:break
print('scale',scale,flush=True)
rng=np.random.default_rng(515)
atlas=np.zeros((N,N,8))
atlas[:,:,3:6]=(.5,.5,1)
palette=dict(tan='a09068',strap='887856',pals='a09068',edge='6c5e40',pile='998662',
             plastic='776748',cap='918260',dark='40392d',binding='827458',teeth='67583e')
def rgb(s):return np.array(list(bytes.fromhex(s)),float)
for i,(l,b,w,h,rot) in slots.items():
    W,H,k=charts[i]
    y,x=np.indices((h,w))
    u,v=(y,x) if rot else (x,y)
    grain=rng.normal(size=x.shape)
    weave=np.cos(2.8*u)*np.cos(2.1*v)+.45*np.cos(2.8*u)
    bump=grain*.043+weave*.052
    rough=.83
    if k=='camo':
        def field(size):
            f=0
            for m,amp in [(1,1),(.48,.54),(.22,.31),(.10,.18),(.05,.085)]:
                X=x/(size*m*(1.68 if rot else .91))
                Y=y/(size*m*(.91 if rot else 1.68))
                a=X.astype(int)
                c=Y.astype(int)
                t=X-a
                q=Y-c
                z=rng.normal(size=(c.max()+2,a.max()+2))
                f+=amp*((1-q)*(z[c,a]*(1-t)+z[c,a+1]*t)+q*(z[c+1,a]*(1-t)+z[c+1,a+1]*t))
            return f
        size=scale*(1.48 if W>1.5 else 1)*.111
        f=field(size*1.65)
        g=field(size*.89)
        j=field(size*.48)
        col=np.where((f>0)[...,None],rgb('797d52'),rgb('87765e'))
        for mask,s in [(g>.34,'526044'),(g<-.67,'665042'),(j>1.31,'403333'),(j<-1.37,'d0c5a5')]:
            col=np.where(mask[...,None],rgb(s),col)
        col+=np.clip(8*f,-16,16)[...,None]
    else:
        col=np.broadcast_to(rgb(palette[k]),x.shape+(3,)).copy()
    if k in ('plastic','cap','dark'):
        rough=.54
        weave*=0
        grain*=.4
        bump=grain*.04
    if k=='pile':
        bump=grain*.14
        grain*=2
    if k in ('pals','tan','strap','pile','binding','camo'):
        dist=np.minimum.reduce([x-3,y-3,w-4-x,h-4-y])
        stitch=(dist==2)&((x+y)%5<3)
        if k=='pals':
            # long axis follows vertical chart coordinate
            t=(v-3)/(v.max()-6)*6
            stitch=(np.abs(t-np.round(t))<.035)&(u%3!=0)
            col+=((np.cos(v*2.7)*10)-32*stitch)[...,None]
        bump+=stitch*.12
        col+=np.where(stitch,25,np.where(dist==1,-12,0))[...,None]
    if k=='teeth':
        bump+=.17*np.sin(u*2)
        col+=(np.sin(u*2)*22)[...,None]
    dy,dx=np.gradient(bump)
    normal=np.stack([-dx,-dy,np.ones_like(x)],2)
    normal/=np.linalg.norm(normal,axis=2,keepdims=True)
    a=atlas[b:b+h,l:l+w]
    a[:,:,:3]=(col+(grain*5+weave*5)[...,None])/255
    a[:,:,3:6]=normal*.5+.5
    a[:,:,6]=rough+grain*.035
paths={}
images={}
(root/'textures_pbr').mkdir(exist_ok=True)
for name,data in zip(['BaseColor','Normal','Roughness','Metalness'],[atlas[:,:,:3],atlas[:,:,3:6],atlas[:,:,6:7],atlas[:,:,7:]]):
    im=bpy.data.images.new(name,N,N,alpha=False)
    im.colorspace_settings.name='Non-Color'
    arr=np.ones((N,N,4),np.float32)
    arr[:,:,:3]=np.clip(data,0,1)
    im.pixels.foreach_set(arr.ravel())
    paths[name]=f'textures_pbr/{key}_{name}.png'
    im.filepath_raw=str(root/paths[name])
    im.file_format='PNG'
    im.save()
    images[name]=bpy.data.images.load(im.filepath_raw)
    if name!='BaseColor':images[name].colorspace_settings.name='Non-Color'
rig=dict(item=key,units='m',studM=.28,axes='roblox: +X character right, +Y up, +Z back (front -Z)',bodyCentres={'UpperTorso':[0,0,0]},meshes={})
obs=[]
tris=[]
for group,(verts,faces,uvs) in groups.items():
    name='UpperTorso_'+group
    me=bpy.data.meshes.new(name)
    me.from_pydata((np.array(verts)-[0,0,.2])*.28,[],faces)
    layer=me.uv_layers.new()
    for poly,(i,coords) in zip(me.polygons,uvs):
        l,b,w,h,rot=slots[i]
        for idx,(u,v) in zip(poly.loop_indices,coords):
            if rot:u,v=v,u
            layer.data[idx].uv=((l+3.5+u*(w-7))/N,(b+3.5+v*(h-7))/N)
    bm=bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    bmesh.ops.triangulate(bm,faces=list(bm.faces))
    for f in bm.faces:f.smooth=True
    for e in bm.edges:e.smooth=e.calc_face_angle(0)<1.02
    bm.to_mesh(me)
    bm.free()
    ob=bpy.data.objects.new(name,me)
    sc.collection.objects.link(ob)
    obs.append(ob)
    mat=bpy.data.materials.new(group)
    mat.use_nodes=True
    me.materials.append(mat)
    nodes=mat.node_tree.nodes
    link=mat.node_tree.links.new
    for k,target in zip(images,['Base Color','Normal','Roughness','Metallic']):
        tex=nodes.new('ShaderNodeTexImage')
        tex.image=images[k]
        pin=tex.outputs[0]
        if k=='Normal':
            nm=nodes.new('ShaderNodeNormalMap')
            link(pin,nm.inputs['Color'])
            pin=nm.outputs[0]
        link(pin,nodes['Principled BSDF'].inputs[target])
    p=np.array([v.co[:] for v in me.vertices])
    r=p[:,[0,2,1]]
    rig['meshes'][name]=dict(part='UpperTorso',min=r.min(0).tolist(),max=r.max(0).tolist(),tris=len(me.polygons))
    tris.extend(p[list(f.vertices)] for f in me.polygons)
    ob.select_set(True)
print(rig,flush=True)
(root/'rig.json').write_text(json.dumps(rig,indent=2))
(root/'pbr.json').write_text(json.dumps({o.name:paths for o in obs},indent=2))
bpy.ops.export_scene.fbx(filepath=str(root/(key+'.fbx')),use_selection=True,apply_scale_options='FBX_SCALE_UNITS',axis_forward='-Z',axis_up='Y',bake_anim=False,path_mode='STRIP')

T=np.array(tris)/.28+[0,0,.2]
def gap(center,half):
    return np.linalg.norm(np.maximum(0,np.maximum(T.min(1)-center-half,center-T.max(1)-half)),axis=1).min()
print('bounds',T.min((0,1)),T.max((0,1)),np.ptp(T.reshape(-1,3),0),'clearance',gap(np.zeros(3),[1,.5,1]),gap(np.array([0,0,1.6]),[.6]*3),flush=True)
# Verify exported UV topology across all material groups by triangle separating axes.
uv=np.array([[o.data.uv_layers.active.data[j].uv[:] for j in p.loop_indices]
    for o in obs for p in o.data.polygons])
lo=uv.min(1)
hi=uv.max(1)
assert np.isfinite(uv).all() and lo.min()>0 and hi.max()<1 and len(T)<15000
edges=np.roll(uv,1,1)-uv
normals=edges[:,:,::-1]*[1,-1]
assert np.linalg.norm(normals,axis=2).min()>0
normals/=np.linalg.norm(normals,axis=2,keepdims=True)
hits=0
for i in range(len(uv)):
    idx=np.flatnonzero(((lo[i+1:]<hi[i])&(hi[i+1:]>lo[i])).all(1))+i+1
    if not len(idx):continue
    axes=np.concatenate([np.broadcast_to(normals[i],normals[idx].shape),normals[idx]],1)
    A=axes@uv[i].T
    B=axes@uv[idx].transpose(0,2,1)
    hits+=int(((A.max(2)>B.min(2)+1e-10)&(B.max(2)>A.min(2)+1e-10)).all(1).sum())
print('UV overlaps',hits,flush=True)
def block(pos,size,r,col):
    bpy.ops.mesh.primitive_cube_add(size=1,location=(np.array(pos)-[0,0,.2])*.28)
    ob=bpy.context.object
    ob.dimensions=np.array(size)*.28
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    m=ob.modifiers.new('Round','BEVEL')
    m.width=r*.28
    m.segments=10
    ob.modifiers.new('Normals','WEIGHTED_NORMAL')
    mat=bpy.data.materials.new('Stand-in')
    mat.use_nodes=True
    mat.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value=(*col,1)
    ob.data.materials.append(mat)
def aim(o,target):o.rotation_euler=(Vector(target)-o.location).to_track_quat('-Z','Y').to_euler()
sc.view_settings.exposure=-1.22
sc.render.engine='CYCLES'
sc.cycles.samples=10
sc.cycles.use_denoising=True
sc.cycles.max_bounces=3
sc.render.resolution_x=sc.render.resolution_y=800
sc.render.resolution_percentage=100
sc.world=bpy.data.worlds.new('Studio')
sc.world.color=(.24,.26,.29)
for pos,power,r in [((-.65,-.85,1.55),48,.95),((1,-.4,.85),22,.72),((.15,1,1.28),40,.65),((0,-.8,.31),11,.55),((.6,1.6,.1),15,1.2)]:
    bpy.ops.object.light_add(type='AREA',location=pos)
    lamp=bpy.context.object
    lamp.data.energy=power
    lamp.data.shape='DISK'
    lamp.data.size=r
    aim(lamp,(0,0,0))
bpy.ops.object.camera_add()
cam=sc.camera=bpy.context.object
cam.data.type='ORTHO'
(root/'previews').mkdir(exist_ok=True)
for view,vec,center,span in [('34',(.46,1,.182),(.046,.81,.005),2.36),('front',(0,-1,0),(0,0,.49),4.25),('left',(1,0,0),(0,.25,.54),3.58),('back',(0,1,0),(0,0,.49),4.25),('closeup',(.68,1,.39),(0,.27,0),2.82)]:
    if view=='34':
        for x in [0,-1.5,1.5]:block((x,0,0),(1 if x else 2,1,2),.08,(.075,.095,.068))
        block((0,0,1.6),(1.2,)*3,.21,(.86,.57,.41))
    if view=='closeup':
        for o in sc.objects:
            if o.type=='MESH' and o not in obs:o.hide_render=True
    target=Vector((np.array(center)-[0,0,.2])*.28)
    cam.location=target+Vector(vec)*2
    cam.data.ortho_scale=span*.28
    aim(cam,target)
    sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
    bpy.ops.render.render(write_still=True)

