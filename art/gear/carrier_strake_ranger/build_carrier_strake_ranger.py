"""Blender 5.3 -b -t 6 -P build_carrier_strake_ranger.py"""
import bpy,bmesh,json,sys
from pathlib import Path
import numpy as np
from mathutils import Vector
from math import sin,cos,pi
root=Path(__file__).resolve().parent
item='carrier_strake_ranger'
bpy.ops.wm.read_factory_settings(use_empty=True)
sc=bpy.context.scene
charts=[]
groups={}
# Each run is a sequence of rulings (left, right, outward unit normal).
# Roll the selvage towards the lining, then close with a separate binding strip.
def run(g,rows,t,style='',roll=.009):
    V,F,U=groups.setdefault(g,([],[],[]))
    def chart(w,h,kind):
        charts.append([w,h,g,kind])
        return len(charts)-1
    def face(ids,c,uv):
        F.append(ids)
        U.append((c,uv))
    a,b,n=np.array(rows,float).transpose(1,0,2)
    mid=(a+b)/2
    y=np.r_[0,np.cumsum(np.linalg.norm(np.diff(mid,axis=0),axis=1))]
    w=np.linalg.norm(a-b,axis=1)
    r=min(roll,t*.35,w.min()*.15)
    W=w.max()
    edges=[]
    for sign in [1,-1]:
        C=chart(W,y[-1],style if sign==1 else '')
        grid=[]
        for j,(A,B,N) in enumerate(zip(a,b,n)):
            line=[]
            for k,f in enumerate([0,r/w[j],.5,1-r/w[j],1]):
                d=t/2-(r if k in (0,4) else 0)
                line.append(len(V))
                V.append(A+(B-A)*f+N*sign*d)
            grid.append(line)
            if j:
                for k in range(4):
                    face([grid[jj][kk] for jj,kk in [(j-1,k),(j-1,k+1),(j,k+1),(j,k)]],C,
                         [([0,r,W/2,W-r,W][kk],y[jj]) for jj,kk in [(j-1,k),(j-1,k+1),(j,k+1),(j,k)]])
        edges.append(grid[0][:-1]+[l[-1] for l in grid[:-1]]+grid[-1][:0:-1]+[l[0] for l in grid[:0:-1]])
    E,D=edges
    for start,end in zip([0,4,3+len(rows),7+len(rows)],[4,3+len(rows),7+len(rows),len(E)]):
        P=E+[E[0]]
        Q=D+[D[0]]
        X=np.r_[0,np.cumsum([np.linalg.norm(V[P[i]]-V[P[i+1]]) for i in range(start,end)])]
        C=chart(X[-1],t,'edge')
        for i in range(start,end):
            l,h=X[i-start:i-start+2]
            face([P[i],P[i+1],Q[i+1],Q[i]],C,[(l,0),(h,0),(h,t),(l,t)])
def panel(g,side,d,t,rows,style='rim'):
    run(g,[((x,d*side,z),(u,d*side,z),(0,side,0)) for z,x,u in rows],t,style)
def rect(g,s,x,z,w,h,d,t,style='rim'):
    panel(g,s,d,t,[(Z,x-w/2,x+w/2) for Z in [z-h/2,z+h/2]],style)
