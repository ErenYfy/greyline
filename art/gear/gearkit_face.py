import sys
from pathlib import Path
sys.dont_write_bytecode=True
sys.path.insert(0,str(Path(__file__).parent))
import gearkit as g, numpy as np, bpy
from mathutils.bvhtree import BVHTree
items='helmet_ballistic helmet_ridge6 helmet_beanie headset_relay headset_sentinel eyes_rimline eyes_gale'.split()

def equipment(root,item):
    data,_=g.parse_fbx.parse(str(root.parent/item/(item+'.fbx')))
    def child(n,k):return next(e for e in n.elems if e.id==k)
    def arr(n,k):return np.array(child(n,k).props[0])
    for geo in child(data,b'Objects').elems:
        if geo.id!=b'Geometry':continue
        v=arr(geo,b'Vertices').reshape(-1,3)[:,[0,2,1]]*[280,-280,280]-[0,0,392]
        f=arr(geo,b'PolygonVertexIndex').reshape(-1,3)
        f[:,2]=~f[:,2]
        u=child(geo,b'LayerElementUV')
        yield v,f,arr(u,b'UV').reshape(-1,2)[arr(u,b'UVIndex')]

def gap(v):
    d=np.abs(v[...,:2])-126
    s=np.linalg.norm(d.clip(0),axis=-1)+np.minimum(d.max(-1),0)-42
    return np.hypot(s.clip(0),(v[...,2]-168).clip(0))

from math import sin,cos,pi
from mathutils import Vector
from mathutils.geometry import delaunay_2d_cdt
import bmesh,json

