"""Hollowmere Slick Carrier. Blender 5.3 --python-use-system-env, Pillow and SciPy.
Coordinates in studs about the combined torso centre. Front faces -Y.
Optional argument after -- is the external reference directory.
"""
from pathlib import Path
import sys,json
import bpy,bmesh,numpy as np
from math import sin,cos,pi
from mathutils import Vector
from PIL import Image,ImageFont,ImageDraw
from scipy import ndimage as ndi
from io_scene_fbx import parse_fbx

root=Path(__file__).resolve().parent
key=root.name
bpy.ops.wm.read_factory_settings(use_empty=True)
groups={}
styles=[]
def solid(group,rows,r=0,style=None,seg=1):
    if group not in groups:groups[group]=bmesh.new()
    b=groups[group]
    verts=[[b.verts.new(p) for p in row] for row in rows]
    faces=[b.faces.new(verts[0]),b.faces.new(verts[-1])]
    for a,c in zip(verts,verts[1:]):
        for i in range(len(a)):
            faces.append(b.faces.new([a[i-1],a[i],c[i],c[i-1]]))
    bmesh.ops.recalc_face_normals(b,faces=faces)
    idx=len(styles)
    styles.append(style or group)
    for f in faces:f.material_index=idx
    if r:
        edges={e for f in faces for e in f.edges if e.calc_face_angle()>.38}
        res=bmesh.ops.bevel(b,geom=list(edges),offset=r,segments=seg,affect='EDGES',clamp_overlap=True)
        for f in res['faces']:f.material_index=idx

def panel(g,outline,y,d,r=.004,style=None,seg=1):
    solid(g,[[(x,v,z) for x,z in outline] for v in (y-d/2,y+d/2)],r,style,seg)
def box(g,x,y,z,w,d,h,*args):
    panel(g,[(x+i*w/2,z+j*h/2) for i,j in [(-1,-1),(1,-1),(1,1),(-1,1)]],y,d,*args)
def barrel(x,y,z,r,h,g='Hardware'):
    solid(g,[[(x+r*cos(a),y+r*sin(a),v) for a in np.arange(12)*pi/6]
             for v in (z-h/2,z+h/2)],min(.0025,h/5))

for side in [-1,1]:
    front=side<0
    half=[(.49,-.855),(.534,-.845),(.55,-.81),(.55,.53),(.535,.76),(.517,.935),
          (.505,.995),(.307,.995),(.284,.926),(.244,.787),(.207,.733),(.158,.707)]
    if not front:half=half[:7]+[(.307,.966),(.28,.906),(.233,.868),(.16,.856)]
    panel('Cordura',half+[(-x,z) for x,z in half[::-1]],side*.565,.106,.017,seg=2)
    box('Binding',0,side*.56,-.82,1.077,.104,.063,.013)
    for s in [-1,1]:
        box('Binding',s*.546,side*.56,-.11,.018,.072,1.39,.008)
    if not front:
        box('Loop',0,.627,.526,.892,.026,.338,.009,'rear')
        box('Cordura',0,.63,-.389,1.04,.04,.79,.014,'envelope')
        for z in [.21,.081]:
            box('Webbing',0,.628,z,.98,.024,.116,.005,'rearrow')
        box('Webbing',0,.643,.76,.484,.038,.085,.008)
        for s in [-1,1]:box('Binding',s*.215,.64,.738,.084,.047,.142,.006)