for s in [-1,1]:
    # bottom to collar, with the two upper lobes continued into the shoulder covers
    panel('Cordura',s,.58,.13,[(z,-w,w) for z,w in [(-.951,.565),(-.935,.596),(-.89,.604),(-.06,.604),(.32,.566),(.747 if s<0 else .66,.564 if s<0 else .61)]],'')
    if s>0:
        panel('Cordura',s,.58,.129,[(.657,-.61,.61),(.89,-.68,.68),(.927,-.65,.65)],'')
        rect('Loop',s,0,.36,.83,.36,.656,.026,'cross')
    rect('Loop',s,0,-.542,1.078,.754,.658,.033,'channels')
    for q in [-1,1]:
        def row(z,l,h,y=-.62,ny=-1,nz=0):
            return ((q*l,y,z),(q*h,y,z),(0,ny,nz))
        if s<0:
            rows=[row(.493,.549,.563),row(.62,.399,.578),row(.744,.184,.639),row(.755,.242,.646),row(.78,.28,.655),row(.821,.312,.67),row(.88,.341,.704),row(.94,.364,.735)]
        else:
            rows=[row(.655,.38,.582,.623,1),row(.91,.466,.699,.623,1),row(.94,.364,.735,.62,1)]
        for i in range(1,6):
            ang=i*pi/10
            rows.append(row(.94+.113*sin(ang),.364+.249*sin(ang),.735+.145*sin(ang),s*(.507+.113*cos(ang)),s*cos(ang),sin(ang)))
        rows.append(row(1.053,.613,.88,0,0,1))
        run('Cordura',rows,.076,'rim',.016)
        # band wraps with a radius at each corner
        path=[(.475,.675,0),(.612,.623,0),(.69,.539,0),(.944,.533,0)]
        path.extend((.944+.079*sin(i*pi/12),.454+.079*cos(i*pi/12),i*pi/12) for i in range(1,7))
        path.append((1.023,0,pi/2))
        run('Elastic',[((q*x,s*y,-.787),(q*x,s*y,-.295),(q*sin(f),s*cos(f),0)) for x,y,f in path],.025,'band')
        # split cummerbund closure
        panel('Loop',s,.711,.048,[(z,*sorted((q*l,q*.538))) for z,l in [(-.802,.174),(-.724,.103),(-.365,.103),(-.286,.174)]],'flap')
        if s<0:
            run('Webbing',[((q*(x-.037),-.739,z+.029),(q*(x+.037),-.739,z-.029),(0,-1,0)) for z,x in [(-.353,.072),(-.255,.147)]],.018,'rim')
            run('Webbing',[row(z+.091,.348,.492,-d) for z,d in [(.053,.65),(.067,.682),(.098,.693),(.238,.669),(.329,.69),(.401,.658),(.428,.655)]],.026,'tab')
            rect('Webbing',-1,q*.426,.327,.119,.356,.649,.016,'')
# continuous lower pocket behind both wings
rect('Loop',-1,0,-.543,1.025,.472,.686,.028)
for q in [-1,1]:
    for j in range(3):
        def sleeve(z,d,w):
            if not j:return ((q*(.8-w),-d,z),(q*(.8+w),-d,z),(0,-1,0))
            c=-.283 if j==1 else .166
            return ((q*(d+.487),c-w,z),(q*(d+.487),c+w,z),(q,0,0))
        run('Webbing',[sleeve(z,d,w) for z,d,w in [(-.924,.555,.093),(-.908,.565,.102),(-.805,.552,.101),(-.772,.555,.098),(-.336,.556,.098),(-.256,.569,.103),(-.137,.574,.103),(-.119,.562,.1)]],.022,'sleeve')
        run('Elastic',[sleeve(-.916,.533,.094),sleeve(-.124,.535,.096)],.014,'')

rect('Loop',-1,0,.251,.632,.475,.657,.026,'cross')
# Dedicated padded rectangles. Rotate tall islands for shelf packing.
N=1024
def pack(scale):
    dims=[(int(w*scale)+1,int(h*scale)+1) for w,h,*_ in charts]
    x=y=H=0
    slots={}
    for i in sorted(range(len(dims)),key=lambda i:-min(dims[i])):
        w,h=dims[i]
        W,L=max(w,h)+6,min(w,h)+6
        if x+W>N:
            x=0
            y+=H
            H=0
        if y+L>N or W>N:return
        slots[i]=(x+3,y+3,w,h)
        x+=W
        H=max(H,L)
    return slots
for scale in range(220,40,-2):
    slots=pack(scale)
    if slots:break
