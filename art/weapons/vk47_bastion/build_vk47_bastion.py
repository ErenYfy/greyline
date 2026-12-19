"""Varnhold family. Geometry helpers and atlas pipeline adapted from the Greyline Sentry."""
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

def screw(x,z,y,r=3):
    s=1 if y>0 else -1
    def disk(a,b,r,m,n):
        return rod((x,y+s*a,z),(x,y+s*b,z),r,m,n)
    disk(-1,.35,r,A,8)
    disk(.32,.68,r*.81,S,8)
    disk(.66,.72,r*.47,R,6)

def group(name,pivot=(0,0,0)):
    bpy.ops.object.select_all(action='DESELECT')
    for o in parts:
        o.select_set(True)
    bpy.context.view_layer.objects.active = o = parts[0]
    if len(parts)>1: bpy.ops.object.join()
    parts.clear()
    o.name = o.data.name = name
    o.location=Vector(pivot)*MM
    for v in o.data.vertices:
        v.co = v.co*MM-o.location
    bm=bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.triangulate(bm,faces=list(bm.faces))
    bm.to_mesh(o.data)
    bm.free()
    o.data.update()
    models.append(o)


R=finish('Rubber',(.02,)*3,0,.8)
def oval(x,top,bot,w,c):
    return [(x,y,z) for y,z in [(-w+c,top),(w-c,top),(w,top-c),(w,bot+c),(w-c,bot),(-w+c,bot),(-w,bot+c),(-w,top-c)]]

W=finish('Laminate',(.31,.09,.02),0,.45)
# Carved lower shell with hollow barrel channel and four finger scallops
def lower(x,w,d):
    return [(x,y,z) for y,z in [(-w+2,8),(-w,5),(-w,-d+10),(6-w,-d+2),(11-w,-d),(w-11,-d),(w-6,-d+2),(w,-d+10),(w,5),(w-2,8),(13,8),(13,-10),(8,-16),(-8,-16),(-13,-10),(-13,8)]]
rows=[(120,18,23),(126,20,27),(148,21,30),(162,22,32)]
for i in range(4):
    rows.extend([(162+i*32+t,w,d) for t,w,d in [(8,21,29),(16,20,28),(24,21,29),(32,22,32)]])
loft([lower(*row) for row in rows+[(310,21,29),(343,18,24),(349,17,23)]],W)
loft([lower(x,20,26) for x in (342,350)],S)
group('Handguard_Wood')

# Rounded comb and wrist, stamped steel plate with recessed trap and screws
def plank(x,t,b,w):
    return [(x,w*cos(a)*abs(cos(a))**(-.37),(t+b)/2+(t-b)/2*sin(a)*abs(sin(a))**(-.54)) for a in [(i+.5)*pi/10 for i in range(20)]]
stock=loft([plank(*row) for row in [(-364,-5,-114,18),(-349,-4,-112,19),(-326,-3,-104,20),(-237,0,-68,18),(-214,1,-57,17),(-204,0,-51,16),(-192,-7,-45,15),(-174,-10,-40,14),(-157,-10,-39,14),(-136,-6,-42,16),(-120,-5,-42,16)]],W)
loft([plank(*row) for row in [(-369,-7,-112,17),(-367,-4,-115,19),(-361,-4,-115,19)]],A)
ring(-370,-368,-61,12,10,S,14)
for z in (-22,-99): tube(-370,-368,z,4,S,8)
box(-308,-65,26,4,13,A,1,18)
for x in (-317,-299): rod((x,19,-65),(x,22,-65),2,S,8)
for z in (-70,-60): rod((-313,21,z),(-313,31,z),1.6,S,8)
rod((-313,30,-71),(-313,30,-59),1.6,S,8)
for x in (-317,-299): rod((x,-17,-65),(x,-20,-65),2.6,A,8)
group('Stock_Wood')

