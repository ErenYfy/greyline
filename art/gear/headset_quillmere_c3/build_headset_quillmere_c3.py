"""Quillmere Comline III. Run with Blender 5.3 and Pillow in Python user site."""
import bpy,bmesh,numpy as np,sys,site,json
from math import sin,cos,pi
from mathutils import Vector
from pathlib import Path
sys.path.append(site.getusersitepackages())
from PIL import Image,ImageFont,ImageDraw
root=Path(__file__).resolve().parent
key=root.name
bpy.ops.wm.read_factory_settings(use_empty=True)
groups={}
def loft(g,rows,loop=False):
    v,f=groups.setdefault(g,([],[]))
    n=len(rows[0])
    start=len(v)
    for row in rows:v.extend(row)
    for j in range(len(rows)-1+loop):
        a=start+j*n
        b=start+(j+1)%len(rows)*n
        for i in range(n):
            k=(i+1)%n
            f.append((a+i,a+k,b+k,b+i))
    if not loop:
        f.extend([tuple(range(start,start+n)),tuple(range(len(v)-n,len(v)))])
def angles(n):return [2*pi*i/n for i in range(n)]
def tube(g,path,r,n=8):
    p=list(map(Vector,path))
    rows=[]
    for i,c in enumerate(p):
        t=(p[min(i+1,len(p)-1)]-p[max(0,i-1)]).normalized()
        if not i:u=t.orthogonal()
        w=t.cross(u).normalized()
        u=w.cross(t)
        rows.append([c+(u*cos(a)+w*sin(a))*(r[i] if isinstance(r,list) else r) for a in angles(n)])
    loft(g,rows)
C,B,W,P,F='Housing','Rubber','Steel','Band','Foam'
def sp(x,e):return np.sign(x)*abs(x)**e
# Rounded rectangular lower assembly, with a bevel on the front and back edges
def panel(g,x,y,z,w,h,d,r):
    rows=[]
    for u,b in [(0,r),(r,0),(d-r,0),(d,r)]:
        rows.append([(s*(x+u),y+(w/2-b)*sp(cos(a),.4),z+(h/2-b)*sp(sin(a),.4)) for a in angles(16)])
    loft(g,rows)
for s in [-1,1]:
    def oval(g,profile,loop=False):
        loft(g,[[(s*x,(w-5*sin(a))*sp(cos(a),.89)+4*sin(a),-36+h*sp(sin(a),.89)) for a in angles(24)] for x,w,h in profile],loop)
    oval(B,[(169.5,56,77),(172,64,84),(181,67,87),(190,66,86),(194,61,80),(193,38,61),(186,35,57),(174,35,57),(169.5,41,62)],True)
    oval(F,[(185,43,65),(189,44,65)])
    oval(C,[(190,65,85),(196,67,87),(200,66,86),(202,64,84),(210,63,83),(221,58,77),(228,52,69),(232,44,58),(233,40,54),(231,38,52),(232,27,40)])
    panel(C,219,0,-72,113,48,21,4)
    panel(B,238,0,-77,92,27,6,2)
    panel(B,243,0,-77,78,19,3,1)
    for y in [-31,31]:
        for k in [-3,3]:tube(B,[(246,y+k-2,-81),(246,y+k+2,-73)],1,6)
    for x,r,g in [(231,5,C),(233,2,B)]:
        tube(g,[(s*x,0,-29),(s*(x+2.2),0,-29)],r,12)
    tube(B,[(s*219,-12,-108),(s*219,-12,-116)],14,16)
    for y in [-19,-6]:tube(B,[(s*219,y,-115),(s*219,y,-119)],5,10)
    def line(g,path,r,n=8):tube(g,[(s*x,y,z) for x,y,z in path],r,n)
    for q in [-1,1]:
        def arm(g,path,r,n=8):line(g,[(x,q*y,z) for x,y,z in path],r,n)
        arm(W,[(179,23,95),(183,32,78),(180,69,62),(181,70,58),(188,72,29)],1.65)
        arm(B,[(186,71,38),(190,72,20),(200,72,-37),(200,71,-62),(199,68,-67)], [4,4,4.6,6,5],10)
        arm(B,[(186,71,39),(186,71,37),(189,72,26),(189,72,24)],[5,6,6,5],10)
        arm(B,[(190,70,-38),(205,70,-38)],10,12)
        arm(C,[(205,70,-38),(208,70,-38),(209,70,-38)],[7,7,5],12)
        arm(B,[(197,60,-62),(213,60,-62)],15,14)
        arm(F,[(208,60,-62),(218,60,-62),(224,60,-62),(226,60,-62)],[15,16,12,6],12)
    line(B,[(175,29,100),(178,23,86),(181,10,81),(181,-6,82),(181,-24,90),(184,-31,95),(195,-32,102),(204,-27,103),(211,-20,95),(213,-14,82),(207,-8,49)],3.5)
    line(W,[(182,-6,84),(189,-6,110),(190,-4,115),(191,1,117),(190,5,114),(182,6,85)],1.8)
