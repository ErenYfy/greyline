"""Grimwald Jump Carrier. Run with Blender 5.3 and a Python with Pillow."""
from pathlib import Path
import os, json, subprocess, shutil, tempfile
import bpy, bmesh, numpy as np
from mathutils import Vector
from math import sin, cos, pi

root=Path(__file__).resolve().parent
key=root.name
tex=root/'textures_pbr'
prev=root/'previews'
for folder in (tex,prev):folder.mkdir(exist_ok=True)
py=os.getenv('PIL_PYTHON') or str(next((Path.home()/'.cache/codex-runtimes').glob('*/dependencies/python/python.exe'),shutil.which('python')))
bpy.ops.wm.read_factory_settings(use_empty=True)
groups={}
kinds=[]
# Coordinates in studs relative to combined torso. Front is negative Blender Y.
def solid(group,kind,rows,r=.004,closed=False):
    bm=groups.setdefault(group,bmesh.new())
    if kind not in kinds:kinds.append(kind)
    rings=[[bm.verts.new(p) for p in row] for row in rows]
    faces=[]
    def face(v):
        f=bm.faces.new(v)
        f.material_index=kinds.index(kind)
        faces.append(f)
    if not closed:
        face(rings[0][::-1])
        face(rings[-1])
    for a,b in zip(rings,rings[1:]+rings[:int(closed)]):
        for j in range(len(a)):face([a[j-1],a[j],b[j],b[j-1]])
    bmesh.ops.recalc_face_normals(bm,faces=faces)
    bm.normal_update()
    if r:
        edges={e for f in faces for e in f.edges if e.calc_face_angle()>.38}
        bmesh.ops.bevel(bm,geom=list(edges),offset=r,segments=1,affect='EDGES',clamp_overlap=True,material=kinds.index(kind))
def panel(g,k,outline,y,d,r=.004):
    solid(g,k,[[(x,v,z) for x,z in outline] for v in (y-d/2,y+d/2)],r)
def box(g,k,x,y,z,w,d,h,r=.004,a=0):
    panel(g,k,[(x+i*w*cos(a)/2-j*h*sin(a)/2,z+i*w*sin(a)/2+j*h*cos(a)/2)
               for i,j in [(-1,-1),(1,-1),(1,1),(-1,1)]],y,d,r)
C,W,L,H,M='Cordura','Webbing','Loop','Harness','Hardware'
outline=[(-.495,-.928),(.495,-.928),(.544,-.88),(.544,.358),(.325,.708),(.282,.728),(-.282,.728),(-.325,.708),(-.544,.358),(-.544,-.88)]
for f in (-1,1):
    panel(C,'shell',outline,f*.573,.12,.021)
    panel(C,'binding',[(x*.987,z*.991) for x,z in outline],f*.518,.022,.008)
    for s in (-1,1):
        # Open laminated yoke, with two unequal legs around a tapered window.
        outer=[(.332,.628),(.595,.966),(.617,.994),(.829,.994),(.812,.839),(.607,.362),(.533,.307),(.442,.463)]
        inner=[(.51,.662),(.632,.861),(.664,.88),(.737,.857),(.728,.814),(.614,.595),(.569,.576),(.535,.604)]
        solid(H,'suede',[[(s*x,f*y,z) for (x,z),y in [(p,.55),(p,.582),(q,.582),(q,.55)]]
                         for p,q in zip(outer,inner)],.004,True)
        box(W,'olive',s*.69,f*.592,.854,.158,.03,.032,.006,-s*.33)
        box(W,'tan',s*.718,f*.573,.976,.218,.042,.054,.006)
