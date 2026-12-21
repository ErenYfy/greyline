import bpy,bmesh,numpy as np,json,sys
from pathlib import Path
from mathutils import Vector
from math import hypot
root=Path(__file__).parent
item='rig_strake_ak5'
bpy.ops.wm.read_factory_settings(use_empty=True)
sc=bpy.context.scene
# Design coordinates: screen right, outward, down from shoulder.
palette={'Cordura':('4f5a4a',.82),'Webbing':('444f40',.76),'Binding':('394335',.8),
         'Loop':('58624e',.94),'Polymer':('222522',.52),'Magazine':('23252a',.43)}
groups={k:([],[]) for k in palette}
charts=[]
C,W,B,L,P,M=palette
def chart(k,w,h,sew=False):
    charts.append([k,w,h,sew])
    return len(charts)-1

def loft(k,rings,sew=False):
    a=np.array(rings,float)
    v,f=groups[k]
    n=len(a[0])
    ids=np.arange(len(a)*n).reshape(-1,n)+len(v)
    v.extend((x,-(y-.14*max(y-.57,0)),.8-z) for x,y,z in a.reshape(-1,3))
    # Convex end caps mapped in their local plane.
    for i in [0,-1]:
        q=a[i]-a[i,0]
        u=q[1]/np.linalg.norm(q[1])
        t=q[-1]-u*(q[-1]@u)
        uv=q@np.stack([u,t/np.linalg.norm(t)],1)
        uv-=uv.min(0)
        c=chart(k,*uv.max(0))
        f.append((ids[i],c,uv/uv.max(0)))
    for j in range(n):
        b=(j+1)%n
        w=np.linalg.norm(a[:,b]-a[:,j],axis=1).max()
        d=np.linalg.norm(np.diff(a[:,[j,b]],axis=0),axis=2).mean(1)
        h=d.sum()
        c=chart(k,w,h,sew and w>.07)
        s=np.r_[0,d.cumsum()/h]
        for i,(l,r) in enumerate(zip(s,s[1:])):
            assert r>l
            f.append(([ids[i,j],ids[i,b],ids[i+1,b],ids[i+1,j]],c,[(0,l),(1,l),(1,r),(0,r)]))
def rect(x,y,w,d,r):
    a=w/2;b=d/2;r=min(r,a*.88,b*.88)
    return [(x+u,y+v) for u,v in [(-a+r,-b),(a-r,-b),(a,-b+r),(a,b-r),(a-r,b),(-a+r,b),(-a,b-r),(-a,-b+r)]]
def stack(k,x,rows,r=.035,sew=False):
    loft(k,[[(u,v,z) for u,v in rect(x,y,w,d,r)] for z,y,w,d in rows],sew)
def box(k,x,y,z,w,d,h,r=.004,sew=False):
    stack(k,x,[(z+t*h/2,y,w,d) for t in [-1,1]],r,sew)
def tape(k,path,width,th=.017,sew=True):
    # Centreline with a moving normal through each bend
    rings=[]
    for i,(x,y,z) in enumerate(path):
        _,dy,dz=np.subtract(path[min(i+1,len(path)-1)],path[max(i-1,0)])
        h=hypot(dy,dz)
        w=width[i] if isinstance(width,list) else width
        rings.append([(x+a,y+b*dz/h,z-b*dy/h) for a,b in rect(0,0,w,th,.0025)])
    loft(k,rings,sew)
# Bound bib and rear lumbar panel
stack(C,0,[(.918,.538,2.035,.051),(.96,.54,2.05,.06),(1.96,.54,2.05,.06),(2.09,.54,1.93,.054)],.014,True)
box(W,0,.574,1.017,.88,.018,.19,.006,True)
box(B,0,.543,.929,2.043,.064,.023)
stack(C,0,[(.96,-.54,1.54,.052),(1.08,-.54,1.83,.054),(1.8,-.54,1.83,.054),(1.98,-.54,1.62,.052)],.014,True)
for z in [1.22,1.47,1.72]:
    for j in range(-4,5):
        x=j*.18
        loft(W,[[(u,-.577+b,z+a) for a,b in rect(0,0,.102,.016,.003)] for u in (x-.089,x+.089)],True)
