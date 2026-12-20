"""Wrenfold Caiman. Dimensions in mm relative to Head."""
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
palette = ['8A7E5E','817554','948965','9A8C68','877659','69583F','474139','211F1D']

def profile(i):
    return np.interp(min(i,48-i), [0,3,6,8,9,10,11,13,14,15,16,19,24],
                     [35,34,32,31,34,65,78,78,74,24,19,49,70])

def ring(c,w,z,peak=0,edge=False):
    row=[]
    for i in range(48):
        x,y,_=point(i,c,w-c,0)
        row.append((x,y-peak*max(0,1-(min(i,48-i)/8)**2),
                    profile(i)+z if edge else z))
    return row

part('Shell')
# Rounded-square sections progressively shrink into the crown.
dome=[(74,203,96,7),(70,200,119,6),(65,193,142,5),
      (58,182,163,4),(51,168,181,3),(44,150,197,2),
      (36,128,211,1),(28,103,222,0),(19,75,230,0),
      (11,46,235,0),(4,18,237,0)]
loft([ring(96,118,176),ring(96,151,157),ring(96,174,124),
      ring(96,176,3,0,True),ring(82,194,0,17,True),
      ring(81,196,9,16,True)]+[ring(*r) for r in dome],shell)
for f in h.bm.faces:
    if f.calc_center_median().z<.569 and f.normal.z<-.6:
        f.smooth=False

part('Trim')
loft([ring(82,w,z,p,True) for w,z,p in [(190,0,17),(195,0,17),(197,2,17),
      (197,6,16),(195,8,16),(193,8,16)]],rim,True)
# Raised moulding follows the brow before climbing the ear arch.
for s in (-1,1):
    path=[]
    for i in range(16):
        x,y,z=ring(80,198,16,14,True)[i]
        path.append((s*x,y,z))
    h.rope(path,3,rail)

part('Shroud')
def screw(p,a,r):
    disc(p,a,r,3,metal,12)
    disc(Vector(p)+Vector(a)*1.6,a,r*.5,1,dark,6)

# Faceted socket with two swept wings and recessed shadow liners.
def mount(x,z,d):
    return (x,-211+.075*(z-50)+.40*max(0,z-110)-d,z)

def frame(outer,inner,depth):
    rows=[]
    for (x,z),(u,v) in zip(outer,inner):
        rows.append([mount(x,z,-5),mount(x,z,depth-3),
                     mount(.74*x+.26*u,.74*z+.26*v,depth),
                     mount(.23*x+.77*u,.23*z+.77*v,depth),
                     mount(u,v,depth-2),mount(u,v,-5)])
    loft(rows,rail,True,smooth=False)
    loft([[mount(.86*u+.14*x,.86*v+.14*z,d)
           for (x,z),(u,v) in zip(outer,inner)] for d in (-2,3)],dark,smooth=False)

frame([(-15,47),(15,47),(24,57),(21,114),(16,120),(-16,120),(-21,114),(-24,57)],
      [(-10,61),(10,61),(14,66),(12,104),(9,109),(-9,109),(-12,104),(-14,66)],17)
loft([[mount(x,z,d) for x,d in [(-w,-5),(-w,10),(w,10),(w,-5)]]
      for z,w in [(114,19),(131,11),(137,7)]],rail,smooth=False,bev=1.5)
screw(mount(0,127,11),(0,-1,.16),6)
for s in (-1,1):
    frame([(s*x,z) for x,z in [(21,53),(48,65),(54,74),(51,84),(19,116)]],
          [(s*x,z) for x,z in [(23,69),(35,75),(42,83),(38,87),(22,102)]],12)
    screw(mount(s*45,74,13),(0,-1,.16),6)
    box(mount(s*18,86,17),(5,5,50),rail,1,-.159)
