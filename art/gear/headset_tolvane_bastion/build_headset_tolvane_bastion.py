"""Tolvane Bastion. Run with Blender 5.3 -b -P this_file.py. Design units mm."""
import bpy, numpy as np, json, sys
from pathlib import Path
from math import sin,cos,pi
from mathutils import Vector
root=Path(__file__).resolve().parent
key='headset_tolvane_bastion'
bpy.ops.wm.read_factory_settings(use_empty=True)
groups={}
tiles=[]
def rect(w,h,r,n=4):
    return np.array([(i*(w/2-r)+r*cos(a),j*(h/2-r)+r*sin(a))
        for k,(i,j) in enumerate([(1,1),(-1,1),(-1,-1),(1,-1)])
        for a in np.linspace(k*pi/2,(k+1)*pi/2,n+1)])
def circle(r,n=12):
    return np.array([(r*cos(i*2*pi/n),r*sin(i*2*pi/n)) for i in range(n)])
def lengths(a):
    return np.r_[0,np.cumsum(a)]
def tile(w,h,m):
    t=[w,h,m,0,0]
    tiles.append(t)
    return t
def loft(m,rings,ends):
    vs,fs=groups.setdefault(group,([],[]))
    a=np.array(rings)
    l,n=a.shape[:2]
    off=len(vs)
    if group in ('Hardware','Cups','Seals'):a[:,:,2]+=12
    if group=='Microphone':
        a[:,:,2]+=12
        a[:,:,0]+=np.clip((-a[:,:,1]-130)/2,0,28)
    vs.extend(a.reshape(-1,3))
    u=lengths(np.linalg.norm(a-np.roll(a,-1,axis=1),axis=2).mean(0))
    v=lengths(np.linalg.norm(np.diff(a,axis=0),axis=2).mean(1))
    t=tile(u[-1],v[-1],m)
    faces=[]
    for j in range(l-1):
        for i in range(n):
            p=j*n+i
            q=j*n+(i+1)%n
            faces.append(([p,q,q+n,p+n],t,[(u[i],v[j]),(u[i+1],v[j]),(u[i+1],v[j+1]),(u[i],v[j+1])],True))
    for j,c in zip([0,l-1],ends):
        c=c-c.min(0)
        order=list(range(n)) if j else list(reversed(range(n)))
        faces.append(([j*n+i for i in order],tile(*c.max(0),m),c[order],False))
    flip=np.dot(np.cross(a[0,1]-a[0,0],a[0,2]-a[0,0]),a[-1].mean(0)-a[0].mean(0))<0
    for ids,t,uv,smooth in faces:
        if flip: ids,uv=ids[::-1],uv[::-1]
        fs.append(([off+i for i in ids],t,np.array(uv),smooth))
def case(m,profile,y=0,z=-24,n=4):
    cs=[rect(w,h,r,n) for x,w,h,r in profile]
    loft(m,[np.array([(s*x,y+b,z+c) for b,c in section]) for (x,*_),section in zip(profile,cs)],(cs[0],cs[-1]))
def sweep(m,path,cs,axis=(0,1,0)):
    rings=[]
    for p,d,c in zip(path,np.gradient(np.array(path,float),axis=0),cs):
        b=np.cross(d,axis)
        b/=np.linalg.norm(b)
        e=np.cross(b,d)
        e/=np.linalg.norm(e)
        rings.append(p+c[:,0,None]*e+c[:,1,None]*b)
    loft(m,rings,(cs[0],cs[-1]))
def tube(m,path,r,n=10,axis=(0,1,0)):
    sweep(m,path,[circle(v,n) for v in np.broadcast_to(r,len(path))],axis)
def pin(m,y,z,profile,n=16):
    tube(m,[(s*x,y,z) for x,r in profile],[r for x,r in profile],n)
plates=[]
caps=[]
def dial(z):
    # Face the controls towards the front quarter, maintaining the fit envelope.
    def turn(m,profile,n):
        tube(m,[(s*(222.86+.62*d),-43-(1-.62**2)**.5*d,z) for d,r in profile],
             [r for d,r in profile],n,(0,0,1))
    turn(1,[(-10,16),(4,16),(6,15)],16)
    turn(5,[(5,13),(7,14),(15,14),(17,13)],24)
    caps.append(tiles[-1])
