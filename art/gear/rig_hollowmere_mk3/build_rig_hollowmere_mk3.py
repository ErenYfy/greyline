"""Blender 5.3 -b -t 8 -P build_rig_hollowmere_mk3.py"""
import bpy,bmesh,json,sys
import numpy as np
from pathlib import Path
from math import pi,cos,sin
from mathutils import Vector
root=Path(__file__).parent
item='rig_hollowmere_mk3'
for sub in ['textures_pbr','previews']:(root/sub).mkdir(exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
groups={}
tiles=[]
def tile(w,h,k):
    tiles.append((w,h,k))
    return len(tiles)-1

# X, forward, height relative to the centre of the two torso blocks.
# Sweep a chamfered section with a continuous fabric strip and two cut ends.
def sew(k,path,w,d,r,axis=(1,0,0),n=1):
    verts,faces,charts=groups.setdefault(k,([],[],[]))
    P=np.array([p[:3] for p in path],float)
    lengths=np.r_[0,np.cumsum(np.linalg.norm(np.diff(P,axis=0),axis=1))]
    a=np.array(axis)
    profiles=[]
    start=len(verts)
    for i,p in enumerate(P):
        b=np.cross(P[min(i+1,len(P)-1)]-P[max(0,i-1)],a)
        b=b/np.linalg.norm(b)
        W,D=(path[i][3:] or (w,d))
        R=min(r,W*.45,D*.45)
        q=np.array([(sx*(W/2-R)+R*cos((j+t/n)*pi/2),sy*(D/2-R)+R*sin((j+t/n)*pi/2))
            for j,(sx,sy) in enumerate([(1,1),(-1,1),(-1,-1),(1,-1)]) for t in range(n+1)])
        profiles.append(q)
        verts.extend(tuple(p+x*a+y*b) for x,y in q)
    m=len(q)
    def face(ids,uv,T):
        faces.append(tuple(start+j for j in ids))
        charts.append((T,uv))
    for i in [0,len(P)-1]:
        q=profiles[i]
        T=tile(*np.ptp(q,axis=0),k)
        idx=list(range(m))
        if not i:idx.reverse()
        face([i*m+j for j in idx],(q-q.min(0))[idx],T)
    q=max(profiles,key=lambda q:np.ptp(q,axis=0).sum())
    U=np.r_[0,np.cumsum(np.linalg.norm(np.roll(q,-1,axis=0)-q,axis=1))]
    for lo,hi in [(0,m//2),(m//2,m)]:
        T=tile(U[hi]-U[lo],lengths[-1],k)
        for i in range(len(P)-1):
            for j in range(lo,hi):
                l=i*m+j
                h=i*m+(j+1)%m
                u,v=U[j:j+2]-U[lo]
                y,z=lengths[i:i+2]
                face([l,h,h+m,l+m],[(u,y),(v,y),(v,z),(u,z)],T)

C,W,F,L,B,Z,M,E='Cordura Webbing Flaps Loop Hardware Zips Sliders Binding'.split()
def box(k,x,y,z,w,d,h,r=.006,n=1):
    t=min(r,h*.32,d*.39,w*.34)
    sew(k,[(x,y,z-h/2,w-t*1.25,d-t*1.25),(x,y,z-h/2+t),
           (x,y,z+h/2-t),(x,y,z+h/2,w-t*1.25,d-t*1.25)],w,d,r,n=n)
def strip(k,x,y,z,w,d,h):
    sew(k,[(x,y,z-h/2),(x,y,z+h/2)],w,d,.003)
def run(k,x,path,w,d,r=.004):
    sew(k,[(x,*p) for p in path],w,d,r)
def slider(x,y,z):
    box(M,x,y,z,.044,.035,.067,.008)
    run(M,x,[(y+.015,z+.015),(y+.04,z),(y+.042,z-.055)],.021,.012)
    run(E,x,[(y+.04,z-.043),(y+.049,z-.115),(y+.046,z-.154)],.013,.013)
    strip(Z,x,y+.047,z-.149,.021,.022,.042)

# Front bib and bound wing edges
box(C,0,.554,-.403,2.035,.076,1.14,.033,2)
for z in [.144,-.945]:box(E,0,.584,z,2.02,.035,.041)
for s in [-1,1]:
    x=.735*s
    for j in range(4):
        z=.018-j*.258
        box(W,s*.773,.607,z,.433,.039,.135,.009)
        for u in [.625,.885]:strip(E,u*s,.627,z,.008,.005,.124)
    # Padded H strap over the shoulder and rear adjustment tail
    run(C,x,[(.554,.219),(.554,.96),(.553,1.014),(.52,1.049),(.463,1.055),
             (-.463,1.055),(-.52,1.049),(-.554,1.012),(-.554,.951),(-.554,-.09)],.259,.067,.014)
    for z in [.87,.737,.276]:
        box(W,x,.59,z,.272,.037,.122)
    strip(W,x,.562,.182,.145,.05,.255)
    box(B,x,.615,.354,.146,.048,.161,.017)
    for u in [-1,1]:
        strip(B,x+u*.068,.615,.453,.023,.043,.082)
        box(E,x+u*.064,.63,.363,.022,.032,.066)
    box(B,x,.615,.492,.151,.044,.026)
    run(W,x,[(.593,.642),(.62,.532),(.648,.485),(.646,.447)],.111,.025)
    box(W,x,.628,.255,.267,.04,.109)
    strip(W,x,-.561,-.28,.144,.052,.636)
    for z in [.534,.405,.002,-.133]:
        box(W,x,-.595,z,.27 if z>0 else .17,.033,.098)
    box(B,x,-.602,-.234,.184,.04,.113,.012)
    strip(W,x,-.626,-.308,.125,.02,.218)
    # Rounded utility bag and satellite pocket
    for outer in [False,True]:
        u,w,h,top,d=(1.267,.212,.612,-.357,.311) if outer else (1.031,.333,1.135,.145,.358)
        u*=s
        y=.523+d/2
        f=y+d/2
        low=top-h
        sew(C,[(u,y,low,w*.72,d*.72),(u,y,low+.046,w*.955,d*.95),
               (u,y,low+.116),(u,y,top-.161),(u,y,top-.081,w*.963,d-.037),
               (u,y,top-.024,w*.839,d-.121),(u,y,top,w*.62,d-.213)],w,d,.057,n=3)
        run(Z,u,[(f+.002,low+h*.33),(f+.008,top-.163),(f-.011,top-.08),
                 (f-.054,top-.02),(y+.046,top+.006),(y-.045,top+.006),
                 (.58,top-.02),(.54,top-.08),(.528,top-.164)],.047,.019)
        slider(u,f-.037,top-.038)
        if not outer:
            # Keeper at the outside shoulder of the tall utility bag
            run(W,u+s*.106,[(.555,top-.223),(.554,top-.076),(.596,top-.026),
                             (.667,top-.002),(.749,top-.019)],.073,.024)
            strip(W,u+s*.165,.678,top-.228,.023,.079,.253)
            box(B,u+s*.168,.678,top-.127,.034,.105,.087,.009)
            for dz in [.094,.158]:
                strip(B,u+s*.19,.678,top-dz,.013,.112,.017)
            for z in [-.586,-.79]:
                box(W,u,f+.008,z,.304,.044,.118,.012)
            box(E,u,f+.008,-.501,.31,.043,.043,.01)
            strip(W,u,f-.001,-.687,.298,.012,.359)
# Rear yoke and lumbar pad
box(C,0,-.55,.47,1.41,.061,.234,.023)
for z in [.393,.549]:box(W,0,-.589,z,1.24,.023,.061)
box(C,0,-.558,-.652,1.89,.082,.406,.036,2)
for z in [-.54,-.728]:
    for j in range(7):
        box(W,j*.25-.75,-.604,z,.249,.031,.113,.006)
# Triple cells with folded tapered lids
for i in [-1,0,1]:
    x=i*.394
    sew(C,[(x,.74,-.729,.302,.179),(x,.74,-.699,.36,.241),
           (x,.74,-.629),(x,.74,-.226),(x,.74,.024,.371,.244)],.382,.266,.046,n=2)
    box(B,x,.746,.089,.323,.199,.178,.019)
    box(E,x,.74,.001,.387,.272,.039,.016)
    run(F,x,[(.591,-.019,.351,.029),(.591,.16),(.621,.204),(.82,.204),
             (.883,.186),(.904,.111),(.906,-.163,.353,.03),
             (.898,-.572,.308,.031),(.892,-.637,.296,.024)],.367,.03,.006)
box(L,0,.931,-.056,.337,.024,.254,.009)
# Low admin bag with zip under storm lip
sew(C,[(0,.739,-1.11,.825,.167),(0,.739,-1.086,.979,.217),
       (0,.739,-1.03),(0,.739,-.806),(0,.739,-.742,1.05,.24)],1.104,.282,.088,n=3)
box(Z,0,.881,-.83,1.007,.028,.052,.01)
box(C,0,.778,-.771,1.094,.265,.069,.032,2)
slider(-.467,.897,-.835)


# Shelf pack separate charts with edge dilation
N=1024
for density in range(225,50,-2):
    sizes=[(max(3,round(w*density))+6,max(3,round(h*density))+6) for w,h,k in tiles]
    shelves=[]
    layout={}
    height=0
    for i in sorted(range(len(tiles)),key=lambda i:-min(sizes[i])):
        w,h=sizes[i]
        a,b=max(w,h),min(w,h)
        for row in shelves:
            if row[0]+a<=N and row[2]>=b:break
        else:
            row=[0,height,b]
            height+=b
            shelves.append(row)
        if height>N or a>N:break
        layout[i]=(row[0],row[1],w,h)
        row[0]+=a
    else:break
assert len(layout)==len(tiles)
print('density',density,flush=True)
rng=np.random.default_rng(328)
X,Y,A,H,K=np.zeros((5,N,N),np.float32)
for t,(x,y,w,h) in layout.items():
    Wd,Ht,k=tiles[t]
    v,u=np.mgrid[:h,:w]
    def put(dst,val):
        if w<h:dst[y:y+w,x:x+h]=val.T
        else:dst[y:y+h,x:x+w]=val
    put(X,(u-2.5).clip(0,w-6)/(w-6)*Wd+rng.uniform(0,7))
    put(Y,(v-2.5).clip(0,h-6)/(h-6)*Ht+rng.uniform(0,7))
    put(A,(u-2.5)/(w-6)*Wd)
    put(H,(v-2.5)/(h-6)*Ht)
    put(K,np.full_like(u,list(groups).index(k)))
def mask(k):return K==list(groups).index(k)
def noise(s,ratio=1):
    lut=rng.normal(size=(512,512)).astype('f')
    u,v=X/s,Y/s*ratio
    i,j=u.astype(int),v.astype(int)
    a,b=u-i,v-j
    a,b=a*a*(3-2*a),b*b*(3-2*b)
    return ((1-a)*lut[i%512,j%512]+a*lut[(i+1)%512,j%512])*(1-b)+((1-a)*lut[i%512,(j+1)%512]+a*lut[(i+1)%512,(j+1)%512])*b
def field(s):
    s*=1.64
    return noise(s,2.2)+.49*noise(s*.46,2.03)+.23*noise(s*.193,1.5)+.1*noise(s*.085)
def blend(c,col,f):
    return c+(np.array(col)-c)*np.clip(f,0,1)[...,None]
base=field(.199)
rgb=blend(np.array([100,77,61]),[152,148,104],base*.61+.42)
g=field(.158)
rgb=blend(rgb,blend(np.array([72,86,57]),[122,128,83],noise(.236)*.59+.47),g*10-3)
rgb=blend(rgb,[153,143,109],field(.104)*10-8)
rgb=blend(rgb,[55,42,45],field(.074)*10-12.15)
rgb=blend(rgb,[199,194,163],field(.052)*9-13.2)
grain=rng.normal(size=X.shape)
weave=np.sin(2.55*density*A)*np.sin(2.81*density*H)
rough=.81+grain*.035
relief=weave*.089+grain*.063
rgb+=((weave*6+grain*5)+mask(W)*9*np.sin(A*density*2.35))[...,None]
relief+=mask(W)*.19*np.sin(A*density*2.35)
rgb[mask(L)]=rgb[mask(L)]*.58+np.array([111,94,69])*.42+grain[mask(L),None]*8
relief+=mask(L)*grain*.22
for k,col,r in [(B,[105,94,66],.48),(M,[53,47,40],.39),(E,[84,67,48],.75),(Z,[137,101,70],.68)]:
    m=mask(k)
    rgb[m]=col+grain[m,None]*3
    rough[m]=r+grain[m]*.02
    relief[m]*=.25
for t,(x,y,w,h) in layout.items():
    a,b,k=tiles[t]
    if k not in (F,L,W,Z):continue
    ix=np.s_[y:y+min(h,w),x:x+max(h,w)]
    u,v=A[ix],H[ix]
    if k==Z:
        edge=abs(v-b/2) if a>b else abs(u-.0235)
        teeth=np.sin((u if a>b else v)*465)
        rgb[ix][edge<.009]*=(.68+teeth[edge<.009,None]*.19)
        relief[ix]+=np.where(edge<.009,.35*teeth,.0)
    else:
        edge=np.minimum(u,a/2-u) if k!=L or a>.35 else np.minimum(u,a-u)
        if k==W:edge=np.minimum(v,b-v)
        if k==L:edge=np.minimum(edge,np.minimum(v,b-v))
        thread=(abs(edge-.013)<.0038)&(np.sin((u+v)*325)>-.43)
        rgb[ix][thread]=rgb[ix][thread]*.57+[76,65,46]
        relief[ix]+=thread*.31
dy,dx=np.gradient(relief)
normal=np.stack([-dx,-dy,np.ones_like(dx)],2)
normal=.5+.5*normal/np.linalg.norm(normal,axis=2,keepdims=True)
paths={}
for name,arr in [('BaseColor',rgb/255),('Metalness',mask(M)*.81),('Roughness',rough),('Normal',normal)]:
    path='textures_pbr/'+item+'_'+name+'.png'
    paths[name]=path
    im=bpy.data.images.new(name,N,N,alpha=False)
    im.colorspace_settings.name='Non-Color'
    buf=np.ones((N,N,4),'f')
    buf[:,:,:3]=arr if arr.ndim==3 else arr[:,:,None]
    im.pixels.foreach_set(buf.clip(0,1).ravel())
    im.filepath_raw=str(root/path)
    im.file_format='PNG'
    im.save()

rig=dict(item=item,units='m',studM=.28,axes='roblox: +X character right, +Y up, +Z back (front -Z)',bodyCentres={'UpperTorso':[0,0,0]},meshes={})
objects=[]
for k,(verts,faces,charts) in groups.items():
    name='UpperTorso_'+k
    mesh=bpy.data.meshes.new(name)
    mesh.from_pydata([(.28*x,-.28*y,.28*(z-.2)) for x,y,z in verts],[],faces)
    layer=mesh.uv_layers.new()
    for poly,(t,uv) in zip(mesh.polygons,charts):
        x,y,w,h=layout[t]
        a,b,_=tiles[t]
        for j,(u,v) in zip(poly.loop_indices,uv):
            p,q=3+u/a*(w-6),3+v/b*(h-6)
            layer.data[j].uv=((x+p)/N,(y+q)/N) if w>=h else ((x+q)/N,(y+p)/N)
    bm=bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.triangulate(bm,faces=list(bm.faces))
    for e in bm.edges:e.smooth=e.calc_face_angle()<1.25
    for f in bm.faces:f.smooth=True
    bm.to_mesh(mesh)
    bm.free()
    ob=bpy.data.objects.new(name,mesh)
    bpy.context.collection.objects.link(ob)
    objects.append(ob)
    ob.select_set(True)
    bpy.context.view_layer.objects.active=ob
    mod=ob.modifiers.new('Face weighting','WEIGHTED_NORMAL')
    mod.keep_sharp=True
    bpy.ops.object.modifier_apply(modifier=mod.name)
    mat=bpy.data.materials.new(k)
    mat.use_nodes=True
    mesh.materials.append(mat)
    xyz=np.array([(v.co.x,v.co.z,v.co.y) for v in mesh.vertices])
    rig['meshes'][name]=dict(part='UpperTorso',min=xyz.min(0).tolist(),max=xyz.max(0).tolist(),tris=len(mesh.polygons))
print([(k,v['tris']) for k,v in rig['meshes'].items()],flush=True)
for name,data in [('pbr',{o.name:paths for o in objects}),('rig',rig)]:
    (root/(name+'.json')).write_text(json.dumps(data,indent=2))
bpy.ops.export_scene.fbx(filepath=str(root/(item+'.fbx')),use_selection=True,apply_unit_scale=True,apply_scale_options='FBX_SCALE_ALL',axis_forward='-Z',axis_up='Y',bake_space_transform=True,bake_anim=False)


for name,path in paths.items():
    img=bpy.data.images.load(str(root/path))
    if name!='BaseColor':img.colorspace_settings.name='Non-Color'
    for ob in objects:
        tree=ob.active_material.node_tree
        bs=tree.nodes.get('Principled BSDF')
        tex=tree.nodes.new('ShaderNodeTexImage')
        tex.image=img
        out=tex.outputs[0]
        if name=='Normal':
            node=tree.nodes.new('ShaderNodeNormalMap')
            tree.links.new(out,node.inputs['Color'])
            out=node.outputs[0]
        tree.links.new(out,bs.inputs[{'BaseColor':'Base Color','Metalness':'Metallic'}.get(name,name)])
sc=bpy.context.scene
sc.world=bpy.data.worlds.new('Studio')
sc.world.color=(.24,.26,.29)
sc.render.engine='CYCLES'
sc.cycles.samples=4 if 'draft' in sys.argv else 10
sc.cycles.max_bounces=3
sc.cycles.use_denoising=True
sc.view_settings.exposure=-1.49
sc.render.resolution_x=sc.render.resolution_y=640 if 'draft' in sys.argv else 900
sc.render.resolution_percentage=100
def aim(o,t):
    o.rotation_euler=(Vector(t)-o.location).to_track_quat('-Z','Y').to_euler()
for pos,power,r in [((-.65,-.85,1.3),48,.95),((1,-.4,.6),22,.72),((.15,1,1.03),58,.65),((0,-.8,.06),11,.55)]:
    bpy.ops.object.light_add(type='AREA',location=pos)
    l=bpy.context.object
    l.data.energy=power
    l.data.shape='DISK'
    l.data.size=r
    aim(l,(0,0,0))
def point(x,y,z):return Vector((x,-y,z-.2))*.28
def block(x,y,z,w,d,h,r,color):
    bpy.ops.mesh.primitive_cube_add(size=1,location=point(x,y,z))
    o=bpy.context.object
    o.dimensions=Vector((w,d,h))*.28
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    m=o.modifiers.new('Round','BEVEL')
    m.width=r*.28
    m.segments=8
    o.modifiers.new('Normals','WEIGHTED_NORMAL')
    mat=bpy.data.materials.new('Stand-in')
    mat.use_nodes=True
    mat.node_tree.nodes.get('Principled BSDF').inputs['Base Color'].default_value=(*color,1)
    o.data.materials.append(mat)
def body():
    shirt=(.116,.147,.122)
    ink=(.035,.021,.015)
    block(0,0,0,2,1,2,.075,shirt)
    block(0,0,1.6,1.2,1.2,1.2,.19,(.86,.57,.41))
    for s in [-1,1]:
        block(s*1.5,0,0,1,1,2,.093,shirt)
        block(s*.22,.6,1.57,.074,.019,.098,.009,ink)
        block(s*.22,.6,1.718,.202,.019,.022,.006,ink)
    block(0,.6,1.317,.25,.016,.027,.006,ink)
bpy.ops.object.camera_add()
cam=sc.camera=bpy.context.object
cam.data.type='ORTHO'
for view,vec,target,size in [('closeup',(.52,-1,.33),(0,.22,-.045),3.12),
    ('34',(.49,-1,.313),(0,.594,-.028),2.81),('front',(0,-1,0),(0,0,.209),3.31),
    ('left',(1,0,0),(0,.13,.215),3.31),('back',(0,1,0),(0,0,.209),3.31)]:
    if view=='34':body()
    if 'draft' in sys.argv and view!='34':continue
    t=point(*target)
    cam.data.type='PERSP' if view=='34' else 'ORTHO'
    cam.data.lens=91
    cam.location=t+Vector(vec).normalized()*size*.70778
    cam.data.ortho_scale=size*.28
    aim(cam,t)
    sc.render.filepath=str(root/'previews'/('preview_'+view+'.png'))
    bpy.ops.render.render(write_still=True)




# FBX round trip. Test every UV triangle pair whose bounding boxes meet.
bpy.ops.object.select_all(action='SELECT')
bpy.ops.object.delete()
bpy.ops.import_scene.fbx(filepath=str(root/(item+'.fbx')),bake_space_transform=True)
uvs=[]
tri=[]
counts={}
for o in bpy.context.selected_objects:
    assert np.allclose(o.matrix_world,np.eye(4),atol=1e-5),o.matrix_world
    m=o.data
    assert len(m.uv_layers)==1
    counts[o.name]=len(m.polygons)
    assert counts[o.name]==rig['meshes'][o.name]['tris']
    V=np.array([v.co[:] for v in m.vertices])
    assert np.allclose(V.min(0)[[0,2,1]],rig['meshes'][o.name]['min'],atol=1e-6)
    for p in m.polygons:
        tri.append(V[list(p.vertices)])
        uvs.append([m.uv_layers.active.data[j].uv[:] for j in p.loop_indices])
T=np.array(tri)/.28+[0,0,.2]
U=np.array(uvs)
assert U.min()>=0 and U.max()<=1 and len(T)<15000
lo,hi=U.min(1),U.max(1)
order=lo[:,0].argsort()
pairs=[]
active=[]
for i in order:
    active=[j for j in active if hi[j,0]>lo[i,0]]
    pairs.extend((i,j) for j in active if hi[j,1]>lo[i,1] and hi[i,1]>lo[j,1])
    active.append(i)
p,q=U[np.array(pairs).T]
def separated(a,b):
    e=np.roll(a,1,1)-a
    normals=np.stack([-e[:,:,1],e[:,:,0]],2)
    x=a@normals.transpose(0,2,1)
    y=b@normals.transpose(0,2,1)
    return ((x.max(1)<=y.min(1)+1e-13)|(y.max(1)<=x.min(1)+1e-13)).any(1)
hits=(~(separated(p,q)|separated(q,p))).sum()
print('overlap',hits,flush=True)
assert not hits
def gap(center,half):
    v=T-center
    return np.maximum(v.min(1)-half,-v.max(1)-half).max(1).min()
torso=gap([0,0,0],[1,.5,1])
arms=min(gap([s*1.5,0,0],[.5,.5,1]) for s in [-1,1])
head=gap([0,0,1.6],[.6]*3)
print('clearance',torso,arms,head,flush=True)
assert min(torso,arms,head)>0
w,d,h=np.ptp(T.reshape(-1,3),axis=0)
(root/'CHECKS.md').write_text(f"""# Hollowmere MK-3 Rig | FBX readback

Neutral pose, dimensions in studs at 0.28 m per stud.

| Measurement | Studs |
|---|---:|
| Width | {w:.4f} |
| Height including harness | {h:.4f} |
| Depth | {d:.4f} |
| Extension per side | {w/2-1:.4f} |
| Below waist | {-1-T[:,:,2].min():.4f} |
| Torso clearance | {torso:.5f} |
| Arm clearance | {arms:.5f} |
| Head clearance | {head:.5f} |

Zero body intersections. Clearances are conservative minimum separating distances from triangle bounds to full square-edged proxy boxes before rounding. Torso 2 x 2 x 1, each arm 1 x 2 x 1, head 1.2 cube.

| Mesh | Triangles |
|---|---:|
"""+''.join(f'| {k} | {v} |\n' for k,v in sorted(counts.items()))+f"""| **Total** | **{len(T)}** |

Identity transforms and one UV set per mesh on import with axis conversion baked. All charts within [0,1]. {hits} positive-area overlaps across the shared atlas by triangle separating-axis test. Four 1024 x 1024 PNGs.
""")


