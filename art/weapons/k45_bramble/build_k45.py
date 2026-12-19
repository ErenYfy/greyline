"""Greyline K45 Bramble. Run with Blender 5.x -b -P build_k45.py."""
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
R = finish('Rubber', (.018,.020,.022), 0,.86)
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

import numpy as np
import struct, zlib
Rail=finish('Rail',(.03,.03,.03),.7,.45)
# Five-column punch alphabet, horizontal rows encoded as bit masks.
letters={
 'A':[14,17,17,31,17,17,17],'B':[30,17,17,30,17,17,30],
 'C':[15,16,16,16,16,16,15],'D':[30,17,17,17,17,17,30],
 'E':[31,16,16,30,16,16,31],'F':[31,16,16,30,16,16,16],
 'H':[17,17,17,31,17,17,17],'K':[17,18,20,24,20,18,17],
 'L':[16]*6+[31],'M':[17,27,21,21,17,17,17],'N':[17,25,25,21,19,19,17],
 'O':[14]+[17]*5+[14],'R':[30,17,17,30,20,18,17],
 'S':[15,16,16,14,1,1,30],'0':[14,17,19,21,25,17,14],
 '1':[4,12,4,4,4,4,14],'4':[2,6,10,18,31,2,2],
 '5':[31,16,16,30,1,1,30],'7':[31,1,2,4,8,8,8],
 '8':[14,17,17,14,17,17,14],'-':[0,0,0,31,0,0,0],
 '.':[0]*5+[6,6],' ':[0]*7,'*':[4,14,21,14,21,14,4]}
marks={}
def label(text,x,y,z,width,height):
    # Mirror the local reading direction on the left side.
    sign=1 if y<0 else -1
    verts=[(x+sign*width*i,y,z+height*j) for i,j in [(-.5,-.5),(.5,-.5),(.5,.5),(-.5,.5)]]
    solid(verts,[(0,1,2,3)],A)
    marks[round(y,3),round(x,3),round(z,3)]=(text,width,height,sign)

pivots={'Magazine':(59,0,8),'Bolt':(52,-16,51),'ChargingHandle':(75,21,51),
        'MagRelease':(23,0,18),'Selector':(-42,0,19),'Trigger':(1,0,12)}

def group(name):
    bpy.ops.object.select_all(action='DESELECT')
    for o in parts:
        o.select_set(True)
    bpy.context.view_layer.objects.active = o = parts[0]
    if len(parts)>1:
        bpy.ops.object.join()
    parts.clear()
    o.name = o.data.name = name

    pivot=Vector(pivots.get(name,(0,0,0)))
    o.location=pivot*MM
    for v in o.data.vertices:
        v.co=(v.co-pivot)*MM
    o.data.update()
    models.append(o)


def section(a,b,w,c):
    return [(a+c,-w),(b-c,-w),(b,c-w),(b,w-c),(b-c,w),(a+c,w),(a,w-c),(a,c-w)]

def center(o):
    a,b = extents(o)
    return (a+b)/2

def pin(x,z,y,r,depth=2):
    s = 1 if y>0 else -1
    rod((x,y-s*2,z),(x,y+s*depth,z),r,S,12,.32)
    rod((x,y+s*(depth-.2),z),(x,y+s*(depth+.15),z),r*.48,R,6)

# Folding joint with alternating knuckles and opposite latch
box(-95,47,24,37,53,A,3)
box(-114,46,16,34,48,P,3)
stock_mount = center(rod((-106,17,21),(-106,17,73),4,S))
for z in (22,39,56):
    rod((-106,17,z),(-106,17,z+16),7,A,12,.6)
box(-104,46,17,8,26,S,2,-18)
for z in range(39,55,4):
    box(-105,z,11,2,1.6,A,0,-22)
group('ReceiverJoint')
# Open triangular brace and faceted cheek rest
side([(-331,55),(-302,55),(-289,30),(-298,-21),(-310,-38),(-324,-36)],28,P,3)
side([(-318,-29),(-298,-6),(-158,25),(-136,46),(-115,44),(-120,23),
      (-146,12),(-286,-21),(-307,-36)],17,P,2)
