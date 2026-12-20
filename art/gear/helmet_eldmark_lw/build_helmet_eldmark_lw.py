"""Eldmark LW Shell. Millimetres relative to Head."""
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
palette=['7E7058','796B54','63543F','967A55','806849','675239','303238','17191C']
N=72

def profile(i):
    return np.interp(min(i,48-i),[0,3,5,6,6.67,7.33,8,8.67,9.33,10,12,16,19,24],
        [35,34,32,28,21,6,-23,-53,-73,-83,-87,-86,-80,-74])

def ring(c,w,z,peak=0,edge=0,kick=0):
    row=[]
    for j in range(N):
        i=j*48/N
        t=min(i,48-i)
        x,y,_=point(i,c,w-c,0)
        y-=peak*max(0,1-(t/8)**2)**2
        y+=kick*max(0,(t-14)/10)
        row.append((x,y,z+edge*profile(i)))
    return row

part('Shell')
# Rounded interior follows the head, with extra space for strap anchors.
dome=[(68,210,82,2),(66,206,105),(62,199,128),(57,189,150),
      (50,175,171),(42,158,190),(33,137,207),(24,112,220),
      (15,85,229),(8,56,234.5),(3,28,237.2),(1,10,238)]
loft([ring(96,116,181),ring(96,147,166),ring(96,170,141),ring(96,182,105),
      ring(96,183,5,0,1),ring(69,217,2,20,1,16),ring(69,221,13,16,1,14),
      ring(69,215,28,8,.84,9),ring(69,212,48,4,.46,4)]+
      [ring(*r) for r in dome],shell)
h.bm.normal_update()
for f in h.bm.faces:
    if f.normal.z<-.65 and f.calc_center_median().z<.45:f.smooth=False

part('Trim')
loft([ring(69,w,z,p,1,k) for w,z,p,k in [
    (214,1,20,16),(219,0,20,16),(223,2,20,16),(224,5,19,16),
    (223,12,17,14),(221,15,16,14),(217,16,15,13)]],rim,True)

part('Bolts')
for s in (-1,1):
    for y,angle,z in [(-1,.35,90),(1,.87,63)]:
        a=Vector((s*sin(angle),y*cos(angle),.16)).normalized()
        p=Vector((s*(68+142*sin(angle)),y*(68+142*cos(angle)),z))
        disc(p,a,10,5,metal,16)
        disc(p+a*3,a,8,3,metal,12)
        u=Vector((a.y,-a.x,0)).normalized()
        v=a.cross(u)
        loft([[p+u*x+v*b+a*d for x,b in [(-5,-1),(5,-1),(5,1),(-5,1)]]
              for d in (4,5)],dark,smooth=False)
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

# Padded chin saddle with bound upper and lower edges.
def saddle(section,m):
    rows=[]
    for i in np.linspace(-9,9,37):
        f=min(1,abs(i)/7)
        row=[]
        for t,d in section:
            a=-.405+.20*f+t*(.335-.18*f)
            row.append(point(i,96,(81+d)*cos(a),-96+(81+d)*sin(a)))
        rows.append(row)
    loft(rows,m)
saddle([(-1,-4),(-1,1),(-.83,4),(0,6),(.83,4),(1,1),(1,-4),(.5,-4),(0,-4),(-.5,-4)],clip)
for s in (-1,1):
    saddle([(s*t,d) for t,d in [(.79,2),(.84,5),(1,4),(1.04,0)]],web)
    def strap(points,width=26):
        band([(s*x,y,z) for x,y,z in points],width)
    start=len(h.bm.verts)
    strap([(182,-113,61),(178,-113,22),(176,-112,-76),(178,-103,-115)])

    for y,z in [(-113,10)]:
        box((s*179,y,z),(11,36,32),clip,2)
        box((s*185,y,z),(4,26,22),web,1)
    box((s*180,-103,-108),(13,58,43),rail,4,.58)
    box((s*187,-103,-108),(7,39,33),clip,3,.58)
    box((s*192,-103,-108),(5,25,24),web,1,.58)
    # Rotate the cheek hardware forward around the rounded corner.
    for vert in list(h.bm.verts)[start:]:
        x=s*vert.co.x-.090
        y=vert.co.y+.096
        vert.co.x=s*(.096+x*cos(.59)+y*sin(.59))
        vert.co.y=-.096-x*sin(.59)+y*cos(.59)
    strap([(191,113,6),(176,106,-87),(176,85,-106),(176,-95,-116),
           (173,-117,-116),(165,-136,-114),(159,-152,-111)],22)
    box((s*179,68,-106),(11,36,32),clip,2)
    box((s*185,68,-106),(4,26,22),web,1)
band([point(i,96,79,-105) for i in range(15,34)],23,axis=(0,0,1))

def finish(x,y,z,d,idx,pal):
    i=idx.astype(int)
    rng=np.random.default_rng(42)
    grain=rng.normal(size=len(i))
    fabric=(i==web)|(i==clip)
    rib=np.sin(2*pi*(z+.23*y)/3.7)*fabric
    rgb=np.array([list(bytes.fromhex(c)) for c in pal])[i].astype(float)
    rgb+=(.5+grain*np.where(fabric,5,2.1)+rib*4)[:,None]
    n=rng.normal(size=(len(i),2))*np.where(fabric,10,5)[:,None]
    n[:,1]+=rib*11
    rough=np.where(fabric,218,np.where(i==metal,130,191))+grain*4+rib*7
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
    sc.view_settings.exposure=-1.83
    sc.render.engine='CYCLES'
    sc.cycles.samples=10
    sc.cycles.use_denoising=True
    sc.cycles.max_bounces=3
    sc.render.resolution_x=sc.render.resolution_y=size
    sc.render.resolution_percentage=100
    sc.world=bpy.data.worlds.new('Studio')
    sc.world.color=(.13,.16,.21)
    def aim(o,target):o.rotation_euler=(Vector(target)-o.location).to_track_quat('-Z','Y').to_euler()
    for pos,power,r in [((-.65,-.85,1.55),48,.95),((1,-.4,.85),22,.72),((.15,1,1.28),42,.65),((0,-.8,.31),15,.55)]:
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
    for view,vec in [('closeup',detail[2]),('34',(.77,-1,.137)),('front',(0,-1,0)),('back',(0,1,0)),('left',(1,0,0))]:
        if view=='34':mannequin()
        target,cam.data.ortho_scale=detail[:2] if view=='closeup' else (center,scale)
        if view=='34':target,cam.data.ortho_scale=(0,0,.45),.565
        cam.location=Vector(target)+Vector(vec)*2
        aim(cam,target)
        sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
        bpy.ops.render.render(write_still=True)

previews(root,obs,(0,0,.427),.59,((0,0,.438),.57,(.73,-1,.69)))




