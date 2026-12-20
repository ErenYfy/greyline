"""Blender -b -P build_eyes_lumivane_crossline.py. All profile dimensions in studs."""
from pathlib import Path
import bpy,bmesh,json,base64
import numpy as np
from math import *
from mathutils import Vector
root=Path(__file__).resolve().parent
item=root.name
tex=root/'textures_pbr'
tex.mkdir(exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
sc=bpy.context.scene
C=.392
groups={}
charts=[]
def station(t):
    a=min(pi/2,max(0,(abs(t)-.34)/.28))
    s=copysign(1,t)
    return np.array([s*(min(.34,abs(t))+.28*sin(a)), -.38-.28*cos(a)+max(0,abs(t)-.34-.14*pi),0]),np.array([s*sin(a),-cos(a),0])
def both(rows):
    return [(-t,*p) for t,*p in rows[:0:-1]]+rows
# Closed chamfered section, starting at lower outside corner
def sweep(group,rows,y,h,bevel,offset=0):
    verts,faces,uv=groups.setdefault('Head_'+group,([],[],[]))
    charts.append((8,y,1016,y+h))
    start=len(verts)
    last=None
    for i,(t,bottom,top,d) in enumerate(rows):
        p,n=station(t)
        r=min(bevel,d*.45,(top-bottom)*.4)
        section=[(d/2,bottom+r),(d/2,top-r),(d/2-r,top),(-d/2+r,top),(-d/2,top-r),(-d/2,bottom+r),(-d/2+r,bottom),(d/2-r,bottom)]
        k=len(verts)
        for u,z in section:
            v=(p+n*(u+offset)+[0,0,z])*.28
            verts.append(tuple(v+[0,0,C+.016]))
        x=8+1008*(t-rows[0][0])/(rows[-1][0]-rows[0][0])
        if i:
            levels=[0,.36,.39,.47,.5,.86,.89,.97,1]
            for j in range(8):
                l=(j+1)%8
                faces.append((k-8+j,k+j,k+l,k-8+l))
                a,b=[y+h*q for q in levels[j:j+2]]
                uv.append([(last,a),(x,a),(x,b),(last,b)])
        last=x
        if i in (0,len(rows)-1):
            cx=38+72*sum(c[1]==944 for c in charts)
            charts.append((cx-30,944,cx+30,1010))
            faces.append(tuple(range(k,k+8)))
            uv.append([(cx+60*u/d,944+66*(z-bottom)/(top-bottom)) for u,z in section])
# Shield lower rim, nasal cutout and swept rear relief
rim=[(0,-.013),(.018,-.018),(.035,-.033),(.064,-.074),(.105,-.139),(.142,-.18),(.158,-.186),(.19,-.178),(.35,-.141),(.40,-.131),(.44,-.128),(.48,-.125),(.515,-.121),(.54,-.117),(.56,-.11),(.58,-.085),(.60,-.055),(.618,-.024),(.622,-.012),]
# Terminate the chamfered wing under the brow
lens=[(t,z,.111 if t<.58 else .059,.009) for t,z in rim]
sweep('Lens',both(lens),8,440,.0013)
profile=[(0,.096,.137),(.06,.099,.139),(.18,.108,.142),(.27,.106,.141),(.33,.102,.136),(.37,.097,.132),(.40,.092,.13),(.43,.083,.128),(.46,.065,.127),(.48,.05,.127),(.50,.047,.127),(.53,.047,.127),(.56,.047,.126),(.59,.047,.126),(.62,.047,.125),(.65,.048,.125),(.68,.05,.124),(.71,.056,.124),(.74,.063,.123),(.78,.069,.122),(.82,.074,.121),(.89,.079,.12),(1.01,.082,.118),(1.14,.081,.116),(1.25,.075,.111),(1.35,.061,.101),(1.42,.037,.086),(1.447,.034,.077),(1.46,.04,.067),(1.464,.047,.058)]
sweep('Frame',both([(t,b,u,.036 if t<.68 else .029 if t<.84 else .022) for t,b,u in profile]),460,190,.005)
sweep('Lock',both([(0,.089,.143,.044),(.023,.09,.143,.044),(.031,.096,.14,.042),(.034,.102,.138,.039)]),662,76,.004)
nose=[(0,-.026,.028,.039),(.014,-.028,.026,.039),(.027,-.035,.019,.04),(.042,-.056,.003,.04),(.064,-.096,-.033,.043),(.084,-.116,-.053,.05),(.093,-.113,-.062,.05),(.108,-.095,-.078,.044),(.11,-.09,-.083,.037)]
sweep('Pad',both(nose),750,180,.004,.001)
# Validate disjoint atlas rectangles. Strip cells have strictly increasing U,V.
for i,(a,b,c,d) in enumerate(charts):
    assert 0<=a<c<=1024 and 0<=b<d<=1024
    for e,f,g,h in charts[:i]:assert c<=e or a>=g or d<=f or b>=h
rng=np.random.default_rng(349)
noise=rng.normal(size=(1024,1024))
base=np.zeros((1024,1024,3))
rough=noise*.017+.42
relief=noise*.012
base[:]=[58,52,52]
base[656:744]=[50,45,45]
base[744:]=[67,59,59]
rough[744:]+=.18
base+=noise[:,:,None]*1.65
base[:454]=[240,216,200]
rough[:454]=.115
relief[:454]=0
base[940:,144:432]=[58,52,52]
base[940:,0:144]=[240,216,200]
rough[940:,0:144]=.115
relief[940:,0:144]=0
# Bold sans lettering rasterised once for a platform-independent rebuild
mask=np.unpackbits(np.frombuffer(base64.b64decode('AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAHwAAAAAAAAA+AAAAAAAAAAAAAAAfAAAAAAAAAD4AAAAAAAAAAAAAAB8AAAAAAAAAPgAAAAAAAAAAAAAAHwAAAAAAAAAAAAAAAAAAAAAAAAAfAAAAAAAAAAAAAAAAAAAAAAAAAB8AAAAAAAAAAAAAAAAAAAAAAAAAHwAHwfHnw/A++A+D+A8/AH8AAAAfAAfB8f/3+D54Dw/+D3/A/8AAAB8AB8Hx///8PnwfH/8P/8H/4AAAHwAHwfH4/Hw+PB4fHw/H4+PgAAAfAAfB8fD4fD4+Pg4fD4PjwfAAAB8AB8Hx8Pg8Pj4+AA8Pg+fA8AAAHwAHwfHw+Dw+HjwAPw+D5//wAAAfAAfB8fD4PD4ffAf/D4Pn//AAAB8AB8Hx8Pg8Pg94H/8Pg+f/8AAAHwAHwfHw+Dw+D3gfzw+D58AAAAAfAAfB8fD4PD4P+D4fD4PnwAAAAB8AB8Hx8Pg8PgfwPh8Pg+PAAAAAH//n4/Hw+Dw+B/A+Pw+D4+HAAAAf/+P/8fD4PD4H8D//D4Ph//AAAB//4//x8Pg8PgPgH/+Pg+D/4AAAH//g/PHw+Dw+A+AHz4+D4H+AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=='),dtype=np.uint8)).reshape(32,160)
for s in [-1,1]:
    x=round(512+s*.60*504/1.464)
    stamp=mask[::-1].reshape(16,2,40,4).mean((1,3))
    if s<0:stamp=stamp[:,::-1]
    area=np.s_[486:502,x-20:x+20]
    base[area]+=stamp[:,:,None]*22
    relief[area]+=stamp*.56
    rough[area]-=.12*stamp
dy,dx=np.gradient(relief)
normal=np.stack((-dx,-dy,np.ones_like(dx)),axis=-1)
normal/=np.linalg.norm(normal,axis=-1,keepdims=True)
paths={}
images={}
for tag,data in [('BaseColor',base/255),('Metalness',noise*0),('Roughness',rough),('Normal',normal*.5+.5)]:
    im=bpy.data.images.new(tag,1024,1024,alpha=False)
    im.colorspace_settings.name='Non-Color'
    rgba=np.ones((1024,1024,4),np.float32)
    rgba[:,:,:3]=data if data.ndim==3 else data[:,:,None]
    im.pixels.foreach_set(rgba.ravel())
    paths[tag]='textures_pbr/'+item+'_'+tag+'.png'
    im.filepath_raw=str(root/paths[tag])
    im.file_format='PNG'
    im.save()
    images[tag]=bpy.data.images.load(im.filepath_raw)
    if tag!='BaseColor':images[tag].colorspace_settings.name='Non-Color'

obs=[]
for name,(vs,fs,coords) in groups.items():
    mesh=bpy.data.meshes.new(name)
    mesh.from_pydata(vs,[],fs)
    layer=mesh.uv_layers.new()
    for poly,points in zip(mesh.polygons,coords):
        for j,pt in zip(poly.loop_indices,points):layer.data[j].uv=np.array(pt)/1024
    bm=bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    bmesh.ops.triangulate(bm,faces=list(bm.faces))
    for edge in bm.edges:
        assert edge.is_manifold
        edge.smooth=edge.calc_face_angle()<1.01
    bm.to_mesh(mesh)
    bm.free()
    ob=bpy.data.objects.new(name,mesh)
    sc.collection.objects.link(ob)
    obs.append(ob)
    ob.select_set(True)
    mat=bpy.data.materials.new(name[5:])
    mat.use_nodes=True
    mesh.materials.append(mat)
    if name!='Head_Lens':
        for poly in mesh.polygons:poly.use_smooth=True
        ob.modifiers.new('Mould normals','WEIGHTED_NORMAL')
    nodes=mat.node_tree.nodes
    link=mat.node_tree.links.new
    bs=nodes.get('Principled BSDF')
    for tag,img in images.items():
        node=nodes.new('ShaderNodeTexImage')
        node.image=img
        out=node.outputs[0]
        if tag=='Normal':
            nm=nodes.new('ShaderNodeNormalMap')
            link(out,nm.inputs['Color'])
            out=nm.outputs[0]
        link(out,bs.inputs[{'BaseColor':'Base Color','Metalness':'Metallic'}.get(tag,tag)])
    bs.inputs['Specular IOR Level'].default_value=.28
    if name=='Head_Lens':
        bs.inputs['Alpha'].default_value=.074
        tint=nodes.new('ShaderNodeBsdfTransparent')
        tint.inputs[0].default_value=(.886,.828,.792,1)
        mix=nodes.new('ShaderNodeMixShader')
        mix.inputs[0].default_value=.5
        link(tint.outputs[0],mix.inputs[1])
        link(bs.outputs[0],mix.inputs[2])
        link(mix.outputs[0],nodes.get('Material Output').inputs[0])
        ob.visible_shadow=False
bpy.ops.export_scene.fbx(filepath=str(root/(item+'.fbx')),axis_forward='-Z',axis_up='Y',use_space_transform=True,bake_space_transform=True,apply_unit_scale=False,global_scale=1/28,use_triangles=True,bake_anim=False,object_types={'MESH'},use_selection=True,path_mode='STRIP')
from io_scene_fbx import parse_fbx
tree,_=parse_fbx.parse(str(root/(item+'.fbx')))
def children(n,key):return [e for e in n.elems if e.id==key]
records=children(tree,b'Objects')[0]
rig=dict(item=item,units='m',studM=.28,axes='roblox: +X character right, +Y up, +Z back (front -Z)',bodyCentres={'Head':[0,C,0]},meshes={})
allpoints=[]
counts=[]
# In the head's straight vertical band, minimum SDF is the shortest
# projected edge-to-core distance less the fillet radius.
def clearance(tr):
    assert abs(tr[:,:,1]).max()<96
    a=tr[:,:,[0,2]].reshape(-1,2)
    b=np.roll(tr,1,axis=1)[:,:,[0,2]].reshape(-1,2)
    v=b-a
    assert np.all(np.any(np.min(tr[:,:,[0,2],None]*np.array([-1,1]),axis=1)>96,axis=(1,2)))
    best=np.linalg.norm(np.maximum(abs(a)-96,0),axis=1).min()
    for x in [-96,96]:
        for y in [-96,96]:
            w=a-[x,y]
            t=np.clip(-(w*v).sum(1)/np.maximum((v*v).sum(1),1e-20),0,1)
            best=min(best,np.linalg.norm(w+t[:,None]*v,axis=1).min())
    return best-72
for model in children(records,b'Model'):
    props={e.props[0]:e.props[4:] for e in children(children(model,b'Properties70')[0],b'P')}
    for k,val in [(b'Lcl Translation',0),(b'Lcl Rotation',0),(b'Lcl Scaling',1)]:assert np.allclose(props.get(k,[val]*3),val,atol=1e-6)
uvs=[]
for geo in children(records,b'Geometry'):
    model_id=next(c.props[2] for c in children(children(tree,b'Connections')[0],b'C') if c.props[1]==geo.props[0])
    name=next(m.props[1] for m in children(records,b'Model') if m.props[0]==model_id).split(b'\0')[0].decode()
    assert name in groups
    pts=np.array(children(geo,b'Vertices')[0].props[0]).reshape(-1,3)*[-.28,.28,-.28]-[0,C,0]
    ix=np.array(children(geo,b'PolygonVertexIndex')[0].props[0]).reshape(-1,3)
    assert (ix[:,2]<0).all()
    ix[:,2]=~ix[:,2]
    layer,=children(geo,b'LayerElementUV')
    uvs.extend(np.array(children(layer,b'UV')[0].props[0]).reshape(-1,2)[np.array(children(layer,b'UVIndex')[0].props[0]).reshape(-1,3)])
    gap=clearance(pts[ix]*1000)
    assert gap>0
    counts.append((name,len(ix),gap))
    rig['meshes'][name]=dict(part='Head',min=pts.min(0).tolist(),max=pts.max(0).tolist(),tris=len(ix))
    allpoints.extend(pts)
# Separating-axis test over every UV pair with overlapping bounding boxes
uv=np.array(uvs)
lo,hi=uv.min(1),uv.max(1)
assert uv.min()>=0 and uv.max()<=1
i,j=np.where(np.triu(((hi[:,None]>lo)&(lo[:,None]<hi)).all(2),1))
edges=np.roll(uv,1,axis=1)-uv
axes=np.concatenate((edges[i],edges[j]),1)[:,:,::-1]*[1,-1]
A=axes@uv[i].transpose(0,2,1)
B=axes@uv[j].transpose(0,2,1)
assert ((A.max(2)<=B.min(2)+1e-12)|(B.max(2)<=A.min(2)+1e-12)).any(1).all()
total=sum(row[1] for row in counts)
assert total<6000
size=np.ptp(allpoints,axis=0)*1000
report='# Lumivane Crossline checks\n\nWidth / height / depth in studs: '+' / '.join(f'{v/280:.5f}' for v in size)+'\n\nMesh | Triangles | Minimum clearance (mm)\n---|---:|---:\n'
for n,t,g in counts:report+=f'{n} | {t} | {g:.4f}\n'
report+=f'Total | {total} | {min(g for n,t,g in counts):.4f}\n\n336 mm rounded head, radius 72 mm. Zero intersections. Checked projected triangle edges against the rounded cross-section across the full vertical extent of the glasses. Identity transforms, one UV layer per mesh, zero UV overlaps across the exported atlas (triangle separating-axis test).\n'
print(report,flush=True)
(root/'CHECKS.md').write_text(report)
for key,data in [('rig',rig),('pbr',dict.fromkeys(groups,paths))]:(root/(key+'.json')).write_text(json.dumps(data,indent=2))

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
    block((0,0,.392),(.336,)*3,.072,(.93,.55,.365))
    block((0,0,0),(.56,.28,.448),.026,(.075,.095,.068))
    ink=bpy.data.materials.new('Face')
    ink.use_nodes=True
    ink.node_tree.nodes.get('Principled BSDF').inputs['Base Color'].default_value=(.035,.017,.013,1)
    def mark(x,z,w,h,ang=0):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=24,ring_count=12,location=(x,-.1682,.392+z))
        ob=bpy.context.object
        ob.scale=(w,.001,h)
        ob.rotation_euler.y=ang
        ob.data.materials.append(ink)
    for s in (-1,1):
        mark(s*.056,.014,.014,.016)
        block((s*.056,-.1686,.428),(.075,.002,.007),.0009,(.036,.019,.016))
    mark(0,-.091,.037,.0035)
