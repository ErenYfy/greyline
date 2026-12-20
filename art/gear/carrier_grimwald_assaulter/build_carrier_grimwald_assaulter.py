"""Grimwald Assaulter. Run with Blender 5.3 -b -P this_file."""
import bpy,bmesh,numpy as np,json,sys
from pathlib import Path
from math import *
from mathutils import Vector
root=Path(__file__).resolve().parent
item=root.name
bpy.ops.wm.read_factory_settings(use_empty=True)
groups={}
charts=[]
# Sweep soft octagonal sections. One developed strip and two planar ends.
def sweep(g,rows,kind=0,pitch=0):
    verts,faces,uv=groups.setdefault(g,([],[],[]))
    a=np.array(rows)
    n,m,_=a.shape
    start=len(verts)
    verts.extend(a.reshape(-1,3))
    def lengths(d):return np.linalg.norm(d,axis=-1)
    w=lengths(np.roll(a,-1,1)-a).mean(0)
    h=lengths(np.diff(a,axis=0)).mean(1)
    u,v=np.r_[0,w.cumsum()],np.r_[0,h.cumsum()]
    def chart(x,y,k,p=0):
        charts.append((x,y,k,p))
        return len(charts)-1
    c=chart(u[-1],v[-1],kind,pitch)
    for j in range(n-1):
        for i in range(m):
            l=start+j*m+i
            r=start+j*m+(i+1)%m
            faces.append([l,r,r+m,l+m])
            uv.append((c,[(u[i],v[j]),(u[i+1],v[j]),(u[i+1],v[j+1]),(u[i],v[j+1])]))
    for j in (0,n-1):
        _,_,axes=np.linalg.svd(a[j]-a[j].mean(0),full_matrices=False)
        xy=a[j]@axes[:2].T
        xy-=xy.min(0)
        faces.append(list(range(start+j*m,start+(j+1)*m)))
        uv.append((chart(*xy.max(0),kind+10),xy))
def cross(w,d,r):
    r=min(r,w*.8,d*.86)
    return [(-w+r,-d),(w-r,-d),(w,-d+r),(w,d-r),(w-r,d),(-w+r,d),(-w,d-r),(-w,-d+r)]
# Coordinates in studs, centred on torso. Negative Y faces forward.
def panel(g,x,y,z,w,d,h,k=0,r=.009,angle=0,profile=None):
    rows=[]
    for t,b in profile or [(-h/2,w/2-r),(-h/2+r,w/2),(h/2-r,w/2),(h/2,w/2-r)]:
        rows.append([(x+i*cos(angle)+t*sin(angle),y+j,z+t*cos(angle)-i*sin(angle)) for i,j in cross(b,d/2,r)])
    sweep(g,rows,k)
def tape(x,y,z,w,h=.108,p=.164,k=1,d=.022):
    n=max(1,round(w/p))
    rows=[]
    for i in range(n*2+1):
        rows.append([(x-w/2+w*i/(2*n),y+j+copysign(.005*(i%2),y),z+t) for t,j in cross(h/2,d/2,.005)])
    sweep('Webbing' if k!=2 else 'Loop',rows,k,w/n)
def cord(path,r,k=3,g='Hardware',m=8):
    rows=[]
    for i,q in enumerate(path):
        axis=(Vector(path[min(i+1,len(path)-1)])-Vector(path[max(0,i-1)])).normalized()
        a=axis.orthogonal().normalized() if abs(axis.y)>.99 else axis.cross(Vector((0,1,0))).normalized()
        b=axis.cross(a)
        rows.append([Vector(q)+r*(a*cos(t*tau/m)+b*sin(t*tau/m)) for t in range(m)])
    sweep(g,rows,k)
bag='Cordura'
web='Webbing'
for s in (-1,1):
    panel(bag,0,s*.575,0,1.2,.124,1.7,r=.045,profile=[(-.86,.49),(-.83,.56),(-.77,.594),(.18,.594),(.31,.574),(.716,.463),(.79,.431),(.833,.376),(.85,.31)])
    panel(bag,0,s*.544,-.467,2.025,.066,.902,r=.026)
    for side in (-1,1):
        # Integrated narrow tool pocket and its snap retainer.
        x=.812*side
        panel(bag,x,s*.609,-.47,.407,.102,.858,r=.033)
        panel(bag,x,s*.594,-.014,.226,.083,.176,r=.022)
        panel(web,x,s*.656,-.042,.112,.033,.221,1)
        cord([(x,s*.671,.01),(x,s*.686,.01)],.032,4,m=10)
        for f in (-1,1):
            u=x+f*.069
            cord([(u-.021,s*.618,.053),(u-.021,s*.618,.107),(u,s*.618,.128),(u+.021,s*.618,.107),(u+.021,s*.618,.053)],.008)
        for i in range(4):tape(side*.804,s*.669,-.151-i*.209,.407,.115,.136)
    if s==1:
        panel('Loop',0,.647,.551,.735,.026,.354,2)
        for i in range(6):tape(0,.649,.244-i*.191,1.05)
        for x in (-.556,.556):panel(web,x,.632,-.292,.049,.03,1.015,3)
        panel(web,0,.681,.777,.536,.06,.076,1)
        for x in (-.232,.232):panel(web,x,.662,.711,.074,.048,.173,1)
