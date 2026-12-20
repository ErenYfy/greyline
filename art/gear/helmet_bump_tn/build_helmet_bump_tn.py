"""Strake Bump Helmet (Tan). Dimensions in mm relative to Head."""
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
palette = ['998866','938263','AB9A75','928060','786848','746347','534C40','312D26']

def profile(i):
    return np.interp(min(i,48-i), [0,3,6,8,9,10,14,15,16,19,24],
                     [41,43,50,56,62,88,88,80,61,65,70])

def ring(c,w,z,peak=0):
    row=[]
    for i in range(48):
        x,y,_=point(i,c,w-c,0)
        row.append((x,y-peak*max(0,1-(min(i,48-i)/8)**2),
                    profile(i)+z if z<30 else z))
    return row

part('Shell')
# Hollow return above the squared corners of the R15 head.
loft([ring(126,175,177),ring(126,180,4),ring(109,191,1,16),
      ring(109,193,10,15),ring(110,193,121,5),ring(98,192,156),
      ring(98,189,176),ring(78,181,190),ring(63,163,205),
      ring(55,137,219),ring(49,102,230),ring(25,60,236),
      ring(10,26,238)],shell)
for f in h.bm.faces:

    if f.calc_center_median().z>.628 or f.normal.z<-.6:f.smooth=False

part('Trim')
loft([ring(109,w,z,p) for w,z,p in [(188,0,17),(194,0,17),(195,2,17),
      (195,9,16),(193,11,16),(190,11,16)]],rim,True)

def screw(p,a,r):
    disc(p,a,r,3,metal,12)
    disc(Vector(p)+Vector(a)*1.6,a,r*.46,1,dark,6)

# Three exposed shroud fasteners.
for x,z,y in [(0,162,-191.8),(-53,97,-200),(53,97,-200)]:
    screw((x,y,z),(0,-1,.12),7)

# Tapered brow reinforcement follows the corner from the temple to the rail.
for s in (-1,1):
    rows=[]
    for i in range(3,10):
        row=[]
        for d,dz in [(-3,7),(2,7),(2,11+4*(i-3)),(-3,11+4*(i-3))]:
            x,y,_=point(i,109,84+d,0)
            z=profile(i)+dz
            y-=(15-10*(dz-10)/(121-profile(i)-10))*max(0,1-(i/8)**2)
            row.append((s*x,y,z))
        rows.append(row)
    loft(rows,rail)
    screw((s*184,-152,70),(s*.866,-.5,0),6)

part('Panels')
def patch(path,half,side=0):
    rows=[]
    for j,(r,z,nr,nz) in enumerate(path):
        w=half-(5 if j in (0,len(path)-1) else 0)
        def pt(t,d):
            a,b=r+d*nr,z+d*nz
            return (side*a,t,b) if side else (t,a,b)
        rows.append([pt(t,d) for t,d in [(-w,-2),(-w,2.2),(w,2.2),(w,-2)]])
    loft(rows,loop,smooth=False)

for s in (-1,1):
    patch([(193,137,1,0),(193,142,1,0),(192,156,1,0),(189,176,.96,.25),
           (181,190,.75,.66),(163,205,.57,.82),(137,219,.4,.92),
           (102,230,.22,.98),(88,232,.2,.98),(83,233,.2,.98)],62,s)
patch([(193,96,1,0),(193,101,1,0),(193,121,1,0),(192,156,1,0),
       (191,161,1,0)],92)
patch([(137,219,.4,.92),(132,221,.4,.92),(102,230,.2,.98),
       (60,236,.1,1),(55,236,.1,1)],43)

part('Rails')
track=[(-103,76),(-100,78),(-85,89),(-68,104),(-55,108),(61,108),
       (74,105),(94,90),(103,86)]
for s in (-1,1):
    def extrusion(section):
        loft([[(s*(192+d),y,z+t) for d,t in section] for y,z in track],rail,smooth=False)
    extrusion([(-3,-15),(6,-15),(9,-12),(9,12),(6,15),(-3,15)])
    for sign in (-1,1):
        extrusion([(d,t*sign) for d,t in [(7,6),(13,5),(16,7),(16,11),(13,13),(7,13)]])
    for y,z in [(-94,83),(90,94)]:
        disc((s*203,y,z),(s,0,0),14,11,clip,16)
        screw((s*209,y,z),(s,0,0),9)
    for y in range(-48,65,22):
        box((s*201,y,108),(2,10,6),clip,.7)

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
    return [point(i,126,49,z) for i in range(-9,10)] if y0<0 else [
        point(i,126,49,z) for i in range(15,34)]

