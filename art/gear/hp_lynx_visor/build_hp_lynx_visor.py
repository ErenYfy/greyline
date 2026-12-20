"""Lynx detachable armour. Local construction coordinates in millimetres, Z up."""
from pathlib import Path
import bpy,bmesh,json,sys
import numpy as np
from math import sin,cos,pi,radians
from mathutils import Vector,Matrix
from mathutils.bvhtree import BVHTree
root=Path(__file__).resolve().parent
item=root.name
host=root.parent/'helmet_kordava_lynx'
draft='draft' in sys.argv
bpy.ops.wm.read_factory_settings(use_empty=True)
groups={}
def sweep(group,rows,closed=False):
    vs,fs=groups.setdefault(group,([],[]))
    n=len(rows[0])
    start=len(vs)
    for row in rows:vs.extend(row)
    for j in range(len(rows)-1+closed):
        a=start+j*n
        b=start+(j+1)%len(rows)*n
        for i in range(n):
            k=(i+1)%n
            fs.append((a+i,a+k,b+k,b+i))
    if not closed:
        fs.extend([tuple(range(start,start+n)),tuple(range(len(vs)-n,len(vs)))])
# Lay out the face in the lowered pose, then bake the raised pose into the FBX.
rails=json.loads((host/'rig.json').read_text())['meshes']['Head_Rails']
_,pz,py=(np.array(rails['min'])+rails['max']) * 500
py,pz=round(py,3),round(pz,3)
angle=70
def surface(t,z,d):
    # Offset the curved plate along its horizontal normal.
    nx=154*t+360*t**5
    ny=226*1.47*cos(1.47*t)
    scale=d/np.hypot(nx,ny)
    x=226*sin(1.47*t)+nx*scale
    y=-254+77*t*t+60*t**6-ny*scale
    y+=np.clip((z-12)*.15,-14,0)*(1-t*t)
    y+=max(0,-z-62)*.56*(1-t*t) + (195*(1-t*t)-6)*t*t*max(0,-z-62)/92
    z+=max(0,-z-60)*.65*t**6-9*t*t
    return (x,py+(y-py)*cos(radians(angle))+(z-pz)*sin(radians(angle)),
            pz-(y-py)*sin(radians(angle))+(z-pz)*cos(radians(angle)))
def strip(group,lo,hi,profile,n):
    sweep(group,[[surface(t,z,d) for z,d in profile] for t in np.linspace(lo,hi,n+1)])
# Returned chin edge and resilient bead under the heavy window frame.
strip('Armour',-1,1,[(-154,-11),(-153,-4),(-143,0),(-78,0),(-63,-3),(-56,-7),(-56,-20),(-79,-18),(-142,-13)],36)
strip('Seal',-1,1,[(-80,-4),(-77,2),(-71,6),(-65,7),(-58,5),(-54,0),(-55,-10),(-74,-11)],36)
def panel(group,l,r,a,b,d,e,n):
    strip(group,l,r,[(a,d),(a,e),(b,e),(b,d)],n)
panel('Armour',-1,1,-57,-36,-21,2,36)
panel('Armour',-1,1,56,84,-21,2,36)
for s in [-1,1]:
    panel('Armour',s*.5,s,-36,56,-21,2,9)
