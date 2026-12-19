"""Greyline SR308 Longrun. Run with Blender 5.x -b -P build_sr308.py."""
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
P = finish('Polymer', (.048,.052,.054), .05,.61)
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
    bpy.ops.object.select_all(action='DESELECT')
    for o in parts:
        o.select_set(True)
    bpy.context.view_layer.objects.active = o = parts[0]
    bpy.ops.object.join()
    parts.clear()
    o.name = o.data.name = name
    for v in o.data.vertices:
        v.co = (v.co - Vector(pivot))*MM
    o.location = Vector(pivot)*MM
    o.data.update()
    models.append(o)

# Precision stock with telescoping pad and elevated comb
R = finish('Rubber', (.018,.020,.022), 0,.86)
stock_mount = end_center(tube(-290,-78,54,14),False)
tube(-110,-90,54,18,A,16,1)
tube(-94,-86,54,20,A)
side([(-345,70),(-158,70),(-139,68),(-139,38),(-166,31),
      (-213,30),(-289,0),(-315,-8),(-345,-8)],35,P,4,seg=2)
for x in [-299,-204]:
    rod((x,0,62),(x,0,80),6,S,10)
    rod((x,-20,47),(x,20,47),7,A,12)
    rod((x,-21,47),(x,21,47),4,S,8)
loft([[(x,y*k,z+dz) for y,z in [(-20,69),(-20,78),(-15,84),(-9,86),
      (9,86),(15,84),(20,78),(20,69),(17,67),(-17,67)]]
      for x,k,dz in [(-331,.85,5),(-320,1,7),(-192,1,7),(-175,.78,5)]],P)
for s in [-1,1]:
    side([(-326,31),(-217,31),(-233,25),(-300,-2),(-325,-2)],3,P,1,s*18)
    side([(-309,23),(-254,23),(-293,6),(-309,6)],2,R,0,s*19)
    for i in range(5):
        box(-275+12*i,47,5,2,13,R,0,s*17.6)
    box(-160,49,22,4,13,A,1,s*17)
    rod((-160,16*s,49),(-160,20*s,49),4,S,10)
for z in [6,51]:
    tube(-376,-343,z,6,S,12)
tube(-376,-344,29,8,A,12)
tube(-365,-351,29,15,S,16,1)
for x in [-362,-358,-354]:
    tube(x,x+1.6,29,16,A,16)
side([(-379,72),(-369,68),(-369,-12),(-377,-18)],32,A,2)
side([(-392,68),(-387,75),(-377,72),(-375,-17),(-385,-20),(-391,-13)],38,R,2)
for i in range(10):
    box(-391+i*.1,64-i*8,3,33,3,R)
def screw(x,z,y,r=3):
    s=1 if y>0 else -1
    rod((x,y-s,z),(x,y+s,z),r,S,8)
    rod((x,y+s,z),(x,y+1.1*s,z),r*.54,R,6)

def socket(x,z,y):
    # Recessed sling cup with stepped lip
    s=1 if y>0 else -1
    loft([[(x+r*cos(i*pi/8),y+s*t,z+r*sin(i*pi/8)) for i in range(16)]
          for t,r in [(-2,7),(2,7),(3,6),(3,4),(0,4)]],S,loop=True)
    rod((x,y-s,z),(x,y+.4*s,z),4.3,R,12)

for s in (-1,1):
    socket(-317,48,s*18)
    for x in (-299,-204):
        screw(x,47,s*21,4)
    for i in range(6):
        box(-299+i*6,16,2,1.3,9-i*.8,P,0,s*20)
    for x in (-337,-187):
        screw(x,48,s*17.5)
    for i in range(9):
        box(-288+i*9,64,5,1,1.3,S,y=s*17.5)
group('Stock_Poly')
# Forgings
upper=loft([[(x,y*k,z) for y,z in [(-10,74),(10,74),(14,68),(17,59),(17,47),
        (15,40),(15,35),(13,33.5),(-13,33.5),(-15,35),(-15,40),
        (-17,47),(-17,59),(-14,68)]]
      for x,k in [(-91,.8),(-76,1),(107,1),(126,.94),(136,.94)]])
