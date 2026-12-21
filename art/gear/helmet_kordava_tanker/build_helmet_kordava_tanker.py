"""Build Kordava Tanker Helmet in head-local millimetres."""
import bpy,bmesh,numpy as np,json,sys
from math import sin,cos,pi,sqrt
from mathutils import Vector
from pathlib import Path
from collections import defaultdict
root=Path(__file__).resolve().parent
item=root.name
bpy.ops.wm.read_factory_settings(use_empty=True)
groups=defaultdict(list)
tiles=[]
A=np.array
norm=np.linalg.norm
def tile(mat,w,h,sew=False):
    tiles.append((mat,max(6,w),max(6,h),sew))
    return len(tiles)-1

def loft(mat,rows,sew=False):
    p=A(rows,float)
    m,n=p.shape[:2]
    width=norm(p-np.roll(p,1,1),axis=2).sum(1)
    length=norm(np.diff(p,axis=0),axis=2).mean(1)
    t=tile(mat,width.mean(),length.sum(),sew)
    v=np.r_[0,length.cumsum()]/length.sum()
    faces=[]
    for j in range(m-1):
        for i in range(n):
            a=j*n+i;b=j*n+(i+1)%n
            faces.append(([a,b,b+n,a+n],t,[(i/n,v[j]),((i+1)/n,v[j]),((i+1)/n,v[j+1]),(i/n,v[j+1])]))
    for j in [0,m-1]:
        t=tile(mat,width[j]/pi,width[j]/pi)
        faces.append((list(range(j*n,j*n+n)),t,[(.5+.49*cos(i*2*pi/n),.5+.49*sin(i*2*pi/n)) for i in range(n)]))
    groups[mat].append((p.reshape(-1,3),faces))

def sweep(mat,path,axis,r,h=None,n=6,sq=1,sew=False):
    p=A(path,float); rows=[]
    for i,c in enumerate(p):
        d=p[min(i+1,len(p)-1)]-p[max(i-1,0)]
        b=np.cross(axis,d);b/=norm(b)
        a=np.cross(d,b);a/=norm(a)
        def f(x):return np.sign(x)*abs(x)**sq
        w=r[i] if isinstance(r,list) else r
        q=h[i] if isinstance(h,list) else h or w
        rows.append([c+a*w*f(cos(t))+b*q*f(sin(t)) for t in (np.arange(n)+.5)*2*pi/n])
    loft(mat,rows,sew)

# Face cutout, rounded cheek pieces and flared nape
edge=[(0,-182,40),(60,-182,39),(101,-181,37),(131,-175,34),
(156,-161,27),(173,-141,8),(180,-119,-38),(180,-106,-103),
(177,-88,-138),(178,-56,-143),(182,-22,-123),(184,17,-101),
(184,52,-95),(185,92,-110),(182,129,-132),(169,158,-144),
(148,179,-149),(111,190,-151),(63,193,-152),(0,195,-153)]
def mirror(r):return r+[(-x,y,z) for x,y,z in r[-2:0:-1]]
rim=A(mirror(edge),float)
def section(w,z,p):
    result=[]
    for x,y,_ in rim:
        l=(abs(x)**p+abs(y)**p)**(1/p)
        result.append((w*x/l,w*y/l,z))
    return A(result)
base=section(185,81,4.6)
rows=[rim]
for t in [.1,.45,.77,1]:
    row=rim*(1-t)+base*t
    row[:,:2]*=1+.016*sin(pi*t)+.006*np.sin(np.arange(len(row))*4+t*8)[:,None]
    rows.append(row)
for args in [(183,113,4.9),(175,140,4.7),(160,162,4.4),(136,178,4.1),(96,187,3.1),(54,193,2.7),(19,195,2.3)]:
    rows.append(section(*args))
# Interior follows the cap down to the opening
inside=[r*[.958,.958,1]-[0,0,7] for r in rows[5:]]
loft('Shell',inside[::-1]+[base*[.958,.958,1],rim*[.96,.96,1]]+rows)
for s in [-1,1]:
    sweep('Binding',A(edge)*[s,1,1],(s,-.45,.65),5.2,n=7)
    sweep('Binding',[(s*171,-142,12),(s*170,-143,88),(s*158,-132,135),(s*139,-105,165),(s*110,-65,183)],(0,1,0),2.3,n=5)