for s in [-1,1]:
    x=.47*s
    box(W,s*.817,.548,.88,.154,.038,.18,.01,True)
    # Shoulder pads widen toward the neck opening
    tape(W,[(x,.54,.52),(s*.596,.535,.075),(s*.702,.534,-.016),(s*.71,.47,-.028),(s*.71,.38,-.03),(s*.71,-.39,-.03),(s*.71,-.48,-.027),(s*.702,-.535,-.016),(s*.587,-.54,.13),(x,-.54,.67)],.18,.038)
    for i in range(3):
        z=.075+i*.138
        tape(C,[(s*(.611-.27*z),.563,z),(s*(.611-.27*(z+.13)),.563,z+.13)],.185,.018)
    tape(W,[(x,-.54,.57),(x,-.54,1.04),(s*.65,-.578,1.87)],.119,.022)
    box(W,x,-.575,.65,.165,.025,.073)
    tape(W,[(x,.569,.478),(x,.567,.54),(x,.55,.561)],.113,.024)
    tape(W,[(x,.555,.79),(x,.57,.843),(x,.547,.95)],.115,.027)
    # Slotted buckle ends and recessed squeeze ears
    for z in [.56,.797]:
        box(P,x,.56,z,.147,.044,.019)
        for t in [-1,1]:box(P,x+t*.067,.56,z+(.021 if z<.6 else -.021),.018,.046,.054)
    stack(P,x,[(z,.565,w,.056) for z,w in [(.594,.148),(.618,.148),(.641,.099),(.704,.096),(.727,.15),(.763,.15)]],.009)
    for t in [-1,1]:
        stack(P,x+.062*t,[(z,.554,w,.043) for z,w in [(.633,.016),(.667,.032),(.71,.021)]],.005)
    for z in [1.026,1.879]:
        # Side belt returns onto rear carrier
        box(W,s*1.009,0,z,.010,1.069,.107,.003,True)
        box(W,s*.909,-.546,z,.226,.025,.106,.005,True)
        for y in [.41,-.347]:
            box(P,s*1.012,y,z,.014,.136,.123,.006)
            for t in [-1,1]:box(P,s*1.019,y+t*.061,z,.009,.019,.147)
            box(B,s*1.021,y,z,.006,.078,.093)
box(W,0,-.542,.404,1.066,.027,.154,.005,True)
# Soft utility bags with folded lids, hook-and-loop and pull tabs
for s in [-1,1]:
    x=.775*s
    w=.494 if s>0 else .474
    stack(C,x,[(1.18,.68,w-.038,.213),(1.31,.689,w,.253),(1.855,.695,w,.269),(1.984,.69,w-.024,.244),(2.046,.682,w-.111,.191)],.056)
    box(B,x,.689,1.287,w+.004,.259,.032,.053)
    tape(W,[(x,.822,1.682),(x,.85,1.778),(x,.836,1.821)],.12,.024)
    tape(C,[(x,y,z) for y,z in [(.558,1.217),(.59,1.138),(.78,1.12),(.831,1.14),(.858,1.185),(.865,1.633),(.862,1.714)]],[w-.045,w-.02,w,w,w,w,w-.108],.026)
    box(B,x,.881,1.571,w-.121,.014,.194,.005)
    box(L,x,.89,1.571,w-.135,.014,.178,.005,True)
# Three individual cells, twin shock cord turns and curved ribbed magazines
for x in [-.355,0,.355]:
    stack(C,x,[(1.321,.723,.344,.287),(1.53,.723,.35,.302),(1.602,.72,.334,.296),(1.716,.722,.35,.306),(2.061,.717,.35,.29),(2.137,.71,.308,.231)],.037)
    stack(W,x,[(1.301,.723,.351,.298),(1.351,.723,.355,.304)],.039,True)
    for z in [1.551,1.602]:
        stack(B,x,[(z+a,.724,w,d) for a,w,d in [(-.013,.349,.304),(0,.364,.318),(.013,.349,.304)]],.041)
    rows=[(1.091,.701),(1.197,.719),(1.308,.728),(1.421,.727)]
    stack(M,x,[(z,y,.322,.251) for z,y in rows],.023)
    stack(M,x,[(1.07,.7,.304,.245),(1.082,.7,.331,.267),(1.11,.703,.331,.267),(1.118,.705,.313,.25)],.022)
    for s in [-1,1]:
        for off in [-.075,.026,.086]:
            stack(M,x+s*.161,[(z,y+off,.012,.017) for z,y in rows],.004)
    tape(W,[(x,y,z) for y,z in [(.569,1.167),(.574,1.083),(.607,1.054),(.787,1.048),(.837,1.065),(.861,1.106),(.891,1.381),(.901,1.64),(.893,1.806)]],.229,.023)
