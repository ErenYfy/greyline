"""Strake LV, authored in studs. Section coordinates are x, forward, drop from shoulder."""
import bpy,bmesh,json,sys
import numpy as np
from pathlib import Path
from mathutils import Vector
from math import sin,cos,pi
from io_scene_fbx import parse_fbx
bpy.ops.wm.read_factory_settings(use_empty=True)
root=Path(__file__).resolve().parent
item=root.name
groups=['Cordura','Webbing','Loop','Acetal','Binding']
C,W,L,A,B=range(5)
parts=[bmesh.new() for _ in groups]
def solid(k,rings,r=.004,n=1):
    b=parts[k]
    rows=[[b.verts.new((x*.28,-y*.28,(.8-z)*.28)) for x,y,z in row] for row in rings]
    faces=[b.faces.new(rows[0]),b.faces.new(rows[-1][::-1])]
    for a,d in zip(rows,rows[1:]):
        for i in range(len(a)):
            faces.append(b.faces.new([a[i-1],d[i-1],d[i],a[i]]))
    bmesh.ops.recalc_face_normals(b,faces=faces)
    if r:
        edges={e for f in faces for e in f.edges}
        b.normal_update()
        bmesh.ops.bevel(b,geom=[e for e in edges if e.calc_face_angle()>.32]+sum(rows,[]),
                        offset=r*.28,segments=n,affect='EDGES',clamp_overlap=True)
def panel(k,outline,y,t,r=.004,n=1):
    solid(k,[[(x,d,z) for x,z in outline] for d in (y-t/2,y+t/2)],r,n)
def pad(k,x,y,z,w,t,h,r=.004,n=1):
    panel(k,[(x+i*w/2,z+j*h/2) for i,j in [(-1,-1),(1,-1),(1,1),(-1,1)]],y,t,r,n)
def tape(k,path,w,t=.02,r=.004):
    solid(k,[[(x+i*w/2,y+j*t/2,z) for i,j in [(-1,-1),(1,-1),(1,1),(-1,1)]] for x,y,z in path],r)
# Padded plate sleeves, top binding, load-bearing rows
for s in [1,-1]:
    def sleeve(inset):
        a=[(0,.248),(.35,.25),(.465,.292),(.513,.36),(.545,.549),(.557,1.8),(.535,1.83),(0,1.83)]
        return [(x*(1-inset),1+(z-1)*(1-inset)) for x,z in a+ [(-x,z) for x,z in a[-2:0:-1]]]
    panel(B,sleeve(.022),s*.524,.038,.015,2)
    panel(C,sleeve(0),s*.614,.166,.037,3)
    panel(W,[(-.527,.444),(-.492,.337),(.492,.337),(.527,.444)],s*.695,.029,.009,2)
    pad(W,0,s*.701,.51,1.06,.029,.135)
    for i in range(3):
        pad(L,0,s*.724,.507+i*.126,.665,.031,.125,.007,2)
    for a in [-1,1]:
        x=a*.446
        tape(W,[(x,s*y,z) for y,z in [(.697,.603),(.721,.623),(.749,.646),(.749,.79),(.72,.813),(.697,.834)]],.086,.024)
        pad(W,a*.344,s*.718,.786,.031,.031,.085)
    pad(L,0,s*.706,1.017,1.088,.032,.13,.008)
    pad(W,0,s*.729,1.037,.108,.021,.103)
    pad(C,0,s*.699,1.452,1.099,.028,.716,.012,2)
    pad(L,0,s*.714,1.456,1.076,.022,.685,.008,2)
# Three-track cummerbund, flat under arms, rolled corners
for a in [-1,1]:
    for layer,z,h in [(0,1.323,.401),(1,1.19,.132),(1,1.456,.132)]:
        track=[(.43,.731),(.55,.731),(.598,.708),(.636,.597),(.682,.545),(.967,.536),(.997,.525),(1.003,.498)]
        track+= [(x,-y) for x,y in track[::-1]]
        def station(x,y):
            p=max(0,min(1,(x-.968)/.035))
            return [(a*(x+p*d*.30),y+np.sign(y)*(1-p)*d,z+j*h/2)
                    for d,j in [(-.006+layer*.011,-1),(.007+layer*.011,-1),(.007+layer*.011,1),(-.006+layer*.011,1)]]
        solid(W if layer else C,[station(*p) for p in track],.003)