for s in [-1,1]:
    group='Seals'
    case(2,[(183,64,94,29),(181,73,102,32),(173,80,113,35),(169.5,91,126,37),(169.5,109,144,36),(171,122,158,42),(177,129,166,43),(185,129,166,43),(190,124,162,41),(192,118,156,40)])
    case(3,[(188,127,164,42),(192,128,165,42),(195,124,161,40)])
    group='Cups'
    case(0,[(192,120,157,38),(195,126,162,39),(206,127,162,39),(218,122,157,36),(226,113,147,32),(230,103,135,28),(231,95,126,26)])
    case(0,[(226,100,92,20),(232,96,88,18),(235,89,82,16),(235.6,84,77,14)],z=-5)
    case(0,[(218,120,21,5),(235,99,24,5),(238,92,22,4)],z=-19,n=2)
    # Give the moulded lettering extra texels without scaling the geometry.
    face=tiles[-1]
    face[0]*=3
    face[1]*=3
    groups[group][1][-1][2][:]*=3
    plates.append((face,s))
    case(1,[(226,75,46,12),(232,70,43,11),(234,64,38,10)],y=3,z=-69,n=3)
    group='Hardware'
    for z in (-36,27):
        pin(1,34,z,[(234,4),(236,4)],10)
        pin(4,34,z,[(236,2.7),(236.6,2.7)],10)
    for k in [-1,1]:
        y=k*65
        sweep(1,[(s*x,y+dy,z) for x,dy,z in [(198,0,44),(199,3,32),(201,6,-5),(202,6,-26),(202,5,-32)]],
              [rect(w,h,2,2) for w,h in [(12,13),(13,14),(15,19),(19,23),(14,17)]],(1,0,0))
        pin(4,k*70,-23,[(203,8),(210,8),(211,7)],12)
        pin(0,k*70,-23,[(211,5),(212,5)],10)
        tube(4,[(s*x,k*y,z) for x,y,z in [(180,24,94),(181,32,84),(193,53,75),(198,62,68),(199,65,59),(199,65,30)]],2.35,8,(1,0,0))
        tube(1,[(s*199,k*65,z) for z in [46,44,28,26]],[4,5,5,4],10)
    for z in (30,-58):
        dial(z)
    for z in (-46,-62,-78):
        case(0,[(232,26,7,3),(236,24,6,2)],24,z,2)
    tube(4,[(s*209,36,z) for z in [-91,-101,-106]],[10,10,8])
    tube(3,[(s*209,36,z) for z in [-105,-115]],[7,5])
    tube(5,[(s*209,y,z) for y,z in [(36,-112),(37,-127),(45,-137),(58,-143),(66,-147)]],3.7,10,(1,0,0))
# Crown and bound edges
group='Band'
path=[(181*sin(a),0,96+110*cos(a)) for a in np.linspace(-pi/2,pi/2,33)]
def ribbon(m,path,w,h,r):
    sweep(m,path,[rect(w,h,r,2)]*len(path))
ribbon(6,path,47,12,4)
ribbon(7,[(x,0,z-4) for x,y,z in path[2:-2]],42,9,3)
for k in [-1,1]:
    tube(1,[(x,k*23,z) for x,y,z in path],2,6)
for s in [-1,1]:
    ribbon(0,[(s*x,0,z) for x,y,z in path[-6:]],51,15,4)
    ribbon(1,[(s*181,0,100),(s*182,0,75),(s*183,0,48)],34,7,2)
    for k in [-1,1]:
        tube(4,[(s*182,k*17,91),(s*185,k*21,70),(s*191,k*31,48)],2,8)
ribbon(0,[(-18,0,206),(18,0,206)],50,14,3)
group='Microphone'
s=1
pin(3,-53,-84,[(211,10),(227,10),(231,8)])
boom=[(226,-53,-84),(226,-71,-95),(216,-100,-111),(194,-131,-119),(160,-158,-122),(120,-177,-120),(79,-185,-115),(52,-187,-112)]
def smooth_curve(points):
    p=np.asarray(points)
    return np.vstack([p[0],np.stack([.75*p[:-1]+.25*p[1:],.25*p[:-1]+.75*p[1:]],1).reshape(-1,3),p[-1]])