for s in (-1,1):
    path=[(-.568,.961),(-.559,1.005),(-.522,1.036),(-.443,1.046),(.443,1.046),(.522,1.036),(.559,1.005),(.568,.961)]
    def bridge(path,w,t,k):
        rows=[]
        for i,(y,z) in enumerate(path):
            u,v=path[max(0,i-1)]
            a,b=path[min(len(path)-1,i+1)]
            n=Vector((v-b,a-u)).normalized()
            rows.append([(s*.728+j*w/2,y+n.x*l*t/2,z+n.y*l*t/2) for j,l in [(-1,-1),(1,-1),(1,1),(-1,1)]])
        solid(W,k,rows,.004)
    bridge(path,.213,.032,'olive')
    box(C,'pad',s*.732,0,1.05,.235,.89,.074,.018)
    for y in (-.39,.39):box(W,'strap',s*.732,y,1.055,.242,.077,.081,.007)
    # Three elastic courses bend around both corners. Keep the centre span paper thin.
    for i,z in enumerate([-.186,-.478,-.77]):
        track=[(.52,-.695,.009),(.638,-.691,.01),(.69,-.61,.01),(.758,-.54,.009),(.922,-.524,.009),(.989,-.52,.007),(1.009,-.505,.005),(1.009,.505,.005),(.989,.52,.007),(.932,.524,.008),(.741,.533,.01),(.57,.631,.01),(.38,.652,.01)]
        rows=[]
        for j,(x,y,t) in enumerate(track):
            a,b,_=track[max(j-1,0)]
            c,d,_=track[min(j+1,len(track)-1)]
            n=Vector((d-b,a-c)).normalized()
            rows.append([(s*(x+n.x*t*k),y+n.y*t*k,z+h*.065) for k,h in [(-1,-1),(1,-1),(1,1),(-1,1)]])
        solid(W,'band'+str(i),rows,.0015)
    for y in (-.34,.27):box(W,'strap',s*1.014,y,-.478,.009,.057,.705,.002)
    box(W,'strap',s*.626,-.696,-.478,.05,.024,.695,.004)
    box(W,'strap',s*.48,.668,-.518,.062,.025,.66)
# Upper admin pocket, bound zipper and slider
panel(C,'pocket',[(-.53,0.210),(.53,0.210),(.53,0.367),(.318,0.671),(-.318,0.671),(-.53,0.367)],-.639,.033,.009)
box(W,'olive',0,-.644,0.674,.657,.026,.032)
box(M,'zip',0,-.66,0.675,.613,.012,.013,.002)
box(M,'metal',.259,-.67,0.675,.048,.02,.026,.004)
box(M,'metal',.29,-.682,0.644,.091,.012,.019,.003,-.78)
box(W,'strap',0,-.666,0.473,.778,.024,.112)
for s in (-1,1):box(W,'dark',s*.448,-.665,0.288,.171,.026,.073)
for i in range(3):box(L,'molle',0,-.687,0.521-i*.119,.659,.055,.12,.009)
box(W,'label',-.385,-.687,0.386,.135,.012,.042,.002,.81)
box(W,'padlabel',-.733,-.278,1.09,0.210,.045,.009,.002)
# Kangaroo pouch and two independent hook-and-loop leaves
box(L,'pile',0,-.642,-.448,1.068,.047,.906,.016)
box(C,'olive',0,-.665,-.478,1.146,.035,.68,.012)
for s in (-1,1):
    box(L,'leaf',s*.325,-.696,-.478,.56,.056,.654,.011)
    for z in (-.187,-.769):box(W,'strap',s*.334,-.729,z,.585,.024,.097,.006)
# Rear extraction handle, patch field, vertical zipper tapes and PALS
box(L,'rear',0,.647,.365,.735,.044,.33,.01)
for z in (.572,.134,-.026,-.197,-.372,-.547,-.722):
    box(W,'strap',0,.655,z,.875 if z<.5 else .633,.044,.108,.008)
for s in (-1,1):
    box(W,'olive',s*.505,.639,-.206,.049,.036,.939)
    box(M,'zip',s*.505,.66,-.206,.016,.009,.898,.002)
    box(M,'metal',s*.505,.67,.242,.031,.023,.049)
    box(W,'strap',s*.212,.686,.539,.082,.038,.157)
