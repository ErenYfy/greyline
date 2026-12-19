"""Greyline M12 Harrow. Run with Blender 5.x -b -P build_m12.py."""
import bpy, bmesh, json, math
from mathutils import Vector
from pathlib import Path
from math import sin, cos, pi
D = Path(__file__).resolve().parent
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.unit_settings.system = 'METRIC'

def finish(name, rgb, metallic, rough):
    m = bpy.data.materials.new(name)
    if not m.use_nodes:
        m.use_nodes = True
    m.diffuse_color = (*rgb, 1)
    bs = m.node_tree.nodes.get('Principled BSDF')
    for key, val in [('Base Color', m.diffuse_color), ('Metallic', metallic), ('Roughness', rough)]:
        bs.inputs[key].default_value = val
    return m

A = finish('Metal_Black', (.043,.049,.056), .78,.39)
P = finish('Polymer', (.040,.044,.046), .05,.61)
S = finish('Steel', (.075,.083,.092), .86,.48)
parts = []
models = []
MM = .001
STUDS_PER_METER = 3.57

def bounds(coords):
    axes = list(zip(*coords))
    return Vector(list(map(min, axes))), Vector(list(map(max, axes)))

def extents(obj):
    # Before joining, all parts have identity transforms and millimetre vertices.
    return bounds(v.co for v in obj.data.vertices)

def end_center(obj, front=True):
    lo, hi = extents(obj)
    center = (lo + hi) / 2
    center.x = hi.x if front else lo.x
    return center

# Construct in millimetres for robust bevels, then bake into metre coordinates.
def solid(v, f, mat, bevel=0, segments=1):
    me = bpy.data.meshes.new('part')
    me.from_pydata(v, [], f)
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    if bevel:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=segments,
                        affect='EDGES', clamp_overlap=True)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new('part', me)
    scene.collection.objects.link(o)
    me.materials.append(mat)
    parts.append(o)
    return o

def loft(rows, mat=A, b=0, seg=1, loop=False):
    n = len(rows[0])
    l = n*len(rows)
    f = [] if loop else [list(range(n)), list(range(l-n,l))]
    for j in range(0,l if loop else l-n,n):
        for i in range(n):
            a,c = j+i,j+(i+1)%n
            f.append((a,c,(c+n)%l,(a+n)%l))
    return solid(sum(rows,[]),f,mat,b,seg)

def side(path,w,m=A,b=0,y=0,seg=1):
    return loft([[(x,t,z) for x,z in path] for t in (y-w/2,y+w/2)],m,b,seg)

def box(x,z,l,w,h,m=A,b=0,y=0,seg=1):
    return side([(x+i*l/2,z+k*h/2) for i,k in [(-1,-1),(1,-1),(1,1),(-1,1)]],w,m,b,y,seg)

def rod(p,q,r,m=S,n=12,b=0,r2=None):
    p,q = Vector(p),Vector(q)
    d = (q-p).normalized()
    u = d.orthogonal().normalized()
    v = d.cross(u)
    return loft([[c+R*(cos(i*2*pi/n)*u+sin(i*2*pi/n)*v) for i in range(n)]
                 for c,R in [(p,r),(q,r2 or r)]],m,b)

def tube(a,c,z,r,m=S,n=16,b=0):
    return rod((a,0,z),(c,0,z),r,m,n,b)

def ring(a,c,z,r,t,m=S,n=16):
    return loft([[(x,R*cos(i*2*pi/n),z+R*sin(i*2*pi/n)) for i in range(n)]
                 for x,R in [(a,r),(c,r),(c,t),(a,t)]],m,loop=True)

def cut(o, tool):
    mod = o.modifiers.new('Cut','BOOLEAN')
    mod.operation = 'DIFFERENCE'
    mod.object = tool
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.modifier_apply(modifier=mod.name)
    parts.remove(tool)
    bpy.data.objects.remove(tool,do_unlink=True)

def group(name, pivot=(0,0,0)):
    origin = Vector(pivot)
    bpy.ops.object.select_all(action='DESELECT')
    for o in parts:
        o.select_set(True)
    bpy.context.view_layer.objects.active = o = parts[0]
    if len(parts)>1:
        bpy.ops.object.join()
    parts.clear()
    o.name = o.data.name = name
    for v in o.data.vertices:
        v.co = (v.co-origin)*MM
    o.location = origin*MM
    o.data.update()
    models.append(o)

R = finish('Rubber', (.018,.020,.022), 0,.86)

def center(o):
    lo,hi = extents(o)
    return (lo+hi)/2

def profile(rows,m=P):
    # Independent toe and comb stations let the belly roll into the grip.
    rings=[]
    for x,top,w,b,h in rows:
        def point(y,d):
            t=(d if d>=0 else h-b+d)/(h-b)
            return (x+(top-x)*t,w*y,b+t*(h-b))
        arc=[(0,0),(.41,.9),(.75,3.8),(.95,8),(1,13),
             (1,-18),(.91,-11),(.70,-5),(.38,-1.2)]
        rings.append([point(y,d) for y,d in arc]+[(top,0,h)]+
                     [point(-y,d) for y,d in reversed(arc[1:])])
    return loft(rings,m)