# Stuffed channels with flattened ends
for s in [-1,0,1]:
    path=[(-185,46),(-189,54),(-190,79),(-186,112),(-175,142),(-157,165),(-131,183),(-97,195),(-52,201),(0,204),(51,201),(96,195),(132,182),(158,164),(176,139),(187,108),(190,72),(190,39),(189,31)]
    if not s:path=path[2:]
    pts=[(s*(105-10*max(0,z-110)/94),y*(1-.042*abs(s)),z-abs(s)*max(0,z-116)*.073+max(0,z-138)*.079) for y,z in path]
    sweep('Padding',pts,(1,0,0),[19]+[28+sin(i*2) for i in range(len(pts)-2)]+[19],[8]+[25+sin(i*1.7) for i in range(len(pts)-2)]+[8],12,.70,True)
    for k in [-1,1]:
        sweep('Binding',[(x+k*28,y,z) for x,y,z in pts[1:-1]],(1,0,0),2,n=4)
sweep('Padding',[(x,-191,80-abs(x)*.025) for x in [-78,-71,-48,0,48,71,78]],(0,0,1),[27,34,35,36,35,34,27],[9,18,19,20,19,18,9],12,.45,True)
for z in [49,111]:
    sweep('Binding',[(-72,-203,z),(0,-207,z),(72,-203,z)],(0,0,1),2,n=5)
for s in [-1,1]:
    # Side bolster and sewn receiver pocket
    sweep('Padding',[(s*x,y,z) for x,y,z in [(179,-126,49),(188,-113,85),(183,-90,119),(175,-58,144),(166,-16,155),(168,28,153),(177,72,136),(184,102,108),(184,120,74),(177,132,43)]],(1,0,0),23,18,10,.63,True)
    sweep('Webbing',[(s*190,0,78),(s*194,0,99),(s*190,0,119),(s*180,0,146)],(0,1,0),24,7,10,.48,True)
    for y in [-21,21]:
        sweep('Binding',[(s*195,y,86),(s*199,y,104),(s*193,y,126),(s*184,y,141)],(0,1,0),2,n=5)
    sweep('Binding',[(s*175,-135,12),(s*185,-99,57),(s*186,-57,94),(s*186,-23,108)],(0,0,1),2.6,n=5)
    cup=[]
    for x,r in [(178,67),(188,78),(198,79),(213,75),(225,66),(231,53),(234,29),(235,9)]:
        row=[]
        for a in np.arange(24)*pi/12:
            f=1+(.022*sin(7*a+x*.08)+.013*cos(11*a))*(r/79)**2
            row.append((s*x,-4+r*cos(a)*f*1.11,4+r*sin(a)*f*1.17))
        cup.append(row)
    loft('Pockets',cup,True)
    circle=[(s*196,-4+88*cos(t),4+92*sin(t)) for t in np.arange(25)*pi/12]
    sweep('Binding',circle,(1,0,0),3.7,n=5)
    sweep('Binding',[(s*x,-4+y*1.11,4+z*1.11) for x,y,z in [(211,-47,-63),(227,-26,-55),(233,1,-37),(236,22,-14),(235,34,10),(231,38,34),(220,36,58),(207,29,75)]],(0,1,0),2.1,n=5)
    sweep('Webbing',[(s*182,-70,-116),(s*188,-59,-91),(s*189,-55,-64)],(0,1,0),17,4,8,.35,True)
    sweep('Webbing',[(s*183,117,-78),(s*191,117,-39),(s*191,117,15),(s*187,117,56)],(0,1,0),14,4,8,.35,True)
    for y,z in [(117,-65),(117,34),(-55,-81)]:
        loft('Hardware',[[(s*x,y+r*cos(a),z+r*sin(a)) for a in np.arange(10)*pi/5] for x,r in [(189,7),(196,7),(198,5)]])
# Two rows of topstitching around the forehead patch
for z in [53,106]:
    for x in range(-65,66,9):
        y=-209.6+abs(x)*.035
        sweep('Thread',[(x,y,z),(x+5,y,z)],(0,0,1),.87,n=4)
# Bound peak on the nape flap
for s in [-1,1]:
    sweep('Binding',[(s*x,y,z) for x,y,z in [(0,194,-55),(36,195,-62),(76,194,-79),(110,192,-98),(144,182,-119),(166,160,-140)]],(0,0,1),3.7,n=7)
    sweep('Binding',[(s*x,y,z) for x,y,z in [(149,165,-119),(151,157,-75),(151,154,-31),(151,154,26),(149,151,78),(143,143,113),(133,133,145),(121,116,162)]],(1,-s,0),2.6,n=6)
    sweep('Webbing',[(s*134,169,-48),(s*134,180,-29),(s*134,166,-7)],(1,0,0),11,6,8,.52)
    loft('Hardware',[[(s*134+r*cos(a),y,-28+r*sin(a)) for a in np.arange(10)*pi/5] for y,r in [(180,6),(188,6),(190,4)]])
