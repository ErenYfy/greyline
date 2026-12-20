"""Varrow HC Helmet. Dimensions in mm relative to Head."""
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
shell, rim, loop, rail, web, clip, metal, dark = range(8)
palette = ['8A8B8C','767676','A8946C','A8946C','978569','776649','B8A174','242326','2C2C2E','473F32']
black, recess = 8,9

def profile(i):
    return np.interp(min(i,48-i), [0,3,6,8,9,10,11,13,14,15,16,19,24],
                     [35,34,32,31,37,78,85,85,81,60,55,64,70])

def ring(c,w,z,peak=0,edge=False):
    row=[]
    for i in range(48):
        x,y,_=point(i,c,w-c,0)
        row.append((x,y-peak*max(0,1-(min(i,48-i)/8)**2),
                    profile(i)+z if edge else z))
    return row

part('Shell')
# Rounded-square sections progressively shrink into the crown.
dome=[(79,193.2,99,5),(75,190,119,4),(65,184,139,3),
      (54,175,158,2),(42,162,176,1),(31,146,192,0),
      (22,126,205,0),(16,103,215,0),(11,78,222,0),
      (7,51,226.6,0),(2,23,229,0),(3,14,229.6,0)]
loft([ring(96,118,176),ring(96,151,157),ring(96,175,124),
      ring(92,178,4,0,True),ring(83,187,1,18,True),
      ring(83,190,11,16,True)]+[ring(*r) for r in dome],shell)
for f in h.bm.faces:
    if f.calc_center_median().z<.569 and f.normal.z<-.6:
        f.smooth=False

part('Trim')
loft([ring(83,w,z,p,True) for w,z,p in [(185,0,19),(191,0,19),(193,2,19),
      (193,9,17),(191,11,17),(188,11,17)]],rim,True)

def screw(p,a,r):
    disc(p,a,r,3,metal,12)
    disc(Vector(p)+Vector(a)*1.6,a,r*.5,1,dark,6)

part('Shroud')
# Open socket and side windows show the grey shell beneath.
def mount(x,z,d):
    return (x,-207+.225*(z-46)+.00065*x*x-d,z)

def frame(outer,inner,depth):
    rows=[]
    for (x,z),(u,v) in zip(outer,inner):
        rows.append([mount(x,z,-6),mount(x,z,depth-2),
                     mount(.78*x+.22*u,.78*z+.22*v,depth),
                     mount(.21*x+.79*u,.21*z+.79*v,depth),
                     mount(u,v,depth-2),mount(u,v,-6)])
    loft(rows,black,True,smooth=False)

frame([(-23,44),(23,44),(31,53),(28,122),(22,128),(-22,128),(-28,122),(-31,53)],
      [(-17,54),(17,54),(21,60),(19,114),(15,118),(-15,118),(-19,114),(-21,60)],15)
loft([[mount(x,z,d) for x,d in [(-w,-8),(-w,9),(w,9),(w,-8)]]
      for z,w in [(124,22),(147,15),(155,7)]],black,smooth=False,bev=1.6)
screw(mount(0,142,10),(0,-1,.225),7)
for s in (-1,1):
    frame([(s*x,z) for x,z in [(24,46),(62,69),(68,80),(65,92),(25,126)]],
          [(s*x,z) for x,z in [(31,61),(48,74),(53,83),(51,91),(30,111)]],10)
    screw(mount(s*59,82,11),(0,-1,.225),7)
    box(mount(s*25,90,15),(5,5,50),black,1,-.221)
    box(mount(s*32,47,10),(19,12,8),dark,1.3,-.221)
box(mount(0,47,16),(40,7,7),black,1,-.221)

part('Trim')
for s in (-1,1):
    path=[(s*37,-217,47),(s*49,-211,47)]
    for i in range(2,10):
        x,y,_=point(i,83,111,0)
        path.append((s*x,y-17*max(0,1-(i/8)**2),47+5*(i-2)/7))
    h.rope(path+[(s*199,-75,59)],3.3,rail,n=8)