box(mount(0,55,17),(36,7,8),rail,1.5,-.159)
for s in (-1,1):
    # Solid web behind the mounting ears and a pair of blind socket channels.
    loft([[mount(s*x,z,d) for x,z in [(19,60),(50,75),(19,110)]]
          for d in (-8,6)],rail,smooth=False)
    box(mount(8*s,85,10),(8,6,38),clip,1)
    box(mount(8*s,85,13),(6,2,34),dark,0)
box(mount(0,115,17),(39,7,6),rail,1)
box(mount(0,115,21),(32,2,2),dark,0)

# Pitch the shroud back onto the crown, preserving socket depth.
for v in h.bm.verts:
    x,y,z=v.co*1000
    z-=392
    depth=-211+.075*(z-50)+.40*max(0,z-110)-y
    height=72+1.29*(z-47)
    y=-220+.29*(height-72)+.32*max(0,height-145)-depth
    v.co=Vector((1.41*x,y,height+392))*.001
# Backing pad closes the lower saddle against the shell.
loft([[(x,y,z) for x in (-34,34) for y in ([-207,-224] if x<0 else [-224,-207])]
      for z in (73,96)],rail,smooth=False)
part('Trim')
for s in (-1,1):
    cord=[(s*9,-222,61),(s*30,-219,62)]
    for i in range(2,10):
        x,y,_=ring(78,205,0,14)[i]
        cord.append((s*x,y,62+1.4*(i-2)))
    h.rope(cord,2.7,rim)
box((11,-219,66),(10,15,16),metal,1)
box((9,-223,61),(20,9,7),dark,1)
box((18,-224,60),(8,9,11),metal,1)

part('Panels')
def patch(start,path,span):
    rows=[]
    for j,(c,r,z,p) in enumerate(path):
        end=span-(.23 if j in (0,len(path)-1) else 0)
        steps=[-end]+[k for k in range(-6,7) if abs(k)<span-.3]+[end]
        def pt(t,d):
            i=(start+t)%48
            x,y,_=point(i,c,r-c+d,0)
            return (x,y-p*max(0,1-(min(i,48-i)/8)**2),z+d*(203-r)/100)
        rows.append([pt(t,2.4) for t in steps]+[pt(t,-6) for t in reversed(steps)])
    loft(rows,loop,smooth=False)

for side in (12,36):
    patch(side,dome[1:4],4.15)
    patch(side,dome[5:9],3.7)
    patch(6 if side==12 else 42,dome[6:9],1.7)
patch(0,dome[6:9],3.8)
patch(24,dome[:8],5.3)
# Tapered tabs between the cord and edge binding.
for s in (-1,1):
    rows=[]
    for i in [3.5,4,5,6,6.45]:
        row=[]
        for offset,t in [(0,0),(0,1),(-6,1),(-6,0)]:
            z=41+t*(14+(i-3.5)*2)
            a=(z-profile(i)-9)/(96-profile(i)-9)
            x,y,_=point(i,81-7*a,115+14*a+offset+2.6,0)
            row.append((s*x,y-(16-9*a)*(1-(i/8)**2),z))
        rows.append(row)
    loft(rows,loop,smooth=False)

part('Rails')
for s in (-1,1):
    track=[(181,-148,53),(193,-115,56),(201,-83,67),(203,-61,89),
           (203,-45,97),(203,46,97),(202,72,93),(200,89,80),
           (197,96,57),(195,96,20)]
    def extrusion(section,path=track,m=rail):
        rows=[]
        for i,(x,y,z) in enumerate(path):
            _,a,b=path[max(0,i-1)]
            _,c,d=path[min(len(path)-1,i+1)]
            l=((c-a)**2+(d-b)**2)**.5
            rows.append([(s*(x+u),y-t*(d-b)/l,z+t*(c-a)/l) for u,t in section])
        loft(rows,m,smooth=False)
    extrusion([(-12,-19),(1,-19),(4,-16),(4,16),(1,19),(-12,19)])
    extrusion([(3,-8),(5,-8),(5,8),(3,8)],track[2:],clip)
    for sign in (-1,1):
        extrusion([(d,t*sign) for d,t in [(3,9),(9,7),(9,11),(6,15),(3,15)]],track[2:])
        box((s*209,0,97+sign*16),(5,93,6),clip,0)
        for y in range(-45,46,10):
            box((s*209,y,97+sign*16),(6,6,8),rail,0)
    for x,y,z in [(198,-104,55),(203,-62,87),(200,86,75)]:
        disc((s*(x+5),y,z),(s,0,0),12,5,rim,14)
        screw((s*(x+7.7),y,z),(s,0,0),8)
    box((s*210,0,97),(5.6,17,22),rail,1)
    box((s*212,0,97),(1.6,10,9),rim,0)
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