panel('Glass',-.5,.5,-36,56,-18,-4,18)
for a,b in [(-36,-31),(51,56)]:panel('Seal',-.5,.5,a,b,-5,0,18)
for s in [-1,1]:
    panel('Seal',s*.48,s*.5,-31,51,-5,0,1)
    # Pivot cheeks, thrust washers and socket caps.
    outline=[(-133,-93),(-134,65),(-116,75),(-48,74),(-35,72),(-24,62),(-20,49),(-24,36),(-37,25),(-53,22),(-72,10),(-90,-39),(-104,-83),(-117,-95)]
    turn=Matrix.Rotation(radians(-angle),3,'X')
    hub=Vector((0,py,pz))
    sweep('Armour',[[tuple(hub+turn@(Vector((s*x,y,z))-hub)) for y,z in outline] for x in (220.06,225)])
    def boss(y,z,profile,n=24):
        sweep('Hardware',[[(s*x,y+r*cos(a),z+r*sin(a)) for x,r in profile] for a in np.arange(n)*2*pi/n],closed=True)
    boss(-45,49,[(220.1,20),(227,20),(229,18),(229,10),(220.1,10)])
    boss(-45,49,[(220.1,10),(230,10),(231,9),(231,4),(220.1,4)],12)
    for y,z in [(-137,83),(-54,110)]:
        boss(y,z,[(225,6),(227,6),(228,5),(228,2),(225,2)],12)
    for v in [-20,40]:
        c=Vector(surface(s*.64,v,2))
        u=Vector(surface(s*.64,v+1,2))-c
        w=Vector(surface(s*.65,v,2))-c
        normal=w.cross(u).normalized()
        u.normalize()
        w=u.cross(normal)
        sweep('Hardware',[[tuple(c+normal*d+r*(u*cos(a)+w*sin(a))) for r,d in [(6,-2),(6,1),(5,2),(2,2),(2,-2)]] for a in np.arange(12)*pi/6],closed=True)
obs=[]
for group,(vs,fs) in groups.items():
    name='Head_'+group
    m=bpy.data.meshes.new(name)
    m.from_pydata([(x*.001,y*.001,.392+z*.001) for x,y,z in vs],[],fs)
    ob=bpy.data.objects.new(name,m)
    bpy.context.collection.objects.link(ob)
    obs.append(ob)
    bm=bmesh.new()
    bm.from_mesh(m)
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    if group!='Hardware':
        edges=[e for e in bm.edges if e.calc_face_angle()>.65]
        bmesh.ops.bevel(bm,geom=edges,offset={'Armour':.0016,'Glass':.0008,'Seal':.0007}[group],segments=2,affect='EDGES',clamp_overlap=True)
    for e in bm.edges:e.smooth=e.calc_face_angle(0)<.62
    for f in bm.faces:f.smooth=True
    bmesh.ops.triangulate(bm,faces=list(bm.faces))
    bm.to_mesh(m)
    bm.free()
    m.update()
    print(name,len(m.polygons))
    ob.select_set(True)
    bpy.context.view_layer.objects.active=ob
    mod=ob.modifiers.new('Face weighting','WEIGHTED_NORMAL')
    mod.keep_sharp=True
    bpy.ops.object.modifier_apply(modifier=mod.name)
pivot=Vector((0,py*.001,.392+pz*.001))

def rotation(a):
    return Matrix.Translation(pivot)@Matrix.Rotation(radians(a),4,'X')@Matrix.Translation(-pivot)
def tree(objects,mat=Matrix.Identity(4)):
    vs,fs=[],[]
    for o in objects:
        fs.extend([tuple(len(vs)+i for i in f.vertices) for f in o.data.polygons])
        vs.extend([mat@o.matrix_world@v.co for v in o.data.vertices])
    return BVHTree.FromPolygons(vs,fs),vs,fs
