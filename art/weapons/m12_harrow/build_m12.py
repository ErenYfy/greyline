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

def group(name):
    bpy.ops.object.select_all(action='DESELECT')
    for o in parts:
        o.select_set(True)
    bpy.context.view_layer.objects.active = o = parts[0]
    if len(parts)>1:
        bpy.ops.object.join()
    parts.clear()
    o.name = o.data.name = name
    for v in o.data.vertices:
        v.co *= MM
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
profile([(-339,-348,18.5,-86,40),(-335,-344,19,-86,41)],A)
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
    panels.append(side(outline,1.1,R,0,sign*14.75))
    for j in range(10):
        z=-43+j*5
        for i in range(3+(j%2)):
            x=-104+.35*(z+43)+5*(i-1-(j%2)*.5)
            solid([(x+dx,sign*15.25,z+dz) for dx,dz in
                   [(-1.6,0),(0,1.9),(1.6,0),(0,-1.9)]]+[(x,sign*15.85,z)],
                  [(0,1,2,3)]+[(k,(k+1)%4,4) for k in range(4)],R)
palm_lo,palm_hi=bounds(v.co for o in panels for v in o.data.vertices)
joint=side([(-58,12),(-50,12),(-27,65),(-33,65),(-37,63)],37,A,1.3,seg=2)
stock_mount=center(joint)
# Forged housing, pitched rear tang and radiused shoulders
shell=loft([[(x-k*t,y,12+t*57) for y,t in
    [(-12,0),(12,0),(17,.05),(19,.12),(19,.77),(18,.86),(15,.94),
     (10,.99),(7,1),(-7,1),(-10,.99),(-15,.94),(-18,.86),(-19,.77),
     (-19,.12),(-17,.05)]] for x,k in [(-52,-25),(-21,0),(184,0)]],A,.7)
cut(shell,side([(68,42),(73,37),(164,37),(169,42),(169,58),(165,62),(75,62),(68,56)],18,A,2,-16))
box(118,49,108,5,30,R,1,-9)
side([(70,44),(76,39),(158,39),(166,44),(166,60),(77,60),(70,55)],8,S,1.5,-11)
box(147,50,37,3,6,A,.8,-15)
box(160,50,13,3,4,S,.6,-16)
cut(shell,box(109,14,105,29,21,A,4,seg=2))
box(109,22,104,28,5,R,2)
box(107,19,94,23,5,S,2)
box(115,16.7,64,10,2,A,.8)
optic=center(box(67,69,178,11,2,S,.6))
optic.z=extents(parts[-1])[1].z
for x in [-12,19,117,146]:
    rod((x,0,69),(x,0,70.3),2.6,A,10)
for s in (-1,1):
    for x,z,r in [(-24,28,4),(36,24,4),(52,48,3),(173,27,3)]:
        rod((x,s*17,z),(x,s*20,z),r,S,10)
        rod((x,s*19.9,z),(x,s*20.2,z),r*.48,A,8)
    side([(-22,55),(-14,59),(40,59),(31,54)],2,S,.5,s*18)
# Trigger plate, safety, release lever and curved shoe
box(0,12,100,29,10,A,2)
side([(-41,12),(-29,9),(-25,-8),(-21,-13),(-14,-16),(16,-16),(24,-13),(28,-8),(32,9),
      (46,10),(40,-7),(36,-14),(29,-20),(19,-23),(-15,-23),(-24,-21),(-30,-17),(-36,-9)],15,A,1.5,seg=2)
rod((-31,-15,6),(-31,12,6),5,S,12,.8)
side([(-45,9),(-36,8),(-40,-8),(-51,-13),(-53,-9)],8,S,1,10)
shoe=[(-5,12),(7,12),(2,3),(2,-3),(10,-12),(5,-12),(-4,-6),(-6,1)]
side(shoe,7,S,1)
trigger=Vector((shoe[2][0],0,(shoe[2][1]+shoe[3][1])/2))
# Bore axis 52, magazine axis 22
def turn(rows,z,m=S,n=24):
    return loft([[(x,r*cos(i*2*pi/n),z+r*sin(i*2*pi/n)) for i in range(n)]
                 for x,r in rows],m,loop=True)