def previews(root,obs,center,scale,detail,size=800):
    sc=bpy.context.scene
    sc.view_settings.exposure=-.88
    sc.render.engine='CYCLES'
    sc.cycles.samples=20
    sc.cycles.use_denoising=True
    sc.cycles.max_bounces=3
    sc.render.resolution_x=sc.render.resolution_y=size
    sc.render.resolution_percentage=100
    sc.world=bpy.data.worlds.new('Studio')
    sc.world.color=(.09,.11,.16)
    def aim(o,target):o.rotation_euler=(Vector(target)-o.location).to_track_quat('-Z','Y').to_euler()
    for pos,power,r in [((-.65,-.85,1.55),48,.95),((1,-.4,.85),22,.72),((.15,1,1.28),58,.65),((0,-.8,.31),14,.55)]:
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
    for view,vec in [('closeup',detail[2]),('34',(.475,-1,.042)),('front',(0,-1,0)),('back',(0,1,0)),('left',(1,0,0))]:
        if view=='34':mannequin()
        target,cam.data.ortho_scale=detail[:2] if view=='closeup' else (center,scale)
        cam.location=Vector(target)+Vector(vec)*2
        cam.data.type='PERSP' if view=='34' else 'ORTHO'
        if view=='34':
            cam.location=Vector(target)+Vector(vec).normalized()*.98
            cam.data.lens=71
            cam.data.shift_x=-.021
            cam.data.shift_y=-.022
        aim(cam,target)
        sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
        bpy.ops.render.render(write_still=True)
previews(root,obs,(0,0,.384),.412,((0,-.045,.398),.49,(.64,-1,.43)))