cut(upper,box(54,53,94,34,18,A,3,-11))
box(54,53,94,1,18,R,y=5.8)
box(20,33,217,28,2,R)
lower=side([(-91,32),(128,32),(128,15),(116,9),(31,6),(-24,8),(-62,18),(-89,20)],29,A,1.4)
# Bound the selector UV island before the magazine controls.
bm=bmesh.new()
bm.from_mesh(lower.data)
bmesh.ops.bisect_plane(bm,geom=list(bm.verts)+list(bm.edges)+list(bm.faces),
                       plane_co=(-7,0,0),plane_no=(1,0,0))
bm.to_mesh(lower.data)
bm.free()
side([(-69,24),(-15,19),(-16,0),(-48,-6)],25,A,1)
# Chamfered well with a return inside the flared rim.
def section(a,b,w,c):
    return [(a+c,-w),(b-c,-w),(b,c-w),(b,w-c),(b-c,w),(a+c,w),(a,w-c),(a,c-w)]
loft([[(x,y,z+t*(x-81)) for x,y in section(a,b,w,c)]
      for z,t,a,b,w,c in [(21,0,29,130,18,5),(12,0,31,129,18,5),
      (-10,.13,34,130,18,4),(-13,.13,32,134,21,5),(-19,.13,32,134,21,5),
      (-20,.13,33,133,20,4),(-20,.13,37,126,16,3),(6,0,37,126,16,3),
      (21,0,37,126,16,3)]],A,loop=True)
frame = parts[:]
parts.clear()
start = 0
# Swept grip with palm swell
palm_panels = []
side([(-62,18),(-18,10),(-23,-8),(-35,-29),(-56,-102),(-61,-109),(-101,-98),(-94,-82),(-74,-27),(-62,-6)],33,P,5,seg=3)
side([(-100,-92),(-56,-102),(-58,-111),(-104,-100)],34,P,2)
for s in (-1,1):
    palm_panels.append(side([(-56,-12),(-34,-17),(-60,-94),(-91,-86)],2,R,.7,s*16.5))
    for i in range(4):
        x,z=-55-i*3,-54-i*8
        side([(x-9,z+1),(x+9,z-3),(x+9,z-5),(x-10,z-1)],1.8,P,.5,s*17.7)
for item in parts[start:]:
    for v in item.data.vertices:
        v.co.x -= .14*v.co.z
palm_lo, palm_hi = bounds(v.co for panel in palm_panels for v in panel.data.vertices)
for s in (-1,1):
    screw(-44,-22,17.4*s,3.8)
    for i in range(7):
        for j in range(5):
            x=-52+j*3.2-i*.8+(i%2)*1.5
            z=-28-i*3.2-j*.6
            rod((x,s*17.35,z),(x,s*18,z),1.05,P,5,0,.7)
group('Grip_Poly')
side([(-32,10),(-20,10),(-16,-9),(-11,-15),(16,-16),(24,-12),
      (28,11),(39,12),(37,-17),(20,-23),(-15,-22),(-23,-16)],16,A,1.6)
for s in (-1,1):
    screw(30,-13,8*s)
frame.extend(parts)
parts.clear()
trigger_profile = [(0,14),(9,14),(4,2),(4,-5),(11,-12),(6,-12),(-2,-6),(-3,1)]
side(trigger_profile,6,S,1)
# Straight finger contact between the upper slope and the curved shoe.
trigger = sum((Vector((x,0,z)) for x,z in trigger_profile[2:4]), Vector()) / 2
for i in range(4):
    box(4,-4+i*1.6,1,5,.65,A,.2)
group('Trigger',(4,0,12))
# Port, hinge, deflector, assist, pins and controls
tube(8,101,54,11,S,24,.6)
tube(67,72,54,11.3,A)
rod((48,-10,54),(48,-11.3,54),4,A,12)
for x in (29,35,41):
    rod((x,-10,56),(x,-11.1,56),1.6,R,8)
box(86,51,19,3,4,A,.7,-10)
group('Bolt',(54,0,54))
rod((4,-19,42),(104,-19,42),2.2,S,8)
side([(-17,42),(-18,61),(-7,67),(2,62),(1,43)],14,A,2,-20)
rod((-32,-12,49),(-68,-30,49),8,A,12,0)
rod((-66,-29,49),(-76,-34,49),9,S,12,0)
box(7,51,17,7,37,A,2,16)
frame.extend(parts)
parts.clear()
box(19,31,9,10,31,S,1,19)
box(19,43,15,5,12,A,1,24)
for i in range(4):
    box(19,39+i*2.6,12,1.6,1,S,.25,26.6)
