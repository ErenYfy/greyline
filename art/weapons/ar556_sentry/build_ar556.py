"""Greyline AR-556 Sentry. Run with Blender 5.x -b -P build_ar556.py."""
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
    disk(-1,.35,r,A,12)
    disk(.32,.68,r*.81,S,12)
    disk(.66,.72,r*.47,R,6)

def group(name,pivot=(0,0,0)):
    bpy.ops.object.select_all(action='DESELECT')
    for o in parts:
        o.select_set(True)
    bpy.context.view_layer.objects.active = o = parts[0]
    bpy.ops.object.join()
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

# Buffer assembly, sliding cheek shell, skeleton brace and rubber butt.
stock_mount = end_center(tube(-265,-78,54,14.6), front=False)
tube(-107,-92,54,18,A,16,1)
tube(-94,-86,54,20,A)
box(-181,38,151,11,9,S,1)
for i in range(6):
    rod((-114-i*13,-6,37),(-114-i*13,6,37),2.3,A,8)
R = finish('Rubber', (.018,.020,.022), 0,.86)
group('Buffer')
loft([[(x-(abs(z)*.55 if x==-192 else 0),y*k,54+z) for y,z in [(-10,18),(10,18),(19,10),(16,-9),
        (10,-16),(-10,-16),(-16,-9),(-19,10)]]
      for x,k in [(-349,.84),(-326,1),(-219,1),(-192,.88)]],P)
butt=side([(-354,66),(-332,65),(-320,39),(-326,10),(-341,1),(-350,4)],29,P,2)
side([(-346,4),(-337,15),(-246,36),(-234,42),(-209,42),(-226,29),(-332,1)],20,P,1.4)
cut(butt,box(-339,46,7,44,25,A,1.8))
group('Stock_Poly')
side([(-362,65),(-357,72),(-349,70),(-343,2),(-354,0),(-359,7)],33,R,1.5)
for i in range(7):
    box(-361+i*.46,61-i*8,2,29,3,R)
group('Pad_Rubber')
for sign in (-1,1):
    for i in range(6):
        x=-311+i*6
        side([(x,50),(x+3,50),(x+9,63),(x+6,63)],1,P,0,sign*19.5)
    side([(-329,56),(-316,64),(-217,64),(-209,58),(-225,50),(-308,50)],
         4,P,1.3,sign*17.5)
    y=sign*15
    rod((-337,y-sign*2,24),(-337,y+sign*2,24),6,A,12)
    rod((-337,y,24),(-337,y+sign*2.4,24),3,R,10)
side([(-252,39),(-231,39),(-225,27),(-243,26)],14,A,1)
side([(-247,29),(-237,32),(-192,24),(-196,18),(-236,23)],23,P,1)
rod((-238,-13,29),(-238,13,29),3,S,10)
group('StockLatch_Poly')
# Forgings
upper = \
loft([[(x,y*k,z) for y,z in [(-10,74),(10,74),(14,68),(17,59),(17,47),
        (15,40),(15,35),(13,33.5),(-13,33.5),(-15,35),(-15,40),
        (-17,47),(-17,59),(-14,68)]]
      for x,k in [(-91,.8),(-76,1),(87,1),(106,.94),(116,.94)]])
cut(upper,box(45,54,76,24,17,A,2,-11))
box(10,33,197,26,2,R)
side([(-91,32),(108,32),(108,15),(96,9),(31,6),(-24,8),(-62,18),(-89,20)],29,A,1.4)
side([(-69,24),(-15,19),(-16,0),(-48,-6)],25,A,1)
# Chamfered well with a return inside the flared rim.
def section(a,b,w,c):
    return [(a+c,-w),(b-c,-w),(b,c-w),(b,w-c),(b-c,w),(a+c,w),(a,w-c),(a,c-w)]
loft([[(x,y,z+t*(x-72)) for x,y in section(a,b,w,c)]
      for z,t,a,b,w,c in [(21,0,29,111,16,5),(12,0,31,110,16,5),
      (-10,.13,34,111,16,4),(-13,.13,32,116,19,5),(-19,.13,32,116,19,5),
      (-20,.13,33,115,18,4),(-20,.13,37,110,14,3),(6,0,37,107,14,3),
      (21,0,37,107,14,3)]],A,loop=True)
box(65,53,43,.22,11,A,0,17)
group('Receiver')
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
        v.co.x -= .075*v.co.z
