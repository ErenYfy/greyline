"""Hollowmere Knit Ski Mask | Blender 5.3 -b -t 6 -P build_face_hollowmere_ski.py"""
import bpy, numpy as np, json, math, sys
from pathlib import Path
from math import sin, cos, pi, sqrt
from mathutils import Vector
bpy.ops.wm.read_factory_settings(use_empty=True)
sc=bpy.context.scene
root=Path(__file__).resolve().parent
item='face_hollowmere_ski'
name='Head_Knit'
tex=root/'textures_pbr'
tex.mkdir(exist_ok=True)
(root/'previews').mkdir(exist_ok=True)
# Millimetres, relative to head. Two concentric rounded profiles.
V=[]; F=[]; UV=[]
def vert(p):
    V.append(np.array(p))
    return len(V)-1
def face(ids,uv,rev=False):
    for k in range(1,len(ids)-1):
        order=[0,k,k+1] if not rev else [0,k+1,k]
        F.append(tuple(ids[i] for i in order))
        UV.extend(uv[i] for i in order)
def section(r):
    # Begin on left-front quadrant. Denser courses near aperture ends.
    q=[]
    for s in range(4):
        for x in ([-90,-66,-34,0,34,66] if s==0 else [-90,-45,0,45]):
            q.append(complex(x,-90-r)*1j**s)
        angles=[0,9,14,16,20,32,46,61,76] if s==0 else ([0,14,29,44,58,70,74,76,81] if s==3 else range(0,90,15))
        for a in angles:
            t=math.radians(a)
            q.append(complex(90+r*sin(t),-90-r*cos(t))*1j**s)
    return q
N=len(section(97))
# eye spans columns -2 through 8 (16 degrees into the corners)
L,R=-3,9
B,T=6,12
def capuv(p,l):
    return (.80+p[0]*.00116,.61+p[1]*.00116) if not l else (.146-p[0]*.00071,.795+p[1]*.00071)
