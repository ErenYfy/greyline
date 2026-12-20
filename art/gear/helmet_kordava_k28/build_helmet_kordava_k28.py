"""Kordava K-28. Dimensions in mm relative to Head."""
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
shell,rim,web,clip,metal,dark,pad=range(7)
palette=['5c6a3e','4e5a36','77714d','493e32','475034','21251b','625f40']

# Superelliptic cross sections clear the block corners under a round crown.
N=64
angles=[2*pi*i/N for i in range(N)]
def hem(a):
    return -39+74*((1+cos(a))/2)**1.85+4*sin(2*a)**2*max(0,cos(a))

def surface(a,z,inset=0):
    t=max(0,(z-52)/186)
    p=2.6-.55*t**3
    scale=(1-t**2.29)**(1/2.29) if t else 1-0.032*((52-z)/91)**2
    r=scale/(abs(sin(a))**p+abs(cos(a))**p)**(1/p)
    return Vector(((217*r-inset)*sin(a),-(225*r-inset)*cos(a),z))

def edge(d,h):
    return [surface(a,hem(a)+h,d) for a in angles]
def ring(z,d=0):
    return [surface(a,z,d) for a in angles]

part('Shell')
inner=[ring(z,12) for z in [224,213,198,181,160,132,100,60]]
outer=[ring(z) for z in [52,77,101,123,144,163,180,195,208,218,226,232,236,237.7]]
loft(inner+[edge(12,5),edge(0,5),edge(0,16)]+outer,shell)
# Crown fan avoids long thin diagonals across the top.
b=h.bm
b.verts.ensure_lookup_table()
cap=max(b.faces,key=lambda f:f.calc_center_median().z)
bmesh.ops.poke(b,faces=[cap],offset=.0003)
for face in b.faces:face.smooth=True

part('Trim')
loft([edge(d,z) for d,z in [(13,12),(14,10),(14,3),(12,0),(0,0),(-2,2),(-2,13),(0,15),(3,15),(3,12)]],rim,True)

part('Fasteners')
for index in [0,11,22,32,42,53]:
    a=angles[index]
    z=hem(a)+43
    center=surface(a,z)
    normal=(surface(a+.001,z)-surface(a-.001,z)).cross(surface(a,z+1)-surface(a,z-1)).normalized()
    u=Vector((0,0,1)).cross(normal).normalized()
    u=(u+normal.cross(u)*(.85 if index%20 else -.65)).normalized()
    v=normal.cross(u)
    disc(center,normal,10,4,dark,20)
    # Two half heads flank a recessed slot with a closed dark floor.
    for sign in (-1,1):
        rows=[]
        for r,d in [(9,1.5),(9,3.2),(7.7,4.4)]:
            rows.append([center+normal*d+sign*r*(u*cos(t)+v*sin(t))
                         for t in np.linspace(.15,pi-.15,11)])
        loft(rows,metal,smooth=False)

part('Harness')
def chin(start,end,low,high,r,m):
    rows=[]
    for i in range(start,end+1):
        row=[]
        for angle,d in [(low,-2),(low,2),(high,2),(high,-2)]:
            t=angle*(1-.38*abs(i)/9)
            row.append(point(i,96,(r+d)*cos(t),-96+(r+d)*sin(t)))
        rows.append(row)
    loft(rows,m,smooth=False)

chin(-9,9,-.51,-.20,80,web)
chin(-9,9,-.96,-.77,80,web)
# The cupped centre bridges both runs of webbing.
def cup(width,lo,hi,r,m):
    rows=[]
    for j in range(7):
        x=width*(j-3)/3
        row=[]
        for d in (-2,2):
            for k in (range(6) if d<0 else reversed(range(6))):
                a=(lo+(hi-lo)*k/5)*(1-.05*abs(x)/width)
                row.append((x,-96-(r+d)*cos(a),-96+(r+d)*sin(a)))
        rows.append(row)
    loft(rows,m,smooth=False)
cup(53,-.946,-.175,82,pad)
cup(48,-.87,-.243,85,web)
for s in (-1,1):
    def strap(path,w):
        rows=[]
        for j,(x,y,z) in enumerate(path):
            tang=Vector(path[min(j+1,len(path)-1)])-Vector(path[max(0,j-1)])
            axis=tang.cross(Vector((1,0,0))).normalized()
            rows.append([(s*(x+d),y+axis.y*k*w/2,z+axis.z*k*w/2)
                         for k,d in [(-1,-2),(1,-2),(1,2),(-1,2)]])
        loft(rows,web,smooth=False)
    strap([(185,-122,57),(178,-126,14),(173,-128,-20),(173,-123,-76),(173,-99,-138)],24)
    strap([(189,110,22),(182,101,-46),(176,65,-80),(175,12,-105),(173,-100,-133)],20)
    box((s*176,-125,-60),(8,29,10),clip,1.5)
    box((s*176,-99,-132),(10,32,28),pad,3)
    box((s*181,-99,-132),(4,22,17),web,1)
    box((s*177,7,-106),(10,34,27),clip,2,.29)
    box((s*182,7,-106),(3,25,18),web,1,.29)
    box((s*184,11,-105),(3,5,23),clip,1,.29)