# Shoulder continuations flare out beneath the rounded head.
for s in [-1,1]:
    path=[(.405,-.574,.907,.2,0),(.408,-.57,.987,.2,.17),(.448,-.545,1.005,.2,.79),
          (.56,-.502,1.018,.199,1.4),(.644,-.39,1.024,.19,pi/2),
          (.65,-.28,1.024,.19,pi/2),(.65,.28,1.024,.19,pi/2)]
    path+=[(x,-y,z,w,pi-a) for x,y,z,w,a in path[:5][::-1]]
    solid('Cordura',[[(s*(x+i*w/2),y-j*.014*cos(a),z+j*.014*sin(a))
          for i,j in [(-1,-1),(1,-1),(1,1),(-1,1)]] for x,y,z,w,a in path],.004)
    box('Webbing',s*.65,.125,1.04,.195,.346,.014,.004)
    box('Binding',s*.65,.014,1.045,.202,.064,.021,.005)
    # Elastic skeleton follows each corner outside the full square torso.
    track=[(.593,-.572),(.68,-.552),(.913,-.542),(.963,-.533),(.997,-.513),
           (1.013,-.483),(1.015,-.43),(1.015,.43),(1.013,.483),(.997,.513),
           (.963,.533),(.913,.542),(.66,.552),(.52,.576)]
    for z in [-.229,-.477,-.725]:
        rows=[]
        for k,(x,y) in enumerate(track):
            dx,dy=np.subtract(track[min(k+1,len(track)-1)],track[max(0,k-1)])
            t=.009/np.hypot(dx,dy)
            rows.append([(s*(x+j*t*dy),y-j*t*dx,z+i*.062) for i,j in
                         [(-1,-1),(1,-1),(1,1),(-1,1)]])
        solid('Elastic',rows,.003)
    for x,y in [(.65,-.552),(.60,.557)]:
        box('Webbing',s*x,y,-.477,.098,.022,.603,.005)
    for z in [-.29,-.65]:
        box('Binding',s*.553,-.574,z,.078,.056,.136,.006)
    # Split tube with retaining collars, release tongue and black pull.
    x=s*.581
    box('Hardware',x,-.58,-.472,.093,.05,.548,.008)
    barrel(s*.601,-.606,-.472,.028,.552)
    for z in [-.222,-.261,-.429,-.496,-.682,-.721]:
        barrel(s*.601,-.606,z,.032,.019)
    box('Hardware',s*.567,-.612,-.523,.059,.042,.084,.009)
    barrel(s*.557,-.633,-.607,.012,.147,'Pull')
    for z in [-.547,-.681]:barrel(s*.557,-.633,z,.016,.039)
    for j in [-1,1]:barrel(s*.557+j*.007,-.633,-.719,.005,.066,'Binding')
    box('Webbing',s*.433,-.633,.353,.222,.036,.366,.009)
    box('Webbing',s*.433,-.653,.478,.222,.018,.115,.005)
    shape=[(-.074,.202),(.074,.202),(.074,.159),(.045,.148),(.045,.086),
           (.074,.071),(.079,.026),(.066,.016),(-.066,.016),(-.079,.026),
           (-.074,.071),(-.045,.086),(-.045,.148),(-.074,.159)]
    panel('Hardware',[(s*.426+x,z) for x,z in shape],-.639,.041,.006,seg=2)
for z in [.478,.353,.228]:
    box('Loop',0,-.644,z,.687,.047,.121,.006,'row')
box('Label',.356,-.664,.296,.034,.012,.211,.003)
box('Loop',0,-.637,-.439,1.012,.052,.744,.012,'flap',2)

objects=[]
charts=[]
def chart(m,faces,axes):
    ids=np.array([[l for l in f.loop_indices] for f in faces])
    uv=np.array([[m.vertices[i].co[:] for i in f.vertices] for f in faces])[:,:,axes]
    style=styles[faces[0].material_index]
    uv-=uv.min((0,1))
    charts.append((m,ids,uv,style))
for name,b in groups.items():
    bmesh.ops.remove_doubles(b,verts=list(b.verts),dist=.00003)
    bmesh.ops.triangulate(b,faces=list(b.faces))
    bmesh.ops.dissolve_degenerate(b,edges=list(b.edges),dist=.000005)
    b.normal_update()
    m=bpy.data.meshes.new(name)
    b.to_mesh(m)
    b.free()
    m.update()
    o=bpy.data.objects.new('UpperTorso_'+name,m)
    bpy.context.collection.objects.link(o)
    objects.append(o)
    m.uv_layers.new()
    # Split projections at changes in dominant face direction.
    edges={}
    for f in m.polygons:
        for e in f.edge_keys:edges.setdefault(e,[]).append(f.index)
    def code(f):
        i=int(np.argmax(np.abs(f.normal)))
        return i,f.normal[i]>0,f.material_index
    todo=set(range(len(m.polygons)))
    while todo:
        f=m.polygons[todo.pop()]
        fs=[f]
        for face in fs:
            for e in face.edge_keys:
                for j in edges[e]:
                    if j in todo and code(m.polygons[j])==code(f):
                        todo.remove(j)
                        fs.append(m.polygons[j])
        chart(m,fs,[(1,2),(0,2),(0,1)][code(f)[0]])
    for v in m.vertices:
        x,y,z=v.co
        v.co.x=np.sign(x)*np.interp(abs(x),[0,.66,.91,1.1],[0,.6996,.91,1.1])
        if y<-.602 and .0<z<.56 and abs(x)<.545 and name in ('Loop','Webbing','Label','Hardware'):
            v.co.z+=.028
        if name in ('Hardware','Pull','Elastic','Webbing','Binding') and abs(x)>.546 and z<0 and (name!='Binding' or y<-.596 or abs(x)>.556):
            v.co.z+=.034
        # The upper 1.6 studs of the 2-stud torso centre 0.2 above its midpoint.
        v.co.z-=.2
        v.co*=.28
    for f in m.polygons:f.material_index=0
    m.materials.append(bpy.data.materials.new(name))
