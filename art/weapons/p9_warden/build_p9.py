"""Greyline P9 Warden. Run with Blender 5.x -b -P build_p9.py."""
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

def group(name,pivot=(0,0,0)):
    bpy.ops.object.select_all(action='DESELECT')
    for o in parts:
        o.select_set(True)
    bpy.context.view_layer.objects.active = o = parts[0]
    if len(parts)>1:
        bpy.ops.object.join()
    parts.clear()
    o.name = o.data.name = name
    o.location = Vector(pivot)*MM
    for v in o.data.vertices:
        v.co = v.co*MM-o.location
    o.data.update()
    models.append(o)

R = finish('Rubber', (.018,.020,.022), 0,.86)

def center(o):
    a,b = extents(o)
    return (a+b)/2

def surface(obj,origin,direction):
    obj.data.update()
    hit,p,_,_=obj.ray_cast(Vector(origin),Vector(direction))
    assert hit
    return p

def section(a,b,w,c):
    return [(a+c,-w),(b-c,-w),(b,c-w),(b,w-c),(b-c,w),(a+c,w),(a,w-c),(a,c-w)]

W = finish('Burnished', (.19,.21,.23),.74,.35)
B = finish('Anodised', (.032,.039,.047),.72,.42)
# Each marked flat gets dedicated atlas coordinates after joining.
labels = []
def mark(x,y,z,w,h,text,base,top=False):
    mat = base.copy()
    labels.append((mat,base,x,y,z,w,h,text,top))
    if top:
        box(x,z,w,h,.05,mat,0,y)
    else:
        box(x,z,w,.05,h,mat,0,y)

# Lower chassis, swept tang and relieved dust cover.
tang = side([(-68,18.6),(50,18.6),(42,10),(31,8),(-7,9),(-10,1),
             (-15,-7),(-47,-8),(-47,1),(-50,7),(-57,11),(-67,13)],28,P,1.05,seg=2)
stock_mount = end_center(tang,False)
stock_mount.z = sum(v.co.z for v in tang.data.vertices if v.co.x < stock_mount.x+.01)/sum(
    v.co.x < stock_mount.x+.01 for v in tang.data.vertices)
dust = loft([[(x,y*k,z) for y,z in [(-13,18.6),(13,18.6),(13,12),(10,8),
                (8,6),(-8,6),(-10,8),(-13,12)]]
            for x,k in [(28,1),(102,1),(109,.84)]],P,.65)
handguard_mount = end_center(dust)
box(21,18.7,161,22,1.6,R)
box(76,6,63,15,4,P,.7)
teeth=[]
for x in [46,56,66,76,86,96]:
    tooth=loft([[(t,y,z) for y,z in [(-7.6,6),(-10.5,3.8),(-9,2),(9,2),
                 (10.5,3.8),(7.6,6)]] for t in (x,x+6)],P,.28)
    p=center(tooth)
    p.z=extents(tooth)[0].z
    teeth.append(p)
grip_mount,tactical=teeth[1],teeth[4]

# Rounded front strap and palm swell, returning up the inside of the well.
def grip_row(z,a,b,w):
    return [(x,y,z) for x,y in [(a,0),(a+.8,-w*.58),(a+3,-w*.87),(a+7,-w),
        (b-6,-w),(b-2,-w*.87),(b,-w*.5),(b,w*.5),(b-2,w*.87),(b-6,w),
        (a+7,w),(a+3,w*.87),(a+.8,w*.58)]]
shell=loft([grip_row(*row) for row in [
    (9,-51,-9,13),(-4,-48,-11,14),(-12,-50,-15,14.6),(-20,-54,-17,14.6),
    (-37,-62,-21,14.6),(-54,-67,-25,14.6),(-70,-70,-29,14.6),
    (-75,-72,-29,15.2),(-78,-72,-29,15.2),(-79,-71,-30,14.4),
    (-79,-68,-33,11.8),(-77,-67,-34,11), (9,-46,-13,11)]],P,loop=True)