palm_lo, palm_hi = bounds(v.co for panel in palm_panels for v in panel.data.vertices)
group('Grip_Poly')
side([(-32,10),(-20,10),(-16,-9),(-11,-15),(16,-16),(24,-12),
      (28,11),(39,12),(37,-17),(20,-23),(-15,-22),(-23,-16)],16,A,1.6)
for s in (-1,1):
    screw(31,-13,s*9,2.4)
group('Guard')
trigger_profile = [(0,14),(9,14),(4,2),(4,-5),(11,-12),(6,-12),(-2,-6),(-3,1)]
side(trigger_profile,6,S,1)
# Straight finger contact between the upper slope and the curved shoe.
trigger = sum((Vector((x,0,z)) for x,z in trigger_profile[2:4]), Vector()) / 2
group('Trigger',(3,0,11))
# Port, hinge, deflector, assist, pins and controls
tube(-4,93,54,13.8,S,24)
tube(55,59,54,14.2,A)
for x in [26,35]:
    rod((x,-13,54),(x,-14,54),3,A,10)
box(71,54,15,2,4,A,.6,-13.5)
group('Bolt',(45,0,54))
for z in (44.5,63.5):
    box(45,z,80,4,2.4,A,.5,-16)
for x in (6,84):
    box(x,54,3,4,19,A,.6,-16)
# Open dust cover
box(45,32,76,3,18,S,1,-20)
box(45,32,68,2,12,A,.8,-21)
box(47,32,19,3,8,S,.8,-22)
for x in (11,28,63,79):
    rod((x-6,-19,42),(x+6,-19,42),2.8,A,10)
rod((4,-19,42),(86,-19,42),2.2,S,8)
side([(-17,42),(-18,61),(-7,67),(2,62),(1,43)],14,A,2,-20)
rod((-32,-12,49),(-68,-30,49),8,A,12,1)
rod((-66,-29,49),(-76,-34,49),9,S,12,1)
box(7,51,17,7,37,A,2,16)
group('UpperHardware')
box(19,31,9,10,31,S,1,19)
box(19,43,15,5,12,A,1,24)
for i in range(5):
    box(19,39+2*i,13,1,1,S,0,26.6)
box(19,19,10,6,7,A,.8,23)
group('BoltCatch',(19,18,30))
rod((26,-20,17),(26,19,17),4,S)
box(26,17,12,6,10,A,1.7,-19)
for i in range(4):
    box(22.4+2.4*i,17,1,1,7,S,0,-22)
box(42,17,35,3,6,S,.7,17)
group('MagRelease',(26,0,17))
rod((-32,-16,21),(-32,20,21),6,S,16)
side([(-34,25),(-51,26),(-54,23),(-52,18),(-33,17)],5,A,1,20)
for i in range(5):
    box(-50+i*2.7,22,1.2,1,6,S,0,22.6)
screw(-32,21,22,3.8)
group('Selector',(-32,0,21))
for s in (-1,1):
    for x,z in [(-66,24),(101,23)]:
        rod((x,s*12,z),(x,s*18,z),8,A,12,1)
        rod((x,s*17,z),(x,s*19,z),4.8,S,12)
    for x,z,r in [(-9,18,3),(5,23,3)]:
        rod((x,s*13,z),(x,s*18,z),r,S,10)
    side([(11,28),(45,28),(50,22),(30,24),(14,24),(14,12),(19,9),
          (31,9),(31,5),(17,5),(10,10)],5,A,.7,s*16)
    side([(33,23),(42,23),(45,-14),(39,-15)],4,A,.8,s*16)
    for x,z in [(-66,24),(101,23)]:
        screw(x,z,s*19,4)
group('LowerHardware')
# 330 mm barrel and gas block
muzzle_mount = end_center(tube(106,436,54,9.3,S,16,.6))
tube(111,143,54,15,A)
tube(289,317,54,13,S)
rod((122,0,68),(308,0,68),2.5,S,8)
tube(420,431,54,11,S,16,.6)
group('Barrel')
# Octagonal free float shell
def octagon(x,r):
    return [(x,y*r,54+z*r) for y,z in [(-.55,1),(.55,1),(1,.55),(1,-.55),(.55,-1),(-.55,-1),(-1,-.55),(-1,.55)]]
shell=loft([octagon(x,r) for x,r in [(116,21),(389,21),(389,18),(116,18)]],A,loop=True)
side_slots, bottom_slots = [], []
for i in range(6):
    x=144+40*i
    slot = side([(x,49),(x+4,47),(x+29,47),(x+34,56),(x+30,59),(x+5,59)],52)
    side_slots.append(extents(slot))
    cut(shell,slot)
    slot = box(x+16,33,26,10,12)
    bottom_slots.append(extents(slot))
    cut(shell,slot)
    for s in (-1,1):
        cut(shell,box(x+20,69,22,18,6,A,0,s*19))