# Pack isolated charts with two pixels of edge bleed on every side
order=sorted(range(len(charts)),key=lambda i:-max(charts[i][1:3]))
for density in range(220,20,-2):
    x=y=row=0
    layout={}
    for i in order:
        k,w,h,sew=charts[i]
        flip=w>h
        a,b=[max(2,round(q*density)) for q in sorted((w,h))]
        if x+a+4>1024:y+=row;x=row=0
        if y+b+4>1024:break
        layout[i]=(x+2,y+2,a,b,flip)
        x+=a+4;row=max(row,b+4)
    else:break
assert len(layout)==len(charts)
print('density',density,flush=True)
rng=np.random.default_rng(59)
maps={key:np.ones((1024,1024,4),np.float32) for key in ['BaseColor','Normal','Roughness','Metalness']}
maps['Metalness'][:,:,:3]=0
maps['Normal'][:,:,:2]=.5
taken=np.zeros((1024,1024),bool)
for i,(x,y,a,b,flip) in layout.items():
    k,w,h,sew=charts[i]
    sl=np.s_[y-2:y+b+2,x-2:x+a+2]
    assert not taken[sl].any()
    taken[sl]=True
    Y,X=np.mgrid[-2:b+2,-2:a+2]+.5
    noise=rng.normal(size=X.shape)
    col,rough=palette[k]
    cloth=k not in (P,M)
    warp=np.cos(2.94*X+.27*np.sin(Y*1.6))*np.cos(Y*(1.53 if k==W else 2.96))
    grain=(.035*noise+.078*warp if cloth else .018*noise)
    if k==L:grain=.077*noise
    edge=np.minimum.reduce([X,Y,a-X,b-Y])
    if sew and min(a,b)>9:
        grain+=-.15*np.exp(-((edge-1.6)/.78)**2)+ .19*np.exp(-((edge-2.7)/.63)**2)*((X+Y)%4<3)
    rgb=np.array(list(bytes.fromhex(col)))/255
    maps['BaseColor'][sl][:,:,:3]=rgb*(1+grain[:,:,None])
    maps['Roughness'][sl][:,:,:3]=np.clip(rough+grain[:,:,None]*.44,0,1)
    gy,gx=np.gradient(grain)
    n=np.stack([-gx,-gy,np.full_like(gx,.71)],2)
    maps['Normal'][sl][:,:,:3]=.5+.5*n/np.linalg.norm(n,axis=2,keepdims=True)
(root/'textures_pbr').mkdir(exist_ok=True)
paths={}
images={}
for key,data in maps.items():
    paths[key]=f'textures_pbr/{item}_{key}.png'
    im=bpy.data.images.new(key,1024,1024,alpha=False)
    im.colorspace_settings.name='Non-Color'
    im.pixels.foreach_set(data.ravel())
    im.filepath_raw=str(root/paths[key]);im.file_format='PNG';im.save()
    images[key]=bpy.data.images.load(im.filepath_raw)
    if key!='BaseColor':images[key].colorspace_settings.name='Non-Color'
obs=[]
for k,(v,f) in groups.items():
    name='UpperTorso_'+k
    mesh=bpy.data.meshes.new(name)
    mesh.from_pydata(v,[],[list(idx) for idx,c,uv in f])
    layer=mesh.uv_layers.new()
    for poly,(_,c,uv) in zip(mesh.polygons,f):
        x,y,a,b,flip=layout[c]
        for j,(u,t) in zip(poly.loop_indices,uv):
            if flip:u,t=t,1-u
            layer.data[j].uv=((x+a*u)/1024,(y+b*t)/1024)
    bm=bmesh.new();bm.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    for e in bm.edges:e.smooth=e.calc_face_angle()<1.13
    for face in bm.faces:face.smooth=True
    bmesh.ops.triangulate(bm,faces=list(bm.faces))
    bm.to_mesh(mesh);bm.free();mesh.update()
    ob=bpy.data.objects.new(name,mesh);sc.collection.objects.link(ob)
    obs.append(ob);ob.select_set(True)
    mat=bpy.data.materials.new(k);mat.use_nodes=True
    nodes=mat.node_tree.nodes;link=mat.node_tree.links.new
    shader=nodes.get('Principled BSDF')
    for key,socket in zip(paths,['Base Color','Normal','Roughness','Metallic']):
        tex=nodes.new('ShaderNodeTexImage');tex.image=images[key]
        out=tex.outputs[0]
        if key=='Normal':
            norm=nodes.new('ShaderNodeNormalMap');link(out,norm.inputs['Color']);out=norm.outputs[0]
        link(out,shader.inputs[socket])
    mesh.materials.append(mat)