# Crown follows the rounded proxy with a gently arched pad and rolled piping
half=[(0,182),(55,181),(96,181),(122,177),(146,165),(165,146),(178,122),(182,95)]
path=[(-x,z) for x,z in half[:0:-1]]+half
def bandpoint(i,y,d):
    x,z=path[i]
    a,b=path[max(i-1,0)]
    c,e=path[min(i+1,len(path)-1)]
    l=((c-a)**2+(e-b)**2)**.5
    return (x+d*(b-e)/l,y,z+d*(c-a)/l)
loft(P,[[bandpoint(i,y,d) for y,d in [(-35,0),(-34,4),(-30,6),(0,7),(30,6),(34,4),(35,0),(33,-5),(27,-8),(0,-10),(-27,-8),(-33,-5)]] for i in range(len(path))])
for q in [-1,1]:tube(B,[bandpoint(i,q*34,1) for i in range(len(path))],2)
# Left swivel and articulated gooseneck
tube(B,[(191,-70,-68),(209,-70,-68),(213,-70,-68)],[14,14,10],16)
tube(W,[(212,-70,-68),(215,-70,-68)],5,10)
boom=[(201,-71,-73),(200,-85,-87),(196,-104,-94),(189,-130,-98),(176,-153,-105),(152,-176,-112),(128,-188,-118),(91,-196,-123),(54,-198,-123),(23,-198,-123)]
tube(B,boom,4.3,10)
tube(B,boom[:4],[8,8,7,6],10)
tube(B,[(44,-198,-123),(41,-198,-123),(32,-198,-123),(28,-198,-123)],[12,15,15,12],12)
tube(F,[(x,-198,-123) for x in [32,28,21,10,2,-5,-9,-10]],[11,15,18,18,16,12,7,3],16)
obs=[]
for g,(v,f) in groups.items():
    m=bpy.data.meshes.new('Head_'+g)
    m.from_pydata(np.array(v)*.001,[],f)
    b=bmesh.new()
    b.from_mesh(m)
    bmesh.ops.recalc_face_normals(b,faces=list(b.faces))
    b.normal_update()
    for face in b.faces:face.smooth=len(face.verts)==4
    for edge in b.edges:edge.smooth=edge.calc_face_angle(0)<.85
    bmesh.ops.triangulate(b,faces=list(b.faces))
    b.to_mesh(m)
    b.free()
    o=bpy.data.objects.new(m.name,m)
    bpy.context.collection.objects.link(o)
    o.select_set(True)
    obs.append(o)
bpy.context.view_layer.objects.active=o
print('count',sum(len(o.data.polygons) for o in obs),flush=True)
bpy.ops.object.mode_set(mode='EDIT')
bpy.ops.mesh.select_all(action='SELECT')
bpy.ops.uv.smart_project(angle_limit=1.05,island_margin=.002,scale_to_bounds=False)
bpy.ops.object.mode_set(mode='OBJECT')
def extract(o):
    m=o.data
    xyz=np.array([v.co[:] for v in m.vertices])*1000
    return xyz[np.array([p.vertices[:] for p in m.polygons])],np.array([u.uv[:] for u in m.uv_layers.active.data]).reshape(-1,3,2)
def overlaps(t):
    lo=t.min(1);hi=t.max(1)
    pairs=[]
    for i in range(len(t)):
        ix=np.where((lo[i+1:,0]<hi[i,0])&(hi[i+1:,0]>lo[i,0])&(lo[i+1:,1]<hi[i,1])&(hi[i+1:,1]>lo[i,1]))[0]+i+1
        pairs.extend((i,j) for j in ix)
    a,b=t[np.array(pairs).T]
    def test(a,b):
        d=np.roll(a,1,axis=1)-a
        n=np.stack([-d[:,:,1],d[:,:,0]],2)
        x=a@n.transpose(0,2,1);y=b@n.transpose(0,2,1)
        return (np.minimum(x.max(1),y.max(1))-np.maximum(x.min(1),y.min(1))>1e-13).all(1)
    return np.array(pairs)[test(a,b)&test(b,a)]
