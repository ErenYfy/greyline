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

def group(name, pivot=(0,0,0)):
    bpy.ops.object.select_all(action='DESELECT')
    for o in parts:
        o.select_set(True)
    bpy.context.view_layer.objects.active = o = parts[0]
    bpy.ops.object.join()
    parts.clear()
    o.name = o.data.name = name
    for v in o.data.vertices:
        v.co = (v.co - Vector(pivot))*MM
    o.location = Vector(pivot)*MM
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
def screw(x,z,y,r=3):
    s=1 if y>0 else -1
    rod((x,y-s,z),(x,y+s,z),r,S,8)
    rod((x,y+s,z),(x,y+1.1*s,z),r*.54,R,6)

def socket(x,z,y):
    # Recessed sling cup with stepped lip
    s=1 if y>0 else -1
    loft([[(x+r*cos(i*pi/8),y+s*t,z+r*sin(i*pi/8)) for i in range(16)]
          for t,r in [(-2,7),(2,7),(3,6),(3,4),(0,4)]],S,loop=True)
    rod((x,y-s,z),(x,y+.4*s,z),4.3,R,12)

for s in (-1,1):
    socket(-317,48,s*18)
    for x in (-299,-204):
        screw(x,47,s*21,4)
    for i in range(6):
        box(-299+i*6,16,2,1.3,9-i*.8,P,0,s*20)
    for x in (-337,-187):
        screw(x,48,s*17.5)
    for i in range(9):
        box(-288+i*9,64,5,1,1.3,S,y=s*17.5)
group('Stock_Poly')
# Forgings
upper=loft([[(x,y*k,z) for y,z in [(-10,74),(10,74),(14,68),(17,59),(17,47),
        (15,40),(15,35),(13,33.5),(-13,33.5),(-15,35),(-15,40),
        (-17,47),(-17,59),(-14,68)]]
      for x,k in [(-91,.8),(-76,1),(107,1),(126,.94),(136,.94)]])
cut(upper,box(54,53,94,34,18,A,3,-11))
box(54,53,94,1,18,R,y=5.8)
box(20,33,217,28,2,R)
lower=side([(-91,32),(128,32),(128,15),(116,9),(31,6),(-24,8),(-62,18),(-89,20)],29,A,1.4)
# Bound the selector UV island before the magazine controls.
bm=bmesh.new()
bm.from_mesh(lower.data)
bmesh.ops.bisect_plane(bm,geom=list(bm.verts)+list(bm.edges)+list(bm.faces),
                       plane_co=(-7,0,0),plane_no=(1,0,0))
bm.to_mesh(lower.data)
bm.free()
side([(-69,24),(-15,19),(-16,0),(-48,-6)],25,A,1)
# Chamfered well with a return inside the flared rim.
def section(a,b,w,c):
    return [(a+c,-w),(b-c,-w),(b,c-w),(b,w-c),(b-c,w),(a+c,w),(a,w-c),(a,c-w)]
loft([[(x,y,z+t*(x-81)) for x,y in section(a,b,w,c)]
      for z,t,a,b,w,c in [(21,0,29,130,18,5),(12,0,31,129,18,5),
      (-10,.13,34,130,18,4),(-13,.13,32,134,21,5),(-19,.13,32,134,21,5),
      (-20,.13,33,133,20,4),(-20,.13,37,126,16,3),(6,0,37,126,16,3),
      (21,0,37,126,16,3)]],A,loop=True)
frame = parts[:]
parts.clear()
start = 0
# Swept grip with palm swell
palm_panels = []
side([(-62,18),(-18,10),(-23,-8),(-35,-29),(-56,-102),(-61,-109),(-101,-98),(-94,-82),(-74,-27),(-62,-6)],33,P,5,seg=3)
side([(-100,-92),(-56,-102),(-58,-111),(-104,-100)],34,P,2)
for s in (-1,1):
    palm_panels.append(side([(-56,-12),(-34,-17),(-60,-94),(-91,-86)],2,R,.7,s*16.5))
    for i in range(4):
        x,z=-55-i*3,-54-i*8
        side([(x-9,z+1),(x+9,z-3),(x+9,z-5),(x-10,z-1)],1.8,P,.5,s*17.7)
for item in parts[start:]:
    for v in item.data.vertices:
        v.co.x -= .14*v.co.z
