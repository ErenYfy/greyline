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

def group(name):
    bpy.ops.object.select_all(action='DESELECT')
    for o in parts:
        o.select_set(True)
    bpy.context.view_layer.objects.active = o = parts[0]
    bpy.ops.object.join()
    parts.clear()
    o.name = o.data.name = name
    for v in o.data.vertices:
        v.co *= MM
    o.data.update()
    models.append(o)

def section(a,b,w,c):
    return [(a+c,-w),(b-c,-w),(b,c-w),(b,w-c),(b-c,w),(a+c,w),(a,w-c),(a,c-w)]
R = finish('Rubber', (.018,.020,.022), 0,.86)

def pin(x,z,w,r):
    rod((x,-w,z),(x,w,z),r,S,10)
    rod((x,-w-.18,z),(x,w+.18,z),r*.48,R,6)

# Extended hinge and forked stock. Sloping lower beam doubles as a bag rider.
stock_mount=end_center(box(-89,37,24,32,44,A,2),False)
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
# Bedding, magazine surround and shroud
side([(-84,50),(-53,42),(169,42),(190,34),(190,15),(149,5),
      (136,-9),(38,-12),(25,10),(-21,10),(-50,2),(-84,17)],36,A,2)
side([(-81,23),(-34,19),(-23,2),(-34,-9),(-63,-5)],30,P,2)
tube(-74,-30,54,15,S,16,1)
tube(-65,-57,54,16,A)
action=tube(-39,164,54,20,A,20)
cut(action,side([(14,49),(21,44),(114,44),(122,53),(122,72),(14,72)],31,A,0,-15))
tube(11,125,54,14,S,20)
tube(143,171,54,21,S,16,1)
for s in (-1,1):
    side([(-78,35),(-55,39),(12,37),(21,26),(-46,24),(-73,27)],3,A,1,s*18)
    side([(34,34),(145,34),(137,23),(44,21)],3,P,1,s*18)
    side([(33,16),(40,20),(46,-9),(40,-13)],4,A,.7,s*18)
    side([(129,17),(143,19),(136,-10),(128,-11)],4,A,.8,s*18)
    side([(-53,29),(-31,20),(-35,14),(-57,21)],5,S,1,s*20)
for x,z in [(-57,25),(-11,19),(25,21),(155,25)]:
    pin(x,z,21,4.4)
side([(31,4),(40,0),(34,-18),(26,-22),(25,-18)],9,S,1)
# Near-vertical palm swell and heel
palm_panels=[]
side([(-65,8),(-20,11),(-24,-8),(-32,-22),(-37,-92),(-44,-104),
      (-80,-100),(-77,-77),(-70,-39),(-72,-19)],36,P,5,seg=3)
side([(-80,-94),(-38,-97),(-39,-106),(-84,-102)],37,R,2)
for s in (-1,1):
    palm_panels.append(side([(-63,-17),(-41,-22),(-45,-90),(-70,-86)],3,R,1,s*18))
    for i in range(8):
        x,z=-53-i*.7,-29-i*7
        side([(x-9,z+2),(x+9,z-2),(x+9,z-4),(x-9,z)],1.6,P,0,s*19.5)
palm_lo, palm_hi = bounds(v.co for panel in palm_panels for v in panel.data.vertices)
side([(-32,10),(-20,10),(-16,-9),(-11,-15),(16,-16),(24,-12),
      (28,11),(39,12),(37,-17),(20,-23),(-15,-22),(-23,-16)],16,A,1.6)
trigger_profile = [(0,14),(9,14),(4,2),(4,-5),(11,-12),(6,-12),(-2,-6),(-3,1)]
side(trigger_profile,6,S,1)
# Straight finger contact between the upper slope and the curved shoe.
trigger = sum((Vector((x,0,z)) for x,z in trigger_profile[2:4]), Vector()) / 2
# Heavy contour with eight scalloped longitudinal channels
tube(160,239,54,16,S,20,1)
def flutes(x,r,depth):
    return [(x,(r-depth*d)*cos(a),54+(r-depth*d)*sin(a))
            for i in range(8) for t,d in [(0,0),(.25,0),(.36,.8),(.55,1),(.74,.8),(.85,0)]
            for a in [(i+t)*pi/4]]
loft([flutes(*row) for row in [(234,15,0),(255,14.7,1.8),(744,12.6,1.6),(754,12.5,0)]],S)
muzzle_mount=end_center(tube(753,785,54,12.5,S,24,.6))
tube(772,779,54,13,A,20)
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
group('Magazine')
# Three swept through-windows and recessed bore
tube(779,799,54,16,A,16,1)
brake=loft([shell_row(x,r) for x,r in [(794,16),(800,20),(872,20),(875,17)]],S)
cut(brake,tube(790,880,54,6,S,16))
for x in (802,825,848):
    cut(brake,side([(x,64),(x+3,66),(x+17,66),(x+20,63),(x+16,44),
                    (x+13,42),(x+1,42),(x-2,45)],50))
muzzle=end_center(brake)
group('Muzzle')
for (x,y,z),name in [(rail_tops[-1],'SightFront'),(rail_tops[0],'SightRear')]:
    box(x,z+1,13,24,7,A,1)
    pin(x,z,13,2.7)
    group(name)
# Swept right-side lever with a tapered, banded knob
rod((-24,-10,54),(-24,-28,54),10,S,14,1)
rod((-24,-25,54),(-42,-58,11),7,S,12,.6,5)
axis=Vector((-.25,-.58,-.78)).normalized()
root=Vector((-42,-58,11))
for a,b,r,t,m in [(-6,2,7,12,A),(2,19,12,14,P),(19,25,14,10,A)]:
    rod(root+a*axis,root+b*axis,r,m,12,.5,t)
for i in (5,10,15):
    rod(root+i*axis,root+(i+2)*axis,12.6+i*.12,R,16)
group('Bolt')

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
assert all(o.data.uv_layers for o in models)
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
        'bbox_min': rounded(low),
        'bbox_max': rounded(high),
        'points': points,
        'notes': ['RearAperture and FrontPost are virtual scope references 40 mm above the rail. Mount_handguard marks the integral forend tip.'],
    }
    (D/'rig.json').write_text(json.dumps(rig, indent=2) + '\n', encoding='utf8')
    for name, point in points.items():
        print(name, point, flush=True)

write_rig()
bpy.ops.export_scene.fbx(filepath=str(D/'b338_ridge.fbx'),use_selection=True,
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
    center=Vector((.45 if view=='34' else .25,0,.067 if view=='34' else (.04 if view=='top' else -.008)))
    cam.location=center+Vector(pos)
    aim(cam,center)
    cam.data.type='PERSP' if view=='34' else 'ORTHO'
    cam.data.ortho_scale=1.39
    cam.data.lens=41
    scene.render.filepath=str(D/('preview_'+view+'.png'))
    bpy.ops.render.render(write_still=True)


readme = D/'README.md'
doc = readme.read_text(encoding='utf8')
table = ''.join(f'| {name} | {n:,} |\n' for name,n in counts.items())
table += f'| **Total** | **{sum(counts.values()):,}** |'
readme.write_text(doc[:doc.index('| Receiver |')] + table +
                  doc[doc.index('\n',doc.index('| **Total**')):], encoding='utf8')