def model(kind):
    stretch=kind=='tube'
    verts,faces,tags=[],[],[]
    def vertex(x,y,z):
        verts.append((x,y,z))
        return len(verts)-1
    def strip(a,b,tag=0,loop=True):
        for i in range(0 if loop else 1,len(a)):
            faces.append((a[i-1],a[i],b[i],b[i-1]))
            tags.append(tag)
    def mesh(name,offset):
        m=bpy.data.meshes.new(name)
        m.from_pydata((np.array(verts)+[0,0,offset])*.001,[],faces)
        for i in range(3):m.materials.append(bpy.data.materials.new('Fabric'))
        for p,t in zip(m.polygons,tags):
            p.material_index=t
            p.use_smooth=True
        b=bmesh.new()
        b.from_mesh(m)
        bmesh.ops.triangulate(b,faces=list(b.faces))
        bmesh.ops.remove_doubles(b,verts=list(b.verts),dist=.000001)
        bmesh.ops.recalc_face_normals(b,faces=list(b.faces))
        if max(b.faces,key=lambda f:f.calc_center_median().y).normal.y<0 and offset:
            bmesh.ops.reverse_faces(b,faces=list(b.faces))
        if not offset and min(b.faces,key=lambda f:f.calc_center_median().y).normal.y>0:
            bmesh.ops.reverse_faces(b,faces=list(b.faces))
        b.to_mesh(m)
        b.free()
        o=bpy.data.objects.new(name,m)
        bpy.context.collection.objects.link(o)
        verts.clear()
        faces.clear()
        tags.clear()
        return o

    # Start at the right end of the front panel. Four quarter circles
    # alternate with flat sections, leaving the central face for the cutouts.
    def ring(z,r,w=0,warp=0):
        ids=[]
        for k in range(4):
            for i in range(8 if k==3 else 15):
                a=(k-1)*pi/2+min(i,7)*pi/14
                t=(k*15+i)*2*pi/60
                radius=42+r+w*sin(5*t+z*.12)
                x,y=126,-126*(1-2*max(i-7,0)/8)
                for _ in range(k):x,y=-y,x
                ids.append(vertex(x+radius*cos(a),y+radius*sin(a),
                                  z+warp*(sin(3*t+.4*z)+.48*cos(5*t))))
        # angles start at -90 degrees (rotate the centres accordingly)
        if z<=(-8 if stretch else -141):
            for i in range(1,10):
                x=-126+25.2*i
                ids.append(vertex(x,-168-r-w*sin(i*.9+z*.12),z+warp*sin(i*.7+z*.13)))
        return ids
    levels=[(-168,7,0,0),(-165,9,.9,1),(-161,7.3,.5,2),(-155,9,1,2),(-148,7.2,.6,1),(-141,7,0,0)]
    if stretch:
        levels+=[(-132,9,1,3),(-122,7,.6,4),(-111,8.8,1,5),(-94,7.4,.8,4),
                 (-73,8,.75,3),(-45,7,.6,4),(-22,7,.5,2),(-18,8,.5,2),(-11,9,.4,1),(-8.4,6.6,0,0)]
    else:
        levels+=[(-55,7,.3,0),(0,7,.3,0),(70,7,.25,0),(168,7,0,0)]
    rows=[]
    for j,args in enumerate(levels):
        row=ring(*args)
        if rows:strip(rows[-1][:len(row)],row,1 if j==1 or stretch and j>=13 else 0,stretch or j<=5)
        rows.append(row)
    if not stretch:
        outline=rows[5][52:]+[r[0] for r in rows[5:]]+[r[52] for r in rows[:5:-1]]
        loops=[outline]
        holes={'open':[(0,-25.2,117.6,100.8,.74)],
               'slot':[(0,37.8,120.4,29.4,.59)],
               'ski':[(-64.4,36.4,35,33.6,1),(64.4,36.4,35,33.6,1),(0,-78.4,50.4,26.6,1)]}
        for cx,cz,rx,rz,power in holes[kind]:
            n=20 if kind=='ski' else 48
            def signed(x):return np.sign(x)*abs(x)**power
            prev=None
            width={'open':8,'slot':5,'ski':10}[kind]
            for d,depth in [(0,5.9),(.09,8),(.29,9.3),(.77,9),(.96,7.4),(1,6.9)]:
                rim=[]
                for i in range(n):
                    a=i*2*pi/n
                    rim.append(vertex(cx+(rx+width*d)*signed(cos(a)),-168-depth,
                                      cz+(rz+width*d)*signed(sin(a))))
                if prev:strip(prev,rim,1)
                prev=rim
            loops.append(rim)
        pts=[Vector((x,z)) for x,y,z in verts]
        ids=sum(loops,[])
        bounds=[[ids.index(i) for i in loop] for loop in loops]
        coords,_,tri,orig,_,_=delaunay_2d_cdt([pts[i] for i in ids],[],bounds,0,1e-5)
        from mathutils.geometry import intersect_point_tri_2d
        for f in tri:
            center=sum((coords[i] for i in f),Vector((0,0)))/3
            if any(intersect_point_tri_2d(center,pts[l[0]],pts[l[j-1]],pts[l[j]])
                   for l in loops[1:] for j in range(2,len(l))):continue
            faces.append([ids[orig[i][0]] for i in f])
            tags.append(0)
        for z,r in [(172,5.6),(174.7,2.1),(175,0)]:
            row=ring(z,r)
            strip(rows[-1],row)
            rows.append(row)
        faces.append(row)
        tags.append(0)
    head=mesh('Head_Wrap' if stretch else 'Head_Mask',392)
    prev=None
    for j,(y,z,sag) in enumerate([(-174,224,0),(-177,220,4),(-175,217,5),(-169,215,7),(-175,212,9),(-173,208,10),(-154,205,13),(-146,201,15)]):
        row=[vertex(x,y+2*sin(.08*x+j),z-sag*(1-(x/110)**2)) for x in range(-110,111,11)]
        if prev:strip(prev,row,1 if j==7 else 0,False)
        prev=row
    return [head,mesh('UpperTorso_Neck',0)]


def unwrap(obs):
    for attempt in range(5):
        try:return g.unwrap(obs)
        except AssertionError as error:
            info=error.__traceback__.tb_next.tb_frame.f_locals
            if 'bad' not in info or attempt==4:raise
            split=set(np.array(info['pairs'])[info['bad']].flatten())
            offset=0
            for obj in obs:
                m=obj.data
                m.uv_layers.remove(m.uv_layers.active)
                b=bmesh.new()
                b.from_mesh(m)
                edges={e for f in b.faces if f.index+offset in split for e in f.edges}
                offset+=len(b.faces)
                if edges:
                    bmesh.ops.split_edges(b,edges=list(edges))
                    b.to_mesh(m)
                b.free()