# Lanyard eye through the heel.
cut(shell,rod((-67.2,-18,-74),(-67.2,18,-74),1.65,A,12))
for sign in [-1,1]:
    loft([[(-67.2+r*cos(i*pi/8),sign*y,-74+r*sin(i*pi/8)) for i in range(16)]
          for y,r in [(11,2.7),(14,2.7),(14.3,2.4),(14.3,1.55),(11,1.55)]],B,loop=True)
strap={(s,z):surface(shell,(100*s,0,z),(-s,0,0)).x for s in (-1,1) for z in range(-24,-72,-4)}
group('Receiver')
panels=[]
for s in (-1,1):
    panels.append(side([(-44,-14),(-27,-17),(-23,-24),(-34,-70),(-38,-73),
                 (-63,-73),(-59,-51),(-51,-28)],1.9,R,.75,s*14.65))
    # Staggered diamond checkering, interrupted by a moulded logo pad.
    verts,faces=[],[]
    for i in range(24):
        z=-21-i*2.15
        mid=-35-i*.675
        for j in range(-6,7):
            dx=(j+.5*(i%2))*2.1
            if abs(dx)>7.8+i*.19 or (abs(dx)<6 and -49<z<-36):
                continue
            k=len(verts)
            verts.extend([(mid+dx+x,s*y,z+t) for x,t,y in
                          [(0,1.25,15.53),(1.05,0,15.53),(0,-1.25,15.53),
                           (-1.05,0,15.53),(0,0,16.15)]])
            faces.extend((k+n,k+(n+1)%4,k+4) for n in range(4))
    solid(verts,faces,P)
    rod((-42,s*15,-42.5),(-42,s*16,-42.5),5.65,B,24,.23)
    mark(-42,s*16.01,-42.5,8,7,'@',B)
    for i in range(3):
        side([(-39-i*1.35,-6-i*2.6),(-28,-9-i*2.6),(-29,-10-i*2.6),
              (-40-i*1.35,-7-i*2.6)],1.6,P,.22,s*14.15)
palm_lo,palm_hi=bounds(v.co for o in panels for v in o.data.vertices)
for i in range(12):
    z=-24-4*i
    for s in [-1,1]:
        x=strap[s,z]
        box(x-s*.72,z,2.9,13,1.5,P,.34)

group('Grip_Rubber')
guard=side([(-11,5),(-7,-8),(-3,-11),(21,-11),(25,-9),(27,0),(25,7),
            (20,11),(44,12),(38,6),(34,4),(31,-11),(27,-15),(21,-16),
            (-5,-16),(-10,-13),(-14,-13),(-18,-17)],12,P,.64,seg=2)
# Midpoint of the long outer face on the guard bow.
support=surface(guard,(60,0,-4),(-1,0,0))
for i in range(5):
    box(33.3-i*.49,2-i*2.35,1.35,9,.95,R,.18)
group('Guard_Poly')
shoe=side([(-4,13),(5,13),(2,5),(1,0),(2,-4),(6,-8),(3,-9),
           (-2,-6),(-4,-1)],7,B,.65)
trigger=surface(shoe,(15,0,0),(-1,0,0))
side([(2,6),(4,6),(3,0),(5,-6),(1,-3)],2.3,P,.34)
for s in [-1,1]:
    rod((-.8,s*3,6),(-.8,s*3.65,6),.83,S)
side([(1,4),(1.9,1),(3,-4),(4.5,-6),(2,-5),(0,0)],1.8,R,.15)
group('Trigger',(-1,0,11))

