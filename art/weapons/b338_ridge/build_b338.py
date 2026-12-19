"""Greyline B338 Ridge. Run with Blender 5.x -b -P build_b338.py."""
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
        v.co = (v.co - Vector(pivot)) * MM
    o.location = Vector(pivot) * MM
    o.data.update()
    models.append(o)

def section(a,b,w,c):
    return [(a+c,-w),(b-c,-w),(b,c-w),(b,w-c),(b-c,w),(a+c,w),(a,w-c),(a,c-w)]
R = finish('Rubber', (.018,.020,.022), 0,.86)


import numpy as np
Ink = finish('Inlay',(.04,.04,.04),.45,.54)
def pin(x,z,w,r):
    # Turned seat, bright rim and recessed drive
    for d in (-1,1):
        loft([[(x+k*r*cos(i*pi/4),d*(w+h),z+k*r*sin(i*pi/4)) for i in range(8)]
              for h,k in [(-3,1),(-.5,1),(0,.88),(0,.49),(-.6,.46)]],S,loop=True)
        rod((x,d*(w-.8),z),(x,d*(w-.12),z),r*.46,R,6)

def socket(x,z,w):
    for d in (-1,1):
        loft([[(x+r*cos(i*pi/8),d*(w+h),z+r*sin(i*pi/8)) for i in range(16)]
              for h,r in [(-2,8),(1,8),(2,7),(2,5.6),(1,5),(0,5)]],S,loop=True)
        rod((x,d*(w-.5),z),(x,d*(w+.25),z),5,R,16)

def stamp(x,z,y,width,height,row):
    # Facing outwards on either side. Each inscription occupies its own atlas row.
    d = 1 if y < 0 else -1
    o=solid([(x+d*u*width,y,z+v*height) for u,v in
             [(-.5,-.5),(.5,-.5),(.5,.5),(-.5,.5)]],[(0,1,2,3)],Ink)
    uv=o.data.uv_layers.new(name='UVMap')
    for loop in o.data.loops:
        u,v=[(0,0),(1,0),(1,1),(0,1)][loop.vertex_index]
        uv.data[loop.index].uv=(u*.98+.01,1-(row*128+126-v*124)/1024)


# Extended hinge and forked stock. Sloping lower beam doubles as a bag rider.
stock_mount=Vector((-101,0,37))
rod((-101,10,14),(-101,10,61),9,S,12,1)
box(-107,36,14,39,19,A,1)
pin(-105,36,21,6)
side([(-322,48),(-116,55),(-109,49),(-109,19),(-143,11),
      (-179,22),(-316,23)],26,A,2)
side([(-311,26),(-283,26),(-270,-4),(-179,13),(-159,20),(-147,14),
      (-169,0),(-274,-20),(-290,-32),(-318,-27)],20,A,1.8)
# Heel pillar, length spacers, recoil pad
side([(-351,64),(-332,65),(-312,43),(-306,8),(-317,-34),(-347,-41)],30,P,2)
for z in (38,-17):
    rod((-348,0,z),(-307,0,z),7,S)
for x in (-352,-347):
    box(x,12,5,32,103,A,.7)
side([(-375,59),(-368,68),(-354,65),(-353,-41),(-369,-44),
      (-375,-37),(-371,3),(-371,23)],36,R,2)
for i in range(10):
    z=-32+i*10
    box(-372-abs(z-12)*.069,z,3,31,4,R)
# Rear support foot and clamp
side([(-307,19),(-282,15),(-286,-18),(-295,-45),(-311,-44),(-312,-24)],24,P,3)
rod((-303,0,-42),(-303,0,-54),8,S)
rod((-303,0,-51),(-303,0,-60),13,R,16,1)
for x,z,w in [(-327,32,17),(-329,-19,17),(-299,-16,14),(-133,32,15)]:
    pin(x,z,w,5)
for x in (-276,-207):
    rod((x,0,42),(x,0,70),6,S)
    pin(x,37,16,7)
    box(x,58,18,19,9,A,1)