side([(-331,56),(-117,61),(-116,27),(-149,26),(-173,36),(-299,30),(-314,12)],24,P,2)
loft([[(x,y*k,49+z) for y,z in [(-11,14),(11,14),(18,7),(18,-5),(13,-11),
      (-13,-11),(-18,-5),(-18,7)]] for x,k in [(-324,.8),(-307,1),(-166,1),(-152,.83),(-146,.68)]],P,1.3)
stock_parts=parts[:]
parts.clear()
side([(-340,53),(-334,62),(-325,60),(-318,-39),(-330,-42),(-336,-33)],34,R,2)
for i in range(10):
    box(-339+i*.4,48-i*9,2,29,4,R)
group('Buttpad_Rubber')
parts.extend(stock_parts)
for s in (-1,1):
    side([(-301,55),(-178,55),(-187,46),(-288,45)],2,P,.7,18*s)
    pin(-310,-10,s*14,7)
    pin(-132,40,s*12,4)
# Rear sling eye and brace ribs
def eye(x,z,y):
    loft([[(x+r*cos(i*pi/8),t,z+r*sin(i*pi/8)) for i in range(16)]
          for t,r in [(y-3,8),(y+3,8),(y+3,4.6),(y-3,4.6)]],S,loop=True)
eye(-300,-33,0)
box(-302,-26,14,9,7,P,1)
for s in (-1,1):
    side([(-285,-14),(-157,15),(-159,18),(-285,-11)],2,P,.5,s*8.5)
    for i in range(9):
        x=-295+i*12
        side([(x,47),(x+3,47),(x+7,53),(x+4,53)],1,P,.3,s*19)
group('Stock_Poly')
# Upper extrusion, rear shoulder relief and stepped lower chassis
upper=loft([[(x,y*k,z) for y,z in [(-11,74),(11,74),(19,66),(21,62),(21,39),
      (18,33),(15,31),(-15,31),(-18,33),(-21,39),(-21,62),(-19,66)]]
      for x,k in [(-88,.86),(-73,1),(92,1),(101,.93)]],A)
receiver_parts=[parts.pop()]
box(5,31,190,33,3,R,.6)
side([(-91,30),(99,30),(96,13),(85,6),(26,8),(-12,9),(-24,0),
      (-60,2),(-74,15),(-88,17)],35,P,1.8)
lower_parts=parts[:]
parts.clear()
# Open the receiver wall down to the bolt channel.
cut(upper,side([(20,44),(25,61),(77,61),(83,55),(83,40),(24,40)],25,A,.9,-21))
cut(upper,box(24,51,136,18,11,A,2,23))
box(24,51,136,1,11,R,0,14)
box(51,50,65,1,22,R,0,-9)
side([(11,41),(13,60),(20,63),(23,58),(19,39)],9,A,1.3,-23)
for s in (-1,1):
    for x in (-68,90):
        pin(x,46,21*s,3.8,1)
    for z in (36,66):
        box(10,z,151,1.6,1.6,A,.35,19*s)
    for x in range(-88,-78,3):
        box(x,50,1,2,16,S,0,18.6*s)
label('* BRANNOCH',-37,-21.08,56,48,6)
label('K45 BRAMBLE',-35,-21.09,49,43,5)
label('BN-047185',-40,-21.1,42,30,4)


receiver_parts.extend(parts)
parts[:]=lower_parts
for s in (-1,1):
    for x,z,r in [(-74,23,4),(-14,22,3),(7,18,3),(85,21,4)]:
        pin(x,z,17*s,r)
    for x,t in [(-56,'S'),(-43,'1'),(-29,'A')]:
        label(t,x,s*17.61,26,4,5)
    box(23,18,18,3,14,P,1.4,s*18)
# Flared magazine socket with internal return
loft([[(x,y,z) for x,y in section(a,b,w,c)] for z,a,b,w,c in
      [(18,25,94,18,6),(-17,32,86,17,5),(-22,29,89,20,6),(-29,29,89,20,6),
       (-31,31,87,18,5),(-31,38,80,14,3),(18,38,80,14,3)]],P,loop=True)
for s in (-1,1):
    side([(35,8),(80,8),(76,-15),(42,-15)],2,P,.7,17*s)
    pin(41,1,18*s,5)
