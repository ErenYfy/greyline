"""Grimwald Bergen. Run with blender -b -P build_pack_grimwald_bergen.py"""
import bpy,bmesh,json,sys
import numpy as np
from pathlib import Path
from math import *
from mathutils import Vector
bpy.ops.wm.read_factory_settings(use_empty=True)
root=Path(__file__).parent
ID=root.name
for d in ['textures_pbr','previews']:(root/d).mkdir(exist_ok=True)
palette={'Cordura':('3c4448',.82),'Webbing':('2e3430',.76),'Binding':('6a6e62',.78),'Acetal':('364332',.49),'Zip':('262c29',.38)}
C,W,T,P,M=palette
parts={k:([],[],[]) for k in palette}
charts=[]
# Work in studs relative to shoulder height, with positive depth behind wearer.
def sweep(k,rows,smooth=True):
    a=np.array(rows,float)
    m,n,_=a.shape
    v,f,u=parts[k]
    start=len(v)
    v.extend(a.reshape(-1,3))
    def chart(w,h):
        charts.append([k,w,h])
        return charts[-1]
    x=np.r_[0,np.cumsum(np.linalg.norm(a-np.roll(a,-1,1),axis=2).mean(0))]
    y=np.r_[0,np.cumsum(np.linalg.norm(np.diff(a,axis=0),axis=2).mean(1))]
    c=chart(x[-1],y[-1])
    for i in range(m-1):
        for j in range(n):
            l=start+i*n
            b=l+(j+1)%n
            f.append((l+j,b,b+n,l+j+n))
            u.append((c,[(x[j],y[i]),(x[j+1],y[i]),(x[j+1],y[i+1]),(x[j],y[i+1])],smooth))
    for i in (0,m-1):
        # Convex section caps, mapped to regular polygons.
        r=x[-1]/tau
        c=chart(2*r,2*r)
        f.append(tuple(range(start+i*n,start+i*n+n)))
        u.append((c,[(r*(1+cos(tau*j/n)),r*(1+sin(tau*j/n))) for j in range(n)],False))
def section(t):
    return copysign(abs(t)**.44,t) if abs(t)>1e-6 else 0
def bag(cx,d,w,h,profile,k=C,n=24):
    rows=[]
    for z,b,arch in profile:
        row=[]
        for i in range(n):
            t=tau*i/n
            x,y=section(cos(t)),section(sin(t))
            row.append((cx+w*b*x/2,d+h*b*y/2,z-arch*x*x))
        rows.append(row)
    sweep(k,rows)
def band(path,width,axis=(1,0,0),th=.019,k=W):
    rows=[]
    for i,p in enumerate(path):
        t=(Vector(path[min(i+1,len(path)-1)])-Vector(path[max(0,i-1)] )).normalized()
        a=Vector(axis)*width/2
        b=t.cross(Vector(axis)).normalized()*th/2
        rows.append([Vector(p)+a*s+b*r for s,r in [(-1,-1),(1,-1),(1,1),(-1,1)]])
    sweep(k,rows,False)
def block(x,d,z,w,h,l,k=W):
    band([(x,d,z-l/2),(x,d,z+l/2)],w,th=h,k=k)
def trim(x,d,w,h,z,a):
    bag(x,d,w,h,[(z-.009,.99,a),(z,1,a),(z+.018,1,a),(z+.022,.985,a)],T)
# Main sack and peaked storm cover
bag(0,.957,1.31,.68,[(-2.16,.83,0),(-1.88,.96,0),(-1.52,1,0),(-.95,.98,0),(-.38,1,0),(-.06,.94,0),(.13,.74,0)])
bag(0,.998,1.405,.747,[(-.20,.95,.07),(-.183,1,.07),(-.10,.99,.08),(.175,.973,.148),(.29,.92,.16),(.366,.805,.14),(.402,.63,.105),(.41,.37,.036)])
trim(0,.998,1.418,.756,-.189,.07)
trim(0,.998,1.378,.738,.163,.148)
# Lower compartment and curved zip guard
bag(0,.96,1.30,.84,[(-2.34,.59,0),(-2.305,.8,0),(-2.22,.93,0),(-2.06,1,0),(-1.70,1,.14),(-1.49,.89,.12)])
bag(0,.96,1.34,.885,[(-1.677,.97,.185),(-1.66,1,.18),(-1.54,.99,.17),(-1.45,.89,.14)])
# Front pouch
bag(0,1.377,1.14,.346,[(-1.54,.77,-.027),(-1.517,.93,-.03),(-1.44,.997,-.02),(-1.05,1,0),(-.57,.988,.02),(-.35,.92,.02)])
bag(0,1.37,1.18,.42,[(-.607,.96,.033),(-.59,1,.033),(-.31,.994,.04),(-.24,.96,.045),(-.207,.87,.05),(-.198,.53,.03)])
trim(0,1.37,1.187,.426,-.60,.033)
# Moulded side-release clasps with inset flex tabs and ladder loops
def buckle(x,d,z,s=1,side=0):
    def bar(u,v,w,a,b,c,k=P):
        X,D=x+u*s,d+v*s
        if side:X,D,a,b=x+side*v*s,d+u*s,b,a
        block(X,D,z+w*s,a*s,b*s,c*s,k)
    for sign in (-1,1):
        bar(0,0,sign*.109,.135,.034,.018)
        for q in (-1,1):bar(q*.059,0,sign*.087,.017,.032,.048)
        bar(sign*.054,0,0,.021,.038,.051)
    bar(0,0,0,.077,.052,.142)
    for q in (-1,1):bar(0,0,q*.054,.136,.05,.043)
