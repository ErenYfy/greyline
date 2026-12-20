"""Blender 5.3 -b -P build_hp_cover_caiman.py. Head-local mm, right/back/up."""
import bpy, json, sys
import numpy as np
from pathlib import Path
from math import *
from mathutils import Vector
from io_scene_fbx import parse_fbx
root=Path(__file__).resolve().parent
item=root.name
for d in ['textures_pbr','previews']:(root/d).mkdir(exist_ok=True)
from mathutils.bvhtree import BVHTree
V=Vector
bpy.ops.wm.read_factory_settings(use_empty=True)
# Section stations in mm, matching the bump shell's polygonal tooling.
dome=[(74,203,96,7),(70,200,119,6),(65,193,142,5),
      (58,182,163,4),(51,168,181,3),(44,150,197,2),
      (36,128,211,1),(28,103,222,0),(19,75,230,0),
      (11,46,235,0),(4,18,237,0)]
def station(i,j):
    k=min(i,48-i)
    if j<0:
        c,w,z,p=81,196,np.interp(k,[0,3,6,8,9,10,11,13,14,15,16,19,24],
                            [35,34,32,31,34,65,78,78,74,24,19,49,70])+9,16
    else:c,w,z,p=dome[j]
    q,t=divmod(i,12)
    a=np.clip(t-3,0,6)*pi/12
    x=c*min(1,t/3)+(w-c)*sin(a)
    y=c*max(-1,(t-12)/3)-(w-c)*cos(a)
    x,y=[(x,y),(-y,x),(-x,-y),(y,-x)][q%4]
    return V((x,y-p*max(0,1-(k/8)**2),z))
def base(i,j):
    return station(int(i),j).lerp(station(int(i)+1,j),i%1)
def surface(i,j,d):
    l=floor(j)
    def pt(t):
        a,b=base(t,l),base(t,min(l+1,10))
        return a.lerp(b,j-l)
    normal=(pt((i+.5)%48)-pt((i-.5)%48)).cross(base(i,min(l+1,10))-base(i,max(-1,l-1))).normalized()
    return pt(i)+normal*d
# Clip each meridian to the shroud wings, shock cord and rail extrusion.
def bottom(i):
    k=min(i,48-i)
    z=np.interp(k,[0,1,1.5,2,2.5,3,3.5,4,5,6,6.5,7,8,9,10,14,15,15.5,16,16.5,17,18,20,24],
                  [201,200,192,154,144,135,91,45,43,42,44,86,99,117,121,121,116,112,96,64,43,51,70,83])
    return np.interp(z,[base(i,j).z for j in range(-1,11)],range(-1,11))
N=96
cols=[]
for n in range(N):
    i=n/2
    b=bottom(i)
    cols.append([b]+([-.37] if b<-.65 and min(i,48-i)<7 else [])+[j for j in range(11) if j>b+.12])
def polar(i,j):
    r=np.interp(j,range(-1,12),[492,409,378,346,314,280,245,206,165,119,73,29,0])
    return V((512+r*sin(pi*i/24),512-r*cos(pi*i/24)))
def make(name):
    global points,faces,coords
    points=[];faces=[];coords=[]
    return 'Head_'+name
def vertex(p):
    points.append(p*.001+V((0,0,.392)))
    return len(points)-1
def face(ids,uv):
    for k in range(1,len(ids)-1):
        faces.append((ids[0],ids[k],ids[k+1]))
        coords.extend((uv[0],uv[k],uv[k+1]))
obs=[]
def finish(name):
    me=bpy.data.meshes.new(name)
    me.from_pydata(points,[],faces);me.update()
    uv=me.uv_layers.new()
    uv.data.foreach_set('uv',(np.array(coords,dtype='f')/1024).ravel())
    for p in me.polygons:p.use_smooth=True
    ob=bpy.data.objects.new(name,me)
    bpy.context.collection.objects.link(ob);obs.append(ob)
