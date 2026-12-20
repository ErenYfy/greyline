"""Forward six-panel cap. Pattern coordinates in millimetres, relative to Head."""
import bpy, json, sys
import numpy as np
from pathlib import Path
from math import *
from mathutils import Vector
root=Path(__file__).resolve().parent
item='hat_ballcap'
bpy.ops.wm.read_factory_settings(use_empty=True)
groups={}
tiles=[]
def grid(name,box,n,m,point,flip=False,kind='edge'):
    verts,faces,uvs=groups.setdefault('Head_'+name,([],[],[]))
    x,y,w,h=box
    tiles.append((box,kind))

    for j in range(m+1):
        for i in range(n+1):
            a,b,c=point(i/n,j/m)
            verts.append((a*.001,b*.001,.392+c*.001))
            uvs.append(((x+w*i/n)/1024,(y+h*j/m)/1024))
            if i*j:
                d=len(verts)-1
                for f in [(d-n-2,d-n-1,d),(d-n-2,d,d-1)]:
                    if verts[f[0]]!=verts[f[1]] and verts[f[1]]!=verts[f[2]]:
                        faces.append(f[::-1] if flip else f)

# Radius to panel centreline and elevation. Rear panels spread around the arch.
levels=[(178,36),(179,39),(179,51),(179,66),(178,81),(177,94),
        (175,104),(172,115),(166,132),(157,148),(145,161),(130,173),
        (111,184),(88,193),(62,199),(33,203),(0,205)]
arch=[53,53,53,52,48,37,17,0]
def crown(k,u,v,inset=0):
    j=round(v*16)
    r,z=levels[j]
    a=(k+u)*pi/3
    if j<8 and k in (2,3):
        a+=(1 if k==3 else -1)*arch[j]/179*(u if k==2 else 1-u)
    x,y=sin(a),-cos(a)
    p=4.8-2.0*v**3-.95*max(0,1-abs(v-.82)*6)
    scale=(abs(x)**p+abs(y)**p)**(-1/p)
    fold=(sin(17*a+v*5)+.52*cos(29*a-v*8))*1.12*exp(-((v-.24)/.28)**2)
    r+=fold-.85*(u in (0,1))*(1-v)-inset
    z+=27*max(0,-y)**4*(1-v)**1.7+1.15*sin(9*a+v*6)*sin(pi*v)
    if j==16:return (0,0,205)
    if k in (2,3) and j==7:z-=5*(1-abs(3-k-u))**6
    lean=(7*exp(-((v-.59)/.19)**2)+10*exp(-((v-.706)/.14)**2))*max(0,-y)**9
    return (x*r*scale,y*r*scale+lean,z)
