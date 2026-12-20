"""Eldmark Ridgeback. Head-local dimensions in millimetres."""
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
palette = ['8F8A6E','847D62','94896B','A89A74','89745D','746146','49443C','28251F','7A6A50','B09B78']
plate, cord = 8,9

def profile(i):
    return np.interp(min(i,48-i),[0,3,6,7,8,9,10,14,15,16,17,18,21,24],
        [36,34,32,34,48,58,60,60,53,24,-42,-53,-58,-59])
def ring(c,w,z,peak=0,edge=False):
    row=[]
    for i in range(48):
        x,y,_=point(i,c,w-c,0)
        row.append((x,y-peak*max(0,1-(min(i,48-i)/8)**2),
                    profile(i)+z if edge else z))
    return row

part('Shell')
# Rounded-square sections progressively shrink into the crown.
dome=[(93,193,101,6),(90,190,122,5),(85,184,143,4),
      (78,174,163,3),(70,160,181,2),(60,143,197,1),
      (49,122,211,0),(37,98,222,0),(25,72,230,0),
      (15,45,235,0),(6,19,237.6,0)]
loft([ring(96,118,176),ring(96,151,157),ring(96,174,124),
      ring(96,176,4,0,True),ring(96,187,1,18,True),
      ring(96,190,11,16,True)]+[ring(*r) for r in dome],shell)
for f in h.bm.faces:
    if f.calc_center_median().z<.569 and f.normal.z<-.6:
        f.smooth=False

part('Trim')
loft([ring(96,w,z,p,True) for w,z,p in [(185,0,19),(191,0,19),(193,2,19),
      (193,9,17),(191,11,17),(188,11,17)]],rim,True)

def screw(p,a,r):
    disc(p,a,r,3,metal,12)
    disc(Vector(p)+Vector(a)*1.6,a,r*.5,1,dark,6)

part('Shroud')
# Faceted socket with two swept wings and recessed shadow liners.
def mount(x,z,d):
    return (x,-208+.18*(z-50)-d,z)

def frame(outer,inner,depth):
    rows=[]
    for (x,z),(u,v) in zip(outer,inner):
        rows.append([mount(x,z,-5),mount(x,z,depth-3),
                     mount(.74*x+.26*u,.74*z+.26*v,depth),
                     mount(.23*x+.77*u,.23*z+.77*v,depth),
                     mount(u,v,depth-2),mount(u,v,-5)])
    loft(rows,plate,True,smooth=False)
    loft([[mount(.86*u+.14*x,.86*v+.14*z,d)
           for (x,z),(u,v) in zip(outer,inner)] for d in (-2,4)],dark,smooth=False)

frame([(-15,47),(15,47),(24,57),(21,114),(16,120),(-16,120),(-21,114),(-24,57)],
      [(-10,61),(10,61),(14,66),(12,104),(9,109),(-9,109),(-12,104),(-14,66)],17)
loft([[mount(x,z,d) for x,d in [(-w,-5),(-w,10),(w,10),(w,-5)]]
      for z,w in [(114,19),(131,11),(137,7)]],plate,smooth=False,bev=1.5)
screw(mount(0,127,11),(0,-1,.16),6)
for s in (-1,1):
    frame([(s*x,z) for x,z in [(21,53),(48,65),(54,74),(51,84),(19,116)]],
          [(s*x,z) for x,z in [(23,69),(35,75),(42,83),(38,87),(22,102)]],12)
    screw(mount(s*45,74,13),(0,-1,.16),6)
    box(mount(s*18,86,17),(5,5,50),plate,1,-.159)
box(mount(0,55,17),(36,7,8),plate,1.5,-.159)


box(mount(0,108,17),(39,10,10),plate,1.5,-.17)
for s in (-1,1):
    for z in (61,104):
        screw(mount(s*17,z,19),(0,-1,.18),4)
    box(mount(s*31,89,13),(8,9,32),metal,1.6,s*.24)
    box(mount(s*31,89,18),(4,5,21),dark,1)
    h.rope([mount(s*x,z,d) for x,z,d in [(34,74,16),(40,80,15),(39,94,15),(33,103,14)]],2.3,cord,axis=(0,1,0))
# Rake the shroud back along the forehead and leave the brim exposed.
for v in h.bm.verts:
    x,y,z=v.co*1000
    z-=392
    v.co=Vector((1.32*x,y+.20*(z-60)-4,392+68+1.23*(z-47)))*.001

# Solid contoured bedding behind the lower socket.
loft([[(x,y,z) for x,y in [(-w,front),(w,front),(w,back),(-w,back)]]
      for z,w,front,back in [(69,19,-222,-195),(83,27,-216,-191),
                              (117,23,-204,-187),(151,18,-193,-177)]],plate,smooth=False)
part('Panels')
# Conform each panel to the dome, wrapping past the straight lands.
def patch(start,path,span):
    rows=[]
    for j,(c,r,z,p) in enumerate(path):
        end=span-(.32 if j in (0,len(path)-1) else 0)
        steps=[-end,-4,-3,0,3,4,end]
        if span>5.4:steps=[-end,-5]+steps[1:-1]+[5,end]
        def pt(t,d):
            i=(start+t)%48
            x,y,_=point(i,c,r-c+d,0)
            return (x,y-p*max(0,1-(min(i,48-i)/8)**2),z+d*(193-r)/105)
        rows.append([pt(t,3.4) for t in steps]+[pt(t,-2) for t in reversed(steps)])
    loft(rows,loop,smooth=False)


