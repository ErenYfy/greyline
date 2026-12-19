"""Tesk Ember family. Shared geometry and atlas routines adapted from Bramble."""
import bpy, bmesh, json, math
from mathutils import Vector
from pathlib import Path
from math import sin, cos, pi
D = Path(globals().get('target',__file__)).resolve().parent
item=D.name
weapon=item=='p9c_ember'
out=D/'textures_pbr'
out.mkdir(exist_ok=True)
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
letters={'9':[14,17,17,15,1,1,14],'T':[31]+[4]*6,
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

pivots={}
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


groups={}
points={'Mount':(0,0,0)}
limits=dict(p9c_ember=7000,mag_p9_12=500,mag_p9_33=700,barrel_p9c_thread=400,optic_dot_closed=600)
W=finish('Inlay',(.9,.9,.8),0,.3)
H=finish('Hood',(.2,.15,.1),.8,.3)
G=finish('Glass',(.1,.2,.3),.4,.15)
letters.update(P=[30,17,17,30,16,16,16],I=[14,4,4,4,4,4,14])
def magazine(long):
    floor=250 if long else 100
    m=P if long else S
    def sweep(rows,mat):
        loft([[(x+(.00056*max(d-86,0)**2 if long else 0),y,-d) for x,y in section(a,b,w,c)]
              for d,a,b,w,c in rows],mat)
    depths=[14,88,138,190,244] if long else [14,89]
    sweep([(6,-14,14,7,2)]+[(d,-15,15,10.6,3) for d in depths],m)
    for s in (-1,1):
        side([(-14,-8),(-14,-2),(-12,0),(10,0),(14,-6),(14,-8)],2.3,m,0,s*6.4)
    box(0,-5,25,11,4,R,.45)
    if long:
        sweep([(d,-17,17,11.5,3) for d in [242,249]]+[(250,-16,16,10.5,3)],P)
        for s in [-1,1]:
            for x in [-8,7]:
                loft([[(x+i+.00056*max(d-86,0)**2,s*y,-d) for i,y in [(-2,10),( -1,11.5),(1,11.5),(2,10)]] for d in [24]+depths[1:]],P)
    else:
        sweep([(87,-18,18,13,4),(89,-19,20,14,4),(98,-19,24,14,4),(100,-17,23,12,4)],P)
        for s in [-1,1]:
            box(6,-51,3,1.35,60,S,.61,10.55*s)
            rod((-6,-10.4,-21),(-6,-10.4,-81),.92,S,6) if s<0 else rod((0,10.4,-21),(0,10.4,-81),.92,S,6)
            for i in range(3):
                box(10+3*i,-94,1.3,1,6,R,0,s*14)
    for i in range(7 if long else 4):
        d=24+i*(31 if long else 17)
        x=-7+.00056*max(d-86,0)**2
        rod((x,10,-d),(x,10.75,-d),1.65,R,8)
    if weapon:
        for obj in parts:
            for v in obj.data.vertices:
                v.co+=Vector((-30+.24*v.co.z,0,9))
    group('Magazine_Poly' if long else 'Magazine')

def barrel(thread):
    x=0 if thread else 16
    z=0 if thread else 34
    box(x+14,z+.8,28,21,15.4,H,1.1,-2)
    if thread:
        profile=[(25,6.6),(90,6.6)]+[(91+i*1.25,5.75 if i%2==0 else 6.55) for i in range(11)]+[(105,6.1),(105,4.5),(25,4.5)]
    else:
        ring(41,104,z,6.65,4.5,S,18)
        tube(39,42,z,4.6,R,12)
        group('Barrel')
        x=0
        profile=[(103,7),(105.4,7),(106,6.25),(106,5),(105.5,4.5),(103,4.5)]
    loft([[(x+a,r*cos(i*2*pi/n),z+r*sin(i*2*pi/n)) for i in range(n)]
          for a,r in profile for n in [11 if thread else 20]],S,loop=True)
    group('Barrel' if thread else 'Muzzle')

if item.startswith('mag'):
    magazine(item.endswith('33'))
elif item.startswith('barrel'):
    barrel(True)
    points.update(Muzzle=(105,0,0),Mount_muzzle=(105,0,0))
elif item.startswith('optic'):
    # Nested chamfered window reveals, integral shroud and clamp.
    def bezel(x,a,b,w,c):
        return [(x,y,z) for z,y in section(a,b,w,c)]
    loft([bezel(*row) for row in [(-22.5,4,29,13,3),(-21,3,30,14,4),(21,3,30,14,4),
        (22.5,4,29,13,3),(22.5,6,28,11,2),(20,7,27,10,2),(-20,7,27,10,2),(-22.5,6,28,11,2)]],Rail,loop=True)
    box(0,2.4,44,29,4.8,A,.8)
    for s in [-1,1]:
        label('OSTRIN',-6,s*14.03,14,19,4)
        box(-3,6,34,2,3,S,.45,s*14)
    rod((12,-13,17),(12,-15.5,17),6,A,14,.48)
    rod((12,-15,17),(12,-15.8,17),4.4,S,12)
    box(12,17,6,.2,1.1,R,0,-15.87)
    rod((-9,0,29),(-9,0,31),5,A,12)
    box(-9,31,1,7,.2,R)
    group('Optic')
    for s in [-1,1]:
        loft([bezel(s*x,6.8,27.2,10.3,2) for x in [18,18.55]],G)
    group('Lens')
    points.update(EyeRear=(-1,0,17),EyeFront=(1,0,17))
else:
    magazine(False)
    barrel(False)
    side([(-69,18.6),(47,18.6),(37,9),(-7,9),(-11,-1),(-15,-8),(-48,-8),(-49,3),(-54,9),(-69,13)],28,P,1.25,seg=2)
    loft([[(x,y*k,z) for y,z in [(-13,18.6),(13,18.6),(13,12),(9,6),(-9,6),(-13,12)]]
            for x,k in [(28,1),(94,1),(101,.85)]],P,.65)
    box(16,18.8,161,22,1.5,R)
    box(69,6,56,15,4,P,.7)
    for x in [46,56,66,76,86]:
        loft([[(t,y,z) for y,z in [(-7.6,6),(-10.5,3.8),(-9,2),(9,2),(10.5,3.8),(7.6,6)]] for t in (x,x+6)],P,.28)
    rows=[(9,-51,-9,13),(-5,-49,-11,14),(-14,-52,-17,14.6),(-24,-56,-16,14.6),
          (-33,-61,-20,14.6),(-41,-64,-20,14.6),(-53,-68,-25,14.6),(-66,-71,-26,14.6),
          (-75,-74,-29,15),(-78,-74,-29,15),(-79,-73,-30,14),(-79,-68,-34,11.3),(9,-46,-13,11.3)]
    loft([[(x,y,z) for x,y in [(a,0),(a+1,-w*.58),(a+4,-w*.88),(a+8,-w),(b-6,-w),(b-2,-w*.87),(b,-w*.5),
           (b,w*.5),(b-2,w*.87),(b-6,w),(a+8,w),(a+4,w*.88),(a+1,w*.58)]] for z,a,b,w in rows],P,loop=True)
    group('Receiver')
    for s in [-1,1]:
        side([(-44,-14),(-26,-17),(-22,-24),(-34,-71),(-39,-74),(-63,-74),(-59,-51),(-51,-28)],1.9,P,.76,s*14.65)
        for i in range(3):
            side([(-42-i,-5-i*2.7),(-29,-8-i*2.7),(-30,-9-i*2.7),(-43-i,-6-i*2.7)],1.6,P,.22,s*14.15)
    for z,a,b,w in rows[2:8]:
        box(b-.45,z,2,13,1.65,P,0)
    group('Grip_Poly')
    side([(-11,5),(-7,-8),(-3,-11),(21,-11),(25,-9),(27,0),(25,7),(20,11),(44,12),(38,6),(34,4),
          (31,-11),(27,-15),(21,-16),(-5,-16),(-10,-13),(-14,-13),(-18,-17)],12,P,.64,seg=2)
    for i in range(5):
        box(33.3-i*.49,2-i*2.35,1.35,9,.95,R,.18)
    group('Guard_Poly')
    side([(-4,13),(5,13),(2,5),(1,0),(2,-4),(6,-8),(3,-9),(-2,-6),(-4,-1)],7,A,.65)
    side([(2,6),(4,6),(3,0),(5,-6),(1,-3)],2.3,P,.34)
    group('Trigger')
    for s in [-1,1]:
        for x,z,r in [(-43,12,1.65),(-5,12,2.1),(16,13,2.45)]:
            rod((x,s*12,z),(x,s*14.25,z),r+.4,R,12)
            rod((x,s*14,z),(x,s*14.62,z),r,S,12)
        box(9,13,6,3,5,A,.6,s*14)
        for i in range(3):
            box(7.5+i*1.5,13,.7,1,3.5,S,0,s*15.5)
        side([(-34,16),(-12,16),(-8,13),(-19,12),(-22,9),(-34,10)],2,A,.45,s*14.35)
        box(-28,13,11,3,5,S,.65,s*15.5)
        for i in range(3):
            box(-28,11.7+i*1.3,9,1,.55,A,0,s*17)
        side([(-25,1),(-17,4),(-14,2),(-16,-5),(-23,-6)],3,A,.65,s*14.4)
    tube(60,103.6,24,3.45,S,16)
    tube(103,104,24,2.55,A,16,.2)
    group('Hardware')
    slide=loft([[(x,y*k,z) for y,z in [(-11,19.1),(11,19.1),(13.5,21.6),(13.5,37),(10,43),(-10,43),(-13.5,37),(-13.5,21.6)]]
                for x,k in [(-66,.88),(-62,1),(95,1),(104,.84)]],A,.46)
    cut(slide,tube(22,109,34,7.35,A,20))
    cut(slide,tube(84,108,24,3.76,A,16))
    cut(slide,box(30,39,29,26,19,A,1.15,-4))
    cut(slide,box(-19,44,46,29,6))
    box(-19,42,45.6,21,2.1,S,.48)
    for s in [-1,1]:
        for start,count in [(-60,7),(69,5)]:
            for i in range(count):
                x=start+4.4*i
                cut(slide,side([(x,22),(x+2.2,22.7),(x+6.6,39),(x+4.3,39.6)],5,A,.28,s*14.6))
        label('TESK',-11,s*13.52,31,20,5.4)
        label('EMBER',32 if s>0 else 56,s*13.52,32,20,4.4)
        rod((-29,s*6,42.9),(-29,s*6,43.25),2.6,A,12)
        rod((-29,s*6,43.2),(-29,s*6,43.3),1.25,R,6)
    box(-66,31,1.6,16,18,S,.7)
    for i in range(5):
        box(-66.8,25+i*2,.5,12,.65,A)
    group('Slide')
    box(92,43,10,14,1.5,A,.3)
    side([(89,43),(97,43),(94,48.5),(89,48.5)],3.8,A,.32)
    rod((88.8,0,46),(89.5,0,46),1.24,W,12)
    group('SightFront')
    box(-54,43.6,12,21,2,A,.4)
    for s in [-1,1]:
        side([(-60,44),(-49,44),(-51,48.5),(-60,48.5)],7,A,.4,s*6)
        rod((-60.2,s*5.5,46.2),(-59.7,s*5.5,46.2),1.16,W,12)
    group('SightRear')
    groups={'Barrel':'barrel','Muzzle':'barrel'}
    points=dict(Muzzle=(106,0,34),PistolGrip=(-42,0,-40),Handguard=(32.4,0,-4),Trigger=(3,0,0),
        RearAperture=(-60,0,48.5),FrontPost=(92,0,48.5),Mount_optic=(-19,0,43.05),
        Mount_barrel=(16,0,34),Mount_tactical=(69,0,2),MagWell=(-51,0,-79),Port=(30,-13,35))

expected=set('Receiver Magazine Muzzle SightRear SightFront Trigger Hardware Guard_Poly Grip_Poly Barrel Slide'.split()) if weapon else {
    'mag_p9_12':{'Magazine'},'mag_p9_33':{'Magazine_Poly'},'optic_dot_closed':{'Lens','Optic'},'barrel_p9c_thread':{'Barrel'}}[item]
required=set('Muzzle PistolGrip Handguard Trigger RearAperture FrontPost Mount_optic Mount_barrel Mount_tactical'.split()) if weapon else {'Mount'} | ({'EyeRear','EyeFront'} if item.startswith('optic') else {'Muzzle','Mount_muzzle'} if item.startswith('barrel') else set())
assert required<=points.keys()
assert {o.name for o in models}==expected
counts={o.name:len(o.data.loop_triangles) for o in models}
print(counts,sum(counts.values()),flush=True)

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
    for density in np.arange(3.4 if weapon else 5.5,.3,-.1):
        rects=[]
        for chart in charts:
            obj,faces,coords,origin,u,v,size,stamp,border=chart
            scale=9 if stamp else density
            if not stamp and obj.name=='Slide' and abs(u.cross(v).y)>.85:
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
        band[y0:y0+3,x0:x0+3]=[A,S,P,R,Rail,W,H,G].index(me.materials[f.material_index])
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
        material=[A,S,P,R,Rail,W,H,G].index(me.materials[faces[0].material_index])
        part=obj.name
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
        if not material in (5,7):
            dist=np.full((h,w),1000.)
            for i,j in border:
                x0,y0=coords[i]
                dx,dy=coords[j]-coords[i]
                q=sat(((a-x0)*dx+(b-y0)*dy)/max(dx*dx+dy*dy,1e-12))
                dist=np.minimum(dist,np.hypot(a-x0-q*dx,b-y0-q*dy))
            contact[sl]=sat(1-dist/max(1.14,1.21/scale))
        if part=='Optic':
            contact[sl]*=.58
        if item=='barrel_p9c_thread' and material==1:
            contact[sl]*=.16+.64*sat((X-87)/5)
            tone[sl]+=8*np.cos(X*.8)*sat((X-89)/5)
        if part=='Slide':
            contact[sl]*=.73
        if part in ('Slide','Barrel','Muzzle'):
            tip=106 if weapon else 105
            radius=np.hypot(Y,Z-(34 if weapon else 0))
            soot[sl]=sat((X-tip+9)/10)*sat((12-radius)/6)
            if material==6:
                soot[sl]=.6*sat((abs(X-(30 if weapon else 14))-6)/8)
            if part=='Slide':
                dust[sl]=.65*sat(1-abs(Z-21)/3)+.45*sat(1-abs(Z-41)/2)
        elif part=='Grip_Poly':
            grip[sl]=abs(Y)>15.4
            oil[sl]=sat(1-abs(Z+48)/54)
            detail[sl]=sat((np.cos(2.5*X+.6*Z)+np.cos(2.5*Z))*.5)*grip[sl]
        elif part.startswith('Magazine'):
            dust[sl]=.7*sat(1-abs(Z+(79 if weapon else 242 if item.endswith('33') else 88))/4)
        else:
            dust[sl]=.7*sat(1-abs(Z-(6 if part=='Optic' else 17))/3)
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
    base=layer([43,47,53],[65,66,65],[34,35,36],[23,23,22],[42,43,45],[242,238,213],[131,115,91],[39,91,114])
    base+=tone[...,None]
    rough=layer(.5,.53,.69,.83,.47,.29,.33,.13)
    metallic=layer(.48,.74,0,0,.65,0,.8,.42)
    mottling=.44*small+.51*patch+.39*cloud
    base+=(3.4*mottling+2.6*grain)[...,None]
    rough+=.032*mottling+.031*grain
    wear=sat(contact*(1.02+.72*patch+.58*small+.38*grain)-.44)
    wear*=layer(1,.76,.87,.7,1,0,1,0)
    exposed=layer([180,178,175],[159,158,153],[82,82,80],[54,53,51],[202,201,196],[255]*3,[204,196,182],[50]*3)
    base+=(exposed-base)*wear[...,None]
    metallic+=wear*layer(.52,.25,0,0,.35,0,.2,0)
    rough-=wear*.17
    height=grain*layer(.05,.057,.078,.09,.045,.02,.04,.003)
    height[grip]*=1.72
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
    height+=detail*.85
    base+=detail[...,None]*19
    height+=ink*(-1.45)
    base+=ink[...,None]*106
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
bpy.ops.object.select_all(action='SELECT')
mat,maps=material('Ember' if weapon else item)
for o in models:
    o.data.materials.clear()
    o.data.materials.append(mat)
(D/'pbr.json').write_text(json.dumps(dict.fromkeys(counts,maps),indent=2)+'\n')
bpy.ops.export_scene.fbx(filepath=str(D/(item+'.fbx')),use_selection=True,
    global_scale=STUDS_PER_METER,apply_unit_scale=False,bake_space_transform=True,
    axis_forward='-Z',axis_up='Y',path_mode="COPY",embed_textures=True,use_triangles=False,bake_anim=False,add_leaf_bones=False)


origins={o.name:o.location.copy() for o in models}
bpy.ops.object.select_all(action='DESELECT')
bpy.ops.import_scene.fbx(filepath=str(D/(item+'.fbx')),global_scale=1/STUDS_PER_METER,
                         use_image_search=False,bake_space_transform=True)
check=list(bpy.context.selected_objects)
assert len(check)==len(counts)
assert {o.name.split('.')[0] for o in check}==expected
from io_scene_fbx import parse_fbx
root,_=parse_fbx.parse(str(D/(item+'.fbx')))
objects=next(e.elems for e in root.elems if e.id==b'Objects')
assert sum(e.id==b'Content' and len(e.props[0])>0 for o in objects if o.id==b'Video' for e in o.elems)==4
lo,hi=bounds(o.matrix_world@v.co for o in check for v in o.data.vertices)
rig=dict(bboxMin=list(lo),bboxMax=list(hi),points={k:[i/1000 for i in p] for k,p in points.items()},groups=groups,units='meters',fbx_studs_per_meter=3.57)
(D/'rig.json').write_text(json.dumps(rig,indent=2)+'\n')
assert json.loads((D/'rig.json').read_text())==rig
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
# AssetRig supplies lens transparency in game. Approximate it for review.
if item=='optic_dot_closed':
    glass=mat.copy()
    bpy.data.objects['Lens'].data.materials[0]=glass
    bs=glass.node_tree.nodes.get('Principled BSDF')
    bs.inputs['Alpha'].default_value=.31
scene.render.engine='CYCLES'
scene.cycles.samples=6
scene.cycles.use_denoising=True
scene.render.resolution_x=1400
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

mid=(lo+hi)/2
views=[('preview_34',(.179,-.315,.12),(.015,0,-.016),.25),
    ('preview_left',(0,1,0),(.016,0,-.021),.23),
    ('closeup',(.09,-.33,.16),(.013,0,.023),.153),
    ('fp_view',(-.218,-.059,.075),(.01,.036,.054),.3)] if weapon else [
    ('preview_34',Vector((1.45 if item.startswith('optic') else .68,1 if item.startswith('mag') else -1,.42)).normalized()*max(hi-lo)*(2.55 if item.startswith('mag') else 2.06),mid,.2)]
for view,pos,center,width in views:
    cam.location=Vector(center)+Vector(pos)
    aim(cam,center)
    cam.data.type='PERSP' if view in {'preview_34','fp_view'} else 'ORTHO'
    cam.data.ortho_scale=width
    cam.data.clip_start=.01
    cam.data.lens=55
    if view=="fp_view":
        cam.data.angle=math.radians(65)
    scene.render.resolution_y=1080 if weapon else 1100
    scene.render.filepath=str(D/(view+'.png'))
    bpy.ops.render.render(write_still=True)


total=sum(counts.values())
assert (5000 if weapon else 300 if item.startswith(('optic','barrel')) else 500)<=total<=limits[item]
assert len(counts)<=20
if weapon:
    assert counts['Magazine']<=500
assert all((D/(view[0]+'.png')).exists() for view in views)
(D/'CHECKS.md').write_text(f"""# {item} | PASS

Blender 5.3 FBX reimport at 3.57 studs per metre

- Exact world bounds in metres match rig.json, {list(lo)} to {list(hi)}
- Required points present — {', '.join(points)}
- {total} triangles within {limits[item]} budget, {len(counts)} meshes
- Mesh names and triangle counts — {counts}
- Factory groups — {groups}
- One UV layer, all {total} triangles positive and inside the unit square, zero overlaps across meshes
- One 1024 px PBR set with OpenGL normals, four maps per mesh in pbr.json
- Rendered {', '.join(view[0]+'.png' for view in views)}
""",encoding="utf8")