box(W,'olive',0,.707,.59,.507,.052,.086,.011)
for z in (-.285,-.46,-.635):
    for s in (-1,1):box(W,'cord',0,.673+s*.004,z,.342,.021,.017,.003,s*.52)

# Pack every flat face into its own padded rectangle, including bevels.
charts=[]
objects=[]
for group,bm in groups.items():
    bm.normal_update()
    mesh=bpy.data.meshes.new(group)
    bm.to_mesh(mesh)
    mesh.update()
    ob=bpy.data.objects.new('UpperTorso_'+group,mesh)
    bpy.context.collection.objects.link(ob)
    objects.append(ob)
    uv=mesh.uv_layers.new()
    for face in mesh.polygons:
        P=np.array([mesh.vertices[j].co[:] for j in face.vertices])
        E=np.roll(P,-1,0)-P
        u=E[np.linalg.norm(E,axis=1).argmax()]
        u/=np.linalg.norm(u)
        v=np.cross(face.normal[:],u)
        k=kinds[face.material_index]
        xy=P@np.array([u,v]).T
        xy-=xy.min(0)
        density=1
        if xy[:,1].max()<.029:density=.46
        if k in ('label','padlabel'):density=5
        if (P[:,1].mean()<0 and face.normal.y>.93) or (P[:,1].mean()>0 and face.normal.y<-.93):density*=.44
        charts.append((xy*density,P,u,v,k,uv,list(face.loop_indices)))
def pack(scale):
    dims=np.ceil(np.array([c[0].max(0) for c in charts])*scale).astype(int)+4
    x=y=h=0
    rects={}
    for i in np.argsort(-dims[:,1]):
        w,b=dims[i]
        if x+w>1024:y+=h;x=h=0
        if y+b>1024:return None
        rects[i]=(x,y,w,b)
        x+=w
        h=max(h,b)
    return rects
for scale in range(310,40,-5):
    rects=pack(scale)
    if rects:break
assert rects
print('Atlas',scale,len(charts),flush=True)
with tempfile.TemporaryDirectory() as tmp:
    path=Path(tmp)/'mark.raw'
    subprocess.run([py,'-c',"""from PIL import Image,ImageFont,ImageDraw
import sys
im=Image.new('L',(600,150))
ImageDraw.Draw(im).text((300,68),'Grimwald',font=ImageFont.truetype('arialbd.ttf',113),fill=255,anchor='mm')
open(sys.argv[1],'wb').write(im.resize((150,38)).tobytes())""",str(path)],check=True)
    label=np.fromfile(path,np.uint8).reshape(38,150)
atlas=np.zeros((1024,1024,8),np.uint8)
atlas[:,:,3:6]=[128,128,255]
rng=np.random.default_rng(92)
noise=rng.normal(size=(256,256))
def field(x,y,f):
    a=x*f
    b=y*f*1.54
    i,j=np.floor(a).astype(int),np.floor(b).astype(int)
    a-=i;b-=j
    a=a*a*(3-2*a);b=b*b*(3-2*b)
    return sum(noise[(i+p)%256,(j+q)%256]*(a if p else 1-a)*(b if q else 1-b) for p in (0,1) for q in (0,1))