print('Triangles',sum(len(o.data.polygons) for o in objects),'charts',len(charts),flush=True)
def overlaps(t):
    lo=t.min(1)
    hi=t.max(1)
    pairs=[]
    order=np.argsort(lo[:,0])
    right=np.searchsorted(lo[order,0],hi[:,0])
    for n,i in enumerate(order):
        j=order[n+1:right[i]]
        j=j[(lo[j,1]<hi[i,1])&(hi[j,1]>lo[i,1])]
        pairs.extend((i,k) for k in j)
    if not pairs:return []
    a,c=t[np.array(pairs).T]
    e=np.concatenate([q-np.roll(q,1,1) for q in (a,c)],axis=1)
    axes=e[:,:,::-1]*[1,-1]
    axes/=np.linalg.norm(axes,axis=2,keepdims=True)
    u=a@axes.transpose(0,2,1)
    v=c@axes.transpose(0,2,1)
    return np.array(pairs)[(np.minimum(u.max(1),v.max(1))-np.maximum(u.min(1),v.min(1))>1e-8).all(1)]

for ch in charts.copy():
    m,ids,uv,style=ch
    if len(uv)>1 and len(overlaps(uv)):
        charts.pop(next(i for i,c in enumerate(charts) if c is ch))
        for a,b in zip(ids,uv):charts.append((m,a[None],(b-b.min(0))[None],style))
def pack(scale):
    sky=np.zeros(1024,int)
    out=[]
    for m,ids,uv,style in charts:
        density=scale*(.48 if style in ('Hardware','Binding','Pull') else 2.4 if style=='Label' else 1)
        w,h=np.ceil(uv.max((0,1))*density).astype(int)+5
        flip=w>h
        if flip:w,h=h,w
        level=np.lib.stride_tricks.sliding_window_view(sky,w).max(1)
        x=level.argmin()
        y=level[x]
        if y+h>1024:return
        sky[x:x+w]=y+h
        out.append((x,y,w,h,flip,density))
    return out
charts.sort(key=lambda c:-c[2].max())
for scale in range(220,59,-5):
    layout=pack(scale)
    if layout:break
print('density',scale,flush=True)
rng=np.random.default_rng(953)
# Multiscale fields with feathered boundaries and elongated small flecks.
def field(size):
    a=ndi.zoom(rng.normal(size=(size,int(size*.74))),[1024/size,1024/int(size*.74)],order=3)
    return (a-a.mean())/a.std()
def cloud(n):
    return field(n)+.44*field(n*2)+.24*field(n*4)+.125*field(n*8)
def mix(a,b,t):
    t=np.clip(t,0,1)[:,:,None]
    return np.array(a)*(1-t)+np.array(b)*t
