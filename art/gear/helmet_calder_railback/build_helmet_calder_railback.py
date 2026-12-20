"""Calder Railback. Dimensions in mm relative to Head."""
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
palette = ['8A7858','837052','907D5B','897453','796748','685438','343439','241E18']

def profile(i):
    return np.interp(min(i,48-i), [0,3,5,6,7,8,9,10,11,13,14,15,16,17,18,21,24],
                     [35,34,32,28,15,13,34,47,51,51,49,39,-14,-6,32,67,70])

def ring(c,w,z,peak=0,edge=False):
    row=[]
    for i in range(48):
        x,y,_=point(i,c,w-c,0)
        row.append((x,y-peak*max(0,1-(min(i,48-i)/8)**2),
                    profile(i)+z if edge else z))
    return row

part('Shell')
# Rounded-square sections progressively shrink into the crown.
dome=[(91,204,86,7),(88,201,109,6),(83,195,131,5),
      (77,186,152,4),(70,174,172,3),(62,159,190,2),
      (53,141,205,1),(43,120,217,0),(32,96,226,0),
      (21,70,232,0),(11,43,236,0),(4,16,238,0)]
loft([ring(96,118,180),ring(96,154,158),ring(96,178,122),
      ring(96,179,4,0,True),ring(96,196,1,14,True),
      ring(96,200,10,13,True)]+[ring(*r) for r in dome],shell)
for f in h.bm.faces:
    if f.calc_center_median().z<.569 and f.normal.z<-.6:
        f.smooth=False

part('Trim')
loft([ring(96,w,z,p,True) for w,z,p in [(194,0,15),(199,0,15),(201,2,15),
      (201,8,14),(200,10,13),(198,10,13)]],rim,True)

part('Shroud')
def screw(p,a,r):
    disc(p,a,r,3,metal,12)
    disc(Vector(p)+Vector(a)*1.6,a,r*.5,1,dark,6)

# Faceted socket with two swept wings and recessed shadow liners.
def mount(x,z,d):
    return (x*1.29,-222+.32*(z-50)-d,52+(z-47)*1.24)

def frame(outer,inner,depth):
    rows=[]
    for (x,z),(u,v) in zip(outer,inner):
        rows.append([mount(x,z,-9),mount(x,z,depth-3),
                     mount(.74*x+.26*u,.74*z+.26*v,depth),
                     mount(.23*x+.77*u,.23*z+.77*v,depth),
                     mount(u,v,depth-2),mount(u,v,-9)])
    loft(rows,shell,True,smooth=False)
    loft([[mount(.86*u+.14*x,.86*v+.14*z,d)
           for (x,z),(u,v) in zip(outer,inner)] for d in (-2,4)],dark,smooth=False)

frame([(-15,47),(15,47),(24,57),(21,114),(16,120),(-16,120),(-21,114),(-24,57)],
      [(-10,61),(10,61),(14,66),(12,104),(9,109),(-9,109),(-12,104),(-14,66)],17)
loft([[mount(x,z,d) for x,d in [(-w,-9),(-w,10),(w,10),(w,-9)]]
      for z,w in [(114,19),(131,11),(137,7)]],shell,smooth=False,bev=1.5)
screw(mount(0,127,11),(0,-1,.26),8)
for s in (-1,1):
    frame([(s*x,z) for x,z in [(21,53),(48,65),(54,74),(51,84),(19,116)]],
          [(s*x,z) for x,z in [(23,69),(35,75),(42,83),(38,87),(22,102)]],12)
    screw(mount(s*44,77,14),(0,-1,.26),8)
    box(mount(s*19,86,17),(6,6,63),shell,1,-.253)
box(mount(0,55,17),(48,8,9),shell,1.5,-.253)
box(mount(0,115,17),(48,9,8),rail,1,-.253)
for s in (-1,1):
    loft([[mount(s*(x+a),z,d) for a,d in [(-3,-4),(3,-4),(3,12),(-3,12)]]
          for x,z in [(36,69),(28,85),(42,94)]],rail,smooth=False)
    box(mount(s*14,85,6),(4,7,49),clip,.6,-.253)