palm_lo, palm_hi = bounds(v.co for panel in palm_panels for v in panel.data.vertices)
for s in (-1,1):
    screw(-44,-22,17.4*s,3.8)
    for i in range(7):
        for j in range(5):
            x=-52+j*3.2-i*.8+(i%2)*1.5
            z=-28-i*3.2-j*.6
            rod((x,s*17.35,z),(x,s*18,z),1.05,P,5,0,.7)
group('Grip_Poly')
side([(-32,10),(-20,10),(-16,-9),(-11,-15),(16,-16),(24,-12),
      (28,11),(39,12),(37,-17),(20,-23),(-15,-22),(-23,-16)],16,A,1.6)
for s in (-1,1):
    screw(30,-13,8*s)
frame.extend(parts)
parts.clear()
trigger_profile = [(0,14),(9,14),(4,2),(4,-5),(11,-12),(6,-12),(-2,-6),(-3,1)]
side(trigger_profile,6,S,1)
# Straight finger contact between the upper slope and the curved shoe.
trigger = sum((Vector((x,0,z)) for x,z in trigger_profile[2:4]), Vector()) / 2
for i in range(4):
    box(4,-4+i*1.6,1,5,.65,A,.2)
group('Trigger',(4,0,12))
# Port, hinge, deflector, assist, pins and controls
tube(8,101,54,11,S,24,.6)
tube(67,72,54,11.3,A)
rod((48,-10,54),(48,-11.3,54),4,A,12)
for x in (29,35,41):
    rod((x,-10,56),(x,-11.1,56),1.6,R,8)
box(86,51,19,3,4,A,.7,-10)
group('Bolt',(54,0,54))
rod((4,-19,42),(104,-19,42),2.2,S,8)
side([(-17,42),(-18,61),(-7,67),(2,62),(1,43)],14,A,2,-20)
rod((-32,-12,49),(-68,-30,49),8,A,12,0)
rod((-66,-29,49),(-76,-34,49),9,S,12,0)
box(7,51,17,7,37,A,2,16)
frame.extend(parts)
parts.clear()
box(19,31,9,10,31,S,1,19)
box(19,43,15,5,12,A,1,24)
for i in range(4):
    box(19,39+i*2.6,12,1.6,1,S,.25,26.6)
group('BoltCatch',(19,18,30))
rod((22,-19,16),(22,18,16),4,S)
box(22,16,11,6,9,A,1.5,-19)
for i in range(4):
    box(18.5+i*2.3,16,1,2,7,S,.3,-22)
box(35,17,30,4,7,S,1,18)
group('MagRelease',(22,0,16))
rod((-32,-18,21),(-32,18,21),6,S,16,.6)
for s in (-1,1):
    side([(-29,24),(-48,25),(-51,20),(-32,17)],6,A,1,s*19)
    for i in range(5):
        box(-47+i*3,21.5,1.4,2,4,S,0,s*22)
    screw(-32,21,s*22)
group('Selector',(-32,0,21))
parts.extend(frame)
for s in (-1,1):
    for x,z in [(-66,24),(119,23)]:
        rod((x,s*12,z),(x,s*18,z),8,A,12,0)
        rod((x,s*17,z),(x,s*19,z),4.8,S,12)
    for x,z,r in [(-9,18,3),(8,23,3)]:
        rod((x,s*13,z),(x,s*18,z),r,S,10)
    side([(11,28),(45,28),(50,22),(30,24),(14,24),(14,12),(19,9),
          (31,9),(31,5),(17,5),(10,10)],5,A,.7,s*16)
    side([(33,23),(42,23),(45,-14),(39,-15)],4,A,.8,s*18)
# 18 inch barrel, shoulder and gas block
barrel_end = 126 + 18*25.4
tube(126,501,54,10.6,A,16)
muzzle_mount = end_center(tube(501,barrel_end,54,10.6,S,16,.6))
tube(131,164,54,16,A)
tube(406,436,54,14,S)
rod((142,0,68),(420,0,68),2.5,S,8)
tube(564,575,54,12,S)
for x in (514,519,524,561):
    tube(x,x+2,54,11,A)
for s in (-1,1):
    for x in (-66,119):
        screw(x,24,19*s,3.5)
# Separate the two rail runs at the barrel nut.
rail_tops=[]
def rail(first,last,a,b):
    box((a+b)/2,74,b-a,16,7,A,1)
    for i in range(first,last):
        x=-78+i*10.15
        tooth=loft([[(t+d*(.5 if z==83 else 0),y,z) for y,z in
                     [(-8,77),(-10.6,80),(-8,83),(8,83),(10.6,80),(8,77)]]
                    for t,d in [(x,1),(x+5.4,-1)]],A)
        lo,hi=extents(tooth)
        rail_tops.append(((lo.x+hi.x)/2,0,hi.z))