part('Panels')
# Interpolate on the actual meridians to keep the loop backing seated.
def patch(start,path,span):
    rows=[]
    for j,(c,r,z,p) in enumerate(path):
        end=span-(.36 if j in (0,len(path)-1) else 0)
        steps=[-end]+[k for k in range(-5,6) if abs(k)<span-.4]+[end]
        def pt(t,d):
            i=(start+t)%48
            x,y,_=point(i,c,r-c+d,0)
            return (x,y-p*max(0,1-(min(i,48-i)/8)**2),z+d*(193-r)/105)
        rows.append([pt(t,3.2) for t in steps]+[pt(t,-2) for t in reversed(steps)])
    loft(rows,loop,smooth=False)

for side in (12,36):
    patch(side,[(71,188,126,3.6)]+dome[2:7],3.72)
    patch(side,dome[6:9],2.73)
patch(24,[(80,193,85,0)]+dome[:8],5.35)

part('Rails')
# Twin flanges around a 126 x 34 mm accessory track.
for s in (-1,1):
    def extrusion(section,path):
        loft([[(s*(192+d),y,z+t) for d,t in section] for y,z in path],rail,smooth=False)
    track=[(-103,61),(-99,77),(-85,95),(-72,102),(-63,103),(63,103),(77,100),(91,88),(95,77)]
    extrusion([(-7,-17),(4,-17),(6,-14),(6,14),(4,17),(-7,17)],track)
    for sign in (-1,1):
        extrusion([(d,t*sign) for d,t in [(4,8),(13,7),(16,9),(16,14),(13,17),(4,17)]],track[2:-1])
    for y in range(-54,55,18):
        box((s*198,y,103),(1,6,16),recess,0)
        box((s*200,y+9,103),(5,12,16),rail,.65)
        for z in (91,115):
            box((s*208,y,z),(.6,6,6),clip,0)
    box((s*200,-63,103),(5,12,16),rail,.65)
    # Downturned rear leg and clamp seats.
    loft([[(s*x,y,z) for x,y in [(185,76),(201,76),(201,110),(185,110)]]
          for z in (13,84)],rail,bev=3,smooth=False)
    box((s*202,93,42),(6,18,45),clip,1.8)
    box((s*205,93,43),(4,11,38),rail,1)
    for y,z in [(-93,70),(92,80)]:
        disc((s*199,y,z),(s,0,0),18,12,clip,16)
        disc((s*205,y,z),(s,0,0),14,6,dark,12)
        disc((s*208,y,z),(s,0,0),10,4,black,8)
        box((s*209.8,y,z),(.4,14,3),dark,0)

part('Harness')
def band(path,width,m=web,axis=(1,0,0)):
    rows=[]
    for j,p in enumerate(path):
        tangent=Vector(path[min(len(path)-1,j+1)])-Vector(path[max(0,j-1)])
        a=tangent.cross(Vector(axis)).normalized()
        b=a.cross(tangent).normalized()
        if axis[2]:a,b=b,a
        rows.append([Vector(p)+a*(i*width/2)+b*k for i,k in [(-1,-2),(-1,2),(1,2),(1,-2)]])
    loft(rows,m,smooth=False)

def wrap(y0,z):
    return [point(i,96,79,z) for i in range(-9,10)] if y0<0 else [
        point(i,96,79,z) for i in range(15,34)]

# Roll the lower webbing inward with the chin radius.
def chin(width,tilt):
    rows=[]
    for i in range(-9,10):
        row=[]
        for t,d in [(-1,-2),(-1,2),(1,2),(1,-2)]:
            a=tilt*(1-.35*abs(i)/9)+t*width/156
            r=(79+d)*cos(a)
            row.append(point(i,96,r,-96+(79+d)*sin(a)))
        rows.append(row)
    loft(rows,web,smooth=False)
