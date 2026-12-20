"""Hollowmere. Run with Blender 5.3 -b -t 8 -P this_file."""
from pathlib import Path
import bpy, numpy as np, OpenImageIO as oi, json, math, sys
from mathutils import Vector
from io_scene_fbx import parse_fbx
root=Path(__file__).resolve().parent
item=root.name
bpy.ops.wm.read_factory_settings(use_empty=True)
groups={}
tiles=[]
def unit(v):return v/np.linalg.norm(v)
# Sweep a rounded section. The first face spans the width on the outside.
def sweep(group,path,axis,w,d,r,kind='cloth',steps=2):
    p=np.array(path,float)
    widths=np.broadcast_to(w,len(p))
    depths=np.broadcast_to(d,len(p))
    rings=[]
    for i,c in enumerate(p):
        t=unit(p[min(i+1,len(p)-1)]-p[max(i-1,0)])
        b=unit(np.cross(t,axis))
        a=np.cross(b,t)
        W,D=widths[i]/2,depths[i]/2
        R=min(r,W*.98,D*.98)
        ring=[]
        for j,(u,v) in enumerate([(1,1),(-1,1),(-1,-1),(1,-1)]):
            for h in range(steps+1):
                ang=(j+h/steps)*math.pi/2
                ring.append(c+a*(u*(W-R)+R*math.cos(ang))+b*(v*(D-R)+R*math.sin(ang)))
        rings.append(ring)
    verts,faces,uvs=groups.setdefault(group,([],[],[]))
    n=len(ring)
    base=len(verts)
    verts.extend(np.array(rings).reshape(-1,3))
    def add(indices,coords,tile):
        for j in range(1,len(indices)-1):
            order=[0,j,j+1]
            faces.append([base+indices[k] for k in order])
            uvs.append((tile,np.array([coords[k] for k in order])))
    # Broad sides and binding strips get separate charts to preserve scale on tapers.
    y=np.r_[0,np.cumsum(np.linalg.norm(np.diff(p,axis=0),axis=1))]
    for j in range(4):
        start=j*(steps+1)+steps//2
        ids=[(start+h)%n for h in range(steps+2)]
        lines=np.array(rings)[:,ids]
        x=np.c_[np.zeros(len(p)),np.cumsum(np.linalg.norm(np.diff(lines,axis=1),axis=2),axis=1)]
        width=x[:,-1].max()
        x+=(width-x[:,-1:])/2
        style=kind if j==0 else ('cloth' if kind in ('plate','wing','strap') else kind)
        tile=len(tiles)
        tiles.append((width,y[-1],style,j))
        for i in range(len(p)-1):
            for k in range(len(ids)-1):
                q=[(i,k),(i,k+1),(i+1,k+1),(i+1,k)]
                add([l*n+ids[m] for l,m in q],[(x[l,m],y[l]) for l,m in q],tile)
    for i in [0,len(p)-1]:
        t=unit(p[1]-p[0] if not i else p[-1]-p[-2])
        b=unit(np.cross(t,axis))
        xy=(np.array(rings[i])-p[i])@np.array([np.cross(b,t),b]).T
        if not i:xy[:,0]*=-1
        xy-=xy.min(0)
        idx=list(range(n)) if i else list(reversed(range(n)))
        tiles.append((*xy.max(0),kind if kind in ('poly','rubber','cord','trim') else 'cloth',4))
        add([i*n+k for k in idx],xy[idx],len(tiles)-1)

X=(1,0,0)
def block(c,w,d,h,k='poly',r=.006,ang=0,steps=1):
    a=np.array([math.cos(ang),0,-math.sin(ang)])
    v=np.array([math.sin(ang),0,math.cos(ang)])
    if c[2]<0:c=(c[0],c[1],c[2]+.051)
    sweep('Hardware' if k=='poly' else 'Details',[c-v*h/2,c+v*h/2],a,w,d,r,k,steps)