# Grip with inset scales and angled traction ribs
side([(-63,16),(-19,13),(-21,-10),(-29,-28),(-38,-101),(-44,-108),
      (-82,-102),(-75,-61),(-66,-21),(-65,-3)],34,P,5,seg=3)
side([(-81,-95),(-38,-100),(-38,-109),(-85,-103)],35,P,2)
panels=[]
for s in (-1,1):
    panels.append(side([(-58,-18),(-38,-23),(-45,-94),(-74,-89)],2,R,.8,17*s))
    for i in range(8):
        x,z=-26-i*1.22,-31-i*8
        box(x-7,z,10,26,2,P,.45)
    pin(-52,-26,18*s,2.4,1)
    pin(-62,-86,18*s,2.4,1)
palm_lo,palm_hi=bounds(v.co for o in panels for v in o.data.vertices)
side([(-32,8),(-21,9),(-17,-10),(-10,-16),(10,-16),(17,-15),(23,-10),(26,12),
      (36,11),(31,-16),(17,-23),(-13,-23),(-24,-16)],16,P,1.4,seg=2)
trigger_profile=[(-3,13),(8,13),(3,2),(3,-5),(10,-12),(5,-12),(-3,-6),(-4,1)]

trigger = sum((Vector((x,0,z)) for x,z in trigger_profile[2:4]),Vector())/2

group('Lower_Poly')
# Short ventilated shroud with an open nose
muzzle_mount=end_center(tube(87,233,54,10,S,20,.5))
group('Barrel')

tube(95,133,54,15,A)
tube(209,224,54,13,A,16,1)
def shroud(x,r):
    return [(x,y*r,54+z*r) for y,z in [(-.55,1),(.55,1),(1,.55),(1,-.55),
            (.55,-1),(-.55,-1),(-1,-.55),(-1,.55)]]
shell=loft([shroud(x,r) for x,r in [(98,21),(212,21),(216,20),(216,17),(98,17)]],A,loop=True)
for x in (119,143,167,191):
    cut(shell,side([(x,58),(x+5,65),(x+20,65),(x+15,58)],50))
    cut(shell,box(x+9,69,14,44,4))
box(107,49,19,45,38,A,2)
for s in (-1,1):
    pin(107,43,22*s,5)
handguard_mount=end_center(shell)

# Dovetail strips. Contacts are centers of actual outer tooth flats.
def rail(x0,n,pitch,y0,z0,dy,dz):
    def point(x,u,v):
        return (x,y0+u*dz+v*dy,z0-u*dy+v*dz)
    loft([[point(x,u,v) for u,v in [(-8,-5),(8,-5),(8,1),(-8,1)]]
          for x in (x0-2,x0+(n-1)*pitch+7)],Rail,.7)
    tops=[]
    for i in range(n):
        x=x0+i*pitch
        tooth=loft([[point(t,u,v) for u,v in [(-8,0),(-10.6,3),(-8,6),(8,6),(10.6,3),(8,0)]]
                    for t in (x,x+5.4)],Rail,.23)
        normal=Vector((0,dy,dz))
        coords=[v.co for v in tooth.data.vertices]
        peak=max(v.dot(normal) for v in coords)
        tops.append(sum((v for v in coords if v.dot(normal)==peak),Vector())/4)
    return tops
label('.45',106,-22.61,57,13,6)
guard_parts=parts[:]
parts[:]=receiver_parts
rail_tops=rail(-79,29,10.15,0,77,0,1)
group('Receiver')
parts.extend(guard_parts)
eye(113,28,0)
bottom=rail(124,9,10.15,0,31,0,-1)
right=rail(135,7,10.15,-24,46,-1,0)
rail(135,7,10.15,24,46,1,0)
group('Handguard')
# Recessed breech and extractor
box(51,50,66,8,22,S,1.2,-14)
box(68,51,21,2,6,A,.7,-18)
pin(74,51,-18,2,1.3)
for i in range(6):
    box(28+3*i,51,1.4,1,14,A,.25,-18)