# Arc sweeps. Feed lip datum is 23 mm inside the well.
def magazine(long):
    rad=372 if long else 302
    body=P if long else A
    end=math.asin(((310 if long else 240)+23)/ (rad+33))
    def sweep(angles,a,b,w,c,m=body):
        loft([[(78+rad*(1-cos(t))+u*cos(t),y,-20+(u-rad)*sin(t))
               for u,y in [(a+c,w),(b-c,w),(b,w-c),(b,c-w),(b-c,-w),(a+c,-w),(a,c-w),(a,w-c)]]
              for t in angles],m)
    arc=[.095+(end-.125)*i/(7 if long else 6) for i in range(8 if long else 7)]
    sweep([.027]+arc+[end-.006],-31,31,12,3)
    for u in ((-20,0,20) if long else (-22,-7,7,22)):
        sweep(arc,u-3,u+3,14,1.8)
    for t in (.076,end-.04):
        sweep([t-.006,t+.006],-32,32,14,2)
    sweep([end-.021,end-.003,end],-33,33,15,2,body)
    box(78,-31,65,25.4,7,A,1)
    for s in (-1,1):
        side([(45.5,-31),(45.5,-20),(81,-20),(91,-26),(110.5,-26),(110.5,-31)],4,S,.8,s*10)
    box(78,-27,58,15,4,P,1)
    box(44,-39,8,14,6,S,.7)
    box(111,-35,9,13,7,S,.8)
    if long:
        sweep([.29,.302],-32,32,14.9,2)
    group('Magazine')
magazine(False)
mag30=models.pop()
mag30.name='Short'
magazine(True)
mag40=models.pop()
mag40.name='Long'
mag30.name='Magazine'
models.append(mag30)

side([(-65,-43),(-19,-43),(-24,-56),(-38,-73),(-54,-145),(-60,-152),(-102,-142),(-79,-73),(-66,-58)],30,P,4,seg=2)
side([(-101,-136),(-54,-142),(-55,-153),(-105,-144)],32,P,0)
for i in range(6):
    x,z=-58-i*2.7,-78-i*10
    side([(x-20,z+4),(x+18,z-3),(x+17,z-7),(x-21,z)],32,P,.85)
group('Grip_Poly')

# Folded shell, mag well, port, dimples, rails
shell=box(0,-18,240,34,50,A,1.6)
cut(shell,box(78,-39,68,28,42,A,1))
cut(shell,box(48,4,108,20,19,A,1.7,-13))
for s in (-1,1):
    cut(shell,box(74,-27,39,7,11,A,2,s*18.5))
    for x,z,r in [(-110,-8,4),(-97,-30,4),(-73,-10,3),(-38,-22,3.8),(9,-28,3.8),(32,-19,3),(109,-12,4),(96,-9,4),(110,-33,4)]:
        rod((x,16*s,z),(x,19*s,z),r,A,8,.85)
    box(-5,-41,212,1.5,2,S,.35,s*17)
# Raised dovetail and relieved saddle
side([(-113,-30),(-113,-14),(-95,-9),(-44,-9),(-36,-15),(6,-15),(6,-32),(-48,-32),(-55,-26),(-88,-26),(-97,-32)],5,A,1,19)
for z in (-26,-14):
    loft([[(x,y,z+d) for y,d in [(20,-2),(24,-4),(24,4),(20,2)]] for x in (-108,3)],S,.6)
for x in (-99,-61,-6): screw(x,-20,22)
# Selector, detent plate and projecting thumb shelf
rod((-51,-22,-9),(-51,-16,-9),9,A,16,1)
side([(-57,-5),(-51,0),(-32,-2),(12,-9),(57,-11),(67,-15),(66,-24),(23,-22),(-32,-16),(-54,-16)],3,A,1,-20)
side([(-39,-6),(45,-14),(51,-17),(12,-15),(-38,-10)],2,S,.5,-21.6)
box(59,-23,18,11,3,A,.7,-24)
screw(-51,-9,-22,5)
for z in (-28,-34): box(62,z,11,2,2,S,.4,-17)
# Bow and paddle
side([(-26,-42),(-21,-65),(-15,-72),(21,-72),(29,-66),(33,-43),(29,-43),(26,-64),(20,-69),(-14,-69),(-18,-64),(-22,-42)],13,A,.85)
box(35,-51,12,18,19,A,1)
side([(31,-52),(36,-51),(45,-70),(39,-72)],13,S,1)
screw(35,-53,-9)
box(-119,-23,5,36,41,S,1)
box(121,-5,9,38,44,A,2)
group('Receiver')
side([(-5,-41),(8,-41),(3,-50),(2,-57),(9,-65),(4,-65),(-3,-59),(-5,-53)],7,S,1)
group('Trigger')