profile([(-359,-367,15,-81,35),(-357,-365,18,-85,39),
         (-353,-361,19,-87,41),(-338,-347,19,-87,41)],R)
group("Buttpad_Rubber")
profile([(-339,-348,18.5,-86,40),(-335,-344,19,-86,41)],A)
group("StockPlate")
stock=profile([(-336,-345,18,-85,40),(-324,-333,18,-83,41),
    (-249,-251,17,-56,43),(-178,-180,16,-32,45),(-154,-155,16,-26,45),
    (-140,-143,16,-25,43),(-132,-134,16,-27,39),(-128,-126,16,-33,35),
    (-127,-119,16,-41,32),(-129,-113,16,-55,30),(-126,-107,16,-60,29),
    (-118,-101,16,-63,29),(-101,-94,16,-67,30),(-92,-87,16,-67,33),
    (-86,-80,16,-63,37),(-81,-72,16,-51,44),(-74,-61,16,-30,54),
    (-66,-50,16,-11,61),(-58,-40,17,2,64),(-50,-29,18,12,65)])
slot=[(-306+5*cos(t),z+5*sin(t)) for z,start in [(-14,0),(-42,pi)]
      for t in [start+i*pi/8 for i in range(9)]]
cut(stock,side(slot,50))
# Shallow inset on each flat, with low diamond stipples below the lip.
outline=[(-115,-43),(-102,-2),(-96,5),(-76,14),(-72,12),
         (-75,3),(-86,-23),(-94,-47),(-98,-50),(-113,-47)]
panels=[]
for sign in (-1,1):
    cut(stock,side(outline,5,P,0,sign*17))
group("Stock_Poly")
for sign in (-1,1):
    panels.append(side(outline,1.1,R,0,sign*14.75))
    for j in range(10):
        z=-43+j*5
        for i in range(3+(j%2)):
            x=-104+.35*(z+43)+5*(i-1-(j%2)*.5)
            solid([(x+dx,sign*15.25,z+dz) for dx,dz in
                   [(-1.6,0),(0,1.9),(1.6,0),(0,-1.9)]]+[(x,sign*15.85,z)],
                  [(0,1,2,3)]+[(k,(k+1)%4,4) for k in range(4)],R)
palm_lo,palm_hi=bounds(v.co for o in panels for v in o.data.vertices)
group("Grip_Rubber")
# Reinforced sling slot and moulded cheek relief
for s in (-1,1):
    for x,z in [(-324,10),(-324,-52)]:
        rod((x,s*17,z),(x,s*18.6,z),4,A,12,.45)
        rod((x,s*18.5,z),(x,s*18.7,z),2,R,6)
    for i in range(7):
        x=-287+10*i
        side([(x,1),(x+3,1),(x+13,18),(x+10,18)],2.2,P,.45,s*(16.6-i*.13))
    loft([[(x,s*y,z) for x,z in curve] for y,curve in [
        (16,slot),(18.1,slot),(18.1,[(-306+(x+306)*1.55,z+(2.6 if z>-28 else -2.6)) for x,z in slot]),
        (16,[(-306+(x+306)*1.55,z+(2.6 if z>-28 else -2.6)) for x,z in slot])]],A,loop=True)
group("StockHardware")
joint=side([(-58,12),(-50,12),(-27,65),(-33,65),(-37,63)],37,A,1.3,seg=2)
stock_mount=center(joint)
# Forged housing, pitched rear tang and radiused shoulders
shell=loft([[(x-k*t,y,12+t*57) for y,t in
    [(-12,0),(12,0),(17,.05),(19,.12),(19,.77),(18,.86),(15,.94),
     (10,.99),(7,1),(-7,1),(-10,.99),(-15,.94),(-18,.86),(-19,.77),
     (-19,.12),(-17,.05)]] for x,k in [(-52,-25),(-21,0),(184,0)]],A,.7)
cut(shell,side([(68,42),(73,37),(164,37),(169,42),(169,58),(165,62),(75,62),(68,56)],18,A,2,-16))
box(118,49,108,5,30,R,1,-9)
cut(shell,box(109,14,105,29,21,A,4,seg=2))
box(109,31,104,28,5,R,2)
group("Receiver")
B = finish("Honed",(.14,.16,.18),.78,.44)
side([(70,44),(76,39),(158,39),(166,44),(166,60),(77,60),(70,55)],8,B,1.5,-11)
box(147,50,37,3,6,A,.8,-15)
box(160,50,13,3,4,S,.6,-16)
for i in range(6):
    x=79+i*3
    side([(x,42),(x+1,42),(x+5,56),(x+4,56)],.5,S,0,-15)
group("Bolt",(118,0,52))