base=mix([98,75,56],[91,107,68],cloud(26)*.75+.48)
base=mix(base,mix([143,141,87],[174,163,105],field(16)*.5+.5),(cloud(32)-.47)*7)
base=mix(base,[55,43,41],(cloud(48)-1.54)*6)
base=mix(base,[212,201,164],(cloud(61)-1.91)*6)
atlas=np.zeros((1024,1024,8),float)
atlas[:,:,3:6]=[128,128,255]
font=ImageFont.truetype('arialbd.ttf',52)
label=Image.new('L',(338,68))
ImageDraw.Draw(label).text((169,32),'Hollowmere',255,font=font,anchor='mm')
for (m,ids,uv,style),(x,y,w,h,flip,density) in zip(charts,layout):
    coords=uv*density
    if flip:coords=coords[:,:,::-1]
    for j,p in zip(ids.flat,((coords+[x+2.5,y+2.5])/1024).reshape(-1,2)):
        m.uv_layers.active.data[int(j)].uv=p
    W,H=(h,w) if flip else (w,h)
    U,V=np.meshgrid(np.arange(W)-2,np.arange(H)-2)
    a,b=uv.max((0,1))*density
    d=np.minimum.reduce([U,V,a-U,b-V])
    i,j=rng.integers(0,1024-max(W,H),2)
    if style=="flap" and a>100 and b>65:i,j=318,456
    rgb=base[i:i+H,j:j+W].copy()
    grain=rng.normal(size=(H,W))
    loop=style in ('row','flap','rear')
    rough=215 if loop else 201
    strength=12 if loop else 8
    weave=np.sin(2.65*U+np.sin(V*1.6))*np.cos(V*2.7)
    if style=='Elastic':weave=np.cos(U*2.4)*np.cos(V*1.42)
    if style in ('Hardware','Pull','Label'):
        strength=2
        rgb[:]=dict(Hardware=[138,106,64],Pull=[39,34,29],Label=[22,25,29])[style]
        rough=151 if style=='Hardware' else 182
        if style=='Label' and a>10 and b>35:
            mark=np.asarray(label.transpose(Image.Transpose.ROTATE_270).resize((int(a),int(b))))/255.
            rgb[2:2+int(b),2:2+int(a)]+=mark[::-1,:,None]*195
    else:
        if loop:rgb=rgb*.76+np.array([15,16,14])
        if style=='Binding':rgb*=.79
        # Hem, bar tacks and crossed reinforcement on the admin pocket.
        seam=np.abs(d-2)
        phase=np.where(np.minimum(U,a-U)<np.minimum(V,b-V),V,U)
        if style in ('row','rearrow') and a>45:
            seam=np.minimum(seam,abs((U+a/8)%(a/4)-a/8))
        if style=='flap' and a>60:
            seam=np.minimum(seam,np.minimum(abs(V-b*.31),abs(abs(U-a/2)*b/a-abs(V-b/2))*.82))
        if min(a,b)>8:
            rgb-=np.exp(-seam**2/1.44)[:,:,None]*31
            rgb+=((seam<.58)&(phase%3<2))[:,:,None]*[52,45,34]
        rgb+=weave[:,:,None]*(8 if loop else 12)
        rgb-=np.exp(-np.maximum(d,0))[:,:,None]*15
    rgb+=grain[:,:,None]*strength*.69
    normal=rng.normal(size=(H,W,2))*strength
    normal[:,:,0]+=weave*strength*1.4
    if flip:normal=normal[:,:,::-1]
    block=np.dstack((rgb,128+normal,128+np.sqrt(np.maximum(0,127**2-(normal**2).sum(2))),
                     rough+grain*5+weave*strength,np.zeros_like(d)))
    atlas[y:y+h,x:x+w]=block.transpose(1,0,2) if flip else block

maps={}
(root/'textures_pbr').mkdir(exist_ok=True)
for channel,index in [('BaseColor',slice(3)),('Normal',slice(3,6)),('Roughness',6),('Metalness',7)]:
    path=f'textures_pbr/{key}_{channel}.png'
    maps[channel]=path
    Image.fromarray(atlas[::-1,:,index].clip(0,255).astype('uint8')).save(root/path)
file=str(root/(key+'.fbx'))
bpy.ops.export_scene.fbx(filepath=file,axis_forward='-Z',axis_up='Y',use_space_transform=True,
    bake_space_transform=True,apply_unit_scale=False,global_scale=1/28,use_triangles=True,bake_anim=False,object_types={'MESH'})