name=make('Cordura')
rims=[]
for layer,d in enumerate([8.2,4.2]):
    grid={}
    tex={}
    for n,col in enumerate(cols):
        for j in col:
            k=min(n,96-n)/2
            lift=max(0,min(1,(8-k)*.9,(k-3)*2))*max(0,min(1,(1-j)*1.5))*11
            v=vertex(surface(n/2,j,d+lift))
            grid[n,j]=v
            uv=polar(n/2,j)
            tex[v]=uv if not layer else (uv-V((512,512)))*.165+V((94,94))
    pole=vertex(V((0,0,237+d)))
    tex[pole]=polar(0,11) if not layer else V((94,94))
    rims.append([grid[n,col[0]] for n,col in enumerate(cols)])
    def emit(ids):
        if layer:ids.reverse()
        face(ids,[tex[v] for v in ids])
    for n,A in enumerate(cols):
        m=(n+1)%N;B=cols[m]
        a=b=0
        while a+1<len(A) or b+1<len(B):
            ids=[grid[n,A[a]],grid[m,B[b]]]
            u=A[a+1] if a+1<len(A) else 99
            v=B[b+1] if b+1<len(B) else 99
            if v<=u:b+=1;ids.append(grid[m,B[b]])
            if u<=v:a+=1;ids.append(grid[n,A[a]])
            emit(ids)
        emit([grid[n,10],grid[m,10],pole])
for n in range(N):
    x=200+n*6
    face([rims[l][t%N] for l,t in [(1,n),(1,n+1),(0,n+1),(0,n)]],
         [(x,4),(x+6,4),(x+6,9),(x,9)])
finish(name)
# Loop applique on identical tessellation, with turned-down borders.
name=make('Loop')
patches=[(9,15,2,4,938,88),(33,39,2,4,86,936),(20,28,2,4,934,930)]
for start,end,lo,hi,cx,cy in patches:
    grid={}
    def patchuv(i,j):
        return (cx+(i-(start+end)/2)*18,cy+(j-3)*26)
    for i in np.arange(start,end+.1,.5):
        for j in range(lo,hi+1):
            grid[i,j]=vertex(surface(i,j,10.5))
            if i>start and j>lo:
                keys=[(i-.5,j-1),(i,j-1),(i,j),(i-.5,j)]
                face([grid[k] for k in keys],[patchuv(*k) for k in keys])
    border=[(i,lo) for i in np.arange(start,end,.5)]+[(end,lo),(end,lo+1)]+[(i,hi) for i in np.arange(end,start,-.5)]+[(start,hi),(start,hi-1)]
    foot=[vertex(surface(i,j,8.21)) for i,j in border]
    for k,t in enumerate(border):
        s=border[k-1]
        def outer(t):
            x,y=patchuv(*t)
            return (x+np.sign(x-cx)*4,y+np.sign(y-cy)*4)
        face([foot[k-1],foot[k],grid[t],grid[s]],[outer(s),outer(t),patchuv(*t),patchuv(*s)])
# Crown loop disk follows the last two square sections.
hub=vertex(V((0,0,247.5)))
center=V((512,96))
def capuv(n,r):
    return center+(polar(n/2,9)-V((512,512)))*r/73
bands=[[vertex(surface(n/2,j,d)) for n in range(N)] for j,d in [(10,10.5),(9,10.5),(9,8.21)]]
for n in range(N):
    m=(n+1)%N
    face([hub,bands[0][n],bands[0][m]],[center,capuv(n,18),capuv(m,18)])
    for a,b,r,t in [(1,0,48,18),(2,1,52,48)]:
        face([bands[a][n],bands[a][m],bands[b][m],bands[b][n]],
             [capuv(n,r),capuv(m,r),capuv(m,t),capuv(n,t)])
finish(name)
# Original dye fields with broken edges and a fine woven relief.
rng=np.random.default_rng(4137)
Y,X=np.mgrid[:1024,:1024].astype('f')+.5
def noise(size,stretch=1):
    x=X/size;y=Y/size*stretch
    a=x.astype(int);b=y.astype(int)
    f=rng.normal(size=(b.max()+2,a.max()+2)).astype('f')
    u=x-a;v=y-b
    return ((1-v)*((1-u)*f[b,a]+u*f[b,a+1])+v*((1-u)*f[b+1,a]+u*f[b+1,a+1])).astype('f')
rgb=np.zeros((*X.shape,3),'f')+[166,149,109]
for c,r,t in [([118,124,80],83,.05),([109,80,68],64,.22),([90,102,68],40,.54),
              ([185,169,126],38,.73),([60,48,44],21,1.05),([217,207,172],16,1.24)]:
    r*=1.53
    f=noise(r,1.3)+.38*noise(r*.46,1.5)+.22*noise(7)+.09*noise(2)
    rgb+=np.clip((f-t)*6,0,1)[:,:,None]*(c-rgb)
