"""Tesk Hornet family. Shared geometry and atlas routines adapted from Bramble."""
import bpy, bmesh, json, math
from mathutils import Vector
from pathlib import Path
from math import sin, cos, pi
D = Path(globals().get('target',__file__)).resolve().parent
item=D.name
weapon=item=='t9_hornet'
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
limits={'mag_t9_15':600,'mag_t9_30':800,'mag_t9_50':1400,'mount_claw_hornet':800,'t9_hornet':11000}
def magazine(capacity):
    # Straight insertion section, progressively curved lower stamping.
    drum=capacity==50
    # Account for the rear corner of the canted floor plate.
    depth=76 if drum else 46+({15:120,30:220}[capacity]-46)/(1+.0027*17.5)
    m=P if drum else A
    def sweep(ds,a,b,w,c,mat,y=0):
        rows=[]
        for d in ds:
            t=max(0,d-46)
            rows.append([(x+.00135*t*t,y+j,-d+.0027*t*x) for x,j in section(a,b,w,c)])
        loft(rows,mat)
    ds=[8,45]+([79,113,147,181] if capacity==30 else [80] if capacity==15 else [])+[depth-5]
    sweep(ds,-16,16,10.7,3,m)
    for s in (-1,1):
        side([(-15,-10),(-15,-2),(-12,0),(6,0),(10,-5),(15,-7),(15,-10)],3,m,.65,8*s)
        for x in ([-8,6] if not drum else [0]):
            sweep(ds[1:],x-2.6,x+2.6,.95,.75,m,11*s)
    box(0,-6,26,13,4,S,.8)
    sweep([36,40],-16.5,16.5,11.6,3,m)
    if not drum:
        sweep([depth-7,depth-2,depth],-17.5,17.5,12,3,S)
        box(-16,-23,2,9,5,S,.45)
    else:
        def wheel(y,t,r,mat,n=26,b=0):
            rod((0,y-t/2,-125),(0,y+t/2,-125),r,mat,n,b)
        wheel(0,52,55,P,24,1.8)
        for s in [-1,1]:
            wheel(26*s,3,49,R)
            wheel(28*s,2,43,P)
            wheel(29*s,2,15,A,16)
            wheel(30*s,1,7,S,6)
            for i in range(6):
                a=i*pi/3
                rod((19*cos(a),29*s,-125+19*sin(a)),(40*cos(a),29*s,-125+40*sin(a)),2,P,5)
    if weapon:
        for o in parts:
            for v in o.data.vertices:
                v.co+=Vector((65,0,45))
    group('Magazine_Poly' if drum else 'Magazine')

if item.startswith('mag_'):
    magazine(int(item[-2:]))
elif item=='mount_claw_hornet':
    # Low bridge with opposed hooked feet and paired throw levers.
    box(0,9,120,28,8,Rail,1.5)
    box(0,4,112,21,8,Rail,1)
    box(0,15,120,16,5,Rail,.8)
    for i in range(12):
        loft([[(x,y,z) for y,z in [(-8,17),(-11,20),(-9,22),(9,22),(11,20),(8,17)]] for x in (i*10-58,i*10-52)],Rail)
    for x in (-44,44):
        for s in [-1,1]:
            loft([[(u,s*y,z) for y,z in [(11,7),(18,7),(18,-23),(17,-28),(16,-18),(12,-10),(12,-8),(14,-7)]] for u in (x-7,x+7)],A)
        rod((x,-16,-7),(x,-21,-7),6,S,8,1)
        box(x*.77,-8,24,3,5,A,.8,-21)
    group('Mount')
    points['Mount_optic']=(0,0,22)