for f in [1,-1]:
    # f=1 faces camera. Relative origin is the centre of the combined torso.
    Z=[-.927,-.919,-.893,-.852,-.79,.416,.48,.795,.846,.872,.88]
    W=[1.016,1.10,1.16,1.19,1.20,1.20,1.18,.87,.82,.75,.68]
    D=[.09,.125,.144,.15,.15,.15,.15,.15,.144,.125,.09]
    sweep('Bags',[(0,-f*.591,z*1.044+.069) for z in Z],(-f,0,0),np.array(W)*1.04,D,.027,'plate',4)
    for s in [-1,1]:
        # Return of cummerbund around each flank
        path=[(.797,-.599),(.848,-.599),(.989,-.599),(1.034,-.585),(1.056,-.553),(1.061,-.51),(1.061,0),(1.061,.51),(1.056,.553),(1.034,.585),(.989,.599),(.80,.599),(.55,.599)]
        if f==1:
            sweep('Cummerbund',[(s*x,y,-.344) for x,y in path],(0,0,s),
                  [.69,.79,.82,.82,.82,.82,.82,.82,.82,.82,.82,.82,.76],.077,.013,'wing')
            for z in [-.185,-.605]:
                block((s*.641,-.602,z),.129,.065,.201,'strap',.012)
                block((s*.772,-.602,z),.102,.065,.201,'strap',.012)
            block((s*.707,-.604,-.395),.111,.055,.618,'poly',.013,steps=2)
            block((s*.70,-.64,-.395),.064,.058,.63,'poly',.029,steps=3)
            for z in [-.096,-.32,-.47,-.695]:
                block((s*.70,-.64,z),.075,.066,.023,'poly',.022,steps=2)
            block((s*.662,-.643,-.395),.112,.044,.087)
            block((s*.637,-.671,-.41),.028,.028,.065,'cord',.013)
            block((s*.637,-.671,-.52),.027,.027,.154,'rubber',.012)
            block((s*.637,-.671,-.618),.039,.039,.045,'cord',.017)
            block((s*.637,-.67,-.667),.015,.016,.06,'cord')
            # shoulder roll, over top and down back
            pad=[(.752,-.596,.924),(.752,-.59,1.029),(.752,-.535,1.067),(.75,-.39,1.067),(.75,.39,1.067),(.752,.535,1.067),(.752,.59,1.029),(.752,.596,.924)]
            sweep('Shoulders',[(s*x,y,z) for x,y,z in pad],(-1,0,0),.264,.092,.032,'strap',4)
            for y in [-.27,.27]:
                sweep('Details',[(s*.75,y-.054,1.067),(s*.75,y+.054,1.067)],X,.274,.107,.035,'trim',3)
        strap=[(.444,.681,.576),(.541,.681,.796),(.697,.658,.93),(.752,.647,1.043),(.752,.55,1.117),(.75,.39,1.117),(.75,0,1.117)]
        sweep('Shoulders',[(s*x,-f*y,z) for x,y,z in strap],(-f,0,0),.19,.049,.01,'strap')
        if f==1:
            A=s*.39
            def clip(x,z,w,h,d=.054,y=-.723,k='poly'):
                block((s*(.55+x*.925+z*.38),y,.816+z*.925-x*.38),w,d,h,k,.009,A,2)
            clip(0,0,.283,.113)
            for i in [-1,1]:
                clip(.125*i,0,.031,.146,.069)
                clip(0,.047*i,.225,.019,.027,-.761)
                for j in range(3):clip(i*(.062+j*.019),0,.009,.064,.012,-.763)
            clip(0,-.038,.066,.071,.036,-.77)
            for z,h,w,k in [(.727,.048,.019,'cord'),(.654,.104,.026,'rubber'),(.584,.04,.038,'cord')]:
                block((s*.528,-.771,z),w,w,h,k,w*.45,steps=2)