grain=noise(1)
weave=np.sin(2.6*X)*np.sin(2.8*Y)
mesh=np.maximum(0,np.cos(1.47*X)+np.cos(1.47*Y)-.96)
height=.09*weave+.06*grain-.19*mesh
rgb*= (1+.045*grain+.05*weave-.20*mesh)[:,:,None]
rough=.81+.045*grain
def stitch(path,hem=False):
    at=0
    for a,b in zip(path,path[1:]):
        x,y=a;u,v=b
        sl=np.s_[max(0,int(min(y,v))-11):int(max(y,v))+12,max(0,int(min(x,u))-11):int(max(x,u))+12]
        dx=X[sl]-x;dy=Y[sl]-y
        length=hypot(u-x,v-y)
        along=(dx*(u-x)+dy*(v-y))/length
        d=np.hypot(dx-(u-x)*np.clip(along/length,0,1),dy-(v-y)*np.clip(along/length,0,1))
        ridge=np.exp(-(d/(6 if hem else 3))**4)
        line=np.exp(-((d-(5 if hem else 2.4))/.85)**2)
        thread=line*np.clip(.55+np.cos((along+at)*1.12),0,1)
        rgb[sl]*=(1-.17*ridge-.36*line)[:,:,None]
        rgb[sl]+=thread[:,:,None]*97
        height[sl]+=.54*ridge-.25*line+.44*thread
        at+=length
stitch([polar(n/2,bottom(n/2)) for n in range(97)],True)
for s in [-1,1]:
    stitch([polar((s*i)%48,j) for i,j in [(5,bottom(5)),(5,2),(5.4,4),(6,6),(8,7.5),(12,8),(16,7.5),(18,6),(19,4),(19,2),(19,bottom(19))]])
for start,end,lo,hi,cx,cy in patches:
    w=(end-start)*9
    mask=(abs(X-cx)<w+9)&(abs(Y-cy)<35)
    rgb[mask]=[139,130,94]+grain[mask,None]*18
    height[mask]=grain[mask]*.22
    rough[mask]=.94
    stitch([V((cx+a*(w-5),cy+b*21)) for a,b in [(-1,-1),(1,-1),(1,1),(-1,1),(-1,-1)]])
mask=np.hypot(X-512,Y-96)<56
rgb[mask]=[139,130,94]+grain[mask,None]*18
height[mask]=grain[mask]*.22
rough[mask]=.94
stitch([capuv(n,42) for n in range(0,N+1,4)])
dy,dx=np.gradient(height)
normal=np.stack((-dx,-dy,np.ones_like(X)),2)
normal=.5+.5*normal/np.linalg.norm(normal,axis=2,keepdims=True)
paths={}
for key,data in [('BaseColor',rgb*[.84,.86,.89]/255),('Metalness',X*0),('Roughness',rough),('Normal',normal)]:
    path='textures_pbr/'+item+'_'+key+'.png'
    paths[key]=path
    im=bpy.data.images.new(key,1024,1024,alpha=False)
    im.colorspace_settings.name='Non-Color'
    rgba=np.ones((1024,1024,4),np.float32)
    rgba[:,:,:3]=np.clip(data if data.ndim==3 else data[:,:,None],0,1)
    im.pixels.foreach_set(rgba.ravel());im.filepath_raw=str(root/path);im.save()
def material(o,folder,files):
    mat=bpy.data.materials.new(o.name)
    mat.use_nodes=True
    nt=mat.node_tree;bs=nt.nodes.get('Principled BSDF')
    for key,path in files.items():
        n=nt.nodes.new('ShaderNodeTexImage')
        n.image=bpy.data.images.load(str(folder/path),check_existing=True)
        n.image.colorspace_settings.name='sRGB' if key=='BaseColor' else 'Non-Color'
        out=n.outputs[0]
        if key=='Normal':
            nm=nt.nodes.new('ShaderNodeNormalMap')
            nt.links.new(out,nm.inputs['Color']);out=nm.outputs[0]
        nt.links.new(out,bs.inputs[{'BaseColor':'Base Color','Metalness':'Metallic'}.get(key,key)])
    o.data.materials.clear();o.data.materials.append(mat)
for o in obs:
    material(o,root,paths);o.select_set(True)