else:
    magazine(30)

    # Stamped upper and recessed bolt window.
    shell=tube(-110,119,50,16,A,24,1)
    cut(shell,box(57,52,55,18,14,A,2,-16))
    tube(26,90,50,11,S,16)
    box(52,52,34,2,5,S,.7,-11)
    box(4,36,228,30,22,A,3)
    for s in (-1,1):
        for z in [33,43]:
            box(-7,z,195,4,4,A,1.4,s*15)
        box(-15,38,151,1,5,R,.4,s*15)
        for x in [-47,-3,41]:
            side([(x-8,57),(x-7,65),(x+7,65),(x+8,57),(x+4,55),(x-4,55)],6,A,.8,s*10)
            box(x,57,12,2,2,R,.4,s*13)
        label('TESK',-48,16.04*s,50,24,6)
    box(65,13,41,31,53,A,3)
    box(65,-11,44,34,8,A,1.5)
    for s in (-1,1):
        box(66,10,26,2,25,A,.95,15*s)
        box(66,10,20,1,19,A,.45,16*s)
        label('T-9',66,16.55*s,12,15,5)
    box(40,5,8,18,27,A,2)
    box(36,-8,8,14,12,S,1)
    tube(-110,-90,50,18,A,20,1)
    box(-100,31,20,35,29,A,2)
    # Cocking tube with a through-cut track and forward stop.
    track=tube(106,293,69,9,A,16,.7)
    cut(track,box(194,69,124,13,6,A,1,10))
    tube(128,260,69,5,R,12)
    tube(283,295,69,10,S,16,1)
    for x,z,w in [(-98,27,18),(33,18,17),(98,36,17),(-69,14,17)]:
        for s in [-1,1]:
            rod((x,s*(w-2),z),(x,s*(w+1),z),4,S,12,.55)
            rod((x,s*(w+.9),z),(x,s*(w+1.3),z),2,A,8)
    group('Receiver')
    rod((246,3,69),(246,28,69),3,S)
    box(245,69,18,23,11,P,3,29,2)
    for i in range(4):
        box(240+i*3,69,1,18,10,P,.3,30)
    group('ChargingHandle')
    tube(110,311,50,9,S,20,.6)
    tube(278,300,50,12,S,20,1)
    group('Barrel')
    ring(300,326,50,10,4.6,S,24)
    ring(325,330,50,9,4.6,A,24)
    for i in range(3):
        a=i*2*pi/3
        loft([[(x,y*cos(a)-z*sin(a),50+y*sin(a)+z*cos(a)) for y,z in [(-5,8),(5,8),(4,14),(-4,14)]] for x in [303,313]],S,.75)
    group('Muzzle')
    # Fixed tapered butt with sling recess and ribbed heel.
    def furniture(rows,mat):
        loft([[(x,y,z) for z,y in section(low,high,w,c)] for x,low,high,w,c in rows],mat)
    furniture([(-342,-46,58,18,8),(-330,-45,60,21,10),(-188,12,63,18,8),(-150,20,64,16,7),(-110,15,64,16,6)],P)
    furniture([(-350,-45,56,17,7),(-348,-48,59,20,9),(-339,-47,59,20,9)],R)
    for z in range(-34,50,7):
        box(-350,z,1.6,29,3,R,.6)
    for s in [-1,1]:
        box(-302,19,17,3,35,R,1,20*s)
        box(-302,19,6,3,31,S,1,22*s)
    group('Stock_Poly')
    furniture([(118,19,60,18,7),(126,18,61,21,9),(253,25,60,18,8),(272,20,60,20,9),(278,22,60,19,8)],P)
    for s in [-1,1]:
        for i in range(9):
            x=138+i*13
            y=s*(20.8-i*.3)
            loft([[(x+dx,y+s*dy,z) for dx,dy in [(0,-1.5),(1,1),(3,1),(4,-1.5)]]
                  for z in (30+i*.5,51)],P)
    rod((270,-21,40),(270,21,40),4,S,12,.55)
    group('Handguard_Poly')
    side([(-98,31),(47,31),(45,0),(26,0),(24,8),(-21,8),(-31,-5),(-72,-2),(-81,9),(-98,11)],32,P,3,0,2)
    side([(-73,6),(-25,7),(-28,-11),(-56,-86),(-96,-86),(-94,-74),(-71,-16)],32,P,5,0,2)
    side([(-96,-88),(-94,-79),(-55,-79),(-53,-88)],34,P,2)
    for s in [-1,1]:
        side([(-69,-13),(-33,-13),(-57,-76),(-90,-76)],3,P,1,s*16)
        rod((-49,17,15),(-49,21,15),8,A,16,1) if s==1 else rod((-49,-17,15),(-49,-19,15),7,S)
    side([(-53,16),(-48,20),(-23,9),(-22,4),(-30,4)],6,A,1,22)
    side([(-32,-12),(-22,-18),(16,-18),(23,-13),(25,9),(32,9),(30,-16),(20,-24),(-26,-24),(-36,-18)],14,P,1.7)
    group('Lower_Poly')
    side([(-6,11),(4,11),(-2,1),(-1,-6),(5,-13),(2,-14),(-6,-8),(-9,0)],8,S,1)
    group('Trigger')
    side([(279,48),(295,48),(292,85),(285,88),(280,77)],17,A,1.5)
    ring(282,292,94,14,11,A,28)
    side([(284,82),(290,82),(288,94),(286,94)],2.3,S,.3)
    group('SightFront')
    box(-78,68,39,26,8,A,2)
    rod((-78,0,71),(-78,0,79),14,S,24,1)
    # Hollow rotary diopter, opposed sight holes.
    drum=loft([[(-78+r*cos(i*pi/16),r*sin(i*pi/16),z) for i in range(32)] for z,r in [(78,12),(99,12),(99,9),(78,9)]],A,loop=True)
    cut(drum,tube(-94,-62,94,2.7,A,12))
    cut(drum,rod((-78,-16,93),(-78,16,93),3.7,A,12))
    for i in range(16):
        a=i*pi/8
        rod((-78+12*cos(a),12*sin(a),80),(-78+12*cos(a),12*sin(a),87),1,S,6)
    group('SightRear')
    groups={'Handguard_Poly':'handguard','Stock_Poly':'stock'}
    points=dict(Muzzle=(330,0,50),PistolGrip=(-62,0,-43),Handguard=(198,0,22),Trigger=(-2,0,0),
        RearAperture=(-90,0,94),FrontPost=(287,0,94),Mount_mount=(-3,0,66),Mount_muzzle=(313,0,50),
        Mount_handguard=(118,0,40),Mount_stock=(-110,0,50),MagWell=(65,0,-15))