# Cross-over with tapered wings
panel(C,[(-.587,1.135),(-.47,1.15),(-.19,1.21),(.13,1.224),(.434,1.145),(.577,1.128),
         (.577,1.51),(.46,1.508),(.06,1.431),(-.36,1.428),(-.587,1.47)],.76,.045,.009,2)
pad(L,-.206,.79,1.323,.49,.022,.176)
pad(L,.394,.791,1.323,.226,.023,.174)
pad(B,-.494,.798,1.313,.121,.026,.233)
pad(W,0,-.753,1.323,1.134,.034,.399,.012)
for z in [1.19,1.323,1.456]:
    pad(W,0,-.777,z,1.09,.023,.113)
# Harness. Fan out around the head, taper down onto sleeve.
for a in [-1,1]:
    path=[(.39,-.601,.314),(.426,-.632,.127),(.46,-.642,.006),(.5,-.634,-.029),
          (.675,-.556,-.036),(.724,-.497,-.036),(.724,.501,-.036),(.675,.56,-.036),(.52,.642,-.033),(.459,.66,-.037)]
    # sweep sections perpendicular to the turn over the shoulder
    rows=[]
    for i,(x,y,z) in enumerate(path):
        c,d=[(1,0),(1,0),(.9,.4),(.45,.9),(0,1),(0,1),(0,1),(0,1),(-.46,.89),(-.9,.45)][i]
        rows.append([(a*x+j*.085,y+t*.015*c,z+t*.015*d) for j,t in [(-1,-1),(1,-1),(1,1),(-1,1)]])
    solid(W,rows,.005)
    pad(C,a*.724,0,-.041,.194,.832,.059,.02,2)
    for y in [-.334,.334]:pad(B,a*.724,y,-.041,.201,.068,.07,.009)
    if a<0:
        tape(B,[(-.46,.66,-.052),(-.441,.666,.045),(-.396,.612,.309)],.158,.032)
        pad(B,-.456,.683,.002,.136,.021,.058)
    else:
        tape(B,[(.46,.667,-.064),(.454,.69,-.011),(.45,.671,.023)],.154,.035)
        tape(B,[(.391,.668,.207),(.388,.665,.265),(.38,.614,.305)],.155,.036)
# Slotted quick release, open fork with separate squeeze tabs
def buckle(poly,depth=.044,y=.676):
    panel(A,[(.46+1.073*x-.266*z,z-.022) for x,z in poly],y,depth,.006,2)
for a in [-1,1]:
    buckle([(a*x,z) for x,z in [(.092,-.014),(.107,-.01),(.117,.012),(.11,.04),(.09,.065),(.08,.121),(.104,.149),(.104,.218),(.09,.244),(.08,.209),(.083,.184),(.045,.151),(.02,.078),(.032,.047),(.089,.035)]])
    buckle([(a*x,z) for x,z in [(.068,.063),(.104,.059),(.101,.122),(.075,.139)]],.034,.671)
buckle([(-.099,-.016),(.099,-.016),(.099,.005),(-.099,.005)],.031,.662)
buckle([(-.101,.031),(.101,.031),(.087,.079),(0,.093),(-.087,.079)],.051,.681)
buckle([(-.099,.185),(0,.166),(.099,.185),(.094,.199),(0,.184),(-.094,.199)],.033)
buckle([(-.095,.226),(.095,.226),(.09,.25),(-.09,.25)],.031,.657)

obs=[]
for name,b in zip(groups,parts):
    m=bpy.data.meshes.new('UpperTorso_'+name)
    bmesh.ops.triangulate(b,faces=list(b.faces))
    b.to_mesh(m)
    b.free()
    o=bpy.data.objects.new(m.name,m)
    bpy.context.collection.objects.link(o)
    o.select_set(True)
    obs.append(o)
    print(name,len(m.polygons),flush=True)
bpy.context.view_layer.objects.active=obs[0]
def atlas():
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=.91,island_margin=.002,margin_method='FRACTION',rotate_method='AXIS_ALIGNED')
    bpy.ops.object.mode_set(mode='OBJECT')
    uv=[];xyz=[];labels=[]
    for i,o in enumerate(obs):
        m=o.data
        uv.extend([q.uv[:] for q in m.uv_layers.active.data])
        xyz.extend([m.vertices[q.vertex_index].co[:] for q in m.loops])
        labels.extend([i]*len(m.polygons))
    return np.array(uv).reshape(-1,3,2)*1024,np.array(xyz).reshape(-1,3,3)/.28,np.array(labels)