file=str(root/(item+'.fbx'))
bpy.ops.export_scene.fbx(filepath=file,axis_forward='-Z',axis_up='Y',use_space_transform=True,bake_space_transform=True,apply_unit_scale=False,global_scale=.0357142857,use_triangles=True,bake_anim=False,object_types={'MESH'},use_selection=True,path_mode='STRIP')
def children(n,key):return [e for e in n.elems if e.id==key]
records=children(parse_fbx.parse(file)[0],b'Objects')[0]
for model in children(records,b'Model'):
    for p in children(children(model,b'Properties70')[0],b'P'):
        if p.props[0].startswith(b'Lcl '):assert np.allclose(p.props[4:],float(p.props[0]==b'Lcl Scaling'),atol=1e-6)
meshes={}
uvtri=[]
for geo in children(records,b'Geometry'):
    assert len(children(geo,b'LayerElementUV'))==1
    a=np.array(children(geo,b'Vertices')[0].props[0]).reshape(-1,3)*.28
    r=a*[-1,1,-1]-[0,.392,0]
    g=next(o.name[5:] for o in obs if len(o.data.vertices)==len(a))
    ix=np.array(children(geo,b'PolygonVertexIndex')[0].props[0]).reshape(-1,3)
    assert (ix[:,2]<0).all() and (ix[:,:2]>=0).all()
    layer=children(geo,b'LayerElementUV')[0]
    tex=np.array(children(layer,b'UV')[0].props[0]).reshape(-1,2)
    uvtri.extend(tex[np.array(children(layer,b'UVIndex')[0].props[0]).reshape(-1,3)])
    meshes['Head_'+g]=dict(part='Head',min=r.min(0).tolist(),max=r.max(0).tolist(),tris=len(ix))

rig=dict(item=item,units='m',studM=.28,axes='roblox: +X character right, +Y up, +Z back (front -Z)',bodyCentres={'Head':[0,.392,0]},meshes=meshes)
for key,obj in [('rig',rig),('pbr',{n:paths for n in meshes})]:(root/(key+'.json')).write_text(json.dumps(obj,indent=2)+'\n')
total=sum(m['tris'] for m in meshes.values())
print('TOTAL',total,flush=True)
# Check triangle interiors in the serialized atlas using separating axes.
uv=np.array(uvtri)*1024
assert uv.min()>=0 and uv.max()<=1024
low=uv.min(1);high=uv.max(1)
pairs=[]
for i in low[:,0].argsort():
    j=np.where((low[:,0]<high[i,0])&(high[:,0]>low[i,0])&(low[:,1]<high[i,1])&(high[:,1]>low[i,1])&(np.arange(total)>i))[0]
    pairs.extend((i,k) for k in j)
overlap=0
for start in range(0,len(pairs),10000):
    a,b=uv[np.array(pairs[start:start+10000]).T]
    edges=np.concatenate([t-np.roll(t,1,1) for t in (a,b)],1)
    axes=edges[:,:,::-1]*[1,-1]
    axes/=np.linalg.norm(axes,axis=2,keepdims=True)
    u,v=[t@axes.transpose(0,2,1) for t in (a,b)]
    overlap+=np.all(np.minimum(u.max(1),v.max(1))-np.maximum(u.min(1),v.min(1))>1e-6,axis=1).sum()
print('UV overlaps',overlap,flush=True)

sc=bpy.context.scene
sc.view_settings.exposure=-1.22
sc.render.engine='CYCLES'
sc.cycles.samples=10
sc.cycles.use_denoising=True
sc.cycles.max_bounces=3
sc.render.resolution_x=sc.render.resolution_y=800
sc.render.resolution_percentage=100
sc.world=bpy.data.worlds.new('Studio')
sc.world.color=(.019,.038,.074)
def aim(o,target):o.rotation_euler=(V(target)-o.location).to_track_quat('-Z','Y').to_euler()
for pos,power,r in [((-.65,-.85,1.55),48,.95),((1,-.4,.85),22,.72),((.15,1,1.28),58,.65),((0,-.8,.31),11,.55)]:
    bpy.ops.object.light_add(type='AREA',location=pos)
    l=bpy.context.object
    l.data.energy=power;l.data.shape='DISK';l.data.size=r
    aim(l,(0,0,.413))
bpy.ops.object.camera_add()
cam=sc.camera=bpy.context.object
cam.data.type='ORTHO'
def render(view,vec,target,scale):
    cam.data.ortho_scale=scale
    cam.location=V(target)+V(vec)*(1.47 if view=='34' else 2)
    aim(cam,target)
    sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
    bpy.ops.render.render(write_still=True)