bpy.context.view_layer.objects.active=obs[0]
bpy.ops.object.mode_set(mode='EDIT')
bpy.ops.mesh.select_all(action='SELECT')
bpy.ops.uv.select_all(action='DESELECT')
bpy.ops.uv.select_overlap(extend=False)
for ob in obs:
    bm=bmesh.from_edit_mesh(ob.data)
    uv=bm.loops.layers.uv.active
    assert not any(l.uv_select_vert for f in bm.faces for l in f.loops)
bpy.ops.object.mode_set(mode='OBJECT')
bpy.ops.export_scene.fbx(filepath=str(root/(item+'.fbx')),use_selection=True,bake_space_transform=True,axis_forward='-Z',axis_up='Y',apply_unit_scale=False,global_scale=.01,use_mesh_modifiers=False,add_leaf_bones=False,bake_anim=False,path_mode='RELATIVE')
# Verify the file's actual coordinates, triangles, UV areas and transforms.
from io_scene_fbx import parse_fbx
tree=parse_fbx.parse(str(root/(item+'.fbx')))[0]
def children(node,key):return [e for e in node.elems if e.id==key]
def first(node,key):return children(node,key)[0]
objects=first(tree,b'Objects')
models={o.props[0]:o for o in children(objects,b'Model')}
rig=dict(item=item,units='m',studM=.28,axes='roblox: +X character right, +Y up, +Z back (front -Z)',bodyCentres={'UpperTorso':[0,0,0]},meshes={})
alltri=[]
for geo in children(objects,b'Geometry'):
    model=next(models[e.props[2]] for e in children(first(tree,b'Connections'),b'C') if e.props[1]==geo.props[0])
    name=model.props[1].split(b'\0')[0].decode()
    props={e.props[0]:e.props[4:] for e in children(first(model,b'Properties70'),b'P')}
    for key,val in [(b'Lcl Translation',0),(b'Lcl Rotation',0),(b'Lcl Scaling',1)]:assert np.allclose(props.get(key,[val]*3),val,atol=1e-6)
    pts=np.array(first(geo,b'Vertices').props[0]).reshape(-1,3)
    assert np.allclose(pts,[(x,z,-y) for x,y,z in (p.co for p in bpy.data.objects[name].data.vertices)],atol=1e-6),pts[:2]
    idx=np.array(first(geo,b'PolygonVertexIndex').props[0]).reshape(-1,3)
    assert (idx[:,2]<0).all()
    idx[:,2]=~idx[:,2]
    assert len(children(geo,b'LayerElementUV'))==1
    layer=first(geo,b'LayerElementUV')
    uv=np.array(first(layer,b'UV').props[0]).reshape(-1,2)[first(layer,b'UVIndex').props[0]].reshape(-1,3,2)
    assert np.all(abs(np.linalg.det(uv[:,1:]-uv[:,:1]))>1e-13)
    alltri.extend(pts[idx])
    p=pts*[-.28,.28,-.28]
    rig['meshes'][name]=dict(part='UpperTorso',min=p.min(0).tolist(),max=p.max(0).tolist(),tris=len(idx))
assert len(alltri)<15000 and len(rig['meshes'])==len(groups)
tri=np.array(alltri)
def gap(center,size):
    q=tri-center
    dist=np.linalg.norm(np.maximum(0,np.maximum(q.min(1),-q.max(1))-np.array(size)/2),axis=1)
    if dist.min()==0:print(tri[dist==0][:2])
    return dist.min()
torso=gap([0,-.2,0],[2,2,1])
arms=min(gap([s*1.53,-.2,0],[1,2,1]) for s in [-1,1])
print('FIT',len(tri),torso,arms,flush=True)
assert torso>0 and arms>0
for key,obj in [('rig',rig),('pbr',{n:paths for n in rig['meshes']})]:
    (root/(key+'.json')).write_text(json.dumps(obj,indent=2)+'\n')
