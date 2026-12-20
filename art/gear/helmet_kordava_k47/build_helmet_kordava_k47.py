"""Kordava K-47. Dimensions in mm relative to Head."""
import sys
from pathlib import Path
from math import sin, cos, pi
import bpy, bmesh, numpy as np
from mathutils import Vector

sys.dont_write_bytecode = True
root = Path(__file__).resolve().parent
sys.path.insert(0, str(root.parent))
import gearkit as g
import gearkit_helmet as h
from gearkit_helmet import loft, box, disc, part, point

bpy.ops.wm.read_factory_settings(use_empty=True)
h.parts = {}
shell, rim, plate, web, clip, metal, dark = range(7)
palette=['4E5A3C','465135','39422E','656341','403C2D','434935','191D16']

# The ear skirt descends behind the brow and sweeps back up at the nape.
def profile(i):
    return np.interp(min(i,48-i),[0,3,5,6,7,8,9,10,11,12,14,16,19,21,24],
                     [36,35,31,26,15,-9,-38,-59,-70,-73,-73,-69,-64,-61,-60])

def ring(w,c,z,peak=0,follow=0,inside=False):
    row=[]
    if not inside:c*=.68
    for i in range(48):
        x,y,_=point(i,96,110,0)
        a=i*pi/24

        x=w*((1-c)*sin(a)+c*x/206)
        y=w*(-(1-c)*cos(a)+c*y/206)
        row.append((x,y*1.015-peak*max(0,cos(a))**4,z+follow*profile(i)))
    return row

part('Shell')
inner=[ring(95,.65,183,inside=True),ring(138,.86,174,inside=True),ring(166,.98,147,inside=True),
       ring(177,1,112,inside=True),ring(181,1,6,0,1,inside=True)]
lower=[ring(210,.75,2,12,1),ring(211,.75,10,11,1),
       ring(207,.76,22,9,.94),ring(206,.77,42,7,.72),
       ring(205,.78,64,5,.46)]
dome=[(202,.78,93,4),(198,.78,114,3),(192,.77,134,2),
      (184,.75,153),(173,.71,171),(160,.66,187),(144,.59,201),
      (126,.51,213),(104,.42,222),(80,.33,229),(54,.22,234),
      (28,.11,237),(10,.03,238)]
loft(inner+lower+[ring(*r) for r in dome],shell)
part('Trim')
loft([ring(w,.75,z,p,1) for w,z,p in [(205,0,12),(214,0,12),(217,3,12),
     (217,7,11),(214,12,11),(210,15,10),(207,14,10)]],rim,True)

part('Shroud')
# Face coordinates along the inclined plate, with a closed recessed slot.
def mount(x,t,d):
    return (x,-219+.2*t-.9798*d,51+.9798*t+.2*d)
def rect(w,h,r):
    return [(-w+r,-h),(w-r,-h),(w,-h+r),(w,h-r),(w-r,h),
            (-w+r,h),(-w,h-r),(-w,-h+r)]
def panel(w,h,r,t,d):
    return [mount(x,t+y,d) for x,y in rect(w,h,r)]
loft([panel(29,40,4,42,-8),panel(30.8,42,5,42,4),
      panel(29,40,4,42,7),panel(11,26,3,38,7),
      panel(9,24,2,38,5),panel(9,24,2,38,-8)],plate,True,False)
loft([panel(11,26,2,38,-4),panel(11,26,2,38,1)],dark,smooth=False)
for t in (6,78):
    box(mount(0,t,10),(39,10,7),plate,1.3,-.20136)
for s in (-1,1):
    box(mount(s*26,42,8),(6,7,51),plate,1.2,-.20136)
    box(mount(s*5,32,2),(4,3,34),clip,.6,-.20136)

