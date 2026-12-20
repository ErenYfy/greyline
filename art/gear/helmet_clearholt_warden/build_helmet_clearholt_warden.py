"""Clearholt Warden. Dimensions in mm relative to Head."""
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
shell,rim,pad,hardware,web,clip,metal,dark=range(8)
palette=['B8A682','A99571','536378','C1AA80','A18B70','826D51','343539','202126']

def profile(t):
    return np.interp(t,[0,3,5,6,7,8,9,10,12,13,14,14.67,15.33,16,17,19,21,22,23,24],
                     [35,35,34,29,25,26,34,44,51,50,45,31,-31,-39,-38,-9,59,68,70,70])

def ring(c,w,z,peak=0,edge=False):
    row=[]
    for j in range(72):
        i=j*2/3
        t=min(i,48-i)
        x,y,_=point(i,c,w-c,0)
        # Bow the straight lands slightly at the temples and brow.
        k=1-.033*(sin(i*pi/12)**2)
        row.append((x*k,y*k-peak*max(0,1-(t/8)**2)**2,
                    profile(t)+z if edge else z))
    return row

part('Shell')
dome=[(62,208,91,7),(59,207,105,6),(55,202,128,5),
      (50,193,151,4),(44,179,174,3),(37,160,194,2),
      (29,136,211,1),(21,109,223,0),(13,79,231,0),
      (6,48,235.5,0),(1,17,237.5,0)]
# Sample cubic sections between the crown stations.
stations=np.array(dome,dtype=float)
dome=[]
for j,(a,b) in enumerate(zip(stations,stations[1:])):
    prev=stations[j-1] if j else a-(b-a)
    nxt=stations[j+2] if j+2<len(stations) else b+(b-a)
    dome.extend([a,(9*(a+b)-prev-nxt)/16])
dome.append(stations[-1])
loft([ring(97,116,181),ring(97,153,161),ring(97,176,132),
      ring(97,182,105),ring(97,182,4,0,True),ring(65,201,1,13,True),
      ring(64,204,13,12,True)]+[ring(*r) for r in dome],shell)

part('Trim')
loft([ring(c,w,z,p,True) for c,w,z,p in [(94,181,2,1),(66,202,0,14),
      (65,205,2,14),(65,207,6,14),(64,209,14,12),(64,208,17,12),(64,201,17,11)]],rim,True)

part('Liner')
for s in (-1,1):
    box((s*181,53,51),(19,66,61),pad,8,seg=3)

part('Hardware')
for s in (-1,1):
    for x,y,z,dx,dy,r in [(188,-130,66,.87,-.49,13),(207,22,80,1,.04,8),(196,105,24,.94,.34,8)]:
        a=Vector((s*dx,dy,0))
        p=Vector((s*x,y,z))
        disc(p-a*3,a,r+1,9,dark,8)
        disc(p+a*2,a,r,5,metal,8)
        disc(p+a*4.5,a,r*.45,1,dark,6)

part('Shroud')
def mount(x,z,d):
    x*=1.1
    z=64+(z-58)*1.087
    return (x,-220+.105*(z-46)+.0019*(z-46)**2+.001*x*x-d,z)

def frame(outer,inner,depth):
    rows=[]
    for (x,z),(u,v) in zip(outer,inner):
        rows.append([mount(x,z,-6),mount(x,z,depth-2),
                     mount(.8*x+.2*u,.8*z+.2*v,depth),
                     mount(.2*x+.8*u,.2*z+.8*v,depth),
                     mount(u,v,depth-2),mount(u,v,-6)])
    loft(rows,metal,True,smooth=False)

frame([(-26,58),(26,58),(34,67),(34,134),(27,141),(-27,141),(-34,134),(-34,67)],
      [(-17,68),(17,68),(23,74),(23,126),(19,131),(-19,131),(-23,126),(-23,74)],14)
frame([(-34,135),(34,135),(20,163),(13,173),(-13,173),(-20,163)],
      [(-18,139),(18,139),(12,147),(8,149),(-8,149),(-12,147)],9)
for s in (-1,1):
    frame([(s*x,z) for x,z in [(26,59),(67,87),(69,101),(60,110),(30,135)]],
          [(s*x,z) for x,z in [(33,75),(51,89),(52,95),(48,104),(33,118)]],9)
    box(mount(s*29,100,14),(5,5,73),dark,1,-.31)
for x,z in [(0,160),(-57,97),(57,97)]:
    a=Vector((x*.002,-1,.105+.0038*(z-46))).normalized()
    p=Vector(mount(x,z,10))
    disc(p,a,10,6,dark,16)
    disc(p+a*3,a,7.8,5,hardware,10)