shell_lo, shell_hi = extents(shell)
handguard_mount = end_center(shell)

def web_x(slots, fraction):
    # Keep contacts on solid material between adjacent cutouts.
    target = shell_lo.x + fraction * (shell_hi.x - shell_lo.x)
    centers = [(a[1].x + b[0].x)/2 for a,b in zip(slots, slots[1:])]
    return min(centers, key=lambda x: abs(x-target))

box(129,48,25,45,33,A,2)
for x in [122,135]:
    rod((x,-24,41),(x,24,41),4,S,8,.5)
for s in (-1,1):
    box(253,45,267,2,2,A,0,21*s)
    for x in (122,135):
        screw(x,41,s*24,3.6)
    # Front sling sockets
    rod((377,s*19,54),(377,s*23,54),7,A,16)
    rod((377,s*22,54),(377,s*23.2,54),4.6,R,16)
    for i in range(6):
        x=144+40*i
        cut(shell,side([(x,40),(x+4,36),(x+27,36),(x+24,40)],18,A,0,s*17))
# Chamfer vent lips
mod=shell.modifiers.new('Deburr','BEVEL')
mod.width=.48
mod.segments=1
mod.limit_method='ANGLE'
bpy.context.view_layer.objects.active=shell
bpy.ops.object.modifier_apply(modifier=mod.name)
# Rail dovetails
box(253,74,272,16,7,A,1)
rail_tops = []
for i in list(range(19,46))+list(range(19)):
    if i==0:
        group('Handguard')
        box(18.5,74,195,16,7,A,1)
    x=-78+i*10.15
    tooth = loft([[(t,y,z) for y,z in [(-8,77),(-10.6,80),(-8,83),(8,83),(10.6,80),(8,77)]] for t in (x,x+5.4)])
    lo, hi = extents(tooth)
    rail_tops.append(((lo.x+hi.x)/2, 0, hi.z))
group('Rail')
# Curved magazine with raised longitudinal stiffeners
# Concentric front and rear edges, with radial cross sections.
def sweep(angles,a,b,w,c,m=P):
    loft([[(72+260*(1-cos(t))+u*cos(t),y,(u-260)*sin(t))
           for u,y in section(a,b,w,c)] for t in angles],m)
arc=[-.02]+[i*.05 for i in range(12)]+[.59]
sweep(arc,-32,32,12.4,3)
for u in [-24,-8,8,24]:
    for sign in (-1,1):
        loft([[(72+260*(1-cos(t))+v*cos(t),sign*y,(v-260)*sin(t))
               for v,y in [(u-3,12),(u-1.6,13.7),(u+1.6,13.7),(u+3,12)]]
              for t in arc[3:]],P)
for t in [.10,.56]:
    sweep([t-.006,t+.006],-33,33,14,3)
loft([[(72+260*(1-cos(t))+u*cos(t),y,(u-260)*sin(t))
       for u,y in section(-a,a,w,3)]
      for t,a,w in [(.581,34,14),(.586,35,15),(.610,35,15),(.616,34,14)]],A)
for t in [.24,.39,.51]:
    sweep([t-.009,t+.009],-32.5,32.5,13.2,3)
group('Magazine',(72,0,0))
tube(430,443,54,11.5,S,12,1)
ring(442,448,54,12,7)
muzzle = end_center(ring(472,479,54,12,8))
for i in range(6):
    a=i*pi/3
    loft([[(x,r*cos(a+t),54+r*sin(a+t)) for r,t in [(12,-.29),(12,0),(12,.29),(8,.29),(8,-.29)]] for x in (447,473)],S,0)
group('Muzzle')
for x,name in [(370,'SightFront'),(-56,'SightRear')]:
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
    for s in (-1,1):
        screw(x,92,s*16,5)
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
    for i in range(4):
        box(-92+4*i,69,2,1,7,S,0,34*s)
box(-40,70,100,10,5,A)
group('ChargingHandle',(-90,0,70))

bpy.ops.object.select_all(action='SELECT')
bpy.ops.object.shade_smooth_by_angle(angle=math.radians(26),keep_sharp_edges=False)
counts = {o.name:len(o.data.polygons) for o in models}
print('Triangles',counts,sum(counts.values()),flush=True)