# Nape adjustment
sweep('Webbing',[(x,197-abs(x)**4*.000000058,-28) for x in [-144,-110,-65,0,65,110,144]],(0,0,1),17,5,8,.38,True)
for x in [-110,110]:
    sweep('Binding',[(x,184,-57),(x,198,-26),(x,182,5)],(1,0,0),10,5,8,.4)
def buckle(origin,u,v):
    for line in [[(-16,-19),(-19,-16),(-19,16),(-16,19),(16,19),(19,16),(19,-16),(16,-19),(-16,-19)],[(-19,0),(19,0)],[(0,0),(0,21)]]:
        sweep('Hardware',[A(origin)+A(u)*i+A(v)*j for i,j in line],np.cross(u,v),3,n=6)
buckle((22,205,-28),(0,0,1),(1,0,0))
buckle((190,-67,-113),(0,1,0),(0,0,1))
chin=[(181,-65,-105),(174,-82,-126),(158,-103,-143),(137,-125,-151),(107,-147,-148),(65,-156,-148),(0,-157,-148)]
sweep('Webbing',chin+[(-x,y,z) for x,y,z in chin[-2::-1]],(0,1,0),17,6,8,.46,True)
sweep('Pockets',[(-67,-155,-148),(-51,-156,-148),(0,-158,-148),(51,-156,-148),(67,-155,-148)],(0,1,0),[18,21,22,21,18],8,10,.6,True)
sweep('Rubber',[(201,65,-32),(207,82,-52),(207,89,-85),(198,83,-119),(186,59,-143),(170,34,-151)],(1,0,0),6,n=8)
sweep('Rubber',[(213,65,-36),(209,77,-47),(207,83,-58)],(1,0,0),[12,11,8],n=10)
print('TRIS',sum(len(f)-2 for parts in groups.values() for _,faces in parts for f,_,_ in faces))


from io_scene_fbx import parse_fbx
# Pack disjoint rectangular charts with a filtered border.
def pack(scale):
    x=y=line=0
    rect={}
    for i,(_,w,h,_) in sorted(enumerate(tiles),key=lambda a:-min(a[1][1:3])):
        rot=h>w
        if rot:w,h=h,w
        w,h=max(4,int(w*scale)),max(4,int(h*scale))
        if x+w+6>1024:y+=line;x=line=0
        if y+h+6>1024:return
        rect[i]=(x+3,y+3,w,h,rot)
        line=max(line,h+6);x+=w+6
    return rect
for scale in np.arange(1,.1,-.005):
    rect=pack(scale)
    if rect:break
print('Density',scale)
obs=[]
rig=dict(item=item,units='m',studM=.28,axes='+X character right, +Y up, +Z back (front -Z)',bodyCentres={'Head':[0,.392,0]},meshes={})
for mat,parts in groups.items():
    verts=[];polys=[];coords=[]
    for p,faces in parts:
        for f,i,uv in faces:
            x,y,w,h,rot=rect[i]
            polys.append([k+len(verts) for k in f])
            coords.extend([((x+w*(v if rot else u))/1024,(y+h*(1-u if rot else v))/1024) for u,v in uv])
        delta=p-p.clip(-96,96)
        dist=norm(delta,axis=1)[:,None]
        verts.extend(p+delta*np.maximum(77/dist-1,0))
    name='Head_'+mat
    me=bpy.data.meshes.new(name)
    me.from_pydata(A(verts)*.001+[0,0,.392],[],polys)
    layer=me.uv_layers.new()
    for loop,co in zip(layer.data,coords):loop.uv=co
    bm=bmesh.new();bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    for f in bm.faces:f.smooth=True
    bmesh.ops.triangulate(bm,faces=list(bm.faces),ngon_method='EAR_CLIP')
    bm.to_mesh(me);bm.free()
    o=bpy.data.objects.new(name,me);obs.append(o)
    bpy.context.collection.objects.link(o);o.select_set(True)
    data=bpy.data.materials.new(mat);data.use_nodes=True;me.materials.append(data)
    a=A(verts)[:,[0,2,1]]*[-.001,.001,.001]
    rig['meshes'][name]=dict(part='Head',min=a.min(0).tolist(),max=a.max(0).tolist(),tris=len(me.polygons))