group('BoltCatch',(19,18,30))
rod((22,-19,16),(22,18,16),4,S)
box(22,16,11,6,9,A,1.5,-19)
for i in range(4):
    box(18.5+i*2.3,16,1,2,7,S,.3,-22)
box(35,17,30,4,7,S,1,18)
group('MagRelease',(22,0,16))
rod((-32,-18,21),(-32,18,21),6,S,16,.6)
for s in (-1,1):
    side([(-29,24),(-48,25),(-51,20),(-32,17)],6,A,1,s*19)
    for i in range(5):
        box(-47+i*3,21.5,1.4,2,4,S,0,s*22)
    screw(-32,21,s*22)
group('Selector',(-32,0,21))
parts.extend(frame)
for s in (-1,1):
    for x,z in [(-66,24),(119,23)]:
        rod((x,s*12,z),(x,s*18,z),8,A,12,0)
        rod((x,s*17,z),(x,s*19,z),4.8,S,12)
    for x,z,r in [(-9,18,3),(8,23,3)]:
        rod((x,s*13,z),(x,s*18,z),r,S,10)
    side([(11,28),(45,28),(50,22),(30,24),(14,24),(14,12),(19,9),
          (31,9),(31,5),(17,5),(10,10)],5,A,.7,s*16)
    side([(33,23),(42,23),(45,-14),(39,-15)],4,A,.8,s*18)
# 18 inch barrel, shoulder and gas block
barrel_end = 126 + 18*25.4
tube(126,501,54,10.6,A,16)
muzzle_mount = end_center(tube(501,barrel_end,54,10.6,S,16,.6))
tube(131,164,54,16,A)
tube(406,436,54,14,S)
rod((142,0,68),(420,0,68),2.5,S,8)
tube(564,575,54,12,S)
for x in (514,519,524,561):
    tube(x,x+2,54,11,A)
for s in (-1,1):
    for x in (-66,119):
        screw(x,24,19*s,3.5)
# Separate the two rail runs at the barrel nut.
rail_tops=[]
def rail(first,last,a,b):
    box((a+b)/2,74,b-a,16,7,A,1)
    for i in range(first,last):
        x=-78+i*10.15
        tooth=loft([[(t+d*(.5 if z==83 else 0),y,z) for y,z in
                     [(-8,77),(-10.6,80),(-8,83),(8,83),(10.6,80),(8,77)]]
                    for t,d in [(x,1),(x+5.4,-1)]],A)
        lo,hi=extents(tooth)
        rail_tops.append(((lo.x+hi.x)/2,0,hi.z))
rail(0,21,-79,135)
group('Receiver')
# Octagonal free float shell
def octagon(x,r):
    return [(x,y*r,54+z*r) for y,z in [(-.55,1),(.55,1),(1,.55),(1,-.55),(.55,-1),(-.55,-1),(-1,-.55),(-1,.55)]]
shell=loft([octagon(x,r) for x,r in [(136,21),(502,21),(502,18),(136,18)]],A,loop=True)
side_slots, bottom_slots = [], []
for i in range(8):
    x=168+41*i
    # Alternating swept vents with clipped ends
    outline=[(0,49),(4,47),(26,47),(34,58),(30,61),(8,61)]
    slot=side([(x+(34-u if i%2 else u),z) for u,z in outline],52)
    side_slots.append(extents(slot))
    cut(shell,slot)
    slot=box(x+17,33,29,11,12)
    bottom_slots.append(extents(slot))
    cut(shell,slot)
    for s in (-1,1):
        cut(shell,box(x+17,69,25,18,6,A,0,s*19))
shell_lo, shell_hi = extents(shell)
handguard_mount = end_center(shell)

def web_x(slots, fraction):
    # Keep contacts on solid material between adjacent cutouts.
    target = shell_lo.x + fraction * (shell_hi.x - shell_lo.x)
    centers = [(a[1].x + b[0].x)/2 for a,b in zip(slots, slots[1:])]
    return min(centers, key=lambda x: abs(x-target))

box(149,48,25,45,33,A,2)
for x in [142,155]:
    rod((x,-24,41),(x,24,41),4,S,8,.5)
for s in (-1,1):
    box(319,44,358,2,2,A,0,21*s)