w,h,d=np.ptp(tri.reshape(-1,3),axis=0)
(root/'CHECKS.md').write_text(f"""# Strake AK-5 Rig

FBX readback in studs, 0.28 m per stud. Overall width {w:.4f}, height {h:.4f}, depth {d:.4f} including harness. Minimum torso clearance {torso:.4f} studs. Zero intersections. Minimum arm clearance {arms:.4f} studs at neutral stance with arm centres at +/-1.53. The side hardware requires a small gap between arm and chest.

Clearances are conservative distances from triangle bounds to the full 2 x 2 x 1 torso and 1 x 2 x 1 arms before rounding. Identity transforms, one UV set each. Zero UV overlaps by construction and Blender overlap selection. Each strip uses successive disjoint intervals and each convex cap has its own chart. Atlas occupancy checked including padding. All exported UV triangles have positive absolute area.

| Mesh | Triangles |
|---|---:|
"""+''.join(f"| {k} | {v['tris']} |\n" for k,v in rig['meshes'].items())+f"| Total | {len(tri)} |\n")
def dummy():
    def block(pos,dims,color,r):
        bpy.ops.mesh.primitive_cube_add(size=1,location=pos)
        ob=bpy.context.object;ob.dimensions=dims
        bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
        mod=ob.modifiers.new('Radius','BEVEL');mod.width=r;mod.segments=5
        mat=bpy.data.materials.new('Stand');mat.use_nodes=True
        mat.node_tree.nodes.get('Principled BSDF').inputs['Base Color'].default_value=(*color,1)
        if pos[0]>1:ob.name='NearArm'
        ob.data.materials.append(mat)
    shirt=(.245,.31,.277)
    block((0,0,-.2),(2,1,2),shirt,.055)
    block((0,0,1.4),(1.2,)*3,(.72,.46,.32),.14)
    block((0,0,-1.7),(1.95,.96,1),(.083,.108,.13),.04)
    for s in [-1,1]:
        block((s*1.53,0,-.2),(1,1,2),shirt,.07)
        block((s*.19,-.602,1.43),(.058,.024,.105),(.022,.016,.013),.011)
        block((s*.19,-.602,1.55),(.148,.02,.031),(.043,.029,.019),.007)
    block((0,-.602,1.21),(.216,.02,.027),(.052,.031,.023),.008)
sc.render.engine='CYCLES'
sc.cycles.samples=12
sc.cycles.use_denoising=True
sc.cycles.max_bounces=3
sc.view_settings.exposure=-1.96
sc.render.resolution_x=sc.render.resolution_y=900
sc.render.resolution_percentage=100
sc.world=bpy.data.worlds.new('Studio')
sc.world.color=(.24,.26,.29)
def aim(o,target):o.rotation_euler=(Vector(target)-o.location).to_track_quat('-Z','Y').to_euler()
for pos,power,r in [((-2.32,-3,4.4),610,3.4),((3.57,-1.43,1.93),281,2.57),((.54,3.57,3.46),740,2.32),((0,-2.86,-.5),140,1.96)]:
    bpy.ops.object.light_add(type='AREA',location=pos)
    light=bpy.context.object
    light.data.energy=power;light.data.shape='DISK';light.data.size=r
    aim(light,(0,0,-.25))
bpy.ops.object.camera_add()
cam=sc.camera=bpy.context.object
cam.data.type='ORTHO'
(root/'previews').mkdir(exist_ok=True)
dummy()
for view,vec,scale,z in [('34',(.45,-1,.327),2.49,-.298),('front',(0,-1,0),3.7,.28),('back',(0,1,0),3.7,.28),('left',(1,0,0),3.7,.28),('closeup',(.53,-1,.42),2.73,-.28)]:
    if view=='left':
        arm=bpy.data.objects['NearArm'];arm.hide_render=True
    if view=='closeup':
        for ob in sc.objects:
            if ob.type=='MESH' and ob not in obs:ob.hide_render=True
    target=(0,-.29 if view=='34' else -.13,z)
    cam.data.ortho_scale=scale
    cam.location=Vector(target)+Vector(vec)*9
    if view=='34':
        cam.data.type='PERSP'
        cam.data.lens=36*(cam.location-Vector(target)).length/scale
    else:cam.data.type='ORTHO'
    aim(cam,target)
    sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
    bpy.ops.render.render(write_still=True)