def nodes(n,k):return [e for e in n.elems if e.id==k.encode()]
def one(n,k):return nodes(n,k)[0]
def array(n,k):return np.array(one(n,k).props[0])
data=parse_fbx.parse(file)[0]
ob=one(data,'Objects')
models={m.props[0]:m for m in nodes(ob,'Model')}
geo={m.props[0]:m for m in nodes(ob,'Geometry')}
records={}
tex=[]
tri=[]
for c in nodes(one(data,'Connections'),'C'):
    if c.props[1] not in geo:continue
    g=geo[c.props[1]]
    model=models[c.props[2]]
    name=model.props[1].split(b'\0')[0].decode()
    for e in nodes(one(model,'Properties70'),'P'):
        if e.props[0].startswith(b'Lcl '):assert np.allclose(e.props[4:],int(e.props[0]==b'Lcl Scaling'),atol=1e-6)
    v=array(g,'Vertices').reshape(-1,3)
    assert np.allclose(v*.28,[(x,z,-y) for x,y,z in (p.co for p in bpy.data.objects[name].data.vertices)],atol=1e-6)
    ix=array(g,'PolygonVertexIndex').reshape(-1,3)
    assert (ix[:,2]<0).all() and len(nodes(g,'LayerElementUV'))==1
    ix[:,2]=~ix[:,2]
    u=one(g,'LayerElementUV')
    tex.append(array(u,'UV').reshape(-1,2)[array(u,'UVIndex')].reshape(-1,3,2))
    tri.append(v[ix])
    r=v*[-.28,.28,-.28]
    records[name]=dict(part='UpperTorso',min=r.min(0).tolist(),max=r.max(0).tolist(),tris=len(ix))
t=np.concatenate(tri)+[0,.2,0]  # back to combined torso coordinates
uv=np.concatenate(tex)
bad=overlaps(uv)
print('overlap',len(bad),bad[:4],flush=True)
assert len(t)<15000 and not len(bad) and uv.min()>0 and uv.max()<1
assert np.all(abs(np.linalg.det(uv[:,1:]-uv[:,:1]))>1e-15)
rig=dict(item=key,units='m',studM=.28,axes='roblox: +X character right, +Y up, +Z back (front -Z)',
         bodyCentres=dict(UpperTorso=[0,0,0]),meshes=records)
for fn,obj in [('rig',rig),('pbr',{n:maps for n in records})]:
    (root/(fn+'.json')).write_text(json.dumps(obj,indent=2)+'\n')
def gap(center,half,r):
    q=t-center
    p=np.maximum(q.min(1),0)+np.minimum(q.max(1),0)
    n=np.maximum(abs(p)-half+r,0)*np.sign(p)
    n/=np.maximum(np.linalg.norm(n,axis=1,keepdims=True),1e-10)
    support=(q*n[:,None]).sum(2).min(1)-(abs(n)*(np.array(half)-r)).sum(1)-r
    axis=(np.maximum(q.min(1),-q.max(1))-half).max(1)
    d=np.maximum(axis,support)
    print('gap',center,d.min(),q[d.argmin()],flush=True)
    assert d.min()>0
    # Optimize only triangles whose support bound beats the nearest vertex.
    from scipy.optimize import minimize
    inner=np.array(half)-r
    best=np.linalg.norm(np.maximum(abs(q)-inner,0),axis=2).min()-r
    for a,b,c in q[d<best-1.e-8]:
        def distance(u):
            return np.linalg.norm(np.maximum(abs(a+u[0]*(b-a)+u[1]*(c-a))-inner,0))-r
        res=minimize(distance,[.33,.33],method='SLSQP',bounds=[(0,1)]*2,
                     constraints=dict(type='ineq',fun=lambda u:1-u.sum()),tol=1e-11)
        best=min(best,res.fun)
    print("minimum",best,flush=True)
    return best
torso=gap([0,0,0],[1,1,.5],.065)
head=gap([0,1.6,0],[.6]*3,.255)
arm=min(gap([s*1.53,0,0],[.5,1,.5],.065) for s in [-1,1])
size=np.ptp(t.reshape(-1,3),axis=0)
print('dimensions',size,flush=True)
assert min(torso,head,arm)>0
for o in objects:
    o.location.z=.2*.28  # preview about the full torso centre after export
    mat=o.data.materials[0]
    mat.use_nodes=True
    tree=mat.node_tree
    bs=tree.nodes.get('Principled BSDF')
    for ch,path in maps.items():
        node=tree.nodes.new('ShaderNodeTexImage')
        node.image=bpy.data.images.load(str(root/path),check_existing=True)
        if ch!='BaseColor':node.image.colorspace_settings.name='Non-Color'
        out=node.outputs[0]
        if ch=='Normal':
            normal=tree.nodes.new('ShaderNodeNormalMap')
            tree.links.new(out,normal.inputs['Color'])
            out=normal.outputs[0]
        tree.links.new(out,bs.inputs[{'BaseColor':'Base Color','Metalness':'Metallic'}.get(ch,ch)])