def slider(x,d,z,w=.136,h=.065):
    for q in (-1,1):
        block(x,d,z+q*h/2,w,.026,.015,P)
        block(x+q*w/2,d,z,.015,.026,h,P)
for s in (-1,1):
    x=.293*s
    band([(x,d,z) for d,z in [(1.575,-.435),(1.594,-.55),(1.579,-.675),(1.562,-.85),(1.566,-1.34),(1.547,-1.446)]],.108)
    buckle(x,1.588,-.776,1.06)
    band([(x,1.596,-.875),(x,1.584,-1.32),(x,1.592,-1.39)],.103)
    for z in (-.72,-.976,-1.235):block(s*.568,1.353,z,.035,.149,.124)
    # Long lid retainers and lower cradle
    x=s*.566
    band([(x,d,z) for d,z in [(1.258,.09),(1.341,-.05),(1.351,-.226),(1.256,-.42),(1.246,-1.32),(1.30,-1.66),(1.32,-1.85),(1.285,-2.115),(1.147,-2.178)]],.103)
    slider(x,1.365,-.081)
    slider(x,1.353,-.254)
    block(x,1.369,-.17,.23,.033,.104)
    band([(x,1.355,-.255),(x,1.296,-.48),(x,1.29,-.947)],.102)
    buckle(x,1.341,-1.864)
    first={k:len(v) for k,(v,_,_) in parts.items()}
    # Rocket pockets
    x=.841*s
    bag(x,.943,.477,.548,[(-1.87,.69,0),(-1.83,.91,0),(-1.75,1,0),(-1.49,.99,0),(-1.27,1,0),(-1.04,.98,0),(-.727,1,0),(-.59,.92,0)],n=20)
    bag(x,.943,.517,.595,[(-.892,.94,.024),(-.876,1,.024),(-.63,1,.02),(-.548,.91,.023),(-.503,.64,.018)],n=20)
    trim(x,.943,.519,.597,-.889,.024)
    for z in (-1.038,-1.465):
        bag(x,.943,.493,.564,[(z-.056,.976,0),(z-.05,1,0),(z+.05,1,0),(z+.056,.976,0)],W,20)
        slider(x,1.238,z,.081,.112)
        block(x,1.25,z,.014,.028,.112,P)
        band([(x,1.246,z),(x+.133*s,1.23,z-.008)],.10,(0,0,1))
    band([(s*a,.943,z) for a,z in [(1.098,-.704),(1.117,-.84),(1.103,-.974),(1.096,-1.52)]],.082,(0,1,0))
    buckle(1.122*s,.943,-.986,.826,s)
    for k,(v,_,_) in parts.items():
        for j in range(first[k],len(v)):
            X,D,Z=v[j]
            v[j]=(X,(D-.943)*1.13+.955,Z+.09)
    # Twin cord pulls
    block(.036*s,1.396,-1.69,.048,.045,.048,M)
    band([(.036*s,1.405,-1.69),(.051*s,1.417,-1.845),(.026*s,1.42,-1.86),(.02*s,1.407,-1.70)],.013,th=.013)
    block(.04*s,1.422,-1.833,.047,.03,.052,P)
