"""Kordava Lynx. Dimensions in mm relative to Head."""
import sys
from pathlib import Path
from math import sin, cos, pi
import bpy, bmesh, numpy as np
from mathutils import Vector

sys.dont_write_bytecode = True
root = Path(__file__).resolve().parent
sys.path.insert(0, str(root.parent))
import gearkit as g
import gearkit_helmet as h
from gearkit_helmet import loft, box, disc, part, point

bpy.ops.wm.read_factory_settings(use_empty=True)
h.parts = {}
shell, rim, loop, rail, web, clip, metal, dark = range(8)
palette=['26282C','181A20','505660','292C33','17171A','202228','373B42','0E1015']

def edge(i):
    return np.interp(min(i,48-i),[0,3,4,5,6,7,8,9,10,12,14,16,19,24],
                     [34,32,28,17,-17,-61,-86,-97,-102,-104,-99,-87,-78,-76])

def ring(c,w,z,blend=0):
    row=[]
    for i in range(48):
        x,y,_=point(i,c,w-c,0)
        row.append((x,y*1.025,z+blend*edge(i)))
    return row

part('Shell')
dome=[(91,204,82),(86,201,105),(80,195,126),(73,186,146),
      (65,174,165),(57,159,182),(48,141,197),(39,120,210),
      (29,96,220),(20,69,227),(11,40,231),(4,15,232.5)]
loft([ring(96,116,181),ring(96,155,160),ring(96,174,120),
      ring(96,176,3,1),ring(96,190,2,1),ring(96,194,10,1),
      ring(96,201,20,.75),ring(95,205,38,.44),ring(94,205,57,.16)]
      +[ring(*r) for r in dome],shell)
part('Trim')
loft([ring(96,w,z,1) for w,z in [(181,4),(184,0),(194,0),(198,4),(198,13),(195,17),(190,16)]],rim,True)
disc((0,0,233),(0,0,1),15,5,rim,16)
disc((0,0,236),(0,0,1),10,4,rail,16)

# Swept brow peak. The short side returns follow the temple curve.
def arch(t,y,z):
    x=204*sin(t*1.35)
    height=z-83*t*t-16*t**6
    depth=y-13+123*t**4
    limit=-180+max(0,abs(x)-100)**2*.005+max(0,height-145)*.55
    return (x,min(depth,limit+.055*(depth-limit)),height)
steps=np.linspace(-1,1,29)
part('Shell')
loft([[arch(t,y,z) for y,z in [(-181,70),(-254,99),(-271,101),(-272,106),
       (-249,114),(-209,118),(-173,110)]] for t in steps],shell)
part('Rails')
loft([[arch(t,y,z) for y,z in [(-169,104),(-219,112),(-228,121),(-225,139),
       (-209,150),(-156,153)]] for t in steps],rim)
loft([[arch(t,y,z) for y,z in [(-228,138),(-226,154),(-155,203),(-123,196),
       (-123,142),(-169,115)]] for t in steps],rail,smooth=False)
part('Panels')
# Inset loop field with a raised binding.
def patch(t,v,d):
    return arch(t,-221+61*v-d*.58,157+42*v+d*.82)
def field(span,start,end,depth,m):
    rows=[]
    for u in np.linspace(-1,1,19):
        k=max(0,abs(u)-.88)*.62
        rows.append([patch(u*span,v,d) for v,d in [(start+k,-5),(start+k,depth),
                    (end-k,depth),(end-k,-5)]])
    loft(rows,m,smooth=False)
field(.63,0,1,3,rim)
field(.59,.055,.947,4,loop)

