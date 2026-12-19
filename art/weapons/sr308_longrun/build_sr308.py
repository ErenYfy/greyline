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
# Forgings
loft([[(x,y*k,z) for y,z in [(-10,74),(10,74),(14,68),(17,59),(17,47),
        (15,40),(15,35),(13,33.5),(-13,33.5),(-15,35),(-15,40),
        (-17,47),(-17,59),(-14,68)]]
      for x,k in [(-91,.8),(-76,1),(107,1),(126,.94),(136,.94)]])
box(20,33,217,28,2,R)
side([(-91,32),(128,32),(128,15),(116,9),(31,6),(-24,8),(-62,18),(-89,20)],29,A,1.4)
side([(-69,24),(-15,19),(-16,0),(-48,-6)],25,A,1)
# Chamfered well with a return inside the flared rim.
def section(a,b,w,c):
    return [(a+c,-w),(b-c,-w),(b,c-w),(b,w-c),(b-c,w),(a+c,w),(a,w-c),(a,c-w)]
loft([[(x,y,z+t*(x-81)) for x,y in section(a,b,w,c)]
      for z,t,a,b,w,c in [(21,0,29,130,18,5),(12,0,31,129,18,5),
      (-10,.13,34,130,18,4),(-13,.13,32,134,21,5),(-19,.13,32,134,21,5),
      (-20,.13,33,133,20,4),(-20,.13,37,126,16,3),(6,0,37,126,16,3),
      (21,0,37,126,16,3)]],A,loop=True)
start = len(parts)
# Swept grip with palm swell
palm_panels = []
side([(-62,18),(-18,10),(-23,-8),(-35,-29),(-56,-102),(-61,-109),(-101,-98),(-94,-82),(-74,-27),(-62,-6)],33,P,5,seg=3)
side([(-100,-92),(-56,-102),(-58,-111),(-104,-100)],34,P,2)
for s in (-1,1):
    palm_panels.append(side([(-56,-12),(-34,-17),(-60,-94),(-91,-86)],2,P,.7,s*16.5))
    for i in range(8):
        x,z=-53-i*3,-28-i*7.5
        side([(x-9,z+1),(x+9,z-3),(x+9,z-5),(x-10,z-1)],1.8,A,0,s*17.7)
for item in parts[start:]:
    for v in item.data.vertices:
        v.co.x -= .14*v.co.z
palm_lo, palm_hi = bounds(v.co for panel in palm_panels for v in panel.data.vertices)
side([(-32,10),(-20,10),(-16,-9),(-11,-15),(16,-16),(24,-12),
      (28,11),(39,12),(37,-17),(20,-23),(-15,-22),(-23,-16)],16,A,1.6)
trigger_profile = [(0,14),(9,14),(4,2),(4,-5),(11,-12),(6,-12),(-2,-6),(-3,1)]
side(trigger_profile,6,S,1)
# Straight finger contact between the upper slope and the curved shoe.
trigger = sum((Vector((x,0,z)) for x,z in trigger_profile[2:4]), Vector()) / 2
# Port, hinge, deflector, assist, pins and controls
box(54,53,97,4,22,S,1.7,-16)
box(54,53,92,3,17,A,1,-18)
box(54,54,26,3,9,S,1,-20)
rod((4,-19,42),(104,-19,42),2.2,S,8)
side([(-17,42),(-18,61),(-7,67),(2,62),(1,43)],14,A,2,-20)
rod((-32,-12,49),(-68,-30,49),8,A,12,0)
rod((-66,-29,49),(-76,-34,49),9,S,12,0)
box(7,51,17,7,37,A,2,16)
box(19,31,9,10,31,S,1,19)
box(19,43,15,5,12,A,1,24)
for s in (-1,1):
    for x,z in [(-66,24),(119,23)]:
        rod((x,s*12,z),(x,s*18,z),8,A,12,0)
        rod((x,s*17,z),(x,s*19,z),4.8,S,12)
    for x,z,r in [(-32,21,6),(-9,18,3),(8,23,3),(22,16,5)]:
        rod((x,s*13,z),(x,s*18,z),r,S,10)
    side([(11,28),(45,28),(50,22),(30,24),(14,24),(14,12),(19,9),
          (31,9),(31,5),(17,5),(10,10)],5,A,.7,s*16)
    side([(-34,25),(-51,32),(-54,27),(-33,17)],5,A,1,s*19)
    side([(33,23),(42,23),(45,-14),(39,-15)],4,A,.8,s*18)
# 18 inch barrel, shoulder and gas block
barrel_end = 126 + 18*25.4
muzzle_mount = end_center(tube(126,barrel_end,54,10.6,S,16,.6))
tube(131,164,54,16,A)
tube(406,436,54,14,S)
rod((142,0,68),(420,0,68),2.5,S,8)
tube(564,575,54,12,S)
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
# Rail dovetails
box(211.5,74,581,16,7,A,1)
rail_tops = []
for i in range(57):
    x=-78+i*10.15
    tooth = loft([[(t,y,z) for y,z in [(-8,77),(-10.6,80),(-8,83),(8,83),(10.6,80),(8,77)]] for t in (x,x+5.4)])
    lo, hi = extents(tooth)
    rail_tops.append(((lo.x+hi.x)/2, 0, hi.z))
group('Receiver')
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
for t in [.078,.279]:
    sweep([t-.004,t+.004],-41,41,16,4)
loft([[(81+435*(1-cos(t))+u*cos(t),y,(u-435)*sin(t))
       for u,y in section(-a,a,w,4)]
      for t,a,w in [(.295,41,16),(.299,43,17),(.315,43,17),(.319,41,16)]],A)
group('Magazine')
# Three lateral windows through a hollow brake
tube(574,584,54,13,A,12)
brake=ring(583,638,54,14,7,S,16)
for x in [596,611,626]:
    cut(brake,side([(x-6,48),(x+3,48),(x+6,60),(x-3,60)],36))
muzzle=end_center(ring(637,641,54,13,5,S,16))
group('Muzzle')
for x,name in [(484,'SightFront'),(-56,'SightRear')]:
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
box(-90,70,14,67,8,A,2)
for s in [-1,1]:
    box(-86,69,18,14,10,A,2,27*s)
group('ChargingHandle')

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
    }
    (D/'rig.json').write_text(json.dumps(rig, indent=2) + '\n', encoding='utf8')
    for name, point in points.items():
        print(name, point, flush=True)

write_rig()
bpy.ops.export_scene.fbx(filepath=str(D/'sr308_longrun.fbx'),use_selection=True,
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
    center=Vector(( .236 if view=='34' else .1245,0,.04 if view=='top' else (-.005 if view=='34' else -.016)))
    cam.location=center+Vector(pos)
    aim(cam,center)
    cam.data.type='PERSP' if view=='34' else 'ORTHO'
    cam.data.ortho_scale=1.145
    cam.data.lens=41
    scene.render.filepath=str(D/('preview_'+view+'.png'))
    bpy.ops.render.render(write_still=True)


readme = D/'README.md'
doc = readme.read_text(encoding='utf8')
table = ''.join(f'| {name} | {n:,} |\n' for name,n in counts.items())
table += f'| **Total** | **{sum(counts.values()):,}** |'
readme.write_text(doc[:doc.index('| Receiver |')] + table +
                  doc[doc.index('\n',doc.index('| **Total**')):], encoding='utf8')