for s in (-1,1):
    socket(495,54,21*s)
    for x in (142,155):
        screw(x,41,24*s)
        screw(x,56,22.5*s)
    for i in range(8):
        x=185+i*41
        cut(shell,box(x,39,24,15,4,A,1,20*s))
rail(21,57,136,502)
group('Handguard')
# Curved magazine with raised longitudinal stiffeners
# Concentric front and rear edges, with radial cross sections.
def sweep(angles,a,b,w,c,m=P):
    loft([[(81+435*(1-cos(t))+u*cos(t),y,(u-435)*sin(t))
           for u,y in section(a,b,w,c)] for t in angles],m)
arc=[-.02]+[i*.04 for i in range(8)]+[.302]
sweep(arc,-40,40,14.1,4)
for u in [-29,-10,10,29]:
    for sign in (-1,1):
        loft([[(81+435*(1-cos(t))+v*cos(t),sign*y,(v-435)*sin(t))
               for v,y in [(u-5,13.8),(u-3,15.6),(u+3,15.6),(u+5,13.8)]]
              for t in arc[3:]],P)
# Cross bands, floor latch and feed lips
for t in [.078,.144,.21,.279]:
    sweep([t-.004,t+.004],-41,41,16,4)
loft([[(81+435*(1-cos(t))+u*cos(t),y,(u-435)*sin(t))
       for u,y in section(-a,a,w,4)]
      for t,a,w in [(.295,41,16),(.299,43,17),(.315,43,17),(.319,41,16)]],A)
for s in (-1,1):
    box(75,10,61,3,7,P,1,s*11)
    box(64,13,39,4,2,S,.5,s*10)
    for i in range(4):
        t=.092+i*.012
        u=1
        z=(u-435)*sin(t)
        x=81+435*(1-cos(t))+u*cos(t)
        rod((x,s*14,z),(x,s*14.6,z),1.6,R,8)
loft([[(81+435*(1-cos(t))+u*cos(t),y,(u-435)*sin(t))
       for u,y in section(-13,13,9,2)] for t in (.318,.324)],P,.45)
group('Magazine',(81.5,0,-20))
# Three lateral windows through a hollow brake
tube(574,584,54,13,A,12)
brake=ring(583,638,54,14,7,S,16)
for x in [586,589,634]:
    ring(x,x+1.4,54,14.4,13,A)
for x in [596,611,626]:
    cut(brake,side([(x-6,48),(x+3,48),(x+6,60),(x-3,60)],36))
muzzle=end_center(ring(637,641,54,13,5,S,16))
group('Muzzle')
for x,name in [(484,'SightFront'),(-56,'SightRear')]:
    box(x,85,32,28,9,A,1.5)
    rod((x,-16,92),(x,16,92),6,S,12,0)
    for s in (-1,1):
        screw(x,92,16*s,4)
        screw(x-10,85,14*s)
    box(x,99,10,14,19,A,1)
    if x>0:
        for s in (-1,1):
            rod((x,s*5,103),(x,s*9,121),3,A,8,.6)
        post = rod((x,0,105),(x,0,116),1.6,S,8,0,.8)
    else:
        peep = ring(x-3,x+3,116,9,3,A)
        rod((x,-13,102),(x,13,102),5,S,10,.6)
    for part in parts:
        for v in part.data.vertices:
            v.co.z = 83 + (v.co.z-83)*.83
    if x > 0:
        lo, hi = extents(post)
        front = (lo + hi) / 2
        front.z = hi.z
    else:
        lo, hi = extents(peep)
        rear = (lo + hi) / 2
    group(name)
box(-90,70,14,67,8,A,2)
for s in [-1,1]:
    box(-86,69,18,14,10,A,2,27*s)
    for i in range(4):
        box(-95+i*4,69,2,2,7,S,0,33*s)
group('ChargingHandle',(-90,0,70))

bpy.ops.object.select_all(action='SELECT')
for o in models:
    mesh=o.data
    bm=bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.triangulate(bm,faces=list(bm.faces))
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()

bpy.ops.object.shade_smooth_by_angle(angle=math.radians(38),keep_sharp_edges=False)
counts = {}
for o in models:
    o.data.calc_loop_triangles()
    counts[o.name]=len(o.data.loop_triangles)

assert sum(counts.values()) < 18000, counts
print('Triangles',counts,sum(counts.values()),flush=True)