# Captive pins, socket screws and takedown tabs.
for s in (-1,1):
    for x,z,r in [(-40,11,1.65),(-5,12,2.1),(16,13,2.45)]:
        rod((x,s*12,z),(x,s*14.25,z),r+.4,R,16)
        head=rod((x,s*14,z),(x,s*14.62,z),r,S,16,.21)
        cut(head,rod((x,s*14.28,z),(x,s*15,z),r*.54,S,6))
    box(9,13,6,3,5,B,.6,s*14)
    for i in range(3):
        box(7.5+i*1.5,13,.7,1,3.5,S,0,s*15.5)
    box(70,13.3,60,.55,6.3,R,.23,s*13)
    box(70,13.3,59,.55,5.55,P,.24,s*13.24)
    mark(70,s*13.525,13.3,41,4.1,'@ TESK  P9 WARDEN' if s>0 else 'TK-0917482',P)
    mark(-53,s*14.01,16,8,3.5,'S  F',P)
group('Hardware')
for s in (-1,1):
    rod((-47,s*13,12),(-47,s*15.5,12),3.7,B,20,.32)
    side([(-45,13),(-57,13.7),(-60,12),(-58,10),(-46,10)],2.3,B,.42,s*15)
    for i in range(2):
        box(-54,11.35+i*1.15,8,1,.6,S,.12,s*16.15)
    rod((-47,s*15,12),(-47,s*16.4,12),1.85,S,12,.2)
    rod((-51,s*16,12.65),(-51,s*16.3,12.65),.53,W)
group('Selector',(-47,0,12))
for s in (-1,1):
    side([(-34,16),(-12,16),(-8,13),(-19,12),(-22,9),(-34,10)],2,B,.45,s*14.35)
    box(-28,13,11,3,5,S,.65,s*15.5)
    for i in range(3):
        box(-28,11.7+i*1.3,9,1,.55,A,0,s*17)
group('SlideStop',(-10,0,13))
box(-19,-1,6,29,5,B,.6)
for s in (-1,1):
    side([(-25,1),(-17,4),(-14,2),(-16,-5),(-23,-6)],3,B,.65,s*14.4)
    for i in range(4):
        box(-22+i*1.5,-2+i*.45,.68,1,4,S,.14,s*15.9)
group('MagRelease',(-19,0,-1))
# Barrel, exposed chamber hood and captured guide.
ring(8,119,34,6.65,4.5,S,24)
tube(7,10,34,4.6,R,20)
muzzle_mount=end_center(ring(116,119.5,34,7,4.5,S,24))
box(14,35,32,21,15.4,S,1.15)
box(14,34.8,31,4,11.4,S,.8,-11)
mark(14,-13.01,35,19,4.2,'9x19',S)
mark(14,0,42.71,23,6,'@ 9x19',S,True)
tube(42,118.6,24,3.45,S,16,.3)
tube(118,119,24,2.55,A,16,.2)
group('Barrel')

# Double-stack magazine with tapered feed end and flush shoe.
loft([[(x+.245*(z+79),y,z) for x,y in section(a,b,w,3)]
      for z,a,b,w in [(-80,-66,-35,10.4),(-6,-66,-35,10.4),(4,-65,-36,8),
                      (8,-65,-36,7)]],S,.4)
loft([[(x,y,z) for x,y in section(a,b,w,4)]
      for z,a,b,w in [(-78.9,-70,-30,14),(-80,-71,-28,14.8),
                      (-84,-72,-28,14.8),(-85,-71,-29,13.8)]],P)
rod((-49,0,-84),(-49,0,-85.35),3,A,12)
for s in [-1,1]:
    for i in range(3):
        box(-44+i*3,-82,1.5,1,3,R,0,s*14.6)
for s in (-1,1):
    for i in range(7):
        z=-12-i*9
        x=-60+.245*(z+79)
        rod((x,s*10,z),(x,s*10.51,z),1.58,R,10)
    for x in [-54,-41]:
        rod((x,s*10,-74),(x+15,s*10,-13),1.18,S,8)
group('Magazine',(-50.5,0,-79))

def radial(profile,z,n,m):
    return loft([[(x,r*cos(i*2*pi/n),z+r*sin(i*2*pi/n)) for i in range(n)]
                 for x,r in profile],m,loop=True)
muzzle=end_center(radial([(119,7),(121,7),(122,6.35),(122,5.1),(121.5,4.5),(119,4.5)],34,24,S))
group('Muzzle')