def wrap(y0,z):
    return [point(i,96,79,z) for i in range(-9,10)] if y0<0 else [
        point(i,96,79,z) for i in range(15,34)]

# Roll the lower webbing inward with the chin radius.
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
chin(21,-.25)
chin(13,-.71)
band(wrap(1,-103),23,axis=(0,0,1))
band(wrap(1,-62),25,axis=(0,0,1))
for s in (-1,1):
    def strap(points,width=21):
        band([(s*x,y,z) for x,y,z in points],width)
    strap([(184,-100,57),(176,-98,31),(174,-102,-68),(175,-96,-139)])
    strap([(185,99,80),(175,98,-58),(175,96,-104)])
    strap([(175,-97,-133),(175,-87,-128),(175,96,-103)])
    strap([(175,-98,-130),(175,-92,-80),(179,-24,48),(185,-18,98)],17)
    for y,z,angle in [(-99,-45,-.15),(98,-69,0)]:
        box((s*178,y,z),(9,31,29),clip,2,angle)
        box((s*183,y,z),(3,18,19),web,1,angle)
    box((s*177,-99,-127),(11,34,32),clip,3)
    box((s*183,-99,-127),(4,22,17),rail,1)
    box((s*71,177,-83),(22,7,61),web,2)
box((0,179,-82),(123,12,70),clip,5,seg=2)
box((0,185,-82),(105,6,52),web,2)
for z in (-96,-68):box((0,189,z),(77,3,5),clip,1)
box((0,-166,-146),(60,11,32),clip,3)
box((-10,-172,-146),(31,5,21),rail,2)
for z in (-151,-139):box((17,-171,z),(19,5,6),rim,1)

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
    b.to_mesh(m)
    b.free()
    o=bpy.data.objects.new(name,m)
    bpy.context.collection.objects.link(o)
    for c in palette:m.materials.append(bpy.data.materials.new(c))
    obs.append(o)

counts={o.name:len(o.data.polygons) for o in obs}
print(root.name,counts,sum(counts.values()),flush=True)
# Separate any folded projections at triangle boundaries before repacking.
for attempt in range(5):
    try:
        uv=g.unwrap(obs)
        break
    except AssertionError as err:
        frame=err.__traceback__.tb_next.tb_frame.f_locals
        if 'bad' not in frame or attempt==4:raise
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
assert .2 <= rise/280 <= .25
assert round(width/280,3)==1.52 and sum(counts.values())<10000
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
    sc.view_settings.exposure=-1.55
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
    for view,vec in [('closeup',detail[2]),('34',(.63,-1,.205)),('front',(0,-1,0)),('back',(0,1,0)),('left',(1,0,0))]:
        if view=='34':mannequin()
        target,cam.data.ortho_scale=detail[:2] if view=='closeup' else (center,scale)
        if view=='34':target,cam.data.ortho_scale=(0,0,.456),.504
        cam.location=Vector(target)+Vector(vec)*2
        aim(cam,target)
        sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
        bpy.ops.render.render(write_still=True)

previews(root,obs,(0,0,.432),.527,((0,0,.43),.56,(.73,-1,.69)))
