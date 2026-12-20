"""Maroon fulled wool beret. Profiles in head-local millimetres."""
import bpy, json, os
import numpy as np
from math import *
from mathutils import Vector
from pathlib import Path
root=Path(__file__).resolve().parent
item=root.name
tex=root/'textures_pbr'
tex.mkdir(exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
sc=bpy.context.scene
N=80
def angle(i): return pi/2+2*pi*i/N
def radius(a,w):
    # Minkowski sum of a square and a disc
    m=max(abs(cos(a)),abs(sin(a)))
    if w*sqrt(max(0,1-m*m))<=96*m:return w/m
    d=96*(abs(cos(a))+abs(sin(a)))
    return d+sqrt(d*d-2*96**2+(w-96)**2)
def slope(a):return -9*cos(a)-4*sin(a)+1.4*sin(3*a)
band=[(170,1),(171,-1),(174,-2),(177,-1),(179,2),(179.4,11),(179,14),(178.4,15),(179,16),(178.7,19),(177,21),(172,21),(170,19)]
def leather(j,a):
    w,z=band[j]
    r=radius(a,w)
    return r*cos(a),r*sin(a),86+z+slope(a)
# Half-span, height, roundness blend, extra right spread, right drop, tilt, ripple
profile=[
(171,104,0,0,0,1,0),(174,109,0,5,8,1,.1),
(176,112,0,11,26,1,.2),(178,116,.02,21,41,1,.4),
(180,121,.05,34,48,1,.5),(182,127,.09,39,50,1,.7),
(183,134,.13,41,49,1,.9),(183,142,.17,40,46,1,1),
(182,151,.21,36,41,1,1),(179,161,.28,31,34,.97,1),
(174,172,.35,26,27,.91,.94),(167,182,.41,22,20,.8,.85),
(157,191,.49,18,14,.68,.75),(145,198,.56,14,10,.56,.63),
(130,203,.66,10,7,.45,.54),(113,207,.82,8,5,.32,.5),
(94,210,1,6,3,.2,.44),(75,212,1,5,2,.14,.4),
(56,213,1,4,1,.1,.32),(37,214,1,3,0,.06,.22),(18,214,1,1,0,.03,.1)]
# underside follows rounded upper edges of the head
lining=[(170,106),(169,113),(166,123),(161,135),(154,145),(146,154),(136,161),(125,166),(113,170),(99,171),(72,172),(38,172)]
def wool(j,a):
    if j<0:
        w,z=lining[-j-1]
        r=radius(a,w) if w>=99 else w/max(abs(cos(a)),abs(sin(a)))
        return r*cos(a),r*sin(a),z+(min(4,slope(a)) if j==-1 else 0)
    w,z,t,e,h,k,f=profile[j]
    c,s=cos(a),sin(a)
    pull=max(0,-cos(a+.04))**2.32
    fold=2*sin(5*a+.13*j)+1.3*sin(8*a-.28*j)+.65*cos(14*a+.3*j)
    crease=exp(-((j-6-2*sin(3*a)) / 1.65)**2)
    r=w+(radius(a,w)-w)*(1-t) if t<1 else w
    r+=f*(fold-5*crease*(.5+.5*cos(5*a)))
    return r*c-.79*e*pull,r*s*(1+.035*f),z+k*slope(a)-1.44*h*pull+f*(fold-2*crease)

objects=[]
def build(name,levels,fn):
    cloth=fn==wool
    pts=[fn(j,angle(i)) for j in levels for i in range(N)]
    faces=[]; uvs=[]
    def polar(i,r,inside):
        x,y=(.865,.83) if inside else (.39,.55)
        return x+r*cos(angle(i)),y+r*sin(angle(i))
    def face(ids,uv):
        for k in range(1,len(ids)-1):
            order=[0,k,k+1]
            faces.append([ids[q] for q in order])
            uvs.extend([uv[q] for q in order])
    for n,j in enumerate(levels):
        if cloth and n==len(levels)-1:break
        m=(n+1)%len(levels)
        for i in range(N):
            p=(i+1)%N
            ids=[n*N+i,n*N+p,m*N+p,m*N+i]
            if cloth:
                inside=j<0
                def rad(l):return .12*(1+l/13) if inside else .37*(1-l/22)
                uv=[polar(b,rad(l),inside) for b,l in [(i,j),(p,j),(p,j+1),(i,j+1)]]
            else:
                uv=[(.01+.98*b/N,.009+.145*l/len(levels)) for b,l in [(i,n),(i+1,n),(i+1,n+1),(i,n+1)]]
            face(ids,uv)
    if cloth:
        for inside,z,n,r in [(True,172,0,.12/13),(False,214,len(levels)-1,.37/22)]:
            pts.append((0,0,z))
            for i in range(N):
                a,b=(i+1,i) if inside else (i,i+1)
                face([n*N+a,n*N+b%N,len(pts)-1],[polar(a,r,inside),polar(b,r,inside),polar(0,0,inside)])
    mesh=bpy.data.meshes.new(name)
    mesh.from_pydata(np.array(pts)*.001+[0,0,.392],[],faces)
    mesh.uv_layers.new().data.foreach_set('uv',np.float32(uvs).ravel())
    mesh.polygons.foreach_set('use_smooth',np.ones(len(faces),bool))
    obj=bpy.data.objects.new(name,mesh)
    sc.collection.objects.link(obj)
    objects.append(obj)
build('Head_Wool',range(-12,21),wool)
build('Head_Leather',range(len(band)),leather)

# Fibre nap and compressed pebbled grain with a recessed stitch channel
rng=np.random.default_rng(42)
Y,X=np.mgrid[:1024,:1024]
def noise(n):
    v=rng.normal(size=(n,n))
    x=X*n/1024;y=Y*n/1024
    i=x.astype(int);j=y.astype(int)
    return sum(v[(j+b)%n,(i+a)%n]*abs(1-a-x%1)*abs(1-b-y%1) for a in range(2) for b in range(2))
grain=noise(1024)
nap=(grain+np.roll(grain,1,0)+np.roll(grain,1,(1)))*.57
peb=noise(410)
leath=Y<169
row=(Y/1024-.009)/.145*13
stitch=np.exp(-((row-8.6)/.13)**2)*np.clip(2+3*np.cos((X/1024-.01)/.98*2*pi*244),0,1)
groove=np.exp(-((row-8.6)/.26)**2)
height=np.where(leath,.055*peb+.025*grain+.31*stitch-.14*groove,.09*nap+.041*grain+.08*noise(270))
dy,dx=np.gradient(height)
norm=np.stack([-dx,-dy,np.ones_like(dx)],2)
norm/=np.linalg.norm(norm,axis=2,keepdims=True)
tone=np.where(leath,1+.07*peb+.035*grain+.47*stitch-.23*groove,1+.039*nap+.025*grain+.032*noise(100)+.016*noise(26))
base=np.where(leath[:,:,None],[46,42,42],[142,42,48])*tone[:,:,None]/255
rough=np.where(leath,.46+.044*peb+.025*grain,.855+.036*nap)
maps={};images={}
for kind,data in [('BaseColor',base),('Normal',norm*.5+.5),('Metalness',X*0),('Roughness',rough)]:
    path=tex/f'{item}_{kind}.png'
    maps[kind]=path.relative_to(root).as_posix()
    img=bpy.data.images.new(kind,1024,1024,alpha=False)
    img.colorspace_settings.name='Non-Color'
    rgba=np.ones((1024,1024,4),np.float32)
    rgba[:,:,:3]=data if data.ndim==3 else data[:,:,None]
    img.pixels.foreach_set(rgba.ravel())
    img.filepath_raw=str(path)
    img.file_format='PNG'
    img.save()
    images[kind]=bpy.data.images.load(str(path))
    if kind!='BaseColor':images[kind].colorspace_settings.name='Non-Color'
for obj in objects:
    mat=bpy.data.materials.new(obj.name)
    mat.use_nodes=True
    tree=mat.node_tree
    bs=tree.nodes.get('Principled BSDF')
    bs.inputs['Specular IOR Level'].default_value=.075 if obj==objects[0] else .24
    for kind,img in images.items():
        node=tree.nodes.new('ShaderNodeTexImage')
        node.image=img
        out=node.outputs[0]
        if kind=='Normal':
            bump=tree.nodes.new('ShaderNodeNormalMap')
            tree.links.new(out,bump.inputs['Color'])
            out=bump.outputs[0]
        tree.links.new(out,bs.inputs[{'Metalness':'Metallic','BaseColor':'Base Color'}.get(kind,kind)])
    obj.data.materials.append(mat)
    obj.select_set(True)
bpy.ops.export_scene.fbx(filepath=str(root/(item+'.fbx')),axis_forward='-Z',axis_up='Y',
    bake_space_transform=True,apply_unit_scale=False,global_scale=1/28,
    use_triangles=True,bake_anim=False,object_types={'MESH'},use_selection=True,path_mode='RELATIVE')
(root/'pbr.json').write_text(json.dumps({o.name:maps for o in objects},indent=2))
def verify():
    from io_scene_fbx import parse_fbx
    data,_=parse_fbx.parse(str(root/(item+'.fbx')))
    def children(node,key):return [e for e in node.elems if e.id==key.encode()]
    def one(node,key):
        row,=children(node,key)
        return row
    records=one(data,'Objects')
    models={m.props[0]:m for m in children(records,'Model')}
    meshes={g.props[0]:g for g in children(records,'Geometry')}
    assert len(meshes)==len(models)==2
    rig=dict(item=item,units='m',studM=.28,axes='roblox: +X character right, +Y up, +Z back (front -Z)',bodyCentres={'Head':[0,.392,0]},meshes={})
    triangles=[];atlas=[]
    for link in children(one(data,'Connections'),'C'):
        if link.props[1] not in meshes:continue
        g=meshes[link.props[1]]
        m=models[link.props[2]]
        name=m.props[1].split(bytes(1))[0].decode()
        props={p.props[0]:p.props[4:] for p in children(one(m,'Properties70'),'P')}
        for key,value in [(b'Lcl Translation',0),(b'Lcl Rotation',0),(b'Lcl Scaling',1)]:
            assert np.allclose(props.get(key,[value]*3),value,atol=1e-6)
        def arr(node,key):return np.array(one(node,key).props[0])
        v=arr(g,'Vertices').reshape(-1,3)*.28
        assert np.allclose(v,[(x,z,-y) for x,y,z in (p.co for p in bpy.data.objects[name].data.vertices)],atol=1e-6)
        v=(v-[0,.392,0])*[-1,1,-1]
        ids=arr(g,'PolygonVertexIndex').reshape(-1,3)
        ids[ids<0]=-1-ids[ids<0]
        triangles.append(v[ids]*1000)
        rig['meshes'][name]=dict(part='Head',min=v.min(0).tolist(),max=v.max(0).tolist(),tris=len(ids))
        layer=one(g,'LayerElementUV')
        atlas.append(arr(layer,'UV').reshape(-1,2)[arr(layer,'UVIndex')].reshape(-1,3,2))
    t=np.concatenate(triangles)
    assert len(t)<8000
    # Lower bound from tangent planes of the rounded cube. Tighten at
    # edge minima using bisection on the derivative of squared distance.
    def delta(p):return p-p.clip(-96,96)
    def bound(p):
        d=delta(p)
        n=d/np.linalg.norm(d,axis=1)[:,None]
        return (t*n[:,None,:]).sum(2).min(1)-96*abs(n).sum(1)-72
    lower=bound(t.mean(1))
    upper=np.linalg.norm(delta(t),axis=2).min()
    for i in range(3):
        a=t[:,i];b=t[:,i-1]
        lo=np.zeros((len(a),1));hi=lo+1
        for _ in range(32):
            mid=(lo+hi)/2
            p=a+(b-a)*mid
            left=(delta(p)*(b-a)).sum(1,keepdims=True)>0
            hi=np.where(left,mid,hi);lo=np.where(left,lo,mid)
        lower=np.maximum(lower,bound(p))
        upper=min(upper,np.linalg.norm(delta(p),axis=1).min())
    # Project barycentric gradient steps onto the simplex for face interiors.
    candidates=t[lower<upper-72+.001]
    scale=((candidates-candidates.mean(1,keepdims=True))**2).sum((1,2))
    weights=np.full((len(candidates),3),1/3)
    for _ in range(500):
        p=(weights[:,:,None]*candidates).sum(1)
        grad=(delta(p)[:,None,:]*candidates).sum(2)
        w=weights-grad/scale[:,None]
        ordered=np.sort(w)[:,::-1]
        cut=((ordered.cumsum(1)-1)/[1,2,3]).max(1)
        weights=np.maximum(w-cut[:,None],0)
    d=delta(p)
    n=d/np.linalg.norm(d,axis=1)[:,None]
    idx=lower<upper-72+.001
    lower[idx]=np.maximum(lower[idx],(candidates*n[:,None,:]).sum(2).min(1)-96*abs(n).sum(1)-72)
    upper=min(upper,np.linalg.norm(d,axis=1).min())-72
    print('Clearance interval',lower.min(),upper,flush=True)
    assert lower.min()>0
    uv=np.concatenate(atlas)
    assert uv.min()>0 and uv.max()<1
    low=uv.min(1);high=uv.max(1)
    pairs=[]
    for i in np.argsort(low[:,0]):
        ids=np.where((low[:,0]<high[i,0])&(high[:,0]>low[i,0])&(low[:,1]<high[i,1])&(high[:,1]>low[i,1]))[0]
        pairs.extend((i,j) for j in ids if j>i)
    # Strict separating-axis test, allowing common borders
    edges=np.roll(uv,1,axis=1)-uv
    normals=edges[:,:,::-1]*[1,-1]
    assert np.all(abs((normals[:,0]*edges[:,1]).sum(1))>1e-11)
    for k in range(0,len(pairs),5000):
        i,j=np.array(pairs[k:k+5000]).T
        axes=np.concatenate([normals[i],normals[j]],axis=1).transpose(0,2,1)
        a=uv[i]@axes;b=uv[j]@axes
        assert np.all(((a.max(1)<=b.min(1)+1e-13)|(b.max(1)<=a.min(1)+1e-13)).any(1))
    (root/'rig.json').write_text(json.dumps(rig,indent=2))
    xyz=t.reshape(-1,3)
    dims=np.ptp(xyz,axis=0)
    lines=['# Beret fit and export','','FBX readback in neutral Head space at 280 mm per stud.','','| Measurement | mm | studs |','|---|---:|---:|']
    for label,d in zip(['Width','Height','Depth','Beyond right temple','Above head','Minimum clearance (lower bound)'],[*dims,xyz[:,0].max()-168,xyz[:,1].max()-168,lower.min()]):
        lines.append(f'| {label} | {d:.3f} | {d/280:.5f} |')
    lines+=['',f'Zero head intersections. Supporting planes bound every triangle against a 336 mm cube with 72 mm edge radii. Nearest sampled surface distance is {upper:.3f} mm. The neck and torso are below the hat.','','| Mesh | Triangles |','|---|---:|']
    for name,r in rig['meshes'].items():lines.append(f"| {name} | {r['tris']} |")
    lines+=[f'| Total | {len(t)} |','','Identity transforms and one UV set per mesh. Zero UV overlaps across both meshes by triangle separating-axis tests. All UVs inside the unit tile. Four 1024 x 1024 maps.']
    (root/'CHECKS.md').write_text('\n'.join(lines)+'\n')
verify()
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
    block((0,0,.392),(.336,)*3,.072,(1,.66,.48))
    block((0,0,0),(.56,.28,.410),.026,(.041,.061,.038))
    block((0,0,.217),(.218,.218,.088),.033,(1,.66,.48))
    ink=bpy.data.materials.new('Face')
    ink.use_nodes=True
    ink.node_tree.nodes.get('Principled BSDF').inputs['Base Color'].default_value=(.065,.038,.033,1)
    def mark(x,z,w,h,ang=0):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=24,ring_count=12,location=(x,-.1682,.432+z))
        ob=bpy.context.object
        ob.scale=(w,.001,h)
        ob.rotation_euler.y=ang
        ob.data.materials.append(ink)
    for s in (-1,1):
        mark(s*.061,-.001,.012,.014)
        block((s*.061,-.1686,.455),(.059,.002,.006),.0009,(.036,.019,.016))
    mark(0,-.112,.037,.0035)