print('Atlas density',scale,flush=True)
rng=np.random.default_rng(42)
base=np.zeros((N,N,3))
height=np.zeros((N,N))
rough=np.zeros_like(height)
used=np.zeros_like(height)
for i,(X,Y,w,h) in slots.items():
    W,H,g,kind=charts[i]
    v,u=np.mgrid[-3:h+3,-3:w+3]+.5
    noise=rng.normal(size=v.shape)
    edge=np.minimum.reduce([u,v,w-u,h-v])
    grain=np.sin(2.85*u)*np.cos(2.85*v)
    value=noise*3+grain*3
    bump=noise*.055+grain*.08
    if g=='Loop':
        value=noise*4
        bump=noise*.088
    if g in ('Webbing','Elastic'):
        rib=np.cos(v*2.08 if kind!='band' else u*2.08)
        value+=rib*3
        bump+=rib*.085
    def seam(dist,along):
        groove=np.exp(-(dist/1.05)**2)
        thread=np.exp(-(dist/.56)**2)*(np.cos(along*1.63)>-.54)
        return groove,thread
    groove=thread=0
    if kind and kind!='edge':
        groove,thread=seam(edge-min(3.2,min(w,h)*.15),np.where(np.minimum(u,w-u)<np.minimum(v,h-v),v,u))
        if kind=='cross':
            A,B=seam(np.minimum(abs(u/w-v/h),abs(1-u/w-v/h))*h,u*1.25)
            groove+=A*.65
            thread+=B*.65
        if kind=='channels':
            groove+=np.exp(-(((u+w/12)%(w/6)-w/12)/1.2)**2)
        if kind=='flap':
            groove+=1.15*np.exp(-((edge-6)/1.8)**2)
        if kind in ('sleeve','tab'):
            A,B=seam(np.minimum(v,h-v)-h*.165,u)
            groove+=A
            thread+=B
    color={'Webbing':[94,98,80],'Loop':[98,103,96],'Cordura':[90,96,90],'Elastic':[75,74,65]}[g]
    c=color+(value-17*groove+23*thread-7*np.exp(-abs(edge)))[...,None]
    b=bump-.23*groove+.22*thread
    area=np.s_[Y-3:Y+min(h,w)+3,X-3:X+max(w,h)+3]
    assert not used[area].any()
    used[area]=1
    base[area]=c if w>=h else c.transpose(1,0,2)
    height[area]=b if w>=h else b.T
    rough[area]=(.91 if g=='Loop' else .79)+.027*(noise if w>=h else noise.T)
dy,dx=np.gradient(height)
norm=np.dstack((-dx,-dy,np.ones_like(dx)))
norm/=np.linalg.norm(norm,axis=2,keepdims=True)
paths={}
(root/'textures_pbr').mkdir(exist_ok=True)
for k,arr in [('BaseColor',base/255),('Metalness',used*0),('Roughness',rough),('Normal',norm*.5+.5)]:
    im=bpy.data.images.new(k,N,N,alpha=False)
    im.colorspace_settings.name='Non-Color'
    rgba=np.ones((N,N,4),np.float32)
    rgba[:,:,:3]=arr if arr.ndim==3 else arr[...,None]
    im.pixels.foreach_set(rgba.clip(0,1).ravel())
    paths[k]=f'textures_pbr/{item}_{k}.png'
    im.filepath_raw=str(root/paths[k])
    im.file_format='PNG'
    im.save()
obs=[]
for g,(V,F,U) in groups.items():
    name='UpperTorso_'+g
    m=bpy.data.meshes.new(name)
    m.from_pydata((np.array(V)-[0,0,.2])*.28,[],F)
    uv=m.uv_layers.new()
    for poly,(i,coords) in zip(m.polygons,U):
        X,Y,w,h=slots[i]
        for j,(u,v) in zip(poly.loop_indices,coords):
            a=u*w/charts[i][0]
            b=v*h/charts[i][1]
            uv.data[j].uv=((X+(a if w>=h else b))/N,(Y+(b if w>=h else a))/N)
    bm=bmesh.new()
    bm.from_mesh(m)
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    for e in bm.edges:e.smooth=e.calc_face_angle()<.83
    for f in bm.faces:f.smooth=True
    bmesh.ops.triangulate(bm,faces=list(bm.faces))
    bm.to_mesh(m)
    bm.free()
    o=bpy.data.objects.new(name,m)
    sc.collection.objects.link(o)
    obs.append(o)
    o.select_set(True)
    mat=bpy.data.materials.new(g)
    mat.use_nodes=True
    m.materials.append(mat)
    nt=mat.node_tree
    bs=nt.nodes.get('Principled BSDF')
    bs.inputs['Specular IOR Level'].default_value=.28
    for k,path in paths.items():
        node=nt.nodes.new('ShaderNodeTexImage')
        node.image=bpy.data.images.load(str(root/path),check_existing=False)
        if k!='BaseColor':node.image.colorspace_settings.name='Non-Color'
        if k=='Normal':
            mapper=nt.nodes.new('ShaderNodeNormalMap')
            nt.links.new(node.outputs[0],mapper.inputs['Color'])
            node=mapper
        nt.links.new(node.outputs[0],bs.inputs[{'BaseColor':'Base Color','Metalness':'Metallic'}.get(k,k)])