loft([[(x,y*k,66+z*k) for y,z in [(-21,-10),(-21,6),(-16,13),(-9,16),
       (9,16),(16,13),(21,6),(21,-10),(17,-13),(-17,-13)]]
      for x,k in [(-310,.65),(-298,1),(-192,1),(-168,.52)]],P)
for s in (-1,1):
    side([(-265,42),(-220,43),(-226,33),(-260,32)],2,S,.6,s*13)
    side([(-157,44),(-123,45),(-124,39),(-151,37)],2,P,.6,s*13)
socket(-177,35,13)
for i in range(7):
    box(-217+i*5,59,2,42.4,6,P)
for d in (-1,1):
    for i in range(9):
        box(-363,50-9*i,12,1,3,R,0,18*d)
    side([(-314,17),(-283,16),(-292,-9),(-310,-10)],2,S,.6,12*d)
group('Stock_Poly')
box(-89,37,24,32,44,A,2)
# Bedding, magazine surround and shroud
bed=side([(-84,50),(-53,42),(169,42),(190,34),(190,15),(149,5),
      (136,-9),(38,-12),(25,10),(-21,10),(-50,2),(-84,17)],36,A,2)
cut(bed,box(87.5,-3,95,32,28))
for d in (-1,1):
    box(87.5,-10,98,4,6,A,.8,d*18)
    box(87.5,6,78,2,20,A,1,d*18)
    stamp(87.5,6,d*19.03,72,12,0)
    stamp(89,27,d*19.54,51,9,1)
    box(152,54,23,3,14,S,.6,d*20)
    stamp(152,54,d*21.53,21,8,2)
    box(-41,31,34,2,16,A,.6,d*20)
    stamp(-41,31,d*21.04,32,13,3 if d<0 else 4)
side([(-81,23),(-34,19),(-23,2),(-34,-9),(-63,-5)],30,P,2)

action=tube(-39,164,54,20,A,20)
cut(action,side([(14,49),(21,44),(114,44),(122,53),(122,72),(14,72)],31,A,0,-15))
cut(action,tube(-45,130,54,14.4,A,20))
cut(action,box(-26,54,27,30,22,A,0,-15))
tube(143,171,54,21,S,16,1)
for s in (-1,1):
    side([(-78,35),(-55,39),(12,37),(21,26),(-46,24),(-73,27)],3,A,1,s*18)
    side([(34,34),(145,34),(137,23),(44,21)],3,P,1,s*18)
    side([(33,16),(40,20),(46,-9),(40,-13)],4,A,.7,s*18)
    side([(129,17),(143,19),(136,-10),(128,-11)],4,A,.8,s*18)

for x,z in [(-57,25),(-11,19),(25,21),(155,25)]:
    pin(x,z,21,4.4)
pin(33,8,20,3.7)
pin(4,13,19,3)
frame=parts[:]
parts.clear()
side([(29,11),(37,10),(39,-18),(35,-30),(29,-30),(32,-17)],11,S,.8)
box(32,-28,8,19,7,S,1)
for i in range(4):
    box(28,-30+i*1.5,1.4,17,.8,A)
group('MagRelease',(33,0,8))
for d in (-1,1):
    rod((-41,d*20,30),(-41,d*24,30),5,S,16)
    side([(-44,32),(-40,34),(-29,21),(-29,17),(-35,17)],4,S,.8,d*23)
    for i in range(4):
        box(-33-i,18+i*1.6,6,1,1,A,0,d*25)
group('Selector',(-41,0,30))
# Near-vertical palm swell and heel
palm_panels=[]
side([(-65,8),(-20,11),(-24,-8),(-32,-22),(-37,-92),(-44,-104),
      (-80,-100),(-77,-77),(-70,-39),(-72,-19)],36,P,5,seg=3)