def previews(root,obs,center,scale,detail,size=800):
    sc=bpy.context.scene
    sc.view_settings.exposure=-1.22
    sc.render.engine='CYCLES'
    sc.cycles.samples=10
    sc.cycles.use_denoising=True
    sc.cycles.max_bounces=3
    sc.render.resolution_x=sc.render.resolution_y=size
    sc.render.resolution_percentage=100
    sc.world=bpy.data.worlds.new('Studio')
    sc.world.use_nodes=True
    sc.world.node_tree.nodes.get('Background').inputs[0].default_value=(.009,.019,.04,1)
    def aim(o,target):o.rotation_euler=(Vector(target)-o.location).to_track_quat('-Z','Y').to_euler()
    for pos,power,r in [((-.65,-.85,1.55),32,.95),((1,-.4,.85),14,.72),((.15,1,1.28),22,.85),((0,-.8,.31),8,.55)]:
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
    for view,vec in [('closeup',detail[2]),('34',(.37,-1,.067)),('front',(0,-1,0)),('back',(0,1,0)),('left',(1,0,0))]:
        if view=='34':mannequin()
        target,cam.data.ortho_scale=detail[:2] if view=='closeup' else (center,scale)
        cam.location=Vector(target)+Vector(vec)*2
        aim(cam,target)
        sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
        bpy.ops.render.render(write_still=True)

if not os.environ.get('BERET_SKIP_RENDER'):previews(root,objects,(-.008,0,.416),.489,((-.010,0,.536),.493,(.28,-1,.32)))