part('Hardware')
for s in (-1,1):
    for z,ang in [(80,-.68)]:
        axis=Vector((s*cos(ang),sin(ang),.045)).normalized()
        # Locate the washer on the interpolated temple surface.
        a,b=[Vector(row[6]).lerp(Vector(row[7]),.28) for row in (lower[-1],ring(*dome[0]))]
        p=a.lerp(b,(z-a.z)/(b.z-a.z))
        p.x*=s
        p+=axis*1.6
        disc(p,axis,12,7,dark,16)
        disc(p+axis*4,axis,10.8,4,metal,12)
        # Two raised halves leave a diagonal screwdriver slot.
        u=Vector((0,.83,.56))
        v=axis.cross(u).normalized()
        u=v.cross(axis)
        for k in (-1,1):
            loft([[p+axis*d+u*(9*cos(a))+v*k*(1+7.8*sin(a))
                  for a in np.linspace(0,pi,9)] for d in (5,7)],metal,smooth=False)

part('Harness')
# Fold the anchor tabs out into the inside of the shell.
for s in (-1,1):
    for i,z in [(6.3,36),(16,-14)]:
        loft([[(s*x,y,h) for x,y,h in [
            point(i+t*.48,96,r+d*2.5,height)
            for t,d in [(-1,-1),(-1,1),(1,1),(1,-1)]]]
            for r,height in [(80,z-8),(82,z+5),(86,z+16)]],clip,smooth=False)
# Wrap both chin bands around the rounded jaw, tapering into the side webbing.
def chin(tilt,width,mat,span,radius):
    rows=[]
    for i in np.linspace(-span,span,int(span*4)+1):
        row=[]
        for t,d in [(-1,-2),(-1,2),(1,2),(1,-2)]:
            a=tilt*(1-.48*(abs(i)/7)**3)+t*width/(2*radius)
            row.append(point(i,96,(radius+d)*cos(a),-96+(radius+d)*sin(a)))
        rows.append(row)
    loft(rows,mat,smooth=False)
chin(-.32,21,web,7,80)
chin(-.79,14,web,7,80)
def cup(radius,width,span,mat):
    rows=[]
    for j in range(9):
        a=-.575+(j/8-.5)*width/radius
        x=span*(1-.35*(j/4-1)**2)
        rows.append([(s*x,-96-(radius+d)*cos(a),-96+(radius+d)*sin(a))
                     for s,d in [(-1,-2),(-1,2),(1,2),(1,-2)]])
    loft(rows,mat,smooth=False)
cup(83,54,39,clip)
cup(86,35,31,web)
disc((0,-170,-143),(0,-.85,-.53),9,5,metal,16)

for s in (-1,1):
    def strip(path,w,m=web,r=80,depth=2):
        rows=[]
        for i,z in path:
            rows.append([(s*x,y,h) for x,y,h in [
                point(i+t*w*6/(pi*r),96,r+d*depth,z)
                for t,d in [(-1,-1),(-1,1),(1,1),(1,-1)]]])
        loft(rows,m,smooth=False)
    strip([(6.5,-131),(6.45,-105),(6.25,-48),(6.3,9),(6.3,48)],24)
    strip([(6.26,-58),(6.26,-49)],27,clip,81,3)
    strip([(6.3,4),(6.3,22)],30,clip,81,4)
    strip([(6.5,-137),(6.5,-118)],28,clip,80,3)
    # Rising rear strap and its two-bar slider.
    path=[(6.5,-129),(7,-126),(8,-122),(9,-118),(10,-112),
          (11,-104),(12,-94),(13,-81),(14,-64),(15,-42),(16,-20)]
    def sling(path,m,r,w):
        loft([[(s*x,y,h) for x,y,h in [point(i,96,r+d,z+t*w/2)
              for d,t in [(-2,-1),(2,-1),(2,1),(-2,1)]]] for i,z in path],m,smooth=False)
    sling(path,web,79,20)
    sling([(9.5,-115),(10.5,-108)],clip,82,27)
    sling([(9.66,-114),(10.34,-109)],web,85,16)
    strip([(16,-28),(16,0)],26,clip,80,3)