def check():
    t=np.concatenate([extract(o)[1] for o in obs])
    bad=overlaps(t)
    print('overlaps',len(bad),bad[:5],flush=True)
    return bad
bad=check()
assert not len(bad)
rig=dict(item=key,units='m',studM=.28,axes='roblox: +X character right, +Y up, +Z back (front -Z)',bodyCentres={'Head':[0,.392,0]},meshes={})
points=[]
gap=999
for o in obs:
    t=extract(o)[0]
    c=t.mean(1)
    n=c-c.clip(-96,96)
    n/=np.linalg.norm(n,axis=1)[:,None]
    dist=((t-96*np.sign(n[:,None]))*n[:,None]).sum(2).min(1)-72
    dist=np.maximum(dist,(abs(t).min(1)*(np.sign(t).min(1)==np.sign(t).max(1))).max(1)-168)
    # Refine only triangles whose lower bound could beat the seal contact.
    sub=t[dist<1.49998]
    for depth in range(10):
        if not len(sub):break
        a,b,c=sub.transpose(1,0,2)
        u,v,w=(a+b)/2,(b+c)/2,(c+a)/2
        sub=np.hstack([(a,u,w),(u,b,v),(w,v,c),(u,v,w)]).transpose(1,0,2)
        p=sub.mean(1)
        n=p-p.clip(-96,96)
        n/=np.linalg.norm(n,axis=1)[:,None]
        lb=((sub-96*np.sign(n[:,None]))*n[:,None]).sum(2).min(1)-72
        sub=sub[lb<1.49998]
    assert not len(sub)
    dist=np.maximum(dist,1.49998)
    print(o.name,dist.min(),t[dist.argmin()][0],flush=True)
    gap=min(gap,dist.min())
    p=t.reshape(-1,3)*[1,-1,1]
    p=p[:,[0,2,1]]
    points.extend(p)
    rig['meshes'][o.name]=dict(part='Head',min=(p.min(0)/1000).tolist(),max=(p.max(0)/1000).tolist(),tris=len(t))
# Atlas rasterization in millimetres. Mark follows the lip above each battery door.
N=1024
atlas=np.zeros((N,N,8))
rng=np.random.default_rng(38)
label=Image.new('L',(480,100))
ImageDraw.Draw(label).text((240,50),'Quillmere',font=ImageFont.truetype('C:/Windows/Fonts/arialbd.ttf',94),fill=255,anchor='mm')
label=np.asarray(label)/255
for o in obs:
    g=o.name[5:]
    color,rough,grain,normal={C:('8c6a34',163,3,4),B:('242326',181,3,4),F:('292629',233,10,19),W:('676569',110,2,2),P:('2c2c2e',165,6,9)}[g]
    for tri,uv in zip(*extract(o)):
        uv=uv*N-.5
        a,b=np.floor(uv.min(0)).astype(int).clip(0)
        e,f=np.ceil(uv.max(0)).astype(int).clip(max=N-1)
        j,i=np.mgrid[b:f+1,a:e+1]
        weights=np.stack([i,j,i*0+1],2)@np.linalg.inv(np.c_[uv,np.ones(3)])
        ok=weights.min(2)>=-1e-6
        if not ok.any():continue
        x,y,z=(weights[ok]@tri).T
        noise=rng.normal(size=len(x))
        rgb=np.array(list(bytes.fromhex(color)))+grain*noise[:,None]
        bump=rng.normal(size=(len(x),2))*normal
        if g==C:
            u=(240+9*y*np.sign(x)).astype(int)
            v=(50-10*(z+58)).astype(int)
            mask=(abs(x)>239.5)&(u>0)&(u<480)&(v>0)&(v<100)
            u=u[mask];v=v[mask]
            rgb[mask]+=(44*label[v-1,u]-33*label[(v+1)%100,u])[:,None]
            rgb-=np.exp(-abs(abs(x)-201)/1.2)[:,None]*11
        if g==P:
            length=np.arctan2(x,z)*171
            seam=(abs(abs(y)-28)<.95)
            rgb+=np.where(seam,np.where(length%5<3,12,-16),0)[:,None]
        atlas[j[ok],i[ok]]=np.c_[rgb,128+bump,128+np.sqrt(np.maximum(0,127**2-(bump*bump).sum(1))),rough+noise*5,noise*0+255*(g==W)]
for _ in range(5):
    missing=atlas[:,:,5]==0
    for axis in (0,1):
        for step in (1,-1):
            tmp=np.roll(atlas,step,axis)
            use=missing&(tmp[:,:,5]>0)
            atlas[use]=tmp[use]