# Pack independent, padded rectangles in descending shelf height.
def pack(scale):
    rects=[]
    for i,(w,h,k,j) in enumerate(tiles):
        density=scale*(1 if k in ('plate','wing','strap') else .61)
        a,b=[max(2,math.ceil(c*density)) for c in (w,h)]
        rects.append((min(a,b),max(a,b),i,a>b))
    shelves=[]
    loc={}
    end=0
    for h,w,i,rot in sorted(rects,reverse=True):
        if w+4>1024:return
        for row in shelves:
            if row[2]+w+4<=1024 and h<=row[1]:break
        else:
            row=[end,h,0]
            shelves.append(row)
            end+=h+4
            if end>1024:return
        loc[i]=(row[2]+2,row[0]+2,w,h,rot)
        row[2]+=w+4
    return loc
for scale in range(310,50,-2):
    loc=pack(scale)
    if loc:break
print('Atlas',scale,len(tiles),flush=True)
rng=np.random.default_rng(411)
grid=rng.random((512,512))
def noise(x,y):
    i,j=np.floor(x).astype(int)%511,np.floor(y).astype(int)%511
    u,v=x%1,y%1
    u=u*u*(3-2*u)
    v=v*v*(3-2*v)
    return (grid[j,i]*(1-u)+grid[j,i+1]*u)*(1-v)+(grid[j+1,i]*(1-u)+grid[j+1,i+1]*u)*v
def camo(x,y):
    x=x+noise(x*7,y*10)*.084+noise(x*28,y*44)*.021
    y=y+noise(x*5,y*8)*.058+noise(x*30,y*37)*.017
    a=noise(x*3,y*4)
    b=noise(x*6+55,y*9)
    c=noise(x*11,y*22)*.72+noise(x*23,y*38)*.28
    mix=lambda z:np.clip(z*50+.5,0,1)[...,None]
    col=np.array([120,94,71])+a[...,None]*[65,65,57]
    col+=mix(.53-b*.7-a*.3)*([82,101,64]+a[...,None]*[56,50,37]-col)
    col+=mix(c-.723)*([66,49,45]-col)
    return col+mix(.269-c)*([211,201,170]-col)
maps={k:np.zeros((1024,1024,3),np.uint8) for k in ['BaseColor','Normal','Roughness','Metalness']}
maps['Normal'][:]=[128,128,255]
maps['Roughness'][:]=190
taken=np.zeros((1024,1024),bool)
for i,(W,H,k,j) in enumerate(tiles):
    l,b,w,h,rot=loc[i]
    sl=np.s_[b-2:b+h+2,l-2:l+w+2]
    assert not taken[sl].any()
    taken[sl]=True
    v,u=np.mgrid[-2:h+2,-2:w+2]+.5
    x,y=(v/h,1-u/w) if rot else (u/w,v/h)
    x,y=x*W,y*H
    yarn=np.cos(u*2.7+v*.45)*np.cos(v*2.65)+rng.normal(0,.37,u.shape)
    height=yarn*.21
    shade=yarn*14
    rough=199
    if k in ['poly','rubber','cord','trim']:
        col=np.array(dict(poly=[138,106,64],rubber=[32,31,27],cord=[105,84,59],trim=[120,101,70])[k])
        if k in ['poly','rubber']:
            height*=.23
            shade*=.28
            rough=155
            shade-=15
    else:
        col=camo(x*.91+rng.uniform(0,20),y+rng.uniform(0,20))*[.84,.87,.86]
    if k in ['plate','wing','strap','trim']:
        edge=np.minimum(x,W-x)
        seam=np.exp(-((edge-.018)*scale)**2)
        shade+=seam*(np.where(y%.019<.013,22,-42))-26*np.exp(-((edge-.024)*scale)**2)
        height+=seam*.23
    if k=='strap' and H>1.3:
        cross=np.minimum(abs(x-y-.017),abs(W-x-y-.017))
        shade+=np.where((y<.153)&(y>.012)&(edge>.014),np.exp(-(cross/.003)**2)*45-20,0)
    if k in ['plate','wing']:
        if k=='plate':
            xx,yy=x-W/2,y-.079
            pitch=.187
            row=np.round(yy/.14)
            allow=np.where(row>=11,.185,np.where(row>=9,.39,.59))
            mask=(row!=10)&(abs(xx)<allow)&(row>=0)&(row<=12)
        else:
            xx,yy=y-.124,x-W/2
            pitch=.183
            row=np.round(yy/.14)
            mask=(abs(row)<=2)&(xx>-.09)
        if k=="plate":
            shade-=np.exp(-((yy-1.4)/.005)**2)*39
        dx=np.maximum(abs(xx%pitch-pitch/2)-.067,0)
        dist=np.hypot(dx,yy-row*.14)
        slot=np.exp(-(dist/.006)**2)*mask
        shade-=slot*67
        height-=slot*1.58
        shade+=np.exp(-((dist-.009)/.004)**2)*mask*9
    gy,gx=np.gradient(height)
    n=np.stack([-gx,-gy,np.ones_like(gx)],axis=-1)
    maps['Normal'][sl]=np.clip(128+127*n/np.linalg.norm(n,axis=2,keepdims=True),0,255)
    maps['BaseColor'][sl]=np.clip(col+shade[...,None],0,255)
    maps['Roughness'][sl]=np.clip(rough+yarn[...,None]*9,0,255)
