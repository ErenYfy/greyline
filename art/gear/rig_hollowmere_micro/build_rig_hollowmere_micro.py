"""Run with Blender 5.3 -b -P build_rig_hollowmere_micro.py"""
import bpy,bmesh,json,math,sys
from pathlib import Path
import numpy as np
from mathutils import Vector
root=Path(__file__).parent.resolve()
name='rig_hollowmere_micro'
ref=root.parents[3]/'gear-refs'
tex=root/'textures_pbr'
prev=root/'previews'
for folder in (tex,prev):folder.mkdir(exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
sc=bpy.context.scene
groups={}
charts=[]
C,W,T,B,M,L,D='Cordura Webbing Binding Hardware Magazines Loop Label'.split()
# Coordinates are right on the picture, aft and down from shoulder level.
def solid(g,rings,kind=None):
    verts,faces=groups.setdefault(g,([],[]))
    n=len(rings[0])
    rows=[]
    for r in rings:
        rows.append(list(range(len(verts),len(verts)+n)))
        verts.extend(r)
    def chart(polys,k):
        items=[]
        for ids,uv in polys:
            faces.append(ids)
            items.append((ids,np.array(uv,float)))
        charts.append((k,items))
    def run(points):
        return np.r_[0,np.cumsum(np.linalg.norm(np.diff(points,axis=0),axis=1))]
    a=run(rings[0]+rings[0][:1])
    b=run(np.mean(rings,axis=1))
    # Each longitudinal strip uses a continuous unrolled distance.
    panels=[]
    for j in range(len(rows)-1):
        for i in range(n):
            h=(i+1)%n
            panels.append(([rows[j][i],rows[j][h],rows[j+1][h],rows[j+1][i]],
                [(a[i],b[j]),(a[i+1],b[j]),(a[i+1],b[j+1]),(a[i],b[j+1])]))
    chart(panels,kind or g)
    for j in (0,-1):
        r=np.array(rings[j])
        axes=np.sort(np.argsort(np.ptp(r,axis=0))[-2:])
        chart([(rows[j],r[:,axes])],kind or g)
def plate(g,x,y,d,w,h,t,r=.005,axis=1,angle=0,kind=None,poly=None):
    # Extrude a radiused outline along the selected thickness axis.
    u,v=[[1,2],[0,2],[0,1]][axis]
    p=np.array([x,y,d],float)
    if poly is None:
        r=min(r,w*.48,h*.48)
        poly=[]
        for i,(sx,sy) in enumerate([(1,1),(-1,1),(-1,-1),(1,-1)]):
            for f in (0,.5,1) if r else (0,):
                a=(i+f)*math.pi/2
                poly.append((sx*(w/2-r)+r*math.cos(a),sy*(h/2-r)+r*math.sin(a)))
    def point(a,b,c):
        q=p.copy()
        q[axis]+=c
        q[u]+=a*math.cos(angle)-b*math.sin(angle)
        q[v]+=a*math.sin(angle)+b*math.cos(angle)
        return tuple(q)
    solid(g,[[point(a,b,c) for a,b in poly] for c in (-t/2,t/2)],kind)
def band(g,path,width,t,axis=0,kind=None):
    rings=[]
    for x,y,d,ny,nz in path:
        p=np.array([x,y,d])
        u=np.eye(3)[axis]*width/2
        v=np.array([0,ny,nz] if axis==0 else [ny,nz,0])*t/2
        rings.append([tuple(p+a*u+b*v) for a,b in [(1,1),(-1,1),(-1,-1),(1,-1)]])
    solid(g,rings,kind)
# Padded yoke and short rear bridge
plate(C,0,.532,.35,1.22,.202,.036,.038)
plate(W,0,.554,.35,.85,.11,.015)
plate(C,0,.54,1.027,1.04,.22,.05,.04)
plate(W,0,.57,1.03,1,.136,.016)
for s in (-1,1):
    path=[(.405*s,-.534,1.19,-1,0),(.49*s,-.534,.59,-1,0),(.704*s,-.534,.070,-1,0)]
    for sy in (-1,1):
        for i in range(5):
            a=math.pi/2*(i/4 if sy<0 else 1-i/4)
            path.append((s*.732,sy*(.495+.039*math.cos(a)),.005-.039*math.sin(a),sy*math.cos(a),-math.sin(a)))
    path.extend([(.698*s,.534,.092,1,0),(.51*s,.534,.36,1,0),(.417*s,.534,1.24,1,0)])
    band(C,path,.222,.044)
    for side in (-1,1):
        band(T,[(x+.103*side,y+.021*ny,d+.021*nz,ny,nz) for x,y,d,ny,nz in path],.013,.009)
    for z in (.174,.835):
        slope=.411 if z<.4 else .142
        x=s*(.49+(.59-z)*slope)
        plate(W,x,-.562,z,.228,.134,.021,.005,angle=s*math.atan(slope),kind='Tan')
    plate(W,s*.484,-.568,.609,.113,.171,.025,angle=s*.145)
    plate(B,s*.476,-.58,.69,.156,.085,.033,.014,angle=s*.145)
    plate(W,s*.48,-.596,.657,.106,.075,.025,.014,angle=s*.145,kind='Tan')
    plate(W,s*.405,-.568,.948,.112,.19,.021,kind='Tan')
    plate(B,s*.42,-.58,.917,.145,.028,.026)
    # back keepers
    for z in (.39,.875):
        plate(W,s*(.51-(z-.36)*.122),.566,z,.232,.111,.023,angle=s*.12,kind='Tan')
    for z in (1.121,1.607):
        def strap(points,g=W,w=.131,t=.018):
            band(g,[(s*x,y,z,s*nx,ny) for x,y,nx,ny in points],w,t,2)
        strap([(.49,-.548,0,-1),(.917,-.548,0,-1),(1.015,-.521,.6,-.8),(1.016,-.475,1,0),(1.016,.474,1,0),(1.015,.521,.6,.8),(.923,.555,0,1),(.49,.555,0,1)])
        if z>1.3:strap([(.49,.555,0,1),(0,.555,0,1)])
        for k in (-1,1):
            plate(B,s*1.03,-.211+k*.048,z,.018,.165,.012,.006,0)
            plate(B,s*1.03,-.211,z+k*.075,.105,.015,.012,.004,0)
        # open buckle frames and contoured socket
        for c in (.608,.862):
            for k in (-1,1):
                plate(B,s*(c+k*.041),-.579,z,.019,.174,.046,.006)
                plate(B,s*c,-.579,z+k*.081,.094,.018,.046)
            plate(W,s*c,-.572,z,.056,.132,.029)
        outline=[(-.09,-.077),(-.065,-.077),(-.04,-.048),(.004,-.048),(.026,-.086),(.09,-.086),(.09,.086),(.026,.086),(.004,.048),(-.04,.048),(-.065,.077),(-.09,.077)]
        plate(B,s*.735,-.591,z,0,0,.054,poly=[(s*x,y) for x,y in outline])
        for k in (-1,1):plate(B,s*.714,-.588,z+k*.058,.066,.042,.044,.014)
# sewn double cell chassis
plate(C,0,-.54,1.35,1.131,.719,.049,.043)
plate(C,0,-.654,1.686,1.122,.224,.052,.025,2)
for y in (-.658,-.776):
    plate(C,0,y,1.367,1.112,.68,.028,.029)
    plate(T,0,y-.007,1.045,1.112,.041,.035,.01,kind='Dark')
for s in (-1,1):
    plate(C,s*.547,-.658,1.354,.244,.69,.033,.028,0)
    plate(T,s*.546,-.658,1.033,.239,.04,.038,.009,0)
    plate(T,s*.536,-.793,1.373,.023,.626,.012)
plate(L,.251,-.793,1.367,.568,.598,.012,.009)
plate(D,.551,-.805,1.528,.036,.171,.012,.002)
band(C,[(-.281,-.68,1.067,1,0),(-.281,-.68,1.01,1,0),(-.281,-.708,.988,0,-1),(-.281,-.769,.988,0,-1),(-.281,-.798,1.003,-.6,-.8),(-.281,-.811,1.037,-1,0),(-.281,-.811,1.669,-1,0)],.517,.024,kind='Flap')
plate(W,-.286,-.807,1.702,.132,.139,.016)
for i in range(3):
    x=(i-1)*.349
    plate(M,x,-.609,1.095,.33,.088,.626,.018,2)
    plate(M,x,-.609,.791,.339,.099,.034,.011,2)
    for dx in (-.129,-.054,.054,.129):
        plate(M,x+dx,-.653,.952,.023,.279,.014,.011)
for x in (.12,.366):
    plate(M,x,-.719,1.185,.201,.081,.537,.013,2)
    plate(M,x,-.719,.923,.226,.103,.038,.012,2)
    plate(M,x,-.76,.99,.14,.12,.005,.009)
# Pack independent planar caps and developed strips with gutters.
def pack(scale):
    rects=[]
    for k,items in charts:
        uv=np.concatenate([q for _,q in items])
        lo=uv.min(0)
        size=np.ptp(uv,axis=0)
        swap=size[1]>size[0]
        if swap:size=size[::-1]
        w,h=np.maximum(3,np.ceil(size*(930 if k==D else scale))).astype(int)
        rects.append((w+4,h+4,k,items,lo,size,swap))
    shelves=[]
    out=[]
    bottom=0
    for w,h,*data in sorted(rects,key=lambda a:-a[1]):
        row=next((r for r in shelves if r[0]+w<=1024),None)
        if row is None:
            row=[0,bottom]
            shelves.append(row)
            bottom+=h
        out.append((row[0],row[1],w,h,*data))
        row[0]+=w
    return out,bottom
for scale in range(220,50,-2):
    layout,height=pack(scale)
    if height<=1024:break
assert height<=1024
print('Density',scale,flush=True)
rng=np.random.default_rng(413)
rgb=np.zeros((1024,1024,3))
rough=np.full((1024,1024),.72)
bump=np.zeros_like(rough)
lookup={}
def noise(x,y):
    grid=rng.normal(size=(128,128))
    i,j=x.astype(int)%127,y.astype(int)%127
    a,b=x%1,y%1
    a,b=a*a*(3-2*a),b*b*(3-2*b)
    return (grid[j,i]*(1-a)+grid[j,i+1]*a)*(1-b)+(grid[j+1,i]*(1-a)+grid[j+1,i+1]*a)*b
font=[[17,17,17,31,17,17,17],[0,0,14,17,17,17,14],[12,4,4,4,4,4,14],[12,4,4,4,4,4,14],[0,0,14,17,17,17,14],[0,0,17,17,21,21,10],[0,0,26,21,21,21,21],[0,0,14,17,31,16,14],[0,0,22,25,16,16,16],[0,0,14,17,31,16,14]]
for X,Y,w,h,k,items,lo,size,swap in layout:
    for ids,q in items:
        uv=q-lo
        if swap:uv=uv[:,::-1]
        uv=(uv/size*[w-4,h-4]+[X+2,Y+2])/1024
        lookup[id(ids)]=uv
    y,x=np.mgrid[:h,:w]+.5
    sl=np.s_[Y:Y+h,X:X+w]
    grain=rng.normal(size=x.shape)
    edge=np.minimum(np.minimum(x,w-x),np.minimum(y,h-y))-2
    if k in [B,M,D]:
        col=np.zeros((*x.shape,3))+({B:[138,106,64],M:[42,44,48],D:[26,24,23]}[k])
        if k==D and h>28:
            for i,ch in enumerate(font):
                for j,rowbits in enumerate(ch):
                    for bit in range(5):
                        if rowbits&(16>>bit):
                            a=10+14*i+int(bit*2.35)
                            b=h//2+8-j*3
                            col[b:b+3,a:a+2]=[224,217,194]
        rgb[sl]=col+grain[:,:,None]*2
        rough[sl]=(.48 if k==M else .59)+grain*.025
        bump[sl]=grain*.018
        continue
    a=x/scale
    b=y/scale
    f=noise(a*18,b*23)
    u=2+a+noise(a*6,b*7)*.026+.004*f
    v=2+b+noise(a*5,b*8)*.023+.005*f
    base=noise(u*4,v*6)
    patch=noise(u*7,v*10)
    detail=noise(u*12,v*22)
    col=np.where((base>.02)[:,:,None],[89,97,62],[133,110,82])
    col=np.where((patch>.58)[:,:,None],[150,144,99],col)
    col=np.where((patch<-.7)[:,:,None],[72,81,53],col)
    col=np.where((detail+base*.32>1.16)[:,:,None],[61,49,44],col)
    col=np.where((detail+patch*.26<-1.35)[:,:,None],[194,185,149],col)
    if k=='Tan':col=np.array([129,102,74])
    if k=='Dark':col=np.array([83,68,51])
    weave=np.sin(x*2.7+y*1.6)*np.cos(y*1.63)
    stitch=(abs(edge-2.5)<.51)&((np.where(np.minimum(x,w-x)<np.minimum(y,h-y),y,x)%5)<3)
    mod=grain*(10 if k==L else 6)+weave*10+f*5-27*np.exp(-np.maximum(edge,0)*.9)
    rgb[sl]=col*[.79,.815,.80]+mod[:,:,None]
    if h>13:rgb[sl][stitch]=rgb[sl][stitch]*.65+[62,52,36]
    rough[sl]=.81+.04*grain
    bump[sl]=grain*.088+weave*.13+np.minimum(edge,2)*.14+stitch*.18
dy,dx=np.gradient(bump)
normal=np.stack([-dx,-dy,np.ones_like(dx)],2)
normal=.5+.5*normal/np.linalg.norm(normal,axis=2,keepdims=True)
paths={}
mat=bpy.data.materials.new('Hollowmere')
mat.use_nodes=True
nt=mat.node_tree
shader=nt.nodes.get('Principled BSDF')
for key,data,socket in [('BaseColor',rgb/255,'Base Color'),('Roughness',rough,'Roughness'),('Metalness',rough*0,'Metallic'),('Normal',normal,'Normal')]:
    path=tex/f'{name}_{key}.png'
    paths[key]=path.relative_to(root).as_posix()
    im=bpy.data.images.new(key,1024,1024,alpha=False)
    im.colorspace_settings.name='Non-Color'
    rgba=np.ones((1024,1024,4),np.float32)
    rgba[:,:,:3]=np.clip(data if data.ndim==3 else data[:,:,None],0,1)
    im.pixels.foreach_set(rgba.ravel())
    im.filepath_raw=str(path)
    im.save()
    node=nt.nodes.new('ShaderNodeTexImage')
    node.image=bpy.data.images.load(str(path))
    if key!='BaseColor':node.image.colorspace_settings.name='Non-Color'
    if key=='Normal':
        n=nt.nodes.new('ShaderNodeNormalMap')
        nt.links.new(node.outputs[0],n.inputs['Color'])
        node=n
    nt.links.new(node.outputs[0],shader.inputs[socket])
for g,(verts,faces) in groups.items():
    label='UpperTorso_'+g
    me=bpy.data.meshes.new(label)
    me.from_pydata([(.28*x,.28*max(y,-.55+(y+.55)*.82),.28*(.5-d-.124*min(1,max(0,(d-.1)/.85)))) for x,y,d in verts],[],faces)
    layer=me.uv_layers.new()
    for p,ids in zip(me.polygons,faces):
        for i,q in zip(p.loop_indices,lookup[id(ids)]):layer.data[i].uv=q
    bm=bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    bmesh.ops.triangulate(bm,faces=list(bm.faces))
    bm.to_mesh(me)
    bm.free()
    me.update()
    ob=bpy.data.objects.new(label,me)
    sc.collection.objects.link(ob)
    ob.select_set(True)
    me.materials.append(mat.copy())
    ob.active_material.name=label
fbx=str(root/(name+'.fbx'))
bpy.ops.export_scene.fbx(filepath=fbx,use_selection=True,apply_unit_scale=True,apply_scale_options='FBX_SCALE_ALL',bake_space_transform=True,add_leaf_bones=False,bake_anim=False,path_mode='RELATIVE')
bpy.ops.object.select_all(action='SELECT')
bpy.ops.object.delete()
bpy.ops.import_scene.fbx(filepath=fbx,use_custom_normals=True,bake_space_transform=True)
rig=dict(item=name,units='m',studM=.28,axes='roblox: +X character right, +Y up, +Z back (front -Z)',bodyCentres={'UpperTorso':[0,0,0]},meshes={})
tri=[]
uvs=[]
for ob in list(sc.objects):
    assert np.allclose(ob.matrix_world,np.eye(4),atol=1e-5),ob.matrix_world
    me=ob.data
    assert len(me.uv_layers)==1
    v=np.array([tuple(p.co) for p in me.vertices])
    r=v[:,[0,2,1]]*[1,1,-1]
    rig['meshes'][ob.name]=dict(part='UpperTorso',min=r.min(0).tolist(),max=r.max(0).tolist(),tris=len(me.polygons))
    tri.extend(v[list(p.vertices)]/.28 for p in me.polygons)
    uvs.extend([[tuple(me.uv_layers.active.data[i].uv) for i in p.loop_indices] for p in me.polygons])
    me.materials.clear()
    me.materials.append(mat)
    bevel=ob.modifiers.new('Studio edge highlights','BEVEL')
    bevel.width=.00095
    bevel.segments=2
    ob.modifiers.new('Normals','WEIGHTED_NORMAL')
for file,data in [('rig',rig),('pbr',dict.fromkeys(rig['meshes'],paths))]:
    (root/(file+'.json')).write_text(json.dumps(data,indent=2))
tri=np.array(tri)
assert len(tri)<15000
def clearance(c,h):
    delta=np.maximum(tri.min(1)-c-h,c-tri.max(1)-h)
    return np.linalg.norm(delta.clip(min=0),axis=1).min()
w,depth,height=np.ptp(tri.reshape(-1,3),axis=0)
body=clearance(np.array([0,0,-.5]),[1,.5,1])
head=clearance(np.array([0,0,1.1]),[.6]*3)
arm=min(clearance(np.array([s*1.544,0,-.5]),[.5,.5,1]) for s in (-1,1))
print(w,height,depth,body,head,arm,len(tri),flush=True)
assert min(body,head,arm)>0
# SAT on triangles with intersecting UV bounds
uv=np.array(uvs)*1024
low,high=uv.min(1),uv.max(1)
assert low.min()>=0 and high.max()<=1024
for i,a in enumerate(uv):
    candidates=np.where(np.all((high[:i]>low[i])&(low[:i]<high[i]),axis=1))[0]
    if not len(candidates):continue
    b=uv[candidates]
    points=np.concatenate([np.broadcast_to(a,b.shape),b],1)
    edges=np.roll(points.reshape(-1,2,3,2),1,2).reshape(points.shape)-points
    axes=edges[:,:,::-1]*[1,-1]
    p=points@axes.transpose(0,2,1)
    l,r=p[:,:3],p[:,3:]
    assert np.all(np.any((l.max(1)<=r.min(1)+1e-7)|(r.max(1)<=l.min(1)+1e-7),1))
report=f"""# Hollowmere Micro Rig fit

FBX readback in UpperTorso space, 0.28 m per stud.

| Measurement | Studs |
|---|---:|
| Width | {w:.4f} |
| Height | {height:.4f} |
| Depth | {depth:.4f} |
| Projection from chest | {-tri[:,:,1].min()-.5:.4f} |
| Torso clearance | {body:.5f} |
| Arm clearance | {arm:.5f} |
| Head clearance | {head:.5f} |

Zero intersections in the neutral pose. Minimum guaranteed clearances use each triangle's bounds against the unrounded 2 x 1 x 2 torso, 1.2 cube head and 1 x 1 x 2 arms. Arms hang 0.044 studs out from either side for webbing and slides.

| Mesh | Triangles |
|---|---:|
"""
for key,m in rig['meshes'].items():report+=f"| {key} | {m['tris']} |\n"
(root/'CHECKS.md').write_text(report+f"""| Total | {len(tri)} |

Identity transforms and one UV set per mesh. Zero overlaps across the shared atlas by triangle separating-axis test. Four 1024 x 1024 maps.
""")
def block(x,y,z,w,d,h,r,color):
    bpy.ops.mesh.primitive_cube_add(size=1,location=(.28*x,.28*y,.28*z))
    ob=bpy.context.object
    ob.dimensions=(.28*w,.28*d,.28*h)
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    b=ob.modifiers.new('Round','BEVEL')
    b.width=.28*r
    b.segments=10
    ob.modifiers.new('Normals','WEIGHTED_NORMAL')
    m=bpy.data.materials.new('Stand-in')
    m.use_nodes=True
    m.node_tree.nodes.get('Principled BSDF').inputs['Base Color'].default_value=(*color,1)
    ob.data.materials.append(m)
def stand():
    green=(.155,.197,.167)
    block(0,0,-.5,2,1,2,.07,green)
    block(0,0,1.1,1.2,1.2,1.2,.18,(.86,.57,.41))
    for s in (-1,1):
        block(1.544*s,0,-.5,1,1,2,.075,green)
        block(.216*s,-.602,1.11,.078,.018,.095,.009,(.044,.03,.021))
    block(0,-.602,.822,.25,.016,.026,.008,(.044,.03,.021))
sc.view_settings.exposure=-1.22
sc.render.engine='CYCLES'
sc.cycles.samples=12
sc.cycles.use_denoising=True
sc.cycles.max_bounces=3
sc.render.resolution_x=sc.render.resolution_y=800
sc.render.resolution_percentage=100
sc.world=bpy.data.worlds.new('Studio')
sc.world.color=(.24,.26,.29)
def aim(o,target):o.rotation_euler=(Vector(target)-o.location).to_track_quat('-Z','Y').to_euler()
for pos,power,r in [((-.65,-.85,1.04),48,.95),((1,-.4,.34),22,.72),((.15,1,.77),58,.65),((0,-.8,-.2),11,.55)]:
    bpy.ops.object.light_add(type='AREA',location=pos)
    l=bpy.context.object
    l.data.energy=power
    l.data.shape='DISK'
    l.data.size=r
    aim(l,(0,0,-.11))
bpy.ops.object.camera_add()
cam=sc.camera=bpy.context.object
cam.data.type='ORTHO'
for view,vec,span in [('closeup',(.61,-1,.315),2.60),('34',(.51,-1,.235),2.30),('front',(0,-1,0),3.38),('left',(1,0,0),3.38),('back',(0,1,0),3.38)]:
    if view=='34':stand()
    target=Vector((.016,-.08,-.132) if view=='34' else (0,0,-.112 if view=='closeup' else .028))
    cam.data.ortho_scale=.28*span
    cam.location=target+Vector(vec)*2
    aim(cam,target)
    sc.render.filepath=str(prev/f'preview_{view}.png')
    bpy.ops.render.render(write_still=True)
if ref.exists():
    for width in (420,800):
        tiles=[]
        for path in [ref/'queue/refs/vests/vest-11.png']+[prev/f'preview_{v}.png' for v in ('34','front','left','back')]:
            im=bpy.data.images.load(str(path),check_existing=False)
            im.scale(round(width*im.size[0]/im.size[1]),width)
            tiles.append(np.array(im.pixels[:]).reshape(width,-1,4))
        arr=np.concatenate(tiles,axis=1)
        out=bpy.data.images.new('Review',arr.shape[1],width)
        out.pixels.foreach_set(arr.astype('f').ravel())
        out.filepath_raw=str(ref/(f'compare_{name}.png' if width==800 else 'micro-review.png'))
        out.save()