band([(x,1.387-.09*(x/.56)**4,-2.176+.101*(x/.56)**2) for x in np.linspace(-.56,.56,17)],.085,(0,0,1))
band([(x,1.385-.08*(x/.58)**4,-1.693-.171*(x/.63)**2) for x in np.linspace(-.58,.58,23)],.029,(0,0,1),.018,P)
band([(0,d,z) for d,z in [(.695,.303),(.763,.375),(.86,.417),(1.133,.425),(1.294,.381),(1.355,.29),(1.378,.193),(1.388,-.197)]],.101)
buckle(0,1.405,.004,.88)
# Reinforcement across the crown and outer edges of pocket straps
for s in (-1,1):
    for d in (.87,1.08):
        band([(x*s,d,z) for x,z in [(.014,.415),(.234,.386),(.395,.327),(.52,.261),(.617,.155),(.64,.082)]],.082,(0,1,0),.014)
    for edge in (-1,1):
        band([(.293*s+edge*.043,d,z) for d,z in [(1.606,-.894),(1.594,-1.32),(1.601,-1.382)]],.005,th=.005)
    for z in (-.72,-.976,-1.235):
        block(s*.577,1.353,z,.016,.093,.088)
# Harness wraps over and under the torso box.
for s in (-1,1):
    x=s*.766
    band([(x if d<.65 else .542*s,d,z) for d,z in [(.81,-.22),(.644,-.062),(.565,-.014),(.522,.041),(.43,.035),(-.46,.035),(-.528,.028),(-.536,-.052),(-.536,-1.023)]],.239,th=.044,k=C)
    band([(x if d<.65 else .542*s,d,z) for d,z in [(.49,.062),(-.475,.062),(-.554,.045),(-.566,-.033),(-.566,-.97),(-.523,-1.149),(-.523,-1.966),(-.52,-2.02),(-.45,-2.026),(.49,-2.026),(.73,-2.1)]],.113)
    slider(x,-.583,-.907,.166,.119)
    block(x,-.582,-.655,.222,.026,.065)
    block(x,-.582,-.34,.222,.026,.065)
    band([(x,-.59,-.96),(x,-.551,-1.183),(x,-.548,-1.388)],.105)

# Compress the cargo envelope while preserving the shoulder and head clearances.
for v,_,_ in parts.values():
    for i,(x,d,z) in enumerate(v):
        v[i]=(x,d-.044*max(0,d-.65),z)
# Allocate padded, disjoint chart rectangles in one shared atlas.
for scale in range(165,40,-2):
    x=y=line=0
    for c in sorted(charts,key=lambda v:-v[2]):
        w,h=[ceil(t*scale)+6 for t in c[1:3]]
        if x+w>1024:y+=line;x=line=0
        if w>1024 or y+h>1024:break
        c[3:]=[x,y,w,h]
        x+=w
        line=max(line,h)
    else:break
else:raise ValueError('atlas')
print('density',scale)
idx=np.zeros((1024,1024),int)
used=np.zeros_like(idx)
for k,_,_,x,y,w,h in charts:
    used[y:y+h,x:x+w]+=1
    idx[y:y+h,x:x+w]=list(parts).index(k)
assert used.max()==1
Y,X=np.indices(idx.shape)
rng=np.random.default_rng(42)
grain=rng.normal(size=idx.shape)
weave=np.where(idx==1,np.sin(Y*2.35)*.85+.22*np.cos(X*2.5),np.sin(X*2.64)*np.cos(Y*2.18))
relief=(weave+.35*grain)*np.where(idx<3,.155,.018)
dy,dx=np.gradient(relief)
normal=np.stack((-dx,-dy,np.ones_like(dx)),2)
normal/=np.linalg.norm(normal,axis=2,keepdims=True)
tone=np.array([list(bytes.fromhex(t)) for t,r in palette.values()])[idx]/255
tone*=1+(relief*.46+grain*.021)[:,:,None]
rough=np.array([r for t,r in palette.values()])[idx]+relief*.24
maps={}
for name,arr in [('BaseColor',tone),('Metalness',(idx==4)*.89),('Roughness',rough),('Normal',normal*.5+.5)]:
    path=f'textures_pbr/{ID}_{name}.png'
    im=bpy.data.images.new(name,1024,1024,alpha=False)
    im.colorspace_settings.name='Non-Color'
    rgba=np.ones((1024,1024,4),np.float32)
    rgba[:,:,:3]=arr if arr.ndim==3 else arr[:,:,None]
    im.pixels.foreach_set(rgba.ravel())
    im.filepath_raw=str(root/path)
    im.file_format='PNG'
    im.save()
    maps[name]=path