tube(-11,106,3,14,S,20,1)
box(47,1,101,6,13,S,1,-13)
side([(58,6),(72,6),(77,-3),(58,-3)],27,A,1,-24)
rod((66,-31,1),(61,-49,3),5,A,12,.8,7)
rod((61,-48,3),(60,-52,3),7,S,12,1)
group('Bolt')

def cover(x,r,h):
    return [(x,y*r,h*z) for y,z in [(-1,5),(-1,13),(-.86,20),(-.53,26),(0,28),(.53,26),(.86,20),(1,13),(1,5)]]
lid=loft([cover(*t) for t in [(-120,17,.47),(-106,19,.95),(-92,19,1),(113,19,1),(120,18,.91)]])
cut(lid,box(53,5,122,22,21,A,2,-14))
for x in (-86,-48,-14,111):
    loft([cover(x+d,r,h) for d,r,h in [(-3,19,1),(0,20.3,1.06),(3,19,1)]])
box(-117,13,16,14,9,S,2)
group('DustCover')

tube(115,460,0,8.7,S,16,.6)
for a,c,r in [(119,165,14),(343,355,13),(370,391,12),(416,426,11),(450,458,12)]:
    tube(a,c,0,r,S,12,.6)
side([(368,4),(371,29),(386,30),(391,4)],18,A,2)
tube(371,389,24,10,A,14,1)
rod((347,0,-18),(449,0,-18),2.6,S,10)
tube(351,358,-16,5,A,12)
tube(424,435,-16,5,A,12)
for x,z in [(381,14),(349,4),(379,-4)]: screw(x,z,-11)
box(349,-6,9,38,38,A,2)
group('Barrel')
tube(160,380,24,10,S,10)
for x in (167,338,360):
    tube(x-5,x+5,24,13,A,10)
loft([oval(x,t,b,w,6) for x,t,b,w in [(174,35,12,16),(181,39,12,19),(325,39,12,19),(333,35,12,16)]],P)
for i in range(5):
    box(186+i*34,11,10,37,8,P,1)
side([(151,23),(155,31),(182,20),(180,16)],4,A,.7,-18)
screw(155,26,-20)
group('GasTube_Poly')
# Tangent slider and notched leaf
side([(113,2),(118,25),(128,32),(153,34),(165,27),(165,4)],31,A,2)
box(126,35,71,16,5,S,1)
for s in (-1,1):
    box(94,39,7,8,8,A,.8,s*6)
    box(131,36,13,6,12,A,.8,s*10)
    for i in range(4):box(127+i*2.7,36,1,1,8,S,0,s*13)
    for i in range(7):box(103+i*7,37.6,1,4,.4,A,0,s*5)
    screw(150,18,s*16,5)
box(131,39,12,19,4,A,.6)
group('SightRear')
tube(423,453,0,12,A,14,.8)
base=side([(408,6),(427,31),(429,38),(445,38),(451,6)],14,A,1.3)
cut(base,side([(417,10),(430,27),(439,27),(443,10)],25,A,1))
rod((436,-12,32),(436,12,32),6,S,16,.7)
ring(430,442,43,11,8.7,A,24)
rod((436,0,33),(436,0,43),1.8,S,10,0,1)
box(434,-12,16,12,10,A,1)
for x in (428,446): screw(x,0,-12)
group('SightFront')
# Oblique crown with a rolled edge
def crown(x,r,slope):
    return [(x-slope*r*sin(a),r*cos(a),r*sin(a)) for a in (i*pi/9 for i in range(18))]