render('closeup',(.67,-1,.74),(0,0,.535),.535)
helmet=root.parent/'helmet_wrenfold_caiman_bump'
maps=json.loads((helmet/'pbr.json').read_text())
bpy.ops.import_scene.fbx(filepath=str(helmet/(helmet.name+'.fbx')),use_image_search=False)
parts=list(bpy.context.selected_objects)
shell=next(o for o in parts if o.name=='Head_Shell')
factor=.406/shell.dimensions.x
for o in parts:
    o.scale*=factor;o.location*=factor
    material(o,helmet,maps[o.name])
bpy.context.view_layer.update()
def tree(o):
    pts=[o.matrix_world@v.co for v in o.data.vertices]
    return BVHTree.FromPolygons(pts,[list(p.vertices) for p in o.data.polygons]),pts
# Union both material groups for contact and proximity tests.
pts=[]
polys=[]
for o in obs:
    polys.extend([[len(pts)+i for i in p.vertices] for p in o.data.polygons])
    pts.extend(v.co.copy() for v in o.data.vertices)
cover=BVHTree.FromPolygons(pts,polys)
gaps={}
for o in parts:
    b,q=tree(o)
    hits=cover.overlap(b)
    gap=min(min(b.find_nearest(p)[3] for p in pts),min(cover.find_nearest(p)[3] for p in q))*1000
    assert not hits
    # Add interior edge-edge minima to the bidirectional vertex tests.
    if gap<5:
        near=BVHTree.FromPolygons(q,[list(p.vertices) for p in o.data.polygons],epsilon=.005)
        from mathutils.geometry import intersect_line_line
        for i,j in cover.overlap(near):
            A=[pts[v] for v in polys[i]]
            B=[q[v] for v in o.data.polygons[j].vertices]
            for a,b1 in zip(A,A[1:]+A[:1]):
                for c,d in zip(B,B[1:]+B[:1]):
                    result=intersect_line_line(a,b1,c,d)
                    if result:
                        u,v=result
                        if (u-a).dot(u-b1)<=0 and (v-c).dot(v-d)<=0:
                            gap=min(gap,(u-v).length*1000)
    gaps[o.name]=gap

    print(o.name,len(hits),gap,sorted(set(tuple(round(x*1000) for x in pts[polys[i][0]]) for i,j in hits))[:12],flush=True)
head=min((np.linalg.norm(np.maximum(abs(np.array(p)-[0,0,.392])-.096,0))-.072)*1000 for p in pts)
# Find a separating plane per triangle for the rounded cube.
tri=np.array(pts)[polys]*1000-[0,0,392]
p=tri.mean(1)
lower=np.full(len(p),-1000.)
for step in range(90):
    delta=p-np.clip(p,-96,96)
    normal=delta/np.linalg.norm(delta,axis=1)[:,None]
    proj=(tri*normal[:,None,:]).sum(2)
    lower=np.maximum(lower,proj.min(1)-96*abs(normal).sum(1)-72)
    dest=tri[np.arange(len(p)),proj.argmin(1)]
    p+=(dest-p)*2/(step+2)
print('Head bounds',lower.min(),head,flush=True)
assert lower.min()>0 and total<8000 and overlap==0
def proxy(p,d,r,color,eye=False):
    if eye:bpy.ops.mesh.primitive_uv_sphere_add(segments=24,ring_count=12,location=p)
    else:bpy.ops.mesh.primitive_cube_add(size=1,location=p)
    o=bpy.context.object;o.dimensions=d
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    if r:
        mod=o.modifiers.new('Round','BEVEL');mod.width=r;mod.segments=16
        o.modifiers.new('Normals','WEIGHTED_NORMAL')
    m=bpy.data.materials.new('Proxy');m.use_nodes=True;m.node_tree.nodes.get('Principled BSDF').inputs['Base Color'].default_value=(*color,1)
    o.data.materials.append(m)
proxy((0,0,.392),(.336,)*3,.072,(.86,.57,.41))
proxy((0,0,0),(.56,.28,.448),.026,(.075,.095,.068))
ink=(.052,.029,.022)
for s in [-1,1]:
    proxy((s*.061,-.1682,.391),(.024,.002,.028),0,ink,True)
    proxy((s*.061,-.1686,.414),(.059,.002,.006),.0009,ink)
proxy((0,-.1682,.307),(.074,.002,.007),0,ink,True)

cam.data.type='ORTHO'
render('34',(.62,-1,.235),(0,0,.435),.571)
for key,v in [('left',(1,0,.08)),('front',(0,-1,.08)),('back',(0,1,.08))]:render(key,v,(0,0,.435),.545)