# Build one shared sRGB atlas. GDI+ rasterizes the type on Windows.
import subprocess, numpy as np
texdir=D/'textures'
texdir.mkdir(exist_ok=True)
path=texdir/'sentry.png'
subprocess.run(['powershell.exe','-NoProfile','-Command',r"""
Add-Type -AssemblyName System.Drawing
$b=New-Object Drawing.Bitmap 1024,1024
$g=[Drawing.Graphics]::FromImage($b)
$g.Clear([Drawing.Color]::FromArgb(55,61,68))
$g.TextRenderingHint='AntiAliasGridFit'
$ink=New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb(180,184,179))
function Draw-Stamp($str,$size,$x,$y,$brush=$ink){
 $font=New-Object Drawing.Font('Arial',$size,[Drawing.FontStyle]::Bold,[Drawing.GraphicsUnit]::Pixel)
 $g.DrawString($str,$font,$brush,$x,$y)
 $font.Dispose()
}
Draw-Stamp 'VOSTREL ARMS' 50 169 34
Draw-Stamp 'AR-556   SENTRY' 39 171 99
Draw-Stamp 'S/N   VS  047281' 33 172 163
$pen=New-Object Drawing.Pen($ink,12)
$g.DrawLines($pen,[Drawing.Point[]]@('39,65','95,173','151,65','94,103','39,65'))
$g.DrawLine($pen,95,101,95,165)
Draw-Stamp '5.56 x 45' 63 690 75
Draw-Stamp 'SAFE' 34 110 301
Draw-Stamp 'SEMI' 34 322 393 ([Drawing.Brushes]::IndianRed)
$b.Save('sentry.png',[Drawing.Imaging.ImageFormat]::Png)
$g.Dispose()
$b.Dispose()
"""],cwd=texdir,check=True)
atlas=bpy.data.images.load(str(path))
pixels=np.empty(1024*1024*4,dtype=np.float32)
atlas.pixels.foreach_get(pixels)
pixels=pixels.reshape(1024,1024,4)
rng=np.random.default_rng(556)
pixels[:,:,:3]+=rng.normal(0,.009,(1024,1024,1))
for i,(color,grain) in enumerate([((55,61,68),2),((70,74,78),3),((51,53,51),3),((29,30,31),4)]):
    strip=pixels[i*128:i*128+128,:,:3]
    strip[:]=(np.array(color)+rng.normal(0,grain,(128,1024,1)))/255
    # Interrupted bright abrasion on exposed chamfers
    strip[:,824:]+=rng.uniform(.03,.16,(128,200,1))*rng.random((128,200,1))
    if i==2:
        y,x=np.indices((128,256))
        d=(x%8-4)**2+(y%8-4)**2
        strip[:,544:800]+=np.where(d<8,-.095,np.where(d<15,.07,0))[:,:,None]
atlas.pixels.foreach_set(np.clip(pixels,0,1).ravel())
atlas.save()
for m in (A,S,P,R):
    nodes=m.node_tree.nodes
    node=nodes.new('ShaderNodeTexImage')
    node.image=atlas
    m.node_tree.links.new(node.outputs[0],nodes['Principled BSDF'].inputs['Base Color'])
for obj in models:
    me=obj.data
    uv=me.uv_layers.new(name='Atlas')
    for f in me.polygons:
        mat=me.materials[f.material_index]
        band=[A,S,P,R].index(mat)
        normal=f.normal
        axis=max(range(3),key=lambda j:abs(normal[j]))
        coords=[(me.vertices[me.loops[k].vertex_index].co+obj.location)*1000 for k in f.loop_indices]
        def project(p):
            x,y,z=p
            if obj.name=='Receiver' and abs(normal.y)>.999:
                if abs(y-16)<.01 and min(v.x for v in coords)>30:
                    return 315+(74-x)*9,1024-(122-z*9)
                if abs(y-17.11)<.01:
                    return 835+(65-x)*8,1024-(114+(53-z)*9)
                if abs(y-14.5)<.01:
                    return 301+(-32-x)*8,1024-(375+(21-z)*8)
            u,v=[p[j] for j in range(3) if j!=axis]
            if obj.name=='Grip_Poly' and abs(y)>17.4 and axis==1:
                return 670+(u+57)*2.5,band*128+64+(v+54)*1.35
            if band<2 and .65<abs(normal[axis])<.81 and f.area<.000035:
                return 920+u*.19,band*128+64+v*.11
            dims=[j for j in range(3) if j!=axis]
            center=[sum(p[j] for p in coords)/3 for j in dims]
            du,dv=u-center[0],v-center[1]
            scale=min(4,*(limit/(abs(p[j]-c)+.01) for p in coords
                          for j,c,limit in zip(dims,center,(250,59))))
            return 263+du*scale,band*128+64+dv*scale
        for k,p in zip(f.loop_indices,coords):
            a,b=project(p)
            uv.data[k].uv=(a/1024,b/1024)
