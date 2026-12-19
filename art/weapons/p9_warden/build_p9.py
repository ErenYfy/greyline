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
    a,b = extents(o)
    return (a+b)/2

def surface(obj,origin,direction):
    obj.data.update()
    hit,p,_,_=obj.ray_cast(Vector(origin),Vector(direction))
    assert hit
    return p

def section(a,b,w,c):
    return [(a+c,-w),(b-c,-w),(b,c-w),(b,w-c),(b-c,w),(a+c,w),(a,w-c),(a,c-w)]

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
panels=[]
for s in (-1,1):
    panels.append(side([(-44,-14),(-27,-17),(-23,-24),(-34,-70),(-38,-73),
                 (-63,-73),(-59,-51),(-51,-28)],1.9,P,.75,s*14.65))
    # Offset broken chevrons, with a narrow smooth spine.
    for i in range(14):
        z=-23-i*3.35
        x=-36-i*1.04
        for direction in [-1,1]:
            end=x+direction*(8+i*.23)
            root=x+direction*1.1
            side([(root,z),(end,z+2),(end-.3,z+.55),(root-.4,z-1.6)],
                 .88,R,0,s*15.65)
    for i in range(3):
        side([(-39-i*1.35,-6-i*2.6),(-28,-9-i*2.6),(-29,-10-i*2.6),
              (-40-i*1.35,-7-i*2.6)],1.6,P,.22,s*14.15)
palm_lo,palm_hi=bounds(v.co for o in panels for v in o.data.vertices)
for i in range(12):
    z=-24-4*i
    for s in [-1,1]:
        x=surface(shell,(100*s,0,z),(-s,0,0)).x
        box(x-s*.72,z,2.9,13,1.5,P,.34)

guard=side([(-11,5),(-7,-8),(-3,-11),(21,-11),(25,-9),(27,0),(25,7),
            (20,11),(44,12),(38,6),(34,4),(31,-11),(27,-15),(21,-16),
            (-5,-16),(-10,-13),(-14,-13),(-18,-17)],12,P,.64,seg=2)
# Midpoint of the long outer face on the guard bow.
support=surface(guard,(60,0,-4),(-1,0,0))
shoe=side([(-4,13),(5,13),(2,5),(1,0),(2,-4),(6,-8),(3,-9),
           (-2,-6),(-4,-1)],7,A,.65)
trigger=surface(shoe,(15,0,0),(-1,0,0))
side([(2,6),(4,6),(3,0),(5,-6),(1,-3)],2.3,P,.34)
# Controls, pins and disassembly paddles.
for s in (-1,1):
    for x,z,r in [(-40,11,1.65),(-5,12,2.1),(16,13,2.45)]:
        rod((x,s*12,z),(x,s*14.4,z),r,S,12,.24)
    side([(-34,16),(-12,16),(-8,13),(-19,12),(-22,9),(-34,10)],2,A,.45,s*14.35)
    box(-28,13,11,3,5,S,.65,s*15.5)
    for i in range(3):
        box(-28,11.7+i*1.3,9,1,.55,A,0,s*17)
    box(9,13,6,3,5,A,.6,s*14)
    for i in range(3):
        box(7.5+i*1.5,13, .7,1,3.5,S,0,s*15.5)
    side([(-25,1),(-17,4),(-14,2),(-16,-5),(-23,-6)],3,A,.65,s*14.4)
    for i in range(4):
        box(-22+i*1.5,-2+i*.45,.68,1,4,S,0,s*15.9)
# Barrel, exposed chamber hood and captured guide.
ring(8,119,34,6.65,4.5,S,24)
tube(7,10,34,4.6,R,20)
muzzle_mount=end_center(ring(116,119.5,34,7,4.5,S,24))
box(14,35,32,21,15.4,S,1.15)
box(14,34.8,31,4,11.4,S,.8,-11)
tube(42,118.6,24,3.45,S,16,.3)
tube(118,119,24,2.55,A,16,.2)
group('Receiver')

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
group('Magazine')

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
for s in [-1,1]:
    for start,n in [(-59,8),(67,6)]:
        for i in range(n):
            x=start+4.35*i+(1.6 if i>=n//2 else 0)
            z=23 if i<n//2 else 26
            cut(slide,side([(x,z),(x+2.35,z+.85),(x+7,40.5),(x+4.5,41.5)],
                           5,A,0,s*14.75))
    side([(34,24),(62,24),(65,26),(39,26)],.7,S,.23,s*13.45)
box(-66,31,1.6,16,18,S,.7)
for i in range(5):
    box(-66.8,25+i*2, .5,12,.65,A)
side([(-21,32),(-6,32),(-3.6,35),(-7,37),(-18,37)],2,S,.52,-13.1)
optic=surface(slide,(-26,0,60),(0,0,-1))
def dovetail(x,w,m):
    return side([(x-5,41.4),(x+5,41.4),(x+3.5,43.6),(x-3.5,43.6)],w,m)
for x in [-53,105]:
    cut(slide,dovetail(x,32,A))
group('Slide')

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
    rig = {
        'units': 'meters',
        'axes': {'forward': '+X', 'up': '+Z', 'left': '+Y'},
        'fbx_studs_per_meter': STUDS_PER_METER,
        'bbox_min': rounded(low),
        'bbox_max': rounded(high),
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

write_rig()
bpy.ops.export_scene.fbx(filepath=str(D/'p9_warden.fbx'),use_selection=True,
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
for view,pos in [('side',(0,-2,0)),('34',(.25,-.256,.101)),('top',(0,0,2))]:
    center=Vector((.038 if view=='34' else .024,0,{'top':.03,'34':-.005,'side':-.018}[view]))
    cam.location=center+Vector(pos)
    aim(cam,center)
    cam.data.type='PERSP' if view=='34' else 'ORTHO'
    cam.data.ortho_scale=.222 if view=='top' else .266
    cam.data.lens=51
    scene.render.filepath=str(D/('preview_'+view+'.png'))
    bpy.ops.render.render(write_still=True)


readme = D/'README.md'
doc = readme.read_text(encoding='utf8')
table = ''.join(f'| {name} | {n:,} |\n' for name,n in counts.items())
table += f'| **Total** | **{sum(counts.values()):,}** |'
readme.write_text(doc[:doc.index('| Receiver |')] + table +
                  doc[doc.index('\n',doc.index('| **Total**')):], encoding='utf8')