side([(-80,-94),(-38,-97),(-39,-106),(-84,-102)],37,R,2)
for s in (-1,1):
    palm_panels.append(side([(-63,-17),(-41,-22),(-45,-90),(-70,-86)],3,R,1,s*18))
    for i in range(4):
        x,z=-53-i*1.2,-28-i*16
        side([(x-9,z+2),(x+9,z-2),(x+9,z-4),(x-9,z)],1.6,P,0,s*19.5)
palm_lo, palm_hi = bounds(v.co for panel in palm_panels for v in panel.data.vertices)
pin(-55,-81,20,3.5)
group('Grip_Poly')
parts.extend(frame)
side([(-32,10),(-20,10),(-16,-9),(-11,-15),(16,-16),(24,-12),
      (28,11),(39,12),(37,-17),(20,-23),(-15,-22),(-23,-16)],16,A,1.6)
for i in range(5):
    box(-8+i*5,-22.3,2,14,1.5,S)
frame=parts[:]
parts.clear()
trigger_profile = [(0,14),(9,14),(4,2),(4,-5),(11,-12),(6,-12),(-2,-6),(-3,1)]
side(trigger_profile,6,S,1)
# Straight finger contact between the upper slope and the curved shoe.
trigger = sum((Vector((x,0,z)) for x,z in trigger_profile[2:4]), Vector()) / 2
for i in range(3):
    box(4,-1.5,1,1,7,A,0,(i-1)*1.6)
group('Trigger',(4,0,13))
# Heavy contour with eight scalloped longitudinal channels
tube(160,239,54,16,S,20,1)
def flutes(x,r,depth):
    return [(x,(r-depth*d)*cos(a),54+(r-depth*d)*sin(a))
            for i in range(8) for t,d in [(0,0),(.25,0),(.36,.8),(.55,1),(.74,.8),(.85,0)]
            for a in [(i+t)*pi/4]]
loft([flutes(*row) for row in [(234,15,0),(255,14.7,1.8),(744,12.6,1.6),(754,12.5,0)]],S)
muzzle_mount=end_center(tube(753,785,54,12.5,S,24,.6))
tube(772,779,54,13,A,20)
for x in (191,199,207,757,762,767):
    tube(x,x+2,54,16.3 if x<240 else 12.8,A,20)
group('Barrel')
parts.extend(frame)
# Free float octagon with chamfered ports
def shell_row(x,r):
    return [(x,y*r,54+z*r) for y,z in [(-.56,1),(.56,1),(1,.56),(1,-.56),(.56,-1),(-.56,-1),(-1,-.56),(-1,.56)]]
shell=loft([shell_row(x,r) for x,r in [(166,25),(529,25),(532,24),(532,21),(166,21)]],A,loop=True)
side_slots,bottom_slots=[],[]
for i in range(8):
    x=199+41*i
    slot=side([(x,51),(x+3,48),(x+30,48),(x+33,51),(x+33,57),
               (x+30,60),(x+3,60),(x,57)],60)
    side_slots.append(extents(slot))
    cut(shell,slot)
    slot=box(x+16,29,30,11,16)
    bottom_slots.append(extents(slot))
    cut(shell,slot)
    cut(shell,box(x+16,72,25,60,5))
shell_lo,shell_hi=extents(shell)
handguard_mount=end_center(shell)
socket(515,54,25)
for i in range(8):
    x=215+41*i
    cut(shell,box(x,78,21,9,10,A,1))
box(177,41,33,53,43,A,2)
for x in (169,184):
    pin(x,32,28,4)
for s in (-1,1):
    box(359,43,331,2,2,S,0,s*25)
def web_x(slots, fraction):
    # Keep contacts on solid material between adjacent cutouts.
    target = shell_lo.x + fraction * (shell_hi.x - shell_lo.x)
    centers = [(a[1].x + b[0].x)/2 for a,b in zip(slots, slots[1:])]
    return min(centers, key=lambda x: abs(x-target))