paths={}
(root/'textures_pbr').mkdir(exist_ok=True)
mats=[]
for o in obs:
    mat=bpy.data.materials.new(o.name[5:])
    mat.use_nodes=True
    o.data.materials.append(mat)
    mats.append(mat)
for name,k,slot in [('BaseColor',slice(3),'Base Color'),('Normal',slice(3,6),'Normal'),('Roughness',6,'Roughness'),('Metalness',7,'Metallic')]:
    paths[name]=f'textures_pbr/{key}_{name}.png'
    file=root/paths[name]
    Image.fromarray(atlas[::-1,:,k].clip(0,255).astype('uint8')).save(file)
    im=bpy.data.images.load(str(file))
    if name!='BaseColor':im.colorspace_settings.name='Non-Color'
    for mat in mats:
        tree=mat.node_tree
        tex=tree.nodes.new('ShaderNodeTexImage')
        tex.image=im
        out=tex.outputs[0]
        if name=='Normal':
            node=tree.nodes.new('ShaderNodeNormalMap')
            tree.links.new(out,node.inputs['Color'])
            out=node.outputs[0]
        tree.links.new(out,tree.nodes['Principled BSDF'].inputs[slot])
for filename,data in [('pbr',{o.name:paths for o in obs}),('rig',rig)]:
    (root/(filename+'.json')).write_text(json.dumps(data,indent=2))
bpy.ops.export_scene.fbx(filepath=str(root/(key+'.fbx')),use_selection=True,bake_space_transform=True,axis_forward='-Z',axis_up='Y',add_leaf_bones=False,bake_anim=False,path_mode='RELATIVE')
w,h,d=np.ptp(points,axis=0)
bottom=np.min(points,axis=0)[1]+168
(root/'CHECKS.md').write_text(f"""# Quillmere Comline III fit

Head space, 280 mm per stud. Overall width x height x depth including boom
is {w:.2f} x {h:.2f} x {d:.2f} mm ({w/280:.4f} x {h/280:.4f} x {d/280:.4f} studs).

Minimum head clearance {gap:.3f} mm. Zero intersections with the
336 mm rounded cube (72 mm radius). Each triangle clears a supporting plane
normal to the direction from the inner cube to the triangle centroid or an axis-aligned plane. Adaptive subdivision refines the lower bound to within 0.00002 mm of the cushion at x = 169.5 mm.
Lowest point clears the neutral torso top by {bottom:.2f} mm.

| Mesh | Triangles |
|---|---:|
"""+''.join(f"| {o.name} | {len(o.data.polygons)} |\n" for o in obs)+f"""| Total | {sum(len(o.data.polygons) for o in obs)} |

Identity transforms and one UV set per mesh. Zero overlaps by triangle
separating-axis test across the full atlas. Four shared 1024 x 1024 maps.
""")
for o in obs:o.location.z=.392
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
        bpy.ops.mesh.primitive_uv_sphere_add(segments=24,ring_count=12,location=(x,-.1682,.392+z))
        ob=bpy.context.object
        ob.scale=(w,.001,h)
        ob.rotation_euler.y=ang
        ob.data.materials.append(ink)
    for s in (-1,1):
        mark(s*.061,-.001,.012,.014)
        block((s*.061,-.1686,.414),(.059,.002,.006),.0009,(.036,.019,.016))
    mark(0,-.085,.037,.0035)
def previews(root,obs,center,scale,detail,size=800):
    sc=bpy.context.scene
    sc.view_settings.exposure=-1.47
    sc.render.engine='CYCLES'
    sc.cycles.samples=9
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
    for view,vec in [('closeup',detail[2]),('34',(.46,-1,.19)),('front',(0,-1,0)),('back',(0,1,0)),('left',(1,0,0))]:
        if view=='34':mannequin()
        target,cam.data.ortho_scale=detail[:2] if view=='closeup' else (center,scale)
        cam.location=Vector(target)+Vector(vec)*2
        aim(cam,target)
        sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
        bpy.ops.render.render(write_still=True)

previews(root,obs,(0,0,.387),.525,((0,-.038,.425),.526,(.96,-1,.42)))
refs=root.parents[3]/'gear-refs'
ref=refs/'queue/refs/headsets/headset-5.png'
if ref.exists():
    sheet=Image.new('RGB',(4010,800),'#15171a')
    sheet.paste(Image.open(ref),(0,55))
    for j,k in enumerate(['34','front','left','back']):
        sheet.paste(Image.open(root/'previews'/f'preview_{k}.png'),(810+800*j,0))
    sheet.save(refs/('compare_'+key+'.png'))
assert gap>0 and bottom>0