for z in (61,109):
    box(mount(0,z,12),(37,10,5),clip,.7,-.253)

part('Panels')
# Wrap rectangular loop fields over the rear quarters.
for s in (-1,1):
    rows=[]
    for j,(c,w,z,p) in enumerate(dome[:5]):
        inset=.17 if j in (0,4) else 0
        steps=[12.15+inset,13,14,15,16,17,17.55-inset]
        def field(i,d):
            x,y,_=point(i,c,w-c+d,0)
            return s*x,y,z+d*(204-w)/38
        rows.append([field(i,4) for i in steps]+[field(i,-3) for i in steps[::-1]])
    loft(rows,loop,smooth=False)

part('Rails')
track=[(-109,55),(-99,53),(-82,54),(-58,66),(-37,70),(48,70),
       (69,66),(86,56),(99,48)]
for s in (-1,1):
    def extrusion(section):
        loft([[(s*(201+d),y,z+t) for d,t in section] for y,z in track],rail,smooth=False)
    extrusion([(-6,-18),(7,-18),(10,-15),(10,15),(7,18),(-6,18)])
    for sign in (-1,1):
        extrusion([(d,t*sign) for d,t in [(8,8),(14,7),(18,9),(18,13),(15,16),(8,16)]])
    for y,z in [(-89,55),(-30,69),(65,66)]:
        disc((s*215,y,z),(s,0,0),14,11,clip,14)
        disc((s*220,y,z),(s,0,0),11,4,rail,12)
        screw((s*223,y,z),(s,0,0),7)
    for y in (-7,14,35):
        box((s*211,y,70),(3,16,11),dark,.7)
    # Raised saddle and rear return down the cut.
    loft([[(s*x,y,z) for x,z in [(196,82),(217,82),(216,97),(207,103),(196,103)]]
          for y in (0,48)],rail,smooth=False,bev=1.5)
    for y in (6,43):
        box((s*218,y,86),(6,12,16),rail,1)
    loft([[(s*x,y,z) for x,y in [(181,106),(197,110),(191,141),(174,137)]]
          for z in (-14,59)],rail,smooth=False,bev=3)
    screw((s*195,123,3),(s,.23,0),7)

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
            a=tilt*(1-.35*abs(i)/9)+(.32*(abs(i)/9)**4 if tilt<-.5 else 0)+t*width/156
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
    strap([(185,-96,63),(175,-96,20),(174,-107,-65),(174,-111,-115)],23)
    strap([(186,112,65),(174,114,-58),(174,96,-104)])
    strap([(174,-113,-115),(175,-96,-115),(175,96,-103)])
    box((s*177,-101,-13),(10,32,34),clip,2,-.12)
    box((s*183,-101,-13),(4,21,22),web,1,-.12)
    box((s*174,-104,-114),(9,27,24),web,1.8)
    box((s*72,177,-83),(22,7,61),web,2)
box((0,179,-82),(123,12,70),clip,5,seg=2)
box((0,185,-82),(105,6,52),web,2)
for z in (-96,-68):box((0,189,z),(77,3,5),clip,1)
box((92,-174,-115),(62,10,28),clip,2)
box((86,-180,-115),(33,5,23),rail,2)
for x in (65,109,121):box((x,-180,-115),(6,6,28),rim,1)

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
shell_width=np.ptp(tris['Head_Shell'][:,:,0])*1000
assert 406<=shell_width<=434 and sum(counts.values())<10000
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
    sc.view_settings.exposure=-1.72
    sc.render.engine='CYCLES'
    sc.cycles.samples=16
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
    for view,vec in [('closeup',detail[2]),('34',(.67,-1,.145)),('front',(0,-1,0)),('back',(0,1,0)),('left',(1,0,0))]:
        if view=='34':mannequin()
        target,cam.data.ortho_scale=detail[:2] if view=='closeup' else (center,scale)
        if view=='34':
            target,cam.data.ortho_scale=(0,0,.389),.54
        cam.location=Vector(target)+Vector(vec)*2
        aim(cam,target)
        sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
        bpy.ops.render.render(write_still=True)

previews(root,obs,(0,0,.403),.56,((0,0,.43),.56,(.73,-1,.69)))
