from pathlib import Path
import bpy, numpy as np, json, struct, zlib, os
from math import *
from mathutils import Vector
from io_scene_fbx import parse_fbx
root=Path(__file__).parent
id=root.name
for folder in ['textures_pbr','previews']:(root/folder).mkdir(exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
# Coordinates in studs about combined torso centre
palette={'Shell':('3e4444',.82),'Binding':('303635',.75),'Webbing':('4e5a4a',.76),'Loop':('414e40',.94),'Acetal':('394032',.48),'Cord':('222722',.74),'Metal':('292f2c',.43)}
pieces={k:([],[]) for k in palette}
tiles=[]
packpoints=[]
harness=False
def tile(u,v,k,style=''):
    tiles.append((u,v,k,style))
    return len(tiles)-1
def dist(a,axis):return np.linalg.norm(np.diff(a,axis=axis),axis=2).mean(axis=1-axis)
def cum(a):return np.r_[0,np.cumsum(a)]
def loft(k,rings,style='',flat=False,curve=None):
    a=np.array(rings,float)
    n,m,_=a.shape
    if not harness:packpoints.extend(a.reshape(-1,3))
    V,F=pieces[k]
    off=len(V)
    V.extend(a.reshape(-1,3))
    def face(ii,uv,t,smooth=False):
        for j in range(1,len(ii)-1):
            ix=[0,j,j+1]
            F.append(([off+ii[h] for h in ix],np.array(uv)[ix],t,smooth))
    U=cum(dist(a,0))
    W=cum(dist(np.concatenate([a,a[:,:1]],1),1))
    # Split long perimeters to keep charts compact
    parts=max(1,ceil(W[-1]/2.55))
    for js in np.array_split(np.arange(m),parts):
        b=W[js[0]]
        t=tile(U[-1],W[js[-1]+1]-b,k,style)
        for j in js:
            for i in range(n-1):
                q=[(i,j),(i+1,j),(i+1,j+1),(i,j+1)]
                face([h*m+l%m for h,l in q],[(U[h],W[l]-b) for h,l in q],t,not flat)
    for i in [0,n-1]:
        p=a[i]-a[i].mean(0)
        uv=p@np.linalg.svd(p,full_matrices=False)[2][:2].T
        uv-=uv.min(0)
        t=tile(*uv.max(0),k,'cap')
        order=list(range(m))[::1 if i else -1]
        if curve and i:
            uv=a[i][:,[0,2]].copy()
            uv-=uv.min(0)
            tiles[t]=(*uv.max(0),k,'cap')
            mid=uv.mean(0)
            prev=np.arange(m)+off+i*m
            last=uv
            for scale in [.8,.6,.4,.2]:
                inner=mid+(uv-mid)*scale
                curr=np.arange(m)+len(V)
                for x,z in inner+a[i][:,[0,2]].min(0):V.append([x,curve(x,z),z])
                for j in range(m):
                    l=(j+1)%m
                    face([prev[j]-off,prev[l]-off,curr[l]-off,curr[j]-off],[last[j],last[l],inner[l],inner[j]],t)
                prev,last=curr,inner
            face(prev-off,last,t)
        else:face([i*m+j for j in order],uv[order],t)
def rect(w,h,r,N=3,lower=None):
    out=[]
    for i,(sx,sy) in enumerate([(1,1),(-1,1),(-1,-1),(1,-1)]):
        R=lower if sy<0 and lower else r
        for angle in np.linspace(i*pi/2,(i+1)*pi/2,N+1):
            out.append((sx*(w/2-R)+R*cos(angle),sy*(h/2-R)+R*sin(angle)))
    return out
def profile(w,h,r,lower):
    p=rect(w,h,r,6,lower)
    for i,a in enumerate(p):
        yield a
        if i%7==6:
            for t in [.2,.4,.6,.8]:
                x,z=np.array(a)*(1-t)+np.array(p[(i+1)%28])*t
                yield x*(1+.009*t*(1-t)),z*(1+.009*t*(1-t))
def panel(k,w,h,z,r,layers,lower,warp=lambda x,z:0):
    loft(k,[[(x,y+warp(x,z+dz),z+dz) for x,dz in reversed(list(profile(w-2*d,h-2*d,r-d*.68,lower-d*.68)))] for y,d in layers],curve=lambda x,z:layers[-1][0]+warp(x,z))
def sweep(k,path,w,h,axis,r=None,style='',N=1):
    p=np.array(path,float)
    rings=[]
    for i,c in enumerate(p):
        t=p[min(i+1,len(p)-1)]-p[max(i-1,0)]
        v=np.cross(t,axis);v/=np.linalg.norm(v)
        u=np.cross(v,t);u/=np.linalg.norm(u)
        rings.append([c+x*u+y*v for x,y in rect(w,h,r or min(w,h)*.24,N)])
    loft(k,rings,style)
X,Y,Z=(1,0,0),(0,1,0),(0,0,1)
def bar(k,c,size,ax=0):
    w,h,d=np.roll(size,-ax)
    sweep(k,[np.array(c)+np.eye(3)[ax]*i*w/2 for i in [-1,1]],h,d,np.eye(3)[(ax+1)%3])
def cord(path,r,axis=X,k='Cord'):
    loft(k,[list(ring) for ring in tube(path,r,axis)])
def tube(path,r,axis):
    for i,c in enumerate(path):
        t=np.subtract(path[min(i+1,len(path)-1)],path[max(i-1,0)])
        v=np.cross(t,axis);v/=np.linalg.norm(v)
        u=np.cross(v,t);u/=np.linalg.norm(u)
        yield [c+r*(u*cos(a)+v*sin(a)) for a in np.arange(6)*pi/3]
panel('Shell',1.405,1.98,-.005,.415,[(.514,.116),(.537,.055),(.61,.009),(.69,0),(.805,.004),(.912,.014),(1.001,.04),(1.077,.111),(1.095,.185)],.245)
for y,d in [(.773,.003),(.946,.023)]:
    panel('Binding',1.405,1.98,-.005,.415,[(y-.034,d+.008),(y-.018,d-.006),(y+.019,d-.006),(y+.03,d+.007)],.245)
    panel('Cord',1.405,1.98,-.005,.415,[(y-.006,d-.009),(y+.006,d-.009)],.245)
def bulge(x,z):return -.138*x*x-.085*(z+.28)**2
panel('Shell',1.236,1.56,.033,.404,[(.967,.085),(1.043,.014),(1.126,0),(1.222,.009),(1.285,.053),(1.306,.117)],.177,bulge)
def lid(x,z):return -.173*x*x-.32*(z-.356)**2+.075*x*x*(z-.4)
panel('Shell',1.218,.572,.544,.392,[(1.031,.057),(1.115,0),(1.215,.003),(1.297,.03),(1.331,.059)],.078,lid)
# Loop fields with turned borders
for z,w,h in [(.675,.323,.149),(.332,.562,.085)]:
    for k,d,e in [('Binding',0,.006),('Loop',.014,.014)]:
        sweep(k,[(x,1.326+lid(x,z)+e,z) for x in np.linspace(-(w-d)/2,(w-d)/2,9)],h-d,.018,Z,style='edge')
for z in [-.116,-.305,-.494]:
    for j in range(7):
        sweep('Webbing',[(x,1.304+bulge(x,z)-.45*max(0,abs(x)-.505)+.011*sin(pi*t),z) for t in np.linspace(0,1,5) for x in [(.16*(j+t-3.5))]],.113,.023,Z,style='edge')
# Pull loops and ferrules
for s in [-1,1]:
    harness=False
    x=s*.05
    bar('Metal',(x,1.315,.253),(.041,.036,.058),2)
    cord([(x-.013,1.33,.244),(x-.016,1.351,.185),(x*1.23-.008,1.337,.076),(x*1.23+.008,1.337,.076),(x+.016,1.351,.185),(x+.013,1.33,.244)],.009,Y)
    bar('Acetal',(x*1.23,1.338,.079),(.045,.037,.046),2)
    for y,z in [(.773,.991),(1.118,.818)]:
        x=s*.074
        bar('Metal',(x,y,z),(.047,.063,.029),1)
        cord([(x-.014,y,z+.01),(x-.018,y+.078,z+.003),(x-.012,y+.14,z-.031),(x+.012,y+.14,z-.031),(x+.018,y+.078,z+.003),(x+.014,y,z+.01)],.008,X)
        bar('Acetal',(x,y+.14,z-.03),(.05,.035,.025))
    # Side PALS and compression hardware
    for z in [.279,.075,-.13,-.535,-.798]:
        xx=.7-max(0,-z-.693)*.26
        sweep('Webbing',[(s*(xx+d),y,z) for y,d in [(.552,-.115),(.614,.007),(.72,.012),(.824,-.022)]],.108,.021,Z,style='edge')
    for z in [.616,.443,-.339]:
        xx=.702
        sweep('Webbing',[(s*(xx+d),y,z) for y,d in [(.537,-.125),(.601,-.016),(.713,.009),(.924,.005),(1.009,-.025),(1.084,-.091),(1.154,-.125),(1.157,-.187)]],.091,.022,Z,style='edge')
        y=.858 if z!=.606 else .945
        for a,b in [(-.115,.0),(-.072,0),(.074,0),(.115,0)]:
            bar('Acetal',(s*.734,y+a,z+b),(.048,.019,.113),2)
        for t in [-1,1]:
            bar('Acetal',(s*.734,y,z+t*.053),(.03,.24,.017),1)
            bar('Cord',(s*.751,y,z+t*.042),(.009,.058,.021),1)
        bar('Acetal',(s*.737,y,z),(.062,.13,.076),1)
    # Shoulder pads and adjustable returns around lower torso edge
    harness=True
    path=[(.69,.645),(.666,.802),(.606,.908),(.565,.98),(.54,1.04),(.505,1.041),(.45,1.041),(-.45,1.041),(-.517,1.04),(-.54,1.014),(-.542,.941),(-.542,.525),(-.542,.207),(-.542,.015)]
    sweep('Shell',[(s*x,y,z) for (y,z),x in zip(path,[.519,.583,.772,.775]+[.775]*10)],.267,.055,X,.019,N=2)
    sweep('Webbing',[(s*(.775-.18*max(0,(y-.48)/.22) if z<0 else .775-.215*max(0,(y-.622)/.075)),y,z) for y,z in [(.685,.705),(.694,.818),(.64,.925),(.604,.996),(.543,1.058),(.461,1.073),(-.466,1.073),(-.53,1.061),(-.57,1.003),(-.575,.93),(-.575,.043),(-.552,-.1),(-.529,-.33),(-.529,-.955),(-.524,-1.016),(-.492,-1.033),(.483,-1.033),(.511,-1.034),(.552,-1.03),(.608,-.994),(.636,-.945),(.723,-.807)]],.123,.023,X,style='edge')
    for z in [.04,-.048,-.007]:bar('Acetal',(s*.775,-.58,z),(.166,.04,.021))
    for t in [-1,1]:bar('Acetal',(s*.775+t*.078,-.58,0),(.02,.04,.109),2)
# Rectangle atlas with disjoint gutters
def pack(scale):
    dims=[(max(3,ceil(u*scale)),max(3,ceil(v*scale))) for u,v,*_ in tiles]
    pos={}; rows=[]
    for i in sorted(range(len(dims)),key=lambda i:-dims[i][1]):
        w,h=dims[i]
        if w>1016:return
        for row in rows:
            if row[0]+w+8<=1024:break
        else:
            y=sum(r[2] for r in rows)
            if y+h+8>1024:return
            row=[0,y,h+8];rows.append(row)
        pos[i]=(row[0]+4,row[1]+4,w,h)
        row[0]+=w+8
    return pos
for scale in range(208,40,-2):
    atlas=pack(scale)
    if atlas:break
print('tiles',len(atlas),scale,flush=True)
rng=np.random.default_rng(42)
A=np.zeros((1024,1024,3),float)
H=np.zeros_like(A[:,:,0]); R=H.copy(); M=H.copy()
for i,(x,y,w,h) in atlas.items():
    u,v,k,style=tiles[i]
    sl=np.s_[y-4:y+h+4,x-4:x+w+4]
    clr,rough=palette[k]
    Yp,Xp=np.mgrid[-4:h+4,-4:w+4]+.5
    noise=rng.normal(size=Xp.shape)
    twill=np.sin(Xp*2.7+Yp*1.52)*np.cos(Yp*1.6)+.48*np.cos(Xp*3.0)
    grain=.048*noise+.062*twill
    if k=='Webbing':grain+=.064*np.sin(Xp*2.35)
    if k=='Loop':grain=.088*noise
    if k in ['Metal','Acetal']:grain=.014*noise
    if style=='edge':
        edge=np.minimum(abs(Yp-2),abs(Yp-h*.5+2))
        grain+=np.where(edge<.6,np.where(Xp%4<3,.165,-.1),0)
        if k=='Webbing' and .14<u<.19:
            grain+=np.where(abs(Xp-1)<.7,.21,0)
    A[sl]=(1+grain[:,:,None])*np.array(list(bytes.fromhex(clr)))
    H[sl]=grain
    R[sl]=(rough+grain*.29)*255
    M[sl]=255 if k=='Metal' else 0
dy,dx=np.gradient(H)
norm=np.stack([-dx,-dy,np.ones_like(H)],2)
norm/=np.linalg.norm(norm,axis=2,keepdims=True)
def png(path,a):
    def chunk(code,data):
        return struct.pack('>I',len(data))+code+data+struct.pack('>I',zlib.crc32(code+data))
    scan=b''.join(b'\0'+row.tobytes() for row in np.clip(a[::-1],0,255).astype('uint8'))
    path.write_bytes(b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',1024,1024,8,2 if a.ndim==3 else 0,0,0,0))+chunk(b'IDAT',zlib.compress(scan))+chunk(b'IEND',b''))
maps={};images={}
for channel,img in dict(BaseColor=A,Normal=(norm+1)*127.5,Roughness=R,Metalness=M).items():
    maps[channel]=f'textures_pbr/{id}_{channel}.png'
    png(root/maps[channel],img)
    images[channel]=bpy.data.images.load(str(root/maps[channel]))
    if channel!='BaseColor':images[channel].colorspace_settings.name='Non-Color'
obs=[];pbr={}
for k,(V,F) in pieces.items():
    name='UpperTorso_'+k
    mesh=bpy.data.meshes.new(name)
    mesh.from_pydata((np.array(V)+[0,0,-.2])*.28,[],[f[0][::-1] for f in F])
    mesh.update()
    uv=mesh.uv_layers.new()
    for poly,(_,q,i,smooth) in zip(mesh.polygons,F):
        x,y,w,h=atlas[i]
        coords=([x+.5,y+.5]+q[::-1]/tiles[i][:2]*[w-1,h-1])/1024
        for l,c in zip(poly.loop_indices,coords):uv.data[l].uv=c
        poly.use_smooth=smooth
    ob=bpy.data.objects.new(name,mesh)
    bpy.context.collection.objects.link(ob)
    obs.append(ob);ob.select_set(True)
    mat=bpy.data.materials.new(k);mat.use_nodes=True
    nodes=mat.node_tree.nodes; link=mat.node_tree.links.new
    bs=nodes.get('Principled BSDF')
    bs.inputs['Specular IOR Level'].default_value=.21 if k not in ('Metal','Acetal') else .45
    for channel,socket in zip(maps,['Base Color','Normal','Roughness','Metallic']):
        tex=nodes.new('ShaderNodeTexImage');tex.image=images[channel]
        if channel=='Normal':
            nm=nodes.new('ShaderNodeNormalMap')
            link(tex.outputs[0],nm.inputs['Color']);tex=nm
        link(tex.outputs[0],bs.inputs[socket])
    mesh.materials.append(mat);pbr[name]=maps
file=str(root/(id+'.fbx'))
bpy.ops.export_scene.fbx(filepath=file,axis_forward='-Z',axis_up='Y',bake_space_transform=True,apply_unit_scale=False,global_scale=1/28,use_triangles=True,bake_anim=False,object_types={'MESH'},use_selection=True)
def children(o,key):return [e for e in o.elems if e.id==key]
objects=children(parse_fbx.parse(file)[0],b'Objects')[0]
meshes={}; triangles=[]; charts=[]
for model in children(objects,b'Model'):
    props={p.props[0]:p.props[4:] for p in children(children(model,b'Properties70')[0],b'P')}
    for key,value in [(b'Lcl Translation',0),(b'Lcl Scaling',1),(b'Lcl Rotation',0)]:assert np.allclose(props.get(key,[value]*3),value)
for g in children(objects,b'Geometry'):
    name=g.props[1].split(b'\0')[0].decode().split('.')[0]
    pts=np.array(children(g,b'Vertices')[0].props[0]).reshape(-1,3)*[-1,1,-1]
    ix=np.array(children(g,b'PolygonVertexIndex')[0].props[0]).reshape(-1,3)
    ix[:,2]=~ix[:,2]
    assert len(children(g,b'LayerElementUV'))==1
    layer=children(g,b'LayerElementUV')[0]
    uv=np.array(children(layer,b'UV')[0].props[0]).reshape(-1,2)
    charts.extend(uv[np.array(children(layer,b'UVIndex')[0].props[0])].reshape(-1,3,2))
    meshes[name]=dict(part='UpperTorso',min=(pts.min(0)*.28).tolist(),max=(pts.max(0)*.28).tolist(),tris=len(ix))
    triangles.extend(pts[ix][:,:,[0,2,1]]+[0,0,.2])
assert set(meshes)==set(pbr) and len(triangles)<15000
rig=dict(item=id,units='m',studM=.28,axes='roblox: +X character right, +Y up, +Z back (front -Z)',bodyCentres={'UpperTorso':[0,0,0]},meshes=meshes)
for key,val in [('rig',rig),('pbr',pbr)]:(root/(key+'.json')).write_text(json.dumps(val,indent=2)+'\n')
# Sweep UV triangle bounds and test candidate pairs on all six separating axes.
uv=np.array(charts)
assert uv.min()>0 and uv.max()<1
lo,hi=uv.min(1),uv.max(1)
order=lo[:,0].argsort()
pairs=[]
for index,i in enumerate(order):
    j=order[index+1:np.searchsorted(lo[order,0],hi[i,0])]
    j=j[(lo[j,1]<hi[i,1]) & (hi[j,1]>lo[i,1])]
    pairs.extend((i,l) for l in j)
edges=np.roll(uv,1,1)-uv
axes=edges[:,:,::-1]*[1,-1]
axes/=np.linalg.norm(axes,axis=2,keepdims=True)
for chunk in range(0,len(pairs),8000):
    i,j=np.array(pairs[chunk:chunk+8000]).T
    dirs=np.concatenate((axes[i],axes[j]),1).transpose(0,2,1)
    a,b=uv[i]@dirs,uv[j]@dirs
    assert np.all(np.any(np.minimum(a.max(1),b.max(1))-np.maximum(a.min(1),b.min(1))<1e-10,axis=1))
T=np.array(triangles)
def clearance(c,r):
    a=T-c
    return np.linalg.norm(np.maximum(0,np.maximum(a.min(1),-a.max(1))-r),axis=1).min()
gaps=[clearance([0,0,0],[1,.5,1]),clearance([0,0,1.6],[.6]*3),min(clearance([s,0,0],[.5,.5,1]) for s in [-1.5,1.5])]
print('fit',gaps,len(T),np.ptp(T,axis=(0,1)),flush=True)
assert min(gaps)>0
# UV interiors must have consistent winding per tile; caps are convex fans.
for i in range(len(tiles)):
    p=np.array([q for V,F in pieces.values() for _,q,j,_ in F if j==i])
    a,b=(p[:,1:]-p[:,:1]).transpose(1,0,2)
    det=a[:,0]*b[:,1]-a[:,1]*b[:,0]
    assert np.all(det>0) or np.all(det<0),i
def dimensions(t):return ' x '.join(f'{v:.4f}' for v in np.ptp(t,axis=(0,1))[[0,2,1]])
(root/'CHECKS.md').write_text(f"""# Grimwald Patrol-3 fit
Stud dimensions in width x height x depth order

- Overall with harness {dimensions(T)}
- Loaded pack behind torso {dimensions(np.array(packpoints)[None])}
- Minimum conservative clearance to torso {gaps[0]:.5f}, head {gaps[1]:.5f}, hanging arms {gaps[2]:.5f}. Zero intersections. Triangle bounding boxes tested against full sharp-edged blocks.
- Identity FBX transforms. One UV layer per mesh. Zero UV overlaps across the atlas (separating-axis test on exported triangles). Disjoint padded rectangles contain monotone strip grids or consistently wound convex cap fans.
 
Mesh | Triangles
---|---:
"""+''.join(f"{k} | {v['tris']}\n" for k,v in meshes.items())+f"Total | {len(T)}\n")
sc=bpy.context.scene
sc.render.engine='CYCLES';sc.cycles.samples=10;sc.cycles.max_bounces=3;sc.cycles.use_denoising=True
sc.view_settings.exposure=-1.62
sc.world=bpy.data.worlds.new('Studio');sc.world.color=(.24,.26,.29)
def aim(o,c):o.rotation_euler=(Vector(c)-o.location).to_track_quat('-Z','Y').to_euler()
for pos,power,r in [((-.65,.85,1.55),48,.95),((1,.4,.85),22,.72),((.15,-1,1.28),58,.65),((0,.94,.18),11,.55)]:
    bpy.ops.object.light_add(type='AREA',location=pos)
    l=bpy.context.object;l.data.energy=power;l.data.shape='DISK';l.data.size=r
    aim(l,(0,.2,0))
bpy.ops.object.camera_add()
cam=sc.camera=bpy.context.object;cam.data.type='ORTHO'
def block(c,d,r,color):
    bpy.ops.mesh.primitive_cube_add(size=1,location=(np.array(c)-[0,0,.2])*.28)
    o=bpy.context.object;o.dimensions=np.array(d)*.28
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    b=o.modifiers.new('Round','BEVEL');b.width=r*.28;b.segments=8
    o.modifiers.new('Normals','WEIGHTED_NORMAL')
    m=bpy.data.materials.new('Stand');m.use_nodes=True
    m.node_tree.nodes.get('Principled BSDF').inputs[0].default_value=(*color,1)
    o.data.materials.append(m)
quick='--quick' in __import__('sys').argv
sc.render.resolution_x=sc.render.resolution_y=550 if quick else 800
sc.render.resolution_percentage=100
for view,vec,w,y,z in [('closeup',(-.48,1,.28),2.42,.84,.025),('34',(.76,1,.132),2.61,.86,-.009),('front',(0,-1,0),4.21,0,.47),('left',(1,0,0),3.49,.38,.55),('back',(0,1,0),4.21,0,.47)]:
    if view=='34':
        block((0,0,1.6),[1.2]*3,.19,(.86,.57,.41))
        for x in [0,-1.5,1.5]:block((x,0,0),(1 if x else 2,1,2),.075,(.095,.128,.093))
    if quick and view!='34':continue
    center=Vector((.32 if view=='34' else 0,y,z-.2))*.28
    cam.data.ortho_scale=w*.28;cam.location=center+Vector(vec)*2;aim(cam,center)
    sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
    bpy.ops.render.render(write_still=True)