# Consolidate static hardware after UV assignment.
def merge(target,*names):
    bpy.ops.object.select_all(action='DESELECT')
    bpy.context.view_layer.objects.active=bpy.data.objects[target]
    for name in (target,*names):
        obj=bpy.data.objects[name]
        obj.select_set(True)
        if name!=target:
            models.remove(obj)
            counts[target]+=counts.pop(name)
    bpy.ops.object.join()
merge('Receiver','Guard','UpperHardware','LowerHardware','Rail','Buffer')
merge('Stock_Poly','StockLatch_Poly')
bpy.ops.object.select_all(action='SELECT')
assert sum(counts.values())<18000 and len(models)<=20,counts
def write_rig():
    depsgraph = bpy.context.evaluated_depsgraph_get()
    evaluated = [obj.evaluated_get(depsgraph) for obj in models]
    low, high = bounds(obj.matrix_world @ v.co for obj in evaluated for v in obj.data.vertices)
    points_mm = {
        'Port': (45,-17,54),
        'MagWell': (73.5,0,-19.805),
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
        'groups': {'Stock_Poly':'stock','Pad_Rubber':'stock',
                   'Grip_Poly':'pistolgrip','Handguard':'handguard','Muzzle':'muzzleDevice'},
        'bbox_min': list(low),'bboxMin':list(low),
        'bbox_max': list(high),'bboxMax':list(high),
        'points': points,
    }
    (D/'rig.json').write_text(json.dumps(rig, indent=2) + '\n', encoding='utf8')
    for name, point in points.items():
        print(name, point, flush=True)

write_rig()
bpy.ops.export_scene.fbx(filepath=str(D/'ar556_sentry.fbx'),use_selection=True,
    global_scale=STUDS_PER_METER,apply_unit_scale=False,bake_space_transform=True,
    axis_forward='-Z',axis_up='Y',use_triangles=True,path_mode='COPY',embed_textures=True,bake_anim=False,add_leaf_bones=False)

# Check the actual serialized geometry with the Blender FBX importer.
origins={o.name:o.location.copy() for o in models}
bpy.ops.object.select_all(action='DESELECT')
bpy.ops.import_scene.fbx(filepath=str(D/'ar556_sentry.fbx'),global_scale=1/STUDS_PER_METER,
                         use_image_search=False,bake_space_transform=True)
check=list(bpy.context.selected_objects)
assert len(check)==len(counts)
for o in check:
    name=o.name.split('.')[0]
    print('check',name,list(o.location),len(o.data.polygons),flush=True)
    assert len(o.data.polygons)==counts[name] and len(o.data.uv_layers)==1
    assert (o.location-origins[name]).length<1e-6
lo,hi=bounds(o.matrix_world@v.co for o in check for v in o.data.vertices)
print('readback',lo,hi,flush=True)
rig=json.loads((D/'rig.json').read_text())
for key,old,value in [('bboxMin','bbox_min',lo),('bboxMax','bbox_max',hi)]:
    assert (Vector(rig[key])-value).length<1e-6
    rig[key]=rig[old]=list(value)
(D/'rig.json').write_text(json.dumps(rig,indent=2)+'\n')
bpy.ops.object.delete()
scene.render.engine='CYCLES'
scene.cycles.samples=4
scene.cycles.use_denoising=True
scene.render.resolution_x=2400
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
for pos,power,size in [((.2,-.55,.8),12,.75),((-.5,-.4,-.23),3,.55),((.3,.4,.45),19,.55)]:
    bpy.ops.object.light_add(type='AREA',location=pos)
    light=bpy.context.object
    light.data.energy=power
    light.data.size=size
    aim(light,(.05,0,0))
bpy.ops.object.camera_add()
cam=scene.camera=bpy.context.object
for view,pos in [('right',(0,-2,0)),('left',(0,2,0)),('34',(.71,-.94,.37)),('top',(0,0,2))]:
    center=Vector((.094 if view=='34' else .058,0,.04 if view=='top' else -.025))
    cam.location=center+Vector(pos)
    aim(cam,center)
    cam.data.type='PERSP' if view=='34' else 'ORTHO'
    cam.data.ortho_scale=.93
    cam.data.lens=55
    scene.render.filepath=str(D/('preview_'+view+'.png'))
    bpy.ops.render.render(write_still=True)


import shutil
shutil.copyfile(D/'preview_right.png',D/'preview_side.png')

