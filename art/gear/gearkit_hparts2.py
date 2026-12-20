"""Run 2. Dimensions in mm, Blender xyz relative to the mount."""
import sys, json, struct, zlib
from pathlib import Path
from math import sin,cos,pi
import bpy,bmesh,numpy as np
from mathutils.bvhtree import BVHTree
from io_scene_fbx import parse_fbx
DIR=Path(__file__).resolve().parent
sys.path.insert(0,str(DIR))
sys.dont_write_bytecode=True
import gearkit as g
import gearkit_helmet as h
if (DIR/'gearkit_hparts.py').exists():
    import gearkit_hparts
from gearkit_helmet import box,part,loft,disc,rope

def read(root,show=False,atlas=None):
    data,_=parse_fbx.parse(str(root/(root.name+'.fbx')))
    def get(x,k):return [e for e in x.elems if e.id==k]
    obj=get(data,b'Objects')[0]
    names={m.props[0]:m.props[1].split(b'\0')[0].decode() for m in get(obj,b'Model')}
    geo={m.props[0]:m for m in get(obj,b'Geometry')}
    out={}
    rig=json.loads((root/'rig.json').read_text())
    for c in get(get(data,b'Connections')[0],b'C'):
        if c.props[1] not in geo:continue
        m=geo[c.props[1]]
        name=names[c.props[2]]
        v=np.array(get(m,b'Vertices')[0].props[0]).reshape(-1,3)*280
        v=v[:,[0,2,1]]*[1,-1,1]-[0,0,392]
        ix=np.array(get(m,b'PolygonVertexIndex')[0].props[0]).reshape(-1,3)
        ix[:,2]=~ix[:,2]
        r=rig['meshes'][name]
        a=v[:,[0,2,1]]*[-1,1,1]/1000
        assert r['part']=='Head' and name.startswith('Head_') and len(ix)==r['tris']
        assert np.allclose([a.min(0),a.max(0)],[r['min'],r['max']])
        u,=get(m,b'LayerElementUV')
        uv=np.array(get(u,b'UV')[0].props[0]).reshape(-1,2)[list(get(u,b'UVIndex')[0].props[0])]
        assert uv.min()>=0 and uv.max()<=1
        if atlas is not None:atlas.append(uv.reshape(-1,3,2))
        out[name]=v[ix]
        if show:
            mesh=bpy.data.meshes.new(name)
            mesh.from_pydata((v+[0,0,392])*.001,[],ix)
            layer=mesh.uv_layers.new()
            layer.data.foreach_set('uv',uv.astype('f').ravel())
            o=bpy.data.objects.new('Fit_'+name,mesh)
            bpy.context.collection.objects.link(o)
            mesh.materials.append(show)
    assert set(out)==set(rig['meshes'])==set(names.values())
    return out

