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
bpy.ops.uv.smart_project(angle_limit=math.radians(63), island_margin=.001)
bpy.ops.object.mode_set(mode='OBJECT')
bpy.ops.object.shade_smooth_by_angle(angle=math.radians(38),keep_sharp_edges=False)
counts = {}
for o in models:
    o.data.calc_loop_triangles()
    counts[o.name]=len(o.data.loop_triangles)
assert sum(counts.values()) < 18000, counts
print('Triangles',counts,sum(counts.values()),flush=True)

def write_rig():
    depsgraph = bpy.context.evaluated_depsgraph_get()
    evaluated = [obj.evaluated_get(depsgraph) for obj in models]
    low, high = bounds(obj.matrix_world @ v.co for obj in evaluated for v in obj.data.vertices)
    points_mm = {
        'MagWell': (-50.5,0,-79),
        'Port': (14,-13.5,36.25),
        'RearAperture': rear,
        'FrontPost': front,
        'Muzzle': muzzle,
        'PistolGrip': (palm_lo + palm_hi) / 2,
        'Handguard': support,
        'Trigger': trigger,
        'Mount_optic': optic,
        'Mount_muzzle': muzzle_mount,
        'Mount_grip': grip_mount,
        'Mount_stock': stock_mount,
        'Mount_handguard': handguard_mount,
        'Mount_tactical': tactical,
    }

    def rounded(coords):
        return [round(c, 4) or 0.0 for c in coords]

    points = {name: rounded(c * MM for c in xyz) for name, xyz in points_mm.items()}
    points['Port'] = [c*MM for c in points_mm['Port']]
    rig = {
        'units': 'meters',
        'axes': {'forward': '+X', 'up': '+Z', 'left': '+Y'},
        'fbx_studs_per_meter': STUDS_PER_METER,
        'groups': {},
        'bboxMin': list(low), 'bboxMax': list(high),
        'bbox_min': list(low), 'bbox_max': list(high),
        'points': points,
        'notes': {
            'Mount_stock': 'No stock socket. Rear face of the frame tang.',
            'Mount_handguard': 'No separate handguard. Front of the dust cover.',
            'Mount_optic': 'No optic cut. Flat slide roof behind the port.',
            'Mount_muzzle': 'No threads. Barrel shoulder at the crown.',
            'Mount_grip': 'No dedicated foregrip socket. Underside of the accessory rail.',
        },
    }
    (D/'rig.json').write_text(json.dumps(rig, indent=2) + '\n', encoding='utf8')
    for name, point in points.items():
        print(name, point, flush=True)

# Shared finish swatches below a bank of roll-mark strips. UVs overlap
# intentionally on parts sharing a finish.
import numpy as np
rng=np.random.default_rng(9)
pixels=np.ones((1024,1024,4),dtype=np.float32)
swatches={m:i for i,m in enumerate([A,P,S,R,B,W])}
def grain(mat,y,x,h,w):
    noise=rng.normal(0,.067 if mat in (P,R) else .034,(h,w,1))
    if mat in (A,S,W):
        noise+=rng.normal(0,.019,(h,1,1))
    pixels[y:y+h,x:x+w,:3]=np.array(mat.diffuse_color[:3])*(1+noise)