tube(5,smooth_curve(boom),4,12,(0,0,1))
tube(3,[(226,-53,-84),(226,-64,-91),(226,-73,-96)],[8,7,5],12,(1,0,0))
tube(8,[(x,-187,-112+(52-x)*.12) for x in [57,55,49,26,12,7,5]],[8,12,15,18,17,13,8],16)
print('triangles',sum(len(f)-2 for vs,fs in groups.values() for f,*_ in fs),flush=True)
# Pack each convex end and unrolled side in a separate padded rectangle.
def pack(d):
    x=y=row=0
    for t in sorted(tiles,key=lambda t:-min(t[:2])):
        w,h=[int(np.ceil(a*d))+6 for a in sorted(t[:2],reverse=True)]
        if x+w>1024: x,y,row=0,y+row,0
        if w>1024 or y+h>1024:return False
        t[3:]=x+3,y+3
        row=max(row,h)
        x+=w
    return True
density=next(i/100 for i in range(200,20,-1) if pack(i/100))
print('density',density)
def coords(t,uv):
    if t[0]<t[1]:uv=np.column_stack((uv[:,1],t[0]-uv[:,0]))
    return (np.array(t[3:])+density*uv)/1024
# Injection moulding, seals, metal, cable, woven wrap, lining and open-cell foam
pal=['a99c84','93866e','433936','393935','716753','2b2b2b','a89b80','6f6655','393438']
rgb=np.array([list(bytes.fromhex(c)) for c in pal])/255
idx=np.zeros((1024,1024),int)
for w,h,i,x,y in tiles:
    idx[y-3:y+3+int(np.ceil(min(w,h)*density)),x-3:x+3+int(np.ceil(max(w,h)*density))]=i