palette={'olive':'796c4c','suede':'998363','tan':'a49470','leaf':'a49470','pile':'99895f','molle':'a49470','rear':'9b8a64','binding':'665c48','zip':'403932','metal':'594e3c','dark':'403b3b','cord':'594f3e','label':'191a1c','padlabel':'191a1c'}
used=np.zeros((1024,1024),bool)
for idx,(xy,P,u,v,k,uv,loops) in enumerate(charts):
    X,Y,w,h=rects[idx]
    assert not used[Y:Y+h,X:X+w].any()
    used[Y:Y+h,X:X+w]=True
    points=xy*scale
    for j,p in zip(loops,points):uv.data[j].uv=(p+[X+2,Y+2])/1024
    B,A=np.indices((h,w),dtype=float)
    A-=1.5;B-=1.5
    U,V=points.max(0)
    d=np.minimum.reduce([A,B,U-A,V-B])
    a=(A-points[0,0])/(scale*np.linalg.norm(xy[1]-xy[0])/np.linalg.norm(P[1]-P[0]))
    b=(B-points[0,1])/(scale*np.linalg.norm(xy[1]-xy[0])/np.linalg.norm(P[1]-P[0]))
    x,y,z=P[0,:,None,None]+a*u[:,None,None]+b*v[:,None,None]
    pile=k in ('molle','pile','leaf','rear')
    if k in palette:rgb=np.broadcast_to(list(bytes.fromhex(palette[k])),(h,w,3)).astype(float).copy()
    else:
        t=kinds.index(k)*1.71
        l=(x+y*.86)*.77+t
        m=(z+y*.46)*.73+t
        F=field(l,m,5)+.46*field(l,m,13)+.18*field(l,m,38)
        G=field(l+9,m,7)+.42*field(l,m,20)+.21*field(l,m,50)
        rgb=np.array([[135,136,87],[88,106,65],[107,89,75],[87,97,68],[168,162,112],[60,48,53],[207,199,164]],float)[np.select(
            [G>1.64,G<-2.08,F<-1,F>.98,F>.26,G<-.22],[6,5,3,4,2,1],0)]
    grain=rng.normal(size=(h,w))
    weave=np.sin(2.6*A+.32*grain)*np.cos(2.88*B)
    seam=(abs(d-2.6)<.7)&((A+B)%4.5<3)&(V>10)
    if k in ('leaf','strap','molle','rear'):
        seam|=(abs((x+.08)%.16-.08)<.004)&(B%4<3)&(k!='leaf')&(abs(y)>.63)
        if k=='leaf':
            seam|=((abs(abs(x)-.325)-.235>-.004)&(abs(abs(x)-.325)-.235<.004)&(B%4<3))|(abs(abs(x)-.325-(z+.478)*.96)<.004)|(abs(abs(x)-.325+(z+.478)*.96)<.004)
    if pile:rgb+=np.array([0,0,-6])*np.abs(weave[:,:,None])
    rgb+=(grain*(9 if pile else 4)+weave*(7 if pile else 5)-seam*31-13*np.exp(-np.maximum(d,0)/1.7))[:,:,None]
    if k=='zip':rgb+=((A%3)<1.5)[:,:,None]*36
    if k in ('label','padlabel') and V>12:
        a,b=((x+.385)*cos(.81)+(z-.386)*sin(.81),-(x+.385)*sin(.81)+(z-.386)*cos(.81)) if k=='label' else (x+.733,y+.278)
        rgb+=label[np.clip((19-b*900).astype(int),0,37),np.clip((75+a*1100).astype(int),0,149)][:,:,None]*.82
    n=rng.normal(size=(h,w,2))*(15 if pile else 6)
    n[:,:,1]+=weave*13
    rough=(117 if k=='metal' else 217 if pile else 199)+grain*6
    atlas[Y:Y+h,X:X+w]=np.clip(np.dstack((rgb,128+n,128+np.sqrt(np.maximum(0,127**2-(n*n).sum(2))),rough,np.full_like(A,211 if k=='metal' else 0))),0,255)
# Write lossless maps without a color transform.
import struct,zlib
def chunk(name,data):
    return struct.pack('>I',len(data))+name+data+struct.pack('>I',zlib.crc32(name+data))
