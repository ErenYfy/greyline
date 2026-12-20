"""Varrow MT Helmet. Dimensions in mm relative to Head."""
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
palette = ['868688','635E58','A8946C','A8946C','968567','796747','29282A','161619']

def profile(i):
    return np.interp(min(i,48-i),[0,3,6,8,9,10,11,13,14,15,16,19,24],
                     [35,34,32,31,37,59,63,63,59,-24,-39,-43,-43])

def ring(c,w,z,peak=0,edge=False):
    row=[]
    for i in range(48):
        x,y,_=point(i,c,w-c,0)
        row.append((x,y-peak*max(0,1-(min(i,48-i)/8)**2),
                    profile(i)+z if edge else z))
    return row

part('Shell')
dome=[(76,207,83,7),(73,204,107,6),(70,198,130,5),
      (66,189,151,4),(60,177,171,3),(53,161,189,2),
      (45,142,204,1),(35,120,216,0),(24,94,225,0),
      (12,64,231,0),(4,32,234,0),(1,12,234.6,0)]
loft([ring(96,118,176),ring(96,151,157),ring(96,174,124),
      ring(96,176,4,0,True),ring(82,199,1,13,True),
      ring(81,203,10,12,True)]+[ring(*r) for r in dome],shell)
for f in h.bm.faces:
    if f.calc_center_median().z<.569 and f.normal.z<-.6:
        f.smooth=False

part('Trim')
loft([ring(82,w,z,p,True) for w,z,p in [(193,0,13),(202,0,13),(205,2,13),
      (205,8,12),(203,10,12),(200,10,12)]],rim,True)

part('Shroud')
def mount(x,z,d):
    return (x,-217+.21*(z-50)+.001*x*x+.0037*max(0,z-98)**2-d,50+1.12*(z-50))

def frame(outer,inner,depth):
    rows=[]
    for (x,z),(u,v) in zip(outer,inner):
        rows.append([mount(x,z,-6),mount(x,z,depth-2),
                     mount(.78*x+.22*u,.78*z+.22*v,depth),
                     mount(.22*x+.78*u,.22*z+.78*v,depth),
                     mount(u,v,depth-2),mount(u,v,-6)])
    loft(rows,metal,True,smooth=False)

frame([(-26,49),(26,49),(35,58),(33,130),(28,135),(-28,135),(-33,130),(-35,58)],
      [(-19,58),(19,58),(24,64),(23,122),(20,125),(-20,125),(-23,122),(-24,64)],16)
loft([[mount(x,z,d) for x,d in [(-w,-6),(-w,10),(w,10),(w,-6)]]
      for z,w in [(131,23),(160,14),(166,8)]],metal,smooth=False,bev=1.5)
for s in (-1,1):
    frame([(s*x,z) for x,z in [(28,50),(72,76),(78,86),(74,99),(44,129),(31,129)]],
          [(s*x,z) for x,z in [(34,63),(56,80),(55,91),(57,101),(42,119),(34,119)]],11)
    box(mount(s*29,88,16),(5,5,57),dark,1,-.195)
for x,z in [(0,150),(-66,90),(66,90)]:
    disc(mount(x,z,12),(0,-1,.225),9,4,dark,12)
    disc(mount(x,z,15),(0,-1,.225),7,4,rail,8)
box(mount(0,53,16),(47,7,8),metal,1.5,-.221)

part('Trim')
for s in (-1,1):
    cord=[(s*23,-229,51),(s*33,-222,50)]
    for i in range(2,9):
        x,y,_=point(i,81,127,0)
        cord.append((s*x,y-12*max(0,1-(i/8)**2),profile(i)+15))
    cord.append((s*210,-105,55))
    h.rope(cord,3.7,rail,n=8)
    h.rope(cord[:2]+[(s*48,-219,49)],5.4,metal,n=8)