gate=box(107,19,94,23,5,B,2)
cut(gate,box(153,18,21,11,15,A,3))
rod((64,-14,19),(64,14,19),3,S)

box(115,16.7,64,10,2,A,.8)
group("LoadingPort",(64,0,19))
optic=center(box(67,69,178,11,2,S,.6))
optic.z=extents(parts[-1])[1].z
# Low dovetailed rail with open transverse slots
for i in range(15):
    x=2+i*10
    loft([[(a,y,z) for y,z in [(-7,69),(7,69),(10,71),(9,71.5),(-9,71.5),(-10,71)]]
          for a in (x-2.6,x+2.6)],A,.28)
for x in [-12,16,116,146]:
    rod((x,0,69),(x,0,70.3),2.6,A,10)
for s in (-1,1):
    for x,z,r in [(-24,28,4),(36,24,4),(52,48,3),(173,27,3)]:
        rod((x,s*17,z),(x,s*20,z),r,S,12,.4)
        rod((x,s*19.9,z),(x,s*20.2,z),r*.54,R,6)

# Trigger plate, safety, release lever and curved shoe
box(0,12,100,29,10,A,2)
side([(-41,12),(-29,9),(-25,-8),(-21,-13),(-14,-16),(16,-16),(24,-13),(28,-8),(32,9),
      (46,10),(40,-7),(36,-14),(29,-20),(19,-23),(-15,-23),(-24,-21),(-30,-17),(-36,-9)],15,A,1.5,seg=2)
group("TriggerHousing")
red=finish("SafetyRed",(.55,.04,.018),.25,.4)
rod((-31,-19,6),(-31,15,6),4.6,S,16,.5)
rod((-31,-18,6),(-31,-16,6),4.75,red,16)
for i in range(-2,3):
    box(-31+i*1.35,6,.65,.6,6-abs(i),A,.12,-19)
group("Selector",(-31,0,6))
side([(-45,9),(-36,8),(-40,-8),(-51,-13),(-53,-9)],8,S,1,10)
for i in range(4):
    box(-50+i*2,-9+i,1,1,3,A,.2,14)
group("ActionRelease",(-40,10,7))
shoe=[(-5,12),(7,12),(2,3),(2,-3),(10,-12),(5,-12),(-4,-6),(-6,1)]
side(shoe,7,S,1)
trigger=Vector((shoe[2][0],0,(shoe[2][1]+shoe[3][1])/2))
group("Trigger",(0,0,10))
# Bore axis 52, magazine axis 22
def turn(rows,z,m=S,n=24):
    return loft([[(x,r*cos(i*2*pi/n),z+r*sin(i*2*pi/n)) for i in range(n)]
                 for x,r in rows],m,loop=True)
barrel=turn([(155.1,15),(199,15),(206,14),(254,12),(617,12),(617,9.3),
             (155.1,9.3)],52)
muzzle_mount=end_center(barrel)
tube(181,193,52,16,A,16,.8)
tube(185,190,52,16.6,S,20)

tube(181,202,22,15,S,16,.8)

# Split clamp with scalloped waist and socket hardware
for z,r in [(52,12),(22,12.5)]:
    turn([(496,r),(496,r+2),(497,r+3),(514,r+3),(515,r+2),(515,r)],z,A,20)
for s in (-1,1):
    lug=box(505.5,37,19,9,23,A,2,s*9)
    bolt=rod((505.5,12*s,37),(505.5,15*s,37),5,S,12,.6)
    socket=rod((505.5,14*s,37),(505.5,15.2*s,37),2.8,R,6)
    if s<0:
        tactical=center(socket)
        tactical.y=extents(socket)[0].y
# Ventilated sight rib with a stepped foot
for i in range(12):
    x=208+32*i
    side([(x-7,63),(x+7,63),(x+5,68),(x-5,68)],6,A,.45)
side([(188,66),(572,66),(580,69),(188,69)],9,S,.55)
for x in (194,202,248,480,521,578):
    ring(x,x+2,52,15.2 if x<210 else 12.35,11.8,A,20)
group("Barrel")
tube(181,586,22,12.5,A,24)
for x in [206,214,562,575,582]:
    tube(x,x+2,22,13,S,20,.4)

# Closed cap with six shallow longitudinal flutes fading into the shoulders.
rings=[]
for x,r,depth in [(585.8,12,0),(587,12.5,0),(590,12.5,.85),
                  (603,12.5,.85),(605,12.5,0),(608,11.6,0),
                  (610,9.3,0),(611,5.5,0)]:
    rings.append([(x,(r-depth*(i%4==0))*cos(i*pi/12),
                   22+(r-depth*(i%4==0))*sin(i*pi/12)) for i in range(24)])
loft(rings,S)
# Swivel eye and bent wire bail.
rod((596,0,11),(596,0,4),3.6,A,10)
path=[(596,0,5),(596,11,5),(595,14,3),(591,14,-7),(590,11,-9),
      (590,-11,-9),(591,-14,-7),(595,-14,3),(596,-11,5)]
