"""Kordava Lynx. Dimensions in mm relative to Head."""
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
shell, rim, hardware, web, clip, metal, dark = range(7)
palette=['26282C','181A20','292C33','17171A','202228','373B42','0E1015']

def edge(i):
    return np.interp(min(i,48-i),[0,3,4,5,6,7,8,9,10,12,14,16,19,24],
                     [34,32,28,17,-17,-61,-86,-97,-102,-104,-99,-87,-78,-76])

def ring(c,w,z,blend=0,ear=0):
    row=[]
    for i in range(48):
        x,y,_=point(i,c,w-c,0)
        # Blend the ear flare into the lower side walls.
        side = max(0, 1 - ((min(i,48-i)-12)/5.5)**2)**2
        row.append((x+np.sign(x)*ear*side,y*1.025,z+blend*edge(i)))
    return row

part('Shell')
dome=[(91,204,82,0,-3),(86,201,105),(80,195,126),(73,186,146),
      (65,174,165),(57,159,182),(48,141,197),(39,120,210),
      (29,96,220),(20,69,227),(11,40,231),(4,15,232.5)]
loft([ring(96,116,181),ring(96,155,160),ring(96,174,120),
      ring(96,176,3,1),ring(96,190,2,1,6),ring(96,199,10,1,3),
      ring(96,203,26,.88,2),ring(95,204,45,.60,0),ring(94,204.5,62,.32,-8)]
      +[ring(*r) for r in dome],shell)
part('Trim')
loft([ring(96,w,z,1,3) for w,z in [(181,4),(184,0),(194,0),(202,4),(202,10),(199,13),(194,12)]],rim,True)
disc((0,0,233),(0,0,1),15,5,rim,16)
disc((0,0,236),(0,0,1),10,4,hardware,16)

# Only the two temple pivots stay with the bare helmet.
part('Rails')
for s in (-1,1):
    for x,r,d,m in [(201,20,18,rim),(213,15,7,hardware),(217,8,4,metal),(219,4,2,dark)]:
        disc((s*x,-45,49),(s,0,0),r,d,m,24)
part('Comms')
box((-211.2,67,-36),(33.6,61.6,50.4),shell,7,seg=3)
box((-222,67,-36),(11,59,48),clip,5,seg=2)
box((-226,67,-36),(4,48,37),hardware,2)
for y in (50,84):
    disc((-227,y,-36),(-1,0,0),4,2,metal)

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
chin(21,-.46)
chin(13,-.88)

for s in (-1,1):
    band([(s*179,-91,-26),(s*176,-97,-94),(s*175,-96,-138)],24)
    band([(s*180,73,-46),(s*175,32,-91),(s*175,-95,-131)],22)
    box((s*177,-98,-124),(12,33,32),clip,3)
    box((s*184,-98,-124),(4,21,18),web,1)
    box((s*174,-68,-120),(10,13,30),rim,1,.29)
loft([[(x,y,z+abs(x)*.1) for y,z in [(-155,-155),(-159,-165),(-177,-141),
      (-180,-115),(-173,-111),(-168,-133)]] for x in (-65,-44,0,44,65)],clip)
for x in (-40,-20,0,20,40):
    disc((x,-179,-124),(0,-1,-.12),4,3,dark,8)

def finish(x,y,z,d,idx,pal):
    i=idx.astype(int)
    cloth=i==web
    rng=np.random.default_rng(42)
    grain=rng.normal(size=len(i))
    rgb=np.array([list(bytes.fromhex(c)) for c in pal])[i].astype(float)
    rgb+=(grain*np.where(cloth,7,1.8))[:,None]
    n=rng.normal(size=(len(i),2))*np.where(cloth,12,2)[:,None]
    rough=np.where(cloth,222,np.where(i==metal,112,178))+grain*3
    nz=np.sqrt(np.maximum(0,127**2-(n*n).sum(1)))
    return np.c_[rgb,128+n,128+nz,rough,(i==metal)*190]

obs=[]
for name,b in h.parts.items():
    m=bpy.data.meshes.new(name)
    bmesh.ops.triangulate(b,faces=list(b.faces))
    bmesh.ops.dissolve_degenerate(b,edges=list(b.edges),dist=1e-7)
    b.to_mesh(m)
    b.free()
    o=bpy.data.objects.new(name,m)
    bpy.context.collection.objects.link(o)
    for c in palette:m.materials.append(bpy.data.materials.new(c))
    obs.append(o)

counts={o.name:len(o.data.polygons) for o in obs}
print(root.name,counts,sum(counts.values()),flush=True)
# Separate any folded projections at triangle boundaries before repacking.
for attempt in range(10):
    try:
        uv=g.unwrap(obs)
        break
    except AssertionError as err:
        frame=err.__traceback__.tb_next.tb_frame.f_locals
        if 'bad' not in frame or attempt==9:raise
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
assert abs(width-448)<.01 and abs(rise-70)<.01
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
    sc.view_settings.exposure=-1.43
    sc.render.engine='CYCLES'
    sc.cycles.samples=10
    sc.cycles.use_denoising=True
    sc.cycles.max_bounces=3
    sc.render.resolution_x=sc.render.resolution_y=size
    sc.render.resolution_percentage=100
    sc.world=bpy.data.worlds.new('Studio')
    sc.world.color=(.13,.16,.22)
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
    for view,vec in [('closeup',detail[2]),('34',(.64,-1,.20)),('front',(0,-1,0)),('back',(0,1,0)),('left',(1,0,0))]:
        if view=='34':mannequin()
        target,cam.data.ortho_scale=detail[:2] if view=='closeup' else (center,scale)
        cam.location=Vector(target)+Vector(vec)*2
        aim(cam,target)
        sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
        bpy.ops.render.render(write_still=True)

previews(root,obs,(0,0,.419),.558,((0,0,.43),.565,(-.73,-1,.69)))