(root/'pbr.json').write_text(json.dumps({o.name:paths for o in obs},indent=2))
file=str(root/(item+'.fbx'))
bpy.ops.export_scene.fbx(filepath=file,axis_forward='-Z',axis_up='Y',use_space_transform=True,bake_space_transform=True,apply_unit_scale=False,global_scale=1/28,use_triangles=True,bake_anim=False,object_types={'MESH'},use_selection=True,path_mode='RELATIVE')

def xyz(x,y,z):return Vector((x,y,z-.2))*.28
def block(p,size,color,r):
    bpy.ops.mesh.primitive_cube_add(size=1,location=xyz(*p))
    o=bpy.context.object
    o.dimensions=Vector(size)*.28
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    mod=o.modifiers.new('Round','BEVEL')
    mod.width=r*.28
    mod.segments=6
    mod.harden_normals=True
    mat=bpy.data.materials.new('Stand')
    mat.use_nodes=True
    mat.node_tree.nodes.get('Principled BSDF').inputs['Base Color'].default_value=(*color,1)
    o.data.materials.append(mat)
    return o
cloth=(.27,.334,.291)
torso=block((0,0,0),(2,1,2),cloth,.065)
head=block((0,0,1.6),(1.2,)*3,(.81,.49,.32),.14)
arms=[]
for s in [-1,1]:
    arms.append(block((1.58*s,0,0),(1,1,2),cloth,.075))
    block((s*.19,-.602,1.61),(.041,.02,.094),(.015,)*3,.009)
for x in range(-10,11):
    block((x*.019,-.601,1.394+.00069*x*x),(.023,.011,.021),(.015,)*3,.005)
body=[o for o in sc.objects if o not in obs]
sc.view_settings.exposure=-1.52
sc.render.engine='CYCLES'
sc.cycles.samples=6
sc.cycles.use_denoising=True
sc.cycles.max_bounces=3
sc.render.resolution_x=sc.render.resolution_y=800
sc.render.resolution_percentage=100
sc.world=bpy.data.worlds.new('Studio')
sc.world.color=(.24,.26,.29)
def aim(o,p):o.rotation_euler=(p-o.location).to_track_quat('-Z','Y').to_euler()
for pos,power,r in [((-.65,-.85,1.55),48,.95),((1,-.4,.85),22,.72),((.15,1,1.28),58,.65),((0,-.8,.31),11,.55)]:
    bpy.ops.object.light_add(type='AREA',location=Vector(pos)+xyz(0,0,0))
    l=bpy.context.object
    l.data.energy=power
    l.data.shape='DISK'
    l.data.size=r
    aim(l,xyz(0,0,0))
bpy.ops.object.camera_add()
cam=sc.camera=bpy.context.object
cam.data.type='ORTHO'
(root/'previews').mkdir(exist_ok=True)
for view,d,scale in [('34',(.365,-1,.212),2.32),('front',(0,-1,0),2.8),('back',(0,1,0),2.8),('left',(1,0,0),2.65),('closeup',(.54,-1,.4),2.57)]:
    if '--test' in sys.argv and view!='34':continue
    for o in body:o.hide_render=view=='closeup' or (view in ('left','34') and o==arms[1])
    target=xyz(0,0,-.042 if view=='34' else .04)
    cam.data.ortho_scale=scale*.28
    cam.location=target+Vector(d)*2
    aim(cam,target)
    sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
    bpy.ops.render.render(write_still=True)