rng=np.random.default_rng(108)
noise=rng.normal(size=idx.shape)
Y,X=np.indices(idx.shape)
grain=np.array([.015,.016,.029,.015,.009,.012,.035,.038,.086])[idx]*noise
grain+=(idx==6)*(.043*np.sin(X*2.35)*np.cos(Y*1.65)+.027*np.sin(Y*2.4))
grain-=(idx==8)*.16*(noise<-1)
rough=np.clip(np.array([.48,.53,.58,.52,.33,.61,.77,.81,.91])[idx]+grain,0,1)
# Embedded antialiased bold sans-serif Tolvane mask, independent of host fonts.
import base64,zlib
mask=np.frombuffer(zlib.decompress(base64.b64decode(
    b'eNrtl2tsVEUUx8/M3N1SoRAKQQFFUBGqKGojgpX6gUoRMWCkURBQ8UO/EB/BFwkPE8QajMpDELoCQY3iCyJgMAYDgkZUUKG4'
    b'VaGgFiVoeC0r3d17547nnHt7927b3RiNCR+c0nLvzJwzv5k5859z06aj4phHwIJ8RUK/lHEd8xUI+K9L+n++f1VSrl98Mu/F'
    b'ds8VPm06LjPPEb7BZVSuKLvqe6NxW2eWXUnvg8tKs2MLqZSS4h/xsW2udZtG0WFte4Ovme/Odk6UaqUKXOXwCS4h96FXqbJz'
    b'Ujk9QjWhFhpO5j5ILkoWfct8k2XEq/GHoP+LyipHjyrvQTZ/e/2k/8caeOMtY6puHFxMWLnzBii+pmr0DT38zv7aAZRcV1U9'
    b'cqAMRuN6iHh8k0C1cTJqVVMLnZvfPpze2feU5VOwON6AP7W+mYCSHfHv4vE9ffBRwIgVPyY5ms8efmMU8GwUvBhv2B9fJ2Hg'
    b'ksMONv325k0BIHYY+eovdCSS3y0cFJpRHj4FQz8i99omTyZ+B69niC8CNTx+g+X5suAuft8iJP48y4Jg2w6Lw+pi6qPgfXr5'
    b'BmpPkI6x36eCeXeuZ3WzCTExKwvYMZ+CCQmjHcdmG/I1n5uzfFJEG9Cb44707CR8oDPa1qMpfBbjvLTNA2r0Yl6XvGlv6XRG'
    b'b5tpXJRerZFfm+m+2+47cTg2sWnQNcHp6ZBPQpVtbIOTd06dJc3WDgLKnPiz4FFssE29P8JAbNBmfxE2jDUZl4wTibS3jmYE'
    b'dlDwNnY3LWhlziQMe9fNJbhSQlpbTIa363SGhDhj6lppOuKTomcz1rgmMW9o936T9hiaqxmPHUJ8EvqcQlfmd9YjBXPRwjGP'
    b'giU67ceBMyY2rGePy+8/gl1sdzbuv8+HnTbdekHP2/aiVxyiGusVzEA81+iF15ReMS+NXh09rMD+KngOPWn3aDm/dt6MHbTb'
    b'1EWI8PlVsIqR7mM9j6KKuuZUb6y++ItjiPGa52si2tpmdZZPm+e4oe+vTP4YTkh0bcal13oqN4xNYb1Zl59PQK8/qL87HqJS'
    b'iAh0/9mlHveClcMnhiORYz7m52p2soadiF5X3zn3IlVkWRaUJmnt12MPj0+bvUoiUhSDlMJjIUQsnoRj3oOIEjIKrxg8Vicv'
    b'zMunYDLXfObXWPA4OnLcjSiZufq8Ex/d9BCqf4MCwq0QKlcML30iRXP4AGPG46NApvVWopb5lgFOYqVLDTXSQp+WrKJ4MpML'
    b'8K1wyXQ2Lp0XjkNxQtr83BmbQnwWTOMNXoBi0+ckVru7PFnAMfDvBZW1a3anvZwozDeF56BQn2iQFehG7ORov84f/7IW8vVC'
    b'Xj4JW+nImppAensdpZOQ6ZfLh5LcTDpxoFjCg0z6gJdaIF1l3a4/WA8z3okI8VWDxzcu4Ot0iM6KORxvjMfx96BDJhsKxN9n'
    b'PJ+qgK/LAQp+dwj6Ct9vCp7hiLodol8S6FEvtZBQ+SkvWypl+znl+wGfNhU+360BX8nvxg1nULZtp+3tBdbvE+arDvi6NhGf'
    b'HtSGT8LlLZgxmjfBOykv+lI4IU13B+dvyYa0txhZvuE+35i8fFyaCsTfBt6tqcLyu/Q9Qft75vzc/SWU9Sh15rg1n9Q8fRW5'
    b'EKLfSU/bf3h91piL+p+g8/teQT5vf9NrlyxdQuWlZS8tXbzkiQJ8C/h8PO8nqkpWkgCavZG2+YuCaj5rNXQ7mY/4MrVgPmN8'
    b'W1lEXQacIb53WIXz8AmxgxTF7tthptgR3zjmOVgk+faOwHJD193yXP3jfC6yD3febUzSJk70lk9sY9W5Fh1ZEatMk9q+VYBP'
    b'WbCM9eUBq9iKRKLR/hV9VCE+Ad2OkD6buWirVATKky7pywi6+nPzPwUPGU5EsLnpPMGHOrKXgjXZ24oq1XpJvxvS53Z8reux'
    b'20KBRjXcZI7GNy8qL3S/zaEI0s4Mfr3+J76jMMbb5acoPccN5wI25kp8d4D4nNXJu8Umn+GTs7FA/Ckhin9wyWRtMZnc4/DJ'
    b'ujo/n5Alcb6wzfYZYyetOmtoiGP9RXs+0nK+9F3z5wAvl7MgRjWu2Thl3MPb6VyhMYpFfj78mUI6qU3jnPE1qx38ikyh6BfM'
    b'r648ZjLa9T/xNIZH4uY2+ZXPJ8o1aQMdAekTD6do9xXDy5rMoeJCfGj5Kg5nWr8oMb/a01UGfHucjJN27g7npwj4NfZzMAPG'
    b'f2h3qKI1P/3TsdPOLsh+MW1DYydjbsl+oyzAJcMcyc6kXbOpTqdtOzOEwmydk8KhbvD5qtEu5SznQyU7rTOcD/vDfXMhZPkO'
    b'MvS0nPxeQpcnDwRaeXxRr9YsuT9XNAZ8ys/r90ey324wJ+kbnqxTg/nhZbAUbObHiuB+o7LWj1qYcSgY7vSirqEPEzUvVh9b'
    b'GRsW+pjy7tBuk17bd8pJNX/45KUQXCWlL8ew82zIfh90WUQ1E8LfYnDtsn1JN/HVs4NQnepi9fWxpym3rcV+9bFLuKeEIfi2'
    b'MjbVs8PJlU5/pzGhW37dOm8QD/8XjlUpdQ=='
)),np.uint8).reshape(30,160)[::-1]/255.
base=rgb[idx]*(1+grain[:,:,None])
relief=np.zeros_like(grain)
for (w,h,_,x,y),side in plates:
    # The opposite cup has reversed local horizontal coordinates.
    u=(X+.5-x-w*density/2)*side/(3*density)
    v=(Y+.5-y-h*density/2)/(3*density)
    mark=(abs(u)<26)&(abs(v)<4.5)
    ink=mask[((v[mark]+4.5)*30/9).astype(int),((u[mark]+26)*160/52).astype(int)]
    relief[mark]=ink*.94
    base[mark]*=1-.075*ink[:,None]
    rough[mark]-=.045*ink