wire=[]
for i,p in enumerate(path):
    tangent=(Vector(path[(i+1)%len(path)])-Vector(path[i-1])).normalized()
    u=Vector((7,0,-3)).normalized()
    v=tangent.cross(u).normalized()
    wire.append([Vector(p)+1.45*(u*cos(t*pi/3)+v*sin(t*pi/3)) for t in range(6)])
loft(wire,S,loop=True)
group('Magazine',(181,0,22))
muzzle=end_center(turn([(617,12),(618,12.4),(624,12.4),(625,11.6),(625,10),
                        (624,9.3),(617,9.3)],52))
group('Muzzle')
side([(582,62),(608,62),(604,66),(590,66)],7,A,.8)
rod((598,0,65),(598,0,70),2,S,12)
bead=loft([[(598+2.6*cos(t)*cos(i*pi/6),2.6*cos(t)*sin(i*pi/6),72+2.6*sin(t))
            for i in range(12)] for t in [-1.4,-1,-.5,0,.5,1,1.4]],S)
front=center(bead)
group('SightFront')
base=box(-12,70,21,17,4,A,.8)
rear=center(base)
rear.z=extents(base)[1].z
for s in (-1,1):
    side([(-21,71),(-21,75),(-17,76),(-6,71)],5,S,.65,s*5.5)
group('SightRear')

# U-channel with raised wraparound traction ribs
outer=[(-20,46),(-23,43),(-24,33),(-24,17),(-22,9),(-17,3),(-10,-1),
       (0,-2),(10,-1),(17,3),(22,9),(24,17),(24,33),(23,43),(20,46)]
inner=[(16,45),(16,16),(12,10),(6,7),(-6,7),(-12,10),(-16,16),(-16,45)]
def wrap(x,k,path):
    return [(x,y*k,22+(z-22)*k) for y,z in path]
pump=loft([wrap(x,k,outer)+wrap(x,1,inner) for x,k in
    [(283,.97),(286,1.08),(298,1.08),(308,1),(443,1),(453,1.1),(467,1.1),(471,1)]],P)
handguard_mount=end_center(pump)
contacts=[]
for i in range(13):
    x=313+i*10.4
    path=outer[1:-1]
    rib=loft([[wrap(x+d,k,[p])[0] for d,k in [(-4,.98),(-2.6,1.09),(2.6,1.09),(4,.98)]] for p in path],P)
    contacts.append((center(rib).x,0,extents(rib)[0].z))
for s in (-1,1):
    box(376,42,158,4,7,P,1.4,22*s)
for s in (-1,1):
    box(244,24,151,3,10,S,1,s*14.5)
    box(303,24,35,5,14,A,1,s*16)
ring(469,477,22,16,13,S,20)
for s in (-1,1):
    for x in (292,460):
        rod((x,s*24,25),(x,s*26.35,25),4,A,12,.4)
        rod((x,s*26,25),(x,s*26.4,25),2.3,R,6)
    for i in range(12):
        box(318+i*10.4,42,6,1.3,2.4,R,.45,23.6*s)
group('Pump',(375.4,0,22))

import numpy as np
# Single-line punch artwork on a 4 x 6 grid, with round tool ends.
letters={
    'C':'401001051646','O':'103041453616050110','R':'06003041423303 2346',
    'V':'002640','E':'40000646 0333','L':'000646','M':'0600234046',
    '1':'022026 0646','2':'01103041420646','H':'0006 0343 4046',
    'A':'060210304246 0343','W':'0006234640','-':'0343',
    '0':'103041453616050110 0541','5':'400003334445361605','7':'004016',
    '9':'4313020110304145361605','G':'400011051636454323',
    'S':'40100102133344453606','F':'060040 0333'}
for o in models:
    me=o.data
    bm=bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.triangulate(bm,faces=list(bm.faces))
    bm.to_mesh(me)
    bm.free()
    me.update()
bpy.ops.object.select_all(action='SELECT')
bpy.ops.object.shade_smooth_by_angle(angle=math.radians(38),keep_sharp_edges=False)
counts = {}
for o in models:
    o.data.calc_loop_triangles()
    counts[o.name]=len(o.data.loop_triangles)
assert sum(counts.values()) < 18000, counts
print('Triangles',counts,sum(counts.values()),flush=True)

import struct, zlib
out=D/'textures_pbr'
out.mkdir(exist_ok=True)