for k in range(6):
    grid('Twill',(8+338*(k%3),8+300*(k//3),322,284),18,16,lambda u,v:crown(k,u,v),kind='panel')
    grid('Twill',(6+169*k,992,159,8),18,1,lambda u,v:crown(k,u,0,4*(1-v)))
for k in (2,3):
    grid('Twill',(690,818+18*(k-2),130,8),7,1,lambda u,v:crown(k,3-k,u*7/16,4*v),k==2)

# Wrapped visor with a rolled edge
def bill(u,v,t=0):
    s=2*u-1
    x=s*(166-9*v-16*v**5)
    y=-129-45*(1-s**6)**.6-v*(106-35*s*s-9*s**8)
    z=68-21*s*s-4*v-3*v*v-10*v*s*s-t
    return x,y,z
for i in range(2):
    grid('Visor',(8,608+190*i,660,178),36,8,lambda u,v:bill(u,v,5*i),i==0,'under' if i else 'bill')
def sides(name,fn,n,m,x,y,w,h,depth):
    for i in range(4):
        grid(name,(x,y+i*16,w if i<2 else h,7),n if i<2 else m,1,
             lambda u,v:fn(u,i,v*depth) if i<2 else fn(i-2,u,v*depth),(i in (0,3)) != (name=="Visor"))
sides('Visor',bill,36,8,686,914,326,96,5)

# Loop field follows the changing slope of the two forehead panels
def patch(u,v,t=0):
    x=130*(u-.5)
    z=85+69*v
    r=np.interp(z,[81,94,105,116,125,140,155],[179,178,176,173,169,161,150])
    return x,-r-5.0+1*(x/65)**4+t,z
grid('Loop',(686,608,324,168),16,10,patch,kind='loop')
sides('Loop',patch,16,10,686,850,140,100,8)
def strap(u,v,t=0):
    x=128*(.5-u)
    return x,181-2*(x/64)**4-t,36+24*v
grid('Webbing',(686,786,324,26),16,2,strap,kind='strap')
sides('Webbing',strap,16,2,838,818,172,40,5)


def fabric():
    rng=np.random.default_rng(42)
    noise=rng.normal(size=(1024,1024))
    Y,X=np.indices(noise.shape)
    twill=np.sin(2.45*X+1.79*Y)+.44*np.cos(2.95*X-.72*Y)
    color=np.zeros((1024,1024,3))+[94,102,88]
    relief=.17*twill+.065*noise
    rough=.79+.027*noise
    for (x,y,w,h),kind in tiles:
        sl=np.s_[y-4:y+h+4,x-4:x+w+4]
        a,b=X[sl]-x+.5,Y[sl]-y+.5
        l=np.minimum(a,w-a)
        d=np.minimum(b,h-b)
        def line(t,s=1.5):return np.exp(-(t/s)**2)
        tone=0
        if kind=='panel':
            seam=line(l,3)
            thread=(line(l-7)*(.6+.4*np.sin(b*.87))+line(b-6)*(.6+.4*np.sin(a*.84)))
            eye=np.hypot(a-w/2,(b-195)*1.9)
            tone=-27*seam-14*line(l-7,2)+19*thread-16*line(b-6)-13*line(b,3)
            tone+=-66*line(eye,6)-22*line(eye-10,2)+13*line(eye-8)
            relief[sl]+=-1.24*seam+.72*thread-.8*line(eye,6)+.76*line(eye-8)
        elif kind in ('bill','under','loop','strap'):
            border=np.minimum(l,d) if kind=='loop' else d if kind=='strap' else np.minimum(l*.84,h-b)
            for offset in ([9,18,27,36] if kind in ('bill','under') else [5]):
                stitch=line(border-offset)
                pulse=np.sin((a+b)*.88)
                tone+=stitch*(-7+8*pulse)
                relief[sl]+=stitch*(-.17+.28*pulse)
            if kind=='loop':
                tone+=-14+8*noise[sl]
                relief[sl]=relief[sl]+.23*noise[sl]
                rough[sl]+=.1
            if kind=='strap':tone+=-9+5*np.sin(a*2)
            if kind=='under':tone-=15
        else:tone=-10
        color[sl]+=np.asarray(tone)[...,None]
    color+=(noise*5+twill*6)[...,None]
    dy,dx=np.gradient(relief)
    normal=np.stack([-dx,-dy,np.ones_like(dx)],2)
    normal=.5+.5*normal/np.linalg.norm(normal,axis=2,keepdims=True)
    folder=root/'textures_pbr'
    folder.mkdir(exist_ok=True)
    paths={}
    for key,arr in dict(BaseColor=color/255,Normal=normal,Roughness=rough,Metalness=rough*0).items():
        img=bpy.data.images.new(key,1024,1024,alpha=False)
        img.colorspace_settings.name='Non-Color'
        rgba=np.ones((1024,1024,4),np.float32)
        rgba[:,:,:3]=arr if arr.ndim==3 else arr[...,None]
        img.pixels.foreach_set(rgba.ravel())
        file=folder/f'{item}_{key}.png'
        img.filepath_raw=str(file)
        img.file_format='PNG'
        img.save()
        paths[key]=file.relative_to(root).as_posix()
    return paths
paths=fabric()
def material(name):
    mat=bpy.data.materials.new(name)
    mat.use_nodes=True
    tree=mat.node_tree
    bs=tree.nodes.get('Principled BSDF')
    bs.inputs['Specular IOR Level'].default_value=.21
    for key,socket in zip(paths,['Base Color','Normal','Roughness','Metallic']):
        tex=tree.nodes.new('ShaderNodeTexImage')
        tex.image=bpy.data.images.load(str(root/paths[key]),check_existing=True)
        tex.image.colorspace_settings.name='sRGB' if key=='BaseColor' else 'Non-Color'
        out=tex.outputs[0]
        if key=='Normal':
            node=tree.nodes.new('ShaderNodeNormalMap')
            tree.links.new(out,node.inputs['Color'])
            out=node.outputs[0]
        tree.links.new(out,bs.inputs[socket])
    return mat
obs=[]
for name,(verts,faces,uvs) in groups.items():
    mesh=bpy.data.meshes.new(name)
    mesh.from_pydata(verts,[],faces)
    layer=mesh.uv_layers.new()
    for loop in mesh.loops:layer.data[loop.index].uv=uvs[loop.vertex_index]
    for poly in mesh.polygons:poly.use_smooth=True
    ob=bpy.data.objects.new(name,mesh)
    bpy.context.collection.objects.link(ob)
    ob.data.materials.append(material(name))
    obs.append(ob)
    ob.select_set(True)
fbx=str(root/(item+'.fbx'))
bpy.ops.export_scene.fbx(filepath=fbx,use_selection=True,apply_unit_scale=True,bake_space_transform=True,bake_anim=False,path_mode='RELATIVE')
bpy.ops.object.select_all(action='DESELECT')
bpy.ops.import_scene.fbx(filepath=fbx,bake_space_transform=True)
rig=dict(item=item,units='m',studM=.28,axes='roblox: +X character right, +Y up, +Z back (front -Z)',bodyCentres={'Head':[0,.392,0]},meshes={})
alluv=[]
bounds=[]
clear=[]
for ob in list(bpy.context.selected_objects):
    name=ob.name.split('.')[0]
    mesh=ob.data
    assert np.allclose(ob.matrix_world,np.eye(4),atol=1e-6) and len(mesh.uv_layers)==1
    pts=np.array([v.co[:] for v in mesh.vertices])
    pts[:,2]-=.392
    t=pts[np.array([p.vertices[:] for p in mesh.polygons])]*1000
    alluv.extend([q.uv[:] for q in mesh.uv_layers.active.data])
    bounds.extend(t.reshape(-1,3))
    # Supporting plane at closest point on rounded cube to triangle centre
    c=t.mean(1)
    n=np.sign(c)*np.maximum(abs(c)-96,0)
    n/=np.linalg.norm(n,axis=1)[:,None]
    gap=((t*n[:,None]).sum(2).min(1)-96*abs(n).sum(1)-72)
    print(name,len(t),gap.min(),t[gap.argmin()],flush=True)
    from mathutils.geometry import closest_point_on_tri
    upper=np.linalg.norm(np.maximum(abs(t)-96,0),axis=2).min()-72
    for idx in np.argsort(gap):
        if gap[idx]>=upper:break
        tri=t[idx]
        q=c[idx]
        for step in range(500):
            q=np.array(closest_point_on_tri(Vector(q.clip(-96,96)),*map(Vector,tri)))
            delta=q-q.clip(-96,96)
            dist=np.linalg.norm(delta)
            upper=min(upper,dist-72)
            lower=dist-72+((tri-q)@(delta/dist)).min()
            if upper-lower<.0001:break
        gap[idx]=max(gap[idx],lower)
    print('Minimum',name,gap.min(),upper,flush=True)
    clear.append(gap.min())
    r=pts[:,[0,2,1]]
    rig['meshes'][name]=dict(part='Head',min=r.min(0).tolist(),max=r.max(0).tolist(),tris=len(t))
    bpy.data.objects.remove(ob,do_unlink=True)
for file,data in [('pbr',{k:paths for k in groups}),('rig',rig)]:
    (root/(file+'.json')).write_text(json.dumps(data,indent=2))
uv=np.array(alluv).reshape(-1,3,2)
assert uv.min()>=0 and uv.max()<=1
lo,hi=uv.min(1),uv.max(1)
for i,f in enumerate(uv):
    candidates=np.where(((hi[:i]>lo[i])&(lo[:i]<hi[i])).all(1))[0]
    for j in candidates:
        pair=np.stack([f,uv[j]])
        axes=(pair-np.roll(pair,1,axis=1)).reshape(-1,2)[:,::-1]*[1,-1]
        proj=pair@axes.T
        assert (proj.max(1)[0]<=proj.min(1)[1]+1e-11).any() or (proj.max(1)[1]<=proj.min(1)[0]+1e-11).any(),(i,j)
print('UV OK',len(uv),np.ptp(bounds,0),flush=True)
assert len(uv)<8000 and min(clear)>0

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
    block((0,0,.392),(.336,)*3,.072,(1,.69,.50))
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
        mark(s*.061,-.016,.012,.014)
        block((s*.061,-.1686,.403),(.059,.002,.006),.0009,(.036,.019,.016))
    mark(0,-.085,.037,.0035)
def previews(root,obs,center,scale,detail,size=800):
    sc=bpy.context.scene
    sc.view_settings.exposure=-1.87
    sc.render.engine='CYCLES'
    sc.cycles.samples=16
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
    for view,vec in [('closeup',detail[2]),('34',(.746,-1,.089)),('front',(0,-1,0)),('back',(0,1,0)),('left',(1,0,0))]:
        if view=='34':mannequin()
        if 'test' in sys.argv and view!='34':continue
        target,cam.data.ortho_scale=detail[:2] if view=='closeup' else (center,scale)
        if view=='34':target=(.014,-.051,.376)
        cam.data.type='PERSP' if view=='34' else 'ORTHO'
        cam.data.lens=146
        cam.location=Vector(target)+Vector(vec).normalized()*(1.99 if view=='34' else 2)
        aim(cam,target)
        sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
        bpy.ops.render.render(write_still=True)

previews(root,obs,(0,-.036,.393), .517,((0,-.032,.50),.519,(.65,-1,.64)))