def get(o,k):return [e for e in o.elems if e.id==k]
def check(file):
    records=get(parse_fbx.parse(str(file))[0],b'Objects')[0]
    for m in get(records,b'Model'):
        props={p.props[0]:p.props[4:] for p in get(get(m,b'Properties70')[0],b'P')}
        for key,d in [(b'Lcl Translation',0),(b'Lcl Rotation',0),(b'Lcl Scaling',1)]:
            assert np.allclose(props.get(key,[d]*3),d,atol=1e-6)
    tris=[];charts=[]
    for g in get(records,b'Geometry'):
        pts=A(get(g,b'Vertices')[0].props[0]).reshape(-1,3)*280-[0,392,0]
        ids=A(get(g,b'PolygonVertexIndex')[0].props[0]).reshape(-1,3)
        ids[:,2]=~ids[:,2]
        tris.extend(pts[ids])
        layer,=get(g,b'LayerElementUV')
        uv=A(get(layer,b'UV')[0].props[0]).reshape(-1,2)
        charts.extend(uv[A(get(layer,b'UVIndex')[0].props[0])].reshape(-1,3,2))
    t=A(tris)
    assert len(t)==sum(m['tris'] for m in rig['meshes'].values())<10000
    # Distance to a rounded box via a sequence of supporting planes.
    def distance(t,half):
        p=t.mean(1)
        low=np.full(len(p),-1e5)
        for k in range(600):
            d=p-p.clip(-half,half)
            upper=norm(d,axis=1)
            n=d/np.maximum(upper[:,None],1e-10)
            dots=(t*n[:,None,:]).sum(2)
            low=np.maximum(low,dots.min(1)-(abs(n)*half).sum(1))
            keep=low<upper.min()-.0002
            if not keep.any():break
            bound=upper.min()
            keep|=upper<=bound
            p=p[keep];t=t[keep];low=low[keep];d=d[keep]
            v=t[np.arange(len(t)),dots[keep].argmin(1)]-p
            p+=v*(-(v*d).sum(1)/np.maximum((v*v).sum(1),1e-16)).clip(0,1)[:,None]
        print('distance',low.min(),upper.min(),p[upper.argmin()])
        return low.min()
    gap=distance(t,96)-72
    torso=distance(t+[0,392,0],A([254,198,114]))-26
    uv=A(charts)*1024
    lo=uv.min(1);hi=uv.max(1)
    pairs=[]
    for i in lo[:,0].argsort():
        j=np.where((lo[:,0]<hi[i,0])&(hi[:,0]>lo[i,0])&(lo[:,1]<hi[i,1])&(hi[:,1]>lo[i,1]))[0]
        pairs.extend((i,k) for k in j if k>i)
    a,b=uv[A(pairs).T]
    def axes(q):
        e=q-np.roll(q,1,1)
        return e[:,:,::-1]*[1,-1]
    ax=np.concatenate([axes(a),axes(b)],1)
    u=a@ax.transpose(0,2,1);v=b@ax.transpose(0,2,1)
    hits=((np.minimum(u.max(1),v.max(1))-np.maximum(u.min(1),v.min(1)))>1e-7).all(1).sum()
    print('overlaps',hits,'clearances',gap,torso)
    dims=np.ptp(t.reshape(-1,3),axis=0)
    print('dimensions',dims,t[:,:,1].max())
    assert hits==0 and gap>0 and torso>0
    lines=['# Kordava Tanker Helmet','','Exported geometry in neutral Head space. One stud measures 280 mm.','','| Measurement | mm | Studs |','|---|---:|---:|']
    for label,value in zip(['Width','Height','Depth','Crown above head','Minimum head clearance','Minimum torso clearance'],[*dims,t[:,:,1].max()-168,gap,torso]):
        lines.append(f'| {label} | {value:.3f} | {value/280:.5f} |')
    lines+=['','Clearances use supporting planes for every triangle against a 336 mm rounded cube (72 mm radius) and the 560 x 448 x 280 mm torso (26 mm radius). Zero body intersections.','','| Mesh | Triangles |','|---|---:|']
    lines.extend(f"| {k} | {m['tris']} |" for k,m in rig['meshes'].items())
    lines.extend([f'| Total | {len(t)} |','','Identity transforms and one UV set per mesh verified on export. Zero overlapping UV triangle pairs across the atlas (six-axis separation test).'])
    (root/'CHECKS.md').write_text('\n'.join(lines)+'\n')

def export():
    file=root/(item+'.fbx')
    bpy.ops.export_scene.fbx(filepath=str(file),axis_forward='-Z',axis_up='Y',use_space_transform=True,bake_space_transform=True,apply_unit_scale=False,global_scale=1/28,use_triangles=True,bake_anim=False,object_types={'MESH'},use_selection=True)
    check(file)
