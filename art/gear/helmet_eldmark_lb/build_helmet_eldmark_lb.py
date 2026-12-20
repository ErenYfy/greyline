"""Eldmark LB Shell. Dimensions in mm relative to Head."""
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
black,cord,stud=8,9,10
palette=['D8D4CC','89785F','A79367','B3A387','A18E73','766449','393737','19191A','29292B','A58A5D','BEA373']

def profile(i):
    return np.interp(min(i,48-i), [0,3,6,8,9,10,11,13,14,15,16,19,24],
                     [35,34,32,31,37,78,76,76,68,16,8,50,70])

def ring(c,w,z,peak=0,edge=False):
    row=[]
    for i in range(48):
        x,y,_=point(i,c,w-c,0)
        row.append((x,y-peak*max(0,1-(min(i,48-i)/8)**2),
                    profile(i)+z if edge else z))
    return row

part('Shell')
# Rounded-square sections progressively shrink into the crown.
dome=[(76,203,97,5),(72,199,120,4),(65,192,143,3),
      (57,181,164,2),(49,166,182,1),(40,148,198,0),
      (31,126,212,0),(22,100,223,0),(13,73,231,0),
      (6,46,235.6,0),(2,20,237.8,0)]
loft([ring(96,118,176),ring(96,151,157),ring(96,174,124),
      ring(96,176,4,0,True),ring(80,197,0,12,True),
      ring(80,201,10,10,True)]+[ring(*r) for r in dome],shell)
h.bm.normal_update()
for f in h.bm.faces:
    if f.calc_center_median().z<.48 and f.normal.z<-.6:f.smooth=False

part('Trim')
loft([ring(80,w,z,p,True) for w,z,p in [(194,-1,12),(200,-1,12),(202,1,12),
      (202,4,11),(200,6,11),(197,6,11)]],rim,True)

part('Shroud')
def screw(p,a,r):
    disc(p,a,r+1.6,3,dark,12)
    disc(Vector(p)+Vector(a)*2,a,r,4,stud,10)

def mount(x,z,d):
    return (x,-213+.105*(z-50)+.0039*max(z-95,0)**2-d,z)

# Open socket and three pierced lugs, with a bevel on both edges.
def frame(outer,inner,depth):
    rows=[]
    for (x,z),(u,v) in zip(outer,inner):
        rows.append([mount(x,z,-6),mount(x,z,depth-2),
                     mount(.8*x+.2*u,.8*z+.2*v,depth),
                     mount(.2*x+.8*u,.2*z+.8*v,depth),
                     mount(u,v,depth-2),mount(u,v,-6)])
    loft(rows,black,True,smooth=False)
frame([(-28,47),(28,47),(37,57),(36,128),(28,136),(-28,136),(-36,128),(-37,57)],
      [(-22,56),(22,56),(27,62),(26,123),(22,127),(-22,127),(-26,123),(-27,62)],14)
frame([(-34,131),(34,131),(19,162),(10,169),(-10,169),(-19,162)],
      [(-19,133),(19,133),(14,145),(7,149),(-7,149),(-14,145)],9)
disc(mount(0,157,4),(0,-1,.3),13,17,black,14)
screw(mount(0,157,13),(0,-1,.3),7)
for s in (-1,1):
    frame([(s*x,z) for x,z in [(31,49),(72,78),(77,89),(73,99),(32,133)]],
          [(s*x,z) for x,z in [(35,66),(54,82),(57,89),(54,98),(35,117)]],9)
    screw(mount(s*64,90,10),(0,-1,.12),7)
    h.rope([(s*24,-224,49),(s*30,-222,41),(s*44,-219,41)],3,black)
    h.rope([(s*35,-221,41),(s*58,-217,42)],5,metal)
    path=[(s*48,-219,42)]
    for i in np.arange(3,9.1,.5):
        x,y,_=point(i,79,127,0)
        path.append((s*x,y-10*max(0,1-(i/8)**2),profile(i)+10+max(i-7,0)*5))
    h.rope(path,3.2,cord,n=8)

part('Panels')
# Lattice of diamond openings draped around each rear quarter.
for s in (-1,1):
    def panel(u,v,d):
        z=129+v*60
        c,w=[np.interp(z,[r[2] for r in dome],[r[k] for r in dome]) for k in (0,1)]
        x,y,_=point(10.25+u*7.3,c,w-c+d,0)
        return s*x,y,z+d*.62
    for j in range(5):
        for k in range(2):
            rows=[]
            for a,b in [(-1,-1),(0,-1),(1,-1),(1,0),(1,1),(0,1),(-1,1),(-1,0)]:
                def pt(f,d):
                    return panel((j+.5+a*f*.5)/5,(k+.5+b*f*.5)/2,d)
                f=.31 if a*b else .69
                rows.append([pt(1,-2),pt(1,3),pt(f,3),pt(f,-2)])
            loft(rows,loop,True,smooth=False)