def block(p,d,r,col):
    bpy.ops.mesh.primitive_cube_add(size=.28,location=Vector(p)*.28)
    o=bpy.context.object
    o.scale=d
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    mod=o.modifiers.new('Edges','BEVEL')
    mod.width=r*.28
    mod.segments=12
    o.modifiers.new('Normals','WEIGHTED_NORMAL')
    m=bpy.data.materials.new('Studio')
    m.use_nodes=True
    m.node_tree.nodes.get('Principled BSDF').inputs['Base Color'].default_value=(*col,1)
    o.data.materials.append(m)
    return o
def mannequin():
    fabric=(.235,.285,.246)
    block((0,0,0),(2,1,2),.065,fabric)
    block((0,0,1.6),(1.2,)*3,.255,(.86,.57,.41))
    arms=[]
    for s in [-1,1]:
        arms.append(block((s*2.03,0,.79),(2,1,1),.065,fabric))
        block((s*.19,-.6,1.59),(.078,.02,.103),.009,(.046,.029,.018))
        block((s*.5,0,-1.69),(.993,.99,1.37),.048,(.046,.065,.09))
    block((0,-.6,1.32),(.223,.018,.022),.008,(.055,.03,.021))
    return arms
sc=bpy.context.scene
sc.view_settings.exposure=-1.22
sc.render.engine='CYCLES'
sc.cycles.samples=10
sc.cycles.use_denoising=True
sc.cycles.max_bounces=3
sc.render.resolution_x=sc.render.resolution_y=900
sc.render.resolution_percentage=100
sc.world=bpy.data.worlds.new('Studio')
sc.world.color=(.24,.26,.29)
def aim(o,target):o.rotation_euler=(Vector(target)-o.location).to_track_quat('-Z','Y').to_euler()
for pos,power,r in [((-.65,-.85,1.55),48,.95),((1,-.6,.47),30,.72),((.15,1,1.28),58,.65),((0,-.8,.31),11,.55)]:
    bpy.ops.object.light_add(type='AREA',location=pos)
    l=bpy.context.object
    l.data.energy=power
    l.data.shape='DISK'
    l.data.size=r
    aim(l,(0,0,0))
bpy.ops.object.camera_add()
cam=sc.camera=bpy.context.object
cam.data.type='ORTHO'
prev=root/'previews'
prev.mkdir(exist_ok=True)
for view,vec in [('34',(.51,-1,.226)),('front',(0,-1,0)),('left',(1,0,0)),('back',(0,1,0)),('closeup',(.34,-1,.28))]:
    if view=='34':
        arms=mannequin()
        stand=[o for o in sc.objects if o.type=='MESH' and o not in objects]
    for o in arms:o.hide_render=view=='left'
    if view=='closeup':
        for o in stand:o.hide_render=True
    target=Vector((0,0,-.013 if view=='34' else .023))
    cam.data.ortho_scale=.28*dict(closeup=2.52,front=2.38,left=2.38,back=2.38).get(view,2.20)
    cam.location=target+Vector(vec)*2
    cam.data.type='ORTHO'
    if view=='34':
        target=Vector((-.042,0,-.021))*.28
        cam.data.type='PERSP'
        cam.data.lens=36*8.6/2.39
        cam.location=target+Vector(vec).normalized()*(8.6*.28)
    aim(cam,target)
    sc.render.filepath=str(prev/f'preview_{view}.png')
    bpy.ops.render.render(write_still=True)
    if '--' in sys.argv and view=='closeup':
        refs=Path(sys.argv[sys.argv.index('--')+1]).resolve()
        assert root.parents[2] not in [refs,*refs.parents]
        pictures=[refs/'queue/refs/vests/vest-01.png']+[prev/f'preview_{v}.png' for v in ['34','front','left','back']]
        sheet=Image.new('RGB',(4500,900))
        for j,path in enumerate(pictures):
            if path.exists():
                im=Image.open(path).convert('RGB')
                im.thumbnail((900,900))
                sheet.paste(im,(j*900,(900-im.height)//2))
        sheet.save(refs/f'compare_{key}.png')