part('Rails')
for s in (-1,1):
    a=(s,0,0)
    # Flush pivot, short guide and ear cover.
    loft([[(s*x,y,z+dz) for x,dz in [(193,-15),(204,-15),(209,-11),(209,11),(204,15),(193,15)]]
          for y,z in [(-118,10),(-95,32),(-72,49),(-47,51),(-29,48)]],rail,smooth=False)
    for x,r,d,m in [(207,22,9,rim),(213,16,7,rail),(217,8,4,metal),(219,4,2,dark)]:
        disc((s*x,-45,49),a,r,d,m,12)
    loft([[(s*x,y,z) for y,z in [(-73,-9),(-60,1),(57,1),(73,-13),(65,-56),
           (42,-80),(12,-87),(-33,-83),(-62,-60)]] for x in (186,204)],clip,bev=1)
    box((s*207,-52,-29),(12,19,41),rim,2)
    for y,z in [(-52,-20),(-52,-39),(3,-70),(82,22)]:
        disc((s* (214 if y==-52 else 206),y,z),a,6,4,metal)
        disc((s* (216 if y==-52 else 208),y,z),a,3,1,dark,6)
    for t in (.78,.935):
        x,y,z=arch(s*t,-189,180)
        disc((x,y-3,z),(s*.48,-.77,.5),6,4,metal)
part('Comms')
box((-211.2,67,-36),(33.6,61.6,50.4),shell,7,seg=3)
box((-222,67,-36),(11,59,48),clip,5,seg=2)
box((-226,67,-36),(4,48,37),rail,2)
for y in (50,84):
    disc((-227,y,-36),(-1,0,0),4,2,metal)

part('Harness')
def band(path,width,m=web,axis=(1,0,0)):
    rows=[]
    for j,p in enumerate(path):
        tangent=Vector(path[min(len(path)-1,j+1)])-Vector(path[max(0,j-1)])
        a=tangent.cross(Vector(axis)).normalized()
        b=a.cross(tangent).normalized()
        if axis[2]:a,b=b,a
        rows.append([Vector(p)+a*(i*width/2)+b*k for i,k in [(-1,-2),(-1,2),(1,2),(1,-2)]])
    loft(rows,m,smooth=False)

def chin(width,tilt):
    rows=[]
    for i in range(-9,10):
        row=[]
        for t,d in [(-1,-2),(-1,2),(1,2),(1,-2)]:
            a=tilt*(1-.35*abs(i)/9)+t*width/156
            r=(79+d)*cos(a)
            row.append(point(i,96,r,-96+(79+d)*sin(a)))
        rows.append(row)
    loft(rows,web,smooth=False)
chin(21,-.46)
chin(13,-.88)

for s in (-1,1):
    band([(s*179,-91,-26),(s*176,-97,-94),(s*175,-96,-138)],24)
    band([(s*180,73,-46),(s*175,32,-91),(s*175,-95,-131)],22)
    box((s*177,-98,-124),(12,33,32),clip,3)
    box((s*184,-98,-124),(4,21,18),web,1)
    box((s*174,-68,-120),(10,13,30),rim,1,.29)
loft([[(x,y,z+abs(x)*.1) for y,z in [(-155,-155),(-159,-165),(-177,-141),
      (-180,-115),(-173,-111),(-168,-133)]] for x in (-65,-44,0,44,65)],clip)
for x in (-40,-20,0,20,40):
    disc((x,-179,-124),(0,-1,-.12),4,3,dark,8)

def finish(x,y,z,d,idx,pal):
    i=idx.astype(int)
    cloth=(i==loop)|(i==web)
    rng=np.random.default_rng(42)
    grain=rng.normal(size=len(i))
    stitch=(i==loop)&(abs(d-3)<.85)&((x+y+z)%6<4)
    rgb=np.array([list(bytes.fromhex(c)) for c in pal])[i].astype(float)
    rgb+=(grain*np.where(cloth,7,1.8)-stitch*29-11*np.exp(-d/1.3))[:,None]
    n=rng.normal(size=(len(i),2))*np.where(cloth,12,2)[:,None]
    # Staggered tufts, with a little jitter in fibre direction and pile height.
    mask=i==loop
    u=(np.where(abs(x[mask])>abs(y[mask]),y[mask],x[mask]))
    v=z[mask]-.7*np.maximum(abs(x[mask]),abs(y[mask]))
    phase=2*pi*v/5.4+.22*grain[mask]
    row=2*pi*u/5+.8*np.sin(phase/2)+.18*grain[mask]
    pile=np.cos(row)*np.cos(phase)
    rgb[mask]+=(5*pile-2*grain[mask])[:,None]
    n[mask]+=20*np.c_[np.sin(row)*np.cos(phase),np.cos(row)*np.sin(phase)]
    rough=np.where(cloth,222,np.where(i==metal,112,178))+grain*3
    rough[mask]+=12*pile+grain[mask]*4
    nz=np.sqrt(np.maximum(0,127**2-(n*n).sum(1)))
    return np.c_[rgb,128+n,128+nz,rough,(i==metal)*190]