part('Rails')
for s in (-1,1):
    def railpt(y,z,d):
        return (s*(202+d-.0048*max(abs(y)-66,0)**2-.22*max(z-99,0)),y,z)
    track=[(-110,68),(-100,73),(-80,85),(-62,95),(-30,96),(30,96),(67,95),(88,89),(109,75),(117,53),(118,43)]
    def extrusion(section,path=track):
        loft([[railpt(y,z+t,d) for d,t in section] for y,z in path],rail,smooth=False)
    extrusion([(-10,-23),(6,-23),(9,-19),(9,20),(6,24),(-10,24)])
    for sign in (-1,1):
        extrusion([(d,t*sign) for d,t in [(6,11),(16,10),(19,13),(19,19),(16,22),(6,22)]],track[1:-2])
        for y in range(-50,71,12):
            box(railpt(y,96+sign*16,19),(1.2,5,7),rim,0)
    for y,z in [(-92,78),(112,58)]:
        disc(railpt(y,z,10),(s,0,0),16,10,clip,14)
        disc(railpt(y,z,16),(s,0,0),13,6,black,12)
        disc(railpt(y,z,20),(s,0,0),9,4,metal,8)
        box(railpt(y,z,22),(2,13,2.7),dark,0)
    for y in range(-58,83,20):
        box(railpt(y,95,9),(2,4,16),clip,0)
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
band(wrap(1,-103),23,axis=(0,0,1))
band(wrap(1,-62),25,axis=(0,0,1))
for s in (-1,1):
    def strap(points,width=21):
        band([(s*x,y,z) for x,y,z in points],width)
    strap([(184,-79,63),(175,-81,31),(174,-102,-68),(175,-119,-134)])
    strap([(185,99,80),(175,98,-58),(175,96,-104)])
    strap([(175,-119,-128),(175,-87,-128),(175,96,-103)])
    for y,z,angle in [(-89,-8,-.21),(98,-69,0)]:
        box((s*178,y,z),(9,31,29),clip,2,angle)
        box((s*183,y,z),(3,18,19),web,1,angle)
    box((s*177,-117,-124),(11,34,32),clip,3,.32)
    box((s*183,-117,-124),(4,22,17),rail,1,.32)
    box((s*71,177,-83),(22,7,61),web,2)
box((0,179,-82),(123,12,70),clip,5,seg=2)
box((0,185,-82),(105,6,52),web,2)
for z in (-96,-68):box((0,189,z),(77,3,5),clip,1)
def finish(x,y,z,d,idx,pal):
    i=idx.astype(int)
    cloth=(i==loop)|(i==web)
    rng=np.random.default_rng(42)
    grain=rng.normal(size=len(i))
    stitch=(i==loop)&(abs(d-2.6)<1.15)&((x+y+z)%6<4)
    rgb=np.array([list(bytes.fromhex(c)) for c in pal])[i].astype(float)
    rgb+=(grain*np.where(cloth,7,1.8)-stitch*44-11*np.exp(-d/1.3))[:,None]
    # Quantised 3D fields keep the digital print continuous across UV seams.
    grid=np.floor(np.c_[x,y,z]/4).astype(int)
    def field(scale):
        a,b,c=(grid//scale).T
        return rng.uniform(-1,1,(103,103,103))[a%103,b%103,c%103]
    pattern=field(6)+.76*field(3)+.58*field(2)+.55*field(1)
    rgb[i==shell]=np.array([[216,212,204],[176,144,112],[122,90,62]])[
        np.digitize(pattern[i==shell],[.25,1.08])]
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
assert 1.45 <= np.ptp(tris["Head_Shell"][:,:,0])/.28 <= 1.55
assert vertices[:,1].min()>-168 and sum(counts.values())<10000
assert 56<=rise<=70 and brim>brow
shell_width=np.ptp(tris["Head_Shell"][:,:,0])*1000
report=["# Eldmark LB Shell | FBX checks","",
        "Head space at 280 mm per stud. Measurements use the exported mesh in neutral pose.","",
        "| Measurement | mm | studs |","|---|---:|---:|"]
for label,n in [('Overall width',width),('Shell width',shell_width),
                ('Hardware beyond shell per side',(width-shell_width)/2),
                ('Crown above head',rise),('Centre rear rim below head top',drop),
                ('Lowest front brim above centre',brim),('Eyebrow top above centre',brow),
                ('Brim above brows',brim-brow),('Minimum guaranteed head clearance',min(bounds))]:
    report.append(f"| {label} | {n:.3f} | {n/280:.4f} |")
report+=["","The proxy is a 336 mm cube with 72 mm edge radii. Each triangle lies outside a supporting plane of the rounded cube. Zero intersections. The clearance is a conservative lower bound.","",
         "| Head mesh | Triangles |","|---|---:|"]
report+=[f"| {key} | {value} |" for key,value in counts.items()]
report+=[f"| **Total** | **{sum(counts.values())}** |","",
         "Identity transforms and one UV set per mesh. Zero UV overlaps across the shared atlas by triangle separation test. Four 1024 x 1024 maps."]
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
    sc.view_settings.exposure=-1.22
    sc.render.engine='CYCLES'
    sc.cycles.samples=6
    sc.cycles.use_denoising=True
    sc.cycles.max_bounces=3
    sc.render.resolution_x=sc.render.resolution_y=size
    sc.render.resolution_percentage=100
    sc.world=bpy.data.worlds.new('Studio')
    sc.world.color=(.24,.26,.29)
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
    for view,vec in [('closeup',detail[2]),('34',(.67,-1,.133)),('front',(0,-1,0)),('back',(0,1,0)),('left',(1,0,0))]:
        if view=='34':mannequin()
        target,cam.data.ortho_scale=detail[:2] if view=='closeup' else (center,scale)
        if view=='34':target,cam.data.ortho_scale=(0,0,.444),.53
        cam.location=Vector(target)+Vector(vec)*2
        aim(cam,target)
        sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
        bpy.ops.render.render(write_still=True)

previews(root,obs,(0,0,.421),.553,((0,0,.43),.56,(.83,-1,.43)))