export()
palette={'Thread':(76,74,70,78),'Shell':(32,33,36,83),'Padding':(35,36,39,81),'Binding':(25,26,28,69),'Pockets':(31,32,34,73),'Webbing':(36,35,34,63),'Hardware':(83,80,74,40),'Rubber':(22,23,24,51)}
folder=root/'textures_pbr';folder.mkdir(exist_ok=True)
rng=np.random.default_rng(42)
maps={k:np.ones((1024,1024,4),np.float32) for k in ['BaseColor','Normal','Metalness','Roughness']}
for i,(x,y,w,h,rot) in rect.items():
    mat,_,_,sew=tiles[i]
    r,g,b,rough=palette[mat]
    metal=mat=='Hardware'
    cloth=mat not in ('Hardware','Rubber')
    Y,X=np.mgrid[-3:h+3,-3:w+3]+.5
    u,v=(w-X,Y) if rot else (Y,X)
    W,H=(h,w) if rot else (w,h)
    fuzz=rng.normal(size=X.shape)
    twill=np.sin(2.5*v+1.6*u)*np.cos(.52*u)+.6*np.sin(2.8*u)
    crease=np.sin(v*.34+.65*np.sin(u*.22))*np.exp(-np.minimum(u,H-u).clip(0)/10)
    yarn=(np.minimum(abs(u-2),abs(u-H+2))<.55)&(v%3.8<2.6)&sew
    noise=(fuzz*2.7+twill*2.7+crease*4+np.sin(.12*u+.19*v)*1.4+16*yarn) if cloth else fuzz
    z=(.095*fuzz+.11*twill+.155*crease+.38*yarn) if cloth else .035*fuzz
    dy,dx=np.gradient(z)
    sl=np.s_[y-3:y+h+3,x-3:x+w+3,:3]
    maps['BaseColor'][sl]=([r,g,b]+noise[...,None])/255
    maps['Normal'][sl]=np.stack([.5-.5*dx,.5-.5*dy,1-.25*(dx**2+dy**2)],2)
    maps['Roughness'][sl]=(rough/100+noise[...,None]*.006)
    maps['Metalness'][sl]=int(metal)
paths={}
for key,arr in maps.items():
    path=folder/(item+'_'+key+'.png')
    im=bpy.data.images.new(key,1024,1024,alpha=False)
    im.colorspace_settings.name='Non-Color'
    im.pixels.foreach_set(arr.clip(0,1).ravel())
    im.filepath_raw=str(path);im.file_format='PNG';im.save()
    paths[key]=path.relative_to(root).as_posix()
    img=bpy.data.images.load(str(path))
    if key!='BaseColor':img.colorspace_settings.name='Non-Color'
    for ob in obs:
        tree=ob.active_material.node_tree
        inp=tree.nodes.get('Principled BSDF').inputs
        tex=tree.nodes.new('ShaderNodeTexImage');tex.image=img
        out=tex.outputs[0]
        if key=='Normal':
            normal=tree.nodes.new('ShaderNodeNormalMap')
            tree.links.new(out,normal.inputs['Color']);out=normal.outputs[0]
        tree.links.new(out,inp[{'BaseColor':'Base Color','Metalness':'Metallic'}.get(key,key)])
for name,obj in [('rig',rig),('pbr',{o.name:paths for o in obs})]:
    (root/(name+'.json')).write_text(json.dumps(obj,indent=2)+'\n')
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
    sc.view_settings.exposure=-1.22
    sc.render.engine='CYCLES'
    sc.cycles.samples=3 if 'draft' in sys.argv else 10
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
    for view,vec in [('34',(.75,-1,.28)),('front',(0,-1,0)),('back',(0,1,0)),('left',(1,0,0)),('closeup',detail[2])]:
        if view=='34':mannequin()
        if view=='closeup':
            for ob in sc.objects:
                if ob.type=='MESH' and ob not in obs:ob.hide_render=True
        if 'draft' in sys.argv and view not in ('34','left','back','front'):continue
        target,cam.data.ortho_scale=detail[:2] if view=='closeup' else (center,scale)
        cam.location=Vector(target)+Vector(vec)*2
        aim(cam,target)
        sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
        bpy.ops.render.render(write_still=True)


previews(root,obs,(0,0,.411),.576,((0,0,.425),.59,(.75,-1,.73)),480 if 'draft' in sys.argv else 800)