for w,h,_,x,y in caps:
    radius=np.hypot(X+.5-x-w*density/2,Y+.5-y-h*density/2)/density
    rim=np.clip(1.3-abs(radius-11.35),0,1)
    dot=np.clip(1.65-radius,0,1)
    base[radius<13.6]*=.58
    base+=(rim*.31+dot*.65)[:,:,None]
    relief+=rim*.32
    rough-=rim*.22
normal=np.stack([-q*2.4 for q in np.gradient(grain+relief/2.4)[::-1]]+[np.ones_like(grain)],-1)
normal=.5+.5*normal/np.linalg.norm(normal,axis=-1,keepdims=True)
maps=dict(BaseColor=base,Roughness=rough,Metalness=(idx==4)*.84,Normal=normal)
(root/'textures_pbr').mkdir(exist_ok=True)
paths={}
mat=bpy.data.materials.new(key)
mat.use_nodes=True
nodes=mat.node_tree.nodes
link=mat.node_tree.links.new
shader=nodes.get('Principled BSDF')
for name,data in maps.items():
    paths[name]=f'textures_pbr/{key}_{name}.png'
    file=root/paths[name]
    im=bpy.data.images.new(name,1024,1024,alpha=False)
    im.colorspace_settings.name='Non-Color'
    rgba=np.ones((1024,1024,4),np.float32)
    rgba[:,:,:3]=data if data.ndim==3 else data[:,:,None]
    im.pixels.foreach_set(rgba.ravel())
    im.filepath_raw=str(file)
    im.file_format='PNG'
    im.save()
    tex=nodes.new('ShaderNodeTexImage')
    tex.image=bpy.data.images.load(str(file))
    if name!='BaseColor':tex.image.colorspace_settings.name='Non-Color'
    out=tex.outputs[0]
    if name=='Normal':
        bump=nodes.new('ShaderNodeNormalMap')
        link(out,bump.inputs['Color'])
        out=bump.outputs[0]
    link(out,shader.inputs[dict(BaseColor='Base Color',Metalness='Metallic').get(name,name)])
obs=[]
rig=dict(item=key,units='m',studM=.28,axes='roblox: +X character right, +Y up, +Z back (front -Z)',bodyCentres=dict(Head=[0,.392,0]),meshes={})
bounds=[]
gap=999
for label,(vs,fs) in groups.items():
    mesh=bpy.data.meshes.new('Head_'+label)
    mesh.from_pydata(np.array(vs)*.001+[0,0,.392],[],[f[0] for f in fs])
    ob=bpy.data.objects.new(mesh.name,mesh)
    bpy.context.collection.objects.link(ob)
    obs.append(ob)
    ob.data.materials.append(mat)
    layer=mesh.uv_layers.new()
    for poly,(_,t,uv,smooth) in zip(mesh.polygons,fs):
        poly.use_smooth=smooth
        for j,c in zip(poly.loop_indices,coords(t,uv)):layer.data[j].uv=c
    mesh.update()
    mesh.calc_loop_triangles()
    a=np.array(vs)[[list(t.vertices) for t in mesh.loop_triangles]]
    p=a.mean(1)
    d=np.sign(p)*np.maximum(abs(p)-96,0)
    d/=np.linalg.norm(d,axis=1)[:,None]
    g=(a*d[:,None]).sum(2).min(1)-96*abs(d).sum(1)-72
    g=np.maximum(g,np.maximum(a.min(1),-a.max(1)).max(1)-168)
    print(label,'gap',g.min(),a[g.argmin()],flush=True)
    gap=min(gap,g.min())
    b=a.reshape(-1,3)[:,[0,2,1]]*[-.001,.001,.001]
    bounds.extend([b.min(0),b.max(0)])
    rig['meshes'][ob.name]=dict(part='Head',min=b.min(0).tolist(),max=b.max(0).tolist(),tris=len(a))
    ob.select_set(True)