# Sculpted slide with paired raked cuts on both flats.
slide=loft([[(x,y*k,z) for y,z in [(-11,19.1),(11,19.1),(13.5,21.6),(13.5,36),
            (12.5,39),(9,42.5),(7,43),(-7,43),(-9,42.5),(-12.5,39),
            (-13.5,36),(-13.5,21.6)]]
            for x,k in [(-66,.88),(-62,1),(105,1),(115,.88),(119,.79)]],A,.38)
for s in [-1,1]:
    cut(slide,box(64,43,65,2.4,1.3,A,.55,s*5.2))
cut(slide,tube(5,124,34,7.35,A,24))
cut(slide,tube(84,123,24,3.76,A,16))
cut(slide,box(14,39,33,26,19,A,1.2,-4))
# Paired windows open into the barrel channel.
for s in [-1,1]:
    for j in range(4):
        cut(slide,box(42+j*12,42,8,4,13,A,1.25,s*5))
    for start,n in [(-59,8),(67,6)]:
        for i in range(n):
            x=start+4.35*i+(1.6 if i>=n//2 else 0)
            z=23 if i<n//2 else 26
            cut(slide,side([(x,z),(x+2.35,z+.85),(x+7,40.5),(x+4.5,41.5)],
                           5,A,.32,s*14.55))
    cut(slide,side([(32,23),(62,23),(66,27),(36,27)],2,A,.42,s*13.9))
    mark(49,s*13.51,32,27,5.7,'@ TESK',A)
    # Short polished lands along the lower chamfer.
    for x,length in [(-54,8),(-24,17),(25,9),(72,14),(96,5)]:
        box(x,20.23,length,.18,.16,W,0,s*12.13)
mark(13,13.51,32,31,5.2,'P9 WARDEN',A)
box(-66,31,1.6,16,18,S,.7)
for i in range(5):
    box(-66.8,25+i*2, .5,12,.65,A)
side([(-21,32),(-6,32),(-3.6,35),(-7,37),(-18,37)],2,S,.52,-13.1)
optic=surface(slide,(-26,0,60),(0,0,-1))
def dovetail(x,w,m):
    return side([(x-5,41.4),(x+5,41.4),(x+3.5,43.6),(x-3.5,43.6)],w,m)
for x in [-53,105]:
    cut(slide,dovetail(x,32,A))
group('Slide',(0,0,34))

# Three steel inlays on rear-facing flats.
dovetail(105,16,S)
post=side([(101,43),(110,43),(106,48.5),(101,48.5)],3.8,A,.32)
rod((100.8,0,46),(101.5,0,46),1.24,S,12)
front=center(post)
front.z=extents(post)[1].z
group('SightFront')
dovetail(-53,17,S)
box(-53,43.8,12,17,2,A,.4)
ears=[]
for s in [-1,1]:
    ears.append(side([(-59,44),(-47,44),(-51,48.5),(-59,48.5)],6,A,.32,s*5.2))
    rod((-59.2,s*4.6,46),(-58.5,s*4.6,46),1.14,S,12)
rear=(center(ears[0])+center(ears[1]))/2
rear.z=extents(ears[0])[1].z
group('SightRear')
bpy.ops.object.select_all(action='SELECT')
bpy.ops.object.mode_set(mode='EDIT')
bpy.ops.mesh.select_all(action='SELECT')

bpy.ops.object.mode_set(mode='OBJECT')
bpy.ops.object.shade_smooth_by_angle(angle=math.radians(38),keep_sharp_edges=False)
counts = {}
for o in models:
    o.data.calc_loop_triangles()
    counts[o.name]=len(o.data.loop_triangles)
assert sum(counts.values()) < 18000, counts
print('Triangles',counts,sum(counts.values()),flush=True)

# Monoline die paths on a 4 by 6 grid. Rasterise with antialiased edges.
font={
    '0':'103041453616050110','1':'022026 0646','2':'01103041420646',
    '3':'003041423323 334445361605','4':'36300444',
    '7':'004016','8':'103041423313020110 1304051636454433',
    '9':'051636454130100102133343',
    'T':'0040 2026','E':'40000646 0333','S':'413010010213334445361605',
    'K':'0006 4004 1346','P':'06003041423303','W':'0016233640',
    'A':'060210304246 0444','R':'06003041423303 2346','D':'00063645413000',
    'F':'060040 0333','N':'06004640','x':'0246 0642','-':'0343',
    '@':'0040 0141 2026 030415354443'
}
import numpy as np
import struct, zlib
marks={row[0]:row[1:] for row in labels}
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

        label=marks.get(me.materials[face.material_index])
        stamp=None
        if label:
            base,x,y,z,w,h,txt,top=label
            if (n.z>.99 if top else n.y*y>10):
                stamp=label
        border=[e for f in faces for e in f.edge_keys
                if any(j not in group and n.dot(me.polygons[j].normal)<.91 for j in edges[e])]
        yield (obj,faces,dict(zip(verts,xy-low)),origin,u,v,size,stamp,border)

def pack(charts,limit):
    # Sort shelves by height, rotating long strips horizontally.
    for density in np.arange(2.3,.3,-.1):
        rects=[]
        for chart in charts:
            obj,faces,coords,origin,u,v,size,stamp,border=chart

            scale=density
            if stamp:
                scale=10
            elif obj.name.startswith('Sight'):
                scale*=1.6
            elif obj.name=='Slide':
                scale*=1.18
            elif obj.name=='Magazine':
                scale*=.65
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
    # Sample finish variation in assembly space so the thin stamp faces
    # and underlying metal share the same mottling.
    U,V=np.zeros((2,1024,1024),dtype='f')
    band=np.zeros((1024,1024),int)

    ink,contact,dust,soot,oil,stipple=np.zeros((6,1024,1024),dtype='f')
    def sat(a):
        return np.clip(a,0,1)
    def lettering():
        base,x,y,z,width,height,txt,top=stamp
        unit=min(.81*height/7,.94*width/(6*len(txt)-1))
        mask=np.zeros_like(X)
        for j,ch in enumerate(txt):
            if ch==' ':
                continue
            U=(X-x)*(-1 if y>0 and not top else 1)/unit+3*(len(txt)-1)-6*j+2
            V=3-((Y-y) if top else (Z-z))/unit
            for path in font[ch].split():
                pts=list(zip(map(int,path[::2]),map(int,path[1::2])))
                for (a,b),(c,d) in zip(pts,pts[1:]):
                    dx,dy=c-a,d-b
                    t=sat(((U-a)*dx+(V-b)*dy)/(dx*dx+dy*dy))
                    dist=np.hypot(U-a-t*dx,V-b-t*dy)
                    mask=np.maximum(mask,sat(.5+scale*unit*((.54 if ch=='@' else .43)-dist)))
        return mask
    slivers=[]
    surfaces=[c for o in models for c in charts(o,slivers)]
    limit=1024-3*math.ceil(len(slivers)/341)
    for index,(obj,f) in enumerate(slivers):
        me=obj.data
        x0,y0=index%341*3,limit+index//341*3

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
        a=(np.arange(w)[None,:]+.5-pad[0])/scale
        b=(np.arange(h)[:,None]+.5-pad[1])/scale
        X,Y,Z=[origin[i]+a*u[i]+b*v[i] for i in range(3)]

        U[sl]=X*2.7+Y*.51+350
        V[sl]=Z*2.7+Y*1.83+350
        part=obj.name
        mat=me.materials[faces[0].material_index]
        if stamp:
            ink[sl]=lettering()
        if mat in marks:
            mat=marks[mat][0]
        n=u.cross(v)
        side=abs(Y)
        # Distance in mm to the actual machined lips, excluding internal diagonals.
        dist=np.full_like(X,100.)
        if not stamp:
            for i,j in border:
                start=coords[i]
                dx,dy=coords[j]-start
                da,db=a-start[0],b-start[1]
                t=sat((da*dx+db*dy)/max(1e-12,dx*dx+dy*dy))
                dist=np.minimum(dist,np.hypot(da-t*dx,db-t*dy))
        edge=sat(1-dist/max(.85,1.4/scale))
        strength=.39
        kind=1
        if part=='Slide':
            kind=0
            front=sat((X-101)/16)
            bevel=sat(1-abs(Z-42.55)/.95)*sat((side-6.5)/1.8)
            groove=((X<-20)|((X>65)&(X<102)))&(Z>22)&(Z<41.6)
            lip=groove*sat((side-12.65)/.75)
            strength=.21+.63*front+.64*lip+.31*(X<-62)
            contact[sl]=.81*bevel+.44*front*sat((side-9)/2)+.55*(mat==W)
            dust[sl]=groove*sat((12.9-side)/.8)*.67*(side>11.5)+sat((42.94-Z)*2)*(Z>40)*(side<7)
            soot[sl]=sat((X-109)/10)*sat((10-side)/3)+.78*sat(1-np.hypot(np.maximum(abs(X-14)-16,0),np.maximum(30-Z,0))/6)*(Y<8)
        elif part in ('Receiver','Guard_Poly','Grip_Rubber','Trigger') or mat in (P,R):
            kind=2
            strength=.78 if part=='Guard_Poly' else .26+.55*sat((X-33)/50)
            if part=='Grip_Rubber':
                kind=3
                oil[sl]=sat(1-abs(Z+42)/44)*sat((side-14)/1.6)
                stipple[sl]=float(mat!=B)
                dust[sl]=sat((15.9-side)*2)*.42
            elif part=='Receiver':
                dust[sl]=.68*sat(1-abs(Z-6)/3)*(X>35)+.55*sat(1-abs(Z-18)/1.6)
                oil[sl]=sat((-Z-10)/20)*.65
        elif part=='Barrel':
            if X.mean()<32 and Z.mean()>27:
                kind=4
                soot[sl]=.19+.83*sat((abs(X-14)-8)/7)+.42*sat((side-8)/5)
            else:
                soot[sl]=sat((X-105)/12)
        elif part=='Muzzle':
            r=np.hypot(Y,Z-34)
            contact[sl]=sat((X-120.5)/1.5)*sat((r-5)/1.2)
            soot[sl]=sat((6.3-r)/1.65)
            strength=.65
        elif part.startswith('Sight'):
            kind=5
            if mat==S and Z.mean()>45 and n.x<-.99:
                kind=6
            strength=.48 if kind==5 else 0
        else:
            dust[sl]=.45*sat((15-side)/1.25)
            strength=.48
        contact[sl]=sat(contact[sl]+strength*edge)
        band[sl]=kind
    rng=np.random.default_rng(556)
    y,x=np.indices((1024,1024),dtype='f')
    def sat(a):
        return np.clip(a,0,1)
    def noise(s):
        grid=rng.standard_normal((1024//s+2,)*2,dtype='f')
        i,j=(y/s).astype(int),(x/s).astype(int)
        a,b=y/s-i,x/s-j
        return ((1-a)*((1-b)*grid[i,j]+b*grid[i,j+1])+a*((1-b)*grid[i+1,j]+b*grid[i+1,j+1])).astype('f')
    grain=noise(1)
    x,y=U.clip(0,1023),V.clip(0,1023)
    small,patch,cloud=[noise(s) for s in (3,11,39)]
    def layer(*values):
        return np.array(values,dtype='f')[band]

    base=layer([49,52,56],[57,58,59],[36,36,35],[30,30,29],[179,154,119],[33,34,36],[242,241,226])
    rough=layer(.48,.39,.61,.57,.32,.49,.42)
    metallic=layer(.71,.81,0,0,.87,.74,0)
    polymer=(band==2)|(band==3)
    base+=(grain*1.85+small*1.9+patch*2.2+cloud*1.4)[...,None]
    rough+=.024*grain+.033*small+.035*patch+.023*cloud
    height=grain*(.018+.028*polymer+.11*stipple)+small*.013
    polish=contact*sat(.57+.39*patch+.38*small+.23*grain)
    chips=sat((polish-.34)*2.5+.22*grain)*sat(contact*3)
    base+=((polish*66+chips*88)*np.where(polymer,.39,1))[...,None]
    rough-=polish*.13+chips*.045
    metallic+=(1-metallic)*sat(polish+chips)*~polymer
    height-=chips*.083
    dust=sat(dust)*sat(.65+.25*small+.18*grain+.21*patch)
    soot=sat(soot)*sat(.83+.24*patch+.14*small)*(1-.8*polish)
    base+=dust[...,None]*[31,25,17]
    base+=(np.array([27,21,17])-base)*soot[...,None]
    rough+=dust*.14+soot*.23-oil*.18
    metallic*=1-.48*dust-.66*soot
    height*=1-.42*oil
    height-=ink*.63
    base+=(np.array([165,164,158])-base)*ink[...,None]*np.where(polymer,.6,1)[...,None]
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


for obj in models:
    if obj.name=='Slide':
        for face in obj.data.polygons:
            if abs(face.normal.y)>.999:
                face.use_smooth=False
main=material('Warden')
manifest={}
for obj in models:
    mat,manifest[obj.name]=main
    obj.data.materials.clear()
    obj.data.materials.append(mat)
(D/'pbr.json').write_text(json.dumps(manifest,indent=2)+'\n')

bpy.ops.object.select_all(action='SELECT')
assert sum(counts.values())<18000 and len(models)<=20,counts
bpy.ops.export_scene.fbx(filepath=str(D/'p9_warden.fbx'),use_selection=True,
    path_mode='COPY',embed_textures=True,global_scale=STUDS_PER_METER,apply_unit_scale=False,bake_space_transform=True,
    axis_forward='-Z',axis_up='Y',use_triangles=True,bake_anim=False,add_leaf_bones=False)

# Read the file back with the paired FBX importer. The exporter writes
# stud coordinates and the importer restores the Blender axis basis.
bpy.ops.object.select_all(action='DESELECT')
bpy.ops.import_scene.fbx(filepath=str(D/'p9_warden.fbx'),global_scale=1/STUDS_PER_METER,
                         use_image_search=False)
origins={o.name:o.location.copy() for o in models}
check=list(bpy.context.selected_objects)
assert len(check)==len(counts)
# Separate triangles on at least one edge normal, allowing shared boundaries.
cells={}
for o in check:
    name=o.name.split('.')[0]
    print('check',name,list(o.location),len(o.data.polygons),flush=True)
    assert len(o.data.polygons)==counts[name] and len(o.data.uv_layers)==1
    assert len(o.data.materials)==1
    assert sum(node.type=='TEX_IMAGE' and node.image is not None for node in o.data.materials[0].node_tree.nodes)==4
    assert (o.location-origins[name]).length<1e-6
    uv=o.data.uv_layers.active.data
    for face in o.data.polygons:
        a,b,c=(uv[k].uv for k in face.loop_indices)
        assert (b-a).cross(c-a)>0,(name,face.index)
        assert all(0<=c<=1 for pt in (a,b,c) for c in pt)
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
scene.cycles.samples=12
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
    ('fp_view',(-.31,-.129,.097),(.011,0,.033),.18),
    ('preview_34',(.245,-.39,.14),(.023,0,-.013),.3),
    ('closeup',(-.02,.4,.073),(.015,0,.026),.157),
    ('preview_left',(0,2,0),(.025,0,-.018),.26)]:
    center=Vector(center)
    cam.location=center+Vector(pos)
    aim(cam,center)
    cam.data.type='PERSP' if view in {'preview_34','fp_view'} else 'ORTHO'
    cam.data.ortho_scale=width
    cam.data.clip_start=.01
    cam.data.lens=72 if view=='fp_view' else 60
    scene.render.filepath=str(reviews/(view+'.png'))
    bpy.ops.render.render(write_still=True)