group('Bolt')
for s in (-1,1):
    pin(-42,19,s*19,5,3)
    side([(-45,23),(-38,17),(-57,10),(-61,15)],5,S,.9,20*s)
    for i in range(4):
        box(-57+i*2,14+i*.8,1,1,4,A,0,s*22.6)
    box(-46,19,5,1,1.2,S,0,s*22.6)
group('Selector')
rod((23,-21,18),(23,21,18),4,S)
for s in (-1,1):
    box(23,18,13,3,9,S,1,s*21)
    for i in range(5):
        box(19+2*i,18,1,1,6,A,0,s*22.5)
group('MagRelease')
side(trigger_profile,7,S,.8)
box(2,-1.5,2,4,7,A,.35)
group('Trigger')


# Straight 25-round box with pressed ribs and protective floor plate
def stack(rows,m):
    return loft([[(x,y,z) for x,y in section(59-a,59+a,w,c)] for z,a,w,c in rows],m)
box(59,7,32,21,3,R,.6)
for s in (-1,1):
    box(54,10,24,2,6,S,.55,s*10)
    box(54,13,24,4,1.6,S,.4,s*9)
stack([(7,18,12,3),(-156,18,12,3),(-160,17,11,3)],S)
for s in (-1,1):
    for x in (49,67):
        loft([[(x+u,s*y,z) for u,y in [(-3,11.7),(-1.5,13.3),(1.5,13.3),(3,11.7)]]
              for z in (-40,-150)],S,.45)
    for z in range(-65,-146,-20):
        rod((58,s*11,z),(58,s*12.3,z),1.7,R,8)
stack([(-153,18,13,3),(-156,20,15,4),(-165,20,15,4),(-168,18,13,3)],P)
stack([(-159,20.6,15.6,4),(-162,20.6,15.6,4)],A)
group('Magazine')

# Stepped crown with recessed bore
ring(230,239,54,13,6,S,20)
ring(238,255,54,14,6,A,20)
for x in (240,245,250):
    ring(x,x+3,54,14.7,13,S,16)
muzzle=end_center(ring(255,260,54,12,7,S,20))
group('Muzzle')

for x,name in [(192,'SightFront'),(-56,'SightRear')]:
    box(x,85,32,28,9,A,1.5)
    rod((x,-16,92),(x,16,92),6,S,12,0)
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
box(75,51,17,26,9,S,1,28)
side([(60,47),(79,46),(83,53),(79,57),(65,57)],13,A,1.8,41)
for x in (66,69,72,75,78):
    box(x,52,2,2,7,S,0,47)
group('ChargingHandle')

bpy.ops.object.select_all(action='SELECT')
bpy.ops.object.shade_smooth_by_angle(angle=math.radians(38),keep_sharp_edges=False)
counts = {}
for o in models:
    o.data.calc_loop_triangles()
    counts[o.name]=len(o.data.loop_triangles)
assert sum(counts.values()) < 18000, counts
print('Triangles',counts,sum(counts.values()),flush=True)

def build_rig():
    depsgraph = bpy.context.evaluated_depsgraph_get()
    evaluated = [obj.evaluated_get(depsgraph) for obj in models]
    low, high = bounds(obj.matrix_world @ v.co for obj in evaluated for v in obj.data.vertices)
    points_mm = {
        'MagWell': (59,0,-31),
        'Port': (51.5,-21,50.5),
        'RearAperture': rear,
        'FrontPost': front,
        'Muzzle': muzzle,
        'PistolGrip': (palm_lo + palm_hi) / 2,
        'Handguard': bottom[4],
        'Trigger': trigger,
        'Mount_optic': min(rail_tops, key=lambda p: abs(p[0])),
        'Mount_muzzle': muzzle_mount,
        'Mount_grip': bottom[6],
        'Mount_stock': stock_mount,
        'Mount_handguard': handguard_mount,
        'Mount_tactical': right[4],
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
        'groups': {'Stock_Poly':'stock','Buttpad_Rubber':'stock','Handguard':'handguard','Muzzle':'muzzleDevice',
                   'SightFront':'irons','SightRear':'irons'},
        'points': points,
    }
    return rig