def finish(x,y,z,d,idx,pal):
    i=idx.astype(int)
    rng=np.random.default_rng(47)
    cloth=i==web
    grain=rng.normal(size=len(i))
    weave=np.sin(2*pi*(z+.23*y+.15*x)/3.6)*cloth
    rgb=np.array([list(bytes.fromhex(c)) for c in pal])[i].astype(float)
    rgb+=(grain*np.where(cloth,5,1.4)+weave*4)[:,None]
    n=rng.normal(size=(len(i),2))*np.where(cloth,13,2.4)[:,None]
    n[:,1]+=10*weave
    nz=np.sqrt(np.maximum(0,127**2-(n*n).sum(1)))
    rough=np.where(cloth,222,np.where(i==metal,132,187))+grain*4+weave*9
    return np.c_[rgb,128+n,128+nz,rough,(i==metal)*190]

obs=[]
for name,b in h.parts.items():
    m=bpy.data.meshes.new(name)
    bmesh.ops.triangulate(b,faces=list(b.faces))
    b.to_mesh(m)
    b.free()
    o=bpy.data.objects.new(name,m)
    bpy.context.collection.objects.link(o)
    for c in palette:m.materials.append(bpy.data.materials.new(c))
    obs.append(o)

counts={o.name:len(o.data.polygons) for o in obs}
print(root.name,counts,sum(counts.values()),flush=True)
# Separate any folded projections at triangle boundaries before repacking.
for attempt in range(5):
    try:
        uv=g.unwrap(obs)
        break
    except AssertionError as err:
        frame=err.__traceback__.tb_next.tb_frame.f_locals
        if 'bad' not in frame or attempt==4:raise
        split=set(np.array(frame['pairs'])[frame['bad']].flatten())
        offset=0
        for o in obs:
            m=o.data
            m.uv_layers.remove(m.uv_layers.active)
            b=bmesh.new()
            b.from_mesh(m)
            edges={e for f in b.faces if f.index+offset in split for e in f.edges}
            offset+=len(b.faces)
            if edges:
                bmesh.ops.split_edges(b,edges=list(edges))
                b.to_mesh(m)
            b.free()
g.bake(root,obs,uv,palette,finish)
tris=g.export(root,obs)
bounds=[]
for name,t in tris.items():
    t=t*1000
    p=t.mean(1)
    v=(np.abs(p)-96).clip(0)
    norm=np.linalg.norm(v,axis=1)
    dirs=v*np.sign(p)/norm[:,None]
    gap=norm-72+((t-p[:,None])*dirs[:,None]).sum(2).min(1)
    gap=np.maximum(gap,(np.abs(t).min(1)*(np.sign(t).min(1)==np.sign(t).max(1))).max(1)-168)
    print(name, "clearance mm", gap.min(),t[gap.argmin()],flush=True)
    bounds.append(gap.min())
    assert gap.min()>0

vertices=np.concatenate(list(tris.values())).reshape(-1,3)*1000
edge=tris["Head_Trim"].reshape(-1,3)*1000
brim=edge[(abs(edge[:,0])<97)&(edge[:,2]<-180),1].min()
rear=edge[(abs(edge[:,0])<1)&(edge[:,2]>180),1].min()
width=np.ptp(vertices[:,0])
rise=vertices[:,1].max()-168
drop=168-rear
brow=22+3
print("stud fit",width/280,rise/280,drop/280,brim/280,(brim-brow)/280,min(bounds)/280,flush=True)
side=brow-edge[:,1].min()
shell_width=np.ptp(tris['Head_Shell'][:,:,0])*1000
assert np.allclose([width,rise,side],[434,70,98],atol=.01)
assert sum(counts.values())<10000 and vertices[:,1].min()>-168
report=['# Kordava K-47 fit and export','','FBX readback in Head space at 280 mm per stud. The brow line is 25 mm above Head centre.','',
        '| Measurement | Studs |','|---|---:|']
for label,value in [('Overall width',width),('Shell width without binding',shell_width),
        ('Crown above head',rise),('Rear drop from head top',drop),
        ('Brim above brow line',brim-brow),('Side below brow line',side),
        ('Minimum guaranteed head clearance',min(bounds))]:
    report.append(f'| {label} | {value/280:.4f} |')