def mount():
    bpy.ops.object.select_all(action='DESELECT')
    bpy.ops.import_scene.fbx(filepath=str(host/(host.name+'.fbx')),global_scale=28,use_custom_normals=True)
    helmet=list(bpy.context.selected_objects)
    bpy.context.view_layer.update()
    ht,hv,hf=tree(helmet)
    print('host',np.min(hv,0),np.max(hv,0))
    for a in (range(0,angle+1,5)):
        vt,vv,vf=tree(obs,rotation(a))
        hits=vt.overlap(ht)
        print('contacts',a,len(hits))
        if hits:
            pts=np.array([vv[vf[i][0]] for i,j in hits])*1000-[0,0,392]
            print(pts.min(0),pts.max(0),pts[::max(1,len(pts)//5)])
            if 'test' not in sys.argv:raise ValueError('Helmet contact')
    return helmet



palette={'Armour':('26282c',.57,.43),'Glass':('727d8b',.23,.18),'Seal':('14161b',.64,0),'Hardware':('303239',.37,.77)}
maps=['BaseColor','Roughness','Metalness','Normal']
def material(o,folder,g=None):
    m=bpy.data.materials.new(o.name)
    m.use_nodes=True
    o.data.materials.clear()
    o.data.materials.append(m)
    nt=m.node_tree
    bs=nt.nodes.get('Principled BSDF')
    if g and draft:
        col,r,k=palette[g]
        bs.inputs['Base Color'].default_value=(*((np.array(list(bytes.fromhex(col)))/255+.055)/1.055)**2.4,1)
        bs.inputs['Roughness'].default_value=r
        bs.inputs['Metallic'].default_value=k
        return
    for key in maps:
        t=nt.nodes.new('ShaderNodeTexImage')
        t.image=bpy.data.images.load(str(folder/'textures_pbr'/f'{folder.name}_{key}.png'),check_existing=True)
        if key!='BaseColor':t.image.colorspace_settings.name='Non-Color'
        src=t.outputs[0]
        if key=='Normal':
            n=nt.nodes.new('ShaderNodeNormalMap')
            nt.links.new(src,n.inputs['Color'])
            src=n.outputs[0]
        nt.links.new(src,bs.inputs[dict(BaseColor='Base Color',Metalness='Metallic').get(key,key)])
def previews():
    for o,g in zip(obs,groups):material(o,root,g)
    helmet=mount()
    for o in helmet:material(o,host)
    sc=bpy.context.scene
    sc.view_settings.exposure=-1.24
    sc.render.engine='CYCLES'
    sc.cycles.samples=3 if draft else 12
    sc.cycles.use_denoising=True
    sc.cycles.max_bounces=3
    sc.render.resolution_x=sc.render.resolution_y=480 if draft else 800
    sc.render.resolution_percentage=100
    sc.world=bpy.data.worlds.new('Studio')
    sc.world.color=(.13,.16,.22)
    center=(0,-.071,.449)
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
    def prop(p,d,r,c):
        bpy.ops.mesh.primitive_cube_add(size=1,location=p)
        o=bpy.context.object
        o.dimensions=d
        bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
        b=o.modifiers.new('Radius','BEVEL')
        b.width=r
        b.segments=18
        o.modifiers.new('Normals','WEIGHTED_NORMAL')
        m=bpy.data.materials.new('Proxy')
        m.use_nodes=True
        m.node_tree.nodes.get('Principled BSDF').inputs['Base Color'].default_value=(*c,1)
        o.data.materials.append(m)
    prop((0,0,.392),(.336,)*3,.072,(.86,.57,.41))
    prop((0,0,0),(.56,.28,.448),.026,(.075,.095,.068))
    ink=(.046,.024,.021)
    for s in [-1,1]:
        prop((s*.061,-.1686,.414),(.059,.002,.006),.001,ink)
        prop((s*.061,-.168,.386),(.024,.022,.028),.011,ink)
    prop((0,-.168,.31),(.069,.005,.005),.002,ink)
    for view,vec in [('34',(.61,-1,.39)),('left',(1,0,0)),('down',(.61,-1,.39)),('front',(0,-1,0)),('back',(0,1,0)),('closeup',(.69,-1,.82))]:
        for ob in obs:ob.matrix_world=rotation(angle if view=='down' else 0)
        target,cam.data.ortho_scale=((0,-.093,.501), .546) if view=='closeup' else ((0,-.045,.444),.604 if view=='left' else .591)
        cam.location=Vector(target)+Vector(vec)*2
        aim(cam,target)
        sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
        bpy.ops.render.render(write_still=True)
        if draft and view=='down':break
if 'test' in sys.argv:mount()
elif draft:previews()




def overlaps(t):
    # Candidate pairs from an AABB sweep, then all six edge normals.
    lo,hi=t.min(1),t.max(1)
    order=lo[:,0].argsort()
    pairs=[]
    for j,i in enumerate(order):
        q=order[j+1:np.searchsorted(lo[order,0],hi[i,0])]
        q=q[(lo[q,1]<hi[i,1])&(hi[q,1]>lo[i,1])]
        pairs.extend((i,k) for k in q)
    bad=set()
    for j in range(0,len(pairs),20000):
        a,b=np.array(pairs[j:j+20000]).T
        x,y=t[a],t[b]
        edges=np.concatenate([np.roll(z,1,1)-z for z in (x,y)],axis=1)
        axes=edges[:,:,::-1]*[1,-1]
        axes/=np.maximum(np.linalg.norm(axes,axis=2,keepdims=True),1e-16)
        p,q=x@axes.transpose(0,2,1),y@axes.transpose(0,2,1)
        depth=np.minimum(p.max(1),q.max(1))-np.maximum(p.min(1),q.min(1))
        bad.update(a[(depth>1e-10).all(1)])
    return bad
def atlas():
    cuts=[0,552,690,922,1024]
    rng=np.random.default_rng(42)
    pixels=np.empty((1024,1024,8))
    bpy.ops.object.select_all(action='DESELECT')
    for j,(o,g) in enumerate(zip(obs,groups)):
        low,high=cuts[j:j+2]
        o.select_set(True)
        bpy.context.view_layer.objects.active=o
        m=o.data
        m.uv_layers.new()
        bpy.ops.object.mode_set(mode='EDIT')
        bpy.ops.mesh.select_all(action='SELECT')
        bpy.ops.uv.smart_project(angle_limit=.83,island_margin=.002,scale_to_bounds=True)
        bpy.ops.object.mode_set(mode='OBJECT')
        o.select_set(False)
        uv=m.uv_layers.active.data
        t=np.array([v.uv[:] for v in uv]).reshape(-1,3,2)
        t=t*[1016,high-low-23]+[4,low+4]
        bad=overlaps(t)
        print(g,'repacked faces',len(bad))
        assert len(bad)<200
        for k,i in enumerate(sorted(bad)):
            t[i]=np.array([[0,0],[7,0],[0,6]])+[4+k%100*10,high-17+k//100*8]
        for v,p in zip(uv,t.reshape(-1,2)/1024):v.uv=p
        assert not overlaps(np.array([v.uv[:] for v in uv]).reshape(-1,3,2))
        col,r,k=palette[g]
        a=pixels[low:high]
        noise=rng.normal(size=a.shape[:2])
        grain=sum(np.roll(noise,i,axis=0) for i in range(-2,3))*.45
        fine=.12 if g=='Glass' else 1
        a[:,:,:3]=np.array(list(bytes.fromhex(col)))+(noise+grain*.65)[:,:,None]*fine*1.35
        a[:,:,3]=255*r+fine*(6*noise+4*grain)
        a[:,:,4]=255*k
        slope=np.stack(np.gradient(noise+grain*.55),axis=2)*fine*(.024 if g=='Seal' else .011)
        normal=np.dstack((slope,np.ones_like(noise)))
        a[:,:,5:]=127.5*(1+normal/np.linalg.norm(normal,axis=2,keepdims=True))
    import struct,zlib
    def chunk(key,b):
        return struct.pack('>I',len(b))+key+b+struct.pack('>I',zlib.crc32(key+b))
    folder=root/'textures_pbr'
    folder.mkdir(exist_ok=True)
    paths={}
    for key,im in zip(maps,[pixels[:,:,:3],pixels[:,:,3],pixels[:,:,4],pixels[:,:,5:]]):
        hdr=struct.pack('>IIBBBBB',1024,1024,8,2 if im.ndim==3 else 0,0,0,0)
        data=b''.join(bytes([0])+row.tobytes() for row in im[::-1].round().clip(0,255).astype('uint8'))
        p=folder/f'{item}_{key}.png'
        p.write_bytes(bytes.fromhex('89504e470d0a1a0a')+chunk(b'IHDR',hdr)+chunk(b'IDAT',zlib.compress(data))+chunk(b'IEND',b''))
        paths[key]=p.relative_to(root).as_posix()
    (root/'pbr.json').write_text(json.dumps({o.name:paths for o in obs},indent=2)+'\n')
def export():
    for o in obs:o.select_set(True)
    path=str(root/(item+'.fbx'))
    bpy.ops.export_scene.fbx(filepath=path,use_selection=True,bake_space_transform=True,apply_unit_scale=False,global_scale=1/28,use_triangles=True,bake_anim=False)
    from io_scene_fbx import parse_fbx
    def children(node,key):return [e for e in node.elems if e.id==key]
    records=children(parse_fbx.parse(path)[0],b'Objects')[0]
    meshes={}
    for model in children(records,b'Model'):
        props={p.props[0]:p.props[4:] for p in children(children(model,b'Properties70')[0],b'P')}
        for field,val in [(b'Lcl Translation',0),(b'Lcl Rotation',0),(b'Lcl Scaling',1)]:
            assert np.allclose(props.get(field,[val]*3),val,atol=1e-6)
    points=[]
    for geom in children(records,b'Geometry'):
        assert len(children(geom,b'LayerElementUV'))==1
        a=np.array(children(geom,b'Vertices')[0].props[0]).reshape(-1,3)*.28
        o=next(o for o in obs if len(o.data.vertices)==len(a))
        assert np.allclose(a,[(v.co.x,v.co.z,-v.co.y) for v in o.data.vertices])
        p=a*[-1,1,-1]-[0,.392,0]
        points.extend(p)
        meshes[o.name]=dict(part='Head',min=p.min(0).tolist(),max=p.max(0).tolist(),tris=len(o.data.polygons))
    assert len(meshes)==4 and sum(m['tris'] for m in meshes.values())<10000
    print('dimensions mm',np.ptp(points,0)*1000)
    rig=dict(item=item,units='m',studM=.28,axes='roblox: +X character right, +Y up, +Z back (front -Z)',bodyCentres={'Head':[0,.392,0]},meshes=meshes,
        pivot=dict(part='Head',position=[0,pz/1000,py/1000],axis=[1,0,0],upDegrees=0,downDegrees=-angle,space='Head local, right-handed',discretePosesOnly=False))
    (root/'rig.json').write_text(json.dumps(rig,indent=2)+'\n')
    for a in [0,angle]:
        _,vs,faces=tree(obs,rotation(a))
        t=(np.array(vs)[faces]-[0,0,.392])*1000
        # Convex distance via closest supporting tangent and triangle projection.
        p=t.mean(1)
        for i in range(80):
            d=p-p.clip(-96,96)
            q=t[np.arange(len(t)),np.einsum('ijk,ik->ij',t,d).argmin(1)]
            v=q-p
            alpha=(-(v*d).sum(1)/np.maximum((v*v).sum(1),1e-20)).clip(0,1)
            p+=alpha[:,None]*v
        d=p-p.clip(-96,96)
        n=d/np.linalg.norm(d,axis=1)[:,None]
        lower=(np.einsum('ijk,ik->ij',t,n).min(1)-96*abs(n).sum(1)-72).min()
        print('gap',a,lower,np.linalg.norm(d,axis=1).min()-72,'torso',t[:,:,2].min()+168)
        assert lower>0
        # Torso box extends to -168 mm, front at -140 mm.
        separation=np.maximum(t[:,:,2].min(1)+168,-140-t[:,:,1].max(1))
        print('torso lower bound',separation.min())
        assert separation.min()>0
        # Rounded torso has a 26 mm fillet around a 508 x 228 x 396 mm core.
        t=t+[0,0,392]
        half=np.array([254,114,198])
        p=t.mean(1)
        for i in range(250):
            d=p-p.clip(-half,half)
            q=t[np.arange(len(t)),np.einsum('ijk,ik->ij',t,d).argmin(1)]
            v=q-p
            p+=v*(-(v*d).sum(1)/np.maximum((v*v).sum(1),1e-20)).clip(0,1)[:,None]
        d=p-p.clip(-half,half)
        n=d/np.linalg.norm(d,axis=1)[:,None]
        print('rounded torso', (np.einsum('ijk,ik->ij',t,n).min(1)-abs(n)@half-26).min(),np.linalg.norm(d,axis=1).min()-26)
if not draft and 'test' not in sys.argv:
    atlas()
    export()
    if 'check' in sys.argv:mount()
    else:previews()