# Rail dovetails
box(55,75,211,16,9,A,1)
rail_tops = []
for i in range(21):
    x=-49+i*10.15
    tooth = loft([[(t,y,z) for y,z in [(-8,79),(-10.6,82),(-8,85),(8,85),(10.6,82),(8,79)]] for t in (x,x+5.4)])
    lo, hi = extents(tooth)
    rail_tops.append(((lo.x+hi.x)/2, 0, hi.z))
rear,front=[Vector(p)+Vector((0,0,40)) for p in (rail_tops[0],rail_tops[-1])]
group('Receiver')
# Short detachable box with pressed ribs
loft([[(x,y,z) for x,y in section(a,b,w,4)]
      for z,a,b,w in [(0,41,134,15),(-17,41,134,15),(-66,43,131,15),(-70,46,129,14)]],P)
for s in (-1,1):
    for x in (51,70,100,119):
        side([(x-4,-16),(x+4,-16),(x+4,-57),(x,-62),(x-4,-57)],3,P,1,s*15)
loft([[(x,y,z) for x,y in section(a,b,w,4)]
      for z,a,b,w in [(-65,42,132,16),(-67,40,134,18),(-74,40,134,18),(-76,42,132,16)]],A)
for d in (-1,1):
    box(85,-37,18,2,32,P,.9,d*15)
    stamp(85,-37,d*16.03,15,14,5)
    for i in range(7):
        box(52+i*11,-70,6,1,4,P,0,d*18)
group('Magazine',(87.5,0,0))
# Three swept through-windows and recessed bore
tube(779,799,54,16,A,16,1)
brake=loft([shell_row(x,r) for x,r in [(794,16),(800,20),(872,20),(875,17)]],S)
cut(brake,tube(790,880,54,6,S,16))
for x in (802,825,848):
    cut(brake,side([(x,64),(x+3,66),(x+17,66),(x+20,63),(x+16,44),
                    (x+13,42),(x+1,42),(x-2,45)],50))
for x in (810,833,856):
    cut(brake,rod((x,0,63),(x,0,80),4,A,12))
muzzle=end_center(brake)
group('Muzzle')
for (x,y,z),name in [(rail_tops[-1],'SightFront'),(rail_tops[0],'SightRear')]:
    box(x,z+1,13,24,7,A,1)
    pin(x,z,13,2.7)
    group(name)
tube(-74,-30,54,15,S,16,1)
tube(-65,-57,54,16,A)
tube(-35,124,54,14,S,24,.6)
for x in (20,105,113):
    ring(x,x+1.6,54,14.18,13,A,16)
for i in range(10):
    t=i*pi/5
    rod((32,13.3*cos(t),54+13.3*sin(t)),(99,13.3*cos(t),54+13.3*sin(t)),1.2,A,8)
group('Bolt',(-24,0,54))
# Swept right-side lever with a tapered, banded knob
rod((-24,-10,54),(-24,-28,54),10,S,14,1)
rod((-24,-25,54),(-42,-58,11),7,S,12,.6,5)
axis=Vector((-.25,-.58,-.78)).normalized()
root=Vector((-42,-58,11))
for a,b,r,t,m in [(-6,2,7,12,A),(2,19,12,14,P),(19,25,14,10,A)]:
    rod(root+a*axis,root+b*axis,r,m,12,.5,t)
for i in (5,10,15):
    rod(root+i*axis,root+(i+2)*axis,12.6+i*.12,R,16)
group('BoltHandle',(-24,0,54))

bpy.ops.object.select_all(action='SELECT')
bpy.ops.object.shade_smooth_by_angle(angle=math.radians(38),keep_sharp_edges=False)
counts={}
for obj in models:
    me=obj.data
    while me.uv_layers:
        me.uv_layers.remove(me.uv_layers[0])
    bm=bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.triangulate(bm,faces=list(bm.faces))
    bm.to_mesh(me)
    bm.free()
    me.update()
    counts[obj.name]=len(me.polygons)