def png(path, data):
    # Blender pixels have their origin at bottom left. Encode data maps linearly.
    def chunk(tag, payload):
        return struct.pack('>I',len(payload))+tag+payload+struct.pack('>I',zlib.crc32(tag+payload))
    pixels=np.rint(np.clip(data,0,1)*255).astype('uint8')
    rows=b''.join(b'\0'+row.tobytes() for row in pixels[::-1])
    header=struct.pack('>IIBBBBB',1024,1024,8,2 if pixels.ndim==3 else 0,0,0,0)
    path.write_bytes(b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',header)+chunk(b'IDAT',zlib.compress(rows))+chunk(b'IEND',b''))

# Project connected planar triangles together. Keep separate shells distinct,
# including coincident hardware. The entire padded rectangle belongs to one chart.
def charts(obj,slivers):
    me=obj.data
    me.uv_layers.new(name='Atlas')
    edges={}
    for f in me.polygons:
        for e in f.edge_keys:
            edges.setdefault(e,[]).append(f.index)
    # Original bevels contain coincident vertices and sub-micron slivers.
    # Preserve their geometry and give each its own small UV triangle.
    seen=set()
    for f in me.polygons:
        longest=max((me.vertices[i].co-me.vertices[j].co).length for i,j in f.edge_keys)
        if f.area<max(1e-14,longest*1e-7):
            slivers.append((obj,f))
            seen.add(f.index)
    for face in me.polygons:
        if face.index in seen:
            continue
        n=face.normal.copy()
        assert n.length>.99,(obj.name,face.index)
        group=[face.index]
        seen.add(face.index)
        for i in group:
            for e in me.polygons[i].edge_keys:
                for j in edges[e]:
                    if j not in seen and (me.polygons[j].normal-n).length<.0002:
                        seen.add(j)
                        group.append(j)
        faces=[me.polygons[i] for i in group]
        verts={k:(me.vertices[k].co+obj.location)*1000 for f in faces for k in f.vertices}
        u=Vector((0,0,1)).cross(n)
        if u.length<.01:
            u=Vector((0,1,0)).cross(n)
        u.normalize()
        v=n.cross(u)
        def project():
            return np.array([(p.dot(u),p.dot(v)) for p in verts.values()])
        xy=project()
        if np.ptp(xy[:,1])>np.ptp(xy[:,0]):
            u,v=v,-u
            xy=project()
        low=xy.min(axis=0)
        size=xy.max(axis=0)-low
        p=next(iter(verts.values()))
        origin=n*n.dot(p)+u*low[0]+v*low[1]
        stamp=int(round(n.y)) if obj.name=='Receiver' and abs(n.y)>.999 and abs(abs(p.y)-19)<.1 else 0
        border=[e for f in faces for e in f.edge_keys
                if any(j not in group and n.dot(me.polygons[j].normal)<.91 for j in edges[e])]
        yield (obj,faces,dict(zip(verts,xy-low)),origin,u,v,size,stamp,border)

def pack(charts,limit):
    # Sort shelves by height, rotating long strips horizontally.
    for density in np.arange(1.4,.3,-.05):
        rects=[]
        for chart in charts:
            obj,faces,coords,origin,u,v,size,stamp,border=chart
            scale=3.95 if stamp else density
            if obj.name in ('Bolt','SightRear','Receiver'):
                scale=max(scale,1.32)
            w,h=np.ceil(size*scale).astype(int)+2
            rects.append((w,h,scale,chart))
        sky=np.zeros(1024,int)
        packed=[]
        for w,h,scale,chart in sorted(rects,key=lambda r:(r[0]<410,-r[1],-r[0])):
            if w>1024:
                break
            # Leftmost run on the lowest available level.
            y=sky.min()
            while y+h<=limit:
                gaps=np.flatnonzero(np.diff(np.r_[False,sky<=y,False]))
                fits=np.flatnonzero(gaps[1::2]-gaps[::2]>=w)
                if fits.size:
                    x=gaps[2*fits[0]]
                    break
                y=sky[sky>y].min()
            else:
                break
            packed.append((x,y,w,h,scale,chart))
            sky[x:x+w]=y+h
        else:
            print('Charts',len(packed),'px/mm',density,flush=True)
            return packed
    raise ValueError('Atlas overflow')

def bake(name):
    band=np.zeros((1024,1024),int)
    world=np.zeros((3,1024,1024),'f')
    part=np.full_like(band,-1)
    ink,edge=np.zeros((2,1024,1024),'f')
    def sat(a):
        return np.clip(a,0,1)
    slivers=[]
    surfaces=[c for o in models for c in charts(o,slivers)]
    limit=1024-3*math.ceil(len(slivers)/341)
    for index,(obj,f) in enumerate(slivers):
        me=obj.data
        x0,y0=index%341*3,limit+index//341*3
        band[y0:y0+3,x0:x0+3]=[A,S,P,R,B,red].index(me.materials[f.material_index])
        for k,(i,j) in zip(f.loop_indices,[(1,1),(2,1),(1,2)]):
            me.uv_layers.active.data[k].uv=((x0+i)/1024,(y0+j)/1024)
    for left,bottom,w,h,scale,chart in pack(surfaces,limit):
        obj,faces,coords,origin,u,v,size,stamp,border=chart
        me=obj.data
        uv=me.uv_layers.active.data
        pad=(np.array([w,h])-size*scale)/2
        for f in faces:
            for k in f.loop_indices:
                uv[k].uv=(coords[me.loops[k].vertex_index]*scale+pad+[left,bottom])/1024
        sl=np.s_[bottom:bottom+h,left:left+w]
        material=[A,S,P,R,B,red].index(me.materials[faces[0].material_index])
        band[sl]=material
        a=(np.arange(w)[None,:]+.5-pad[0])/scale
        b=(np.arange(h)[:,None]+.5-pad[1])/scale
        X,Y,Z=[origin[i]+a*u[i]+b*v[i] for i in range(3)]
        world[:,sl[0],sl[1]]=X,Y,Z
        part[sl]=models.index(obj)
        if stamp:
            # Rounded punches on both receiver flats, oriented for each viewer.
            for cx,cz,label,k in [(13,45,'CORVEL',1.22),(13,34,'M12 HARROW',.84),
                                (110,27,'CV-120579',.77),(160,29,'12 GA',.74),
                                (-15,23,'S',.75),(-7,23,'F',.75)]:
                tx=(X-cx)*(-stamp)/k+3*len(label)-1
                ty=(cz-Z)/k+3
                region=(abs(ty-3)<4)&(tx>-1)&(tx<len(label)*6)
                px,py=tx[region],ty[region]
                field=np.full_like(px,10)
                for i,c in enumerate(label):
                    for path in letters.get(c,'').split():
                        pts=list(zip(map(int,path[::2]),map(int,path[1::2])))
                        for (x,y),(xx,yy) in zip(pts,pts[1:]):
                            dx,dy=xx-x,yy-y
                            rx,ry=px-x-6*i,py-y
                            t=sat((rx*dx+ry*dy)/(dx*dx+dy*dy))
                            field=np.minimum(field,np.hypot(rx-t*dx,ry-t*dy))
                ink[sl][region]=sat(.5+(.43-field)*scale*k)
            for z in [46,49.5]:
                ink[sl]+=sat((.96-abs(Z-z+abs(X+24)))*scale)*sat(6-abs(X+24))
        for i,j in border:
            p,q=coords[i],coords[j]
            dx,dy=q-p
            t=sat(((a-p[0])*dx+(b-p[1])*dy)/max(1e-12,dx*dx+dy*dy))
            dist=np.hypot(a-p[0]-t*dx,b-p[1]-t*dy)
            edge[sl]=np.maximum(edge[sl],sat(1.45-dist/max(.95,1.12/scale)))

    X,Y,Z=world
    def on(*names):
        return np.isin(part,[i for i,o in enumerate(models) if o.name in names])
    # Continuous fields in millimetres keep oxidation and rub patches aligned
    # across bevels. Axially stretched grain follows the sliding mechanism.
    rng=np.random.default_rng(128)
    def noise(s,stretch=1):
        field=rng.normal(size=(64,64,64)).astype('f')
        pos=world/s
        pos[0]/=stretch
        idx=np.floor(pos).astype(int)
        f=pos-idx
        f=f*f*(3-2*f)
        result=np.zeros_like(X)
        for corner in np.ndindex(2,2,2):
            weight=np.prod([f[i] if c else 1-f[i] for i,c in enumerate(corner)],axis=0)
            result+=weight*field[tuple((idx[i]+c)%64 for i,c in enumerate(corner))]
        return result*1.52
    broad,cloud,chip,grain=noise(30),noise(7),noise(2.1),noise(.86,18)
    fine=rng.normal(size=X.shape).astype('f')
    rec=on('Receiver')
    steel=band<2
    poly=band==2
    rubber=band==3
    tube=on('Magazine')
    barrel=on('Barrel','Muzzle')
    action=on('Pump') & steel & (X<314)
    grip=on('Pump','Grip_Rubber','Stock_Poly') & (X>-142)
    flat=rec*sat((abs(Y)-15)/4)
    port=np.maximum(abs(X-118.5)-50,abs(Z-49.5)-12)
    rim=rec*(Y<-10)*sat(1.6-abs(port)/2)
    gate=rec*(X>55)*(X<163)*(Z<23)
    crown=barrel*sat((X-608)/15)
    slide=tube*sat((X-200)/32)*sat((487-X)/26)
    rubbed=sat(.49+.24*broad+.21*cloud+.18*chip+.1*fine)
    contact=sat(edge*(.10+.88*rubbed)+rim*.62+gate*.24+action*.43+crown*.86)
    # Carry fades the bluing along the shoulders and over the side flats.
    shoulder=rec*np.exp(-((Z-61)/4.3)**2)
    patina=sat(flat*(.55+.24*broad+.15*cloud)+shoulder*.5)
    wear=sat((contact+.14*cloud+.23*chip+.18*fine-.67)*2.1)*sat(contact*2)
    wear=np.maximum(wear,slide*sat(.62+.31*grain+.2*cloud))
    wear=np.maximum(wear,shoulder*sat(.09+.2*cloud+.29*chip))
    wear=np.maximum(wear,(band==4)*.91)
    wear[on('TriggerHousing','StockHardware')]*=.44
    wear*=steel | (band==4)
    soot=sat(barrel*sat((X-593)/26)*sat((14-np.hypot(Y,Z-52))/4)
             + (rec | on('Bolt'))*(Y<-8)*np.exp(-abs(port)/6)*(.74+.15*cloud))
    grooves=on('Pump')*(X>308)*(X<446)*sat((abs((X-313+5.2)%10.4-5.2)-2.5)/2)
    recess=barrel*(Z>62)*(Z<68)*(abs(Y)<5)
    dust=sat((grooves*.6+recess*.72+gate*.28+rec*sat((17-abs(Y))/5)*.24
             +on('StockHardware','TriggerHousing')*.18)*sat(.58+.26*cloud+.22*fine))
    polish=grip*sat(.65+.16*broad+.18*cloud-grooves*.56)
    scuff=(poly|rubber)*edge*sat((rubbed-.45)*2)
    color=np.array([[52,57,62],[61,66,71],[33,35,36],[23,24,24],[116,119,120],[172,40,26]],'f')[band]
    def blend(rgb,amount):
        color[:]+=(rgb-color)*amount[...,None]
    blend([102,91,81],patina)
    blend([194,194,188],wear)
    blend([101,99,94],scuff*.79)
    color+=(2*broad+2*cloud+1.6*chip+fine*4+grain*(2+6*wear)+edge*steel*9)[...,None]
    blend([112,96,75],dust)
    blend([19,18,17],soot)
    ink=sat(ink)
    blend([201,199,187],ink*sat(.75+.09*chip+.05*fine))
    metal=sat(.87*steel+.98*(band==4)+.11*wear-.53*dust-.68*soot-.72*ink)
    rough=sat(.42+.18*poly+.33*rubber+.06*patina-.17*wear-.25*polish
              +.14*soot+.23*dust+.022*cloud+.025*fine+.035*grain+.12*ink)
    height=fine*(.015+.045*poly+.04*rubber)+chip*.025+grain*.022-ink*.48
    dy,dx=np.gradient(height)
    normal=np.stack([-dx,-dy,np.ones_like(dx)],axis=-1)
    normal=.5+.5*normal/np.linalg.norm(normal,axis=-1,keepdims=True)
    maps={}
    for key,data in [('BaseColor',color/255),('Normal',normal),('Roughness',rough),('Metalness',metal)]:
        path=out/(name+'_'+key+'.png')
        png(path,data)
        maps[key]=path.relative_to(D).as_posix()
    return maps

def material(name):
    maps=bake(name)
    m=bpy.data.materials.new(name)
    m.use_nodes=True
    nodes=m.node_tree.nodes
    link=m.node_tree.links.new
    bs=nodes.get('Principled BSDF')
    for index,(key,file) in enumerate(maps.items()):
        node=nodes.new('ShaderNodeTexImage')
        node.location=(-690,480-index*320)
        node.image=bpy.data.images.load(str(D/file))
        if key!='BaseColor':
            node.image.colorspace_settings.name='Non-Color'
        if key=='Normal':
            normal=nodes.new('ShaderNodeNormalMap')
            normal.location=(-340,-180)
            link(node.outputs['Color'],normal.inputs['Color'])
            node=normal
        socket={'BaseColor':'Base Color','Metalness':'Metallic'}.get(key,key)
        link(node.outputs[0],bs.inputs[socket])
    return m,maps


finish_mat,maps=material('Harrow')
for obj in models:
    obj.data.materials.clear()
    obj.data.materials.append(finish_mat)
(D/'pbr.json').write_text(json.dumps({o.name:maps for o in models},indent=2)+'\n')
bpy.ops.export_scene.fbx(filepath=str(D/'m12_harrow.fbx'),use_selection=True,
    global_scale=STUDS_PER_METER,apply_unit_scale=False,bake_space_transform=True,
    path_mode='COPY',embed_textures=True,axis_forward='-Z',axis_up='Y',use_triangles=True,bake_anim=False,add_leaf_bones=False)

from io_scene_fbx import parse_fbx
root,_=parse_fbx.parse(str(D/'m12_harrow.fbx'))
objects=next(e for e in root.elems if e.id==b'Objects')
# FBX baked Y-up centimetres. Resolve geometry links to include pivot offsets.
links=next(e for e in root.elems if e.id==b'Connections')
parent={c.props[1]:c.props[2] for c in links.elems if c.props[0]==b'OO'}
translations={}
cloud=[]
for e in objects.elems:
    if e.id==b'Model':
        translations[e.props[0]]=next((p.props[-3:] for t in e.elems if t.id==b'Properties70'
            for p in t.elems if p.props[0]==b'Lcl Translation'),(0,0,0))
for e in objects.elems:
    if e.id==b'Geometry':
        a=np.array(next(t for t in e.elems if t.id==b'Vertices').props[0]).reshape(-1,3)
        a+=translations[parent[e.props[0]]]
        cloud.append(a[:,[0,2,1]]*[1,-1,1]/(100*STUDS_PER_METER))
assert len(cloud)==len(models)
assert sum(e.id==b'Video' and any(t.id==b'Content' and t.props[0] for t in e.elems)
           for e in objects.elems)==4
vertices=np.concatenate(cloud)
saved=json.loads((D/'rig.json').read_text())
assert saved['bboxMin']==vertices.min(0).tolist() and saved['bboxMax']==vertices.max(0).tolist()
print("Verified FBX bounds and embedded maps",flush=True)
# Check the actual serialized geometry with the Blender FBX importer.
origins={o.name:o.location.copy() for o in models}
bpy.ops.object.select_all(action='DESELECT')
bpy.ops.import_scene.fbx(filepath=str(D/'m12_harrow.fbx'),global_scale=1/STUDS_PER_METER,
                         use_image_search=False,bake_space_transform=True)
check=list(bpy.context.selected_objects)
assert len(check)==len(counts)
# Separate triangles on at least one edge normal, allowing shared boundaries.
cells={}
for o in check:
    name=o.name.split('.')[0]
    print('check',name,list(o.location),len(o.data.polygons),flush=True)
    assert len(o.data.polygons)==counts[name] and len(o.data.uv_layers)==1
    assert (o.location-origins[name]).length<1e-6
    uv=o.data.uv_layers.active.data
    for face in o.data.polygons:
        a,b,c=(uv[k].uv for k in face.loop_indices)
        assert (b-a).cross(c-a)>0,(name,face.index)
        assert all(0<=v<=1 for p in (a,b,c) for v in p)
        triangle=tuple(tuple(p) for p in (a,b,c))
        def bins(axis):
            values=[int(p[axis]*128) for p in triangle]
            assert min(values)>=0 and max(values)<128
            return range(min(values),max(values)+1)
        nearby=set()
        for i in bins(0):
            for j in bins(1):
                cell=cells.setdefault((i,j),[])
                nearby.update(cell)
                cell.append(triangle)
        def separate(t,q):
            for (x,y),(xx,yy) in zip(t,t[1:]+t[:1]):
                if all((xx-x)*(v-y)<=(yy-y)*(u-x) for u,v in q):
                    return True
            return False
        for other in nearby:
            assert separate(triangle,other) or separate(other,triangle),(name,face.index,triangle,other)
lo,hi=bounds(o.matrix_world@v.co for o in check for v in o.data.vertices)
print('readback',lo,hi,flush=True)
rig=json.loads((D/'rig.json').read_text())
for key,old,value in [('bboxMin','bbox_min',lo),('bboxMax','bbox_max',hi)]:
    assert rig[key]==rig[old] and (Vector(rig[key])-value).length<1e-6,(key,rig[key],list(value))
bpy.ops.object.delete()
scene.render.engine='CYCLES'
scene.cycles.samples=8
scene.cycles.use_denoising=True
scene.render.resolution_x=2400
scene.render.resolution_y=1100
scene.render.resolution_percentage=85
scene.eevee.taa_render_samples=16
scene.world=bpy.data.worlds.new('Studio')
scene.world.color=(.31,.31,.31)
if not scene.world.use_nodes:
    scene.world.use_nodes=True
scene.world.node_tree.nodes.get('Background').inputs[0].default_value=(.24,.24,.24,1)
scene.view_settings.view_transform='AgX'
scene.view_settings.look='AgX - Medium High Contrast'
def aim(o,p):
    o.rotation_euler=(Vector(p)-o.location).to_track_quat('-Z','Y').to_euler()
for pos,power,size in [((.2,-.55,.8),12,.75),((-.5,-.4,-.23),3,.55),((.15,.59,.32),9,.45)]:
    bpy.ops.object.light_add(type='AREA',location=pos)
    light=bpy.context.object
    light.data.energy=power
    light.data.size=size
    aim(light,(.05,0,0))
bpy.ops.object.camera_add()
cam=scene.camera=bpy.context.object
reviews=D/'previews_pbr'
reviews.mkdir(exist_ok=True)
for view,pos,center,width in [
    ('fp_view',(-.55,-.226,.141),(.11,.077,.046),.93),
    ('closeup',(0,-2,0),(.067,0,.029),.277),
    ('preview_left',(0,2,0),(.129,0,-.006),1.08),
    ('preview_34',(.8,-1.29,.43),(.201,0,.007),1.08)]:
    center=Vector(center)
    cam.location=center+Vector(pos)
    aim(cam,center)
    cam.data.type='PERSP' if view in {'preview_34','fp_view'} else 'ORTHO'
    cam.data.ortho_scale=width
    cam.data.clip_start=.01
    cam.data.lens=55
    if view=="fp_view":
        cam.data.angle=math.radians(48)
    scene.render.resolution_y=1320 if view=='closeup' else (1350 if view=='fp_view' else 1100)
    scene.render.filepath=str(reviews/(view+'.png'))
    bpy.ops.render.render(write_still=True)
