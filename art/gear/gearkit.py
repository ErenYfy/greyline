"""Shared metre-space Blender pipeline. Supply triangulated meshes with finish indices."""
import bpy, json, numpy as np, struct, zlib
from mathutils import Vector
from io_scene_fbx import parse_fbx

body={'Head':((0,0,.392),(.336,)*3),'UpperTorso':((0,0,0),(.56,.28,.448)),
      'LowerTorso':((0,0,-.28),(.56,.28,.112))}
for sign,prefix in [(1,'Left'),(-1,'Right')]:
    for k,x,z,h in [('UpperArm',.42,.056,.336),('LowerArm',.42,-.266,.308),('Hand',.42,-.462,.084),
                    ('UpperLeg',.14,-.504,.336),('LowerLeg',.14,-.84,.336),('Foot',.14,-1.05,.084)]:
        body[prefix+k]=((sign*x,0,z),(.28,.28,h))

def dummy():
    import bmesh
    mat=bpy.data.materials.new('Fit grey')
    mat.diffuse_color=(.27,.28,.29,1)
    for k,(p,d) in body.items():
        bpy.ops.mesh.primitive_cube_add(size=1,location=p)
        o=bpy.context.object
        o.name=k
        o.dimensions=d
        bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
        o.data.materials.append(mat)
        if k=='Head':
            b=bmesh.new()
            b.from_mesh(o.data)
            edges=[e for e in b.edges if abs(e.verts[0].co.z-e.verts[1].co.z)>.2]
            bmesh.ops.bevel(b,geom=edges,offset=.042,segments=12,affect='EDGES')
            b.to_mesh(o.data)
            b.free()
        m=o.modifiers.new('Edges','BEVEL')
        m.width=.002
        m.segments=3
        o.modifiers.new('Normals','WEIGHTED_NORMAL')

def export(root,obs):
    item=root.name
    file=str(root/(item+'.fbx'))
    bpy.ops.export_scene.fbx(filepath=file,axis_forward='-Z',axis_up='Y',use_space_transform=True,
        bake_space_transform=True,apply_unit_scale=False,global_scale=.0357142857,
        use_triangles=True,bake_anim=False,object_types={'MESH'},use_selection=True)
    data,_=parse_fbx.parse(file)
    def get(n,k):return [e for e in n.elems if e.id==k]
    records=get(data,b'Objects')[0]
    models={m.props[0]:m for m in get(records,b'Model')}
    geo={m.props[0]:m for m in get(records,b'Geometry')}
    assert len(models)==len(geo)==len(obs)
    meshes={}
    centres={}
    tris={}
    for c in get(get(data,b'Connections')[0],b'C'):
        if c.props[1] not in geo:continue
        g=geo[c.props[1]]
        m=models[c.props[2]]
        name=m.props[1].split(b'\0')[0].decode()
        part,role=name.split('_')
        assert role.isalpha()
        x,y,z=body[part][0]
        centres[part]=[-x,z,y]
        p={e.props[0]:e.props[4:] for e in get(get(m,b'Properties70')[0],b'P')}
        for k,v in [(b'Lcl Translation',0),(b'Lcl Rotation',0),(b'Lcl Scaling',1)]:
            assert np.allclose(p.get(k,[v]*3),v,atol=1e-6)
        a=np.array(get(g,b'Vertices')[0].props[0]).reshape(-1,3)
        ob=bpy.data.objects[name]
        a*=.28  # FBX units are studs
        assert np.allclose(a,[(x,z,-y) for x,y,z in (v.co for v in ob.data.vertices)],atol=1e-6)
        ix=np.array(get(g,b'PolygonVertexIndex')[0].props[0]).reshape(-1,3)
        assert (ix[:,2]<0).all() and (ix[:,:2]>=0).all() and len(get(g,b'LayerElementUV'))==1
        ix[:,2]=~ix[:,2]
        r=a*[-1,1,-1]-centres[part]
        tris[name]=r[ix]
        meshes[name]=dict(part=part,min=r.min(0).tolist(),max=r.max(0).tolist(),tris=len(ix))
    assert set(meshes)=={o.name for o in obs}
    rig=dict(item=item,units='m',studM=.28,axes='roblox: +X character right, +Y up, +Z back (front -Z)',bodyCentres=centres,meshes=meshes)
    (root/'rig.json').write_text(json.dumps(rig,indent=2)+'\n')
    return tris

def unwrap(obs):
    bpy.context.view_layer.objects.active=obs[0]
    for o in obs:
        o.select_set(True)
        o.data.uv_layers.new()
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=.91,island_margin=.0005,scale_to_bounds=False)
    bpy.ops.uv.select_all(action='SELECT')
    bpy.ops.uv.average_islands_scale()
    bpy.ops.uv.pack_islands(rotate=True,margin=.0019,margin_method='ADD',shape_method='CONVEX')
    bpy.ops.object.mode_set(mode='OBJECT')
    uv=np.concatenate([np.array([l.uv[:] for l in o.data.uv_layers.active.data]).reshape(-1,3,2) for o in obs])
    assert uv.min()>=0 and uv.max()<=1
    # Sweep candidate pairs and test all six separating axes in texture space.
    lo,hi=uv.min(1),uv.max(1)
    pairs=[]
    for i in range(len(uv)):
        j=np.where(((lo[:i]<hi[i])&(hi[:i]>lo[i])).all(1))[0]
        pairs.extend((i,k) for k in j)
    a,b=uv[np.array(pairs).T]
    def separated(a,b):
        e=np.roll(a,-1,1)-a
        axis=e[:,:,::-1]*[1,-1]
        x=axis@a.transpose(0,2,1)
        y=axis@b.transpose(0,2,1)
        return ((np.minimum(x.max(2),y.max(2))-np.maximum(x.min(2),y.min(2)))<=1e-13).any(1)
    bad=~(separated(a,b)|separated(b,a))
    print('UV overlaps',bad.sum(),flush=True)
    assert not bad.any()
    return uv