loft([crown(*row) for row in [(460,10,0),(462,11,0),(500,11,.85),(501,10,.85),(501,6,.85),(500,5,.85),(460,5,0)]],S,loop=True)
group('Muzzle')
bpy.ops.object.select_all(action='SELECT')
bpy.ops.object.shade_smooth_by_angle(angle=math.radians(26),keep_sharp_edges=False)
print('Geometry',[(o.name,len(o.data.polygons)) for o in models+[mag40]],sum(len(o.data.polygons) for o in models),flush=True)

import numpy as np
import struct,zlib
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
        stamp=obj.name=='Receiver' and n.y>.999 and abs(p.y-17)<.01 and size[0]>50
        border=[e for f in faces for e in f.edge_keys
                if any(j not in group and n.dot(me.polygons[j].normal)<.91 for j in edges[e])]
        yield (obj,faces,dict(zip(verts,xy-low)),origin,u,v,size,stamp,border)

def pack(charts,limit):
    # Sort shelves by height, rotating long strips horizontally.
    for density in ([1.13,1.03,.94,.85,.76,.66,.55] if gun else [3.7,3.3,2.9,2.5,2.1,1.9,1.7,1.55,1.4,1.2,1.0]):
        rects=[]
        for chart in charts:
            obj,faces,coords,origin,u,v,size,stamp,border=chart
            scale=3.15 if stamp else density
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
    timber,bruise,patina=np.zeros((3,1024,1024),dtype='f')
    band=np.zeros((1024,1024),int)
    # Finish masks follow the projected charts, including the dilation margins.
    clean,phosphate,carrier,muzzle_mask,grip=np.zeros((5,1024,1024),bool)
    ink,contact,dust,soot,oil,detail=np.zeros((6,1024,1024),dtype='f')
    def sat(a):
        return np.clip(a,0,1)
    tone,finish_shift,tilt_u,tilt_v=np.zeros((4,1024,1024),dtype="f")
    # Vector die in the left trunnion face, read looking down -Y.
    def mark(X,Z):
        glyphs=['0603 0320 2043 4346','0026 2640 1131','0006 0636 3645 4544 4433 3303 2340',
                '0006 0640 4046','0006 0343 4046','0130 3041 4145 4536 3616 1605 0501',
                '0600 0040','0006 0636 3645 4541 4130 3000']
        d=X*0+99
        for k,g in enumerate(glyphs):
            for line in g.split():
                x,z,i,j=map(int,line)
                a,b=89-X-6*k-x,Z+14-z
                u,v=i-x,j-z
                q=sat((a*u+b*v)/(u*u+v*v))
                d=np.minimum(d,np.hypot(a-q*u,b-q*v))
        return sat(1.55-3*d)
    slivers=[]
    surfaces=[c for o in models for c in charts(o,slivers)]
    limit=1024-3*math.ceil(len(slivers)/341)
    for index,(obj,f) in enumerate(slivers):
        me=obj.data
        x0,y0=index%341*3,limit+index//341*3
        band[y0:y0+3,x0:x0+3]=[A,S,P,R,W].index(me.materials[f.material_index])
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
        material=[A,S,P,R,W].index(me.materials[faces[0].material_index])
        band[sl]=material
        detail[sl]=min(1,.24+.19*scale)
        if material==3:
            continue
        a=(np.arange(w)[None,:]+.5-pad[0])/scale
        b=(np.arange(h)[:,None]+.5-pad[1])/scale
        X,Y,Z=[origin[i]+a*u[i]+b*v[i] for i in range(3)]
        part=obj.name
        if material==4:
            # Continuous grain across chart boundaries, in assembled millimetres
            X,Y,Z=[p+d for p,d in zip((X,Y,Z),offset)]
            stock=part=='Stock_Wood'
            z=Z-(.17*X if stock else 0)
            wave=z+3*np.sin(.048*X+.09*z)+1.4*np.sin(.103*X-.2*z)
            vein=.54*wave+.19*Y+.018*Y**2
            ply=1.38*Y+.063*wave+1.6*np.sin(.032*X+.12*z)
            timber[sl]=12*np.sin(vein)+6*np.sin(3.1*vein)+13*np.cos(ply)-19*sat((np.sin(ply)-.74)*4)+5*np.sin(7*vein)
            patina[sl]=sat(1-abs(X+164)/53) if stock else sat(1-abs(X-221)/87)
            for cx,cz,r in [(-308,-37,2),(-297,-42,1),(-203,-23,1.6),(-346,-89,2.4),(137,-9,2),(247,-13,1.5),(264,-17,1),(320,-3,2)]:
                bruise[sl]+=sat(1-np.hypot((X-cx)*.43,Z-cz+.34*(X-cx))/r)
        if stamp: ink[sl]=mark(X,Z)
        clean[sl]=material==2
        if part=='Magazine': tone[sl]=-1
        grip[sl]=part=='Grip_Poly'
        phosphate[sl]=part in ('Barrel','Muzzle','Brake')
        carrier[sl]=part=='Bolt' and material==1
        muzzle_mask[sl]=part in ('Brake','Muzzle')
        if part=='Receiver':
            for cx,cz in [(-110,-8),(-97,-30),(-38,-22),(9,-28),(74,-27),(109,-12)]:
                dust[sl]+=sat(1-abs(np.hypot((X-cx)*(.25 if cx==74 else 1),Z-cz)-5)/4)
            dust[sl]+=sat(1-abs(Z+40)/3)
            oil[sl]=sat(1-abs(X+51)/38)
        if part in ('Bolt','Receiver','DustCover'):
            soot[sl]=(Y<0)*sat(1-np.hypot(np.maximum(abs(X-48)-39,0),Z-3)/16)*.76
        if part in ('Barrel','GasTube_Poly'):
            soot[sl]=sat(1-np.hypot(X-379,Z-19)/28)
        if part in ('Brake','Muzzle'):
            soot[sl]=sat(.36+sat((X-463)/38)*.65+sat((11-np.hypot(Y,Z))/2))
        if material==2:
            oil[sl]=.78 if part=='Grip_Poly' else .26
            dust[sl]=.48*sat(1-(abs(Y)-12)/4)
        if border:
            dist=np.full((h,w),1000.)
            for i,j in border:
                x0,y0=coords[i]
                dx,dy=coords[j]-coords[i]
                q=sat(((a-x0)*dx+(b-y0)*dy)/max(dx*dx+dy*dy,1e-12))
                dist=np.minimum(dist,np.hypot(a-x0-q*dx,b-y0-q*dy))
            # Smooth transitions and coplanar chart splits do not expose metal.
            strength={'Bolt':.87,'Receiver':.58,'Brake':.42,'Muzzle':.58,'Barrel':.4}.get(part,.68)
            contact[sl]=strength*sat(1-dist/max(1.25,1.45/scale))
            dust[sl]+=.25*sat(1-abs(dist-2)/2)
    rng=np.random.default_rng(74)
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
    base=layer([40,43,47],[60,63,66],[43,43,42],[25,25,24],[151,77,37])
    base+=tone[...,None]
    rough=layer(.48,.55,.59,.83,.47)+finish_shift
    metallic=layer(.69,.82,.01,0,0)
    variation=.32*small+.45*patch+.39*cloud
    nylon=clean & (band==2)
    base[nylon]=[38,37,38] 
    base[nylon & (tone==-1)]=[33,33,34]
    rough[nylon]=.69
    base[phosphate]=[56,60,61]
    metallic[phosphate]=.62
    rough[phosphate]=.6
    base[carrier]=[105,109,112]
    rough[carrier]=.32
    metallic[carrier]=.87
    variation[clean]=.32*small[clean]+.95*cloud[clean]
    variation[phosphate]*=2.35
    base+=(grain*layer(2,2,3,2,5)+variation*3.6)[...,None]*detail[...,None]
    rough+=(.019*grain+.033*variation)*detail
    height=(grain*layer(.014,.02,.145,.05,.024)+small*.009)*detail
    height[nylon]*=.52
    # Cluster abrasion in patches, with a softer burnished margin around chips.
    polymer=band==2
    polish=contact*sat(.64+.46*patch+.29*small+.17*grain)
    chips=sat((polish-.36)*2.1+.19*grain)*sat(contact*3)
    scuff=np.where(polymer,.36,1)
    scuff[nylon & ~grip]=.49
    wood=band==4
    base+=(timber-35*patina-47*bruise)[...,None]*[1,.74,.43]
    rough-=patina*.12
    height+=timber*.0015-bruise*.49
    scuff[wood]=.54
    base+=((polish*58+chips*76)*scuff)[...,None]
    rough-=polish*.13+chips*.045
    metallic+=(1-metallic)*sat(polish+chips)*(band<2)
    height-=chips*.083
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
    height-=ink*.47
    base+=(np.array([156,155,150])-base)*ink[...,None]
    rough+=ink*.09
    metallic*=1-.78*ink
    dy,dx=np.gradient(height)
    n=np.stack([tilt_u-dx,tilt_v-dy,np.ones_like(x)],axis=2)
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