part('Panels')
# Wrap the rear half with a broad loop field. Keep the leading corners clipped.
rows=[]
for j,(c,w,z,p) in enumerate(dome[3:10]):
    inset=[.65,.15,0,0,0,.1,.45][j]
    steps=[9+inset]+list(range(10,39))+[39-inset]
    def pt(i,d):
        a=j*1.35/6+.48
        return point(i,c,w-c+d*cos(a),z+d*sin(a))
    rows.append([pt(i,3.6) for i in steps]+[pt(i,-1) for i in reversed(steps)])
loft(rows,loop,smooth=False)

# Matching crown insert above the wrapped field.
loft([[point(i,c,w-c,z) for i in range(48)] for c,w,z in
      [(12,60,228),(12,61,233),(6,34,237),(1,10,237.8)]],loop)
part('Rails')
# Moulded ARC channel with relieved lips and a return down the rear skirt.
for s in (-1,1):
    outline=[(-139,52),(-118,95),(-84,126),(-69,132),(66,132),(86,125),
             (110,91),(110,-17),(102,-27),(81,-27),(75,-19),(75,54),
             (64,70),(-69,70),(-92,43),(-126,41)]
    def side(y,z,d):
        return (s*(204+d-.002*max(0,abs(y)-72)**2-.11*max(0,z-86)),y,z)
    loft([[side(y,z,d) for y,z in outline] for d in (-10,9)],rail,smooth=False,bev=2)
    for sign in (-1,1):
        section=[(6,11),(15,10),(19,13),(19,20),(16,23),(6,23)]
        loft([[side(y,101+t*sign,d) for d,t in section] for y in (-79,74)],rail,smooth=False)
        for y in range(-72,73,12):
            box(side(y,101+sign*17,19),(1.6,6,9),clip,0,.18)
    for y in range(-64,72,32):
        box(side(y,101,9),(1.6,4,16),dark,0,.12)
    for y,z in [(-111,62),(92,5)]:
        disc(side(y,z,9),(s,0,0),15,7,clip,12)
        disc(side(y,z,14),(s,0,0),12,6,metal,10)
        box(side(y,z,17),(2,17,3),dark,0,.1)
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
    strap([(184,-83,57),(176,-79,31),(174,-91,-68),(175,-96,-139)])
    strap([(189,99,30),(175,98,-58),(175,96,-104)])
    strap([(175,-97,-133),(175,-87,-128),(175,96,-103)])
    for y,z,angle in [(-89,-27,-.15),(98,-69,0)]:
        box((s*178,y,z),(9,31,29),clip,2,angle)
        box((s*183,y,z),(3,18,19),web,1,angle)
    box((s*177,-99,-127),(11,34,32),clip,3)
    box((s*183,-99,-127),(4,22,17),rail,1)
    box((s*71,177,-83),(22,7,61),web,2)
box((0,179,-82),(123,12,70),clip,5,seg=2)
box((0,185,-82),(105,6,52),web,2)
for z in (-96,-68):box((0,189,z),(77,3,5),clip,1)
def finish(x,y,z,d,idx,pal):
    i=idx.astype(int)
    cloth=(i==loop)|(i==web)
    rng=np.random.default_rng(42)
    grain=rng.normal(size=len(i))
    stitch=(i==loop)&(abs(d-4)<1.25)&((x+y+z)%8<5)
    rgb=np.array([list(bytes.fromhex(c)) for c in pal])[i].astype(float)
    rgb+=(grain*np.where(cloth,7,1.8)-stitch*48-11*np.exp(-d/1.3))[:,None]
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
assert 56 <= rise <= 70 and sum(counts.values()) < 10000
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
    sc.view_settings.exposure=-1.22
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
    for view,vec in [('closeup',detail[2]),('34',(.64,-1,.116)),('front',(0,-1,0)),('back',(0,1,0)),('left',(1,0,0))]:
        if view=='34':mannequin()
        target,cam.data.ortho_scale=detail[:2] if view=='closeup' else (center,scale)
        cam.location=Vector(target)+Vector(vec)*2
        aim(cam,target)
        sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
        bpy.ops.render.render(write_still=True)

previews(root,obs,(0,0,.403),.526,((0,0,.43),.56,(.73,-1,.69)))