obs=[]
for name,b in h.parts.items():
    m=bpy.data.meshes.new(name)
    bmesh.ops.triangulate(b,faces=list(b.faces))
    bmesh.ops.dissolve_degenerate(b,edges=list(b.edges),dist=1e-7)
    b.to_mesh(m)
    b.free()
    o=bpy.data.objects.new(name,m)
    bpy.context.collection.objects.link(o)
    for c in palette:m.materials.append(bpy.data.materials.new(c))
    obs.append(o)

counts={o.name:len(o.data.polygons) for o in obs}
print(root.name,counts,sum(counts.values()),flush=True)
# Separate any folded projections at triangle boundaries before repacking.
for attempt in range(10):
    try:
        uv=g.unwrap(obs)
        break
    except AssertionError as err:
        frame=err.__traceback__.tb_next.tb_frame.f_locals
        if 'bad' not in frame or attempt==9:raise
        split=set(np.array(frame['pairs'])[frame['bad']].flatten())
        offset=0
        for o in obs:
            m=o.data
            m.uv_layers.remove(m.uv_layers.active)
            b=bmesh.new()
            b.from_mesh(m)
            edges={e for f in b.faces if f.index+offset in split for e in f.edges}
            offset+=len(b.faces)
            if edges:
                bmesh.ops.split_edges(b,edges=list(edges))
                b.to_mesh(m)
            b.free()
g.bake(root,obs,uv,palette,finish)
tris=g.export(root,obs)
bounds=[]
for name,t in tris.items():
    t=t*1000
    p=t.mean(1)
    v=(np.abs(p)-96).clip(0)
    norm=np.linalg.norm(v,axis=1)
    dirs=v*np.sign(p)/norm[:,None]
    gap=norm-72+((t-p[:,None])*dirs[:,None]).sum(2).min(1)
    gap=np.maximum(gap,(np.abs(t).min(1)*(np.sign(t).min(1)==np.sign(t).max(1))).max(1)-168)
    print(name, "clearance mm", gap.min(),t[gap.argmin()],flush=True)
    bounds.append(gap.min())
    assert gap.min()>0

vertices=np.concatenate(list(tris.values())).reshape(-1,3)*1000
edge=tris["Head_Trim"].reshape(-1,3)*1000
brim=edge[(abs(edge[:,0])<97)&(edge[:,2]<-180),1].min()
rear=edge[(abs(edge[:,0])<1)&(edge[:,2]>180),1].min()
width=np.ptp(vertices[:,0])
rise=vertices[:,1].max()-168
drop=168-rear
brow=22+3
print("stud fit",width/280,rise/280,drop/280,brim/280,(brim-brow)/280,min(bounds)/280,flush=True)
assert abs(width-448)<.01 and abs(rise-70)<.01
assert vertices[:,1].min()>-168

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
    sc.view_settings.exposure=-1.43
    sc.render.engine='CYCLES'
    sc.cycles.samples=10
    sc.cycles.use_denoising=True
    sc.cycles.max_bounces=3
    sc.render.resolution_x=sc.render.resolution_y=size
    sc.render.resolution_percentage=100
    sc.world=bpy.data.worlds.new('Studio')
    sc.world.color=(.13,.16,.22)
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
    for view,vec in [('closeup',detail[2]),('34',(.64,-1,.20)),('front',(0,-1,0)),('back',(0,1,0)),('left',(1,0,0))]:
        if view=='34':mannequin()
        target,cam.data.ortho_scale=detail[:2] if view=='closeup' else (center,scale)
        cam.location=Vector(target)+Vector(vec)*2
        aim(cam,target)
        sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
        bpy.ops.render.render(write_still=True)

previews(root,obs,(0,-.038,.419),.558,((0,-.038,.43),.615,(.73,-1,.69)))