expected={'Receiver','Magazine','Muzzle','SightRear','SightFront','Trigger','ChargingHandle','Stock_Poly','Handguard_Poly','Lower_Poly','Barrel'} if weapon else {'Mount' if item.startswith('mount') else 'Magazine_Poly' if item.endswith('_50') else 'Magazine'}
required=set('Muzzle PistolGrip Handguard Trigger RearAperture FrontPost Mount_mount Mount_muzzle Mount_handguard Mount_stock'.split()) if weapon else ({'Mount','Mount_optic'} if item.startswith('mount') else {'Mount'})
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
    for density in np.arange(1.45 if weapon else 4.5,.3,-.1):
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
        if part=='Receiver':
            soot[sl]=(Y<0)*sat(1-abs(np.maximum(abs(X-57)-28,abs(Z-52)-7))/9)
            dust[sl]=.75*sat(1-abs(Z-40)/4)
        elif part=='Handguard_Poly':
            oil[sl]=sat(1-abs(X-185)/80)
            dust[sl]=sat(1-abs(Z-57)/5)
        elif part=='Muzzle':
            muzzle_mask[sl]=True
            soot[sl]=.24+.8*sat((X-312)/18)+.6*sat((9-np.hypot(Y,Z-50))/3)
        elif part=='Lower_Poly':
            grip[sl]=(X<-32)&(Z<-13)
            oil[sl]=grip[sl]*sat(1-abs(Z+48)/54)
        elif part.startswith('Magazine'):
            dust[sl]=.6*sat(1-abs(Z+(15 if weapon else 40))/4)
            contact[sl]*=.9
        elif part=='Mount':
            dust[sl]=.8*sat(1-abs(Z-17)/2)
        elif part=='Stock_Poly':
            oil[sl]=.7*sat(1-abs(X+225)/85)*sat((Z-40)/14)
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
    base=layer([45,47,50],[65,66,65],[34,35,36],[23,23,22],[42,43,45])
    base+=tone[...,None]
    rough=layer(.5,.53,.69,.83,.47)
    metallic=layer(.48,.74,0,0,.65)
    mottling=.44*small+.51*patch+.39*cloud
    base+=(3.4*mottling+2.6*grain)[...,None]
    rough+=.032*mottling+.031*grain
    wear=sat(contact*(1.02+.72*patch+.58*small+.38*grain)-.44)
    wear*=layer(1,.76,.87,.7,1)
    exposed=layer([180,178,175],[159,158,153],[82,82,80],[54,53,51],[202,201,196])
    base+=(exposed-base)*wear[...,None]
    metallic+=wear*layer(.52,.25,0,0,.35)
    rough-=wear*.17
    height=grain*layer(.05,.057,.078,.09,.045)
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
mat,maps=material('Hornet' if weapon else item)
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
views=[('preview_34',(.55,-.94,.39),(-.012,0,-.021),.8),
    ('preview_left',(0,2,0),(-.01,0,-.024),.76),
    ('closeup',(-.08,.46,.16),(.013,0,.033),.34),
    ('fp_view',(-.388,-.098,.088),(.02,.032,.066),.68)] if weapon else [
    ('preview_34',Vector((.49,-1,.35)).normalized()*max(hi-lo)*(2.65 if item.startswith('mag') else 1.94),mid,.2)]
for view,pos,center,width in views:
    cam.location=Vector(center)+Vector(pos)
    aim(cam,center)
    cam.data.type='PERSP' if view in {'preview_34','fp_view'} else 'ORTHO'
    cam.data.ortho_scale=width
    cam.data.clip_start=.01
    cam.data.lens=55
    if view=="fp_view":
        cam.data.angle=math.radians(65)
    scene.render.resolution_y=850 if weapon else 1100
    scene.render.filepath=str(D/(view+'.png'))
    bpy.ops.render.render(write_still=True)


total=sum(counts.values())
assert (8000 if weapon else 300 if item.startswith('mount') else 500)<=total<=limits[item]
assert len(counts)<=20
if weapon:
    assert counts['Handguard_Poly']<=600 and counts['Stock_Poly']<=900 and counts['Magazine']<=800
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