root=D.parents[1]
import sys
only=globals().get('item')
groups=dict(DustCover='dustcover',GasTube_Poly='gastube',Handguard_Wood='handguard',Grip_Poly='pistolgrip',Stock_Wood='stock',Muzzle='muzzleDevice')
points=dict(Muzzle=(501,0,0),PistolGrip=(-65,0,-98),Handguard=(235,0,-29),Trigger=(2,0,-55),
    RearAperture=(94,0,43),FrontPost=(436,0,43),Mount_dustcover=(0,0,7),Mount_mount=(-52,24,-20),
    Mount_muzzle=(460,0,0),Mount_gastube=(160,0,24),Mount_handguard=(120,0,0),
    Mount_pistolgrip=(-42,0,-43),Mount_stock=(-120,0,-23),MagWell=(78,0,-43))
source={o.name:o for o in models}
all_objects=models+[mag40]
zero=(0,0,0)

def deliver():
    global models,D,out,gun
    gun=kind=='weapons'
    D=root/kind/id
    out=D/'textures_pbr'
    out.mkdir(exist_ok=True,parents=True)
    for o in all_objects: o.hide_render=True
    mag30.name='Short' if obj==mag40 else 'Magazine'
    mag40.name='Magazine' if obj==mag40 else 'Long'
    models=list(source.values()) if gun else [obj]
    for o in models:
        o.hide_render=False
        o.data=o.data.copy()
        for v in o.data.vertices: v.co-=Vector(offset)*.001
        o.data.update()
    counts={o.name:len(o.data.polygons) for o in models}
    total=sum(counts.values())
    assert (9000 if gun else 500)<=total<=budget and len(models)<=20,counts
    mat,maps=material(label)
    bpy.ops.object.select_all(action='DESELECT')
    for o in models:
        o.data.materials.clear()
        o.data.materials.append(mat)
        o.select_set(True)
    def save(file,data):
        (D/file).write_text(json.dumps(data,indent=2)+'\n')
    save('pbr.json',{n:maps for n in counts})
    bpy.ops.export_scene.fbx(filepath=str(D/(id+'.fbx')),use_selection=True,
        global_scale=STUDS_PER_METER,apply_unit_scale=False,bake_space_transform=True,
        axis_forward='-Z',axis_up='Y',use_triangles=True,path_mode='COPY',embed_textures=True,bake_anim=False,add_leaf_bones=False)
    
    # Check the actual serialized geometry with the Blender FBX importer.
    origins={o.name:o.location.copy() for o in models}
    bpy.ops.object.select_all(action='DESELECT')
    bpy.ops.import_scene.fbx(filepath=str(D/(id+'.fbx')),global_scale=1/STUDS_PER_METER,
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
            assert all(0<=t<=1 for p in triangle for t in p)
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
    
    rig=dict(units='meters',axes=dict(forward='+X',up='+Z',left='+Y'),fbx_studs_per_meter=3.57,
        bboxMin=list(lo),bboxMax=list(hi),points={n:[x/1000 for x in p] for n,p in pts.items()},groups=groups if gun else {})
    save('rig.json',rig)
    read=json.loads((D/'rig.json').read_text())
    assert read['bboxMin']==list(lo) and read['bboxMax']==list(hi)
    expected=set('Receiver Bolt Trigger Barrel SightFront SightRear Magazine'.split())|set(groups) if gun else {mesh}
    assert {o.name.split('.')[0] for o in check}==set(counts)==expected
    required='Muzzle PistolGrip Handguard Trigger RearAperture FrontPost Mount_dustcover Mount_mount Mount_muzzle Mount_gastube Mount_handguard Mount_pistolgrip Mount_stock' if gun else 'Mount '+extra
    assert set(required.split())<=set(read['points'])
    raw=(D/(id+'.fbx')).read_bytes()
    assert all((D/p).read_bytes() in raw for p in maps.values())
    bpy.ops.object.delete()
    (D/'CHECKS.md').write_text(f"""# {id} | PASS

Blender 5.3 FBX reimport at reciprocal scale (3.57 studs per metre).

- {total:,} triangles within {('9,000 to ' if gun else '')}{budget:,}. Mesh count {len(counts)}. Exact names verified.
- Full precision bboxMin and bboxMax match reimported world vertices in metres.
- Required points verified including {', '.join(required.split())}.
- One UV layer. All {total:,} UV triangles have positive area and stay in the unit square. No overlaps across the entire set.
- Four embedded 1024 x 1024 PNGs. OpenGL normals. See pbr.json for mesh assignments.

| Mesh | Triangles | Swap group |
| --- | ---: | --- |
"""+''.join(f"| {n} | {t} | {rig['groups'].get(n,'')} |\n" for n,t in counts.items()))
    if '--check' not in sys.argv: render((lo+hi)/2,hi-lo)
    for o in models: o.data=originals[o]

scene.render.engine='CYCLES'
scene.cycles.samples=5
scene.render.threads_mode='FIXED'
scene.render.threads=6
scene.cycles.use_denoising=True
scene.render.resolution_x=1550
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

def render(center,size):
    cam.data.clip_start=.005
    width=max(size.x*1.34,size.z*1.42)
    views=[('preview_34',center+Vector((.65,1.2 if mesh=="Stock_Wood" else -1.2,.43))*width,center,width)]
    if gun:
        views=[('preview_34',(.83,-1.19,.4),(.139,0,-.096),1.08),
               ('preview_left',(.07,2,-.113),(.07,0,-.113),1.04),
               ('closeup',(.17,.61,.12),(.04,0,-.019),.41),
               ('fp_view',(-.407,-.106,.102),(.18,.104,.01),1)]
    for view,pos,target,width in views:
        cam.location=pos
        aim(cam,target)
        cam.data.type='ORTHO' if view=='preview_left' else 'PERSP'
        cam.data.ortho_scale=width
        cam.data.lens=55
        if view=='fp_view': cam.data.angle=math.radians(65)
        scene.render.resolution_y=(870 if view in ('fp_view','closeup') else 740) if gun else (1550 if kind=='mags' else 900)
        scene.render.filepath=str(D/(view+'.png'))
        bpy.ops.render.render(write_still=True)

originals={o:o.data for o in all_objects}
for kind,id,label,mesh,offset,pts,budget,extra in [
    ('weapons','vk47_bastion','Bastion','',zero,points,12000,''),
    ('mods','hg_vk_wood','Lower','Handguard_Wood',points['Mount_handguard'],dict(Mount=zero,LeftGrip=(115,0,-29)),800,'LeftGrip'),
    ('mods','stock_vk_wood','Stock','Stock_Wood',points['Mount_stock'],dict(Mount=zero,Mount_buttpad=(-250,0,-37)),1000,'Mount_buttpad'),
    ('mags','mag_vk47_30','Mag30','Magazine',(78,0,-20),dict(Mount=zero),1000,''),
    ('mags','mag_vk47_40','Mag40','Magazine',(78,0,-20),dict(Mount=zero),1000,'')]:
    if only and only!=id: continue
    obj=mag40 if id.endswith('_40') else source.get(mesh)
    deliver()