def tree(t):
    return BVHTree.FromPolygons(t.reshape(-1,3).tolist(),np.arange(t.size//3).reshape(-1,3).tolist(),all_triangles=True)

def clearance(t):
    p=t.mean(1)
    v=(abs(p[:,:2])-126).clip(0)
    n=np.linalg.norm(v,axis=1)
    d=np.c_[v/np.maximum(n[:,None],1e-8),np.zeros(len(t))]
    d[abs(p[:,2])-168>n-42]=[0,0,1]
    return (np.maximum(n-42,abs(p[:,2])-168)+((t-p[:,None])*(d*np.sign(p))[:,None]).sum(2).min(1)).min()

def check_uv(uv):
    lo,hi=uv.min(1),uv.max(1)
    for i,a in enumerate(uv):
        js=np.where(((lo[:i]<hi[i])&(hi[:i]>lo[i])).all(1))[0]
        if not len(js):continue
        b=uv[js]
        edges=np.concatenate([b,np.broadcast_to(a,b.shape)],1)
        delta=edges-edges[:,[1,2,0,4,5,3]]
        axis=delta[:,:,::-1]*[1,-1]
        x=axis@a.T
        y=axis@b.transpose(0,2,1)
        overlap=np.minimum(x.max(2),y.max(2))-np.maximum(x.min(2),y.min(2))
        assert (overlap<=1e-12).any(1).all()

def slots(file):
    root=Path(file).resolve().parent
    key=root.name[7:]
    sets='Shroud NVG LightLeft LightRight Strobe Counterweight PatchSide'.split()
    if key in ['ballistic','tidewater','ridge6','ridge6_mandible']:
        sets+=['Goggles','PatchFront','Cover']
        if not key.startswith('ridge'):sets+=['EarPro']
    elif key in ['pasgt','steelpot','sphere']:sets=['Goggles','PatchSide','Cover']
    elif key=='picket':sets=['PatchSide']
    else:assert key in ['hc4_shield','halo_visor','anvil']
    atlas=[]
    data=read(root,atlas=atlas)
    check_uv(np.concatenate(atlas))
    parent='Head_Shell' if 'Head_Shell' in data else 'Head_Cover'
    t=np.concatenate(list(data.values()))
    surf=tree(t)
    def hit(p,d):
        a=surf.ray_cast(p,d)[0]
        if a is None:
            for delta in (5,-5,12,-12,22,-22,35,-35,50,-50):
                q=list(p)
                q[1 if d[2] else 2]+=delta
                a=surf.ray_cast(q,d)[0]
                if a is not None:break
        assert a is not None,(key,p)
        return np.round(a,4)
    def front(x,z):return hit((x,-400,z),(0,1,0))
    def side(y,z,s=1):return hit((400*s,y,z),(-s,0,0))
    pts={}
    for k in sets:
        if k=='Shroud':a=front(0,126)
        if k=='NVG':a=front(0,147)+[0,-28,13]
        if k.startswith('Light'):a=side(-62,64,1 if k=='LightLeft' else -1)
        if k=='Strobe':a=hit((0,29,400),(0,0,-1))
        if k=='Counterweight':a=hit((0,400,99),(0,-1,0))
        if k=='PatchSide':a=side(0,116) if key=="tidewater" else side(26,144)
        if k=='PatchFront':a=front(107,128)
        if k=='Goggles':a=front(0,147)
        if k=='Cover':a=hit((0,0,400),(0,0,-1))
        if k=='EarPro':a=np.array([0,0,0])
        if key=="ballistic":
            # The other parts include the offset from a recessed mount.
            a={"Shroud":[0,-188.16,120.96],"NVG":[0,-210,159.6],
               "Counterweight":[0,193.2,92.4],"Goggles":[0,-231.5,202]}.get(k,a)
            a=np.array(a)
        pts[k]=dict(parent=parent,position=np.round(a[[0,2,1]]*[-1,1,1]/1000,7).tolist())
    path=root/'rig.json'
    rig=json.loads(path.read_text())
    rig['attachments']=pts
    path.write_text(json.dumps(rig,indent=2)+'\n')
    assert set(json.loads((root/'pbr.json').read_text()))==set(data)
    assert len(list((root/'textures_pbr').glob('*.png')))==4 and len(list((root/'previews').glob('*.png')))>=5
    gap=clearance(t)
    print(key,gap,pts,flush=True)
    assert gap>=22.399 and len(t)<=8000 and len(data)<=12
    path=root/'CHECKS.md'
    path.write_text(path.read_text().split('\n## Modular')[0].rstrip()+f'\n\n## Modular slots\n\n- [x] {len(pts)} mounts on {parent} in rig.json. Head-relative metres, identity rotation. {", ".join(sets)}.\n- [x] FBX unchanged. Rechecked {len(t)} triangles, {len(data)} mesh bounds, UV range, {gap:.3f} mm head clearance, map and preview inventory.\n')


black,rubber,metal,steel,tan,olive,lens,smoke,cloth,tape,camo,white,led,web=range(14)
palette=['282b2d','131517','373a3d','737779','aa9067','545a3e','c8d2d6','36434c','b69e73','695536','baa37a','c8d1d6','ffd68a','262626']
def finish(x,y,z,d,i,pal):
    i=i.astype(int)
    z-=392
    rng=np.random.default_rng(116)
    grain=rng.normal(size=len(i))
    fabric=np.isin(i,[cloth,tape,camo,web])
    rough=np.array([.59,.73,.38,.31,.48,.64,.09,.13,.8,.86,.81,.24,.46,.88])[i]
    rgb=np.array([list(bytes.fromhex(c)) for c in pal],float)[i]
    # Three scales of warped, continuous print across crown panels.
    for scale,col,threshold in [(38,'84704e',.75),(26,'686b42',.58),(17,'454c31',1.22),(12,'684932',1.4),(7,'d5c59d',1.72)]:
        u=(x+.42*z)/scale
        v=(y-.67*z)/scale+.55*np.sin(.18*u*scale+z*.13)+.27*np.cos(y*.18-z*.29)
        f=np.sin(u+np.cos(2*v))+np.cos(2*v+.7*np.sin(u*2))+.4*np.sin(3*u+4*v)+.25*np.cos(6*u-5*v)
        rgb[(i==camo)&(f>threshold)]=list(bytes.fromhex(col))
    weave=np.sin(4*x+5*y+3*z)*np.cos(5*x-3*y-4*z)
    thread=(i==cloth)&(np.abs(np.maximum(abs(x)-32,abs(z)-18))<.55)&((x+z)%3<2.1)
    rgb[thread]=[229,203,156]
    rgb*=1+(np.where(fabric,.052*grain+.077*weave,.014*grain)-.06*np.exp(-d/.7))[:,None]
    n=np.where(fabric,11*weave+grain*6,grain*1.4)*(rough>.2)
    return np.c_[rgb,128+n,128-n*.7,255-n*n/170,255*rough+grain*3,255*np.isin(i,[metal,steel,white])]

def light(long):
    part('Light')
    x=24
    y=-62 if long else -39
    m=metal if long else tan
    def turn(profile,c,n=16,loop=False):
        loft([[(x+r*cos(a*2*pi/n),j,r*sin(a*2*pi/n)) for a in range(n)] for j,r in profile],c,loop,smooth=False)
    if long:
        turn([(57,9),(54,11),(39,11),(37,10),(-27,10),(-37,14),(-41,14)],m)
        turn([(60,7),(59,9),(56,9)],rubber,12)
        for j in [-39,-34,-29,36,44]:
            turn([(j,12),(j+2,12)],black,10)
        disc((8,2,0),(1,0,0),12,12,steel,12)
        disc((13,2,0),(1,0,0),14,6,black,12)
        turn([(15,12),(13,13),(-10,13),(-12,12)],black)
    else:
        box((21,4,0),(25,56,27),tan,4)
        turn([(33,11),(30,14),(-14,14),(-18,16)],tan)
        box((36,5,0),(3,39,19),tan,1)
        for j in (-9,0,9):box((38,j,0),(2,4,16),tape,0)
        box((23,34,0),(21,9,24),rubber,2)
        for s in (-1,1):box((24,35,s*12),(16,12,4),tan,1)
    turn([(y+23,14),(y+18,16),(y+3,16),(y,14),(y,12),(y+4,12)],m if long else black,loop=True)
    turn([(y+3,12),(y+5,11),(y+14,4),(y+15,2)],white)
    turn([(y+14,3),(y+13,3)],led,10)
    for j in range(10):
        a=j*pi/5
        box((x+16*cos(a),y+11,16*sin(a)),(2,11,2),black,0)
    part('Mount')
    box((3,1,0),(7,38,21),black,1)
    for s in [-1,1]:
        box((5,1,s*10),(10,39,4),metal,.7)
        disc((8,1+15*s,0),(1,0,0),4,4,steel,8)
    part('Lens')
    turn([(y+2,12),(y+3,12)],lens,20)

def beacon():
    part('Housing')
    box((0,0,2),(55,54,5),web,1.8,seg=2)
    box((0,0,9),(51,49,12),black,4,seg=3)
    box((0,0,14),(47,45,5),rubber,2)
    disc((0,2,17),(0,0,1),19,5,metal,20)
    disc((0,2,19),(0,0,1),16,2,black,18)
    for s in (-1,1):
        for j in (-1,1):
            disc((s*19,j*18,16),(0,0,1),2.6,2,steel,8)
            box((s*19,j*18,17.1),(3,.8,.3),rubber,0)
        disc((s*6,1,21),(0,0,1),4,5,white,10)
    box((0,-24,10),(24,5,8),rubber,1)
    for x in range(-8,9,4):box((x,-27,10),(2,1.5,6),black,0)
    part('Lens')
    loft([[(r*cos(a*pi/12),2+r*sin(a*pi/12),z) for a in range(24)] for z,r in [(19,16),(23,15.7),(27,14),(30,11),(32,7),(33,3)]],smoke)

def patch():
    part('Patch')
    box((0,-1.5,0),(79,4,51),tape,1.7,seg=3)
    box((0,-4,0),(72,3,44),cloth,1.4,seg=2)
    for s in (-1,1):
        for j in range(-36,37,3):box((j,-3.6,s*23.6),(1,1.1,3.3),tape,0)
        for j in range(-21,22,3):box((s*37.6,-3.6,j),(3,1.1,1),tape,0)


def ears(comms):
    part('Cups')
    for s in (-1,1):
        def cup(profile,c):
            loft([[(s*x,ry*cos(a*pi/7)*(1-.14*sin(a*pi/7)),rz*sin(a*pi/7)-35) for a in range(14)] for x,ry,rz in profile],c)
        cup([(171,34,41),(175,39,47),(184,40,47),(188,38,44)],rubber)
        cup([(185,39,45),(193,39,46),(202,33,40),(206,23,32)],black if comms else olive)
        box((205*s,4,-35),(7,34,51),rubber if comms else olive,3)
        for z in (-46,-29):
            disc((209*s,5,z),(s,0,0),6,2,metal,8)
        part('Band')
        box((204*s,0,38),(11,34,16),black,2)
        disc((207*s,0,31),(s,0,0),12,6,metal,10)
        for j in (-1,1):
            rope([(205*s,7*j,31),(202*s,17*j,12),(196*s,36*j,-5),(193*s,39*j,-34)],2,steel,n=5,axis=(1,0,0))
            disc((193*s,39*j,-34),(0,j,0),7,5,black,8)
        part('Cups')
    if comms:
        part('Mic')
        disc((204,-20,-54),(1,0,0),9,10,metal,10)
        rope([(206,-21,-54),(207,-45,-61),(206,-72,-69),(206,-98,-75),(193,-110,-77)],2.8,black,axis=(0,0,1))
        loft([[(x,y+8*cos(j*pi/5)*k,-77+10*sin(j*pi/5)*k) for j in range(10)] for x,y,k in [(203,-105,.65),(199,-108,1),(177,-115,1),(172,-116,.65)]],web)
        rope([(193,26,-58),(193,35,-78),(188,34,-98),(180,21,-115)],3,rubber,axis=(1,0,0))

    # The legacy ballistic shell has ear skirts. Seat the forks under
    # their lip, with the cups clear of the skirt below the rail.
    for b in h.parts.values():
        for v in b.verts:
            z=v.co.z*1000-392
            v.co.z=(392-55+z*.87)*.001

def goggles():
    # One curved shield with a rising nose relief and swept temple tabs.
    right=[(0,39),(66,39),(104,35),(118,28),(125,15),(122,-18),(111,-32),(89,-39),(42,-39),(29,-33),(16,-14),(9,-9),(0,-8)]
    path=right+[(-x,z) for x,z in right[-2:0:-1]]
    def curve(x):return -28+25*(x/125)**2
    def rim(k,d):
        return [(x*k,curve(x*k)+d,z*k) for x,z in path]
    part('Frame')
    loft([rim(k,d) for k,d in [(1,9),(1,-7),(.96,-10),(.82,-10),(.79,-6),(.79,9)]],black,True,False)
    loft([rim(k,d) for k,d in [(.98,8),(.96,16),(.82,16),(.81,8)]],rubber,True,False)
    for s in (-1,1):
        for x in range(28,94,12):
            box((s*x,curve(x),38),(7,9,2),rubber,0)
        box((s*125,-2,1),(21,20,49),black,3)
        box((s*135,-4,1),(8,21,39),metal,1)
        part('Strap')
        loft([[(s*x,y+d,z) for d,z in [(-4,-17),(-4,19),(4,19),(4,-17)]] for x,y in [(133,-2),(151,9),(167,24),(178,45)]],web,False,False)
        box((s*178,44,0),(8,16,45),black,1)
        part('Frame')
    part('Lens')
    grid=[(0,-7,34),(9,-8,34),(16,-14,34),(28,-32,34),(43,-34,34),(72,-34,33),(92,-29,30),(101,-18,21),(104,-9,12)]
    loft([[(x,curve(x)+d,z) for d,z in [(-5,l),(-5,u),(-3,u),(-3,l)]] for x,l,u in [(-x,l,u) for x,l,u in grid[:0:-1]]+grid],lens)

def cover():
    part('Cover')
    def edge(i):
        t=min(i,48-i)
        # Leave paired strap windows at the temples.
        if 10<=t<=14:return 170
        return np.interp(t,[0,1,2,3,5,7,9,15,17,20,24],[174,174,162,162,169,169,104,104,60,56,55])
    rows=[]
    for c,w,z in [(110,210,None),(110,210,171),(123,199,196),(108,179,213),(88,150,228),(65,118,240),(42,86,246),(20,51,247)]:
        rows.append([h.point(i,c,w-c,(max(z,edge(i)+2) if z else edge(i))-248) for i in range(48)])
    # Open underside, returned binding around the entire cut line.
    rows.insert(0,[(x*.986,y*.986,z+2) for x,y,z in rows[0]])
    v=sum(rows,[])
    h.add(v,[[j,j+48,(j//48+1)*48+(j+1)%48,j//48*48+(j+1)%48] for j in range(len(v)-48) if j>=144 or j%48 not in (5,6,41,42)]+[range(len(v)-48,len(v))],camo,smooth=True)
    for f in list(h.bm.faces)[:44]:f.material_index=tape
    for i in [4,20,28,44]:
        rope([r[i] for r in rows[1:]],1.8,tape,n=4,axis=(1,0,0))
    box((0,-30,1),(106,50,3),tape,1)



config={
 'light_search_bk':(lambda:light(True),'LightLeft',(42,56,126),(.9,-1,.54)),
 'light_rail_tn':(lambda:light(False),'LightLeft',(42,56,126),(.95,-1,.52)),
 'strobe_bk':(beacon,'Strobe',(56,33.6,56),(.7,-1,.85)),
 'earpro_od':(lambda:ears(False),'EarPro',(420,168,168),(1,-1,.48)),
 'earpro_comms_bk':(lambda:ears(True),'EarPro',(420,168,168),(1,-1,.48)),
 'goggles_clear':(goggles,'Goggles',(364,84,98),(.45,-1,.36)),
 'patch_flag_tn':(patch,'PatchFront',(84,56,11.2),(.46,-1,.32)),
 'cover_multicam':(cover,'Cover',(420,196,420),(.84,-1,.89))}
shell=DIR/'helmet_ballistic'

def alpha(root,obs,value):
    def raw(k,n):
        path=root/'textures_pbr'/(root.name+'_'+k+'.png')
        a=np.frombuffer(zlib.decompress(path.read_bytes()[41:-16]),np.uint8)
        return path,a.reshape(512,-1)[:,1:].reshape(512,512,n)
    path,rgb=raw('BaseColor',3)
    mask=raw('Roughness',1)[1]<60
    assert mask.any()
    rgba=np.concatenate([rgb,np.where(mask,value,255)],2).astype('uint8')
    def chunk(t,x):
        return struct.pack('>I',len(x))+t+x+struct.pack('>I',zlib.crc32(t+x))
    path.write_bytes(path.read_bytes()[:8]+chunk(b'IHDR',struct.pack('>IIBBBBB',512,512,8,6,0,0,0))+chunk(b'IDAT',zlib.compress(b''.join(b'\0'+row.tobytes() for row in rgba)))+chunk(b'IEND',b''))
    tree=obs[0].data.materials[0].node_tree
    tex=next(n for n in tree.nodes if n.type=='TEX_IMAGE' and 'BaseColor' in n.image.name)
    tex.image.reload()
    tree.links.new(tex.outputs['Alpha'],tree.nodes.get('Principled BSDF').inputs['Alpha'])

def build(file):

    root=Path(file).resolve().parent
    item=root.name
    model,slot,limit,view=config[item[3:]]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    h.parts={}
    model()
    obs=[]
    for name,b in h.parts.items():
        bmesh.ops.triangulate(b,faces=list(b.faces))
        m=bpy.data.meshes.new(name)
        b.to_mesh(m)
        b.free()
        o=bpy.data.objects.new(name,m)
        bpy.context.collection.objects.link(o)
        for i in palette:m.materials.append(bpy.data.materials.new(i))
        obs.append(o)
    counts={o.name:len(o.data.polygons) for o in obs}
    total=sum(counts.values())
    print(item,counts,total,flush=True)
    for attempt in range(5):
        try:
            uv=g.unwrap(obs)
            break
        except AssertionError as err:
            frame=err.__traceback__.tb_next.tb_frame.f_locals
            if 'bad' not in frame or attempt==4:raise
            split=set(np.array(frame['pairs'])[frame['bad']].flatten())
            offset=0
            for o in obs:
                m=o.data
                m.uv_layers.remove(m.uv_layers.active)
                b=bmesh.new()
                b.from_mesh(m)
                edges={e for f in b.faces if f.index+offset in split for e in f.edges}
                offset+=len(b.faces)
                if edges:
                    bmesh.ops.split_edges(b,edges=list(edges))
                    b.to_mesh(m)
                b.free()
    g.bake(root,obs,uv,palette,finish,512)
    if 'Head_Lens' in counts:alpha(root,obs,145 if slot=='Strobe' else 72)
    g.export(root,obs)
    path=root/'rig.json'
    rig=json.loads(path.read_text())
    rig.update(slot=slot,pivot=[0,0,0])
    if slot=='LightLeft':rig['slotRotationDegrees']={'LightRight':[0,0,180]}
    if slot=='PatchFront':rig['slotRotationDegrees']={'PatchSide':[0,90,0]}
    path.write_text(json.dumps(rig,indent=2)+'\n')
    t=np.concatenate(list(read(root).values()))
    p=np.array(json.loads((shell/'rig.json').read_text())['attachments'][slot]['position'])[[0,2,1]]*[-1000,1000,1000]
    size=np.ptp(t.reshape(-1,3),axis=0)[[0,2,1]]
    gap=clearance(t+p)
    contact=len(tree(t+p).overlap(tree(np.concatenate(list(read(shell).values())))))
    print('measure',item,size,gap,contact,flush=True)

    assert total<=1500 and len(obs)<=12 and gap>0 and (size<=np.array(limit)+.001).all() and contact
    assert set(counts)==set(json.loads((root/'pbr.json').read_text()))
    assert len(list((root/'textures_pbr').glob('*.png')))==4
    dummy=g.dummy
    def fitted():
        for o in obs:o.location+=h.Vector(p*.001)
        mat=bpy.data.materials.new('Helmet')
        mat.use_nodes=True
        nodes=mat.node_tree
        tex=nodes.nodes.new('ShaderNodeTexImage')
        tex.image=bpy.data.images.load(str(shell/'textures_pbr/helmet_ballistic_BaseColor.png'))
        nodes.links.new(tex.outputs[0],nodes.nodes.get('Principled BSDF').inputs['Base Color'])
        read(shell,mat)
        dummy()
    g.dummy=fitted
    try:
        center=(t.min((0,1))+t.max((0,1)))*.0005+[0,0,.392]
        g.previews(root,obs,(0,0,.423),.68,(center,size.max()*.00129,view),640)
    finally:g.dummy=dummy
    rows=''.join(f'| {k} | {v} |\n' for k,v in counts.items())
    (root/'README.md').write_text(f"""# {item}

Run from this directory with Blender 5.3

    blender -b --factory-startup --python-exit-code 1 -P build_{item}.py

| Mesh | Triangles |
|---|---:|
{rows}
After building the set, run gearkit_hparts2.py in Blender to check neighbouring slots. Use ../install_helmet_slots.luau with the prepared helmet and its rig.json in Studio.

Mount the Head pivot at {slot}. Apply any alternate slot rotation in rig.json locally after placement. Use Transparency on Head_Lens when present.
""")
    (root/'CHECKS.md').write_text(f"""# {item}

- [x] FBX readback matches {len(obs)} Head entries and bounds. Front -Z, left -X, up +Y. Head origin is the mount.
- [x] {slot} on helmet_ballistic, {contact} shell contact triangle pairs. Head clearance at least {gap:.2f} mm, torso vertical gap {(t+p)[:,:,2].min()+168:.2f} mm. No torso roles or arm reach.
- [x] XYZ {np.round(size,2).tolist()} mm within {limit} mm.
- [x] {total}/1500 triangles, {len(obs)}/12 meshes, largest {max(counts.values())}/10000.
- [x] One UV set, {uv.min():.6f} to {uv.max():.6f}, zero overlaps. Four 512 square maps, {len(obs)} PBR entries.
- [x] Factory finish, zero logos or insignia. Four fitted R15 views and one isolated close-up. NVG rotation and armour class inapplicable.
""")

def check_set():
    """Run after the eight builds. Use the other family's generators in memory."""
    mounts=json.loads((shell/'rig.json').read_text())['attachments']
    helmet=tree(np.concatenate(list(read(shell).values())))
    tests=[]
    for key,(_,slot,_,_) in config.items():
        root=DIR/('hp_'+key)
        atlas=[]
        data=read(root,atlas=atlas)
        check_uv(np.concatenate(atlas))
        t=np.concatenate(list(data.values()))
        rig=json.loads((root/'rig.json').read_text())
        maps=json.loads((root/'pbr.json').read_text())
        assert len(t)<=1500 and len(data)<=12 and set(maps)==set(data)
        for group in maps.values():
            assert len(group)==4
            for path in group.values():
                assert (root/path).read_bytes()[16:24]==struct.pack('>II',512,512)
        for view in ['34','front','back','left','closeup']:
            assert (root/'previews'/f'preview_{view}.png').stat().st_size>1000
        for name in [slot,*rig.get('slotRotationDegrees',{})]:
            p=np.array(mounts[name]['position'])[[0,2,1]]*[-1000,1000,1000]
            a=t
            if name=='LightRight':a=t*[-1,1,-1]
            if name=='PatchSide':a=t[:,:,[1,0,2]]*[-1,1,1]
            b=tree(a+p)
            print(key,name,'contact',len(b.overlap(helmet)),flush=True)
            assert b.overlap(helmet) and clearance(a+p)>0
            tests.append((key,name,b))
    import gearkit_hparts as first
    other=[]
    for name,make in [('Shroud',first.plate),('Mono',lambda:first.goggles(False,True)),
                      ('Dual',lambda:first.goggles(False,False)),('Quad',lambda:first.goggles(True,False)),
                      ('Battery',first.battery),('Weights',first.pouch)]:
        h.parts={}
        make()
        for o in first.geometry():
            v=np.array([v.co[:] for v in o.data.vertices])*1000-[0,0,392]
            other.append((name,name,tree(v[np.array([f.vertices[:] for f in o.data.polygons])])))
    bad=[]
    for i,(key,slot,a) in enumerate(tests):
        for k,s,b in tests[:i]+other:
            if slot!=s and a.overlap(b):bad.append((key,slot,k,s,len(a.overlap(b))))
    print('Conflicts',bad,flush=True)
    assert not bad
    for key in config:
        path=DIR/('hp_'+key)/'CHECKS.md'
        names=', '.join(s for k,s,b in tests if k==key)
        path.write_text(path.read_text().split('- [x] Neighbours')[0].rstrip()+'\n'+
            f'- [x] Neighbours on helmet_ballistic ({names}). Zero triangle crossings with other run 2 slots and run 1 shroud, three lowered optics, battery and weights. Same-slot alternatives excluded.\n')

if __name__=='__main__':
    check_set()