def fabric(x,y,z,d,idx,pal):
    kind,color=pal
    z=z-392
    u=np.where(abs(x)>abs(y),y,x)
    v=np.where(z>170,y,z)
    hem=idx==1
    if kind=='ski':
        a=np.where(z<0,np.arctan2(z+78.4,x*.53)*41,np.arctan2(z-36.4,abs(x)-64.4)*36)
    else:
        a=np.arctan2(z+(25.2 if kind=='open' else -37.8),x*(.86 if kind=='open' else .25))*92
    edge=hem&(z>-140)&(y<-162)&(kind!='tube')
    yarn=np.where(edge,a,u+.35*np.sin(v*.68))
    rib=np.cos(yarn*np.where(hem,1.58,1.26 if kind=='ski' else 1.53))
    if kind=='tube':rib*=.33
    thread=np.cos(2.39*v+.8*np.sin(1.7*u))
    seam=np.where(z>169,abs(x),abs(abs(x)-102)*(y>140)+100*(y<=140))
    stitch=((abs(seam-3)<.8)&(np.sin(v*1.35)>-.5))|(edge&(np.cos(a*1.38)>.32)&(y<-176.5))
    fuzz=np.random.default_rng(42).standard_normal(len(x))
    dye=1+.064*rib+.034*thread+.026*fuzz-.1*hem+.21*stitch-.15*(seam<1.6)
    rgb=np.broadcast_to(color,(len(x),3)).copy()
    if not any(color):
        # Continuous warped fields keep print registration across UV seams.
        p=(x+.74*y)/21
        q=z/17
        p+=.41*np.sin(2*q+p)+.12*np.cos(5*q-3*p)
        q+=.34*np.cos(p*2.7)+.09*np.sin(6*p+4*q)
        field=np.sin(p+q)+np.cos(q*1.8-p)+.49*np.sin(4*p+q*2)
        rgb[:]=[172,151,110]
        rgb[field>.49]=[122,96,65]
        rgb[np.sin(q*2+p)+np.cos(p*1.6-q)+.32*field>.59]=[89,96,61]
        rgb[field<-1.46]=[66,70,43]
    nx=29*rib+6*fuzz+19*stitch
    ny=12*thread+6*fuzz
    return np.c_[rgb*dye[:,None],128+nx,128+ny,128+np.sqrt(np.maximum(0,127**2-nx**2-ny**2)),
                 np.clip(211+6*fuzz-5*rib,192,229),x*0]

def tree(v,f):
    return BVHTree.FromPolygons(v.tolist(),f.tolist(),all_triangles=True)