def save(file,arr):
    out=oi.ImageOutput.create(str(file))
    out.open(str(file),oi.ImageSpec(arr.shape[1],arr.shape[0],3,oi.UINT8))
    out.write_image(np.ascontiguousarray(arr))
    out.close()
(root/'textures_pbr').mkdir(exist_ok=True)
paths={}
images={}
for k,m in maps.items():
    paths[k]=f'textures_pbr/{item}_{k}.png'
    save(root/paths[k],m[::-1])
    images[k]=bpy.data.images.load(str(root/paths[k]))
    if k!='BaseColor':images[k].colorspace_settings.name='Non-Color'
objects={}
for group,(verts,faces,uvs) in groups.items():
    name='UpperTorso_'+group
    me=bpy.data.meshes.new(name)
    me.from_pydata((np.array(verts)-[0,0,.2])*.28,[],faces)
    layer=me.uv_layers.new()
    data=[]
    for i,coords in uvs:
        l,b,w,h,rot=loc[i]
        xy=coords/tiles[i][:2]
        if rot:xy=np.stack((1-xy[:,1],xy[:,0]),1)
        data.extend((xy*[w,h]+[l,b])/1024)
    layer.data.foreach_set('uv',np.array(data,np.float32).ravel())
    xy=np.array(data).reshape(-1,3,2)
    a,b=xy[:,1]-xy[:,0],xy[:,2]-xy[:,0]
    assert (a[:,0]*b[:,1]-a[:,1]*b[:,0]>0).all()
    me.update()
    for face in me.polygons:face.use_smooth=True
    me.set_sharp_from_angle(angle=1.05)
    ob=bpy.data.objects.new(name,me)
    bpy.context.collection.objects.link(ob)
    objects[name]=ob
    ob.select_set(True)
    mat=bpy.data.materials.new(name)
    mat.use_nodes=True
    tree=mat.node_tree
    bs=tree.nodes.get('Principled BSDF')
    for key,socket in [('BaseColor','Base Color'),('Roughness','Roughness'),('Normal','Normal'),('Metalness','Metallic')]:
        node=tree.nodes.new('ShaderNodeTexImage')
        node.image=images[key]
        if key=='Normal':
            normal=tree.nodes.new('ShaderNodeNormalMap')
            tree.links.new(node.outputs[0],normal.inputs['Color'])
            node=normal
        tree.links.new(node.outputs[0],bs.inputs[socket])
    me.materials.append(mat)
