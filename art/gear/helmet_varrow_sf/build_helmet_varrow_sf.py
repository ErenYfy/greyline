"""Varrow SF Helmet. Dimensions in mm relative to Head."""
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
palette = ['8E8A6C','807B60','A09A74','94896D','816C56','665442','494541','28272A','6E5A48','55493D','A3987B']
brown,liner,lip=8,9,10

def profile(i):
    return np.interp(min(i,48-i), [0,3,6,8,9,10,11,13,14,15,16,17,18,21,24],
                     [35,34,32,31,34,56,62,62,60,46,-39,-42,-23,54,70])

def ring(c,w,z,peak=0,edge=False):
    row=[]
    for i in range(48):
        x,y,_=point(i,c,w-c,0)
        row.append((x,y-peak*max(0,1-(min(i,48-i)/8)**2),
                    profile(i)+z if edge else z))
    return row

part('Shell')
dome=[(80,204,91,6),(78,203,104,5),(75,199,127,4),
      (71,192,149,3),(65,182,169,2),(58,169,187,1),
      (49,153,202,0),(39,134,215,0),(29,112,225,0),
      (20,87,232,0),(11,60,236,0),(4,30,237.8,0)]
loft([ring(96,118,176),ring(96,151,157),ring(96,174,124),
      ring(96,176,4,0,True),ring(82,198,1,11,True),
      ring(81,201,11,10,True)]+[ring(*r) for r in dome],shell)
for f in h.bm.faces:
    if f.calc_center_median().z<.569 and f.normal.z<-.6:
        f.smooth=False
part('Trim')
loft([ring(82,w,z,p,True) for w,z,p in [(194,0,11),(200,0,11),(202,2,11),
      (202,7,10),(200,9,10),(197,9,10)]],rim,True)

part('Shroud')
def mount(x,z,d):
    return (1.13*x,-212+.22*(z-60)-d,z)

def plate(shape,back,front,m,b=0):
    loft([[mount(x,z,d) for x,z in shape] for d in (back,front)],m,smooth=False,bev=b)

wing=[(0,54),(62,76),(66,85),(33,127),(23,143),(0,146)]
plate(wing+[(-x,z) for x,z in wing[-2:0:-1]],-16,9,rim,2)
plate([(-32,57),(32,57),(33,75),(25,142),(-25,142),(-33,75)],-5,16,brown,2)
plate([(-19,66),(19,66),(20,105),(15,128),(-15,128),(-20,105)],15,17,liner)
for s in (-1,1):
    plate([(s*x,z) for x,z in [(17,61),(32,60),(30,83),(24,133),(19,124),(15,78)]],15,24,brown,1)
    plate([(s*x,z) for x,z in [(29,83),(55,86),(29,117)]],8,11,liner)
    disc(mount(52*s,85,11),(0,-1,.29),9,5,rail)
    disc(mount(23*s,70,25),(0,-1,.29),4,2,metal,8)
    box(mount(35*s,106,14),(8,11,44),dark,2,-.217)
    for z in (89,119):
        box(mount(35*s,z,19),(9,6,7),metal,1,-.217)
box(mount(0,62,21),(70,9,9),brown,1,-.217)
box(mount(0,131,18),(38,7,9),dark,1,-.217)
box(mount(0,138,20),(53,9,9),brown,1,-.217)

part('Panels')
# Each strip uses fractional stations around the shell and across crown rings.
sections=[(81,202,52,9)]+dome
def patch(side,path,n):
    rows=[]
    for j,a,b in path:
        c,w,z,p=[np.interp(j,range(len(sections)),v) for v in zip(*sections)]
        tilt=min(1,j/11)*1.57
        def pt(i,d):
            x,y,_=point(i,c,w-c+d*cos(tilt),0)
            return side*x,y-p*max(0,1-(i/8)**2),z+d*sin(tilt)
        steps=np.linspace(a,b,n+1)
        rows.append([pt(t,3.1) for t in steps]+[pt(t,-3) for t in reversed(steps)])
    loft(rows,loop,smooth=False)

for s in (-1,1):
    patch(s,[(0,4.6,6.1),(.2,4.4,6.3),(1,5,6.6),(1.6,5,6.8),
             (2.3,4.5,6.9),(2.6,4.5,6.8),(3.8,5.5,5.9)],4)
    patch(s,[(3,9,12.6),(3.2,8.8,12.9),(4,8.3,13.3),(5,8,12.8),(5.4,8.6,12.2)],5)
    patch(s,[(2.8,14,16),(3.2,13.7,16.3),(4,14,17),(5.3,14,16.7),(5.7,14.4,16)],4)
    patch(s,[(1.3,18,22.9),(1.6,17.8,23.2),(3,17.9,23.2),(4,18.3,23.2),
             (5,18.1,22.5),(6,18,22),(6.4,18.6,21.6)],6)
    patch(s,[(5.6,.9,2.2),(6,.65,2.6),(7,.7,3.2),(8,1,4),(9,1.3,4.8),
             (10,2,6),(10.4,2.8,5.7)],4)
    patch(s,[(7,8,14.3),(7.5,7.6,15),(8.5,7.3,15.7),(9.2,8,16),(9.5,8.5,15)],6)
    patch(s,[(7.6,18,22.4),(8,17.7,22.8),(9,17.7,22.4),(10,18.3,21.6)],4)

part('Rails')
for s in (-1,1):
    def slab(path,x0,x1,m):
        loft([[(s*x,y,z) for y,z in path] for x in (x0,x1)],m,smooth=False)
    slab([(-104,46),(-99,73),(-70,92),(-62,119),(-54,126),(71,126),
          (93,114),(108,73),(95,57),(74,65),(56,65),(-50,65),(-78,45)],189,208,rail)
    slab([(-68,84),(-64,105),(80,105),(88,82),(59,86)],207,209,liner)
    for z in (79,112):
        box((s*212,7,z),(10,144,6),lip,1.3)
    for y in range(-55,79,16):
        for z in (70,120):
            box((s*208,y,z),(2,6,8),dark,0)
        box((s*211,y,95),(7,12,22),rail,0)
    for y in (-40,8,56):
        box((s*215,y,95),(2,5,14),dark,0)
    for y,z in [(-83,64),(88,76)]:
        disc((s*209,y,z),(s,0,0),17,8,rail,12)
        disc((s*215,y,z),(s,0,0),12,8,dark,12)
        disc((s*220,y,z),(s,0,0),9,4,metal,8)
        box((s*222,y,z),(1,15,2),dark,0)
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
    for y,z,angle in [(-99,-18,-.15),(98,-69,0)]:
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
    rgb+=(grain*np.where(cloth,5,1.8)-stitch*38-11*np.exp(-d/1.3))[:,None]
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
assert sum(counts.values())<10000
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
    sc.cycles.samples=20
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
    for view,vec in [('closeup',detail[2]),('34',(.64,-1,.098)),('front',(0,-1,0)),('back',(0,1,0)),('left',(1,0,0))]:
        if view=='34':mannequin()
        target,cam.data.ortho_scale=detail[:2] if view=='closeup' else (center,scale)
        if view=='34':target,cam.data.ortho_scale=(0,0,.444),.535
        cam.location=Vector(target)+Vector(vec)*2
        aim(cam,target)
        sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
        bpy.ops.render.render(write_still=True)

previews(root,obs,(0,0,.417),.575,((0,0,.43),.61,(.73,-1,.69)))