rig=build_rig()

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
        center=(np.min(list(verts.values()),axis=0)+np.max(list(verts.values()),axis=0))/2
        stamp=marks.get(tuple(round(float(center[i]),3) for i in (1,0,2)))
        border=[e for f in faces for e in f.edge_keys
                if any(j not in group and n.dot(me.polygons[j].normal)<.91 for j in edges[e])]
        yield (obj,faces,dict(zip(verts,xy-low)),origin,u,v,size,stamp,border)

def pack(charts,limit):
    # Sort shelves by height, rotating long strips horizontally.
    for density in np.arange(1.4,.3,-.05):
        rects=[]
        for chart in charts:
            obj,faces,coords,origin,u,v,size,stamp,border=chart
            scale=9 if stamp else density
            if not stamp and obj.name=='Receiver' and abs(u.cross(v).y)>.85:
                scale*=1.6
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
    band=np.zeros((1024,1024),int)
    # Finish masks follow the existing charts, including the dilation margins.
    grip,muzzle_mask=np.zeros((2,1024,1024),bool)
    ink,contact,dust,soot,oil,detail=np.zeros((6,1024,1024),dtype='f')
    def sat(a):
        return np.clip(a,0,1)
    tone=np.zeros_like(ink)
    slivers=[]
    surfaces=[c for o in models for c in charts(o,slivers)]
    print([c[7] for c in surfaces if c[7]],flush=True)
    assert sum(bool(c[7]) for c in surfaces)==len(marks)
    limit=1024-3*math.ceil(len(slivers)/341)
    for index,(obj,f) in enumerate(slivers):
        me=obj.data
        x0,y0=index%341*3,limit+index//341*3
        band[y0:y0+3,x0:x0+3]=[A,S,P,R,Rail].index(me.materials[f.material_index])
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
        material=[A,S,P,R,Rail].index(me.materials[faces[0].material_index])
        part=obj.name
        if material==0:
            material=2 if part in {'Receiver','Handguard','ReceiverJoint','Magazine'} else 1
        band[sl]=material
        a=(np.arange(w)[None,:]+.5-pad[0])/scale
        b=(np.arange(h)[:,None]+.5-pad[1])/scale
        X,Y,Z=[origin[i]+a*u[i]+b*v[i] for i in range(3)]
        if stamp:
            text,width,height,sign=stamp
            glyph=np.zeros((9,len(text)*6+1))
            for idx,c in enumerate(text):
                for row,bits in enumerate(letters[c]):
                    for col in range(5):
                        glyph[7-row,1+idx*6+col]=bool(bits & (16>>col))
            # Project in world coordinates for the rotated selector islands.
            cx,cy,cz=origin+u*size[0]/2+v*size[1]/2
            gx=((.5+sign*(X-cx)/width)*glyph.shape[1]).astype(int)
            gy=((.5+(Z-cz)/height)*9).astype(int)
            ink[sl]=glyph[gy.clip(0,8),gx.clip(0,glyph.shape[1]-1)]
            continue
        if part!='Barrel':
            dist=np.full((h,w),1000.)
            for i,j in border:
                x0,y0=coords[i]
                dx,dy=coords[j]-coords[i]
                q=sat(((a-x0)*dx+(b-y0)*dy)/max(dx*dx+dy*dy,1e-12))
                dist=np.minimum(dist,np.hypot(a-x0-q*dx,b-y0-q*dy))
            contact[sl]=sat(1-dist/max(1.14,1.21/scale))
        if material==4:
            rise=Z-77 if part=='Receiver' else np.maximum(abs(Y)-24,31-Z)
            contact[sl]*=.26+.85*sat((rise-2)/3)
            contact[sl]+=.41*sat(rise-5)
            dust[sl]=.95*sat(1-abs(rise-1)/2)
        elif part=='Receiver':
            port=np.maximum(abs(X-51)-30,abs(Z-50)-10)
            soot[sl]=(Y<0)*sat(1-abs(port)/10)*.84
            dust[sl]=.72*((Y>0)*sat(1-abs(Z-51)/8)*sat(1-(abs(X-24)-66)/4)+sat(1-abs(Z-36)/2))
        elif part=='Handguard':
            dust[sl]=sat((21-np.maximum(abs(Y),abs(Z-54)))/3)*(X>116)
            oil[sl]=.45*sat(1-abs(X-154)/60)
        elif part=='Bolt':
            soot[sl]=.28+.58*sat((abs(X-53)-14)/14)+.3*sat((abs(Z-50)-5)/5)
            tone[sl]=22
        elif part=='Muzzle':
            muzzle_mask[sl]=True
            soot[sl]=.32+.7*sat((X-236)/21)+.45*sat((10-np.hypot(Y,Z-54))/3)
            contact[sl]*=.42
        elif part=='Lower_Poly':
            grip[sl]=(X<-32)&(Z<-18)
            oil[sl]=grip[sl]*sat(1-abs(Z+58)/54)
            dust[sl]=.7*sat(1-abs(Z+17)/3)*(X>26)
        elif part=='Stock_Poly':
            oil[sl]=.7*sat(1-abs(X+225)/85)*sat((Z-46)/14)
            contact[sl]*=.78
        elif part=='Magazine':
            contact[sl]*=.55+.47*sat((Z+55)/22)
            tone[sl]=-16
            dust[sl]=.6*sat(1-abs(Z+152)/4)
        elif part in {'ChargingHandle','Selector','MagRelease','Trigger'}:
            oil[sl]=.66
            contact[sl]*=1.2
    rng=np.random.default_rng(556)
    y,x=np.indices((1024,1024),dtype='f')
    def sat(a):
        return np.clip(a,0,1)
    def noise(s):
        grid=rng.standard_normal((1024//s+2,)*2,dtype='f')
        i,j=(y/s).astype(int),(x/s).astype(int)
        a,b=y/s-i,x/s-j
        return ((1-a)*((1-b)*grid[i,j]+b*grid[i,j+1])+a*((1-b)*grid[i+1,j]+b*grid[i+1,j+1])).astype('f')
    grain,small,patch,cloud=[noise(s) for s in (1,3,11,39)]
    def layer(*values):
        return np.array(values,dtype='f')[band]
    base=layer([40]*3,[68,69,67],[34,35,36],[23,23,22],[42,43,45])
    base+=tone[...,None]
    rough=layer(.5,.53,.69,.83,.47)
    metallic=layer(0,.74,0,0,.65)
    mottling=.44*small+.51*patch+.39*cloud
    base+=(3.4*mottling+2.6*grain)[...,None]
    rough+=.032*mottling+.031*grain
    wear=sat(contact*(1.04+.71*patch+.49*small+.26*grain)-.29)
    wear*=layer(1,.76,.87,.7,1)
    exposed=layer([45]*3,[159,158,153],[82,82,80],[54,53,51],[202,201,196])
    base+=(exposed-base)*wear[...,None]
    metallic+=wear*layer(0,.25,0,0,.35)
    rough-=wear*.17
    height=grain*layer(.05,.057,.118,.09,.045)
    height[grip]*=1.95
    height*=1-.56*wear
    polish=wear
    dust=sat(dust)*sat(.65+.25*small+.18*grain+.21*patch)
    soot*=sat(.81+.24*patch+.14*small)*(1-.8*polish)
    soot[muzzle_mask]=sat(soot[muzzle_mask]*1.24)
    base+=dust[...,None]*[28,22,15]
    base*=1-.62*soot[...,None]
    base[muzzle_mask]+=soot[muzzle_mask,None]*[11,-4,-12]
    rough+=dust*.14+soot*.19
    metallic*=1-.48*dust-.66*soot
    rough-=oil*sat(.77+.21*patch+.14*small)*.18
    rough[grip]-=.105*oil[grip]
    height*=1-.42*oil
    height+=ink*1.65
    base+=ink[...,None]*10
    rough-=ink*.1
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

# Use the exporter's triangulation before packing to isolate twisted slivers.
for obj in models:
    bm=bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.triangulate(bm,faces=bm.faces)
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()
mat,maps=material('Bramble')
for o in models:
    o.data.materials.clear()
    o.data.materials.append(mat)
(D/'pbr.json').write_text(json.dumps(dict.fromkeys(counts,maps),indent=2)+'\n')
bpy.ops.export_scene.fbx(filepath=str(D/'k45_bramble.fbx'),use_selection=True,
    global_scale=STUDS_PER_METER,apply_unit_scale=False,bake_space_transform=True,
    axis_forward='-Z',axis_up='Y',path_mode="COPY",embed_textures=True,use_triangles=False,bake_anim=False,add_leaf_bones=False)

def verify_export(file):
    # Read the triangulated file itself. FBX stores centimetres in Y-up space.
    from io_scene_fbx import parse_fbx
    root,_=parse_fbx.parse(str(D/file))
    objects=next(e.elems for e in root.elems if e.id==b'Objects')
    def name(o):
        return o.props[1].split(b'\x00')[0].decode()
    links=next(e.elems for e in root.elems if e.id==b'Connections')
    parents={e.props[1]:e.props[2] for e in links if e.props[0]==b'OO'}
    model_names={o.props[0]:name(o) for o in objects if o.id==b'Model'}
    origins={}
    for o in objects:
        if o.id!=b'Model':
            continue
        props={p.props[0]:p.props[-3:] for e in o.elems if e.id==b'Properties70' for p in e.elems}
        assert b'Lcl Rotation' not in props and b'Lcl Scaling' not in props
        origins[name(o)]=np.array(props.get(b'Lcl Translation',[0,0,0]))
    assert set(origins)==set(counts)
    scale=100*STUDS_PER_METER
    world=[]
    geometry={}
    for o in objects:
        if o.id!=b'Geometry':
            continue
        model=model_names[parents[o.props[0]]]
        data={e.id:e.props for e in o.elems}
        assert sum(e.id==b'LayerElementUV' for e in o.elems)==1
        assert len(data[b'PolygonVertexIndex'][0])==3*counts[model]
        offset=origins[model]
        assert np.allclose(offset[[0,2,1]]*[1,-1,1]/scale,np.array(pivots.get(model,(0,0,0)))*MM,atol=1e-8)
        xyz=np.asarray(data[b'Vertices'][0]).reshape(-1,3)+offset
        geometry[model]=(offset.tolist(),data[b'Vertices'][0],data[b'PolygonVertexIndex'][0])
        world.append(xyz[:,[0,2,1]]*[1,-1,1]/scale)
    assert (1 if file=="original.tmp" else 4)==sum(e.id==b'Content' and len(e.props[0])>0 for o in objects if o.id==b'Video' for e in o.elems)
    verts=np.concatenate(world)
    path=D/'rig.json'
    for key,legacy,values in [('bboxMin','bbox_min',verts.min(0)),('bboxMax','bbox_max',verts.max(0))]:
        assert np.allclose(rig[key],values,atol=5e-8,rtol=0)
        rig[key]=rig[legacy]=values.tolist()
    assert rig==json.loads(path.read_text())
    return geometry
geometry=verify_export('k45_bramble.fbx')
if (D/'original.tmp').exists():
    assert geometry==verify_export('original.tmp')
    print('Original geometry matches',flush=True)
origins={o.name:o.location.copy() for o in models}
bpy.ops.object.select_all(action='DESELECT')
bpy.ops.import_scene.fbx(filepath=str(D/'k45_bramble.fbx'),global_scale=1/STUDS_PER_METER,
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
        triangle=tuple(tuple(p) for p in (a,b,c))
        def bins(axis):
            assert all(0<=p[axis]<=1 for p in triangle)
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
bpy.ops.object.delete()
scene.render.engine='CYCLES'
scene.cycles.samples=14
scene.cycles.use_denoising=True
scene.render.resolution_x=1600
scene.render.resolution_y=1100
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
    ('fp_view',(-.319,-.151,.091),(.055,.052,.066),.68),
    ('preview_34',(.55,-.84,.32),(-.016,0,-.024),.68),
    ('closeup',(0,-2,0),(.005,0,.042),.251),
    ('preview_left',(0,2,0),(-.04,0,-.025),.66)]:
    cam.location=Vector(center)+Vector(pos)
    aim(cam,center)
    cam.data.type='PERSP' if view in {'preview_34','fp_view'} else 'ORTHO'
    cam.data.ortho_scale=width
    cam.data.clip_start=.01
    cam.data.lens=55
    if view=="fp_view":
        cam.data.angle=math.radians(49)
    scene.render.resolution_y=900
    scene.render.filepath=str(reviews/(view+'.png'))
    bpy.ops.render.render(write_still=True)
