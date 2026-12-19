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

R = finish('Rubber', (.018,.020,.022), 0,.86)

def section(a,b,w,c):
    return [(a+c,-w),(b-c,-w),(b,c-w),(b,w-c),(b-c,w),(a+c,w),(a,w-c),(a,c-w)]

def center(o):
    a,b = extents(o)
    return (a+b)/2

def pin(x,z,y,r,depth=2):
    s = 1 if y>0 else -1
    rod((x,y-s*2,z),(x,y+s*depth,z),r,S,12)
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
# Open triangular brace and faceted cheek rest
side([(-331,55),(-302,55),(-289,30),(-298,-21),(-310,-38),(-324,-36)],28,P,3)
side([(-318,-29),(-298,-6),(-158,25),(-136,46),(-115,44),(-120,23),
      (-146,12),(-286,-21),(-307,-36)],17,P,2)
side([(-331,56),(-117,61),(-116,27),(-149,26),(-173,36),(-299,30),(-314,12)],24,P,2)
loft([[(x,y*k,49+z) for y,z in [(-11,14),(11,14),(18,7),(18,-5),(13,-11),
      (-13,-11),(-18,-5),(-18,7)]] for x,k in [(-324,.8),(-307,1),(-166,1),(-152,.83),(-146,.68)]],P,1.3)
side([(-340,53),(-334,62),(-325,60),(-318,-39),(-330,-42),(-336,-33)],34,R,2)
for i in range(10):
    box(-339+i*.4,48-i*9,2,29,4,R)
for s in (-1,1):
    side([(-301,55),(-178,55),(-187,46),(-288,45)],2,P,.7,18*s)
    pin(-310,-10,s*14,7)
    pin(-132,40,s*12,4)
# Upper extrusion, rear shoulder relief and stepped lower chassis
loft([[(x,y*k,z) for y,z in [(-11,74),(11,74),(19,66),(21,62),(21,39),
      (18,33),(15,31),(-15,31),(-18,33),(-21,39),(-21,62),(-19,66)]]
      for x,k in [(-88,.86),(-73,1),(92,1),(101,.93)]],A)
box(5,31,190,33,3,R,.6)
side([(-91,30),(99,30),(96,13),(85,6),(26,8),(-12,9),(-24,0),
      (-60,2),(-74,15),(-88,17)],35,P,1.8)
# Ejection recess with seated bolt, slide track on left
side([(21,43),(26,61),(77,61),(82,56),(82,40),(25,40)],3,R,1,-20.4)
side([(25,44),(29,59),(76,59),(80,55),(80,42),(28,42)],2,S,.7,-21.5)
box(67,51,18,3,7,A,.8,-22)
side([(11,41),(13,60),(20,63),(23,58),(19,39)],9,A,1.3,-23)
box(24,51,136,3,12,R,1.4,20)
box(35,51,111,2,7,S,.6,21)
for s in (-1,1):
    side([(-74,59),(-68,65),(4,65),(-5,58),(-71,55)],3,A,.7,20*s)
    side([(-72,41),(-65,48),(-25,48),(-34,41)],2,A,.6,21*s)
    for x,z,r in [(-74,23,5),(-42,19,6),(-14,22,3),(7,18,3),(85,21,5)]:
        pin(x,z,17*s,r)
    side([(-45,23),(-38,17),(-57,10),(-61,15)],5,S,.9,20*s)
    side([(14,27),(44,27),(49,20),(26,21),(24,12),(15,12)],4,A,.8,18*s)
    pin(23,18,20*s,4)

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
    for i in range(9):
        x,z=-51-i*1.25,-29-i*7
        side([(x-8,z+3),(x+8,z),(x+8,z-2),(x-9,z)],1.8,P,0,18*s)
palm_lo,palm_hi=bounds(v.co for o in panels for v in o.data.vertices)
side([(-32,8),(-21,9),(-17,-10),(-10,-16),(15,-16),(23,-11),(26,12),
      (36,11),(31,-16),(17,-23),(-13,-23),(-24,-16)],16,P,1.4)
trigger_profile=[(-3,13),(8,13),(3,2),(3,-5),(10,-12),(5,-12),(-3,-6),(-4,1)]
side(trigger_profile,7,S,.8)
trigger = sum((Vector((x,0,z)) for x,z in trigger_profile[2:4]),Vector())/2

# Short ventilated shroud with an open nose
muzzle_mount=end_center(tube(87,233,54,10,S,20,.5))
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
          for x in (x0-2,x0+(n-1)*pitch+7)],A,.7)
    tops=[]
    for i in range(n):
        x=x0+i*pitch
        tooth=loft([[point(t,u,v) for u,v in [(-8,0),(-10.6,3),(-8,6),(8,6),(10.6,3),(8,0)]]
                    for t in (x,x+5.4)])
        normal=Vector((0,dy,dz))
        coords=[v.co for v in tooth.data.vertices]
        peak=max(v.dot(normal) for v in coords)
        tops.append(sum((v for v in coords if v.dot(normal)==peak),Vector())/4)
    return tops
rail_tops=rail(-79,29,10.15,0,77,0,1)
bottom=rail(124,9,10.15,0,31,0,-1)
right=rail(135,7,10.15,-24,46,-1,0)
rail(135,7,10.15,24,46,1,0)
group('Receiver')

# Straight 25-round box with pressed ribs and protective floor plate
def stack(rows,m):
    return loft([[(x,y,z) for x,y in section(59-a,59+a,w,c)] for z,a,w,c in rows],m)
stack([(8,18,12,3),(-156,18,12,3),(-160,17,11,3)],S)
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
box(75,51,17,23,10,S,1,29)
side([(60,47),(79,46),(83,53),(79,57),(65,57)],13,A,1.8,41)
for x in (67,72,77):
    box(x,52,2,2,7,S,0,47)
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
        'bbox_min': rounded(low),
        'bbox_max': rounded(high),
        'points': points,
    }
    (D/'rig.json').write_text(json.dumps(rig, indent=2) + '\n', encoding='utf8')
    for name, point in points.items():
        print(name, point, flush=True)

write_rig()
bpy.ops.export_scene.fbx(filepath=str(D/'k45_bramble.fbx'),use_selection=True,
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
    center=Vector((-.014 if view=='34' else -.040,0,.04 if view=='top' else (-.017 if view=='34' else -.025)))
    cam.location=center+Vector(pos)
    aim(cam,center)
    cam.data.type='PERSP' if view=='34' else 'ORTHO'
    cam.data.ortho_scale=.69
    cam.data.lens=64
    scene.render.filepath=str(D/('preview_'+view+'.png'))
    bpy.ops.render.render(write_still=True)


readme = D/'README.md'
doc = readme.read_text(encoding='utf8')
table = ''.join(f'| {name} | {n:,} |\n' for name,n in counts.items())
table += f'| **Total** | **{sum(counts.values()):,}** |'
readme.write_text(doc[:doc.index('| Receiver |')] + table +
                  doc[doc.index('\n',doc.index('| **Total**')):], encoding='utf8')