mat=bpy.data.materials.new('Grimwald')
mat.use_nodes=True
nodes=mat.node_tree.nodes
link=mat.node_tree.links.new
maps={}
for name,slot,start,count in [('BaseColor','Base Color',0,3),('Normal','Normal',3,3),('Roughness','Roughness',6,1),('Metalness','Metallic',7,1)]:
    path=tex/f'{key}_{name}.png'
    maps[name]=path.relative_to(root).as_posix()
    data=b''.join(b'\0'+row.tobytes() for row in atlas[::-1,:,start:start+count])
    path.write_bytes(b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',1024,1024,8,2 if count==3 else 0,0,0,0))+chunk(b'IDAT',zlib.compress(data))+chunk(b'IEND',b''))
    node=nodes.new('ShaderNodeTexImage')
    node.image=bpy.data.images.load(str(path))
    if start:node.image.colorspace_settings.name='Non-Color'
    out=node.outputs[0]
    if start==3:
        normal=nodes.new('ShaderNodeNormalMap')
        link(out,normal.inputs['Color'])
        out=normal.outputs[0]
    link(out,nodes['Principled BSDF'].inputs[slot])
rig=dict(item=key,units='m',studM=.28,axes='roblox: +X character right, +Y up, +Z back (front -Z)',bodyCentres={'UpperTorso':[0,0,0]},meshes={})
tri=[]
for ob in objects:
    mesh=ob.data
    bm=bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.triangulate(bm,faces=list(bm.faces))
    bm.to_mesh(mesh)
    mesh.materials.append(mat)
    for p in mesh.polygons:p.material_index=0
    T=np.array([[mesh.vertices[j].co[:] for j in p.vertices] for p in mesh.polygons])
    tri.extend(T)
    for vert in mesh.vertices:vert.co=(vert.co-Vector((0,0,.2)))*.28
    pts=np.array([v.co[:] for v in mesh.vertices])[:,[0,2,1]]*[1,1,-1]
    rig['meshes'][ob.name]=dict(part='UpperTorso',min=pts.min(0).tolist(),max=pts.max(0).tolist(),tris=len(T))
    ob.select_set(True)
    print(ob.name,len(T),flush=True)
T=np.array(tri)
assert len(T)<15000
# Conservative separating distances to sharp boxes. A single axis suffices for each triangle.
def clearance(center,half):
    t=T-center
    return (np.maximum(t.min(1),-t.max(1))-half).max(1).min()
gap=clearance([0,0,0],[1,.5,1])
# Tighten the bound at the four vertical corners.
axes=np.array([(cos(a),sin(a),0) for a in np.arange(64)*pi/32])
gap=max(gap, np.maximum((T@axes.T).min(1)-abs(axes)@[1,.5,1],(T[:,:,2].min(1)-1)[:,None]).max(1).min())
head=clearance([0,0,1.6],[.6,.6,.6])
print('bounds',len(T),gap,head,flush=True)
assert min(gap,head)>0
bpy.ops.export_scene.fbx(filepath=str(root/(key+'.fbx')),use_selection=True,axis_forward='-Z',axis_up='Y',bake_space_transform=True,apply_scale_options='FBX_SCALE_UNITS',bake_anim=False,path_mode='RELATIVE')
for name,value in [('rig',rig),('pbr',{o.name:maps for o in objects})]:
    (root/(name+'.json')).write_text(json.dumps(value,indent=2)+'\n')
width,depth,height=np.ptp(T.reshape(-1,3),0)
(root/'CHECKS.md').write_text(f"""# Grimwald Jump Carrier

Width {width:.4f}, height {height:.4f}, depth {depth:.4f} studs.
Combined torso 2 × 2 × 1 centred 0.2 below UpperTorso. Minimum torso gap at least {gap:.4f} studs.
Head clearance at least {head:.4f} studs. Zero torso or head intersections, checked per triangle against sharp boxes enclosing the rounded proxies.
The flush arms leave no open channel. The bands enter each arm envelope by at most {width/2-1:.4f} studs, within the 0.06 side allowance.

Identity transforms, one UV layer per mesh. Zero overlaps across meshes by disjoint padded rectangles for flat faces. Shared 1024² atlas.

| Mesh | Triangles |
|---|---:|
"""+''.join(f"| {k} | {v['tris']} |\n" for k,v in rig['meshes'].items())+f"| Total | {len(T)} |\n",encoding='utf8')

def block(pos,dims,r,color):
    bpy.ops.mesh.primitive_cube_add(size=1,location=Vector(pos)*.28)
    o=bpy.context.object
    o.dimensions=Vector(dims)*.28
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    mod=o.modifiers.new('Round','BEVEL')
    mod.width=r*.28
    mod.segments=12
    o.modifiers.new('Normals','WEIGHTED_NORMAL')
    m=bpy.data.materials.new('Proxy')
    m.use_nodes=True
    m.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value=(*color,1)
    o.data.materials.append(m)
    return o
def mannequin():
    cloth=(.148,.18,.148)
    block((0,0,-.2),(2,1,2),.067,cloth)
    block((0,0,1.4),(1.2,)*3,.19,(.86,.57,.41))
    ink=(.038,.021,.015)
    for s in (-1,1):
        arm=block((1.5*s,0,-.2),(1,1,2),.085,cloth)
        block((.22*s,-.6,1.4),(.073,.012,.09),.005,ink)
        block((.22*s,-.6,1.49),(.2,.013,.024),.005,ink)
    block((0,-.6,1.12),(.25,.01,.023),.004,ink)
    return arm
sc=bpy.context.scene
sc.view_settings.exposure=-1.22
sc.render.engine='CYCLES'
sc.cycles.samples=10
sc.cycles.use_denoising=True
sc.cycles.max_bounces=3
sc.render.resolution_x=sc.render.resolution_y=800
sc.render.resolution_percentage=100
sc.world=bpy.data.worlds.new('Studio')
sc.world.color=(.145,.155,.17)
def aim(o,target):o.rotation_euler=(Vector(target)-o.location).to_track_quat('-Z','Y').to_euler()
for pos,power,r in [((-.65,-.85,1.1),48,.95),((1,-.4,.45),22,.72),((.15,1,.87),58,.65),((0,-.8,-.1),11,.55)]:
    bpy.ops.object.light_add(type='AREA',location=pos)
    l=bpy.context.object
    l.data.energy=power*.53
    l.data.shape='DISK'
    l.data.size=r
    aim(l,(0,0,-.05))
bpy.ops.object.camera_add()
cam=sc.camera=bpy.context.object
cam.data.type='ORTHO'
for view,vec,span in [('closeup',(.66,-1,.38),2.57),('34',(.38,-1,.18),2.30),('front',(0,-1,0),2.42),('back',(0,1,0),2.42),('left',(1,0,0),2.42)]:
    if view=='34':arm=mannequin()
    if view!='closeup':arm.hide_render=view in ('34','left')
    target=Vector((.016,-.026,-.05) if view=='34' else (0,0,-.04))
    cam.data.ortho_scale=span*.28
    cam.data.type='PERSP' if view=='34' else 'ORTHO'
    cam.data.lens=72
    cam.location=target+Vector(vec).normalized()*(1.38 if view=='34' else 2)
    aim(cam,target)
    sc.render.filepath=str(prev/f'preview_{view}.png')
    bpy.ops.render.render(write_still=True)
refs=Path.home()/'Documents/gear-refs'
if (refs/'queue/refs/vests/vest-07.png').exists():
    subprocess.run([py,'-c',"""from PIL import Image,ImageOps
from pathlib import Path
import sys
refs,prev=map(Path,sys.argv[1:])
out=Image.new('RGB',(4000,800))
for i,path in enumerate([refs/'queue/refs/vests/vest-07.png']+[prev/f'preview_{v}.png' for v in ['34','front','left','back']]):
    out.paste(ImageOps.pad(Image.open(path).convert('RGB'),(800,800)),(800*i,0))
out.save(refs/'compare_carrier_grimwald_jump.png')""",str(refs),str(prev)],check=True)