# Validate serialized geometry in Roblox coordinates.
from io_scene_fbx import parse_fbx
data,_=parse_fbx.parse(file)
def children(node,key):return [e for e in node.elems if e.id==key]
records=children(data,b'Objects')[0]
def index(key):return {e.props[0]:e for e in children(records,key)}
geo,models=index(b'Geometry'),index(b'Model')
rig=dict(item=item,units='m',studM=.28,axes='roblox: +X character right, +Y up, +Z back (front -Z)',bodyCentres={'UpperTorso':[0,0,0]},meshes={})
tris=[]
for link in children(children(data,b'Connections')[0],b'C'):
    if link.props[1] not in geo:continue
    mesh=geo[link.props[1]]
    model=models[link.props[2]]
    name=model.props[1].split(b'\0')[0].decode()
    for prop in children(children(model,b'Properties70')[0],b'P'):
        if prop.props[0] in (b'Lcl Translation',b'Lcl Rotation',b'Lcl Scaling'):
            assert np.allclose(prop.props[4:],float(prop.props[0]==b'Lcl Scaling'))
    def read(key):return np.array(children(mesh,key)[0].props[0]).reshape(-1,3)
    v=read(b'Vertices')*[-1,1,-1]
    ix=read(b'PolygonVertexIndex')
    assert (ix[:,2]<0).all() and (ix[:,:2]>=0).all() and len(children(mesh,b'LayerElementUV'))==1
    ix[:,2]=~ix[:,2]
    tris.extend(v[ix])
    rig['meshes'][name]=dict(part='UpperTorso',min=(v.min(0)*.28).tolist(),max=(v.max(0)*.28).tolist(),tris=len(ix))
assert len(rig['meshes'])==4 and len(tris)<15000
(root/'rig.json').write_text(json.dumps(rig,indent=2))
T=np.array(tris)+[0,.2,0]
print('Dimensions',np.ptp(T,axis=(0,1)),len(T))
# Lower bound using support planes of rounded boxes. Every triangle
# must lie entirely outside a plane. Include axes and radial directions.
def clearance(center,half,r):
    a=T-center
    b=np.array(half)-r
    sep=np.maximum(a.min(1),-a.max(1))-half
    gap=sep.max(1)
    for p in [a.mean(1),*a.transpose(1,0,2)]:
        n=p-np.clip(p,-b,b)
        n/=np.maximum(np.linalg.norm(n,axis=1,keepdims=True),1e-10)
        gap=np.maximum(gap,(a*n[:,None,:]).sum(2).min(1)-(abs(n)*b).sum(1)-r)
    print(center,gap.min(),a[gap.argmin()],flush=True)
    return gap.min()
gaps=[clearance([0,0,0],[1,1,.5],.065),clearance([0,1.6,0],[.6]*3,.14)]
gaps.extend(clearance([x,0,0],[.5,1,.5],.075) for x in [-1.58,1.58])
assert min(gaps)>0


# Each chart is a grid. Confirm that FBX UV triangles tile those
# rectangles, with a consistent orientation and no duplicate cells.
cells={}
for mesh in geo.values():
    layer=children(mesh,b'LayerElementUV')[0]
    coords=np.array(children(layer,b'UV')[0].props[0]).reshape(-1,2)
    uvix=np.array(children(layer,b'UVIndex')[0].props[0])
    triangles=coords[uvix].reshape(-1,3,2)*N
    for tri in triangles:
        lo,hi=tri.min(0),tri.max(0)
        assert np.all(lo>=0) and np.all(hi<=N)
        p,q=tri[1:]-tri[0]
        area=abs(p[0]*q[1]-p[1]*q[0])
        assert area>1e-7 and abs(area-np.prod(hi-lo))<.002
        key=tuple(np.r_[lo,hi])

        cells.setdefault(key,[]).append(tri)
bounds=np.array(list(cells))
for i,(key,pair) in enumerate(cells.items()):
    assert len(pair)==2 and np.allclose(np.mean(pair,axis=(0,1)),(bounds[i,:2]+bounds[i,2:])/2)
    before=bounds[:i]
    assert not np.any(np.all(np.minimum(before[:,2:],bounds[i,2:])-np.maximum(before[:,:2],bounds[i,:2])>1e-5,axis=1))
print('UV cells verified',len(cells))



