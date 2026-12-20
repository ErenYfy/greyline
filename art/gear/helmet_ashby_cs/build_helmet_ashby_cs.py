"""Ashby Combat Shell (Tan). Dimensions in mm relative to Head."""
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
shell, rim, buckle, web, clip, metal, dark = range(7)
palette=['A89A7C','94866B','A49373','94836C','75654D','3D3934','211F1D']

def profile(i):
    return np.interp(min(i,48-i),[0,3,5,6,7,8,9,10,11,12,14,16,19,24],
        [34,34,35,34,26,6,-21,-43,-48,-46,-43,-53,-64,-68])

def ring(c,w,z,edge=False,bulge=0):
    row=[]
    for i in range(48):
        x,y,_=point(i,c,w-c,0)
        # Bow the straight lands to round the forehead and temples.
        x*=1-bulge*(y/w)**2
        y*=1-bulge*(x/w)**2
        row.append((x,y,z+(profile(i) if edge else 0)))
    return row

part('Shell')
inner=[(96,114,178),(96,151,157),(96,174,124),(96,177,76)]
dome=[(65,206,77),(64,204,99),(62,199,119),(61,192,138),
      (58,182,156),(54,170,172),(49,156,186),(44,140,198),
      (43,122,208),(34,102,216),(25,80,222),(16,56,226.4),
      (8,31,228.8),(2,9,229.6)]
loft([ring(*r) for r in inner]+[ring(94,179,6,True),ring(83,198,2,True,.06),
      ring(82,201,14,True,.06)]+[ring(*r,bulge=.062) for r in dome],shell)
for f in h.bm.faces:
    if f.calc_center_median().z<.45 and f.normal.z<-.6:f.smooth=False

part('Trim')
loft([ring(82,w,z,True,.06) for w,z in [(194,2),(196,0),(202,0),
    (204,2),(204,16),(202,19),(199,19)]],rim,True)

part('Hardware')
# Low domed washers with socket heads.
for s in (-1,1):
    for x,y,z,angle in [(194,-117,64,-.40),(201,81,-10,0)]:
        axis=Vector((s*cos(angle),sin(angle),0))
        anchor=Vector((s*x,y,z))
        disc(anchor-axis*3,axis,11,12,dark,16)
        disc(anchor+axis*4,axis,9,8,metal,16)
        disc(anchor+axis*8,axis,4,2,dark,6)
# Recessed single-hole NVG attachment with a closed dark bottom.
loft([[(r*cos(a),y,83+r*sin(a)) for a in np.arange(20)*pi/10]
      for r,y in [(9,-204),(9,-206),(8,-207),(5,-207),(4,-205),(4,-204)]],rim,True)
disc((0,-206,83),(0,-1,0),5,.4,dark,20)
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

def wrap(z):
    return [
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
band(wrap(-92),21,axis=(0,0,1))

for s in (-1,1):
    def strap(points,width=21): band([(s*x,y,z) for x,y,z in points],width)
    strap([(174,-115,64),(171,-129,14),(171,-130,-48),(173,-122,-91),(175,-98,-139)])
    strap([(188,88,-2),(175,97,-60),(175,96,-106)])
    strap([(175,-97,-133),(175,-87,-128),(175,96,-92)])
    for y,z,angle in [(-130,-33,0),(98,-68,0)]:
        box((s*178,y,z),(9,31,29),clip,2,angle)
        box((s*183,y,z),(3,19,18),web,1,angle)
        for k in (-5,5):box((s*185,y,z+k),(2,19,2),buckle,.5,angle)
    box((s*177,-104,-127),(11,38,30),clip,3,.43)
    box((s*183,-104,-127),(4,24,17),buckle,1,.43)
    box((s*186,-104,-127),(3,5,19),clip,1,.43)

def finish(x,y,z,d,idx,pal):
    i=idx.astype(int)
    cloth=i==web
    rng=np.random.default_rng(42)
    grain=rng.normal(size=len(i))
    stitch=cloth&(abs(d-3)<.85)&((x+y+z)%6<4)
    rgb=np.array([list(bytes.fromhex(c)) for c in pal])[i].astype(float)
    rgb+=(grain*np.where(cloth,7,1.8)-stitch*29-11*np.exp(-d/1.3))[:,None]
    n=rng.normal(size=(len(i),2))*np.where(cloth,12,2)[:,None]
    # Fine weave along the straps.
    mask=i==web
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
assert np.array_equal(np.round(np.array([width,rise,drop,brim-brow])/280,3),[1.500,.220,.843,.032])
assert sum(counts.values()) < 10000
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
    block((0,0,.392),(.336,)*3,.072,(.99,.64,.45))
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
    for view,vec in [('closeup',detail[2]),('34',(.68,-1,.17)),('front',(0,-1,0)),('back',(0,1,0)),('left',(1,0,0))]:
        if view=='34':mannequin()
        target,cam.data.ortho_scale=detail[:2] if view=='closeup' else (center,scale)
        cam.location=Vector(target)+Vector(vec)*2
        aim(cam,target)
        sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
        bpy.ops.render.render(write_still=True)

previews(root,obs,(0,0,.423),.597,((0,0,.43),.595,(.73,-1,.69)))
