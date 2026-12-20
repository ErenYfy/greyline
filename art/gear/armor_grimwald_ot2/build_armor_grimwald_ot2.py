"""Blender 5.3 -b -P build_armor_grimwald_ot2.py"""
import bpy,bmesh,json,struct,zlib,sys
import numpy as np
from pathlib import Path
from math import *
from mathutils import Vector
from io_scene_fbx import parse_fbx
root=Path(__file__).parent
item=root.name
tex=root/'textures_pbr'
tex.mkdir(exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
groups={}
charts=[]
# Sweep a padded rectangular section. Outer surface, lining and four hems
# have independent rectangular charts with monotonic parameter coordinates.
def panel(group,kind,w,h,d,fn,n=2,m=2,r=.005):
    V,F,U=groups.setdefault(group,([],[],[]))
    r=min(r,d*.37,w*.15,h*.15)
    def steps(size,count):
        return [0,*np.linspace(r,size-r,count+1),size]
    A,B=steps(w,n),steps(h,m)
    if group=='Hardware': A,B=[0,w],[0,h]
    ids={}
    simple=group=='Webbing' and kind=='web'
    for k,(depth,inset) in enumerate([(0,r),(r,0),(d-r,0),(d,r)]):
        if simple and k==1:continue
        for i,a in enumerate(A):
            for j,b in enumerate(B):
                if k in (1,2) and 0<i<len(A)-1 and 0<j<len(B)-1:continue
                x=a+inset*(1-2*a/w)
                y=b+inset*(1-2*b/h)
                ids[i,j,k]=len(V)
                V.append(fn(x,y,depth))
    def grid(X,Y,index,style,res):
        uv={}
        charts.append((X[-1],Y[-1],style,res,uv))
        for i,x in enumerate(X):
            for j,y in enumerate(Y):
                uv[index(i,j)]=(x/X[-1],y/Y[-1])
                if i*j:
                    F.append([index(i-1,j-1),index(i,j-1),index(i,j),index(i-1,j)])
                    U.append(uv)
    D=[0,r,d-r,d]
    if simple:
        D=[0,d-r,d]
        for (i,j,k),v in list(ids.items()):
            if k>1:ids[i,j,k-1]=v
    for k in (0,len(D)-1):
        grid(A,B,lambda i,j:ids[i,j,k],kind if k else 'liner',1 if k else .32)
    for i in (0,len(A)-1):
        grid(B,D,lambda j,k:ids[i,j,k],'rim'+kind,.35)
    for j in (0,len(B)-1):
        grid(A,D,lambda i,k:ids[i,j,k],'rim'+kind,.35)

for s in (-1,1):
    def shell(a,b,t):
        u=a-1
        z=b-1.19
        neck=max(0,1-(abs(u)/.69)**2)**1.65
        z-=max(0,(z-.54)/.515)*neck*(.19 if s<0 else .165)
        width=np.interp(z,[-1.19,-1.15,-.14,-.05,.14,.34,.56,.92,1.055],
                        [.97,1.024,1.024,1.002,.918,.853,.82,.82,.849])
        return (u*width,s*(.511+t*(1-.18*u*u)),z)
    panel('Shell','camo',2,2.245,.114,shell,14,15,.017)
    # Shoulder bridges and reinforced adjustment tabs
    panel('Shell','camo',.24,1.17,.052,lambda a,b,t:(s*(.608+a),b-.585,1.009+t),3,5,.012)
    panel('Webbing','tape',.17,.43,.018,lambda a,b,t:(s*(.64+a),b-.41,1.058+t))
    panel('Shell','camo',1.196,1.12,.02,lambda a,b,t:(s*(1.008+t),a-.598,b-1.187),4,3)
    for z in (-.222,-.926):
        # acetal keepers on the side adjustment bands
        for y in (.11,.23):
            panel('Hardware','plastic',.033,.162,.021,lambda a,b,t:(s*(1.04+t),y+a,z+b-.081),1,1)
        for q in (-.081,.056):
            panel('Hardware','plastic',.14,.025,.021,lambda a,b,t:(s*(1.04+t),.116+a,z+b+q),1,1)
panel('Closure','flap',.908,1.92,.045,lambda a,b,t:(a-.342,-.62-t,b-1.105),5,6,.009)
panel('Webbing','binding',.053,1.91,.013,lambda a,b,t:(.508+a,-.661-t,b-1.10),1,2)
# Raised rear drag loop
panel('Webbing','tape',.78,.108,.023,lambda a,b,t:(a-.39,.62+t+.049*sin(pi*a/.78)**4,b+.52),10,1)
for row in range(6):
    z=.248-.234*row
    for s in (-1,1):
        start=.32 if s<0 else -.066
        end=[.754,.872,1.036,1.036,1.036,1.036][min(row,5)]
        if row==0 and s>0:end=.492
        if row==1 and s>0:end=.725
        def front(a,b,t):
            x=start+a
            y=.623-.020*x*x if s<0 else np.interp(x,[0,.51,.57,.67,1.016],[.664,.672,.662,.616,.602])
            return s*x,-y-t-.004*sin(pi*a/.191)**2,z+b-.061
        panel('Webbing','web',end-start,.122,.022,front,8,1)
        if row>=2:
            def wrap(a,b,t):
                y=a-.613
                x=np.interp(abs(y),[0,.535,.59,.608],[1.026,1.026,1.020,1.012])
                return s*(x+t),y,z+b-.061
            panel('Webbing','web',1.226,.122,.018,wrap,5,1)
    panel('Webbing','web',end*2,.122,.022,lambda a,b,t:(a-end,.623-.020*(a-end)**2+t+.004*sin(pi*a/.191)**2,z+b-.061),8,1)

# Pack in horizontal shelves, keeping two texels of bleed per side
for scale in range(221,80,-2):
    sizes=[(ceil(w*r*scale)+6,ceil(h*r*scale)+6) for w,h,_,r,_ in charts]
    shelves=[]
    places={}
    for i in sorted(range(len(charts)),key=lambda i:-sizes[i][1]):
        w,h=sizes[i]
        shelf=next((p for p in shelves if p[0]+w<=1024),None)
        if shelf is None:
            y=sum(p[2] for p in shelves)
            if y+h>1024:break
            shelf=[0,y,h]
            shelves.append(shelf)
        places[i]=(shelf[0]+3,shelf[1]+3,w-6,h-6)
        shelf[0]+=w
    else:break
print('Atlas',scale,len(places),len(charts))
rng=np.random.default_rng(42)
Y,X=np.mgrid[:1024,:1024]
def field(size):
    x=X/(size*1.44)
    y=Y/size
    a=rng.normal(size=(int(1024/size)+2,)*2)
    i,j=x.astype(int),y.astype(int)
    u,v=x-i,y-j
    u=u*u*(3-2*u)
    v=v*v*(3-2*v)
    return ((1-u)*a[j,i]+u*a[j,i+1])*(1-v)+((1-u)*a[j+1,i]+u*a[j+1,i+1])*v
def mask():
    return field(49)+.57*field(20)+.3*field(9)+.14*field(4)+.065*field(2)
camo=np.where((mask()>.46)[...,None],[56,84,68],[65,53,43])
camo[mask()>.72]=[137,122,91]
camo[field(21)+.46*field(12)+.19*field(6)+.09*field(2)>.986]=[19,21,24]
rgb=np.zeros_like(camo,float)
rough=np.full(X.shape,198.)
height=field(1)*.053
for i,(w,h,style,res,uv) in enumerate(charts):
    x,y,W,H=places[i]
    for key,(u,v) in uv.items():uv[key]=((x+W*u)/1024,(y+H*v)/1024)
    sl=np.s_[y-3:y+H+3,x-3:x+W+3]
    a,b=X[sl]-x+.5,Y[sl]-y+.5
    p,q=np.minimum(a,W-a),np.minimum(b,H-b)
    edge=np.minimum(p,q)
    base=rgb[sl]
    lift=height[sl]
    if style in ('camo','flap'):
        base[:]=camo[sl]
        seam=((abs(p-3)<.66)&(b%3<2))|((abs(q-3)<.66)&(a%3<2))
        if style=='flap':
            for line in (.27,.755):
                gap=abs(b-H+line*scale)
                base[gap<1.6]*=.67
                seam|=(gap<.69)&(a%3<2)&(a>W*.2)
        base[seam]=base[seam]*.62+np.array([49,46,34])
        lift[seam]+=.22
        weave=np.sin(a*2.85)*np.sin(b*2.85)
    elif style in ('web','binding','tape'):
        base[:]=[84,98,68]
        weave=np.sin(a*2.65)*.85+np.sin(b*2.9)*.3
        bar=abs((a+W/round(w/.19)/2)%(W/round(w/.19))-W/round(w/.19)/2) if style=='web' else abs(p-3)
        base[bar<2]*=.84
        line=(bar<.96)&(b%3<2.1)
        base[line]+=[46,47,38]
        lift[bar<2]-=.18
        lift[line]+=.28
        base[q<1.4]*=.75
        rough[sl]=182
    else:
        weave=0
        base[:]=[48,54,39]
        if 'plastic' in style:
            base[:]=[31,34,36]
            rough[sl]=125
    base+=((weave*7+lift*65)-np.maximum(0,2-edge)*4)[...,None]
    lift+=weave*.105
dy,dx=np.gradient(height)
normal=np.stack((-dx,-dy,np.ones_like(dx)),axis=-1)
normal/=np.linalg.norm(normal,axis=-1,keepdims=True)
def png(path,arr):
    def chunk(tag,data):
        return struct.pack('>I',len(data))+tag+data+struct.pack('>I',zlib.crc32(tag+data))
    h,w=arr.shape[:2]
    data=b''.join(b'\0'+row.tobytes() for row in np.clip(arr,0,255).astype('uint8')[::-1])
    path.write_bytes(b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',w,h,8,2,0,0,0))+chunk(b'IDAT',zlib.compress(data))+chunk(b'IEND',b''))
paths={}
for key,arr in dict(BaseColor=rgb,Normal=127.5*(1+normal),Roughness=rough+height*57,Metalness=np.zeros_like(X)).items():
    paths[key]=f'textures_pbr/{item}_{key}.png'
    png(root/paths[key],arr if arr.ndim==3 else np.repeat(arr[:,:,None],3,2))

sc=bpy.context.scene
rig=dict(item=item,units='m',studM=.28,axes='roblox: +X character right, +Y up, +Z back (front -Z)',bodyCentres={'UpperTorso':[0,0,0]},meshes={})
allpts=[]
for group,(V,F,U) in groups.items():
    name='UpperTorso_'+group
    me=bpy.data.meshes.new(name)
    pts=np.array(V)
    allpts.extend(pts)
    me.from_pydata((pts-[0,0,.2])*.28,[],F)
    layer=me.uv_layers.new()
    for f,uv in zip(me.polygons,U):
        for l in f.loop_indices:layer.data[l].uv=uv[me.loops[l].vertex_index]
    bm=bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    for f in bm.faces:f.smooth=True
    for e in bm.edges:
        if e.calc_face_angle(0)>1.12:e.smooth=False
    bmesh.ops.triangulate(bm,faces=list(bm.faces))
    bm.to_mesh(me)
    bm.free()
    me.update()
    obj=bpy.data.objects.new(name,me)
    sc.collection.objects.link(obj)
    obj.select_set(True)
    mat=bpy.data.materials.new(group)
    mat.use_nodes=True
    nt=mat.node_tree
    bs=nt.nodes.get('Principled BSDF')
    for key,path in paths.items():
        node=nt.nodes.new('ShaderNodeTexImage')
        node.image=bpy.data.images.load(str(root/path),check_existing=True)
        if key!='BaseColor':node.image.colorspace_settings.name='Non-Color'
        out=node.outputs[0]
        if key=='Normal':
            norm=nt.nodes.new('ShaderNodeNormalMap')
            nt.links.new(out,norm.inputs['Color'])
            out=norm.outputs[0]
        nt.links.new(out,bs.inputs[dict(BaseColor='Base Color',Metalness='Metallic').get(key,key)])
    me.materials.append(mat)
    xyz=(pts[:,[0,2,1]]-[0,.2,0])*[.28,.28,-.28]
    rig['meshes'][name]=dict(part='UpperTorso',min=xyz.min(0).tolist(),max=xyz.max(0).tolist(),tris=len(me.polygons))
    print(name,len(me.polygons),flush=True)
for path,data in [('rig',rig),('pbr',dict.fromkeys(rig['meshes'],paths))]:
    (root/(path+'.json')).write_text(json.dumps(data,indent=2))
file=str(root/(item+'.fbx'))
bpy.ops.export_scene.fbx(filepath=file,axis_forward='-Z',axis_up='Y',use_space_transform=True,bake_space_transform=True,apply_unit_scale=False,global_scale=.0357142857,use_triangles=True,bake_anim=False,object_types={'MESH'},use_selection=True)
print('Total',sum(x['tris'] for x in rig['meshes'].values()),np.ptp(allpts,axis=0),flush=True)

# Inspect exported triangles in combined torso coordinates.
data,_=parse_fbx.parse(file)
def children(node,key):return [e for e in node.elems if e.id==key]
def one(node,key):return children(node,key)[0]
objects=one(data,b'Objects')
tri=[]
for model in children(objects,b'Model'):
    props={p.props[0]:p.props[4:] for p in children(one(model,b'Properties70'),b'P')}
    for key,v in [(b'Lcl Translation',0),(b'Lcl Rotation',0),(b'Lcl Scaling',1)]:
        assert np.allclose(props.get(key,[v]*3),v,atol=1e-6)
for geo in children(objects,b'Geometry'):
    assert len(children(geo,b'LayerElementUV'))==1
    verts=np.array(one(geo,b'Vertices').props[0]).reshape(-1,3)
    idx=np.array(one(geo,b'PolygonVertexIndex').props[0]).reshape(-1,3)
    idx[:,2]=-1-idx[:,2]
    tri.extend((verts[:,[0,2,1]]*[1,-1,1]+[0,0,.2])[idx])
tri=np.array(tri)
assert len(tri)<15000
def clearance(center,half,r):
    local=tri-center
    box=np.array(half)-r
    mid=local.mean(1)
    n=mid-np.clip(mid,-box,box)
    n/=np.maximum(1e-10,np.linalg.norm(n,axis=1,keepdims=True))
    plane=(local*n[:,None,:]).sum(2).min(1)-(abs(n)*box).sum(1)-r
    axes=(np.maximum(local.min(1),-local.max(1))-half).max(1)
    return np.maximum(plane,axes).min()
gaps=[clearance([0,0,0],[1,.5,1],.075),clearance([0,0,1.6],[.6]*3,.19)]
for sign in [-1,1]:gaps.append(clearance([sign*1.57,0,0],[.5,.5,1],.085))
print('Fit',gaps,flush=True)
assert min(gaps)>0
# Disjoint charts and rectangular monotone grids ensure unique coverage.
occupied=np.zeros((1024,1024),bool)
for x,y,w,h in places.values():
    region=occupied[y:y+h,x:x+w]
    assert not region.any()
    region[:]=True
width,depth,height=np.ptp(tri.reshape(-1,3),axis=0)
report=f"""# Grimwald OT-2 fit checks

FBX readback in studs at 0.28 m per stud. The UpperTorso origin sits 0.20 above the combined torso centre.

| Measurement | Studs |
|---|---:|
| Width including keepers | {width:.3f} |
| Height | {height:.3f} |
| Depth including rear loop | {depth:.3f} |
| Front projection beyond torso | {-tri[:,:,1].min()-.5:.3f} |
| Hem below torso | {-tri[:,:,2].min()-1:.3f} |
| Minimum torso clearance | {gaps[0]:.3f} |
| Head clearance lower bound | {gaps[1]:.4f} |
| Hanging arm clearance per side | {min(gaps[2:]):.3f} |

Zero intersections in neutral pose. Every triangle clears a supporting plane of each rounded box. Torso 2 x 1 x 2, radius 0.075. Head 1.2 cube, radius 0.19. Arms 1 x 1 x 2, radius 0.085, centres at X +/-1.570. Flush arms at +/-1.500 would clip the side wraps.

| Mesh | Triangles |
|---|---:|
"""
for name,entry in rig['meshes'].items():report+=f"| {name} | {entry['tris']} |\n"
report+=f"""| Total | {len(tri)} |

Identity transforms and one UV set per mesh verified in FBX. Zero UV overlaps across the atlas. All {len(charts)} charts use monotone rectangular grids with disjoint pixel bounds and six pixels between adjacent charts. Four shared 1024 x 1024 maps.
"""
(root/'CHECKS.md').write_text(report)

sc.render.engine='CYCLES'
sc.cycles.samples=10
sc.cycles.use_denoising=True
sc.cycles.max_bounces=3
sc.render.resolution_x=sc.render.resolution_y=800
sc.render.resolution_percentage=100
sc.view_settings.exposure=-1.28
sc.world=bpy.data.worlds.new('Studio')
sc.world.color=(.24,.26,.29)
def aim(o,t):o.rotation_euler=(Vector(t)-o.location).to_track_quat('-Z','Y').to_euler()
for pos,power,r in [((-.65,-.85,1.55),48,.95),((1,-.4,.85),22,.72),((.15,1,1.28),58,.65),((0,-.8,.31),11,.55)]:
    bpy.ops.object.light_add(type='AREA',location=pos)
    lamp=bpy.context.object
    lamp.data.energy=power
    lamp.data.shape='DISK'
    lamp.data.size=r
    aim(lamp,(0,0,-.08))
bpy.ops.object.camera_add()
cam=sc.camera=bpy.context.object
cam.data.type='ORTHO'
body=[]
def block(x,y,z,w,d,h,r,color=(.152,.184,.146)):
    bpy.ops.mesh.primitive_cube_add(size=1,location=(x*.28,y*.28,(z-.2)*.28))
    o=bpy.context.object
    body.append(o)
    o.dimensions=(w*.28,d*.28,h*.28)
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    mod=o.modifiers.new('Round','BEVEL')
    mod.width=r*.28
    mod.segments=6
    o.modifiers.new('Normals','WEIGHTED_NORMAL')
    mat=bpy.data.materials.new('Stand-in')
    mat.use_nodes=True
    mat.node_tree.nodes.get('Principled BSDF').inputs['Base Color'].default_value=(*color,1)
    o.data.materials.append(mat)
block(0,0,0,2,1,2,.075)
block(0,0,1.6,1.2,1.2,1.2,.19,(.86,.57,.41))
for sign in [-1,1]:
    block(sign*1.57,0,0,1,1,2,.085)
    block(sign*.21,-.6,1.61,.073,.018,.104,.009,(.038,.023,.02))
    block(sign*.49,0,-1.7,.975,.96,1.4,.05,(.063,.078,.099))
block(0,-.6,1.37,.24,.018,.024,.009,(.038,.023,.02))
for view,vec,size in [('34',(.408,-1,.147),2.62),('front',(0,-1,0),3.29),('back',(0,1,0),3.29),('left',(1,0,0),3.29),('closeup',(.7,-1,.49),2.83)]:
    for o in body:o.hide_render=view=='closeup'
    body[5].hide_render=view in ('34','left','closeup')
    t=(0 if view=='34' else 0,0,-.076 if view in ('34','closeup') else .035)
    cam.location=Vector(t)+Vector(vec)*2
    cam.data.ortho_scale=size*.28
    aim(cam,t)
    sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
    bpy.ops.render.render(write_still=True)