for s in (-1,1):
    # Side fabric and four shallow PALS runs.
    for i in range(-1,4):
        h,d,z,x=(.901,.016,-.467,1.012) if i<0 else (.115,.01,-.151-i*.209,1.024)
        sweep(bag if i<0 else web,[[(s*(x+j),y,z+t) for t,j in cross(h/2,d/2,.004)] for y in (-.62,.62)],int(i>=0),.15 if i>=0 else 0)
    # Padded bridges clear the full width of the head.
    path=[(.325,-.582,.68),(.433,-.642,.926),(.473,-.656,1.023),(.575,-.659,1.053),(.737,-.609,1.055),(.744,-.434,1.052),(.744,.434,1.052),(.737,.609,1.055),(.575,.659,1.053),(.473,.656,1.023),(.433,.642,.926),(.325,.582,.68)]
    def bridge(points,w,d,g,k):
        rows=[]
        for i,(x,y,z) in enumerate(points):
            a=[0,.05,.79,1.43,pi/2,pi/2,pi/2,pi/2,1.71,2.35,3.09,pi][i]
            rows.append([(s*(x+u),y-v*cos(a),z+v*sin(a)) for u,v in cross(w,d,.014)])
        sweep(g,rows,k)
    bridge(path,.116,.032,web,5)
    bridge([(x,y,z+.016) for x,y,z in path],.093,.025,bag,0)
    for y in (-.36,.36):
        panel(web,s*.744,y,1.058,.257,.117,.103,1,.016)
    panel(web,s*.453,-.68,.991,.252,.038,.038,5,.008,s*.13)
    panel(bag,s*.563,-.588,.222,.114,.111,.319,r=.021,angle=-s*.12)
    panel(web,s*.567,-.657,.246,.094,.035,.212,1,angle=-s*.12)
    panel(web,s*.647,-.606,.393,.151,.078,.115,1,angle=-s*.27)
    panel(web,s*.448,-.656,.493,.104,.038,.239,1,angle=-s*.33)
    panel(web,s*.56,-.685,-.901,.084,.026,.132,1,angle=-s*.64)
tape(0,-.644,.352,1.024)
tape(0,-.649,.137,1.024,.128)
for i in range(4):tape(0,-.667,.715-i*.124,.734,.124,.1835,2,.037)
panel(web,0,-.699,.681,.113,.04,.327,1)
panel('Loop',0,-.718,.598,.111,.016,.195,2,.004)
panel(bag,0,-.684,0,1.18,.103,.854,r=.036,profile=[(-.924,.502),(-.903,.556),(-.856,.612),(-.049,.612),(-.002,.596),(.016,.554)])
for i in range(5):tape(0,-.744,-.147-i*.16,1.055,.111,.168)
panel(web,0,-.742,-.025,.117,.048,.166,1)
print('triangles',sum(sum(len(f)-2 for f in fs) for vs,fs,uv in groups.values()),flush=True)

# Shelf pack developed charts with independent two-pixel bleed.
def pack(scale):
    slots={}
    x=y=row=0
    for i,(w,h,k,p) in sorted(enumerate(charts),key=lambda q:-min(q[1][:2])):
        a,b=[ceil(t*scale)+5 for t in sorted((w,h),reverse=True)]
        if x+a>1024:y+=row;x=row=0
        if y+b>1024 or a>1024:return
        slots[i]=(x,y,a,b,w<h)
        x+=a
        row=max(row,b)
    return slots
for scale in range(220,20,-1):
    slots=pack(scale)
    if slots:break
print('density',scale,flush=True)
rng=np.random.default_rng(77)
atlas=np.zeros((1024,1024,8))
atlas[:]=[91,81,58,128,128,255,215,0]
palette=np.array([list(bytes.fromhex(c)) for c in ['807555','5a7048','a19b69','69503f','392e33','d1ccaf','927f56','806c48','998567','8d805e']])
noise=rng.normal(size=(512,512))
def field(x,y):
    i,j=x.astype(int)%511,y.astype(int)%511
    u,v=x%1,y%1
    u=u*u*(3-2*u)
    v=v*v*(3-2*v)
    return (noise[i,j]*(1-u)+noise[i+1,j]*u)*(1-v)+(noise[i,j+1]*(1-u)+noise[i+1,j+1]*u)*v