rail(0,21,-79,135)
group('Receiver')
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
for s in (-1,1):
    socket(495,54,21*s)
    for x in (142,155):
        screw(x,41,24*s)
        screw(x,56,22.5*s)
    for i in range(8):
        x=185+i*41
        cut(shell,box(x,39,24,15,4,A,1,20*s))
rail(21,57,136,502)
group('Handguard')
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
# Cross bands, floor latch and feed lips
for t in [.078,.144,.21,.279]:
    sweep([t-.004,t+.004],-41,41,16,4)
loft([[(81+435*(1-cos(t))+u*cos(t),y,(u-435)*sin(t))
       for u,y in section(-a,a,w,4)]
      for t,a,w in [(.295,41,16),(.299,43,17),(.315,43,17),(.319,41,16)]],A)
for s in (-1,1):
    box(75,10,61,3,7,P,1,s*11)
    box(64,13,39,4,2,S,.5,s*10)
    for i in range(4):
        t=.092+i*.012
        u=1
        z=(u-435)*sin(t)
        x=81+435*(1-cos(t))+u*cos(t)
        rod((x,s*14,z),(x,s*14.6,z),1.6,R,8)
loft([[(81+435*(1-cos(t))+u*cos(t),y,(u-435)*sin(t))
       for u,y in section(-13,13,9,2)] for t in (.318,.324)],P,.45)
group('Magazine',(81.5,0,-20))
# Three lateral windows through a hollow brake
tube(574,584,54,13,A,12)
brake=ring(583,638,54,14,7,S,16)
for x in [586,589,634]:
    ring(x,x+1.4,54,14.4,13,A)
for x in [596,611,626]:
    cut(brake,side([(x-6,48),(x+3,48),(x+6,60),(x-3,60)],36))
muzzle=end_center(ring(637,641,54,13,5,S,16))
group('Muzzle')
for x,name in [(484,'SightFront'),(-56,'SightRear')]:
    box(x,85,32,28,9,A,1.5)
    rod((x,-16,92),(x,16,92),6,S,12,0)
    for s in (-1,1):
        screw(x,92,16*s,4)
        screw(x-10,85,14*s)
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
    for i in range(4):
        box(-95+i*4,69,2,2,7,S,0,33*s)
group('ChargingHandle',(-90,0,70))

bpy.ops.object.select_all(action='SELECT')
# One shared sRGB atlas. Rows are measured from the top in pixels.
import numpy as np
import subprocess, shutil
folder=D/'textures'
folder.mkdir(exist_ok=True)
path=folder/'Longrun.png'
rng=np.random.default_rng(308)
atlas=np.ones((1024,1024,4),dtype=np.float32)
rows={A:0,S:128,P:256,R:384}
for start,end,rgb,noise in [
    (0,128,[52,60,67],3),(128,256,[85,89,92],6),
    (256,384,[66,66,63],5),(384,512,[31,32,33],4),
    (512,928,[52,60,67],3),(928,1024,[97,101,103],13)]:
    grain=rng.normal(0,noise,(end-start,1024))
    if start==0 or start==928:
        grain+=rng.normal(0,noise*.65,(end-start,1))
    if start==384:
        y,x=np.indices(grain.shape)
        grain+=np.sin(x*.72)*np.cos(y*.72)*12
    atlas[start:end,:,:3]=(np.array(rgb)+grain[:,:,None])/255