assert gap>0
bpy.context.view_layer.objects.active=obs[0]
for name,data in [('rig',rig),('pbr',{o.name:paths for o in obs})]:
    (root/(name+'.json')).write_text(json.dumps(data,indent=2)+'\n')
bpy.ops.export_scene.fbx(filepath=str(root/(key+'.fbx')),use_selection=True,bake_space_transform=True,apply_unit_scale=False,global_scale=1/28,axis_forward='-Z',axis_up='Y',use_triangles=True,add_leaf_bones=False,bake_anim=False,path_mode='RELATIVE')
print('dimensions',np.ptp(bounds,axis=0),flush=True)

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
    block((0,0,.392),(.336,)*3,.072,(1,.67,.46))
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
    sc.cycles.samples=3 if 'test' in sys.argv else 10
    sc.cycles.use_denoising=True
    sc.cycles.max_bounces=3
    sc.render.resolution_x=sc.render.resolution_y=size
    sc.render.resolution_percentage=100
    sc.world=bpy.data.worlds.new('Studio')
    sc.world.color=(.105,.13,.185)
    def aim(o,target):o.rotation_euler=(Vector(target)-o.location).to_track_quat('-Z','Y').to_euler()
    for pos,power,r in [((-.65,-.85,1.55),39,.95),((1,-.4,.85),17,.72),((.15,1,1.28),44,.65),((0,-.8,.31),11,.55)]:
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
    for view,vec in [('closeup',detail[2]),('34',(.46,-1,.185)),('front',(0,-1,0)),('back',(0,1,0)),('left',(1,0,0))]:
        if 'test' in sys.argv and view!='34':continue
        if view=='34':mannequin()
        target,cam.data.ortho_scale=detail[:2] if view=='closeup' else (center,scale)
        cam.location=Vector(target)+Vector(vec)*2
        aim(cam,target)
        sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
        bpy.ops.render.render(write_still=True)







from io_scene_fbx import parse_fbx
tree,_=parse_fbx.parse(str(root/(key+'.fbx')))
def children(node,tag):
    return [child for child in node.elems if child.id==tag]
def first(node,tag):
    return children(node,tag)[0]
records=first(tree,b'Objects')
uvs=[]
for model in children(records,b'Model'):
    for prop in children(first(model,b'Properties70'),b'P'):
        if prop.props[0] in (b'Lcl Translation',b'Lcl Rotation',b'Lcl Scaling'):
            assert np.allclose(prop.props[4:],int(prop.props[0]==b'Lcl Scaling'),atol=1e-6)
for geo in children(records,b'Geometry'):
    assert len(children(geo,b'LayerElementUV'))==1
    layer=first(geo,b'LayerElementUV')
    uv=np.array(first(layer,b'UV').props[0]).reshape(-1,2)
    uvs.extend(uv[np.array(first(layer,b'UVIndex').props[0]).reshape(-1,3)])
    v=np.array(first(geo,b'Vertices').props[0]).reshape(-1,3)*.28
    assert any(len(v)==len(o.data.vertices) and np.allclose(v,[(x,z,-y) for x,y,z in (p.co for p in o.data.vertices)],atol=1e-6) for o in obs)
# Positive-area triangle overlap test using edge normals of both triangles
uv=np.array(uvs)
assert len(uv)==sum(m['tris'] for m in rig['meshes'].values())<10000
assert uv.min()>0 and uv.max()<1
lo,hi=uv.min(1),uv.max(1)
edges=np.roll(uv,-1,axis=1)-uv
axes=edges[:,:,::-1]*[1,-1]
assert np.all(abs((axes[:,0]*edges[:,1]).sum(1))>1e-12)
pairs=[]
order=lo[:,0].argsort()
for i,k in enumerate(order):
    j=order[i+1:np.searchsorted(lo[order,0],hi[k,0])]
    pairs.extend((k,p) for p in j[(lo[j,1]<hi[k,1])&(hi[j,1]>lo[k,1])])
a,b=np.array(pairs).T
axis=np.concatenate((axes[a],axes[b]),1).transpose(0,2,1)
u,v=uv[a]@axis,uv[b]@axis
assert not np.any((np.minimum(u.max(1),v.max(1))-np.maximum(u.min(1),v.min(1))>1e-13).all(1))
print('Passed FBX and UV checks',len(uv),flush=True)

previews(root,obs,(0,0,.395),.507,((0,-.045,.420),.557,(.83,-1,.53)),480 if 'test' in sys.argv else 800)