def check(root,tris):
    t,neck=[a[:,:,[0,2,1]]*[-1000,1000,1000] for a in tris.values()]
    # Each supporting plane below bounds the entire triangle.
    theta=np.arange(720)*pi/360
    dirs=np.stack([np.cos(theta),np.sin(theta)])
    side=((t[:,:,:2]@dirs).min(1)-126*abs(dirs).sum(0)-42).max(1)
    hi=gap(t).max()
    size=np.ptp(t.reshape(-1,3),axis=0)
    for i in np.where((side<5.6)&(t[:,:,2].min(1)<173.6))[0]:
        radial=t[i,:,:2]@dirs-126*abs(dirs).sum(0)-42
        side[i]=max((radial*cos(a)+(t[i,:,2,None]-168)*sin(a)).min(0).max() for a in np.linspace(0,pi/2,19))
    lo=np.maximum(side,t[:,:,2].min(1)-168).min()
    print('Head clearance (mm)',lo,hi,flush=True)
    assert lo>=5.599 and hi<=11.201 and max(size)<=364 and t[:,:,2].min()>=-168.001
    assert abs(neck[:,:,0]).max()<112 and neck[:,:,1].max()<-140 and neck[:,:,2].max()<224.001
    def surface(t):return tree(t.reshape(-1,3),np.arange(t.size//3).reshape(-1,3))
    mask=surface(t)
    collar=surface(neck-[0,0,392])
    rays=[(s*64.4+x,-168,z+36.4) for s in [-1,1] for x in range(-10,11,2)
          for z in range(-20,21,2) if (x/10)**2+(z/20)**2<=1]
    def visible(b):return sum(b.ray_cast(p,(0,-1,0))[0] is not None for p in rays)
    assert not visible(mask)
    fits={}
    for item in items:
        parts=list(equipment(root,item))
        hits=blocked=lenses=0
        for v,f,u in parts:
            b=tree(v,f)
            hits+=len(mask.overlap(b))+len(collar.overlap(b))
            if item.startswith('eyes') and len(f) in (168,180):
                lenses+=visible(b)
            else:blocked+=visible(b)
        print(item,hits,blocked,lenses,flush=True)
        assert hits==blocked==0 and lenses==(len(rays) if item.startswith('eyes') else 0)
        fits[item]=parts
    return lo,hi,size,len(rays),fits

def build(root):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    item=root.name
    kind='tube' if 'gaiter' in item else 'ski' if 'ski' in item else 'slot' if 'slot' in item else 'open'
    color={'od':[84,90,62],'tn':[160,140,104],'cy':[118,98,72],'gaiter':[0,0,0]}.get(item.split('_')[-1],[24,24,24])
    obs=model(kind)
    uv=unwrap(obs)
    g.bake(root,obs,uv,(kind,color),fabric)
    tris=g.export(root,obs)
    result=check(root,tris)

    render(root,obs,result[-1],kind)
    report(root,tris,result,uv,kind)

def render(root,obs,fits,kind):
    dummy=g.dummy
    from gearkit_kit import fit_dummy
    def face():
        fit_dummy()
        ink=bpy.data.materials.new('Smile')
        ink.use_nodes=True
        ink.node_tree.nodes.get('Principled BSDF').inputs['Base Color'].default_value=(.004,.004,.004,1)
        grey=bpy.data.objects['Head'].data.materials[0]
        grey.use_nodes=True
        grey.node_tree.nodes.get('Principled BSDF').inputs['Base Color'].default_value=(.38,.40,.42,1)
        def dot(x,z,w,h):
            bpy.ops.mesh.primitive_uv_sphere_add(segments=24,ring_count=12,location=(x*.001,-.1682,.392+z*.001))
            o=bpy.context.object
            o.data.materials.append(ink)
            o.scale=(w*.001,.0007,h*.001)
        for s in (-1,1):dot(s*64.4,36.4,10,20)
        for i in range(-40,41):dot(i*1.95,-80+35*(i/40)**2,4,4)
    g.dummy=face
    target=(0,0,.392)
    try:g.previews(root,obs,(0,0,.365),.61,((0,0,.28 if kind=='tube' else .378),.54 if kind=='tube' else .555,(.44,-1,.22)),size=576)
    finally:g.dummy=dummy
    sc=bpy.context.scene
    sc.cycles.samples=3
    sc.render.resolution_x=sc.render.resolution_y=416
    cam=sc.camera
    for item,parts in fits.items():
        group=[]
        mat=bpy.data.materials.new(item)
        mat.use_nodes=True
        nodes=mat.node_tree.nodes
        tex=nodes.new('ShaderNodeTexImage')
        tex.image=bpy.data.images.load(str(root.parent/item/'textures_pbr'/(item+'_BaseColor.png')))
        mat.node_tree.links.new(tex.outputs[0],nodes.get('Principled BSDF').inputs['Base Color'])
        for v,f,u in parts:
            m=bpy.data.meshes.new(item)
            m.from_pydata((v+[0,0,392])*.001,[],f)
            m.uv_layers.new().data.foreach_set('uv',u.astype('f').ravel())
            if item.startswith('eyes') and len(f) in (168,180):
                lens=bpy.data.materials.new('Clear')
                lens.use_nodes=True
                bs=lens.node_tree.nodes.get('Principled BSDF')
                bs.inputs['Alpha'].default_value=.16
                bs.inputs['Base Color'].default_value=(.35,.55,.63,1)
                m.materials.append(lens)
            else:m.materials.append(mat)
            o=bpy.data.objects.new(item,m)
            bpy.context.collection.objects.link(o)
            group.append(o)
        cam.data.ortho_scale=.71 if item.startswith('helmet') else .61
        cam.location=Vector(target)+Vector((.29 if item.startswith('eyes') else .64,-1,.19))*2
        cam.rotation_euler=(Vector(target)-cam.location).to_track_quat('-Z','Y').to_euler()
        sc.render.filepath=str(root/'previews'/('fit_'+item+'.png'))
        bpy.ops.render.render(write_still=True)
        for o in group:o.hide_render=True


def report(root,tris,result,uv,kind):
    lo,hi,size,n,fits=result
    total=sum(map(len,tris.values()))
    assert 1000<=total<=2500
    maps=json.loads((root/'pbr.json').read_text())
    assert maps.keys()==tris.keys() and all(len(m)==4 and all((root/p).is_file() for p in m.values()) for m in maps.values())
    assert len(list((root/'previews').glob('*.png')))==12
    item=root.name
    shape=dict(open='Rolled open face, X +/-0.42 and Y -0.45 to +0.27',
               slot='Stitched eye slit, X +/-0.43 and Y +0.03 to +0.24',
               ski='Two 0.25 x 0.24 eye ovals at (+/-0.23, 0.13) and a 0.36 x 0.19 mouth at (0, -0.28)',
               tube='Gathered stretch tube with top hem at Y -0.03')[kind]
    rows=''.join(f'| {name} | {len(t)} |\n' for name,t in tris.items())
    (root/'README.md').write_text(f"""# {item}

{shape} in head-local studs. The collar follows UpperTorso independently.

Run from this directory in PowerShell with all seven fit assets present.

```powershell
& 'C:/Program Files/Blender Foundation/Blender 5.3/blender.exe' -b --factory-startup --python-exit-code 1 -P build_{item}.py
```

| Mesh | Triangles |
|---|---:|
{rows}| Total | {total} |
""")
    rows=''.join(f'| [{i}](previews/fit_{i}.png) | 0 | {n}/{n} | '+(f'{n}/{n}' if i.startswith('eyes') else '-')+' |\n' for i in fits)
    (root/'CHECKS.md').write_text(f"""# {item} fit report

- [x] FBX readback matches both rig entries, R15 prefixes and vertex positions at 0.28 m/stud.
- [x] Front view from Roblox -Z, left at -X. Centred cover with no handed hardware.
- [x] Head clearance at least {lo/280:.5f} studs, largest gap {hi/280:.5f} studs. Supporting planes bound whole triangles against the 0.15-radius head. Maximum distance measured at vertices.
- [x] Head dimensions {size[0]/280:.4f} x {size[2]/280:.4f} x {size[1]/280:.4f} studs. Collar within X +/-0.393, forward of torso and at or below its top. No Front, Back or harness roles.
- [x] {total}/2500 triangles across 2/12 meshes, largest {max(map(len,tris.values()))}/10000.
- [x] One UV set, range {uv.min():.6f} to {uv.max():.6f}, zero overlapping triangle pairs. Both meshes use all four 1024 px PBR maps.
- [x] New fabric, no markings or real patterns. Helmet mount, slot envelope, NVG and armour class checks do not apply.
- [x] Grey dummy front, left, back and three-quarter views plus isolated close-up.

## Section 12

{shape}. Both classic eyes visible on the bare dummy ({n}/{n} clear samples across two ellipses centred at X +/-0.23 and Y 0.13). Each pairing uses the same fixed gap. Triangle intersections include both cloth meshes. Forward rays test opaque obstruction and clear lens coverage separately.

| Pairing | Intersections | Clear samples | Through lens |
|---|---:|---:|---:|
{rows}""")