occupied=np.zeros((1024,1024),bool)
for i,(w,h,k,p) in enumerate(charts):
    x,y,a,b,flip=slots[i]
    region=np.s_[y:y+b,x:x+a]
    assert not occupied[region].any()
    occupied[region]=True
    v,u=(np.indices((b,a))-2)/scale
    if flip:u,v=v,u
    grain=rng.normal(size=u.shape)
    edge=np.minimum.reduce([u,w-u,v,h-v])
    cap=k>=10
    k%=10
    if k<2:
        X=v*3.85+rng.uniform(40,400)
        Y=u*6.7+rng.uniform(40,400)
        def layer(t):return field(X*t,Y*t)+.34*field(X*t*3,Y*t*3)+.14*field(X*t*8,Y*t*8)
        f=layer(1)
        small=layer(2.6)
        idx=np.select([small>1.48,small<-1.36,layer(1.48)>.74,f<-.29,f>.42],[5,4,3,1,2],0)
    else:idx=k+4
    rgb=palette[idx]+np.zeros((*grain.shape,3))
    cloth=k!=4
    rib=np.sin(u*scale*2.7)*np.cos(v*scale*(.48 if k==1 else 2.45))
    seam=(abs(edge-.012)<.0038)&((u+v)% .027<.018)&cloth&(~np.array(cap))
    shade=grain*(6 if cloth else 2)+rib*(8 if cloth else 1)-17*np.exp(-np.maximum(edge,0)*130)-seam*26
    if p:
        gap=abs((v+p*.5)%p-p*.5)
        shade-=np.exp(-gap*155)*29
        shade+=((abs(gap-.006)<.003)&(u%.018<.012))*16
    rgb+=shade[:,:,None]
    normal=rng.normal(size=rgb.shape)*(10 if cloth else 2)
    normal[:,:,int(flip)]+=rib*(22 if cloth else 2)
    normal[:,:,2]=np.sqrt(np.maximum(0,127**2-(normal[:,:,:2]**2).sum(2)))
    atlas[region]=np.dstack([rgb,128+normal,(216 if cloth else 126)+grain*5,grain*0+int(k==4)*174])
folder=root/'textures_pbr'
folder.mkdir(exist_ok=True)
images={}
paths={}
for key,sl in [('BaseColor',slice(3)),('Normal',slice(3,6)),('Metalness',slice(7,8)),('Roughness',slice(6,7))]:
    path=folder/f'{item}_{key}.png'
    paths[key]=path.relative_to(root).as_posix()
    im=bpy.data.images.new(key,1024,1024,alpha=False)
    im.colorspace_settings.name='Non-Color'
    arr=np.ones((1024,1024,4),np.float32)
    arr[:,:,:3]=atlas[:,:,sl].clip(0,255)/255
    im.pixels.foreach_set(arr.ravel())
    im.filepath_raw=str(path)
    im.file_format='PNG'
    im.save()
    images[key]=bpy.data.images.load(str(path),check_existing=False)
    if key!='BaseColor':images[key].colorspace_settings.name='Non-Color'
rig=dict(item=item,units='m',studM=.28,axes='roblox: +X character right, +Y up, +Z back (front -Z)',bodyCentres={'UpperTorso':[0,0,0],'LowerTorso':[0,-.28,0]},meshes={})
points=[]
tri_uv=[]
def clearance(t,c,d):
    lo=t.min(1)-c
    hi=t.max(1)-c
    return np.linalg.norm(np.maximum(np.maximum(lo,-hi)-d,0),axis=1)
for group,(verts,faces,uv) in groups.items():
    name='UpperTorso_'+group
    m=bpy.data.meshes.new(name)
    v=np.array(verts)
    points.extend(v)
    m.from_pydata((v-[0,0,.3])*.28,[],faces)
    layer=m.uv_layers.new()
    for f,(i,coords) in zip(m.polygons,uv):
        x,y,a,b,flip=slots[i]
        for j,(u,t) in zip(f.loop_indices,coords):
            if flip:u,t=t,u
            layer.data[j].uv=((x+2.5+u*scale)/1024,(y+2.5+t*scale)/1024)
    bm=bmesh.new()
    bm.from_mesh(m)
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    bmesh.ops.triangulate(bm,faces=list(bm.faces))
    bm.to_mesh(m)
    bm.free()
    o=bpy.data.objects.new(name,m)
    bpy.context.collection.objects.link(o)
    o.select_set(True)
    mat=bpy.data.materials.new(group)
    mat.use_nodes=True
    nodes=mat.node_tree.nodes
    link=mat.node_tree.links.new
    bs=nodes.get('Principled BSDF')
    for key,slot in zip(images,['Base Color','Normal','Metallic','Roughness']):
        tex=nodes.new('ShaderNodeTexImage')
        tex.image=images[key]
        out=tex.outputs[0]
        if key=='Normal':
            nm=nodes.new('ShaderNodeNormalMap')
            link(out,nm.inputs['Color'])
            out=nm.outputs[0]
        link(out,bs.inputs[slot])
    m.materials.append(mat)
    xyz=(v[:,[0,2,1]]-[0,.3,0])*[.28,.28,-.28]
    rig['meshes'][name]=dict(part='UpperTorso',min=xyz.min(0).tolist(),max=xyz.max(0).tolist(),tris=len(m.polygons))
    t=v[[list(f.vertices) for f in m.polygons]]
    for c,d in [([0,0,0],[1,.5,1]),([0,0,1.6],[.6]*3)]:
        gaps=clearance(t,c,d)
        print(name,c,gaps.min(),flush=True)
        assert gaps.min()>0
    for f in m.polygons:
        a,b,c=[layer.data[j].uv.copy() for j in f.loop_indices]
        tri_uv.append([tuple(a),tuple(b),tuple(c)])
        assert abs((b-a).cross(c-a))>1e-12