def finish(x,y,z,d,idx,pal):
    i=idx.astype(int)
    rng=np.random.default_rng(28)
    cloth=(i==web)|(i==pad)
    grain=rng.normal(size=len(i))
    weave=np.sin((z+.23*y)*1.25)*np.cos((x+y)*1.5)
    rgb=np.array([list(bytes.fromhex(c)) for c in pal])[i].astype(float)
    rgb+=np.where(cloth,grain*4+weave*6,grain*.8)[:,None]
    n=rng.normal(size=(len(i),2))*np.where(cloth,10,1.7)[:,None]
    n[:,1]+=cloth*weave*12
    rough=np.array([161,188,216,160,125,190,204])[i]+grain*3
    return np.c_[rgb,128+n,128+np.sqrt(127**2-(n*n).sum(1)),rough,(i==metal)*155]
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


vertices=np.concatenate(list(tris.values())).reshape(-1,3)*1000
edge=tris["Head_Trim"].reshape(-1,3)*1000
brim=edge[(abs(edge[:,0])<97)&(edge[:,2]<-180),1].min()
rear=edge[(abs(edge[:,0])<1)&(edge[:,2]>180),1].min()
width=np.ptp(vertices[:,0])
rise=vertices[:,1].max()-168
drop=168-rear
brow=22+3
print("stud fit",width/280,rise/280,drop/280,brim/280,(brim-brow)/280,min(bounds)/280,flush=True)
assert min(bounds)>0
assert sum(counts.values())<10000
assert abs(width-434)<.01 and abs(rise-70)<.01 and brim>brow
# Bound the minimum by a supporting plane below and a vertex sample above.
upper=np.linalg.norm((np.abs(vertices)-96).clip(0),axis=1).min()-72
# Refine only triangles whose tangent bound can improve the closest sample.
t=np.concatenate(list(tris.values()))*1000
for level in range(20):
    p=t.mean(1)
    v=(np.abs(p)-96).clip(0)*np.sign(p)
    norm=np.linalg.norm(v,axis=1)
    lower=norm-72+((t-p[:,None])*(v/norm[:,None])[:,None]).sum(2).min(1)
    upper=min(upper,norm.min()-72)
    t=t[lower<upper-.0001]
    if not len(t):break
    a,b,c=t.transpose(1,0,2)
    d,e,f=(a+b)/2,(b+c)/2,(c+a)/2
    t=np.concatenate([np.stack(row,axis=1) for row in [(a,d,f),(d,b,e),(f,e,c),(d,e,f)]])
assert not len(t)
print('Minimum clearance mm',upper,flush=True)
shell_width=np.ptp(tris['Head_Shell'][:,:,0])*1000
report=['# Kordava K-28 fit checks','',
        'Measurements from the exported FBX relative to Head at 280 mm per stud.',
        'The fit proxy is a 336 mm cube with 72 mm edge radii.','',
        '| Measure | mm | studs |','|---|---:|---:|']
for label,value in [('Overall width',width),('Shell width',shell_width),
                    ('Crown above head',rise),('Rear rim below head top',drop),
                    ('Brim above Head centre across brows',brim),
                    ('Brim above eyebrow line (+25 mm)',brim-brow),
                    ('Minimum head clearance',upper)]:
    report.append(f'| {label} | {value:.2f} | {value/280:.5f} |')
report+=['','Triangle support planes and the closest surface sample agree on minimum clearance within 0.001 mm. No head intersections.',
         '','| Mesh | Triangles |','|---|---:|']
report.extend(f'| {name} | {n} |' for name,n in counts.items())
report+=[f'| Total | {sum(counts.values())} |','',
         'Zero overlapping UV triangle pairs across the shared atlas (six-axis separation test).',
         'All UVs within 0-1. One UV set and identity transforms per mesh verified in FBX.']
(root/'CHECKS.md').write_text('\n'.join(report)+'\n',encoding='utf8')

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
    block((0,0,.392),(.336,)*3,.072,(.99,.66,.48))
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
    sc.view_settings.exposure=-1.50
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
    for view,vec in [('closeup',detail[2]),('34',(.79,-1,.075)),('front',(0,-1,0)),('back',(0,1,0)),('left',(1,0,0))]:
        if view=='34':mannequin()
        target,cam.data.ortho_scale=detail[:2] if view=='closeup' else (center,scale)
        cam.location=Vector(target)+Vector(vec)*2
        aim(cam,target)
        if view=='34':
            cam.data.ortho_scale=.575
            cam.rotation_euler.rotate_axis('Z',.09)
        sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
        bpy.ops.render.render(write_still=True)

previews(root,obs,(0,0,.413),.545,((0,0,.43),.56,(.73,-1,.69)))