assert sum(counts.values())==16760,counts

import struct, zlib
atlas=bpy.data.images.load(str(D/'textures'/'Inlay.png'))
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
        stamp=me.materials[face.material_index]==Ink
        border=[e for f in faces for e in f.edge_keys
                if any(j not in group and n.dot(me.polygons[j].normal)<.91 for j in edges[e])]
        yield (obj,faces,dict(zip(verts,xy-low)),origin,u,v,size,stamp,border)

def pack(charts,limit):
    # Sort shelves by height, rotating long strips horizontally.
    for density in np.arange(1.4,.3,-.05):
        rects=[]
        for chart in charts:
            obj,faces,coords,origin,u,v,size,stamp,border=chart
            scale=5.6 if stamp else density
            if not stamp and obj.name=='Receiver' and abs(u.cross(v).y)>.85:
                scale*=1.24
            w,h=np.ceil(size*scale).astype(int)+2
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
    shape=(1024,1024)
    band=np.zeros(shape,int)
    ink,contact,dust,soot,oil,cycle=np.zeros((6,*shape),dtype='f')
    flakes=np.zeros(shape,dtype='f')
    def sat(a):
        return np.clip(a,0,1)
    src=sat((original[::-1,:,0]-.21)/.52)

    slivers=[]
    surfaces=[c for o in models for c in charts(o,slivers)]
    limit=1024-3*math.ceil(len(slivers)/341)
    for index,(obj,f) in enumerate(slivers):
        me=obj.data
        x0,y0=index%341*3,limit+index//341*3
        band[y0:y0+3,x0:x0+3]=[A,S,P,R,Ink].index(me.materials[f.material_index])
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
        material=[A,S,P,R,Ink].index(me.materials[faces[0].material_index])
        a=(np.arange(w)[None,:]+.5-pad[0])/scale
        b=(np.arange(h)[:,None]+.5-pad[1])/scale
        X,Y,Z=[origin[i]+a*u[i]+b*v[i] for i in range(3)]
        part=obj.name
        # Paint, nitride, nylon, rubber, polished steel, barrel, anodising.
        kind=material
        if part=='Receiver':
            if material==0 and 41<Z.mean() and -40<X.mean()<165:
                kind=6 if Z.mean()>74 else 1
            if material==2 and X.mean()>30:
                kind=0
            if X.mean()>190:
                inside=np.maximum(abs(Y),abs(Z-54))
                dust[sl]=sat((25-inside)/4)*.85+.45*sat(1-abs(Z-43)/3)
                oil[sl]=sat(1-abs(X-304)/99)
            else:
                dust[sl]=.6*sat(1-abs(Z-42)/3)+.55*sat(1-abs(Z-79)/2)
                for cx,cz in [(-57,25),(-11,19),(25,21),(155,25),(169,32),(184,32)]:
                    dust[sl]+=.85*sat(1-abs(np.hypot(X-cx,Z-cz)-4.5)/3)
            soot[sl]=(Y<0)*sat(1-np.hypot(np.maximum(abs(X-68)-43,0),Z-54)/20)
        elif part=='Stock_Poly':
            if material==2 and Z.mean()>51 and X.mean()>-320:
                kind=0
                oil[sl]=sat(1-abs(X+242)/80)
            dust[sl]=.65*sat(1-abs(Z-51)/6)
        elif part=='Barrel':
            kind=5
        elif part=='Muzzle':
            kind=5
            soot[sl]=sat((X-788)/35+.55*sat((19-abs(Y))/7))
        elif part=='Bolt':
            kind=4 if X.mean()>-36 and material==1 else 1
            cycle[sl]=np.sin(74*np.arctan2(Y,Z-54)+.016*X)+.6*np.sin(29*Z+.05*X)
            soot[sl]=.8*sat((X-85)/38)+.33*sat(1-abs(X-18)/13)
        elif part=='BoltHandle':
            kind=1 if material==0 else material
            oil[sl]=sat((-Y-28)/25)
        elif part=='Grip_Poly':
            oil[sl]=sat(1-abs(Z+48)/60)
        elif part.startswith('Sight'):
            kind=6
        elif part=='Magazine':
            dust[sl]=.68*sat(1-abs(Z+65)/4)
            if material==0:
                kind=6
        else:
            kind=1
            oil[sl]=.65
        if stamp:
            cx,cz,W,H,row,kind=min([(87.5,6,72,12,0,0),(89,27,51,9,1,0),
                (152,54,21,8,2,1),(-41,31,32,13,3+int(Y.mean()>0),0),
                (85,-37,15,14,5,2)],key=lambda r:abs(r[0]-X.mean())+abs(r[1]-Z.mean()))
            i=(.5-np.sign(Y)*(X-cx)/W*.98)*1024-.5
            j=row*128+63.5-(Z-cz)*124/H
            i,j=i.clip(0,1022),j.clip(row*128,row*128+126)
            l,t=i.astype(int),j.astype(int)
            dx,dy=i-l,j-t
            ink[sl]=(1-dy)*((1-dx)*src[t,l]+dx*src[t,l+1])+dy*((1-dx)*src[t+1,l]+dx*src[t+1,l+1])
        band[sl]=kind
        if not stamp and part!='Barrel':

            dist=np.full((h,w),1000.)
            for i,j in border:
                x0,y0=coords[i]
                dx,dy=coords[j]-coords[i]
                q=sat(((a-x0)*dx+(b-y0)*dy)/max(dx*dx+dy*dy,1e-12))
                dist=np.minimum(dist,np.hypot(a-x0-q*dx,b-y0-q*dy))
            pressure=[.80,.52,.57,.32,.18,.38,.72][kind]
            if part=='Receiver':
                pressure=np.where(Z<0,1.08,pressure)
            if part=='BoltHandle':
                pressure=.93 if kind==1 else .45
            contact[sl]=pressure*sat(1-dist/2.1)
            if kind==0:
                # Broken paint follows physical distances even on stretched UV charts.
                exposed=(Z<4) | (part=='Stock_Poly')
                for pitch,radius in [(6,1.35),(19,3.3)]:
                    cells=np.stack((X,Y,Z),axis=-1)/pitch+.37
                    key=np.floor(cells) @ [37.17,79.31,113.53]
                    jitter=np.mod(np.sin(key[...,None]+[0,2,4])*43758.5,1)
                    r=np.linalg.norm(cells%1-.2-.6*jitter,axis=-1)*pitch
                    # Skip some cells to leave stretches of uninterrupted paint.
                    size=radius*(.69+.45*exposed+.36*np.sin(key))
                    size*=np.mod(np.sin(key+7)*31941.7,1)>.25
                    flakes[sl]=np.maximum(flakes[sl],size-np.maximum(r,dist*.95))
    rng=np.random.default_rng(338)
    def noise(step):
        y,x=np.indices(shape)/step
        r=rng.standard_normal((1024//step+2,)*2)
        i,j=x.astype(int),y.astype(int)
        x,y=x-i,y-j
        return (1-y)*((1-x)*r[j,i]+x*r[j,i+1])+y*((1-x)*r[j+1,i]+x*r[j+1,i+1])
    grain,chip,patch,bloom=[noise(s) for s in (1,3,9,29)]
    def palette(values):
        return np.array(values,dtype=float)[band]
    color=palette([[74,82,69],[35,37,40],[43,45,46],[31,32,33],[188,192,194],[30,32,34],[39,40,43]])
    rough=palette([.59,.38,.62,.77,.24,.56,.47])
    metal=palette([.07,.72,0,0,.98,.69,.65])
    wear=sat((contact*(1+.69*patch+.48*chip+.34*grain)-.66)*3.3)
    paint=band==0
    wear[paint]=sat((flakes[paint]+.26*grain[paint]+.18*chip[paint])*2.4)*(flakes[paint]>0)
    poly=(band==2)|(band==3)
    grime=sat(dust*(.54+.28*chip+.21*grain))
    carbon=sat(soot*(.84+.13*bloom+.18*chip+.08*grain))
    def blend(base,layer,mask):
        if base.ndim==3:
            mask=mask[:,:,None]
        return base+(layer-base)*mask
    color+=((2+poly*2)*grain+2*patch+3*bloom+cycle*14-oil*4)[:,:,None]
    color[paint]+=contact[paint,None]*5
    color=blend(color,palette([[191,193,189],[150,152,152],[91,92,91],[66,67,65],[211,213,215],[108,109,108],[177,180,181]]),wear)
    color=blend(blend(color,[111,98,79],grime),[23,19,16],carbon)
    color=blend(color,[180,181,173],ink)
    metal=blend(metal,(~poly)*.93,wear)*(1-grime)*(1-carbon)*(1-ink)
    rough=sat(rough+.029*grain+.028*patch+.032*bloom-.12*oil-.12*wear+.23*grime+.24*carbon+.04*cycle)
    height=grain*palette([.045,.012,.06,.085,.008,.025,.02])+.014*chip-.31*ink-.095*wear+.022*cycle
    dy,dx=np.gradient(height)
    normal=np.stack([-dx,-dy,np.ones(shape)],axis=-1)
    normal=.5+.5*normal/np.linalg.norm(normal,axis=-1,keepdims=True)
    maps={}
    for key,data in dict(BaseColor=color/255,Normal=normal,Roughness=rough,Metalness=metal).items():
        path=out/f'{name}_{key}.png'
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
main=material('Ridge')
manifest={}
for obj in models:
    mat,manifest[obj.name]=main
    obj.data.materials.clear()
    obj.data.materials.append(mat)
(D/'pbr.json').write_text(json.dumps(manifest,indent=2)+'\n')

bpy.ops.object.select_all(action='SELECT')
assert sum(counts.values())<18000 and len(models)<=20,counts
bpy.ops.export_scene.fbx(filepath=str(D/'b338_ridge.fbx'),use_selection=True,
    global_scale=STUDS_PER_METER,apply_unit_scale=False,bake_space_transform=True,
    axis_forward='-Z',axis_up='Y',use_triangles=True,path_mode='COPY',embed_textures=True,bake_anim=False,add_leaf_bones=False)

# Check the actual serialized geometry with the Blender FBX importer.
origins={o.name:o.location.copy() for o in models}
bpy.ops.object.select_all(action='DESELECT')
bpy.ops.wm.fbx_import(filepath=str(D/'b338_ridge.fbx'),global_scale=1/STUDS_PER_METER)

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
    assert rig[key]==rig[old]==list(value),(key,rig[key],list(value))
bpy.ops.object.delete()
scene.render.engine='CYCLES'
scene.cycles.samples=8
scene.cycles.use_denoising=True
scene.render.resolution_x=1800
scene.render.resolution_y=790
scene.render.resolution_percentage=100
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
reviews=D/'previews_pbr_v2'
reviews.mkdir(exist_ok=True)
for view,pos,center,width in [
    ('fp_view',(-.406,-.145,.128),(.012,0,.053),.93),
    ('closeup',(0,2,0),(.047,0,.024),.285),
    ('preview_34',(.84,-1.45,.49),(.35,0,.045),.93)]:
    center=Vector(center)
    cam.location=center+Vector(pos)
    aim(cam,center)
    cam.data.type='PERSP' if view in {'preview_34','fp_view'} else 'ORTHO'
    cam.data.ortho_scale=width
    cam.data.clip_start=.01
    cam.data.lens=43 if view=="fp_view" else 55
    scene.render.resolution_y=990 if view=='closeup' else (1012 if view=='fp_view' else 790)
    scene.render.filepath=str(reviews/(view+'.png'))
    bpy.ops.render.render(write_still=True)