barrel=turn([(155.1,15),(199,15),(206,14),(254,12),(617,12),(617,9.3),
             (155.1,9.3)],52)
muzzle_mount=end_center(barrel)
tube(181,193,52,16,A,16,.8)
tube(185,190,52,16.6,S,20)
tube(181,586,22,12.5,A,24)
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
group('Receiver')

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
group('Magazine')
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
group('Pump')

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
assert sum(counts.values()) < 10000, counts
print('Triangles',counts,sum(counts.values()),flush=True)

def write_rig():
    depsgraph = bpy.context.evaluated_depsgraph_get()
    evaluated = [obj.evaluated_get(depsgraph) for obj in models]
    low, high = bounds(obj.matrix_world @ v.co for obj in evaluated for v in obj.data.vertices)
    points_mm = {
        'RearAperture': rear,
        'FrontPost': front,
        'Muzzle': muzzle,
        'PistolGrip': (palm_lo + palm_hi) / 2,
        'Handguard': contacts[6],
        'Trigger': trigger,
        'Mount_optic': optic,
        'Mount_muzzle': muzzle_mount,
        'Mount_grip': contacts[10],
        'Mount_stock': stock_mount,
        'Mount_handguard': handguard_mount,
        'Mount_tactical': tactical,
    }

    def rounded(coords):
        return [round(c, 4) or 0.0 for c in coords]

    points = {name: rounded(c * MM for c in xyz) for name, xyz in points_mm.items()}
    rig = {
        'units': 'meters',
        'axes': {'forward': '+X', 'up': '+Z', 'left': '+Y'},
        'fbx_studs_per_meter': STUDS_PER_METER,
        'bbox_min': rounded(low),
        'bbox_max': rounded(high),
        'points': points,
        'notes': {'Mount_optic': 'Receiver sighting strip, no rail', 'Mount_muzzle': 'Crown seat, no exposed threads', 'Mount_grip': 'Forward pump rib, no rail', 'Mount_tactical': 'Right clamp screw, no rail'},
    }
    (D/'rig.json').write_text(json.dumps(rig, indent=2) + '\n', encoding='utf8')
    for name, point in points.items():
        print(name, point, flush=True)

write_rig()
bpy.ops.export_scene.fbx(filepath=str(D/'m12_harrow.fbx'),use_selection=True,
    global_scale=STUDS_PER_METER,apply_unit_scale=False,bake_space_transform=True,
    axis_forward='-Z',axis_up='Y',use_triangles=True,bake_anim=False,add_leaf_bones=False)

scene.render.engine='BLENDER_EEVEE'
scene.render.resolution_x=1600
scene.render.resolution_y=900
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
for pos,power,size in [((.2,-.55,.8),12,.75),((-.5,-.4,-.23),3,.55),((.3,.4,.45),19,.55)]:
    bpy.ops.object.light_add(type='AREA',location=pos)
    light=bpy.context.object
    light.data.energy=power
    light.data.size=size
    aim(light,(.05,0,0))
bpy.ops.object.camera_add()
cam=scene.camera=bpy.context.object
for view,pos in [('side',(0,-2,0)),('34',(.84,-.86,.34)),('top',(0,0,2))]:
    center=Vector((.248 if view=='34' else .129,0,.04 if view=='top' else -.005))
    cam.location=center+Vector(pos)
    aim(cam,center)
    cam.data.type='PERSP' if view=='34' else 'ORTHO'
    cam.data.ortho_scale=1.105
    cam.data.lens=47
    scene.render.filepath=str(D/('preview_'+view+'.png'))
    bpy.ops.render.render(write_still=True)


readme = D/'README.md'
doc = readme.read_text(encoding='utf8')
table = ''.join(f'| {name} | {n:,} |\n' for name,n in counts.items())
table += f'| **Total** | **{sum(counts.values()):,}** |'
readme.write_text(doc[:doc.index('| Receiver |')] + table +
                  doc[doc.index('\n',doc.index('| **Total**')):], encoding='utf8')