chin(21,-.25)
chin(13,-.71)
band(wrap(1,-103),23,axis=(0,0,1))
band(wrap(1,-62),25,axis=(0,0,1))
for s in (-1,1):
    def strap(points,width=21):
        band([(s*x,y,z) for x,y,z in points],width)
    strap([(184,-77,65),(175,-76,22),(174,-87,-66),(174,-98,-135)],23)
    strap([(185,99,80),(175,98,-58),(175,96,-104)])
    strap([(175,-97,-133),(175,-87,-128),(175,96,-103)])
    for y,z,angle in [(-81,-18,-.13),(98,-69,0)]:
        box((s*178,y,z),(9,31,29),clip,2,angle)
        box((s*183,y,z),(3,18,19),web,1,angle)
    box((s*177,-99,-127),(11,34,32),clip,3)
    box((s*183,-99,-127),(4,22,17),rail,1)
    box((s*71,177,-83),(22,7,61),web,2)
box((0,179,-82),(123,12,70),clip,5,seg=2)
box((0,185,-82),(105,6,52),web,2)
for z in (-96,-68):box((0,189,z),(77,3,5),clip,1)
for s in (-1,1):
    box((s*170,-119,-134),(12,29,21),clip,2,.48)
    box((s*176,-119,-134),(4,18,14),web,1,.48)

def finish(x,y,z,d,idx,pal):
    i=idx.astype(int)
    cloth=(i==loop)|(i==web)
    rng=np.random.default_rng(42)
    grain=rng.normal(size=len(i))
    stitch=(i==loop)&(abs(d-3)<.85)&((x+y+z)%6<4)
    rgb=np.array([list(bytes.fromhex(c)) for c in pal])[i].astype(float)
    rgb+=(grain*np.where(cloth,7,1.8)-stitch*29-11*np.exp(-d/1.3))[:,None]
    n=rng.normal(size=(len(i),2))*np.where(cloth,12,2)[:,None]
    # Staggered tufts, with a little jitter in fibre direction and pile height.
    mask=i==loop
    u=(np.where(abs(x[mask])>abs(y[mask]),y[mask],x[mask]))
    v=z[mask]-.7*np.maximum(abs(x[mask]),abs(y[mask]))
    phase=2*pi*v/5.4+.22*grain[mask]
    row=2*pi*u/5+.8*np.sin(phase/2)+.18*grain[mask]
    pile=np.cos(row)*np.cos(phase)
    rgb[mask]+=(5*pile-2*grain[mask])[:,None]
    n[mask]+=20*np.c_[np.sin(row)*np.cos(phase),np.cos(row)*np.sin(phase)]
    rough=np.where(cloth,222,np.where(i==metal,112,178))+grain*3
    rough[mask]+=12*pile+grain[mask]*4
    nz=np.sqrt(np.maximum(0,127**2-(n*n).sum(1)))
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
assert np.array_equal(np.round(np.array([width,rise,drop,brim-brow])/280,3),[1.500,.220,.350,.032])
assert sum(counts.values())<10000
assert vertices[:,1].min()>-168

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
    sc.view_settings.exposure=-1.72
    sc.render.engine='CYCLES'
    sc.cycles.samples=16
    sc.cycles.use_denoising=True
    sc.cycles.max_bounces=3
    sc.render.resolution_x=sc.render.resolution_y=size
    sc.render.resolution_percentage=100
    sc.world=bpy.data.worlds.new('Studio')
    sc.world.color=(.09,.13,.19)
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
    for view,vec in [('closeup',detail[2]),('34',(.77,-1,.18)),('front',(0,-1,0)),('back',(0,1,0)),('left',(1,0,0))]:
        if view=='34':mannequin()
        target,cam.data.ortho_scale=detail[:2] if view=='closeup' else (center,scale)
        cam.location=Vector(target)+Vector(vec)*2
        aim(cam,target)
        if view=="34":cam.rotation_euler.rotate_axis("Z",.087)
        sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
        bpy.ops.render.render(write_still=True)

previews(root,obs,(0,0,.405),.597,((0,0,.43),.56,(.73,-1,.49)))
