"""Grimwald IV. Run in Blender 5.3 with -b -P. Coordinates in studs about torso midpoint."""
from pathlib import Path
import bpy,bmesh,json,sys
import numpy as np
from math import *
from mathutils import Vector
from io_scene_fbx import parse_fbx

root=Path(__file__).resolve().parent
item=root.name
tex=root/'textures_pbr'
prev=root/'previews'
for folder in (tex,prev):folder.mkdir(exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
groups={}
charts=[]

# Each padded panel is a pair of ruled grids joined by an unrolled perimeter.
def panel(group,w,h,d,fn,n=1,m=1,b=.004,repeats=0):
    V,F,U=groups.setdefault(group,([],[],[]))
    def grid(size,count):
        if count==1 and size<.055:return [0,1]
        return sorted(set([0,b/size,1-b/size,1]+[i/count for i in range(1,count)]))
    xs,ys=grid(w,n),grid(h,m)
    def chart(width,height,style,r=0):
        charts.append([width,height,style,r])
        return len(charts)-1
    def face(indices,c,uv):
        F.append(indices)
        U.extend((c,u,v) for u,v in uv)
    rings=[]
    for layer in (0,1):
        start=len(V)
        c=chart(w if layer else w*.36,h if layer else h*.36,group,repeats if layer else 0)
        for j,v in enumerate(ys):
            for i,u in enumerate(xs):
                edge=i in (0,len(xs)-1) or j in (0,len(ys)-1)
                t=d*layer
                if edge:t+=min(b*.62,d*.33)*(1-2*layer)
                V.append(fn(u,v,t))
                k=len(V)-1
                L=len(xs)
                if i and j:face([k-L-1,k-L,k,k-1],c,[(xs[i-1],ys[j-1]),(u,ys[j-1]),(u,v),(xs[i-1],v)])
        top=start+(len(ys)-1)*L
        rings.append(list(range(start,start+L))+list(range(start+2*L-1,top,L))+list(range(top+L-1,top-1,-1))+list(range(top-L,start,-L)))
    a,z=rings
    dist=np.r_[0,np.cumsum([dist3(V[i],V[j]) for i,j in zip(a,a[1:]+a[:1])])]
    c=chart(dist[-1]*.32,d*.65,group)
    for k,i in enumerate(a):
        l=(k+1)%len(a)
        u,v=dist[k:k+2]/dist[-1]
        face([i,a[l],z[l],z[k]],c,[(u,0),(v,0),(v,1),(u,1)])

dist3=dist
def depth(x,z):
    return .633-.022*x*x-.081*max(0,(abs(x)-.91)/.104)**2-.013*z*z
def neck(x):
    return .868+.123*(1-sqrt(max(0,1-(x/.403)**2)))+.048*min(1,max(0,(abs(x)-.663)/.054))
def width(z):
    t=min(1,max(0,(z+.17)/.94))
    return 1.014-.243*(1-(1-t)**3)
def plate(u,v,t):
    z=-.997+2.036*v
    x=(2*u-1)*width(z)
    z-=(1.039-neck(x))*v**9+.025*max(0,1-abs(x+.08)*2)*(1-v)**8
    return (x,s*(.508+(depth(x,z)-.508)*t/.125),z)
def tape(group,x0,x1,z,h,offset,d,count=0,steps=2,b=.004):
    def point(u,v,t):
        x=x0+(x1-x0)*u
        zz=z+h*(v-.5)
        bow=.004*sin(pi*u*count)**2 if count else 0
        return x,s*(depth(x,zz)+offset+t+bow+(.043*max(0,1-u*5) if x0==.606 else 0)),zz
    panel(group,x1-x0,h,d,point,max(steps,2*count),max(1,round(h*5)),b,count)

for s in (-1,1):
    panel('Cordura',1.91,2.04,.125,plate,20,11,.016)
    if s<0:
        tape('Closure',-.273,.617,-.065,1.868,-.008,.047,steps=12,b=.012)
        tape('Binding',-.274,-.252,-.065,1.84,.035,.01,b=.002)
        tape('Binding',.567,.608,-.065,1.84,.036,.012,b=.003)
        tape('Loop',-.255,-.071,.704,.227,.039,.019,b=.006)
        tape('Loop',-.07,.594,.752,.13,.039,.019,b=.006)
    else:
        tape('Closure',-.59,.59,.752,.21,-.004,.03,steps=10,b=.01)
        tape('Webbing',-.413,.413,.758,.095,.025,.038,steps=12,b=.009)
        for x in (-.36,.36):tape('Binding',x-.065,x+.065,.75,.168,.024,.049)
    for i in range(8):
        z=.749-i*.224
        end=[.675,.675,.682,.823,1.012,1.012,1.012,1.012][i]
        if s>0:
            if i:tape('Webbing',-end,end,z,.115,-.003,.021,round(end*10))
        else:
            tape('Webbing',-end,-.271,z,.115,-.003,.021,round((end-.27)*5),steps=9)
            if i:tape('Webbing',-.27,.607,z,.115,.04,.017,5)
            if i>=3:tape('Webbing',.606,end,z,.115,-.003,.021,round((end-.606)*5),steps=7)
# Broad shoulder bridges, side wings and inset ladder locks
for sign in (-1,1):
    def shoulder(u,v,t):
        y=(v-.5)*1.186
        x=.609+.161*u
        return sign*x,y,.009+1+t-.063*max(0,(abs(y)-.50)/.093)**2
    panel('Cordura',.17,1.186,.06,shoulder,3,14,.01)
    for y in (-.316,.316):
        panel('Binding',.165,.079,.014,lambda u,v,t:(sign*(.607+.165*u),y+.079*(v-.5),1.066+t),2)
    panel('Cordura',1.04,.85,.015,lambda u,v,t:(sign*(1.003+t),1.061*(u-.5),-.989+v*(.83+.056*(2*u-1)**4)),10,3,.006)
    def side(group,y,w,z,h,off,d,r=0):
        panel(group,w,h,d,lambda u,v,t:(sign*(1+off+t),y+w*(u-.5),z+h*(v-.5)),max(1,r),1,min(.003,h*.2,w*.2),r)
    for i in range(4):
        z=.749-(i+4)*.224
        side('Webbing',0,1.093,z,.115,.017,.007,6)
        if i in (0,2):
            for j in (-1,1):
                side('Polymer',.209,.21,z+j*.063,.022,.023,.013)
                side('Polymer',.209+j*.094,.022,z,.117,.023,.013)
            side('Polymer',.21,.032,z,.12,.023,.011)
            side('Binding',.16,.124,z,.084,.033,.005)
            side('Polymer',.344,.026,z,.123,.023,.01)

# Shelf pack unique UV rectangles. Pixel gutters extend the material on all edges.
def pack(scale):
    x=y=row=0
    boxes={}
    sizes=[(max(3,round(w*scale)),max(3,round(h*scale)),i) for i,(w,h,*_) in enumerate(charts)]
    for w,h,i in sorted(sizes,key=lambda x:-x[1]):
        if w>1018:return
        if x+w+6>1024:y+=row;x=row=0
        if y+h+6>1024:return
        boxes[i]=(x+3,y+3,w,h)
        row=max(row,h+6)
        x+=w+6
    return boxes
for scale in range(300,30,-1):
    boxes=pack(scale)
    if boxes:break
print('Atlas px/stud',scale)
rng=np.random.default_rng(433)
Y,X=np.indices((1024,1024))
def noise(k):
    return rng.standard_normal((1024//k+1,)*2)[Y//k,X//k]
field=noise(24)*.51+noise(11)*.65+noise(5)*.51+noise(2)*.44+noise(1)*.17
ucp=np.array([[90,103,103],[138,148,136],[160,154,136],[184,184,174]])[np.digitize(field,[-.49,.47,.74])]
grain=noise(1)
color=np.zeros_like(ucp,float)
height=np.zeros_like(field)
rough=np.zeros_like(field)
for i,(x,y,w,h) in boxes.items():
    sl=np.s_[y-3:y+h+3,x-3:x+w+3]
    xx,yy=X[sl],Y[sl]
    u,v=(xx-x+.5)/w,(yy-y+.5)/h
    g,r=charts[i][2:]
    fuzz=grain[sl]
    weave=(-1.)**(xx+yy)
    shade=fuzz*5+weave*4
    bump=.065*weave+.035*fuzz
    base=ucp[sl]
    gloss=.81
    if g in ('Webbing','Binding'):
        base=np.array([122,132,120])
        rib=np.cos(xx*2.7+yy*.22)
        shade=shade*.68+rib*10
        bump+=rib*.09
        gloss=.76
    if g=='Loop':
        base=np.array([110,126,100])
        shade=fuzz*11
        bump=fuzz*.12
        gloss=.94
    if g=='Polymer':
        base=np.array([73,81,73])
        shade=fuzz*2
        bump=fuzz*.012
        gloss=.49
    if min(w,h)>10 and g!='Polymer':
        margin=np.minimum(np.minimum(u,1-u)*w,np.minimum(v,1-v)*h)
        seam=np.exp(-((margin-2)/.72)**2)
        stitch=(np.cos((xx+yy)*2)>-.45)
        shade+=seam*(stitch*29-22)-np.maximum(0,1-margin/2)*6
        bump+=seam*(stitch*.32-.21)
    if r:
        a=(u*r+.5)%1-.5
        lock=np.exp(-(a/.071)**2)
        shade+=lock*(weave*26-34)
        bump+=lock*(weave*.14-.35)
    color[sl]=base+shade[...,None]
    height[sl]=bump
    rough[sl]=gloss+fuzz*.024
dy,dx=np.gradient(height)
norm=np.stack([-dx,-dy,np.ones_like(dx)],2)
norm/=np.linalg.norm(norm,axis=2,keepdims=True)
paths={}
images={}
for name,data in dict(BaseColor=color/255,Normal=.5+.5*norm,Roughness=rough,Metalness=rough*0).items():
    path=tex/f'{item}_{name}.png'
    im=bpy.data.images.new(name,1024,1024,alpha=False)
    im.colorspace_settings.name='Non-Color'
    rgba=np.ones((1024,1024,4),np.float32)
    rgba[:,:,:3]=data[...,None] if data.ndim==2 else data
    im.pixels.foreach_set(rgba.ravel())
    im.filepath_raw=str(path)
    im.file_format='PNG'
    im.save()
    paths[name]=path.relative_to(root).as_posix()
    images[name]=bpy.data.images.load(str(path))
    if name!='BaseColor':images[name].colorspace_settings.name='Non-Color'

rig=dict(item=item,units='m',studM=.28,axes='roblox: +X character right, +Y up, +Z back (front -Z)',bodyCentres={'UpperTorso':[0,0,0]},meshes={})
obs=[]
for group,(V,F,U) in groups.items():
    name='UpperTorso_'+group
    me=bpy.data.meshes.new(name)
    me.from_pydata([(x*.28,y*.28,(z-.2)*.28) for x,y,z in V],[],F)
    uv=me.uv_layers.new()
    for loop,(i,u,v) in zip(uv.data,U):
        x,y,w,h=boxes[i]
        loop.uv=((x+w*u)/1024,(y+h*v)/1024)
    bm=bmesh.new()
    bm.from_mesh(me)
    assert all(e.is_manifold for e in bm.edges)
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    bmesh.ops.triangulate(bm,faces=list(bm.faces))
    for f in bm.faces:f.smooth=True
    for e in bm.edges:e.smooth=e.calc_face_angle()<1.25
    bm.to_mesh(me)
    bm.free()
    ob=bpy.data.objects.new(name,me)
    bpy.context.collection.objects.link(ob)
    obs.append(ob)
    ob.select_set(True)
    mat=bpy.data.materials.new(group)
    mat.use_nodes=True
    me.materials.append(mat)
    nt=mat.node_tree
    bs=nt.nodes.get('Principled BSDF')
    for key,socket in [('BaseColor','Base Color'),('Roughness','Roughness'),('Normal','Normal')]:
        node=nt.nodes.new('ShaderNodeTexImage')
        node.image=images[key]
        out=node.outputs[0]
        if key=='Normal':
            normal=nt.nodes.new('ShaderNodeNormalMap')
            nt.links.new(out,normal.inputs['Color'])
            out=normal.outputs[0]
        nt.links.new(out,bs.inputs[socket])
file=str(root/(item+'.fbx'))
bpy.ops.export_scene.fbx(filepath=file,axis_forward='-Z',axis_up='Y',use_space_transform=True,bake_space_transform=True,apply_unit_scale=False,global_scale=1/28,use_triangles=True,bake_anim=False,object_types={'MESH'},use_selection=True,path_mode='STRIP')
def children(obj,key):return [e for e in obj.elems if e.id==key]
def values(obj,key):return np.array(children(obj,key)[0].props[0])
data,_=parse_fbx.parse(file)
objects=children(data,b'Objects')[0]
points=[]
gaps=[]
for geo in children(objects,b'Geometry'):
    name=geo.props[1].split(b'\0')[0].decode().split('.')[0]
    ob=bpy.data.objects[name]
    a=values(geo,b'Vertices').reshape(-1,3)
    assert np.allclose(a*.28,[(x,z,-y) for x,y,z in (v.co for v in ob.data.vertices)],atol=1e-6)
    assert ob.matrix_world.is_identity and len(children(geo,b'LayerElementUV'))==1
    idx=values(geo,b'PolygonVertexIndex').reshape(-1,3)
    idx[:,2]=-1-idx[:,2]
    rig['meshes'][name]=dict(part='UpperTorso',min=(a.min(0)*.28).tolist(),max=(a.max(0)*.28).tolist(),tris=len(idx))
    a[:,1]+=.2
    points.extend(a)
    for center,half in [([0,0,0],[1,1,.5]),([0,1.6,0],[.6]*3),([1.54,0,0],[.5,1,.5]),([-1.54,0,0],[.5,1,.5])]:
        tri=a[idx]-center
        gaps.append((np.maximum(tri.min(1),-tri.max(1))-half).max(1).min())
        if gaps[-1]<0:print(name,center,gaps[-1])
    layer=children(geo,b'LayerElementUV')[0]
    uv=values(layer,b'UV').reshape(-1,2)[values(layer,b'UVIndex')].reshape(-1,3,2)
    assert uv.min()>=0 and uv.max()<=1
    # Each chart is a regular grid partition, so total absolute area equals packed area.
    e=uv[:,1:]-uv[:,:1]
    area=abs(np.linalg.det(e))*.5
    assert min(area)>0
    expected=sum(boxes[c][2]*boxes[c][3] for c in set(i for i,u,v in groups[name[11:]][2]))
    assert abs(area.sum()*1024**2-expected)<.1
print('Clearance',min(gaps),flush=True)
assert min(gaps)>0
for key,obj in [('rig',rig),('pbr',{o.name:paths for o in obs})]:
    (root/(key+'.json')).write_text(json.dumps(obj,indent=2)+'\n')
W,H,D=np.ptp(points,axis=0)
total=sum(v['tris'] for v in rig['meshes'].values())
print(total,W,H,D,flush=True)
assert total<15000
(root/'CHECKS.md').write_text(f"""# Grimwald IV fit

FBX readback in studs, 0.28 m per stud. Width {W:.3f}, height {H:.3f}, full depth {D:.3f} including torso cavity.

Minimum guaranteed body clearance {min(gaps):.4f} studs. Zero intersections by triangle supporting planes against the full boxes before rounding. Torso 2 x 2 x 1, head 1.2 cube, hanging arms 1 x 2 x 1 centred at +/-1.540. The side fasteners require 0.038 stud spacing on each side. Flush arms would clip the wrap.

Identity transforms, one UV set per mesh. Zero UV overlaps across the atlas. Separate padded rectangles contain strictly monotone grid cells split into triangles. Checked FBX UV areas against packed areas.

| Mesh | Triangles |
|---|---:|
"""+''.join(f"| {k} | {v['tris']} |\n" for k,v in rig['meshes'].items())+f"| Total | {total} |\n")
sc=bpy.context.scene
sc.render.engine='CYCLES'
sc.cycles.samples=12
sc.cycles.use_denoising=True
sc.cycles.max_bounces=2
sc.render.resolution_x=sc.render.resolution_y=800
sc.render.resolution_percentage=100
sc.view_settings.exposure=-1.22
sc.world=bpy.data.worlds.new('Studio')
sc.world.color=(.29,.32,.40)
def aim(o,target):o.rotation_euler=(Vector(target)-o.location).to_track_quat('-Z','Y').to_euler()
for pos,power,r in [((-.65,-.85,1.55),48,.95),((1,-.48,.06),19,.92),((.15,1,.65),47,.65),((0,-.8,.31),11,.55)]:
    bpy.ops.object.light_add(type='AREA',location=pos)
    light=bpy.context.object
    light.data.color=(.88,.92,1)
    light.data.energy=power
    light.data.shape='DISK'
    light.data.size=r
    aim(light,(0,0,0))
bpy.ops.object.camera_add()
cam=sc.camera=bpy.context.object
cam.data.type='ORTHO'
def block(x,y,z,w,d,h,col,r):
    bpy.ops.mesh.primitive_cube_add(size=1,location=(.28*x,.28*y,.28*(z-.2)))
    o=bpy.context.object
    o.dimensions=(w*.28,d*.28,h*.28)
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    mod=o.modifiers.new('Round','BEVEL')
    mod.width=r*.28
    mod.segments=5
    mat=bpy.data.materials.new('Proxy')
    mat.use_nodes=True
    mat.node_tree.nodes.get('Principled BSDF').inputs['Base Color'].default_value=(*col,1)
    o.data.materials.append(mat)
    return o
def mannequin():
    cloth=(.26,.32,.285)
    block(0,0,0,2,1,2,cloth,.068)
    block(0,0,1.6,1.2,1.2,1.2,(.68,.42,.29),.18)
    block(0,0,-1.6,1.96,.98,1.2,(.057,.081,.13),.04)
    for s in (-1,1):
        block(.192*s,-.6,1.61,.051,.014,.086,(.024,.016,.012),.007)
        arm=block(s*1.54,0,0,1,1,2,cloth,.078)
    block(0,-.6,1.36,.21,.012,.023,(.06,.033,.02),.005)
    return arm
for view,vec,scale,z in [('34',(.475,-1,.245),2.54,-.082),('closeup',(.68,-1,.39),2.56,0),('front',(0,-1,0),3.64,.52),('back',(0,1,0),3.64,.52),('left',(1,0,0),3.64,.52)]:
    if view=='34':
        bare=set(sc.objects)
        arm=mannequin()
    arm.rotation_euler.y=pi/2 if view=='34' else 0
    arm.location=(.28*2.045,0,.28*.68) if view=='34' else (.28*1.54,0,-.056)
    for o in set(sc.objects)-bare:o.hide_render=view=='closeup' or (view=='left' and o==arm)
    target=Vector((0,-.061 if view=='34' else 0,(z-.2)*.28))
    cam.data.ortho_scale=.28*scale
    cam.data.type='PERSP' if view=='34' else 'ORTHO'
    cam.data.lens=36*6.4/scale
    cam.location=target+Vector(vec).normalized()*1.792
    aim(cam,target)
    sc.render.filepath=str(prev/f'preview_{view}.png')
    bpy.ops.render.render(write_still=True)