rig=dict(item=ID,units='m',studM=.28,axes='roblox: +X character right, +Y up, +Z back (front -Z)',bodyCentres=dict(UpperTorso=[0,0,0]),meshes={})
allpts=[]
tri=[]
objects=[]
def xyz(p):return Vector((p[0],-p[1],p[2]+.5))*.28
for k,(v,f,u) in parts.items():
    name='UpperTorso_'+k
    mesh=bpy.data.meshes.new(name)
    mesh.from_pydata([xyz(p) for p in v],[],f)
    uv=mesh.uv_layers.new()
    for poly,(c,coords,smooth) in zip(mesh.polygons,u):
        poly.use_smooth=smooth
        for i,(a,b) in zip(poly.loop_indices,coords):
            uv.data[i].uv=((c[3]+3+a*scale)/1024,(c[4]+3+b*scale)/1024)
    bm=bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    bmesh.ops.triangulate(bm,faces=list(bm.faces))
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()
    obj=bpy.data.objects.new(name,mesh)
    bpy.context.collection.objects.link(obj)
    objects.append(obj)
    obj.select_set(True)
    mat=bpy.data.materials.new(k)
    mat.use_nodes=True
    tree=mat.node_tree
    bs=tree.nodes.get('Principled BSDF')
    for key,path in maps.items():
        node=tree.nodes.new('ShaderNodeTexImage')
        node.image=bpy.data.images.load(str(root/path),check_existing=True)
        node.image.colorspace_settings.name='sRGB' if key=='BaseColor' else 'Non-Color'
        out=node.outputs[0]
        if key=='Normal':
            nm=tree.nodes.new('ShaderNodeNormalMap')
            tree.links.new(out,nm.inputs['Color'])
            out=nm.outputs[0]
        tree.links.new(out,bs.inputs[{'BaseColor':'Base Color','Metalness':'Metallic'}.get(key,key)])
    mesh.materials.append(mat)
    pts=np.array(v)
    allpts.extend(v)
    tri.extend(pts[np.array([p.vertices[:] for p in mesh.polygons])])
    q=(pts[:,[0,2,1]]+[0,.5,0])*.28
    rig['meshes'][name]=dict(part='UpperTorso',min=q.min(0).tolist(),max=q.max(0).tolist(),tris=len(mesh.polygons))
    assert len(mesh.uv_layers)==1 and obj.matrix_basis.is_identity
for file,data in [('rig',rig),('pbr',{o.name:maps for o in objects})]:
    (root/(file+'.json')).write_text(json.dumps(data,indent=2))
from mathutils import Matrix
turn=Matrix.Diagonal((-1.,-1.,1.,1.))
for o in objects:o.data.transform(turn)
bpy.ops.export_scene.fbx(filepath=str(root/(ID+'.fbx')),use_selection=True,axis_forward='-Z',axis_up='Y',apply_unit_scale=False,global_scale=.0357142857,bake_anim=False,path_mode='RELATIVE',bake_space_transform=True)
from io_scene_fbx import parse_fbx
data,_=parse_fbx.parse(str(root/(ID+'.fbx')))
records=next(a for a in data.elems if a.id==b'Objects')
def elements(a,key):return [b for b in a.elems if b.id==key]
geos=elements(records,b'Geometry')
assert len(geos)==len(objects)==len(elements(records,b'Model'))
for model in elements(records,b'Model'):
    props=elements(model,b'Properties70')[0]
    for attr in elements(props,b'P'):
        if attr.props[0] in (b'Lcl Translation',b'Lcl Rotation',b'Lcl Scaling'):
            assert np.allclose(attr.props[4:],float(attr.props[0]==b'Lcl Scaling'),atol=1e-6)
for geo in geos:
    name=geo.props[1].split(bytes([0]))[0].decode()
    ob=bpy.data.objects[name]
    coords=np.array(elements(geo,b'Vertices')[0].props[0]).reshape(-1,3)
    assert np.allclose(coords*.28,[(x,z,-y) for x,y,z in (p.co for p in ob.data.vertices)],atol=1e-6)
    assert len(elements(geo,b'LayerElementUV'))==1
    assert len(elements(geo,b'PolygonVertexIndex')[0].props[0])==3*len(ob.data.polygons)
for o in objects:o.data.transform(turn)
pts=np.array(allpts)
tri=np.array(tri)
def clearance(center,half):
    gap=np.maximum(0,np.maximum(tri.min(1)-center-half,center-tri.max(1)-half))
    return np.linalg.norm(gap,axis=1).min()