img=bpy.data.images.new('Longrun',1024,1024,alpha=False)
img.pixels.foreach_set(atlas[::-1].clip(0,1).flatten())
img.filepath_raw=str(folder/'grain.png')
img.file_format='PNG'
img.save()
bpy.data.images.remove(img)
# Rasterize at native resolution using Windows system fonts.
paint=r"""
Add-Type -AssemblyName System.Drawing
$im=[Drawing.Bitmap]::FromFile((Resolve-Path grain.png).Path)
$g=[Drawing.Graphics]::FromImage($im)
$g.TextRenderingHint='AntiAliasGridFit'
$g.SmoothingMode='AntiAlias'
$ink=[Drawing.SolidBrush]::new([Drawing.Color]::FromArgb(177,181,178))
function Stamp($label,$x,$y,$size) {
    $font=[Drawing.Font]::new('Arial',$size,[Drawing.FontStyle]::Bold,[Drawing.GraphicsUnit]::Pixel)
    $g.DrawString($label,$font,$ink,$x,$y)
    $font.Dispose()
}
$pen=[Drawing.Pen]::new($ink,12)
$g.DrawLines($pen,[Drawing.Point[]]@('292,596','332,665','372,596'))
$g.DrawLines($pen,[Drawing.Point[]]@('313,596','332,627','351,596'))
Stamp 'VOSTREL ARMS' 390 580 46
Stamp 'SR308   LONGRUN' 391 635 31
Stamp 'VA  26-034781' 392 671 23
Stamp 'S' 405 833 24
Stamp 'S' 875 833 24
$ink.Color=[Drawing.Color]::IndianRed
Stamp 'F' 510 810 22
Stamp 'F' 770 810 22
$ink.Color=[Drawing.Color]::Silver
Stamp 'CAL  .308' 770 746 27
$im.Save((Join-Path $PWD 'Longrun.png'),[Drawing.Imaging.ImageFormat]::Png)
$g.Dispose()
$im.Dispose()
"""
subprocess.run(['powershell.exe','-NoProfile','-NonInteractive','-Command',
                "$ErrorActionPreference='Stop'\n"+paint],cwd=folder,check=True)
(folder/'grain.png').unlink()
image=bpy.data.images.load(str(path))
for mat in rows:
    tree=mat.node_tree
    tex=tree.nodes.new('ShaderNodeTexImage')
    tex.image=image
    tex.location=(-400,250)
    tree.links.new(tex.outputs['Color'],tree.nodes['Principled BSDF'].inputs['Base Color'])

def unwrap(o):
    mesh=o.data
    uv=mesh.uv_layers.new(name='Surface')
    for f in mesh.polygons:
        mat=mesh.materials[f.material_index]
        n=f.normal
        axis=max(range(3),key=lambda i:abs(n[i]))
        pts=[(mesh.vertices[i].co+o.location)*1000 for i in f.vertices]
        x,y,z=sum(pts,Vector())/len(pts)
        label=None
        if o.name=='Receiver' and mat==A and abs(n.y)>.999:
            if abs(abs(y)-18)<.01 and 40<x<125 and z<21:
                label=(82,6,512,632,7)
            elif abs(abs(y)-14.5)<.01 and z<32 and x<-7:
                label=(-32,21,780 if n.y>0 else 520,860,4.6)
            elif abs(y-17)<.01 and 46<z<60:
                label=(74,53,840,762,4)
        dirs=[(1,2),(0,2),(0,1)][axis]
        u,v=dirs
        span=max(p[v] for p in pts)-min(p[v] for p in pts)
        scale=min(5,86/max(span,.01),920/max(.1,max(p[u] for p in pts)-min(p[u] for p in pts)))
        row=rows[mat]+64
        if mat in (A,S) and sorted(map(abs,n))[1]>.32 and f.area<.000025 and f.index%4:
            row=975
        for i,p in zip(f.loop_indices,pts):
            if label:
                cx,cz,U,V,k=label
                a,b=U+(p.x-cx)*k*(-1 if n.y>0 else 1),V-(p.z-cz)*k
            else:
                a=512+(p[u]-(max(q[u] for q in pts)+min(q[u] for q in pts))/2)*scale
                b=row-(p[v]-(max(q[v] for q in pts)+min(q[v] for q in pts))/2)*scale
            uv.data[i].uv=(a/1024,1-b/1024)
    bm=bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.triangulate(bm,faces=list(bm.faces))
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()

for o in models:
    unwrap(o)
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
        'Port': (54,-17,53),
        'MagWell': (81.5,0,-20),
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
        'bboxMin': list(low), 'bboxMax': list(high),
        'bbox_min': list(low), 'bbox_max': list(high),
        'groups': {'Stock_Poly':'stock','Handguard':'handguard','Muzzle':'muzzleDevice'},
        'points': points,
    }
    return rig


bpy.ops.export_scene.fbx(filepath=str(D/'sr308_longrun.fbx'),use_selection=True,
    global_scale=STUDS_PER_METER,apply_unit_scale=False,bake_space_transform=True,
    axis_forward='-Z',axis_up='Y',use_triangles=True,path_mode='COPY',embed_textures=True,bake_anim=False,add_leaf_bones=False)

# Read the serialized FBX doubles, including the per-part translation.
from io_scene_fbx import parse_fbx
def children(node,key):
    return [e for e in node.elems if e.id==key]

