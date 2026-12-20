"""Hollowmere. Blender 5.3 background build. Local design dimensions in mm."""
import bpy,sys,json,struct,zlib
import numpy as np
from pathlib import Path
from math import *
from mathutils import Vector
from io_scene_fbx import parse_fbx
root=Path(__file__).resolve().parent
item=root.name
bpy.ops.wm.read_factory_settings(use_empty=True)
sc=bpy.context.scene
tex=root/'textures_pbr'
tex.mkdir(exist_ok=True)
paths={}
rng=np.random.default_rng(413)
def noise(n):
    a=rng.normal(size=(n,n))
    for k in range(2):
        v=np.arange(1024)*n/1024
        i=v.astype(int)
        a=(a[:,i]*(1-v+i)+a[:,(i+1)%n]*(v-i)).T
    return a
def png(key,a):
    a=np.clip(a+.5,0,255).astype('uint8')
    rgb=a.ndim==3
    def chunk(t,b):
        return struct.pack('>I',len(b))+t+b+struct.pack('>I',zlib.crc32(t+b))
    path=tex/f'{item}_{key}.png'
    paths[key]=path.relative_to(root).as_posix()
    path.write_bytes(b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',1024,1024,8,2 if rgb else 0,0,0,0))+chunk(b'IDAT',zlib.compress(b''.join(b'\0'+row.tobytes() for row in a)))+chunk(b'IEND',b''))
nap=noise(1024)
fibres=noise(510)
tone=nap*3.4+fibres*3+noise(174)*1.6+noise(44)*.9
png('BaseColor',tone[:,:,None]+[42,42,48])
png('Metalness',np.zeros_like(nap))
png('Roughness',222+tone*1.6+noise(320)*5)
dy,dx=np.gradient(.23*nap+.18*fibres+.09*noise(260))
png('Normal',127.5+127.5*np.stack((-dx,dy,np.ones_like(dx)),2)/np.sqrt(1+dx*dx+dy*dy)[:,:,None])
mat=bpy.data.materials.new('Charcoal fleece')
mat.use_nodes=True
nt=mat.node_tree
bs=nt.nodes.get('Principled BSDF')
bs.inputs['Specular IOR Level'].default_value=.18
bs.inputs['Sheen Weight'].default_value=.045
for key,socket in zip(paths,['Base Color','Metallic','Roughness','Normal']):
    n=nt.nodes.new('ShaderNodeTexImage')
    n.image=bpy.data.images.load(str(root/paths[key]))
    if key!='BaseColor':n.image.colorspace_settings.name='Non-Color'
    out=n.outputs[0]
    if key=='Normal':
        normal=nt.nodes.new('ShaderNodeNormalMap')
        normal.inputs[0].default_value=.62
        nt.links.new(out,normal.inputs['Color'])
        out=normal.outputs[0]
    nt.links.new(out,bs.inputs[socket])
# Stations measured along a half perimeter, from brow centre to nape.
Q=84*pi/2
L=376+2*Q
stations=[0,1.6,4,9,30,55,77,94,105,116,124,129,133,145,160,176,192,209,94+Q,270,320]
stations+= [L-u for u in reversed([0,1.6,4,9,32,63,94,110,126,143,160,177,194,210,94+Q,266,270,274])]
def section(s,r):
    if s>L/2:return flip(section(L-s,r))
    if s<94:return s,-94-r
    if s>94+Q:return 94+r,s-188-Q
    a=(s-94)/84
    return 94+r*sin(a),-94-r*cos(a)
def flip(p):return p[0],-p[1]
def rows(s):
    t=min(s/133,1)
    lo=-25+14*t**2.5
    hi=lo+93*sqrt(max(0,1-t**3.8))**1.25
    if s>133:
        lo=hi=-11+68*sin((s-133)/(L-133)*pi/2)**1.38
    # Folded neck binding, lower face panel and turned overlapping edge.
    low=[]
    for a,r in [(54,77),(56,80),(56,84),(54,87),(51,88),(49,86),(46,86),(38,86),(29,86),(20,86),(10,86),(0,86)]:
        low.append((r*cos(radians(a)),-94-r*sin(radians(a))))
    low.extend([(86,-62+.22*(lo+29)),(86,lo-17),(86,lo-7),(87,lo-3),(87,lo-1),(86,lo+.4),(83,lo+1),(80,lo),(77,lo-2),(76,lo-5)])
    # Crown seam has a recessed channel between two raised seam allowances.
    h=min(s,L-s)
    seam=np.interp(h,[0,1.6,4,9],[-1.5,1.8,1,0])
    high=[(76,hi+6),(76,hi+2),(77,hi-2),(78,hi-2),(80,hi+3),(82+seam,hi+6),(82+seam,hi+15),(82+seam,(hi+15+94)/2),(82+seam,94)]
    for a in range(9,90,9):
        high.append(((82+seam)*cos(radians(a)),94+(82+seam)*sin(radians(a))))
    return low,high
verts=[]; faces=[]; coords=[]; ids={}
def point(x,y,z):
    key=tuple(round(q,6) for q in (x,y,z))
    if key not in ids:
        ids[key]=len(verts)
        verts.append((x*.001,y*.001,.392+z*.001))
    return ids[key]
def tri(a,b,c):
    faces.append([a[0],b[0],c[0]])
    coords.extend([p[1] for p in (a,b,c)])
for side in [1,-1]:
    for panel in [0,1]:
        prev=None
        top=[]
        for s in stations:
            row=rows(s)[panel]
            col=[]
            for j,(r,z) in enumerate(row):
                if panel==0 and 320<s<410:
                    dart=max(0,min(1,(-z-30)/50))
                    r+=dart*(-1.5 if s==L-270 else .45)
                    s_curve=s+dart*(z+40)*.24
                else:s_curve=s
                x,y=section(s_curve,r)
                x+=max(0,1-(y/171)**2)*min(x/147,1)**4*7
                y+=max(0,1-(x/171)**2)*(y/180)**3*7
                z+=max(0,(z-94)/82)*max(0,1-(x*x+y*y)/43000)*6
                v=([0,4,8,12,16,19,23,35,48,62,76,91,120,145,154,158,161,163,166,169,173,177],
                   [0,4,7,10,13,17,26,54,81,94,107,120,133,146,159,172,185,198])[panel][j]
                if panel==0 and 6<=j<=13:
                    v=23+122*(z+159)/(row[13][1]+159)
                col.append((point(side*x,y,z),((10+1.55*s)/1024,(8+(side<0)*396+panel*187+v)/1024)))
            if prev:
                for a,b,c,d in zip(prev,col,col[1:],prev[1:]):
                    if side>0:tri(a,b,c);tri(a,c,d)
                    else:tri(a,d,c);tri(a,c,b)
            prev=col
            top.append(col[-1][0])
    # Cap triangulated in longitudinal strips to continue the flatlock over the top.
    def cap(i):
        x,y,z=verts[i]
        return i,((510+900*x)/1024,(911+850*y)/1024)
    for j in range(3):
        a,b,c,d=map(cap,[top[j],top[j+1],top[-2-j],top[-1-j]])
        if side>0:tri(a,b,c);tri(a,c,d)
        else:tri(a,d,c);tri(a,c,b)
    centre=cap(point(side*53,0,182))
    for i,k in zip(top[3:-3],top[4:-3]+[top[3]]):
        if side>0:tri(centre,cap(i),cap(k))
        else:tri(centre,cap(k),cap(i))
name='Head_Fleece'
m=bpy.data.meshes.new(name)
m.from_pydata(verts,[],faces)
m.update()
uv=m.uv_layers.new(name='UVMap')
uv.data.foreach_set('uv',np.array(coords,dtype='f').ravel())
m.polygons.foreach_set('use_smooth',np.ones(len(faces),bool))
o=bpy.data.objects.new(name,m)
sc.collection.objects.link(o)
o.data.materials.append(mat)
o.select_set(True)
bpy.context.view_layer.objects.active=o
file=str(root/(item+'.fbx'))
bpy.ops.export_scene.fbx(filepath=file,axis_forward='-Z',axis_up='Y',use_space_transform=True,
    bake_space_transform=True,apply_unit_scale=False,global_scale=1/28,
    use_triangles=True,bake_anim=False,object_types={'MESH'},use_selection=True,path_mode='RELATIVE')
data,_=parse_fbx.parse(file)
def get(n,k):return [e for e in n.elems if e.id==k]
records=get(data,b'Objects')[0]
model,=get(records,b'Model')
g,=get(records,b'Geometry')
p={e.props[0]:e.props[4:] for e in get(get(model,b'Properties70')[0],b'P')}
for k,v in [(b'Lcl Translation',0),(b'Lcl Rotation',0),(b'Lcl Scaling',1)]:
    assert np.allclose(p.get(k,[v]*3),v,atol=1e-6)
a=np.array(get(g,b'Vertices')[0].props[0]).reshape(-1,3)*.28
assert np.allclose(a,[(x,z,-y) for x,y,z in verts],atol=1e-6)
r=a*[-1,1,-1]-[0,.392,0]
ix=np.array(get(g,b'PolygonVertexIndex')[0].props[0]).reshape(-1,3)
ix[:,2]=~ix[:,2]
assert len(ix)<6000
layer,=get(g,b'LayerElementUV')
u=np.array(get(layer,b'UV')[0].props[0]).reshape(-1,2)[np.array(get(layer,b'UVIndex')[0].props[0])].reshape(-1,3,2)
assert u.min()>0 and u.max()<1
# Strict separating axis test on UV triangle pairs with overlapping bounds.
mn,mx=u.min(1),u.max(1)
pairs=np.concatenate([np.column_stack((np.full(len(k),i),k)) for i in range(len(u)) if len(k:=np.where(((mx[:i]>mn[i])&(mn[:i]<mx[i])).all(1))[0])])
A,B=u[pairs.T]
edges=np.concatenate([np.roll(q,1,1)-q for q in (A,B)],1)
axes=edges[:,:,::-1]*[1,-1]
pa,pb=[q@axes.transpose(0,2,1) for q in (A,B)]
assert not (np.minimum(pa.max(1),pb.max(1))-np.maximum(pa.min(1),pb.min(1))>1e-13).all(1).any()
t=r[ix]*1000
# A supporting plane at each centroid certifies clearance over the entire triangle.
c=t.mean(1)
d=c-c.clip(-96,96)
d/=np.linalg.norm(d,axis=1)[:,None]
gap=((t-c.clip(-96,96)[:,None])*d[:,None]).sum(2).min(1)-72
body=r[:,1].min()*1000+168
# Refine the smallest support bounds toward closest points on the triangles.
for _ in range(600):
    idx=np.where(gap<gap.min()+.12)[0]
    q=c[idx]
    v=q-q.clip(-96,96)
    if np.linalg.norm(v,axis=1).min()-72-gap.min()<.0002:break
    sub=t[idx]
    step=sub[np.arange(len(idx)),(sub*v[:,None]).sum(2).argmin(1)]-q
    q+=step*np.clip(-(step*v).sum(1)/np.maximum((step*step).sum(1),1e-20),0,1)[:,None]
    c[idx]=q
    v=q-q.clip(-96,96)
    v/=np.linalg.norm(v,axis=1)[:,None]
    gap[idx]=np.maximum(gap[idx],((sub-q.clip(-96,96)[:,None])*v[:,None]).sum(2).min(1)-72)
print(len(ix),gap.min(),body,t[gap.argmin()],flush=True)
assert min(body,gap.min())>0
rig=dict(item=item,units='m',studM=.28,axes='roblox: +X character right, +Y up, +Z back (front -Z)',bodyCentres={'Head':[0,.392,0]},meshes={name:dict(part='Head',min=r.min(0).tolist(),max=r.max(0).tolist(),tris=len(ix))})
for f,val in [('rig',rig),('pbr',{name:paths})]:
    (root/(f+'.json')).write_text(json.dumps(val,indent=2)+'\n')
w,h,depth=np.ptp(r,axis=0)*1000
(root/'CHECKS.md').write_text(f"""# Hollowmere Fleece Balaclava

Blender 5.3 FBX readback in neutral pose, 280 mm per stud.

| Measurement | Studs | mm |
|---|---:|---:|
| Width | {w/280:.4f} | {w:.2f} |
| Height | {h/280:.4f} | {h:.2f} |
| Depth | {depth/280:.4f} | {depth:.2f} |
| Minimum guaranteed head clearance | {gap.min()/280:.5f} | {gap.min():.3f} |
| Clearance above torso plane | {body/280:.5f} | {body:.3f} |

Zero head or torso intersections. Each triangle clears a supporting plane of the
336 mm rounded cube with 72 mm edge radii. Torso top is 168 mm below Head centre.

Head_Fleece has {len(ix)} triangles, {len(ix)} total. Identity transforms.
One UV set inside 0-1. Zero positive-area UV overlaps by triangle separating axis test.
""")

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
    block((0,0,.392),(.336,)*3,.072,(.86,.57,.41))
    block((0,0,0),(.56,.28,.448),.026,(.075,.095,.068))
    ink=bpy.data.materials.new('Face')
    ink.use_nodes=True
    ink.node_tree.nodes.get('Principled BSDF').inputs['Base Color'].default_value=(.065,.038,.033,1)
    def mark(x,z,w,h,ang=0):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=24,ring_count=12,location=(x,-.1698,.392+z))
        ob=bpy.context.object
        ob.scale=(w,.001,h)
        ob.rotation_euler.y=ang
        ob.data.materials.append(ink)
    for s in (-1,1):
        block((s*.061,-.1686,.398),(.055,.002,.025),.0009,(.94,.94,.98))
        mark(s*.061,.006,.012,.013)
        block((s*.061,-.1686,.423),(.059,.002,.006),.0009,(.036,.019,.016))
    mark(0,-.085,.037,.0035)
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
    for view,vec in [('closeup',(.82,-1,.62)),('34',(.54,-1,.118)),('front',(0,-1,0)),('left',(1,0,0)),('back',(0,1,0))]:
        if view=='34':mannequin()
        target,cam.data.ortho_scale=detail[:2] if view=='closeup' else (center,scale)
        cam.location=Vector(target)+Vector(vec)*2
        aim(cam,target)
        sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
        bpy.ops.render.render(write_still=True)

previews(root,[o],(0,0,.38),.475,((0,0,.4),.492,(.73,-1,.69)),800)