gaps=[clearance(np.array(c),h) for c,h in [((0,0,-1),(1,.5,1)),((0,0,.6),(.6,.6,.6)),((-1.5,0,-1),(.5,.5,1)),((1.5,0,-1),(.5,.5,1))]]
print('FIT',gaps,len(tri),np.ptp(pts,0),flush=True)
assert min(gaps)>0 and len(tri)<15000
w,d,h=np.ptp(pts,0)
checks=f"""# Grimwald Bergen fit

Measured in studs with the shoulder line at zero.

- Width {w:.4f}, height {h:.4f}, depth from back plane {pts[:,1].max()-.5:.4f}
- Overall depth with harness {d:.4f}
- Shoulder rise {pts[:,2].max():.4f}
- Zero intersections. Conservative minimum clearances from triangle bounding boxes against full, unrounded body boxes are {gaps[0]:.4f} torso, {gaps[1]:.4f} head and {min(gaps[2:]):.4f} hanging arms.
- Identity transforms and one UV set per mesh. Zero overlaps by construction across {len(charts)} disjoint padded rectangles, each containing a monotone quad grid or convex cap.
- {len(tri)} triangles total

"""
(root/'CHECKS.md').write_text(checks+'\n'.join(f"- {k}  {v['tris']}" for k,v in rig['meshes'].items()))
(root/'README.md').write_text("""# Grimwald Bergen

Charcoal Cordura sack with a crowned storm lid, bound hems, twin-clasp front pocket and a zippered sleeping compartment with paired cord pulls. Two detachable-style side pouches each carry two compression bands. Olive-black webbing runs over both shoulders and returns under the torso. All components are static and attach to UpperTorso.

Rebuild with Blender 5.3 in background mode using the included Python script. FBX coordinates are in studs. The rig uses metres at 0.28 m per stud. All five material groups share the same four maps.
""")
sc=bpy.context.scene
sc.view_settings.exposure=-1.22
sc.render.engine='CYCLES'
sc.cycles.samples=10
sc.cycles.use_denoising=True
sc.cycles.max_bounces=3
sc.render.resolution_x=sc.render.resolution_y=800
sc.render.resolution_percentage=100
sc.world=bpy.data.worlds.new('Studio')
sc.world.color=(.31,.35,.41)
def aim(o,target):o.rotation_euler=(Vector(target)-o.location).to_track_quat('-Z','Y').to_euler()
for pos,power,r in [((-.65,-.85,1.55),15,.95),((1,-.4,.85),13,.72),((-1.15,.04,.32),12,1.0),((0,1.1,.12),8,.8),((.15,1,1.28),23,.65),((0,-1.28,-.13),5,.55)]:
    bpy.ops.object.light_add(type='AREA',location=pos)
    l=bpy.context.object
    l.data.energy=power
    l.data.shape='DISK'
    l.data.size=r
    aim(l,xyz((0,.91,-.9)))
bpy.ops.object.camera_add()
cam=sc.camera=bpy.context.object
cam.data.type='ORTHO'
body=[]
for x,z,size in [(0,-1,(2,1,2)),(-1.5,-1,(1,1,2)),(1.5,-1,(1,1,2)),(0,.6,(1.2,)*3),(-.5,-3,(.98,1,2)),(.5,-3,(.98,1,2))]:
    bpy.ops.mesh.primitive_cube_add(size=1,location=xyz((x,0,z)))
    o=bpy.context.object
    o.dimensions=Vector(size)*.28
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    mod=o.modifiers.new('Rounded','BEVEL')
    mod.width=.016
    mod.segments=4
    mat=bpy.data.materials.new('Form')
    mat.diffuse_color=(.63,.405,.28,1) if z>0 else (.116,.153,.127,1)
    mat.use_nodes=True
    mat.node_tree.nodes.get("Principled BSDF").inputs["Base Color"].default_value=mat.diffuse_color
    o.data.materials.append(mat)
    body.append(o)
for view,vec,d,z,size in [('34',(-.55,-1,.12),.91,-.965,3.18),('front',(0,1,0),0,-.64,4.35),('left',(-1,0,0),.48,-.64,4.1),('back',(0,-1,0),0,-.64,4.35),('closeup',(.61,-1,.31),.72,-.93,3.21)]:
    if '--draft' in sys.argv and view!='34':continue
    for o in body:o.hide_render=view=='closeup'
    target=xyz((0,d,z))
    cam.data.ortho_scale=size*.28
    cam.location=target+Vector(vec)*2
    if view=='34':
        cam.data.type='PERSP'
        cam.location=target+Vector((-.655,-1,.144)).normalized()*1.39
        cam.data.lens=53
    else:cam.data.type='ORTHO'
    aim(cam,target)
    sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
    bpy.ops.render.render(write_still=True)