def exported_bounds():
    root,_=parse_fbx.parse(str(D/'sr308_longrun.fbx'))
    objects=children(root,b'Objects')[0]
    assert any(children(v,b'Content') for v in children(objects,b'Video'))
    def name(o):
        return o.props[1].split(b'\0')[0].decode()
    translations={}
    for model in children(objects,b'Model'):
        props={p.props[0]:np.array(p.props[-3:]) for p in children(children(model,b'Properties70')[0],b'P')}
        translations[name(model)]=props.get(b'Lcl Translation',np.zeros(3))
        assert np.allclose(props.get(b'Lcl Rotation',0),0)
        assert np.allclose(props.get(b'Lcl Scaling',1),1)
    assert set(translations)==set(counts)
    ids={m.props[0]:name(m) for m in children(objects,b'Model')}
    links={c.props[1]:ids[c.props[2]] for c in children(children(root,b'Connections')[0],b'C')
           if c.props[0]==b'OO' and c.props[2] in ids}
    clouds=[]
    for geo in children(objects,b'Geometry'):
        assert len(children(geo,b'LayerElementUV'))==1
        idx=np.array(children(geo,b'PolygonVertexIndex')[0].props[0]).reshape(-1,3)
        assert len(idx)==counts[links[geo.props[0]]] and (idx[:,2]<0).all()
        verts=np.array(children(geo,b'Vertices')[0].props[0]).reshape(-1,3)
        xyz=(verts+translations[links[geo.props[0]]])[:,[0,2,1]]*[1,-1,1]/(100*STUDS_PER_METER)
        clouds.append(xyz)
    data=np.concatenate(clouds)
    return data.min(0).tolist(),data.max(0).tolist()

low,high=exported_bounds()
print('FBX bounds',low,high,flush=True)
rig_path=D/'rig.json'
rig=write_rig()
assert np.allclose([low,high],[rig['bboxMin'],rig['bboxMax']],rtol=0,atol=1e-7)
rig['bbox_min']=rig['bboxMin']=low
rig['bbox_max']=rig['bboxMax']=high
rig_path.write_text(json.dumps(rig,indent=2)+'\n',encoding='utf8')
saved=json.loads(rig_path.read_text())
assert (saved['bboxMin'],saved['bboxMax'])==exported_bounds()

scene.render.engine='BLENDER_EEVEE'
scene.render.resolution_x=2400
scene.render.resolution_y=1080
scene.render.resolution_percentage=100
scene.eevee.taa_render_samples=14
scene.world=bpy.data.worlds.new('Studio')
scene.world.color=(.31,.31,.31)
if not scene.world.use_nodes:
    scene.world.use_nodes=True
scene.world.node_tree.nodes.get('Background').inputs[0].default_value=(.24,.24,.24,1)
scene.view_settings.view_transform='AgX'
scene.view_settings.look='AgX - Medium High Contrast'
def aim(o,p):
    o.rotation_euler=(Vector(p)-o.location).to_track_quat('-Z','Y').to_euler()
for pos,power,size in [((.2,-.55,.8),16,.75),((-.5,-.4,-.23),3,.55),((.3,.4,.45),14,.55)]:
    bpy.ops.object.light_add(type='AREA',location=pos)
    light=bpy.context.object
    light.data.energy=power
    light.data.size=size
    aim(light,(.05,0,0))
bpy.ops.object.camera_add()
cam=scene.camera=bpy.context.object
for view,pos in [('right',(0,-2,0)),('left',(0,2,0)),('34',(.75,-1.15,.42)),('top',(0,0,2))]:
    center=Vector(( .208 if view=='34' else .1245,0,.04 if view=='top' else (-.005 if view=='34' else -.016)))
    cam.location=center+Vector(pos)
    aim(cam,center)
    cam.data.type='PERSP' if view=='34' else 'ORTHO'
    cam.data.ortho_scale=1.145
    cam.data.lens=51
    scene.render.filepath=str(D/('preview_'+view+'.png'))
    bpy.ops.render.render(write_still=True)


shutil.copyfile(D/'preview_right.png',D/'preview_side.png')

readme=D/'README.md'
doc=readme.read_text(encoding='utf8')
table=''.join(f'| {name} | {n:,} |\n' for name,n in counts.items())
table+=f'| **Total** | **{sum(counts.values()):,}** |'
readme.write_text(doc[:doc.index('| Stock_Poly |')]+table+
                  doc[doc.index('\n',doc.index('| **Total**')):],encoding='utf8')