uv,xyz,lab=atlas()
def check(u):
    lo=u.min(1);hi=u.max(1)
    pairs=[]
    for i in range(len(u)):
        idx=np.where((lo[:i,0]<hi[i,0])&(hi[:i,0]>lo[i,0])&(lo[:i,1]<hi[i,1])&(hi[:i,1]>lo[i,1]))[0]
        pairs.extend((i,j) for j in idx)
    p=np.array(pairs)
    a,d=u[p.T]
    axes=np.concatenate([a-np.roll(a,1,1),d-np.roll(d,1,1)],1)[:,:,::-1]*[1,-1]
    aa=a@axes.transpose(0,2,1);dd=d@axes.transpose(0,2,1)
    return p[((aa.max(1)>dd.min(1)+1e-9)&(dd.max(1)>aa.min(1)+1e-9)).all(1)]
bad=check(uv)
print('overlap',len(bad),bad[:8],flush=True)
flat=np.where(abs(np.linalg.det(uv[:,1:]-uv[:,:1]))<1e-5)[0]
if len(bad) or len(flat):
    # Reserve a separate strip for folded triangles
    ids=np.unique(np.r_[bad.ravel(),flat])
    rows=int(np.ceil(len(ids)/64))
    uv[:,:,1]*=(1024-rows*16)/1024
    for j,i in enumerate(ids):
        uv[i]=np.array([[2,2],[14,2],[2,14]])+[16*(j%64),1008-16*(j//64)]
    off=0
    for o in obs:
        data=o.data.uv_layers.active.data
        data.foreach_set('uv',(uv.reshape(-1,2)[off:off+len(data)]/1024).astype('f').ravel())
        off+=len(data)
    assert not len(check(uv))
print('UV ready',flush=True)
import OpenImageIO as oi
# Barycentric atlas rasterisation
pos=np.zeros((1024,1024,3))
kind=np.full((1024,1024),-1)
for tri,v,k in zip(uv,xyz,lab):
    x0,y0=np.maximum(0,tri.min(0).astype(int))
    x1,y1=np.minimum(1024,tri.max(0).astype(int)+1)
    y,x=np.mgrid[y0:y1,x0:x1]
    a,b,c=tri
    det=np.linalg.det([b-a,c-a])
    assert abs(det)>1e-10
    u=((x+.5-a[0])*(c[1]-a[1])-(y+.5-a[1])*(c[0]-a[0]))/det
    w=((y+.5-a[1])*(b[0]-a[0])-(x+.5-a[0])*(b[1]-a[1]))/det
    ok=(u>=0)&(w>=0)&(u+w<=1)
    ix=y[ok],x[ok]
    pos[ix]=v[0]+u[ok,None]*(v[1]-v[0])+w[ok,None]*(v[2]-v[0])
    kind[ix]=k
mask=kind>=0
k=kind[mask]
x,y,z=pos[mask].T
z=.8-z
rng=np.random.default_rng(815)
def noise(x,y):
    table=rng.normal(size=(256,256))
    i,j=np.floor(x).astype(int),np.floor(y).astype(int)
    a,b=x-i,y-j
    a=a*a*(3-2*a);b=b*b*(3-2*b)
    return (1-b)*((1-a)*table[i%256,j%256]+a*table[(i+1)%256,j%256])+b*((1-a)*table[i%256,(j+1)%256]+a*table[(i+1)%256,(j+1)%256])
p=.79*x+np.where(x>0,y,-y)*np.clip((abs(x)-.85)*7,0,1)+k*.57
q=.81*z+.25*y+np.where(z<0,y,0)
u=p+.027*noise(p*15,q*18)+.006*noise(p*54,q*68)
v=q+.021*noise(p*11,q*12)+.006*noise(p*49,q*62)
f=noise(u*6,v*10)+.24*noise(u*21,v*34)
g=noise(u*8,v*13)
rgb=np.array([list(bytes.fromhex(c)) for c in ['706c47','565c3e','988d60','786047','61503e','3e3430','cecaab','a49470','887b58','897a55']],float)[
    np.select([k==L,k==A,k==B,noise(u*19,v*38)>1.56,noise(u*15,v*32)>1.33,f<-.79,f<-.28,g>.45,g<-.38],[7,8,9,6,5,4,3,2,1],0)]
grain=rng.normal(size=len(k))
pile=k==L
plastic=k==A
# Bar tacks at MOLLE pitch, perimeter stitching and double needle binding
D=lambda a,b:abs((a+b/2)%b-b/2)
bar=((z<.836)&(abs(x)<.335)&(abs(z-.633)>.064)&(D(x,.166)<.0055))|((abs(z-1.017)<.063)&(D(x+.08,.16)<.004))|((abs(x)>.65)&(D(x+y,.18)<.004)&(abs(z-1.323)>.066))
line=np.minimum.reduce([abs(z-a) for a in [.362,.379,.943,1.112,1.535,1.784]])
border=np.minimum(abs(abs(x)-.517),abs(z-1.781))
for center,w in [(-.206,.49),(.394,.226)]:
    dx=abs(x-center)-w/2+.014
    dz=abs(z-1.323)-.074
    border=np.where((y<-.782)&(dx<.015)&(dz<.015),abs(np.maximum(dx,dz)),border)
seam=((line<.0026)&(D(x+y,.017)<.0057)&~pile)|((border<.003)&(D(z+x,.015)<.005)&pile)| (bar&(D(z,.009)<.0036))
seam&=~plastic
weave=np.sin(2*pi*p*119)*np.cos(2*pi*q*137)
rgb+=((grain*np.select([pile,plastic],[6.8,1.6],5)+weave*np.where(plastic,0,5)+seam*48-9*bar+noise(p*32,q*32)*pile*2-6*pile))[:,None]
n=rng.normal(size=(len(k),2))*np.select([pile,plastic],[17,2],9)[:,None]
n[:,1]+=weave*13*(~plastic)
rough=np.select([pile,plastic],[227,158],202)+grain*5
pix=np.zeros((1024,1024,8),np.uint8)
pix[mask]=np.clip(np.c_[rgb,128+n,128+np.sqrt(np.maximum(0,127**2-(n*n).sum(1))),rough,k*0],0,255)
for _ in range(6):
    old=mask.copy()
    for axis in [0,1]:
        for d in [-1,1]:
            fill=np.roll(old,d,axis)&~mask
            pix[fill]=np.roll(pix,d,axis)[fill]
            mask|=fill
paths={}
(root/'textures_pbr').mkdir(exist_ok=True)
for name,a in zip(['BaseColor','Normal','Roughness','Metalness'],[pix[:,:,:3],pix[:,:,3:6],pix[:,:,6:],pix[:,:,7:]]):
    if name=='Roughness':a=a[:,:,:1]
    paths[name]=f'textures_pbr/{item}_{name}.png'
    out=oi.ImageOutput.create(str(root/paths[name]))
    out.open(str(root/paths[name]),oi.ImageSpec(1024,1024,a.shape[2],oi.UINT8))
    out.write_image(np.ascontiguousarray(a[::-1]))
    out.close()
for o in obs:
    mat=bpy.data.materials.new(o.name)
    mat.use_nodes=True
    o.data.materials.append(mat)
    tree=mat.node_tree
    bs=tree.nodes.get('Principled BSDF'); bs.inputs['Specular IOR Level'].default_value=.19 if o!=obs[A] else .38
    for key,socket in zip(paths,['Base Color','Normal','Roughness','Metallic']):
        tex=tree.nodes.new('ShaderNodeTexImage')
        tex.image=bpy.data.images.load(str(root/paths[key]),check_existing=True)
        if key!='BaseColor':tex.image.colorspace_settings.name='Non-Color'
        src=tex.outputs[0]
        if key=='Normal':
            node=tree.nodes.new('ShaderNodeNormalMap')
            tree.links.new(src,node.inputs['Color'])
            src=node.outputs[0]
        tree.links.new(src,bs.inputs[socket])
file=str(root/(item+'.fbx'))
bpy.ops.export_scene.fbx(filepath=file,global_scale=1/28,apply_unit_scale=False,bake_space_transform=True,
    use_selection=True,bake_anim=False,use_triangles=True,path_mode='RELATIVE')
def children(obj,key):return [n for n in obj.elems if n.id==key.encode()]
records=children(parse_fbx.parse(file)[0],'Objects')[0]
rig=dict(item=item,units='m',studM=.28,axes='roblox: +X character right, +Y up, +Z back (front -Z)',bodyCentres={'UpperTorso':[0,0,0]},meshes={})
alltri=[]
for geo in children(records,'Geometry'):
    name=geo.props[1].split(b'\0')[0].decode().split('.')[0]
    pts=np.array(children(geo,'Vertices')[0].props[0]).reshape(-1,3)
    idx=np.array(children(geo,'PolygonVertexIndex')[0].props[0]).reshape(-1,3)
    idx[:,2]=~idx[:,2]
    assert len(children(geo,'LayerElementUV'))==1
    assert np.allclose(pts*.28,[(v.co.x,v.co.z,-v.co.y) for v in bpy.data.objects[name].data.vertices],atol=1e-6)
    rig['meshes'][name]=dict(part='UpperTorso',min=(pts.min(0)*.28).tolist(),max=(pts.max(0)*.28).tolist(),tris=len(idx))
    alltri.extend(pts[idx])
for f,data in [('pbr',{o.name:paths for o in obs}),('rig',rig)]:
    (root/(f+'.json')).write_text(json.dumps(data,indent=2)+'\n')
t=np.array(alltri)
print('bounds',t.min((0,1)),t.max((0,1)),flush=True)
def gap(center,size,r):
    # Distance lower bound from each triangle's box to rounded block
    lo=t.min(1)-center
    hi=t.max(1)-center
    sep=np.maximum(lo,-hi)-np.array(size)/2+r
    dist=np.linalg.norm(np.maximum(0,sep),axis=1)-r
    j=dist.argmin()
    print('gap',center,dist[j],t[j],flush=True)
    return dist[j]
torso=gap([0,-.2,0],[2,2,1],.055)
head=gap([0,1.4,0],[1.2]*3,.19)
arms=min(gap([s*1.511,-.2,0],[1,2,1],.055) for s in (-1,1))
sc=bpy.context.scene
sc.render.engine='CYCLES'
sc.cycles.samples=14
sc.cycles.use_denoising=True
sc.cycles.max_bounces=3
sc.render.resolution_percentage=100
sc.render.resolution_x=sc.render.resolution_y=800
sc.view_settings.view_transform='Khronos PBR Neutral'
sc.view_settings.exposure=-1.59
sc.world=bpy.data.worlds.new('Studio')
sc.world.color=(.24,.26,.29)
def aim(o,p):o.rotation_euler=(Vector(p)-o.location).to_track_quat('-Z','Y').to_euler()
for pos,power,r in [((-.65,-.95,1.1),50,.95),((1,-.4,.51),22,.72),((.15,1,.76),56,.79),((0,-.9,-.15),11,.55)]:
    bpy.ops.object.light_add(type='AREA',location=pos)
    light=bpy.context.object
    light.data.energy=power; light.data.color=(.89,1,.91)
    light.data.shape='DISK'
    light.data.size=r
    aim(light,(0,0,0))
bpy.ops.object.camera_add()
cam=sc.camera=bpy.context.object
cam.data.type='ORTHO'
def block(p,d,r,color):
    bpy.ops.mesh.primitive_cube_add(size=1,location=Vector(p)*.28)
    o=bpy.context.object
    o.dimensions=Vector(d)*.28
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    m=o.modifiers.new('Round','BEVEL')
    m.width=r*.28
    m.segments=10
    o.modifiers.new('Normals','WEIGHTED_NORMAL')
    mat=bpy.data.materials.new('Proxy')
    mat.use_nodes=True
    mat.node_tree.nodes.get('Principled BSDF').inputs['Base Color'].default_value=(*color,1)
    o.data.materials.append(mat)
    return o
cloth=(.245,.29,.26)
def mannequin():
    block((0,0,-.2),(2,1,2),.055,cloth)
    block((0,0,1.4),(1.2,)*3,.19,(.86,.57,.41))
    for s in [-1,1]:
        block((s*.21,-.6,1.39),(.072,.01,.095),.005,(.04,.023,.02))
    block((0,-.6,1.119),(.225,.01,.021),.005,(.06,.029,.02))
    return [block((s*1.511,0,-.2),(1,1,2),.055,cloth) for s in [-1,1]]
(root/'previews').mkdir(exist_ok=True)
for view,direction,scale in [('34',(.43,-1,.19),2.36),('front',(0,-1,0),2.49),('left',(1,0,0),2.49),('back',(0,1,0),2.49),('closeup',(.53,-1,.41),2.51)]:
    if view=='34':sides=mannequin()
    if view=='closeup':
        for ob in sc.objects:
            if ob.type=='MESH' and ob not in obs:ob.hide_render=True
    sides[1].hide_render=view in ['left','34','closeup']
    target=Vector((0,0,-.14))*.28
    cam.data.ortho_scale=scale*.28
    cam.data.type='PERSP' if view=='34' else 'ORTHO'; cam.data.lens=97; cam.location=target+Vector(direction).normalized()*(scale*.28*97/36)
    aim(cam,target)
    sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
    bpy.ops.render.render(write_still=True)
    if '--draft' in sys.argv:break