for m,i in swatches.items():
    grain(m,i//3*256,i%3*340,256,340)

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
atlas={}
for i,(mat,base,x,y,z,w,h,txt,top) in enumerate(labels):
    u,v=i%2*512,512+i//2*72
    grain(base,v,u,72,512)
    k=min(480/w,58/h)
    scale=min(.72*h*k/7,.90*w*k/(6*len(txt)-1))
    yy,xx=np.mgrid[0:72,0:512]
    mask=np.zeros_like(xx,dtype=float)
    for j,ch in enumerate(txt):
        if ch==' ':
            continue
        X=(xx-256)/scale+3*(len(txt)-1)-6*j+2
        Y=(36-yy)/scale+3
        for path in font[ch].split():
            pts=list(zip(map(int,path[::2]),map(int,path[1::2])))
            for (a,b),(c,d) in zip(pts,pts[1:]):
                dx,dy=c-a,d-b
                t=np.clip(((X-a)*dx+(Y-b)*dy)/(dx*dx+dy*dy),0,1)
                dist=np.hypot(X-a-t*dx,Y-b-t*dy)
                mask=np.maximum(mask,np.clip(.5+scale*((.56 if ch=='@' else .39)-dist),0,1))
    strip=pixels[v:v+72,u:u+512,:3]
    strip*=1-.85*np.roll(mask,-1,axis=0)[:,:,None]
    ink=(.20,.22,.23) if base!=P else (.15,.16,.17)
    strip[:]=strip*(1-mask[:,:,None])+np.array(ink)*mask[:,:,None]
    atlas[mat]=(base,x,y,z,k,u+256,v+36,top)

tex=D/'textures'/'tesk.png'
tex.parent.mkdir(exist_ok=True)
img=bpy.data.images.new('Tesk',1024,1024,alpha=False,float_buffer=True)
img.pixels.foreach_set(pixels.ravel())
img.filepath_raw=str(tex)
img.file_format='PNG'
img.save()
img=bpy.data.images.load(str(tex))
for m in swatches:
    tree=m.node_tree
    node=tree.nodes.new('ShaderNodeTexImage')
    node.image=img
    tree.links.new(node.outputs['Color'],tree.nodes.get('Principled BSDF').inputs['Base Color'])
for o in models:
    me=o.data
    if o.name=='Slide':
        # Keep the machined flats planar across the stamps. Pick out the
        # narrow lips of the raked cuts with a rubbed steel finish.
        for f in me.polygons:
            p=f.center*1000
            if abs(f.normal.y)>.999:
                f.use_smooth=False
            if (12.27<abs(p.y)<12.44 and .4<abs(f.normal.y)<.9
                    and (p.x<-23 or 66<p.x<103) and -9<p.z<6
                    and f.area<.000009):
                f.material_index=me.materials.find(W.name)
    uv=me.uv_layers.active.data
    for f in me.polygons:
        mat=me.materials[f.material_index]
        if mat in atlas:
            base,x,y,z,k,u,v,top=atlas[mat]
            if base not in me.materials[:]:
                me.materials.append(base)
            f.material_index=me.materials.find(base.name)
            for l in f.loop_indices:
                p=(o.matrix_world @ me.vertices[me.loops[l].vertex_index].co)*1000
                dx=(p.x-x)*(-1 if y>0 and not top else 1)
                dy=p.y-y if top else p.z-z
                uv[l].uv=((u+dx*k)/1024,(v+dy*k)/1024)
        else:
            i=swatches[mat]
            for l in f.loop_indices:
                a,b=uv[l].uv
                uv[l].uv=((i%3*340+4+a*330)/1024,(i//3*256+4+b*246)/1024)
    for i in reversed(range(len(me.materials))):
        if me.materials[i] in atlas:
            me.materials.pop(index=i)

write_rig()
bpy.ops.export_scene.fbx(filepath=str(D/'p9_warden.fbx'),use_selection=True,
    path_mode='COPY',embed_textures=True,global_scale=STUDS_PER_METER,apply_unit_scale=False,bake_space_transform=True,
    axis_forward='-Z',axis_up='Y',use_triangles=True,bake_anim=False,add_leaf_bones=False)

# Read the file back with the paired FBX importer. The exporter writes
# stud coordinates and the importer restores the Blender axis basis.
bpy.ops.object.select_all(action='DESELECT')
bpy.ops.import_scene.fbx(filepath=str(D/'p9_warden.fbx'),global_scale=1/STUDS_PER_METER,
                         use_image_search=False)
copies=bpy.context.selected_objects
assert len(copies)==len(counts)
for o in copies:
    assert len(o.data.polygons)==counts[o.name.split('.')[0]]
    assert len(o.data.uv_layers)==1
    assert (o.location-bpy.data.objects[o.name.split('.')[0]].location).length<1e-6
    for m in o.data.materials:
        assert any(n.type=='TEX_IMAGE' and n.image for n in m.node_tree.nodes)
lo,hi=bounds(o.matrix_world @ v.co for o in copies for v in o.data.vertices)
rig=json.loads((D/'rig.json').read_text())
for key,old,value in [('bboxMin','bbox_min',lo),('bboxMax','bbox_max',hi)]:
    print('FBX',key,list(value),flush=True)
    assert (Vector(rig[key])-value).length<1e-6
    rig[key]=rig[old]=list(value)
(D/'rig.json').write_text(json.dumps(rig,indent=2)+'\n',encoding='utf8')
for o in copies:
    bpy.data.objects.remove(o,do_unlink=True)

scene.render.engine='CYCLES'
scene.cycles.samples=10
scene.cycles.use_denoising=True
scene.render.resolution_x=1600
scene.render.resolution_y=900
scene.render.resolution_percentage=100

scene.world=bpy.data.worlds.new('Studio')
scene.world.color=(.31,.31,.31)
if not scene.world.use_nodes:
    scene.world.use_nodes=True
scene.world.node_tree.nodes.get('Background').inputs[0].default_value=(.24,.24,.24,1)
scene.view_settings.view_transform='AgX'
scene.view_settings.look='AgX - Medium High Contrast'
def aim(o,p):
    o.rotation_euler=(Vector(p)-o.location).to_track_quat('-Z','Y').to_euler()
for pos,power,size in [((.2,-.55,.8),12,.75),((-.5,-.4,-.23),3,.55),((.3,.4,.45),19,.55)]:
    bpy.ops.object.light_add(type='AREA',location=pos)
    light=bpy.context.object
    light.data.energy=power
    light.data.size=size
    aim(light,(.05,0,0))
bpy.ops.object.camera_add()
cam=scene.camera=bpy.context.object
for view,pos in [('side',(0,-2,0)),('left',(0,2,0)),('34',(.187,-.295,.115)),('top',(0,0,2))]:
    center=Vector((.038 if view=='34' else .024,0,{'top':.03,'34':-.005,'side':-.018,'left':-.018}[view]))
    cam.location=center+Vector(pos)
    aim(cam,center)
    cam.data.type='PERSP' if view=='34' else 'ORTHO'
    cam.data.ortho_scale=.222 if view=='top' else .266
    cam.data.lens=51
    scene.render.filepath=str(D/('preview_'+view+'.png'))
    bpy.ops.render.render(write_still=True)


import shutil
shutil.copyfile(D/'preview_side.png',D/'preview_right.png')
readme = D/'README.md'
doc = readme.read_text(encoding='utf8')
table = ''.join(f'| {name} | {n:,} |\n' for name,n in counts.items())
table += f'| **Total** | **{sum(counts.values()):,}** |'
readme.write_text(doc[:doc.index('| Receiver |')] + table +
                  doc[doc.index('\n',doc.index('| **Total**')):], encoding='utf8')