report+=['','| Mesh | Triangles | Clearance lower bound (mm) |','|---|---:|---:|']
for name,gap in zip(tris,bounds):
    count=counts[name]
    report.append(f'| {name} | {count} | {gap:.3f} |')
report+= [f'| Total | {sum(counts.values())} | |','',
    'Zero intersections with the neutral 336 mm rounded cube (72 mm radius). Each triangle clears a supporting plane of the proxy.',
    'Identity transforms and one UV set per mesh verified in FBX. Zero UV overlaps across the shared atlas by triangle separating-axis test. Four 1024 x 1024 maps.']
(root/'CHECKS.md').write_text('\n'.join(report)+'\n')

def mannequin():
    def block(pos,dims,r,color):
        bpy.ops.mesh.primitive_cube_add(size=1,location=pos)
        o=bpy.context.object
        o.dimensions=dims
        bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
        m=o.modifiers.new('Round','BEVEL')
        m.width=r
        m.segments=16
        o.modifiers.new('Normals','WEIGHTED_NORMAL')
        mat=bpy.data.materials.new('Stand-in')
        mat.use_nodes=True
        mat.node_tree.nodes.get('Principled BSDF').inputs['Base Color'].default_value=(*color,1)
        o.data.materials.append(mat)
    block((0,0,.392),(.336,)*3,.072,(.86,.57,.41))
    block((0,0,0),(.56,.28,.448),.026,(.075,.095,.068))
    ink=bpy.data.materials.new('Face')
    ink.use_nodes=True
    ink.node_tree.nodes.get('Principled BSDF').inputs['Base Color'].default_value=(.065,.038,.033,1)
    def mark(x,z,w,h,ang=0):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=24,ring_count=12,location=(x,-.1682,.392+z))
        ob=bpy.context.object
        ob.scale=(w,.001,h)
        ob.rotation_euler.y=ang
        ob.data.materials.append(ink)
    for s in (-1,1):
        mark(s*.061,-.001,.012,.014)
        block((s*.061,-.1686,.414),(.059,.002,.006),.0009,(.036,.019,.016))
    mark(0,-.085,.037,.0035)
def previews(root,obs,center,scale,detail,size=800):
    sc=bpy.context.scene
    sc.view_settings.exposure=-1.48
    sc.render.engine='CYCLES'
    sc.cycles.samples=8
    sc.cycles.use_denoising=True
    sc.cycles.max_bounces=3
    sc.render.resolution_x=sc.render.resolution_y=size
    sc.render.resolution_percentage=100
    sc.world=bpy.data.worlds.new('Studio')
    sc.world.color=(.07,.095,.15)
    def aim(o,target):o.rotation_euler=(Vector(target)-o.location).to_track_quat('-Z','Y').to_euler()
    for pos,power,r in [((-.65,-.85,1.55),48,.95),((1,-.4,.85),22,.72),((.15,1,1.28),58,.65),((0,-.8,.31),11,.55)]:
        bpy.ops.object.light_add(type='AREA',location=pos)
        l=bpy.context.object
        l.data.energy=power
        l.data.shape='DISK'
        l.data.size=r
        aim(l,center)
    bpy.ops.object.camera_add()
    cam=sc.camera=bpy.context.object
    cam.data.type='ORTHO'
    (root/'previews').mkdir(exist_ok=True)
    for view,vec in [('closeup',detail[2]),('34',(.78,-1,.102)),('front',(0,-1,0)),('back',(0,1,0)),('left',(1,0,0))]:
        if view=='34':mannequin()
        target,cam.data.ortho_scale=detail[:2] if view=='closeup' else (center,scale)
        cam.location=Vector(target)+Vector(vec)*2
        aim(cam,target)
        if view=='34':
            cam.rotation_euler.rotate_axis('Z',.085)
        sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
        bpy.ops.render.render(write_still=True)

previews(root,obs,(0,0,.413),.56,((0,0,.43),.56,(.56,-1,.38)))