H=[]
for layer,r in enumerate([97,86]):
    rows=[]
    for j in range(22):
        if j<5:
            a=math.asin(72/r)*(1-j/4)
            z=-90-r*sin(a); rad=r*cos(a)-(9 if not layer else 2)*(1-j/4)**3
        elif j<=14:
            rad=r; z={5:-68,13:77,14:90}.get(j,0)
        else:
            a=(j-14)*pi/14
            z=90+r*sin(a);rad=r*cos(a)
        row={}
        for i in range(-N//2+3,N//2+3):
            p=section(rad)[i] if j!=21 else section(9)[i]*.92
            h=z
            if B<=j<=T:
                if L<i<R and B<j<T:continue
                d=abs(i-3)
                f=[1,.99,.96,.89,.77,.60,.37][min(d,6)]
                if d>6:f=min(1,f+.19*(d-6))
                t=(j-9)/3
                h=15+51*f*t
                if d==6:
                    p+=math.copysign(3*(1-t*t),i-3)
            row[i%N]=vert((p.real,p.imag,h))
        rows.append(row)
    H.append(rows)
    # Continuous wall chart, planar crown
    for j in range(21):
        for i in range(-N//2+3,N//2+3):
            if L<=i<R and B<=j<T:continue
            ids=[rows[b][a%N] for a,b in [(i,j),(i+1,j),(i+1,j+1),(i,j+1)]]
            if j<18:
                uv=[((.012 if not layer else .602)+(.975 if not layer else -.59)*(a+N//2-3)/N,
                     (.021 if not layer else .435)+(V[v][2]+162)*(.00117 if not layer else .00072))
                    for a,v in zip([i,i+1,i+1,i],ids)]
            else:
                uv=[capuv(V[v],layer) for v in ids]
            face(ids,uv,layer)
    c=vert((0,0,90+r))
    for i in range(N):
        ids=[rows[-1][i],rows[-1][(i+1)%N],c]
        face(ids,[capuv(V[v],layer) for v in ids],layer)
# Rounded knit returns. Boundary order is CCW in the opening chart.
eye=[(i,B) for i in range(L,R)]+[(R,j) for j in range(B,T)]+[(i,T) for i in range(R,L,-1)]+[(L,j) for j in range(T,B,-1)]
for hole,path in enumerate([[(i,0) for i in range(N)],eye]):
    a,b=[[rows[j][i%N] for i,j in path] for rows in H]
    strips=[a]
    for t in (0.25,.5,.75):
        row=[]
        for m,(v,w) in enumerate(zip(a,b)):
            p=V[v]*(1-t)+V[w]*t
            if hole:
                tangent=V[a[(m+1)%len(a)]]-V[a[m-1]]
                direction=np.cross(tangent,V[w]-V[v])
                direction/=np.linalg.norm(direction)
            else:direction=np.array([0,0,-1])
            row.append(3.8*sin(pi*t)*direction+p)
        strips.append([vert(p) for p in row])
    strips.append(b)
    for k in range(4):
        for i in range(len(path)):
            ix=[(i,k),(i+1,k),(i+1,k+1),(i,k+1)]
            face([strips[y][x%len(path)] for x,y in ix],
                 [((.28 if hole else .013)+(.55 if hole else .96)*x/len(path),(.84 if hole else .925)+y*(.006 if hole else -.006)) for x,y in ix],not hole)

V=[p+np.array([0,0,10*max(0,(p[2]-90)/97)**2*max(0,1-(p[0]**2+p[1]**2)/32000)**2]) for p in V]; mesh=bpy.data.meshes.new(name)
mesh.from_pydata([(x/1000,y/1000,z/1000+.392) for x,y,z in V],[],F)
mesh.update()
obj=bpy.data.objects.new(name,mesh)
sc.collection.objects.link(obj)
bpy.context.view_layer.objects.active=obj
obj.select_set(True)
uv=mesh.uv_layers.new()
uv.data.foreach_set("uv",np.array(UV,dtype='f').ravel())
for p in mesh.polygons:p.use_smooth=True
# Triangle to rounded box. Edge/box minima by convex derivative bisection,
# plus projections of core vertices inside triangle faces.
tri=np.array(V)[F]
def clearance(tri,bounds,r):
    a=tri.reshape(-1,3)
    d=np.roll(tri,1,axis=1).reshape(-1,3)-a
    lo,hi=np.zeros((len(a),1)),np.ones((len(a),1))
    for _ in range(36):
        mid=(lo+hi)/2
        p=a+d*mid
        sign=((p-np.clip(p,-bounds,bounds))*d).sum(1,keepdims=True)>0
        lo,hi=np.where(sign,lo,mid),np.where(sign,mid,hi)
    dist=np.linalg.norm(p-np.clip(p,-bounds,bounds),axis=1).min()
    n=np.cross(tri[:,1]-tri[:,0],tri[:,2]-tri[:,0])
    n/=np.linalg.norm(n,axis=1)[:,None]
    for v in np.array(list(np.ndindex(2,2,2)))*2*bounds-bounds:
        inside=(np.cross(np.roll(tri,-1,axis=1)-tri,v-tri)*n[:,None]).sum(2).min(1)>=0
        dist=min(dist,abs(((v-tri[:,0])*n).sum(1))[inside].min(initial=np.inf))
    return dist-r
gap=clearance(tri,np.array([96]*3),72)
body=clearance(tri+[0,0,392],np.array([254,114,198]),26)
# Separating axes on UV triangles, excluding touching boundaries
u=np.array(UV,dtype='f').astype(float).reshape(-1,3,2)
mn,mx=u.min(1),u.max(1)
i,j=np.where(np.triu((mn[:,0,None]<mx[:,0])&(mx[:,0,None]>mn[:,0])&(mn[:,1,None]<mx[:,1])&(mx[:,1,None]>mn[:,1]),1))
def separates(a,b):
    e=np.roll(a,-1,1)-a
    n=e[:,:,::-1]*[-1,1]
    return (((b[:,None]-a[:,:,None])*n[:,:,None]).sum(3).max(2)<=1e-14).any(1)
overlap=sum(~(separates(u[i],u[j])|separates(u[j],u[i])))
dims=np.ptp(tri.reshape(-1,3),axis=0)
print('METRICS',dims,gap,body,len(F),overlap,flush=True)
assert gap>0 and body>0 and len(F)<6000 and overlap==0
mat=bpy.data.materials.new('Hollowmere charcoal knit')
mat.use_nodes=True
mesh.materials.append(mat)
nodes=mat.node_tree.nodes
link=mat.node_tree.links.new
bs=nodes.get('Principled BSDF')
bs.inputs['Specular IOR Level'].default_value=.13
bs.inputs['Sheen Weight'].default_value=.045
# Stockinette: bent alternating yarn legs, recessed channels and fibre noise
y,x=np.mgrid[0:1024,0:1024]
rng=np.random.default_rng(42)
noise=rng.normal(size=x.shape)
def grain(n):
    a=rng.normal(size=(n,n))
    t=x*n/1024;s=y*n/1024
    return sum(a[(s.astype(int)+j)%n,(t.astype(int)+i)%n]*abs(1-i-t%1)*abs(1-j-s%1) for i in range(2) for j in range(2))
cloud=grain(42)+.45*grain(135)
w=x/6+.045*cloud
v=y/5+.05*grain(56)
rib=np.cos(2*pi*w)
loop=np.cos(2*pi*(v+.39*rib))
height=.51*rib+.62*loop+.16*noise
tone=1+.030*height+.037*noise+.027*cloud
dy,dx=np.gradient(height)
norm=np.dstack((-.073*dx,-.073*dy,np.ones_like(x)))
norm/=np.linalg.norm(norm,axis=2,keepdims=True)
paths={}
for key,data in dict(BaseColor=tone[:,:,None]*[38,38,44],Normal=(norm+1)*127.5,
                     Metalness=x*0,Roughness=211+5*noise-6*height).items():
    path=tex/f'{item}_{key}.png'
    paths[key]='textures_pbr/'+path.name
    im=bpy.data.images.new(key,1024,1024,alpha=False)
    im.colorspace_settings.name='Non-Color'
    rgba=np.ones((1024,1024,4),'f')
    rgba[:,:,:3]=(data[:,:,None] if data.ndim==2 else data)/255
    im.pixels.foreach_set(rgba.ravel())
    im.filepath_raw=str(path)
    im.file_format='PNG'
    im.save()
    im=bpy.data.images.load(str(path))
    if key!='BaseColor':im.colorspace_settings.name='Non-Color'
    node=nodes.new('ShaderNodeTexImage');node.image=im
    if key=='Normal':
        normal=nodes.new('ShaderNodeNormalMap')
        link(node.outputs[0],normal.inputs['Color'])
        link(normal.outputs[0],bs.inputs['Normal'])
    else:link(node.outputs[0],bs.inputs[dict(BaseColor='Base Color',Metalness='Metallic').get(key,key)])
bpy.ops.export_scene.fbx(filepath=str(root/(item+'.fbx')),axis_forward='-Z',axis_up='Y',use_space_transform=True,
    bake_space_transform=True,apply_unit_scale=False,global_scale=.0357142857,path_mode='RELATIVE',
    use_triangles=True,bake_anim=False,object_types={'MESH'},use_selection=True)
pts=np.array(V)[:,[0,2,1]]*[.001,.001,-.001]
rig=dict(item=item,units='m',studM=.28,axes='roblox: +X character right, +Y up, +Z back (front -Z)',
         bodyCentres={'Head':[0,.392,0]},meshes={name:dict(part='Head',min=pts.min(0).tolist(),max=pts.max(0).tolist(),tris=len(F))})
for file,data in [('pbr',{name:paths}),('rig',rig)]:
    (root/(file+'.json')).write_text(json.dumps(data,indent=2))

(root/'CHECKS.md').write_text(f"""# Hollowmere fit checks

- Width x height x depth in mm: {dims[0]:.2f} x {dims[2]:.2f} x {dims[1]:.2f}
- In studs: {dims[0]/280:.4f} x {dims[2]/280:.4f} x {dims[1]/280:.4f}
- Minimum triangle clearance to 336 mm head with R72 edges: {gap:.3f} mm
- Minimum clearance to 560 x 448 x 280 mm torso with R26 edges: {body:.3f} mm
- Both proxies clear, zero intersections. Distances use core box feature tests less radius.
- Head_Knit: {len(F)} triangles. Total: {len(F)} triangles.
- One UV set. {overlap} overlapping triangle pairs (separating axis test).
- Identity object transform. Head centre 392 mm above torso centre.
""")
def prop(pos,size,r,col,oval=False,tilt=0):
    if oval:bpy.ops.mesh.primitive_uv_sphere_add(radius=.5,location=pos)
    else:bpy.ops.mesh.primitive_cube_add(size=1,location=pos)
    o=bpy.context.object
    o.scale=size
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    o.rotation_euler.y=tilt
    if r:
        m=o.modifiers.new('Soft edges','BEVEL');m.width=r;m.segments=24
        o.modifiers.new('Normals','WEIGHTED_NORMAL')
    paint=bpy.data.materials.new('Proxy')
    paint.use_nodes=True
    paint.node_tree.nodes.get('Principled BSDF').inputs['Base Color'].default_value=(*col,1)
    o.data.materials.append(paint)
def proxy():
    prop((0,0,.392),(.336,)*3,.072,(.98,.63,.45))
    prop((0,0,0),(.56,.28,.448),.026,(.073,.089,.059))
    ink=(.038,.021,.019)
    for s in (-1,1):
        prop((s*.055,-.1683,.400),(.061,.002,.025),0,(.94,.96,1),True)
        prop((s*.054,-.1693,.400),(.024,.002,.026),0,ink,True)
        prop((s*.055,-.1685,.427),(.066,.003,.006),.0014,ink,False,s*.044)
    prop((0,-.1683,.307),(.065,.002,.006),0,ink,True)
sc.render.engine='CYCLES'
sc.cycles.samples=10
sc.cycles.use_denoising=True
sc.cycles.max_bounces=4
sc.render.resolution_x=sc.render.resolution_y=800
sc.render.resolution_percentage=100
sc.view_settings.exposure=-1.22
sc.world=bpy.data.worlds.new('Studio')
sc.world.color=(.245,.28,.36)
center=Vector((0,0,.392))
def aim(o,target):
    o.rotation_euler=(target-o.location).to_track_quat('-Z','Y').to_euler()
for pos,power,r in [((-.65,-.85,1.55),48,.95),((1,-.4,.85),22,.72),((.15,1,1.28),58,.65),((0,-.8,.31),11,.55)]:
    bpy.ops.object.light_add(type='AREA',location=pos)
    light=bpy.context.object
    light.data.energy=power
    light.data.shape='DISK'
    light.data.size=r
    aim(light,center)
bpy.ops.object.camera_add()
cam=sc.camera=bpy.context.object
cam.data.type='PERSP';cam.data.lens=88
for view,vec in [('34',(.515,-1,.127)),('front',(0,-1,0)),('left',(1,0,0)),('back',(0,1,0)),('closeup',(.45,-1,.38))]:
    if view=='34':proxy()
    if view=='closeup':
        for ob in sc.objects:
            if ob.type=='MESH' and ob!=obj:ob.hide_render=True
    target=center if view!='closeup' else Vector((.035,-.145,.40))
    cam.data.ortho_scale=.476 if view!='closeup' else .301
    cam.location=target+Vector(vec).normalized()*cam.data.ortho_scale*2.75
    aim(cam,target)
    sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
    bpy.ops.render.render(write_still=True)
    if '--test' in sys.argv:break