def write(file,obj):(root/file).write_text(json.dumps(obj,indent=2)+'\n')
write('pbr.json',{n:paths for n in objects})
file=str(root/(item+'.fbx'))
bpy.ops.export_scene.fbx(filepath=file,axis_forward='-Z',axis_up='Y',bake_space_transform=True,
    apply_unit_scale=False,global_scale=1/28,use_triangles=True,bake_anim=False,object_types={'MESH'},use_selection=True,path_mode='RELATIVE')
fbx=parse_fbx.parse(file)[0]
def children(node,key):return [e for e in node.elems if e.id==key]
records=children(fbx,b'Objects')[0]
meshes={}
points=[]
for model in children(records,b'Model'):
    for prop in children(children(model,b'Properties70')[0],b'P'):
        if prop.props[0] in [b'Lcl Translation',b'Lcl Rotation',b'Lcl Scaling']:
            assert np.allclose(prop.props[4:],int(prop.props[0]==b'Lcl Scaling'),atol=1e-6)
for mesh in children(records,b'Geometry'):
    mid=next(c.props[2] for c in children(children(fbx,b'Connections')[0],b'C') if c.props[1]==mesh.props[0])
    name=next(m for m in children(records,b'Model') if m.props[0]==mid).props[1].split(b'\0')[0].decode()
    xyz=np.array(children(mesh,b'Vertices')[0].props[0]).reshape(-1,3)
    idx=np.array(children(mesh,b'PolygonVertexIndex')[0].props[0]).reshape(-1,3)
    assert (idx[:,2]<0).all()
    idx[:,2]=~idx[:,2]
    assert len(children(mesh,b'LayerElementUV'))==1
    uv=children(mesh,b'LayerElementUV')[0]
    uvp=np.array(children(uv,b'UV')[0].props[0]).reshape(-1,2)[children(uv,b'UVIndex')[0].props[0]]
    assert np.allclose(uvp,[tuple(l.uv) for l in objects[name].data.uv_layers.active.data],atol=1e-6)
    assert np.allclose(xyz*.28,[(v.co.x,v.co.z,-v.co.y) for v in objects[name].data.vertices],atol=1e-6)
    pos=xyz*[-.28,.28,-.28]
    meshes[name]=dict(part='UpperTorso',min=pos.min(0).tolist(),max=pos.max(0).tolist(),tris=len(idx))
    points.extend(xyz[idx])
write('rig.json',dict(item=item,units='m',studM=.28,axes='roblox: +X character right, +Y up, +Z back (front -Z)',bodyCentres={'UpperTorso':[0,0,0]},meshes=meshes))
t=np.array(points)+[0,.2,0]
def gap(c,d):
    q=t-c
    delta=(np.maximum(q.min(1),-q.max(1))-d).max(1)
    if delta.min()<0:print(t[delta.argmin()])
    return delta.min()
body=gap([0,0,0],[1,1,.5])
head=gap([0,1.6,0],[.6]*3)
width,height,depth=np.ptp(t.reshape(-1,3),axis=0)
print('RESULT',len(t),body,head,width,height,depth,flush=True)
arm=min(gap([s*1.61,0,0],[.5,1,.5]) for s in [-1,1])
assert len(t)<15000 and body>0 and head>0 and arm>0 and width<2.2
print('Arm gap',arm)
sc=bpy.context.scene
sc.render.engine='CYCLES'
sc.cycles.samples=6
sc.cycles.max_bounces=3
sc.cycles.use_denoising=True
sc.view_settings.exposure=-1.22
sc.render.resolution_x=sc.render.resolution_y=900
sc.render.resolution_percentage=100
sc.world=bpy.data.worlds.new('Studio')
sc.world.color=(.12,.16,.22)
sc.world.use_nodes=True
sc.world.node_tree.nodes.get("Background").inputs[0].default_value=(.06,.091,.15,1)
def aim(o,target):o.rotation_euler=(Vector(target)-o.location).to_track_quat('-Z','Y').to_euler()
for pos,power,r in [((-.65,-.85,1.3),48,.95),((1,-.4,.51),22,.72),((.15,1,1),58,.65),((0,-.8,0),11,.55)]:
    bpy.ops.object.light_add(type='AREA',location=pos)
    lamp=bpy.context.object
    lamp.data.energy=power
    lamp.data.shape='DISK'
    lamp.data.size=r
    aim(lamp,(0,0,0))