# Low rear loop field and two narrow angled side tabs.
patch(24,[(95,192,79,0)]+dome[:6],5.5)
for s in (-1,1):
    rows=[]
    for j,(c,w,z,p) in enumerate([(94,192,99,0)]+dome[1:5]):
        y=-51+j*3
        a,b=(-22,22) if 0<j<4 else (-17,17)
        if j==4:b=-3
        rows.append([(s*(w+d),y+t,z+.28*d) for d,t in [(-4,a),(4,a),(4,b),(-4,b)]])
    loft(rows,loop,smooth=False)
part('Rails')
for s in (-1,1):
    def slab(path,inner,outer,m=rail):
        loft([[(s*x,y,z) for y,z in path] for x in (inner,outer)],m,smooth=False)
    # Swept front foot, aft return and the two slotted track flanges.
    slab([(-117,49),(-109,39),(-80,40),(-62,49),(-46,65),(77,65),(98,51),(109,54),
          (107,105),(92,113),(-77,113),(-96,103),(-114,77)],183,196)
    slab([(-69,73),(94,73),(94,103),(-69,103)],195,197,clip)
    for z in (65,103):
        for dz in (0,12):
            box((s*201,12,z+dz),(12,170,5),rail,1)
        for y in range(-69,94,14):
            box((s*201,y,z+6),(11,6,8),rail,0)
    for y in range(-58,92,25):
        box((s*198,y,90),(4,19,15),rail,.9)
    for y,z in [(-91,62),(93,83)]:
        disc((s*197,y,z),(s,0,0),17,8,rail,14)
        disc((s*201,y,z),(s,0,0),13,6,dark,12)
        disc((s*205,y,z),(s,0,0),11,10,metal,8)
        box((s*210-.5*s,y,z),(1,13,3),dark,0)
    screw((s*197,-88,96),(s,0,0),6)
    h.rope([(s*x,y,z) for x,y,z in [(194,-91,100),(190,-103,112),(185,-115,136),
        (178,-127,148),(168,-144,149),(160,-155,145)]],4.6,cord,axis=(1,0,0))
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
    return [point(i,96,79,z) for i in np.linspace(-7.95,7.95,19)] if y0<0 else [
        point(i,96,79,z) for i in range(15,34)]

# Roll the lower webbing inward with the chin radius.
def chin(width,tilt):
    rows=[]
    for i in np.linspace(-7.95,7.95,19):
        row=[]
        for t,d in [(-1,-2),(-1,2),(1,2),(1,-2)]:
            a=tilt*(1-.35*abs(i)/9)+t*width/156
            r=(79+d)*cos(a)
            x,y,z=point(i,96,r,-96+(79+d)*sin(a))
            blend=(abs(i)/7.95)**6
            row.append((x+np.sign(i)*blend*(173+d-abs(x)),y,z+blend*(-119+t*width/2-z)))
        rows.append(row)
    loft(rows,web,smooth=False)
chin(21,-.25)
chin(13,-.71)
band(wrap(1,-103),23,axis=(0,0,1))
band(wrap(1,-62),25,axis=(0,0,1))
for s in (-1,1):
    def strap(points,width=21):
        band([(s*x,y,z) for x,y,z in points],width)
    strap([(184,-103,60),(175,-105,19),(174,-111,-51),(174,-119,-93),(172,-125,-129)])
    strap([(182,100,61),(175,98,-52),(175,96,-104)])
    strap([(172,-125,-126),(175,-90,-125),(175,96,-103)])
    for y,z,angle in [(-109,-14,-.095),(98,-69,0)]:
        box((s*178,y,z),(9,31,29),clip,2,angle)
        box((s*183,y,z),(3,21,14),web,1,angle)
    box((s*177,-124,-119),(12,35,32),clip,2,-.55)
    box((s*184,-124,-119),(5,23,19),web,1,-.55)
    for dz in (-8,8):
        box((s*187,-124+dz*.52,-119+dz*.85),(4,25,4),clip,.7,-.55)
    box((s*71,177,-83),(22,7,61),web,2)
box((0,179,-82),(123,12,70),clip,5,seg=2)
box((0,185,-82),(105,6,52),web,2)
for z in (-96,-68):box((0,189,z),(77,3,5),clip,1)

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
assert 56<rise<70 and 7<brim-brow<11
assert sum(counts.values())<10000 and abs(width-420)<.01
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
    sc.view_settings.exposure=-1.48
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
    for view,vec in [('closeup',detail[2]),('34',(.48,-1,.103)),('front',(0,-1,0)),('back',(0,1,0)),('left',(1,0,0))]:
        if view=='34':mannequin()
        target,cam.data.ortho_scale=detail[:2] if view=='closeup' else (center,scale)
        cam.location=Vector(target)+Vector(vec)*2
        aim(cam,target)
        sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
        bpy.ops.render.render(write_still=True)

previews(root,obs,(0,0,.445),.59,((0,0,.43),.595,(.73,-1,.69)))