# Global triangle SAT in UV space. Shared boundaries have zero area.
q=np.array(tri_uv)
lo,hi=q.min(1),q.max(1)
order=lo[:,0].argsort()
pairs=[]
for i,j in enumerate(order):
    ids=order[i+1:np.searchsorted(lo[order,0],hi[j,0])]
    pairs.extend((j,l) for l in ids[(lo[ids,1]<hi[j,1])&(hi[ids,1]>lo[j,1])])
a,b=q[np.array(pairs).T]
def separate(a,b):
    e=np.roll(a,1,axis=1)-a
    axes=e[:,:,::-1]*[1,-1]
    x=a@axes.transpose(0,2,1)
    y=b@axes.transpose(0,2,1)
    return ((x.max(1)<=y.min(1)+1e-14)|(y.max(1)<=x.min(1)+1e-14)).any(1)
assert (separate(a,b)|separate(b,a)).all()
print('UV PASS',len(q),flush=True)
print(np.ptp(points,axis=0),flush=True)
for path,data in [('rig',rig),('pbr',{n:paths for n in rig['meshes']})]:
    (root/(path+'.json')).write_text(json.dumps(data,indent=2))
bpy.ops.export_scene.fbx(filepath=str(root/(item+'.fbx')),axis_forward='-Z',axis_up='Y',use_space_transform=True,bake_space_transform=True,apply_unit_scale=False,global_scale=.0357142857,use_triangles=True,bake_anim=False,object_types={'MESH'},use_selection=True)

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
    block((0,0,.364),(.336,)*3,.072,(.86,.57,.41))
    block((0,0,-.084),(.56,.28,.56),.014,(.166,.212,.162))
    for s in (-1,1):block((s*.42,0,-.084),(.28,.28,.56),.014,(.166,.212,.162))
    ink=bpy.data.materials.new('Face')
    ink.use_nodes=True
    ink.node_tree.nodes.get('Principled BSDF').inputs['Base Color'].default_value=(.065,.038,.033,1)
    def mark(x,z,w,h,ang=0):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=24,ring_count=12,location=(x,-.1682,.364+z))
        ob=bpy.context.object
        ob.scale=(w,.001,h)
        ob.rotation_euler.y=ang
        ob.data.materials.append(ink)
    for s in (-1,1):
        mark(s*.061,-.001,.012,.014)
        block((s*.061,-.1686,.386),(.059,.002,.006),.0009,(.036,.019,.016))
    mark(0,-.085,.037,.0035)
def previews(root,obs,center,scale,detail,size=800):
    sc=bpy.context.scene
    sc.view_settings.exposure=-1.22
    sc.render.engine='CYCLES'
    sc.cycles.samples=16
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
        l.data.shape='DISK'
        l.data.size=r
        aim(l,center)
    bpy.ops.object.camera_add()
    cam=sc.camera=bpy.context.object
    cam.data.type='ORTHO'
    (root/'previews').mkdir(exist_ok=True)
    for view,vec in [('closeup',detail[2]),('34',(.385,-1,.22)),('front',(0,-1,0)),('back',(0,1,0)),('left',(1,0,0))]:
        if view=='34':mannequin()
        if view=='left':
            for ob in sc.objects:
                if ob.location.x>.4 and ob.type=="MESH":ob.hide_render=True
        target,cam.data.ortho_scale=detail[:2] if view=='closeup' else (center,scale)
        if view=='34':target=(-.014,-.018,-.083)
        cam.location=Vector(target)+Vector(vec)*2
        aim(cam,target)
        sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
        bpy.ops.render.render(write_still=True)

previews(root,None,(0,0,-.084),.672,((0,0,-.084),.705,(-.49,-1,.38)))