# Read the original stamp artwork without touching the source texture.
import numpy as np
import struct, zlib
atlas=bpy.data.images.load(str(D/'textures'/'Longrun.png'))
original=np.empty((1024,1024,4),np.float32)
atlas.pixels.foreach_get(original.ravel())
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
                    # Keep the existing bisect at -7 mm as a UV seam for the selector.
                    if obj.name=='Receiver' and all(abs(me.vertices[k].co.x+.007)<1e-6 for k in e):
                        continue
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
        stamp=None
        if obj.name=='Receiver' and abs(n.y)>.999 and me.materials[face.material_index]==A:
            if abs(abs(p.y)-18)<.01 and size[0]>50:
                stamp='well'
            elif abs(abs(p.y)-14.5)<.01 and min(q.x for q in verts.values())<-32 and size[0]>35:
                stamp='lower'
            elif abs(p.y-17)<.01 and 46<p.z<60 and size[0]>100:
                stamp='caliber'
        border=[e for f in faces for e in f.edge_keys
                if any(j not in group and n.dot(me.polygons[j].normal)<.91 for j in edges[e])]
        yield (obj,faces,dict(zip(verts,xy-low)),origin,u,v,size,stamp,border)

def pack(charts,limit):
    # Sort shelves by height, rotating long strips horizontally.
    for density in np.arange(1.4,.3,-.05):
        rects=[]
        for chart in charts:
            obj,faces,coords,origin,u,v,size,stamp,border=chart
            scale={'lower':4.45,'well':5.1,'caliber':4}.get(stamp,density)
            if not stamp and obj.name=='Receiver' and abs(u.cross(v).y)>.85:
                scale*=1.55
            if obj.name in {'ChargingHandle','SightRear'}:
                scale*=1.85
            w,h=np.ceil(size*scale).astype(int)+3
            rects.append((w,h,scale,chart))
        sky=np.zeros(1024,int)
        packed=[]
        for w,h,scale,chart in sorted(rects,key=lambda r:(-r[1],-r[0])):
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
    ink,contact,dust,soot,oil,detail=np.zeros((6,1024,1024),dtype='f')
    def sat(a):
        return np.clip(a,0,1)
    tone=np.zeros_like(ink)
    flute=np.zeros_like(ink)
    src=original[::-1,:,0]
    def lettering(cx,cz,U,V,k):
        a=U+(X-cx)*k*(-1 if Y.mean()>0 else 1)-.5
        b=V-(Z-cz)*k-.5
        i,j=np.floor(a).astype(int),np.floor(b).astype(int)
        a,b=a-i,b-j
        i,j=i.clip(0,1022),j.clip(0,1022)
        mask=sat((src-.28)/.4)
        return (1-b)*((1-a)*mask[j,i]+a*mask[j,i+1])+b*((1-a)*mask[j+1,i]+a*mask[j+1,i+1])
    slivers=[]
    surfaces=[c for o in models for c in charts(o,slivers)]
    limit=1024-3*math.ceil(len(slivers)/341)
    for index,(obj,f) in enumerate(slivers):
        me=obj.data
        x0,y0=index%341*3,limit+index//341*3
        band[y0:y0+3,x0:x0+3]=[A,S,P,R].index(me.materials[f.material_index])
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
        material=[A,S,P,R].index(me.materials[faces[0].material_index])
        band[sl]=material
        detail[sl]=min(1,.24+.19*scale)
        part=obj.name
        if part=='Magazine':
            material=band[sl]=2
        if material==3 and part!='Grip_Poly':
            continue
        a=(np.arange(w)[None,:]+.5-pad[0])/scale
        b=(np.arange(h)[:,None]+.5-pad[1])/scale
        X,Y,Z=[origin[i]+a*u[i]+b*v[i] for i in range(3)]
        if stamp:
            print('Mark',stamp,scale,X.min(),X.max(),Y.mean(),Z.min(),Z.max(),flush=True)
        if stamp=='well':
            ink[sl]=lettering(82,6,512,632,7)*(abs(Z-6)<10)
        elif stamp=='lower':
            ink[sl]=lettering(-32,21,780 if Y.mean()>0 else 520,856,4.6)*(abs(X+32)<26)
        elif stamp=='caliber':
            ink[sl]=lettering(74,53,840,762,4)*(abs(X-74)<22)
        if part=='Receiver':
            if min(me.vertices[k].co.x for k in coords)>.1259 and Z.mean()<72 and Z.mean()>35:
                # Barrel and gas block are part of Receiver. Ignore UV padding.
                gas=405<X.mean()<437 and np.hypot(Y.mean(),Z.mean()-54)>11
                band[sl]=5 if gas else 4
                if not gas:
                    # Shallow longitudinal flutes between the collars, in tangent space.
                    theta=np.arctan2(Z-54,Y)
                    fade=sat((X-169)/8)*sat((402-X)/8)+sat((X-530)/3)*sat((558-X)/3)
                    flute[sl]=fade*np.maximum(0,np.cos(8*theta))**2
            elif material==0 and X.mean()>-92:
                band[sl]=6
                tone[sl]=np.where(Z>33,2,-4)
            dust[sl]=sat(1-abs(Z-33)/3)
            for cx,cz,r in [(-66,24,8),(119,23,8),(-32,21,6),(-9,18,3),(8,23,3),(19,19,6)]:
                dust[sl]+=sat(1-abs(np.hypot(X-cx,Z-cz)-r)/4)
            oil[sl]=sat(1-np.hypot(X+31,Z-21)/32)
        if part=='Handguard' and material==0:
            band[sl]=6
            oil[sl]=sat(1-abs(X-286)/110)*sat((76-Z)/23)
            inside=sat((21-np.maximum(abs(Y),abs(Z-54)))/3)
            dust[sl]=.95*inside+.7*sat(1-abs(X-138)/5)
        if part=='Grip_Poly':
            oil[sl]=sat(1-abs(Z+51)/56)
        if part=='Bolt':
            band[sl]=7
        if part in {'Receiver','Bolt'}:
            soot[sl]=(Y<0)*sat(1-np.hypot(np.maximum(abs(X-54)-40,0),Z-54)/24)
        if part=='Muzzle':
            band[sl]=5
            soot[sl]=sat((X-582)/39+.6*sat((14-np.hypot(Y,Z-54))/5)+.28*sat(1-abs(Z-54)/9))
        if band[sl][0,0]!=4:
            dist=np.full((h,w),1000.)
            for i,j in border:
                x0,y0=coords[i]
                dx,dy=coords[j]-coords[i]
                q=sat(((a-x0)*dx+(b-y0)*dy)/max(dx*dx+dy*dy,1e-12))
                dist=np.minimum(dist,np.hypot(a-x0-q*dx,b-y0-q*dy))
            strength=.46
            if part in {'Receiver','Handguard'}:
                strength=np.where(Z>79,.82,np.where(Z>75,.33,.52))
                dust[sl]+=sat(1-abs(Z-77)/2)*.75
                if part=='Receiver':
                    strength=np.where((X>30)&(Z<-8)|((Z<4)&(X<30))|(abs(Y)>18.5),.86,strength)
                    strength*=1-.88*((X>30)&(abs(Z-21)<2))
                    rim=np.maximum(abs(X-54)-47,abs(Z-53)-9)
                    contact[sl]+=.7*sat(1-abs(rim)/2)*(Y<-14)
            elif part in {'ChargingHandle','BoltCatch','Selector','MagRelease'}:
                strength=.84
            elif part=='Magazine':
                strength=np.where(Z>-25,.95,.55)
            contact[sl]+=strength*sat(1-dist/max(1.13,1.31/scale))
    rng=np.random.default_rng(308)
    y,x=np.indices((1024,1024),dtype='f')
    def noise(s):
        grid=rng.standard_normal((1024//s+2,)*2,dtype='f')
        i,j=(y/s).astype(int),(x/s).astype(int)
        a,b=y/s-i,x/s-j
        return ((1-a)*((1-b)*grid[i,j]+b*grid[i,j+1])+a*((1-b)*grid[i+1,j]+b*grid[i+1,j+1])).astype('f')
    grain,small,patch,cloud=[noise(s) for s in (1,3,11,39)]
    def layer(*values):
        return np.array(values,dtype='f')[band]
    # Black anodising, steel, nylon, rubber, nitride, phosphate, FDE, carrier.
    base=layer([43,44,46],[55,56,56],[39,39,38],[24,24,23],[29,31,34],
               [64,66,61],[139,122,92],[168,170,166])
    base+=tone[...,None]
    rough=layer(.46,.35,.64,.84,.32,.54,.49,.28)
    metallic=layer(.68,.84,.01,0,.81,.76,.045,.93)
    polymer=(band==2)|(band==3)
    paint=band==6
    variation=.32*small+.45*patch+.39*cloud
    base+=(grain*np.where(polymer,5,2.4)+variation*5)[...,None]
    rough+=.023*grain+.045*variation
    height=(grain*np.where(polymer,.16,.026)+small*.012)*detail
    polish=contact*sat(.63+.5*patch+.34*small+.22*grain)
    chips=sat((polish-.28)*3+.27*grain)*sat(contact*3)
    exposed=paint*chips
    base+=(np.array([37,38,40])-base)*exposed[...,None]
    bare=sat((polish-.68)*4+.18*grain)*chips
    abrasion=np.where(paint,bare,polish*.41+chips*.53)
    base+=(abrasion*np.where(polymer,45,132))[...,None]
    metallic+=(1-metallic)*sat(exposed*.67+abrasion)*(~polymer)
    rough-=polish*.14+bare*.063
    height-=chips*.085
    dust=sat(dust)*sat(.65+.25*small+.18*grain+.21*patch)
    soot*=sat(.81+.24*patch+.14*small)*(1-.45*polish)
    base+=dust[...,None]*[28,22,15]
    base*=1-.72*soot[...,None]
    base+=soot[...,None]*[5,2,0]
    rough+=dust*.14+soot*.31
    metallic*=1-.48*dust-.88*soot
    rough-=oil*sat(.77+.21*patch+.14*small)*.18
    height*=1-.42*oil
    height-=ink*.47+flute*.29
    base-=flute[...,None]*8
    base+=(np.array([213,209,196])-base)*ink[...,None]
    rough+=ink*.09
    metallic*=1-.78*ink
    dy,dx=np.gradient(height)
    n=np.stack([-dx,-dy,np.ones_like(x)],axis=2)
    n/=np.linalg.norm(n,axis=2,keepdims=True)
    maps={}
    for key,data in [('BaseColor',base/255),('Normal',n*.5+.5),('Roughness',np.clip(rough,.16,.96)),('Metalness',metallic)]:
        file=out/f'{name}_{key}.png'
        png(file,data)
        maps[key]=file.relative_to(D).as_posix()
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

main=material('Longrun')
manifest={}
for obj in models:
    mat,manifest[obj.name]=main
    obj.data.materials.clear()
    obj.data.materials.append(mat)
(D/'pbr.json').write_text(json.dumps(manifest,indent=2)+'\n')

bpy.ops.object.select_all(action='SELECT')
assert sum(counts.values())<18000 and len(models)<=20,counts
def write_rig():
    depsgraph = bpy.context.evaluated_depsgraph_get()
    evaluated = [obj.evaluated_get(depsgraph) for obj in models]
    low, high = bounds(obj.matrix_world @ v.co for obj in evaluated for v in obj.data.vertices)
    points_mm = {
        'Port': (54,-17,53),
        'MagWell': (81.5,0,-20),
        'RearAperture': rear,
        'FrontPost': front,
        'Muzzle': muzzle,
        'PistolGrip': (palm_lo + palm_hi) / 2,
        'Handguard': (web_x(bottom_slots, .60), 0, shell_lo.z),
        'Trigger': trigger,
        'Mount_optic': min(rail_tops, key=lambda p: abs(p[0])),
        'Mount_muzzle': muzzle_mount,
        'Mount_grip': (web_x(bottom_slots, .75), 0, shell_lo.z),
        'Mount_stock': stock_mount,
        'Mount_handguard': handguard_mount,
        'Mount_tactical': (web_x(side_slots, .75), shell_lo.y, handguard_mount.z),
    }

    def rounded(coords):
        return [round(c, 4) or 0.0 for c in coords]

    points = {name: rounded(c * MM for c in xyz) for name, xyz in points_mm.items()}
    rig = {
        'units': 'meters',
        'axes': {'forward': '+X', 'up': '+Z', 'left': '+Y'},
        'fbx_studs_per_meter': STUDS_PER_METER,
        'bboxMin': list(low), 'bboxMax': list(high),
        'bbox_min': list(low), 'bbox_max': list(high),
        'groups': {'Stock_Poly':'stock','Handguard':'handguard','Muzzle':'muzzleDevice'},
        'points': points,
    }
    return rig


bpy.ops.export_scene.fbx(filepath=str(D/'sr308_longrun.fbx'),use_selection=True,
    global_scale=STUDS_PER_METER,apply_unit_scale=False,bake_space_transform=True,
    axis_forward='-Z',axis_up='Y',use_triangles=True,path_mode='COPY',embed_textures=True,bake_anim=False,add_leaf_bones=False)

# Read the serialized FBX doubles, including the per-part translation.
from io_scene_fbx import parse_fbx
def children(node,key):
    return [e for e in node.elems if e.id==key]

def exported_bounds():
    root,_=parse_fbx.parse(str(D/'sr308_longrun.fbx'))
    objects=children(root,b'Objects')[0]
    videos=children(objects,b'Video')
    assert len(videos)==4 and all(children(v,b'Content') for v in videos)
    def name(o):
        return o.props[1].split(b'\0')[0].decode()
    translations={}
    for model in children(objects,b'Model'):
        props={p.props[0]:np.array(p.props[-3:]) for p in children(children(model,b'Properties70')[0],b'P')}
        translations[name(model)]=props.get(b'Lcl Translation',np.zeros(3))
        assert np.allclose(props.get(b'Lcl Rotation',0),0)
        assert np.allclose(props.get(b'Lcl Scaling',1),1)
    assert set(translations)==set(counts)
    ids={m.props[0]:name(m) for m in children(objects,b'Model')}
    links={c.props[1]:ids[c.props[2]] for c in children(children(root,b'Connections')[0],b'C')
           if c.props[0]==b'OO' and c.props[2] in ids}
    clouds=[]
    for geo in children(objects,b'Geometry'):
        assert len(children(geo,b'LayerElementUV'))==1
        idx=np.array(children(geo,b'PolygonVertexIndex')[0].props[0]).reshape(-1,3)
        assert len(idx)==counts[links[geo.props[0]]] and (idx[:,2]<0).all()
        verts=np.array(children(geo,b'Vertices')[0].props[0]).reshape(-1,3)
        xyz=(verts+translations[links[geo.props[0]]])[:,[0,2,1]]*[1,-1,1]/(100*STUDS_PER_METER)
        clouds.append(xyz)
    data=np.concatenate(clouds)
    return data.min(0).tolist(),data.max(0).tolist()

low,high=exported_bounds()
print('FBX bounds',low,high,flush=True)
rig_path=D/'rig.json'
rig=write_rig()
assert np.allclose([low,high],[rig['bboxMin'],rig['bboxMax']],rtol=0,atol=1e-7)
saved=json.loads(rig_path.read_text())
for key in ('points','groups','axes','fbx_studs_per_meter'):
    assert saved[key]==rig[key],key
assert saved['bboxMin']==saved['bbox_min']==low
assert saved['bboxMax']==saved['bbox_max']==high

# Check the actual serialized geometry with the Blender FBX importer.
origins={o.name:o.location.copy() for o in models}
bpy.ops.object.select_all(action='DESELECT')
bpy.ops.import_scene.fbx(filepath=str(D/'sr308_longrun.fbx'),global_scale=1/STUDS_PER_METER,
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
        assert all(0<=q<=1 for p in (a,b,c) for q in p)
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
assert np.allclose([lo,hi],[low,high],atol=1e-6,rtol=0)
bpy.ops.object.delete()
scene.render.engine='CYCLES'
scene.cycles.samples=6
scene.cycles.use_denoising=True
scene.render.resolution_x=2400
scene.render.resolution_y=1100
scene.render.resolution_percentage=80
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
for pos,power,size in [((.2,-.55,.8),10,.75),((-.5,-.4,-.23),3,.55),((.3,.4,.45),10,.55)]:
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
    ('fp_view',(-.436,-.109,.142),(-.055,0,.062),.93),
    ('closeup',(0,2,0),(.022,0,.036),.31),
    ('preview_left',(0,2,0),(.124,0,-.025),1.14),
    ('preview_34',( .81,-1.26,.42),(.21,0,.006),.93)]:
    center=Vector(center)
    cam.location=center+Vector(pos)
    aim(cam,center)
    cam.data.type='PERSP' if view in {'preview_34','fp_view'} else 'ORTHO'
    cam.data.ortho_scale=width
    cam.data.clip_start=.01
    cam.data.lens=43 if view=="fp_view" else 55
    scene.render.resolution_y=1320 if view=='closeup' else (1350 if view=='fp_view' else 1100)
    scene.render.filepath=str(reviews/(view+'.png'))
    bpy.ops.render.render(write_still=True)