bpy.ops.object.camera_add()
cam=sc.camera=bpy.context.object
cam.data.type='ORTHO'
def proxy(x,y,z,w,d,h,r,color):
    bpy.ops.mesh.primitive_cube_add(size=1,location=(.28*x,.28*y,.28*(z-.2)))
    o=bpy.context.object
    o.dimensions=np.array([w,d,h])*.28
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    bevel=o.modifiers.new('Edges','BEVEL')
    bevel.width=r*.28
    bevel.segments=10
    o.modifiers.new('Face normals','WEIGHTED_NORMAL')
    m=bpy.data.materials.new('Proxy')
    m.use_nodes=True
    m.node_tree.nodes.get('Principled BSDF').inputs['Base Color'].default_value=(*color,1)
    o.data.materials.append(m)
    return o
cloth=(.17,.205,.168)
ink=(.04,.025,.02)
proxy(0,0,0,2,1,2,.065,cloth)
proxy(0,0,1.6,1.2,1.2,1.2,.19,(.86,.57,.41))
arms=[]
for s in [-1,1]:
    arms.append(proxy(s*1.61,0,0,1,1,2,.07,cloth))
    proxy(s*.215,-.603,1.56,.075,.02,.104,.01,ink)
proxy(0,-.603,1.32,.24,.02,.024,.009,ink)
(root/'previews').mkdir(exist_ok=True)
for view,vec,size in [('34',(.49,-1,.201),2.56),('front',(0,-1,0),2.68),('left',(1,0,0),2.65),('back',(0,1,0),2.68),('closeup',(.61,-1,.55),2.76)]:
    arms[1].hide_render=view in ('34','left')
    arms[0].hide_render=view=='34'
    if view=='back':arms[1].hide_render=False
    if view=='closeup':
        for ob in sc.objects:
            if ob.type=='MESH' and ob.name not in objects:ob.hide_render=True
    target=Vector((0,-.023 if view=='34' else 0,-.044))
    cam.data.type='PERSP' if view=='34' else 'ORTHO'
    cam.location=target+Vector(vec)*(1.55 if view=='34' else 2)
    cam.data.lens=cam.data.sensor_width*(cam.location-target).length/(size*.28)
    cam.data.ortho_scale=size*.28
    aim(cam,target)
    sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
    bpy.ops.render.render(write_still=True)
    if '--draft' in sys.argv:break
if '--compare' in sys.argv:
    refs=root.parents[3]/'gear-refs'
    def crop(path):
        inp=oi.ImageInput.open(str(path))
        a=inp.read_image(format=oi.UINT8)[:,:,:3]
        inp.close()
        n=min(a.shape[:2])
        y,x=[(d-n)//2 for d in a.shape[:2]]
        return a[y:y+n,x:x+n][:900,:900] if n==900 else a[y:y+n,x:x+n][np.linspace(0,n-1,900).astype(int)][:,np.linspace(0,n-1,900).astype(int)]
    arr=np.concatenate([crop(refs/'queue/refs/vests/vest-05.png')]+[crop(root/'previews'/f'preview_{v}.png') for v in ['34','front','left','back']],1)
    save(refs/f'compare_{item}.png',arr.reshape(450,2,2250,2,3).mean((1,3)).astype(np.uint8))