box(mount(0,62,15),(54,7,8),metal,1.5,-.17)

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
    end=9 if width>15 else 6
    for i in range(-end,end+1):
        row=[]
        for t,d in [(-1,-2),(-1,2),(1,2),(1,-2)]:
            a=tilt*(1-.35*abs(i)/end)+t*width/156
            r=(79+d)*cos(a)
            row.append(point(i,96,r,-96+(79+d)*sin(a)))
        rows.append(row)
    loft(rows,web,smooth=False)
chin(21,-.25)
chin(13,-.71)
band(wrap(1,-83),23,axis=(0,0,1))
from mathutils import Matrix

def fitting(i,z,d,dims,mat,angle=0):
    # Orient the keeper to the rounded cheek.
    a=(i-3)*pi/12
    R=Matrix.Rotation(a,3,'Z')@Matrix.Rotation(angle,3,'Y')
    p=Vector(point(i,96,79+d,z))
    for sign in (-1,1):
        rows=[]
        for k in (-1,1):
            row=[]
            for u,v in [(-1,-1),(1,-1),(1,1),(-1,1)]:
                q=p+R@Vector((u*dims[0]/2,v*dims[1]/2,k*dims[2]/2))
                row.append((sign*q.x,q.y,q.z))
            rows.append(row)
        loft(rows,mat,bev=1.5,smooth=False)

for s in (-1,1):
    rows=[]
    for i,z,r in [(7,65,82),(7,32,82),(6.85,-23,80),(6.5,-72,80),(6,-111,79),(5.5,-126,76)]:
        rows.append([(s*x,y,z) for u,d in [(-.59,-2),(.59,-2),(.59,2),(-.59,2)]
                     for x,y,_ in [point(i+u,96,r+d,z)]])
    loft(rows,web,smooth=False)
    band([(s*x,y,z) for x,y,z in [(175,-97,-111),(175,-40,-106),(175,55,-94),(175,98,-82)]],21)
    band([(s*175,96,-84),(s*175,96,-35),(s*181,100,58)],21)
    box((s*179,96,-63),(10,32,27),clip,2)
    box((s*185,96,-63),(4,21,14),web,1)
fitting(6.85,-24,3,(33,10,32),clip,-.095)
fitting(6.85,-24,9,(24,4,17),web,-.095)
fitting(5.65,-123,1,(32,8,24),web,-.6)
fitting(5.65,-123,6,(47,12,27),clip,-.6)
fitting(5.65,-123,13,(22,5,19),hardware,-.6)
for i,z in [(4.85,-135),(6.39,-111)]:
    fitting(i,z,14,(6,6,26),rim,-.6)
box((0,177,-83),(96,9,37),clip,4)
box((0,182,-83),(79,4,22),web,1)

def finish(x,y,z,d,idx,pal):
    i=idx.astype(int)
    rng=np.random.default_rng(42)
    grain=rng.normal(size=len(i))
    fabric=(i==web)|(i==pad)
    rgb=np.array([list(bytes.fromhex(c)) for c in pal])[i].astype(float)
    weave=np.sin(z*2.35+.3*np.sin(x+y))
    rgb+=np.where(fabric,grain*4+weave*6,0)[:,None]
    n=rng.normal(size=(len(i),2))*np.where(fabric,10,2)[:,None]
    n[fabric,1]+=weave[fabric]*13
    rough=np.where(fabric,224,np.where(i==metal,126,180))+grain*3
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
assert sum(counts.values())<10000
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
assert min(bounds)>0

vertices=np.concatenate(list(tris.values())).reshape(-1,3)*1000
edge=tris["Head_Trim"].reshape(-1,3)*1000
brim=edge[(abs(edge[:,0])<97)&(edge[:,2]<-180),1].min()
rear=edge[(abs(edge[:,0])<1)&(edge[:,2]>180),1].min()
width=np.ptp(vertices[:,0])
rise=vertices[:,1].max()-168
drop=168-rear
brow=22+3
print("stud fit",width/280,rise/280,drop/280,brim/280,(brim-brow)/280,min(bounds)/280,flush=True)
shell_width=np.ptp(tris['Head_Shell'][:,:,0])*1000
assert 1.45<=shell_width/280<=1.55 and .20<=rise/280<=.25 and brim>brow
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
    sc.view_settings.exposure=-1.36
    sc.render.engine='CYCLES'
    sc.cycles.samples=10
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
    for view,vec in [('closeup',detail[2]),('34',(.78,-1,.136)),('front',(0,-1,0)),('back',(0,1,0)),('left',(1,0,0))]:
        if view=='34':mannequin()
        target,cam.data.ortho_scale=detail[:2] if view=='closeup' else (center,scale)
        if view=='34':target,cam.data.ortho_scale=(0,0,.444),.535
        cam.location=Vector(target)+Vector(vec)*2
        aim(cam,target)
        sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
        bpy.ops.render.render(write_still=True)

previews(root,obs,(0,0,.428),.558,((0,0,.428),.558,(.57,-1,.46)))