def png(path,arr):
    def chunk(t,x):return struct.pack('>I',len(x))+t+x+struct.pack('>I',zlib.crc32(t+x))
    h,w=arr.shape[:2]
    raw=b''.join(b'\0'+row.tobytes() for row in arr[::-1])
    path.write_bytes(b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',w,h,8,2 if arr.ndim==3 else 0,0,0,0))+chunk(b'IDAT',zlib.compress(raw))+chunk(b'IEND',b''))

def bake(root,obs,uv,palette,finish,N=1024):
    # Rasterize continuous world coordinates and distances to feature edges.
    buf=np.zeros((N,N,5))
    buf[:,:,4]=-1
    t=0
    for o in obs:
        m=o.data
        xyz=np.array([v.co[:] for v in m.vertices])*1000
        edges={}
        for f in m.polygons:
            for e in f.edge_keys:edges.setdefault(e,[]).append(f.normal.copy())
        sharp={e for e,n in edges.items() if len(n)!=2 or n[0].dot(n[1])<.84}
        for f in m.polygons:
            p=uv[t]*N-.5
            t+=1
            q=xyz[list(f.vertices)]
            x,y=np.ceil(p.min(0)).astype(int)
            X,Y=np.floor(p.max(0)).astype(int)
            j,i=np.mgrid[y:Y+1,x:X+1]
            w=np.stack([i,j,np.ones_like(i)],-1)@np.linalg.inv(np.c_[p,np.ones(3)])
            ok=(w>=-1e-7).all(2)
            w=w[ok]
            dist=np.linalg.norm(np.cross(q[1]-q[0],q[2]-q[0]))/np.linalg.norm(np.roll(q,1,0)-np.roll(q,-1,0),axis=1)
            d=np.min(w*dist+[0 if f.edge_keys[k] in sharp else 100 for k in (1,2,0)],1)
            buf[j[ok],i[ok]]=np.c_[w@q,d,np.full(len(w),f.material_index)]
    mask=buf[:,:,4]>=0
    out=np.zeros((N,N,8))
    out[:,:,3:6]=[128,128,255]
    out[mask]=finish(*buf[mask].T,palette)
    for _ in range(5):
        for axis in (0,1):
            for s in (-1,1):
                add=np.roll(mask,s,axis)&~mask
                out[add]=np.roll(out,s,axis)[add]
                mask|=add
    out=np.clip(out,0,255).astype('uint8')
    (root/'textures_pbr').mkdir(exist_ok=True)
    maps={}
    for k,c in zip(['BaseColor','Normal','Roughness','Metalness'],[slice(3),slice(3,6),6,7]):
        maps[k]=f'textures_pbr/{root.name}_{k}.png'
        png(root/maps[k],out[:,:,c])
    (root/'pbr.json').write_text(json.dumps({o.name:maps for o in obs},indent=2)+'\n')
    mat=bpy.data.materials.new(root.name)
    mat.use_nodes=True
    tree=mat.node_tree
    bs=tree.nodes.get('Principled BSDF')
    for k,v in zip(maps,['Base Color','Normal','Roughness','Metallic']):
        tex=tree.nodes.new('ShaderNodeTexImage')
        tex.image=bpy.data.images.load(str(root/maps[k]))
        if k!='BaseColor':tex.image.colorspace_settings.name='Non-Color'
        pin=tex.outputs[0]
        if k=='Normal':
            normal=tree.nodes.new('ShaderNodeNormalMap')
            tree.links.new(pin,normal.inputs['Color'])
            pin=normal.outputs[0]
        tree.links.new(pin,bs.inputs[v])
    for o in obs:
        o.data.materials.clear()
        o.data.materials.append(mat)
        for f in o.data.polygons:f.material_index=0

def previews(root,obs,center,scale,detail,size=800):
    sc=bpy.context.scene
    sc.view_settings.exposure=-.85
    sc.render.engine='CYCLES'
    sc.cycles.samples=6
    sc.cycles.use_denoising=True
    sc.cycles.max_bounces=3
    sc.render.resolution_x=sc.render.resolution_y=size
    sc.render.resolution_percentage=100
    sc.world=bpy.data.worlds.new('Studio')
    sc.world.color=(.24,.26,.29)
    def aim(o,target):o.rotation_euler=(Vector(target)-o.location).to_track_quat('-Z','Y').to_euler()
    for pos,power,r in [((-.65,-.85,1.55),48,.95),((1,-.4,.85),22,.72),((.15,1,1.28),58,.65)]:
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
    for view,vec in [('closeup',detail[2]),('34',(.78,-1,.37)),('front',(0,-1,0)),('back',(0,1,0)),('left',(1,0,0))]:
        if view=='34':dummy()
        target,cam.data.ortho_scale=detail[:2] if view=='closeup' else (center,scale)
        cam.location=Vector(target)+Vector(vec)*2
        aim(cam,target)
        sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
        bpy.ops.render.render(write_still=True)