band([(x,y,-114-17*(abs(x)/175)**3) for x,y,z in wrap(-1,-114)],22,axis=(0,0,1))
band([(x,y,-145+14*(abs(x)/175)**3) for x,y,z in wrap(-1,-145)],12,axis=(0,0,1))
band(wrap(1,-103),23,axis=(0,0,1))
band(wrap(1,-62),25,axis=(0,0,1))
for s in (-1,1):
    def strap(points,width=21):
        band([(s*x,y,z) for x,y,z in points],width)
    strap([(184,-106,69),(176,-109,31),(174,-125,-68),(175,-126,-139)])
    strap([(185,113,80),(175,114,-58),(175,120,-104)])
    strap([(175,-127,-133),(175,-87,-128),(175,126,-103)])
    strap([(175,-120,-130),(175,-92,-80),(180,-49,48),(185,-42,95)],17)
    for y,z,angle in [(-119,-45,-.15),(114,-69,0)]:
        box((s*178,y,z),(9,31,29),clip,2,angle)
        box((s*183,y,z),(3,18,19),web,1,angle)
    box((s*177,-119,-127),(11,34,32),clip,3)
    box((s*183,-119,-127),(4,22,17),rail,1)
    box((s*71,177,-83),(22,7,61),web,2)
box((0,179,-82),(123,12,70),clip,5,seg=2)
box((0,185,-82),(105,6,52),web,2)
for z in (-96,-68):box((0,189,z),(77,3,5),clip,1)
box((0,-179,-145),(60,11,32),clip,3)
box((-10,-185,-145),(31,5,21),rail,2)
for z in (-151,-139):box((17,-184,z),(19,5,6),rim,1)

def finish(x,y,z,d,idx,pal):
    i=idx.astype(int)
    cloth=(i==loop)|(i==web)
    rng=np.random.default_rng(42)
    grain=rng.normal(size=len(i))
    stitch=(i==loop)&(abs(d-3)<.85)&((x+y+z)%6<4)
    rgb=np.array([list(bytes.fromhex(c)) for c in pal])[i].astype(float)
    rgb+=(grain*np.where(cloth,7,1.8)-stitch*29-11*np.exp(-d/1.3))[:,None]
    n=rng.normal(size=(len(i),2))*np.where(cloth,12,2)[:,None]
    return np.c_[rgb,128+n,np.full(len(i),254),np.where(cloth,222,np.where(i==metal,112,178))+grain*3,(i==metal)*190]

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

# Round-ended through vents.
o=obs[0]
for s in (-1,1):
    outline=[(s*46+11*cos(a),y+11*sin(a)) for y,start in [(20,0),(-117,pi)]
             for a in np.linspace(start,start+pi,9)]
    m=bpy.data.meshes.new('Slot')
    m.from_pydata([(.001*x,.001*y,z) for z in (.54,.66) for x,y in outline],[],
                  [list(reversed(range(18))),list(range(18,36))]+
                  [[j,(j+1)%18,(j+1)%18+18,j+18] for j in range(18)])
    cutter=bpy.data.objects.new('Slot',m)
    bpy.context.collection.objects.link(cutter)
    mod=o.modifiers.new('Vent','BOOLEAN')
    mod.operation='DIFFERENCE'
    mod.object=cutter
    bpy.context.view_layer.objects.active=o
    bpy.ops.object.modifier_apply(modifier=mod.name)
    bpy.data.objects.remove(cutter,do_unlink=True)
b=bmesh.new()
b.from_mesh(o.data)
bmesh.ops.triangulate(b,faces=list(b.faces))
b.to_mesh(o.data)
b.free()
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
for name,t in tris.items():
    t=t*1000
    p=t.mean(1)
    v=(np.abs(p[:,[0,2]])-126).clip(0)
    norm=np.linalg.norm(v,axis=1)
    height=np.abs(p[:,1])-168
    dirs=np.zeros_like(p)
    dirs[:,[0,2]]=v/np.maximum(norm[:,None],1e-8)
    dirs[height>norm-42]=[0,1,0]
    dirs*=np.sign(p)
    gap=np.maximum(height,norm-42)+((t-p[:,None])*dirs[:,None]).sum(2).min(1)
    print(name, "clearance mm", gap.min(),flush=True)
    assert gap.min()>0

dummy=g.dummy
def mannequin():
    dummy()
    skin=bpy.data.materials['Fit grey']
    skin.use_nodes=True
    skin.node_tree.nodes.get('Principled BSDF').inputs['Base Color'].default_value=(.82,.48,.32,1)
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
        mark(s*.061,.005,.012,.013)
        mark(s*.061,.025,.033,.0027,-s*.05)
    mark(0,-.083,.042,.0035)
def previews(root,obs,center,scale,detail,size=800):
    sc=bpy.context.scene
    sc.view_settings.exposure=-.85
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
    for view,vec in [('closeup',detail[2]),('34',(.63,-1,.26)),('front',(0,-1,0)),('back',(0,1,0)),('left',(1,0,0))]:
        if view=='34':mannequin()
        target,cam.data.ortho_scale=detail[:2] if view=='closeup' else (center,scale)
        cam.location=Vector(target)+Vector(vec)*2
        aim(cam,target)
        sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
        bpy.ops.render.render(write_still=True)

previews(root,obs,(0,0,.419),.555,((0,0,.43),.59,(.73,-1,.69)))
